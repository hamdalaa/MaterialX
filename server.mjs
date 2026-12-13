import {registerLab} from './lab.mjs';
import {McpServer} from '@modelcontextprotocol/sdk/server/mcp.js';
import {StdioServerTransport} from '@modelcontextprotocol/sdk/server/stdio.js';
import {z} from 'zod';
import {displays,start,ctl,config,connect,rootStatus,shell,screenshot,state} from './device.mjs';
import {recorder} from './network.mjs';
import {extend} from './tools.mjs';
const server=new McpServer({name:'pixel-flight-deck',version:'1.0.0'});
const network=recorder();
let chain=Promise.resolve();
function register(name,description,inputSchema,fn,needsGuest=true,readOnlyHint=false){
 server.registerTool('avo_'+name,{description,inputSchema,annotations:{readOnlyHint}},args=>{
  chain=chain.then(async()=>{
   try{
    if(needsGuest)await connect();
    const result=await fn(args);
    if(Buffer.isBuffer(result)){
     if(result.readUInt32BE(0)!==0x89504e47)throw Error('No PNG from this display');
     return {content:[{type:'image',mimeType:'image/png',data:result.toString('base64')}]};
    }
    return {content:[{type:'text',text:JSON.stringify(result||'ok')}]};
   }catch(e){return {isError:true,content:[{type:'text',text:name==='type'?'Input failed':e.message.slice(0,320)}]}}
  });return chain;
 });
}
register('start','Start the emulator and wait for Android.',{},start,false);
register('status','Android state and guest configuration.',{},async()=>{
 const s=await state(),c=await config();
 return {...s,rootRequested:c.rooted,cpu:c.cpuCount,ramMiB:c.memoryMiB,fpsLimit:c.fpsLimit,renderer:c.rendererMode};
},false);
register('root_status','Check if Magisk is actually running. Root changes require the local controls.',{},rootStatus);
register('apps','List launchable packages installed on Android.',{},()=>shell('cmd package query-activities --brief -a android.intent.action.MAIN -c android.intent.category.LAUNCHER'));
const display=z.number().int().min(0).max(65535).optional();
register('displays','List active Android displays with logical display numbers for input and screenshots.',{},displays);
register('launch','Launch an installed Android package on a logical display (default 0).',{display,package:z.string().max(210).regex(/^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$/)},a=>shell('am','start','--display',a.display??0,'-a','android.intent.action.MAIN','-c','android.intent.category.LAUNCHER','-p',a.package));
register('screen','Screenshot a logical display. Defaults to 0. Use avo_displays for separate windows.',{display},async a=>{
 const target=(await displays()).find(d=>d.display===(a.display??0));
 if(!target)throw Error('Unknown display');
 return screenshot(target.physical);
});
const xy=z.number().int().min(0).max(8191);
register('tap','Tap a pixel on the Android display.',{display,x:xy,y:xy},({display,x,y})=>shell('input','-d',display??0,'tap',x,y));
register('swipe','Swipe on the Android display in pixels.',{display,x:xy,y:xy,toX:xy,toY:xy,ms:z.number().int().min(50).max(2500)},a=>shell('input','-d',a.display??0,'swipe',a.x,a.y,a.toX,a.toY,a.ms));
register('key','Use an Android navigation key.',{display,key:z.enum(['HOME','BACK','APP_SWITCH','ENTER','DEL','DPAD_UP','DPAD_DOWN','DPAD_LEFT','DPAD_RIGHT','DPAD_CENTER'])},a=>shell('input','-d',a.display??0,'keyevent',a.key));
register('type','Enter simple non-sensitive text in a focused field.',{display,text:z.string().min(1).max(500).regex(/^[A-Za-z0-9 .,_@:+/-]+$/)},a=>shell('input','-d',a.display??0,'text',a.text.replaceAll(' ','%s')));
register('network','Opt in to VM socket metadata sampling. No payloads. Last 100 events per session.',{action:z.enum(['on','off','recent','clear'])},a=>network(a.action),false);
register('checkpoint','Create a recovery checkpoint. Briefly pauses Android.',{name:z.string().regex(/^[a-zA-Z0-9][a-zA-Z0-9 _.-]{0,40}$/)},a=>ctl('checkpoints','create',a.name));
register('checkpoints','List Android restore points.',{},()=>ctl('checkpoints'),false);
extend(register); registerLab(register);
await server.connect(new StdioServerTransport());
process.stdin.on('end',()=>void network('off'));
