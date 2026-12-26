// Run with node --expose-gc scripts/bench-video.mjs. Measures only scrcpy
// framing, excluding fetch, WebCodecs and painting. No device required.
import assert from 'node:assert/strict';
import {packetReader} from '../web/video-packets.js';

// Framing loop from web/app.js at 3115845, with the same callback as the reader.
function previousReader(emit){
  let tail=new Uint8Array();
  return data=>{
    const buffer=tail.length?new Uint8Array(tail.length+data.length):data;
    if(tail.length){buffer.set(tail);buffer.set(data,tail.length)}
    const view=new DataView(buffer.buffer,buffer.byteOffset,buffer.byteLength);
    let i=0;
    while(i+12<=buffer.length){
      const n=view.getUint32(i+8);
      if(!n||n>16*1024*1024)throw Error('Invalid video packet');
      if(i+12+n>buffer.length)break;
      emit(buffer[i],Number(view.getBigUint64(i)&0x3fffffffffffffffn),buffer.subarray(i+12,i+12+n));
      i+=12+n;
    }
    tail=buffer.slice(i);
  };
}

function benchmark(frames,frameKiB,chunkKiB){
  const n=frameKiB*1024, step=chunkKiB*1024;
  const wire=new Uint8Array(frames*(n+12));
  const view=new DataView(wire.buffer);
  for(let i=0;i<wire.length;i+=n+12){
    view.setUint32(i+8,n);
    wire.fill(0x55,i+12,i+12+n);
  }
  const chunks=[];
  for(let i=0;i<wire.length;i+=step)chunks.push(wire.subarray(i,i+step));
  function run(reader){
    let count=0,bytes=0;
    globalThis.gc?.();
    const start=performance.now();
    const push=reader((flags,time,data)=>{count++;bytes+=data.length});
    for(const chunk of chunks)push(chunk);
    const ms=performance.now()-start;
    assert.equal(count,frames);
    assert.equal(bytes,frames*n);
    return ms;
  }
  const before=[],after=[];
  run(previousReader);
  run(packetReader);
  for(let i=0;i<9;i++){
    before.push(run(previousReader));
    after.push(run(packetReader));
  }
  const median=samples=>samples.sort((a,b)=>a-b)[4];
  const old=median(before),current=median(after);
  return {frames,frameKiB,chunkKiB,beforeMs:old.toFixed(3),afterMs:current.toFixed(3),speedup:(old/current).toFixed(1)};
}

console.table([benchmark(180,16,64),benchmark(180,16,4),benchmark(12,256,4),benchmark(1,1024,4),benchmark(1,1024,1)]);
