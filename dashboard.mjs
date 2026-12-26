import {tones,patterns} from './web/themes.js';
import {createServer} from 'node:http';
import {randomBytes} from 'node:crypto';
import {readFile,writeFile,mkdir,unlink,stat,rename} from 'node:fs/promises';
import {createWriteStream} from 'node:fs';
import {pipeline} from 'node:stream/promises';
import {homedir} from 'node:os';
import {fileURLToPath} from 'node:url';
import {execFile,spawn} from 'node:child_process';
import {promisify} from 'node:util';
import {Client} from '@modelcontextprotocol/sdk/client/index.js';
import {StdioClientTransport} from '@modelcontextprotocol/sdk/client/stdio.js';
import {connect,ctl,config,state,displays,rootStatus} from './device.mjs';
import {stream} from './live.mjs';
import {preview} from './preview.mjs';
const exec=promisify(execFile);
const base=fileURLToPath(new URL('.',import.meta.url));
process.chdir(base);
process.umask(0o077);
const user=homedir()+'/Library/Application Support/Avo Control';
const app=homedir()+'/Library/Application Support/Avo';
await mkdir(base+'lab',{recursive:true,mode:0o700});
await mkdir(user,{recursive:true,mode:0o700});

const keyFile=user+'/dashboard.key';
try{await writeFile(keyFile,randomBytes(32).toString('hex'),{flag:'wx',mode:0o600})}catch(e){if(e.code!=='EEXIST')throw e}
const key=await readFile(keyFile,'utf8');
if(!/^[a-f0-9]{64}$/.test(key))throw Error('Invalid local key');
const mcp=new Client({name:'materialx-dashboard',version:'1.0.2'});
await mcp.connect(new StdioClientTransport({command:process.execPath,args:[base+'server.mjs']}));
mcp.onclose=()=>process.exit(1);
const {tools}=await mcp.listTools();
const allowed=new Set(tools.map(t=>t.name));
const isPackage=s=>typeof s==='string'&&/^[a-zA-Z0-9_.]{1,220}$/.test(s);
const files={'/themes.js':['web/themes.js','text/javascript'],'/':['web/index.html','text/html'],'/app.js':['web/app.js','text/javascript'],'/style.css':['web/style.css','text/css'],'/mark.svg':['web/mark.svg','image/svg+xml']};
files['/video-packets.js']=['web/video-packets.js','text/javascript'];
// Only bundled font files and the icon map are served from the asset directory.
for(const name of ['google-sans-flex.woff2','material-symbols-rounded.woff2','symbols.json']){
 files['/assets/'+name]=['web/assets/'+name,name.endsWith('.woff2')?'font/woff2':'application/json'];
}
const stats=[];
let sampling=false;
async function sample(){
 if(sampling)return;
 sampling=true;
 try{
  const {stdout}=await exec('/bin/ps',['-axo','%cpu=,rss=,comm='],{timeout:2500,maxBuffer:4*1024*1024});
  const line=stdout.split('\n').find(s=>s.endsWith('/Avo.app/Contents/MacOS/avo-vmm'));
  if(!line){stats.length=0;return}
  const [cpu,rss]=line.trim().split(/\s+/).map(Number);
  stats.push([cpu,rss/1024]);if(stats.length>31)stats.shift();
 }catch{}finally{sampling=false}
}
await sample();setInterval(sample,3500).unref();
let job='';
const frames=new Map();
const log=[];
const logAction=(name,ok)=>{log.unshift({at:Date.now(),name,ok});log.splice(30)};
const command=async(file,args)=>exec(file,args,{timeout:310000,maxBuffer:1024*1024});
// Desk and the paired dashboard share only presentation preferences.
const preferenceFile=user+'/desk-ui.json';
let preferences=await readFile(preferenceFile,'utf8').then(JSON.parse).catch(()=>({}));
let saving=Promise.resolve();
function updatePreferences(patch){
 const valid={
  pattern:v=>patterns.includes(v),
  tone:v=>tones.includes(v),
  dark:v=>typeof v==='boolean',
  pins:v=>Array.isArray(v)&&v.length<=3&&v.every(isPackage),
  stars:v=>Array.isArray(v)&&v.length<=allowed.size&&v.every(k=>typeof k==='string'&&allowed.has('avo_'+k))
 };
 for(const [k,v] of Object.entries(patch)){
  if(!Object.hasOwn(valid,k)||!valid[k](v))throw Error('Invalid display preference');
 }
 const run=saving.then(async()=>{
  const next={...preferences,...patch};
  await writeFile(preferenceFile+'.tmp',JSON.stringify(next),{mode:0o600});
  await rename(preferenceFile+'.tmp',preferenceFile);
  preferences=next;
  return next;
 });
 saving=run.catch(()=>{});
 return run;
}
async function machine(){
 const [s,c,storage,apps,checkpoints]=await Promise.all([state(),config(),ctl('storage'),ctl('apps'),ctl('checkpoints')]);
 const [cpu,mem]=stats.at(-1)||[null,null],rss=mem==null?null:mem*1024;
 const id=JSON.parse(storage).data.id.toLowerCase();
 const list=apps.trim().split('\n').map(l=>l.split('\t')).filter(([p])=>isPackage(p));
 let views=[],root=null;
 if(s.state==='running'&&!job){
  try{await connect();[views,root]=await Promise.all([displays(),rootStatus()])}catch{}
 }
 return {s,id,stats,preferences,name:'MaterialX',cores:c.cpuCount,ram:c.memoryMiB,fps:c.fpsLimit,wifi:c.wifiEnabled,speed:c.networkSpeed,root,cpu,rss,views,apps:list,points:JSON.parse(checkpoints).checkpoints,job,log};
}
async function manage(a){
 if(job)throw Error('A device change is already in progress');
 if(a.confirm!==a.command)throw Error('Confirmation required');
 job=a.command;
 try{
  switch(a.command){
   case 'root on':case 'root off':await command(process.execPath,['root.mjs',a.command.split(' ')[1]]);break;
   case 'restart':await command('/usr/bin/python3',['-I',user+'/recovery.py','restart']);break;
   case 'stop':await ctl('checkpoints','create','Before dashboard stop');await ctl('stop');break;
   case 'restore':{
    if(typeof a.id!=='string'||!JSON.parse(await ctl('checkpoints')).checkpoints.some(p=>p.id===a.id))throw Error('Select an existing checkpoint');
    await ctl('checkpoints','restore',a.id);break;
   }
   case 'mirror':{
    await connect();
    const mirror=spawn('scrcpy',['-s','127.0.0.1:5867','--no-audio','--no-clipboard-autosync'],{stdio:'ignore',detached:true});
    await new Promise((resolve,reject)=>mirror.once('error',reject).once('spawn',resolve));
    mirror.unref();
    break;
   }
   case 'install':{
    const path=await apkPath(a.file);
    const info=await call('avo_apk_signature',{file:a.file});
    if(!info.verified)throw Error('Signature verification failed');
    await ctl('install',path);break;
   }
   default:throw Error('Unknown operation');
  }
  return {done:true};
 }finally{job=''}
}
async function apkPath(name){
 if(typeof name!=='string'||name.length>130||!(/^[a-zA-Z0-9][a-zA-Z0-9_ .-]*\.apk$/).test(name))throw Error('Invalid APK filename');
 const {lstat}=await import('node:fs/promises');
 if(!(await lstat('lab')).isDirectory())throw Error('Invalid lab');
 return base+'lab/'+name;
}
async function call(name,args={}){
 if(!allowed.has(name))throw Error('Unknown tool');
 const res=await mcp.callTool({name,arguments:args},undefined,{timeout:310000});
 const item=res.content[0];
 if(res.isError)throw Error(item.text?.slice(0,350)||'Tool failed');
 if(item.type==='image')return {png:item.data};
 let value=JSON.parse(item.text);
 if(typeof value==='string'&&/^[{[]/.test(value)){try{value=JSON.parse(value)}catch{}}
 return value;
}
async function route(path,a){
 if(path==='/machine')return machine();
 if(path==='/preferences')return updatePreferences(a);
 if(path==='/tools')return tools;
 if(path==='/frame'){
  if(job)throw Error('Device busy');
  // Multiple dashboard tabs can share the same in-flight image, never a stale one.
  if(!Number.isInteger(a.display)||a.display<0||a.display>65535)throw Error('Invalid display');
  if(!frames.has(a.display)){
   if(frames.size>=3)throw Error('Device busy');
   const fetchFrame=async()=>{
    await connect();
    const d=(await displays()).find(d=>d.display===a.display);
    if(!d)throw Error('Display closed');
    const data=await preview(d.physical);
    if(data.readUInt32BE()!==0x89504e47)throw Error('Screen unavailable');
    return data;
   };
   frames.set(a.display,fetchFrame().finally(()=>frames.delete(a.display)));
  }
  return frames.get(a.display);
 }
 if(path==='/icon'&&isPackage(a.pkg))return readFile(app+'/icons/'+a.pkg+'.png');
 if(path==='/command'||path==='/call'){
  const name=path==='/command'?a.command:a.name;
  if(typeof name!=='string'||name.length>60)throw Error('Invalid operation');
  try{
   const value=path==='/command'?await manage(a):await call(name,a.args);
   if(!['avo_network','avo_tap','avo_swipe','avo_key'].includes(name)||a.args?.action==='on'||a.args?.action==='off')logAction(name,true);
   return value;
  }catch(e){logAction(name,false);throw e}
 }
 throw Error('Invalid request');
}
const server=createServer(async(req,res)=>{
 res.setHeader('Cache-Control','no-store');
 res.setHeader('X-Content-Type-Options','nosniff');
 res.setHeader('Referrer-Policy','no-referrer');
 res.setHeader('Content-Security-Policy',"default-src 'self'; img-src 'self' blob: data:; style-src 'self' 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'; object-src 'none'");
 const send=(code,obj,mime='application/json')=>{res.writeHead(code,{'Content-Type':mime});res.end(Buffer.isBuffer(obj)?obj:JSON.stringify(obj))};
 try{
  const host='127.0.0.1:'+server.address().port;
  if(req.headers.host!==host)return send(403,{error:'Invalid host'});
  const path=req.url;
  if(req.method==='GET'){

   if(!Object.hasOwn(files,path))return send(404,{error:'Not found'});
   const [file,mime]=files[path];return send(200,await readFile(file),mime);
  }
  if(req.method!=='POST'||req.headers.origin!=='http://'+host)return send(403,{error:'Local access only'});
  if(path!=='/pair'&&req.headers.authorization!=='Bearer '+key)return send(401,{error:'Open the Dashboard shortcut to connect.'});
  if(path==='/upload'){
   const n=Number(req.headers['content-length']);
   if(!Number.isInteger(n)||n<22||n>512*1024**2)throw Error('APK must be at most 512 MiB');
   const file=decodeURIComponent(req.headers['x-file']||'');
   const dest=await apkPath(file);
   const tmp=dest+'.'+randomBytes(12).toString('hex')+'.partial';
   try{
    await pipeline(req,createWriteStream(tmp,{flags:'wx'}));
    if((await stat(tmp)).size!==n)throw Error('Upload incomplete');
    const {link}=await import('node:fs/promises');
    await link(tmp,dest);
   }finally{await unlink(tmp).catch(()=>{})}
   return send(200,{file});
  }
  if(req.headers['content-type']!=='application/json')return send(415,{error:'Expected JSON'});
  let body='';
  for await(const chunk of req){body+=chunk;if(body.length>32768)throw Error('Request too large')}
  const a=JSON.parse(body);
  if(!a||typeof a!=="object"||Array.isArray(a))throw Error("Invalid request body");
  if(path==='/pair'){
   const p=user+'/dashboard.pair';
   if(typeof a.code!=='string'||!/^[a-f0-9]{64}$/.test(a.code)||Date.now()-(await stat(p)).mtimeMs>60000||a.code!==await readFile(p,'utf8'))return send(403,{error:'Pairing expired'});
   await unlink(p);
   return send(200,{key});
  }
  if(path==='/live'&&!job)return await stream(a.display,res,a.sharp);
  const value=await route(path,a);
  send(200,value,Buffer.isBuffer(value)?'image/png':'application/json');
 }catch(e){
  const error=e.code==='EEXIST'?'Filename already in use':e.code?'Operation unavailable. Check Android and the local service.':e.message.slice(0,350);
  if(!res.headersSent)send(400,{error});
 }
});
// Integration tests get a private ephemeral port in a forked process.
server.listen(process.send ? 0 : 8498,'127.0.0.1',()=>process.send?.(server.address().port));
