import test from 'node:test';
import assert from 'node:assert/strict';
import { fork } from 'node:child_process';
import { once } from 'node:events';
import { randomBytes } from 'node:crypto';
import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { catalog, withClient } from '../scripts/catalog.mjs';
import { deviceStatus } from '../device.mjs';
import { tones, patterns } from '../web/themes.js';

test('stdio discovery matches the documented tools', () => withClient(async client=>{
  const {tools} = await client.listTools();
  assert.equal(new Set(tools.map(t=>t.name)).size, tools.length);
  assert.ok(tools.some(t=>t.name==='avo_status'));
  assert.equal(catalog(tools),await readFile('docs/tools.md','utf8'));
  const result=await client.callTool({name:'avo_network',arguments:{action:'recent'}});
  assert.deepEqual(JSON.parse(result.content[0].text),{enabled:false,count:0,events:[]});
}));

test('dashboard pairing, access control and preference validation', {timeout:20000}, async t=>{
  const home=await mkdtemp(join(tmpdir(),'materialx-'));
  const support=join(home,'Library/Application Support/Avo Control');
  const child=fork('dashboard.mjs',[],{env:{...process.env,HOME:home}});
  t.after(async ()=>{
    if(child.exitCode===null && !child.signalCode){
      const closed=once(child,'exit');
      child.kill();
      await closed;
    }
    await rm(home,{recursive:true,force:true});
  });
  const [port]=await once(child,'message',{signal:AbortSignal.timeout(12000)});
  const origin='http://127.0.0.1:'+port;
  const post=(path,body={},headers={})=>fetch(origin+path,{
    method:'POST',body:JSON.stringify(body),headers:{origin,'content-type':'application/json',...headers}});
  const html=await (await fetch(origin)).text();
  assert.match(html,/<title>MaterialX · Android dashboard<\/title>/);
  assert.match(html,/<span>MaterialX<\/span>/);
  assert.match(html,/Connecting to MaterialX/);
  const packets=await fetch(origin+'/video-packets.js');
  assert.equal(packets.status,200);
  assert.equal(packets.headers.get('content-type'),'text/javascript');
  assert.equal(await packets.text(),await readFile('web/video-packets.js','utf8'));
  assert.equal((await fetch(origin+'/server.mjs')).status,404);
  assert.equal((await post('/tools')).status,401);
  assert.equal((await post('/tools',{}, {origin:'https://example.org'})).status,403);
  const code=randomBytes(32).toString('hex');
  await writeFile(join(support,'dashboard.pair'),code,{mode:0o600});
  assert.equal((await post('/pair',{code:''})).status,403);
  const {key}=await (await post('/pair',{code})).json();
  assert.equal(typeof key,'string');
  assert.ok(!(await post('/pair',{code})).ok);
  const auth={authorization:'Bearer '+key};
  assert.equal((await post('/tools',{},auth)).status,200);
  const prefs={tone:tones.at(-1),pattern:patterns[0],dark:true};
  assert.equal((await post('/preferences',prefs,auth)).status,200);
  assert.equal((await post('/preferences',{tone:'missing'},auth)).status,400);
  assert.deepEqual(JSON.parse(await readFile(join(support,'desk-ui.json'),'utf8')),prefs);
});

test('exposes the Android release without publishing host engine versions',()=>{
  const status=deviceStatus({state:'running',androidVersion:'Android 17',protocolVersion:4,
    renderer:{mode:'gpu',detail:'Graphics',emulatorVersion:'internal'}});
  assert.equal(status.androidVersion,'Android 17');
  assert.equal(status.renderer.mode,'gpu');
  assert.equal(status.renderer.detail,'Graphics');
  assert(!Object.hasOwn(status,'protocolVersion'));
  assert(!Object.hasOwn(status.renderer,'emulatorVersion'));
  assert.equal(deviceStatus({state:'stopped'}).state,'stopped');
});
