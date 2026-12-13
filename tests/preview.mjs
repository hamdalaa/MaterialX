// Opt-in capture from a running Android home screen. Keep all output local for review.
import { chromium } from 'playwright-core';
import { once } from 'node:events';
import { fork } from 'node:child_process';
import { join } from 'node:path';
import { homedir, tmpdir } from 'node:os';
import assert from 'node:assert/strict';
import { mkdir, mkdtemp, readFile, rm, symlink } from 'node:fs/promises';
import { connect, displays, videoServer, adbBin } from '../device.mjs';
import { captureGallery } from './gallery.mjs';

await connect();
const [view]=await displays();
assert(view?.display===0 && /launcher/i.test(view.package),'Show a clean Android home screen first.');
const home=await mkdtemp(join(tmpdir(),'materialx-gallery-'));
let child,browser;
try {
  await mkdir(join(home,'Applications'));
  await symlink(join(homedir(),'Applications/Avo.app'),join(home,'Applications/Avo.app'));
  child=fork('dashboard.mjs',[],{env:{...process.env,HOME:home,SCRCPY_SERVER_PATH:videoServer,ADB:adbBin}});
  const [port]=await once(child,'message',{signal:AbortSignal.timeout(20000)});
  const origin='http://127.0.0.1:'+port;
  const key=await readFile(join(home,'Library/Application Support/Avo Control/dashboard.key'),'utf8');
  browser=await chromium.launch({
    executablePath:process.env.HELIUM_PATH||'/Applications/Helium.app/Contents/MacOS/Helium',
    headless:true
  });
  const page=await browser.newPage({viewport:{width:1440,height:1010}});
  page.setDefaultTimeout(20000);
  const errors=[];
  page.on('pageerror',e=>errors.push(e.message));
  await page.route('**/*',route=>{
    const req=route.request(),url=new URL(req.url());
    if(url.origin!==origin)return route.abort();
    // Quick search requests icons before the search field has been filled.
    if(url.pathname==='/icon')return route.abort();
    if(req.method()==='GET'||['/machine','/tools','/live','/frame','/preferences'].includes(url.pathname))return route.continue();
    if(url.pathname==='/call'){
      const {name,args}=req.postDataJSON();
      if(name==='avo_display_info'||(name==='avo_network'&&args.action==='recent'))return route.continue();
    }
    errors.push(url.pathname);
    return route.abort();
  });
  await page.addInitScript(token=>{
    localStorage.avoKey=token;
    localStorage.sidebar='hardware';
  },key);
  await page.goto(origin,{waitUntil:'domcontentloaded'});
  await page.waitForSelector('.stage');
  await page.evaluate(()=>document.fonts.ready);
  await captureGallery(page);
  assert.deepEqual(errors,[]);
  console.log('Captured the running dashboard. Review all images for personal content before sharing.');
} finally {
  await browser?.close();
  if(child && child.exitCode===null && !child.signalCode){
    const closed=once(child,'exit');
    child.kill();
    await closed;
  }
  await rm(home,{recursive:true,force:true});
}
