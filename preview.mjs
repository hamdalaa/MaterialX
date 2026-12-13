import {promisify} from 'node:util';
import {crc32,deflate} from 'node:zlib';
import {rawScreen,screenshot} from './device.mjs';
const zip=promisify(deflate);
function chunk(type,bytes=Buffer.alloc(0)){
 const out=Buffer.alloc(bytes.length+12);
 out.writeUInt32BE(bytes.length);out.write(type,4);bytes.copy(out,8);
 out.writeUInt32BE(crc32(out.subarray(4,-4)),out.length-4);
 return out;
}
// Accept only Avo's standard little-endian sRGB RGBA_8888 screencap.
export async function preview(id){
 const data=await rawScreen(id).catch(()=>null);
 if(!data||data.length<16)return screenshot(id);
 const width=data.readUInt32LE(0),height=data.readUInt32LE(4),stride=width*4;
 if(!width||!height||width>4096||height>4096||data.readUInt32LE(8)!==1||
    data.readUInt32LE(12)!==1||data.length!==16+height*stride)return screenshot(id);
 const header=Buffer.alloc(13);
 header.writeUInt32BE(width);header.writeUInt32BE(height,4);header[8]=8;header[9]=6;
 const rows=Buffer.alloc((stride+1)*height);
 for(let i=0;i<height;i++)data.copy(rows,i*(stride+1)+1,16+i*stride,16+(i+1)*stride);
 const pixels=await zip(rows,{level:1});
 return Buffer.concat([Buffer.from('89504e470d0a1a0a','hex'),chunk('IHDR',header),chunk('IDAT',pixels),chunk('IEND')]);
}
