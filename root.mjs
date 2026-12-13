import {start,ctl,config,rootStatus,waitReady} from './device.mjs';
import {setTimeout as sleep} from 'node:timers/promises';
const mode=process.argv[2];
if(!['on','off','status'].includes(mode))throw Error("Use on, off or status");
await start();
const previous=await rootStatus();
console.log(previous);
if(mode==='status')process.exit(0);
const on=mode==='on';
if(previous.requested!==on || previous.magisk!==on){
 await ctl('config','rooted='+on);
 if(!on||previous.requested===on)await ctl('restart');
}
const end=Date.now()+240000;
while(Date.now()<end){
 await sleep(2000);
 if((await config()).rooted!==on)throw Error("The emulator reverted the root setting. Check its notification.");
 try{
  await waitReady(5000);
  const current=await rootStatus();
  if(current.magisk!==on)continue;
  if(on&&!current.debugShellRoot)continue;
  console.log('Verified',current);
  process.exit(0);
 }catch{}
}
throw Error("The emulator has not confirmed the root state yet");
