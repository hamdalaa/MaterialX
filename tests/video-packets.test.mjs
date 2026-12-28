import test from 'node:test';
import assert from 'node:assert/strict';
import {packetReader} from '../web/video-packets.js';

function packet(flags,time,bytes){
  const data=new Uint8Array(12+bytes.length);
  const view=new DataView(data.buffer);
  view.setBigUint64(0,BigInt(flags)<<56n | BigInt(time));
  view.setUint32(8,bytes.length);
  data.set(bytes,12);
  return data;
}

test('scrcpy packets preserve flags, timestamps and bytes across every split',()=>{
  const config=packet(128,0,[0,0,1,0x67]);
  const key=packet(64,2**36+1,[1,2,3]);
  const delta=packet(0,2**36+2,[4]);
  const stream=Uint8Array.of(99,...config,...key,...delta,99).subarray(1,-1);
  for(let cut=0;cut<=stream.length;cut++){
    const frames=[];
    const push=packetReader((flags,time,data)=>frames.push([flags,time,[...data]]));
    push(stream.subarray(0,cut));
    push(new Uint8Array());
    push(stream.subarray(cut));
    assert.deepEqual(frames,[
      [128,0,[0,0,1,0x67]],[64,2**36+1,[1,2,3]],[0,2**36+2,[4]]
    ],'split at byte '+cut);
  }
});

test('whole frames use a view and fragmented frames survive one-byte reads',()=>{
  const frame=packet(64,100,[1,2,3,4]);
  const payloads=[];
  const push=packetReader((flags,time,data)=>payloads.push(data));
  push(frame);
  for(const value of frame)push(Uint8Array.of(value));
  assert.equal(payloads.length,2);
  assert.equal(payloads[0].buffer,frame.buffer);
  assert.deepEqual(payloads[1],frame.subarray(12));
});

test('dropping a stream mid-header or mid-frame never emits incomplete data',()=>{
  const frame=packet(64,100,[1,2,3,4]);
  const seen=[];
  for(let cut=0;cut<frame.length;cut++){
    const push=packetReader((flags,time,data)=>seen.push(data));
    push(frame.subarray(0,cut));
  }
  assert.equal(seen.length,0);
  packetReader((flags,time,data)=>seen.push(data))(frame);
  assert.deepEqual(seen,[frame.subarray(12)]);
});

test('rejects zero or oversized payloads as soon as the header is complete',()=>{
  for(const n of [0,16*1024*1024+1,0xffffffff]){
    const header=new Uint8Array(12);
    new DataView(header.buffer).setUint32(8,n);
    const push=packetReader(()=>assert.fail('invalid frame emitted'));
    push(header.subarray(0,11));
    assert.throws(()=>push(header.subarray(11)),/Invalid video packet/);
  }
});

test('accepts the maximum 16 MiB payload split into 4 KiB reads',()=>{
  const n=16*1024*1024;
  const header=new Uint8Array(12);
  new DataView(header.buffer).setUint32(8,n);
  const chunk=new Uint8Array(4096);
  const payloads=[];
  const push=packetReader((flags,time,data)=>payloads.push(data));
  push(header);
  for(let i=0;i<n;i+=chunk.length){
    chunk[0]=i/chunk.length%256;
    push(chunk);
  }
  assert.equal(payloads.length,1);
  assert.equal(payloads[0].length,n);
  for(let i=0;i<n;i+=chunk.length)assert.equal(payloads[0][i],i/chunk.length%256);
});
