import http from 'node:http';
import {readFile} from 'node:fs/promises';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {root} from './scripts/hardware.js';
import {runBenchmark} from './scripts/run-benchmark.js';
const files=new Map([['/','dashboard/index.html'],['/app.js','dashboard/app.js'],['/styles.css','dashboard/styles.css'],['/reports/hardware.md','reports/HARDWARE.md'],['/reports/project.md','README.md'],['/reports/fpga.md','reports/ICEBREAKER.md'],['/cu-v2-25mhz.bin','backends/alchitry-cu/bin/cu-v2-25mhz.bin'],['/icebreaker-v1.1a-dvi12.bin','backends/icebreaker/bin/icebreaker-v1.1a-dvi12.bin']]);
const types={'.html':'text/html','.js':'text/javascript','.css':'text/css','.md':'text/markdown','.bin':'application/octet-stream'};
export function createApp({runner=runBenchmark}={}) {
 let job={status:'idle',log:''};
 return http.createServer(async(req,res)=>{
  res.setHeader('X-Content-Type-Options','nosniff');res.setHeader('Cache-Control','no-store');
  res.setHeader('Content-Security-Policy',"default-src 'self'; script-src 'self'; style-src 'self'; connect-src 'self'; img-src 'self' data:; frame-ancestors 'none'");
  const send=(code,data)=>{res.writeHead(code,{'Content-Type':'application/json'});res.end(JSON.stringify(data));};
  const expected=`127.0.0.1:${req.socket.localPort}`;
  if(req.headers.host!==expected) return send(403,{error:'Use the printed loopback URL'});
  const url=new URL(req.url,`http://${expected}`);
  try {
   if(url.pathname==='/api/status'&&req.method==='GET') return send(200,job);
   if(url.pathname==='/api/run'&&req.method==='POST') {
    if(req.headers.origin!==`http://${expected}`||req.headers['content-type']!=='application/json') return send(403,{error:'Same-origin JSON request required'});
    if(job.status==='running') return send(409,{error:'A benchmark is already running'});
    job={status:'running',log:'Starting native Core ML benchmark…\n'};
    runner(s=>{job.log=(job.log+s).slice(-8000);}).then(()=>{job.status='completed';}).catch(e=>{job.status='failed';job.log+=e.message;});
    return send(202,{status:'running'});
   }
   if(req.method!=='GET') return send(405,{error:'Method not allowed'});
   if(url.pathname==='/api/data') {
    const load=async name=>{try{return JSON.parse(await readFile(path.join(root,'data',name),'utf8'));}catch(e){if(e.code==='ENOENT')return null;throw e;}};
    return send(200,{hardware:await load('hardware.json'),benchmark:await load('benchmark.json'),fpga:await load('icebreaker.json')??await load('icebreaker-simulation.json')});
   }
   const file=files.get(url.pathname);if(!file)return send(404,{error:'Not found'});
   const body=await readFile(path.join(root,file));res.writeHead(200,{'Content-Type':`${types[path.extname(file)]}; charset=utf-8`});res.end(body);
  }catch(e){send(500,{error:e.message});}
 });
}
if(process.argv[1]&&path.resolve(process.argv[1])===fileURLToPath(import.meta.url)) {
 const server=createApp();const port=Number(process.env.PORT??4173);
 server.listen(port,'127.0.0.1',()=>console.log(`Mac Performance Lab: http://127.0.0.1:${server.address().port}`));
 server.on('error',e=>{console.error(e.message);process.exitCode=1;});
}
