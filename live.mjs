// Stream only video from the installed scrcpy server. No additional host listeners.
import {spawn} from 'node:child_process';
import {randomInt} from 'node:crypto';
import {createConnection} from 'node:net';
import {once} from 'node:events';
import {setTimeout as sleep} from 'node:timers/promises';
import {connect,displays,adb,shell,adbBin,videoServer} from './device.mjs';


let active=0;

// Request the private scrcpy socket through the same ADB transport verified by connect().
async function channel(id,signal){
 const sock=createConnection({host:'127.0.0.1',port:5037,signal});
 sock.on('error',()=>{});
 sock.setTimeout(1500,()=>sock.destroy());
 try{
  await once(sock,'connect');
  for(const cmd of ['host:transport:127.0.0.1:5867','localabstract:scrcpy_'+id]){
   sock.write(cmd.length.toString(16).padStart(4,'0')+cmd);
   let code;
   while(!(code=sock.read(4))){
    if(sock.destroyed||sock.readableEnded)throw Error('Socket closed');
    await new Promise((resolve,reject)=>{
     const ready=()=>{clear();resolve()};
     const fail=()=>{clear();reject(Error('Socket closed'))};
     const clear=()=>{sock.off('readable',ready);sock.off('close',fail);sock.off('error',fail)};
     sock.once('readable',ready);sock.once('close',fail);sock.once('error',fail);
    });
   }
   if(code.toString()!=='OKAY')throw Error('Waiting for display');
  }
  sock.setTimeout(0);
  return sock;
 }catch(e){sock.destroy();throw e}
}

export async function stream(display,res,sharp=false,input=null){
 if(!Number.isInteger(display)||display<0||display>65535||active>=3)throw Error('Stream unavailable');
 active++;
 const maxSize=sharp===true?1920:1280;
 const session=randomInt(1,0x80000000).toString(16).padStart(8,'0');
 const jar='/data/local/tmp/avo-live-'+session+'.jar';
 const controller=new AbortController();
 const stop=()=>controller.abort();
 res.once('close',stop);
 let child,sock,control,uploaded=false,pid;
 input?.once("end",stop);
 input?.resume();
 try{
  await connect();
  const d=(await displays()).find(d=>d.display===display);
  if(!d||res.destroyed)throw Error('Display unavailable');
  await adb('push',videoServer,jar);
  uploaded=true;
  if(res.destroyed)return;
  const cmd='echo $$; exec env CLASSPATH='+jar+' app_process / com.genymobile.scrcpy.Server 3.3.4 '+
    'scid='+session+' display_id='+display+' tunnel_forward=true video_codec=h264 audio=false control='+(input?'true':'false')+' clipboard_autosync=false power_on=false '+
    'cleanup=false send_dummy_byte=false send_device_meta=false send_codec_meta=false max_fps='+(input?120:60)+' video_bit_rate='+(input?14000000:8000000)+' max_size='+maxSize;
  child=spawn(adbBin,['-s','127.0.0.1:5867','shell','-T',cmd],{stdio:['ignore','pipe','ignore']});
  child.stdout.on('data',buf=>{pid??=buf.toString().match(/^(\d+)\s/)?.[1]});
  child.once('error',stop);child.once('exit',stop);
  for(let i=0;i<36&&!controller.signal.aborted;i++){
   await sleep(90);
   try{sock=await channel(session,controller.signal);break}catch{}
  }
  if(!sock||controller.signal.aborted)throw Error('Video encoder unavailable');
  if(input){
   control=await channel(session,controller.signal);
   control.setNoDelay(true);
   control.once('close',stop);
   control.resume();
   input.pipe(control);
   process.stderr.write('ready\n');
  }else{
   res.writeHead(200,{'Content-Type':'application/octet-stream','X-Width':d.width,'X-Height':d.height});
   res.flushHeaders();
  }
  sock.pipe(res);
  await new Promise(resolve=>{sock.once('close',resolve);res.once('close',resolve);if(sock.destroyed||res.destroyed)resolve()});
 }finally{
  active--;
  res.off('close',stop);input?.off('end',stop);stop();sock?.destroy();control?.destroy();
  if(child?.exitCode===null)child.kill();
  // Terminate only this session's Android process, even if no frames are changing.
  if(uploaded)await shell((pid?'if grep -aq "scid='+session+'" /proc/'+pid+'/cmdline; then kill '+pid+'; fi; ':'')+'unlink '+jar).catch(()=>{});
  if(!input&&res.headersSent&&!res.writableEnded)res.end();
 }
}
