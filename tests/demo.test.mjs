import test from 'node:test';
import assert from 'node:assert/strict';
import { once } from 'node:events';
import { createDemo } from '../demo/model.mjs';
import { demoServer } from '../scripts/demo.mjs';

test('demo rotates, opens an app, goes home and resets between sessions',async()=>{
  const demo=createDemo([]);
  const call=(name,args={})=>demo('call',{name:'avo_'+name,args});
  const initial=await demo('machine');
  const pkg=initial.apps[0][0];
  await call('launch',{package:pkg});
  assert.equal((await call('displays'))[0].package,pkg);
  await call('rotate',{mode:'90'});
  const [view]=await call('displays');
  assert.ok(view.width>view.height);
  assert.equal((await demo('frame')).type,'image/svg+xml');
  await call('key',{key:'HOME'});
  assert.equal((await call('displays'))[0].package,initial.views[0].package);
  await call('checkpoint',{name:'Example'});
  assert.equal((await demo('machine')).points.length,initial.points.length+1);
  assert.deepEqual((await createDemo([])('machine')).views,initial.views);
  await assert.rejects(demo('command',{command:'restart'}),/demo/i);
  await assert.rejects(demo('upload'),/demo/i);
  await assert.rejects(call('launch',{package:'invalid'}),/demo/i);
});

test('demo server serves only preview assets with no command or file API',async t=>{
  const server=demoServer([]);
  server.listen(0,'127.0.0.1');
  t.after(()=>server.close());
  await once(server,'listening');
  const get=(path,init)=>fetch('http://127.0.0.1:'+server.address().port+path,init);
  assert.match(await (await get('/')).text(),/data-demo/);
  assert.equal((await get('/demo.mjs')).status,200);
  assert.deepEqual(await (await get('/tools.json')).json(),[]);
  for(const path of ['/server.mjs','/dashboard.key','/machine','/live','/demo/../device.mjs']){
    assert.equal((await get(path)).status,404);
  }
  for(const path of ['/command','/call','/upload','/pair']){
    assert.equal((await get(path,{method:'POST'})).status,405);
  }
});
