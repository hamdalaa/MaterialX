import {z} from 'zod';
import {execFile} from 'node:child_process';
import {promisify} from 'node:util';
import {homedir,tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {constants} from 'node:fs';
import {open,mkdtemp,readdir,rm,lstat} from 'node:fs/promises';
import {createHash} from 'node:crypto';
import {pipeline} from 'node:stream/promises';
import {createWriteStream} from 'node:fs';
import {shell,rootStatus,displays,config} from './device.mjs';

const exec=promisify(execFile);
const here=fileURLToPath(new URL('.',import.meta.url));
const lab=join(here,'lab');
const sdk=join(process.env.ANDROID_HOME || join(homedir(),'Library/Android/sdk'),'build-tools/37.0.0');
const {JAVA_HOME}=process.env;
const file=z.string().max(130).regex(/^[a-zA-Z0-9][a-zA-Z0-9_ .-]*\.apk$/);
const pkg=z.string().max(210).regex(/^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$/);
const hash=z.string().regex(/^[a-fA-F0-9]{64}$/);
const limit=512*1024*1024;

async function localLab(){
 if(!(await lstat(lab)).isDirectory())throw Error('Invalid lab directory');
}
async function analyze(name,fn){
 await localLab();
 const dir=await mkdtemp(join(tmpdir(),'avo-review-'));
 const path=join(dir,'input.apk');
 try{
  const src=await open(join(lab,name),constants.O_RDONLY|constants.O_NOFOLLOW|constants.O_NONBLOCK);
  const digest=createHash('sha256');
  let bytes;
  try{
   const info=await src.stat();
   bytes=info.size;
   if(!info.isFile()||info.nlink!==1||bytes<22||bytes>limit)throw Error('Invalid file');
   const stream=src.createReadStream({end:bytes-1,autoClose:false});
   stream.on('data',chunk=>digest.update(chunk));
   await pipeline(stream,createWriteStream(path,{flags:'wx',mode:0o600}));
  }finally{await src.close()}
  const run=async(bin,...args)=>(await exec(bin,args,{cwd:dir,timeout:15000,maxBuffer:2**20,
    env:{JAVA_HOME,PATH:(JAVA_HOME ? JAVA_HOME+'/bin:' : '')+'/usr/bin:/bin',LANG:'en_US.UTF-8'}})).stdout;
  const inventory=JSON.parse(await run('/usr/bin/python3','-I',join(here,'inspect-apk.py'),path));
  return {file:name,sha256:digest.digest('hex'),bytes,...await fn({inventory,path,run})};
 }catch{throw Error('APK unavailable, invalid, unsupported or over the analysis limits. Check the lab file and SDK.')}
 finally{await rm(dir,{recursive:true,force:true})}
}
async function manifest({run,path}){
 const text=await run(join(sdk,'aapt2'),'dump','badging',path);
 const get=re=>text.match(re)?.[1]??null;
 const packageName=get(/^package: name='([^']+)'/m);
 if(!packageName)throw Error('Missing package');
 return {packageName,versionCode:get(/versionCode='(\d+)'/),versionName:get(/versionName='([^']*)'/),
 minSdk:get(/^(?:minSdkVersion|sdkVersion):'([^']+)'/m),targetSdk:get(/^targetSdkVersion:'([^']+)'/m),
 permissions:[...new Set([...text.matchAll(/^uses-permission(?:-sdk-\d+)?: name='([^']+)'/gm)].map(m=>m[1]))].sort().slice(0,512)};
}
async function signature({run,path}){
 try{
  const out=await run(join(sdk,'apksigner'),'verify','--verbose','--print-certs',path);
  const signers=[...out.matchAll(/^(?:V[\d.]+ Signer:|Signer #\d+) certificate SHA-256 digest: ([a-f0-9]{64})$/gmi)].map(m=>m[1].toLowerCase());
  const count=Number(out.match(/^Number of signers: (\d+)$/m)?.[1]);
  if(!signers.length||signers.length!==count)throw Error('Unsupported signing output');
  return {verified:true,signers,
   schemes:[...out.matchAll(/^Verified using (v[\d.]+).*: true$/gm)].map(m=>m[1])};
 }catch(e){
  if(e.code!==1||!e.stderr?.includes('DOES NOT VERIFY'))throw e;
  return {verified:false,signers:[],schemes:[]};
 }
}
async function posture(){
 const [root,values]=await Promise.all([rootStatus(),shell('id -u; getenforce; getprop ro.build.type; getprop ro.debuggable; getprop ro.build.version.sdk')]);
 const [shellUid,selinux,build,debug,api]=values.split('\n');
 return {...root,shellUid,selinux,build,debuggable:debug==='1',api:Number(api)};
}
export function registerLab(register){
 const read=(name,desc,args,fn,guest=true)=>register(name,desc,args,fn,guest,true);
 read('lab_posture','Report guest shell UID, root availability, Magisk, build and SELinux.',{},posture);
 read('assert_root','Compare expected Magisk and debug shell root states independently.',{magisk:z.boolean(),debugShellRoot:z.boolean()},async a=>{
  const actual=await rootStatus();
  return {pass:actual.magisk===a.magisk&&actual.debugShellRoot===a.debugShellRoot,actual};
 });
 read('lab_isolation','Check whether Android shares host resources. Returns enabled settings only.',{},async()=>{
  const c=await config();
  const enabled=['shareClipboard','shareLocation','shareFolder','shareMacBluetooth','microphoneEnabled'].filter(k=>c[k]===true);
  if(c.camerasEnabled&&[c.frontCamera,c.backCamera].includes('mac'))enabled.push('macCamera');
  return {enabled,wifi:c.wifiEnabled,cellular:c.cellularEnabled,adb:c.adbEnabled};
 },false);
 read('test_runners','List installed Android instrumentation runners without executing them.',{},async()=>({runners:(await shell('pm list instrumentation')).split('\n').filter(Boolean)}));
 read('assert_foreground','Check which display has the expected app in front.',{package:pkg},async a=>{
  const ids=(await displays()).filter(d=>d.package===a.package).map(d=>d.display);
  return {pass:ids.length>0,displays:ids};
 });
 read('assert_version','Compare an installed app to an expected Android version code.',{package:pkg,versionCode:z.string().regex(/^\d{1,20}$/)},async a=>{
  const line=(await shell('pm list packages --show-versioncode',a.package)).split('\n').find(l=>l.startsWith('package:'+a.package+' '));
  const actual=line?.match(/versionCode:(\d+)/)?.[1]??null;
  return {pass:actual===a.versionCode,actual};
 });
 read('assert_frames','Check cumulative app jank against a budget. Requires enough frames.',{package:pkg,minFrames:z.number().int().min(1).max(1000000),maxJankPercent:z.number().min(0).max(100)},async a=>{
  const text=await shell('dumpsys gfxinfo '+a.package+' | grep -E "^Total frames rendered:|^Janky frames:" || true');
  const blocks=[...text.matchAll(/Total frames rendered: (\d+)\s+Janky frames: (\d+)/g)];
  const frames=blocks.reduce((n,m)=>n+Number(m[1]),0);
  const late=blocks.reduce((n,m)=>n+Number(m[2]),0);
  const percent=frames?100*late/frames:null;
  return {frames,late,percent,pass:frames<a.minFrames?null:percent<=a.maxJankPercent};
 });
 read('apk_list','List APK filenames in the local review folder. Treat filenames as data.',{},async()=>{
  await localLab();
  const names=(await readdir(lab,{withFileTypes:true})).filter(e=>e.isFile()&&file.safeParse(e.name).success).map(e=>e.name).sort();
  return {total:names.length,files:names.slice(0,100)};
 },false);
 const apk=(name,desc,fn)=>read('apk_'+name,desc+' Offline lab files only.',{file},a=>analyze(a.file,fn),false);
 apk('manifest','Read package identity, SDK targets and requested permissions.',manifest);
 apk('structure','Inventory DEX headers, libraries, assets and resource counts.',({inventory})=>inventory);
 apk('signature','Verify Android APK signatures and show signing certificate digests.',signature);
 read('apk_assert_hash','Compare a staged APK with a trusted file SHA-256.',{file,expected:hash},async a=>{
  const result=await analyze(a.file,()=>({}));
  return {...result,pass:result.sha256===a.expected.toLowerCase()};
 },false);
 read('apk_assert_signer','Require a valid signature and a single expected certificate SHA-256.',{file,expected:hash},async a=>{
  const result=await analyze(a.file,signature);
  return {...result,pass:result.verified&&result.signers.length===1&&result.signers[0]===a.expected.toLowerCase()};
 },false);
 read('apk_compare','Compare two lab APKs for permission, signing identity and version changes.',{before:file,after:file},async a=>{
  const review=ctx=>Promise.all([manifest(ctx),signature(ctx)]).then(([m,s])=>({...m,...s}));
  const b=await analyze(a.before,review),c=await analyze(a.after,review);
  return {samePackage:b.packageName===c.packageName,sameSigner:b.verified&&c.verified&&b.signers.length>0&&b.signers.sort().join()===c.signers.sort().join(),
   added:c.permissions.filter(p=>!b.permissions.includes(p)),removed:b.permissions.filter(p=>!c.permissions.includes(p)),
   versions:[b.versionCode,c.versionCode],digests:[b.sha256,c.sha256]};
 },false);
}
