import Foundation
import Metal
import CoreML
var result:[String:Any] = ["physical_memory_bytes":ProcessInfo.processInfo.physicalMemory,"logical_processors":ProcessInfo.processInfo.processorCount,"active_processors":ProcessInfo.processInfo.activeProcessorCount]
if let d=MTLCreateSystemDefaultDevice(){result["metal_device"]=d.name;result["unified_memory"]=d.hasUnifiedMemory;result["metal3"]=d.supportsFamily(.metal3);result["recommended_gpu_working_set_bytes"]=d.recommendedMaxWorkingSetSize}
for d in MLComputeDevice.allComputeDevices {if case let .neuralEngine(ane)=d { result["neural_engine_cores"]=ane.totalCoreCount }}
let data=try JSONSerialization.data(withJSONObject:result,options:[.sortedKeys])
print(String(data:data,encoding:.utf8)!)
