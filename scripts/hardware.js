import {execFile} from 'node:child_process';
import {promisify} from 'node:util';
import {writeFile, mkdir} from 'node:fs/promises';
import {fileURLToPath} from 'node:url';
import path from 'node:path';
export const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'..');
const exec=promisify(execFile);
export function sanitize(raw,battery='Unavailable') {
 const h=raw.SPHardwareDataType?.[0]??{},g=raw.SPDisplaysDataType?.[0]??{},m=raw.SPMemoryDataType?.[0]??{},s=raw.SPSoftwareDataType?.[0]??{};
 const disk=raw.SPStorageDataType?.find(x=>x.mount_point==='/')??raw.SPStorageDataType?.find(x=>x.physical_drive?.is_internal_disk==='yes');
 const matched=h.chip_type==='Apple M4'&&h.machine_model==='Mac16,1';
 return {captured_at:new Date().toISOString(),source:'Local system_profiler and pmset; identifiers excluded',
 model:h.machine_name,model_identifier:h.machine_model,chip:h.chip_type,cpu_layout:h.number_processors,
 memory:h.physical_memory,memory_type:m.dimm_type,memory_vendor:m.dimm_manufacturer,
 gpu:g.sppci_model,gpu_cores:Number(g.sppci_cores),metal_support:g.spdisplays_metal,
 os:s.os_version,kernel:s.kernel_version,firmware:h.boot_rom_version,
 storage:disk?{model:disk.physical_drive?.device_name,type:disk.physical_drive?.medium_type,protocol:disk.physical_drive?.protocol,
 filesystem:disk.file_system,apfs_capacity_bytes:disk.size_in_bytes,free_bytes:disk.free_space_in_bytes,smart_status:disk.physical_drive?.smart_status}:null,
 power_source:battery.match(/drawing from '([^']+)'/)?.[1]??'Unknown',battery_percent:Number(battery.match(/(\d+)%;/)?.[1])||null,
 published_specs:matched?{neural_engine_cores:16,memory_bandwidth_gb_s:120,source:'https://support.apple.com/en-au/121552',note:'Published specifications for this model; not measured throughput.'}:null};
}
export function hardwareMarkdown(h) {
 const d=h.storage;
 return `# Mac hardware report\n\nCaptured: ${h.captured_at}\n\n## Observed hardware\n\n- Model: ${h.model} (${h.model_identifier})\n- SoC: ${h.chip}\n- CPU layout: ${h.cpu_layout} (10 cores: 4 performance + 6 efficiency on this M4)\n- Unified memory: ${h.memory}; reported type ${h.memory_type}; vendor ${h.memory_vendor}\n- Integrated GPU: ${h.gpu}; ${h.gpu_cores} cores; Metal status: ${h.metal_support}\n- macOS: ${h.os}\n- Kernel: ${h.kernel}\n- Firmware: ${h.firmware}\n- Power source at capture: ${h.power_source}; battery ${h.battery_percent ?? 'unknown'}%\n\n## Native framework queries\n\n${h.native?`Core ML reports ${h.native.neural_engine_cores ?? "unknown"} Neural Engine cores. Metal device: ${h.native.metal_device}; unified memory: ${h.native.unified_memory}; Metal 3: ${h.native.metal3}. ProcessInfo reports ${h.native.logical_processors} logical processors and ${(h.native.physical_memory_bytes/1024**3).toFixed(0)} GiB physical memory. Metal recommended working set: ${(h.native.recommended_gpu_working_set_bytes/1024**3).toFixed(2)} GiB (a runtime budget, not dedicated VRAM).`:"Native framework query unavailable."}\n\n## Storage\n\n${d?`Internal ${d.model} ${d.type}; interface ${d.protocol}; filesystem ${d.filesystem}. APFS capacity ${(d.apfs_capacity_bytes/1e9).toFixed(2)} GB; shared-container free space ${(d.free_bytes/1e9).toFixed(2)} GB. SMART status: ${d.smart_status}. Capacity is the reported APFS volume/container capacity, not an independent raw NAND capacity measurement.`:'Storage details unavailable.'}\n\n## Published hardware specifications\n\n${h.published_specs?`Apple lists a ${h.published_specs.neural_engine_cores}-core Neural Engine and ${h.published_specs.memory_bandwidth_gb_s} GB/s unified-memory bandwidth for this model. These are specifications, not measurements from this experiment. [Apple technical specifications](${h.published_specs.source}).`:'No matched published specification attached.'}\n\n## Implications for this project\n\nThe CPU, GPU and Neural Engine share unified memory. Core ML routes supported operations according to the selected compute policy; CPU fallback remains possible. JavaScript runs the dashboard and orchestration, while native Swift executes the model through Core ML. The browser itself does not directly program the Neural Engine. NVIDIA CUDA/NVML cannot characterize this Apple GPU, so the earlier backend is retained separately for Linux/NVIDIA machines.\n\nThe benchmark uses a locally generated, deterministic four-layer convolution model with FP16 internal arithmetic and FP32 inputs/outputs. It is a synthetic inference workload, not GPT-2, training, or application-level AI quality evaluation. CPU and GPU selections here also mean Core ML policies, not isolated raw hardware peak throughput.\n\n## Measurement boundaries\n\nThe report does not measure device power, energy, Neural Engine utilization, physical memory bandwidth, sustained clock speed, thermal headroom or battery life. Core ML compute-plan preferences do not prove exclusive runtime hardware execution. No performance-per-watt claim is made. Battery operation, background applications, policy order and thermal conditions can affect timing. Record repeat experiments on AC power before treating differences as stable.\n\n## Provenance and privacy\n\nCollected locally with system_profiler hardware/display/memory/software/storage queries and pmset battery status. Serial numbers, platform UUIDs, provisioning IDs, volume UUIDs and user names are excluded from saved data. Published specifications are kept separate from observed fields.\n`;
}
export async function collectHardware() {
 const [{stdout:raw},{stdout:battery}]=await Promise.all([exec('system_profiler',['SPHardwareDataType','SPDisplaysDataType','SPMemoryDataType','SPSoftwareDataType','SPStorageDataType','-json'],{maxBuffer:8e6,timeout:60000}),exec('pmset',['-g','batt'],{timeout:10000})]);
 const h=sanitize(JSON.parse(raw),battery);
 try { const {stdout}=await exec(path.join(root,'build/hardware'),[],{timeout:15000});h.native=JSON.parse(stdout);h.metal_support=h.native.metal3?'Metal 3 supported':'Metal device available'; } catch(e) { h.native_query_error=e.message; }
 await mkdir(path.join(root,'data'),{recursive:true}); await mkdir(path.join(root,'reports'),{recursive:true});
 await writeFile(path.join(root,'data/hardware.json'),JSON.stringify(h,null,2)+'\n');
 await writeFile(path.join(root,'reports/HARDWARE.md'),hardwareMarkdown(h));return h;
}
if(process.argv[1]&&path.resolve(process.argv[1])===fileURLToPath(import.meta.url)) collectHardware().then(h=>console.log(`${h.chip}, ${h.memory}; saved sanitized hardware report`)).catch(e=>{console.error(e.message);process.exitCode=1;});
