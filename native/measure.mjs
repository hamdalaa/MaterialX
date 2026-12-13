import {spawn} from 'node:child_process';
import {connect,displays,shell} from '../device.mjs';
import {setTimeout as sleep} from 'node:timers/promises';
import {once} from 'node:events';
import assert from 'node:assert/strict';
await connect();
assert.equal((await displays()).find(d=>d.display===0)?.package,'com.android.launcher3');
assert(!(await shell('dumpsys window |grep mCurrentFocus')).includes('NotificationShade'));
const p=spawn('reports/Verify.app/Contents/MacOS/PixelFlightDeck',[],{env:{...process.env,AVO_METRICS:'1'},stdio:['ignore','pipe','inherit']});
const exit=once(p,'exit');
let started=false;
p.stdout.on('data',b=>{
 process.stdout.write(b);
 if(!started&&b.toString().includes('Starting metrics')){
  started=true;
  (async()=>{
   await sleep(250);
   try{
    for(let i=0;i<4;i++){
     await shell('cmd statusbar expand-settings');await sleep(720);
     await shell('cmd statusbar collapse');await sleep(720);
    }
   }finally{await shell('cmd statusbar collapse')}
  })().catch(e=>console.error(e.message));
 }
});
const [code]=await exit;
assert.equal(code,0);assert(started);
