import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile,readdir} from 'node:fs/promises';
import path from 'node:path';
import {sanitize,root} from '../scripts/hardware.js';
import {createApp} from '../server.js';

test('hardware report excludes machine and personal identifiers',()=>{
 const raw={SPHardwareDataType:[{chip_type:'Apple M4',machine_model:'Mac16,1',serial_number:'SECRET',platform_UUID:'SECRET',provisioning_UDID:'SECRET'}],SPSoftwareDataType:[{user_name:'SECRET'}],SPStorageDataType:[{mount_point:'/',volume_uuid:'SECRET',physical_drive:{device_name:'disk',is_internal_disk:'yes'}}]};
 const s=JSON.stringify(sanitize(raw));assert.ok(!s.includes('SECRET'));assert.ok(!s.includes('serial'));assert.equal(sanitize(raw).published_specs.neural_engine_cores,16);
});
test('unrecognized Mac is not assigned M4 published specs',()=>assert.equal(sanitize({}).published_specs,null));
test('all measured policies contain complete raw samples and checked outputs',async()=>{
 const b=JSON.parse(await readFile(path.join(root,'data/benchmark.json'),'utf8'));assert.equal(b.status,'completed');assert.equal(b.results.length,4);assert.equal(b.energy_measured,false);
 for(const r of b.results){const values=r.trials.flatMap(t=>t.samples_ms);assert.equal(values.length,150);assert.ok(values.every(v=>Number.isFinite(v)&&v>0));assert.equal(r.accuracy.passed,true);assert.equal(r.accuracy.elements_checked,131072);assert.ok(r.p95_ms>=r.median_ms);const mean=values.reduce((a,v)=>a+v,0)/values.length;assert.ok(Math.abs(1000/mean-r.predictions_per_second)<1e-6);}
});
test('active project has no Jupyter notebook files',async()=>{
 async function walk(dir){for(const e of await readdir(dir,{withFileTypes:true})){if(['.git','.venv','build','.swift-cache'].includes(e.name))continue;if(e.isDirectory())await walk(path.join(dir,e.name));else assert.ok(!e.name.endsWith('.ipynb'),e.name);}}await walk(root);
});
async function withServer(fn,runner=async()=>{}){const server=createApp({runner});await new Promise(r=>server.listen(0,'127.0.0.1',r));const url=`http://127.0.0.1:${server.address().port}`;try{await fn(url);}finally{server.closeAllConnections();await new Promise(r=>server.close(r));}}
test('dashboard and saved experiment are served',()=>withServer(async url=>{const p=await fetch(url);assert.equal(p.status,200);assert.match(await p.text(),/Four compute policies/);const d=await (await fetch(url+'/api/data')).json();assert.equal(d.benchmark.results.length,4);}));
test('private and traversal paths are not served',()=>withServer(async url=>{for(const route of ['/server.js','/data/runs','/%2e%2e/package.json'])assert.equal((await fetch(url+route)).status,404);}));
test('cross-origin benchmark requests are blocked',()=>withServer(async url=>{assert.equal((await fetch(url+'/api/run',{method:'POST',headers:{Origin:'http://evil.test','Content-Type':'application/json'}})).status,403);}));
test('overlapping runs rejected and completion recorded',async()=>{let done;const runner=()=>new Promise(r=>{done=r;});await withServer(async url=>{const options={method:'POST',headers:{Origin:url,'Content-Type':'application/json'}};assert.equal((await fetch(url+'/api/run',options)).status,202);assert.equal((await fetch(url+'/api/run',options)).status,409);done();await new Promise(r=>setTimeout(r,10));assert.equal((await (await fetch(url+'/api/status')).json()).status,'completed');},runner);});
test('benchmark failures are surfaced',()=>withServer(async url=>{await fetch(url+'/api/run',{method:'POST',headers:{Origin:url,'Content-Type':'application/json'}});await new Promise(r=>setTimeout(r,10));const s=await (await fetch(url+'/api/status')).json();assert.equal(s.status,'failed');assert.match(s.log,/test failure/);},async()=>{throw Error('test failure');}));
test('model specification, weights and native source match recorded hashes',async()=>{
 const {createHash}=await import('node:crypto');const b=JSON.parse(await readFile(path.join(root,'data/benchmark.json'),'utf8'));
 for(const [file,key] of [['native/Benchmark.swift','source_sha256'],['models/ConvWorkload.mlpackage/Data/com.apple.CoreML/model.mlmodel','model_sha256'],['models/ConvWorkload.mlpackage/Data/com.apple.CoreML/weights/weight.bin','weights_sha256']])assert.equal(createHash('sha256').update(await readFile(path.join(root,file))).digest('hex'),b[key]);
});
test('preserved course files match the original migration checksums',async()=>{
 const {createHash}=await import('node:crypto');const m=JSON.parse(await readFile(path.join(root,'reports/MIGRATION.json'),'utf8'));assert.equal(m.files.length,28);
 for(const f of m.files){const content=await readFile(path.join(root,f.destination));if(f.migration==='byte-for-byte copy')assert.equal(createHash('sha256').update(content).digest('hex'),f.original_sha256,f.original);else assert.ok(content.length>0);}
});
test('FPGA simulation is labeled and binary download matches build hash',()=>withServer(async url=>{
 const d=await (await fetch(url+'/api/data')).json();assert.ok(['RTL simulation','hardware'].includes(d.fpga.provenance));const fixture=JSON.parse(await readFile(path.join(root,'data/icebreaker-simulation.json'),'utf8'));
 assert.equal(d.fpga.board,'iCEBreaker V1.1a');assert.equal(d.fpga.results.length,3);for(const r of d.fpga.results){assert.equal(r.energy_j,null);assert.equal(r.correct,true);}
 const {createHash}=await import('node:crypto');const response=await fetch(url+'/icebreaker-v1.1a-dvi12.bin');assert.equal(response.status,200);
 assert.equal(createHash('sha256').update(Buffer.from(await response.arrayBuffer())).digest('hex'),fixture.build.bitstream_sha256);
 assert.equal((await fetch(url+'/reports/fpga.md')).status,200);
}));
test('active iCEBreaker build matches all RTL and pin constraints',async()=>{
 const {createHash}=await import('node:crypto');const build=JSON.parse(await readFile(path.join(root,'reports/ICEBREAKER-BUILD.json'),'utf8'));
 for(const [name,hash] of Object.entries(build.source_sha256)) assert.equal(createHash('sha256').update(await readFile(path.join(root,'backends/icebreaker',name))).digest('hex'),hash,name);
 assert.equal(build.device,'iCE40UP5K-SG48');assert.equal(build.clock_hz,25125000);
 for(const c of Object.values(build.timing)) assert.ok(c.achieved>=c.constraint);
});
