import assert from 'node:assert/strict';
import { mkdir } from 'node:fs/promises';

export async function captureGallery(page) {
  await mkdir('reports/gallery',{recursive:true});
  const click=selector=>page.locator(selector).click();
  const close=()=>click('#close');
  const palette=async(tone,pattern)=>{
    await click('#palette');
    await click('button[data-tone="'+tone+'"]');
    await click('button[data-pattern="'+pattern+'"]');
  };
  async function capture(name,selector){
    await page.mouse.move(1,1);
    await page.waitForSelector('#notice:empty',{state:'attached'});
    await page.waitForFunction(()=>document.getAnimations().every(a=>a.playState!=='running'||a.effect.getTiming().iterations===Infinity));
    assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
    assert.equal(await page.locator(".brand span").innerText(),"MaterialX");
    assert((await page.locator("#intro").innerText()).includes("MaterialX") || !["dashboard-dark","dashboard-light","mobile-device","tool-library","mobile-tools"].includes(name));
    assert(!/\bAvo\b|emulatorVersion|protocolVersion|\bdemo\b/i.test(await page.locator('body').innerText()));
    const options={path:'reports/gallery/'+name+'.png',caret:'hide'};
    if(selector){
      const box=await page.locator(selector).boundingBox();
      const margin=24;
      options.clip={x:box.x-margin,y:box.y-margin,width:box.width+2*margin,height:box.height+2*margin};
    }
    await page.screenshot(options);
  }
  await page.waitForFunction(()=>document.querySelector('#motion.streaming')?.width || document.querySelector('#screen')?.naturalWidth);
  await page.waitForSelector('.quickApps h2:has-text("Device details")');
  await page.waitForFunction(()=>document.querySelector('.spark polyline')?.getAttribute('points').split(' ').length>=10,null,{timeout:50000});
  await capture('dashboard-light');
  await click('#theme');
  await palette('iris','Peaks');
  await capture('wallpapers','dialog');
  await close();
  await capture('dashboard-dark');
  await click('.rail [data-do="rotate"]');
  await page.waitForSelector('.angles [aria-pressed=true]');
  await capture('rotation','dialog');
  await close();
  await click('#theme');
  await palette('sky','Ripple');
  await close();
  await click('#find');
  await page.fill('#findQuery','checkpoint');
  await page.waitForSelector('[data-hit="save"]');
  assert.equal(await page.locator('#matches [data-pkg]').count(),0);
  await capture('search','dialog');
  await close();
  await click('#prefs');
  await capture('settings','dialog');
  await close();
  await page.setViewportSize({width:390,height:844});
  await capture('mobile-device');
  await click('#theme');
  await palette('rose','Orbit');
  await close();
  await click('nav a[href="#tools"]');
  await page.fill('#search','graphics');
  await page.locator('#search').blur();
  await capture('mobile-tools');
  await page.setViewportSize({width:1440,height:1010});
  await page.fill('#search','');
  await page.selectOption('#category','Performance');
  await capture('tool-library');
  await click('#theme');
  await palette('forest','Pebbles');
  await close();
  await page.setViewportSize({width:390,height:844});
  await click('nav a[href="#network"]');
  await page.waitForSelector('text=No connection events');
  await capture('mobile-network');
}
