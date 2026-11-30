import {spawn} from 'node:child_process';
import {mkdir,readFile,writeFile,copyFile} from 'node:fs/promises';
import {createHash} from 'node:crypto';
import {fileURLToPath} from 'node:url';
import path from 'node:path';
import {root,collectHardware} from './hardware.js';
export async function runBenchmark(onLog=()=>{}) {
 const id=new Date().toISOString().replaceAll(':','-');
 const folder=path.join(root,'data/runs',id);await mkdir(folder,{recursive:true});
 let log='';
 try {
  const hardware=await collectHardware();
  await writeFile(path.join(folder,'hardware.json'),JSON.stringify(hardware,null,2));
  const output=path.join(folder,'benchmark.json');
  await new Promise((resolve,reject)=>{
   const child=spawn(path.join(root,'build/benchmark'),[path.join(root,'models/ConvWorkload.mlpackage'),output],{stdio:['ignore','pipe','pipe']});
   const timer=setTimeout(()=>{child.kill('SIGKILL');reject(new Error('Benchmark timed out after 180 seconds'));},180000);
   child.on('error',e=>{clearTimeout(timer);reject(e);});
   child.stderr.on('data',b=>{log+=b;onLog(String(b));});child.stdout.on('data',b=>{log+=b;});
   child.on('close',code=>{clearTimeout(timer);code===0?resolve():reject(new Error(`Native benchmark exited ${code}; see run log`));});
  });
  const result=JSON.parse(await readFile(output,'utf8'));
  result.run_id=id; result.hardware=hardware;
  result.source_sha256=createHash('sha256').update(await readFile(path.join(root,'native/Benchmark.swift'))).digest('hex');
  result.model_sha256=createHash('sha256').update(await readFile(path.join(root,'models/ConvWorkload.mlpackage/Data/com.apple.CoreML/model.mlmodel'))).digest('hex');
  result.weights_sha256=createHash('sha256').update(await readFile(path.join(root,'models/ConvWorkload.mlpackage/Data/com.apple.CoreML/weights/weight.bin'))).digest('hex');
  result.model=JSON.parse(await readFile(path.join(root,'models/model-info.json'),'utf8'));
  await writeFile(output,JSON.stringify(result,null,2));
  await copyFile(output,path.join(root,'data/benchmark.json'));
  await writeFile(path.join(folder,'run.log'),log);
  return result;
 } catch(e) {await writeFile(path.join(folder,'failure.json'),JSON.stringify({status:'failed',error:e.message},null,2));await writeFile(path.join(folder,'run.log'),log);throw e;}
}
if(process.argv[1]&&path.resolve(process.argv[1])===fileURLToPath(import.meta.url)) runBenchmark(s=>process.stderr.write(s)).then(r=>console.log(`Saved ${r.results.length} measured policies`)).catch(e=>{console.error(e.message);process.exitCode=1;});
