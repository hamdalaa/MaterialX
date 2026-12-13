import {execFile} from 'node:child_process';
import {promisify} from 'node:util';
import {app} from './device.mjs';
const run=promisify(execFile);
export async function endpoints(){
 const {stdout}=await run('/bin/ps',['-axo','pid=,comm=']);
 const vm=stdout.trim().split('\n').find(l=>l.trim().endsWith(app+'/Contents/MacOS/avo-vmm'));
 if(!vm)throw Error('Android VM is stopped');
 const pid=vm.trim().split(/\s/)[0];
 const out=await run('/usr/sbin/lsof',['-nP','-a','-p',pid,'-i','-FPn'],{timeout:3000}).catch(e=>{if(e.code===1&&!e.stderr)return {stdout:''};throw e});
 let kind='';
 const peers=new Set();
 for(const line of out.stdout.split('\n')){
  if(line.startsWith('P'))kind=line.slice(1);
  if(line.startsWith('n')&&line.includes('->'))peers.add(kind+' '+line.split('->')[1]);
 }
 return [...peers];
}
export function recorder(){
 const events=[];
 let timer, busy=false,last=new Set(),generation=0;
 async function sample(){
  const n=generation;
  if(busy)return;
  busy=true;
  try{
   const next=new Set(await endpoints());
   if(generation!==n)return;
   const time=new Date().toISOString();
   for(const e of next)if(!last.has(e))events.push({time,peer:e,event:'seen'});
   for(const e of last)if(!next.has(e))events.push({time,peer:e,event:'gone'});
   last=next;
   if(events.length>2000)events.splice(0,events.length-2000);
  }finally{busy=false}
 }
 return async action=>{
  if(action==='on'&&!timer){await sample();timer=setInterval(()=>sample().catch(()=>{}),750)}
  if(action==='off'){clearInterval(timer);timer=null;last.clear();generation++}
  if(action==='clear'){events.length=0;last.clear();generation++}
  return {enabled:!!timer,count:events.length,events:action==='recent'?events.slice(-100):[]};
 };
}
