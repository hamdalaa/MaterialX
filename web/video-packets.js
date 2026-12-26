// One reader per scrcpy stream. The 12-byte header carries flags, timestamp
// and payload length. A packet may cross any number of fetch reads.
export function packetReader(emit){
  const header=new Uint8Array(12);
  const view=new DataView(header.buffer);
  let headerUsed=0, payload=null, used=0, flags, timestamp;
  return data=>{
    let i=0;
    while(i<data.length){
      if(!payload){
        const count=Math.min(header.length-headerUsed,data.length-i);
        header.set(data.subarray(i,i+count),headerUsed);
        i+=count;
        headerUsed+=count;
        if(headerUsed<header.length)return;
        headerUsed=0;
        const n=view.getUint32(8);
        if(!n||n>16*1024*1024)throw Error('Invalid video packet');
        flags=header[0];
        timestamp=Number(view.getBigUint64(0)&0x3fffffffffffffffn);
        if(i+n<=data.length){
          emit(flags,timestamp,data.subarray(i,i+n));
          i+=n;
          continue;
        }
        // Allocate once for a split frame and fill only the new bytes.
        payload=new Uint8Array(n);
        used=0;
      }
      const count=Math.min(payload.length-used,data.length-i);
      payload.set(data.subarray(i,i+count),used);
      i+=count;
      used+=count;
      if(used===payload.length){
        emit(flags,timestamp,payload);
        payload=null;
      }
    }
  };
}
