// Optional end-to-end preview check. Uses only the isolated sample dashboard.
import { chromium } from 'playwright-core';
import { once } from 'node:events';
import assert from 'node:assert/strict';
import { mkdir } from 'node:fs/promises';
import { demoServer } from '../scripts/demo.mjs';
import { withClient } from '../scripts/catalog.mjs';

const {tools}=await withClient(client=>client.listTools());
const browser=await chromium.launch({
  executablePath:process.env.HELIUM_PATH||'/Applications/Helium.app/Contents/MacOS/Helium',
  headless:true
});
const server=demoServer(tools);
try {
  server.listen(0,'127.0.0.1');
  await once(server,'listening');
  await mkdir('reports',{recursive:true});
  const origin='http://127.0.0.1:'+server.address().port;
  const page=await browser.newPage({viewport:{width:1440,height:1010}});
  page.setDefaultTimeout(20000);
  const errors=[];
  page.on('pageerror',e=>errors.push(e.message));
  page.on('request',r=>{
    if(r.method()!=='GET'||new URL(r.url()).origin!==origin)errors.push(r.url());
  });
  const snap=async name=>{
    await page.waitForFunction(()=>document.getAnimations().every(a=>a.playState!=='running'));
    await page.screenshot({path:'reports/'+name+'.png',fullPage:true});
  };
  const ready=()=>page.waitForFunction(()=>document.querySelector('#screen')?.naturalWidth===360);
  await page.goto(origin);
  await ready();
  await page.evaluate(()=>document.fonts.ready);
  await snap('light');
  await page.click('#theme');
  await snap('dark');
  await page.click('[data-do="launch:demo.clock"]');
  await page.waitForSelector('[data-do="launch:demo.clock"]:has-text("Show")');
  await page.click('[data-do="home"]');
  await page.waitForSelector('[data-do="launch:demo.clock"]:has-text("Open")');
  await page.click('[data-do="rotate"]');
  await page.click('[data-do="angle:90"]');
  await page.waitForFunction(()=>document.querySelector('#screen').naturalWidth===780);
  await page.click('[data-do="save"]');
  await page.fill('input[name=name]','Example');
  await page.click('dialog button.primary');
  await page.click('a[href="#recovery"]');
  await page.waitForSelector('text=Example');
  await page.click('a[href="#tools"]');
  await page.fill('#search','avo_status');
  await page.click('[data-do="tool:status"]');
  await page.click('dialog button.primary');
  await page.waitForSelector('#response:has-text("running")');
  await page.click('#close');
  await page.fill('#search','');
  await page.selectOption('#category','Performance');
  await page.waitForSelector('#notice:empty',{state:'attached'});
  await page.locator('#search').blur();
  await snap('tools');
  await page.click('a[href="#network"]');
  await page.waitForSelector('text=No connection events');
  await page.click('a[href="#apps"]');
  await page.waitForSelector('text=Installed apps');
  await page.click('a[href="#device"]');
  await page.reload();
  await ready();
  await page.setViewportSize({width:390,height:844});
  assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
  assert.deepEqual(errors,[]);
  console.log('Preview interactions passed');
} finally {
  await browser.close();
  server.close();
}
