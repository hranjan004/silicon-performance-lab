import Foundation
import CoreML

func deviceName(_ device: MLComputeDevice) -> String {
    switch device { case .cpu: return "CPU"; case .gpu: return "GPU"; case .neuralEngine: return "Neural Engine"; @unknown default: return "Unknown" }
}
func thermal() -> String {
    switch ProcessInfo.processInfo.thermalState { case .nominal: return "nominal"; case .fair: return "fair"; case .serious: return "serious"; case .critical: return "critical"; @unknown default: return "unknown" }
}
func millis(_ start: UInt64) -> Double { Double(DispatchTime.now().uptimeNanoseconds-start)/1e6 }
func percentile(_ values: [Double], _ p: Double) -> Double {
    let a=values.sorted(); let index=Double(a.count-1)*p; let low=Int(index); let high=min(low+1,a.count-1)
    return a[low]+(a[high]-a[low])*(index-Double(low))
}
func predict(_ model: MLModel, _ provider: MLFeatureProvider) throws -> MLFeatureProvider { try model.prediction(from: provider) }
@main struct Benchmark {
    static func main() async {
        do { try await run() } catch { fputs("Benchmark failed: \(error)\n",stderr); exit(1) }
    }
    static func run() async throws {
        guard CommandLine.arguments.count == 3 else { throw NSError(domain:"Usage: benchmark MODEL.mlpackage OUTPUT.json",code:2) }
        let modelURL=URL(fileURLWithPath:CommandLine.arguments[1])
        let outputURL=URL(fileURLWithPath:CommandLine.arguments[2])
        let compileStart=DispatchTime.now().uptimeNanoseconds
        let compiled=try await MLModel.compileModel(at:modelURL)
        defer { try? FileManager.default.removeItem(at:compiled) }
        let compileMs=millis(compileStart)
        let input=try MLMultiArray(shape:[1,32,64,64],dataType:.float32)
        for i in 0..<input.count { input[i]=NSNumber(value:Float(i%97)/97.0) }
        let provider=try MLDictionaryFeatureProvider(dictionary:["x":MLFeatureValue(multiArray:input)])
        let policies:[(String,MLComputeUnits)]=[("CPU only",.cpuOnly),("CPU + Neural Engine",.cpuAndNeuralEngine),("CPU + GPU",.cpuAndGPU),("All compute units",.all)]
        var rows=[[String:Any]](); var reference=[Double]()
        for (label,units) in policies {
            let config=MLModelConfiguration(); config.computeUnits=units
            let loadStart=DispatchTime.now().uptimeNanoseconds
            let model=try MLModel(contentsOf:compiled,configuration:config)
            let loadMs=millis(loadStart)
            var operations=[[String:Any]](); var planError:String?=nil
            do {
                let plan=try await MLComputePlan.load(contentsOf:compiled,configuration:config)
                func visit(_ block:MLModelStructure.Program.Block) {
                    for op in block.operations {
                        if let usage=plan.deviceUsage(for:op) {
                            operations.append(["operator":op.operatorName,"preferred":deviceName(usage.preferred),"supported":usage.supported.map(deviceName)])
                        }
                        for child in op.blocks { visit(child) }
                    }
                }
                if case let .program(program)=plan.modelStructure { for fn in program.functions.values { visit(fn.block) } }
            } catch { planError=String(describing:error) }
            for _ in 0..<5 { _ = try predict(model, provider) }
            let checked=try predict(model, provider)
            guard model.modelDescription.outputDescriptionsByName.count == 1, let name=model.modelDescription.outputDescriptionsByName.keys.first, let array=checked.featureValue(for:name)?.multiArrayValue else { throw NSError(domain:"Missing model output",code:3) }
            var values=[Double](); values.reserveCapacity(array.count)
            for i in 0..<array.count { values.append(array[i].doubleValue) }
            guard values.allSatisfy({$0.isFinite}) else { throw NSError(domain:"Nonfinite output",code:4) }
            if reference.isEmpty { reference=values }
            guard reference.count==values.count else { throw NSError(domain:"Output shape mismatch",code:4) }
            var maxAbs=0.0; var squared=0.0; var valid=true
            for i in values.indices {
                let delta=abs(values[i]-reference[i]); maxAbs=max(maxAbs,delta); squared+=delta*delta
                if delta > 0.01+0.01*abs(reference[i]) { valid=false }
            }
            guard valid else { throw NSError(domain:"Cross-policy accuracy failed for \(label)",code:4) }
            var trials=[[String:Any]](); var samples=[Double]()
            let thermalBefore=thermal()
            for trial in 0..<3 {
                var times=[Double]()
                for _ in 0..<50 {
                    let start=DispatchTime.now().uptimeNanoseconds
                    try autoreleasepool { _ = try predict(model, provider) }
                    times.append(millis(start))
                }
                samples+=times
                trials.append(["trial":trial+1,"samples_ms":times,"median_ms":percentile(times,0.5),"p95_ms":percentile(times,0.95)])
            }
            let mean=samples.reduce(0,+)/Double(samples.count)
            var row:[String:Any]=["policy":label,"load_ms":loadMs,"warmup_predictions":5,"measured_predictions":samples.count,
                "median_ms":percentile(samples,0.5),"p95_ms":percentile(samples,0.95),"mean_ms":mean,
                "predictions_per_second":1000/mean,"trials":trials,"plan_operations":operations,
                "accuracy":["passed":valid,"max_absolute_error_vs_cpu":maxAbs,"rms_error_vs_cpu":sqrt(squared/Double(values.count)),"elements_checked":values.count],
                "thermal_before":thermalBefore,"thermal_after":thermal(),"checksum":values.reduce(0,+)]
            if let error=planError { row["plan_error"]=error }
            rows.append(row)
            fputs("\(label): median \(String(format:"%.3f",percentile(samples,0.5))) ms; accuracy passed\n",stderr)
        }
        let report:[String:Any]=["schema_version":1,"timestamp":ISO8601DateFormatter().string(from:Date()),
            "status":"completed","model_compile_ms":compileMs,"available_compute_devices":MLComputeDevice.allComputeDevices.map(deviceName),
            "results":rows,"energy_measured":false,
            "attribution":"Core ML compute-plan preference is scheduling evidence, not a runtime hardware trace. CPU fallback remains allowed.",
            "methodology":"Synchronous native Core ML predictions; batch 1; 5 warmups; 3 trials x 50 predictions per policy; fixed policy order. Model compilation, loading, input setup and accuracy validation excluded from latency. CPU reference is the same FP16 model, not an independent mathematical oracle."]
        try JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]).write(to:outputURL,options:.atomic)
    }
}
