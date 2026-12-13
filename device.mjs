import {execFile} from 'node:child_process';
import {promisify} from 'node:util';
import {existsSync} from 'node:fs';
import {homedir} from 'node:os';
import {setTimeout as sleep} from 'node:timers/promises';
const exec=promisify(execFile);
export const app=homedir()+'/Applications/Avo.app';
const port='127.0.0.1:5867';
const runtime=homedir()+'/Library/Application Support/Avo Control/runtime/';
export const adbBin=existsSync(runtime+'adb')?runtime+'adb':(process.env.ADB || 'adb');
export const videoServer=existsSync(runtime+'scrcpy-server')?runtime+'scrcpy-server':(process.env.SCRCPY_SERVER_PATH || '/opt/homebrew/share/scrcpy/scrcpy-server');
const run=async (bin,args,options={})=>(await exec(bin,args,{maxBuffer:24*1024*1024,timeout:20000,...options})).stdout;
export const ctl=(...args)=>run(app+'/Contents/MacOS/avoctl',args,{timeout:150000});
// Only expose guest and rendering details to the dashboard and MCP clients.
export function deviceStatus({androidVersion,bootedAt,openDisplays,renderer,state}) {
 const {detail,mode,reason,requested}=renderer??{};
 return {androidVersion,bootedAt,openDisplays,state,renderer:{detail,mode,reason,requested}};
}
export const state=async()=>deviceStatus(JSON.parse(await ctl('status')));
export const config=async()=>JSON.parse(await ctl('config'));
export const adb=(...args)=>run(adbBin,['-s',port,...args]);
export const shell=async(...args)=>(await adb('shell',...args)).trim();
export const screenshot=(display)=>run(adbBin,['-s',port,'exec-out','screencap','-p',...(display?['-d',display]:[])],{encoding:'buffer'});
// Cache only a PID hint. Recheck both the listener and executable on every call.
let hint;
async function verifyOwner(){
 const flags=['-nP','-iTCP:5867','-sTCP:LISTEN','-Fp'];
 const executable=pid=>run('/bin/ps',['-p',pid,'-o','comm=']);
 const expected='/AvoDaemon.app/Contents/MacOS/AvoDaemon';
 if(hint){
  const pid=hint;
  const [owner,path]=await Promise.all([
   run('/usr/sbin/lsof',['-a','-p',pid,...flags]),executable(pid)
  ]).catch(()=>['','']);
  if(owner.startsWith('p'+pid+'\n')&&path.trim().endsWith(expected))return;
  hint=undefined;
 }
 const pid=(await run('/usr/sbin/lsof',flags)).match(/^p(\d+)$/m)?.[1];
 if(!pid||!(await executable(pid)).trim().endsWith(expected))throw Error("The emulator does not own the ADB listener");
 hint=pid;
}
export async function connect(){
 const [c]=await Promise.all([config(),verifyOwner()]);
 if(!c.adbEnabled||c.adbPort!==5867)throw Error("Enable local ADB support on port 5867");
 const ready=()=>shell('getprop','sys.boot_completed');
 const boot=await ready().catch(async()=>{
  await run(adbBin,['connect',port]);
  return ready();
 });
 if(boot!=='1')throw Error('Android is still starting');
}
export async function waitReady(ms=150000){
 const end=Date.now()+ms;
 let error;
 while(Date.now()<end){
  try{if((await state()).state==='running'){await connect();return}}catch(e){error=e}
  await sleep(1500);
 }
 throw error||Error("Android didn't finish booting");
}
export async function start(){
 let current;
 try{current=await state()}catch{
  await run('/usr/bin/open',[app]);
  for(let i=0;i<20&&!current;i++){
   await sleep(250);
   current=await state().catch(()=>null);
  }
  if(!current)throw Error('Emulator service unavailable');
 }
 if(current.state==='running'){
  try{await connect();return current}catch{ /* Android may still be starting */ }
 }else if(current.state!=='starting'){
  await ctl('start');
 }
 await waitReady();
 return state();
}
export async function rootStatus(){
 const [c,s]=await Promise.all([config(),state()]);
 const debugShell=s.state==='running'?/^uid=0\b/.test(await shell('su 0 id').catch(()=>'')):null;
 return {requested:c.rooted,android:s.state,debugShellRoot:debugShell,magisk:s.state==='running'?(await shell('pidof magiskd || true')).length>0:null};
}
export async function displays(){
 const [info,activities]=await Promise.all([shell('dumpsys display | grep mViewports'),shell('dumpsys activity activities | grep -E "^Display #|topResumedActivity="')]);
 const packages=new Map(activities.split(/^Display #/m).slice(1).map(t=>[t.match(/^\d+/)?.[0],t.match(/topResumedActivity=.*? u\d+ ([\w.]+)\//)?.[1]]));
 const line=info.split('\n').find(l=>l.includes('mViewports=['))||'';
 return [...line.matchAll(/isActive=true, displayId=(\d+), uniqueId='local:(\d+)'[^}]*?logicalFrame=Rect\(0, 0 - (\d+), (\d+)\)/g)].map(([,id,physical,width,height])=>({display:+id,package:packages.get(id),physical,width:+width,height:+height}));
}

export async function recoveryStatus(){
 const file=homedir()+'/Library/Application Support/Avo Control/recovery.py';
 const status=JSON.parse(await run('/usr/bin/python3',['-I',file,'status'],{timeout:30000}));
 const service=await run('/bin/launchctl',['print','gui/'+process.getuid()+'/local.avo.recovery']).catch(()=>'');
 return {...status,watcherRunning:/^\s*state = running$/m.test(service)};
}
export const rawScreen=physical=>run(adbBin,['-s',port,'exec-out','screencap','-d',physical],{encoding:'buffer'});
