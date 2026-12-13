import {tones,patterns,motifs} from './themes.js';
const $=q=>document.querySelector(q),all=q=>[...document.querySelectorAll(q)];
const esc=v=>String(v??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const demo=document.documentElement.hasAttribute('data-demo')
 ? (await import('/demo.mjs')).createDemo(await (await fetch('/tools.json')).json())
 : null;
const icons=await (await fetch('/assets/symbols.json')).json();
const icon=k=>`<span class="symbol" aria-hidden="true">${esc(icons[k]||'apps')}</span>`;
const btn=(id,k,label='',cls='',title=label)=>`<button data-do="${esc(id)}" class="${cls} ${label?'':'icon'}" title="${esc(title)}" aria-label="${esc(title)}">${k?icon(k):''}${esc(label)}</button>`;
const row=(a,b='')=>`<div class="row">${a}${b}</div>`,group=v=>`<div class="cluster">${v}</div>`;
const opt=(v,title=v)=>`<option value="${esc(v)}">${esc(title)}</option>`;
const fmt=v=>new Date(v).toLocaleString([],{month:'short',day:'numeric',hour:'numeric',minute:'2-digit'});
const pretty=v=>typeof v==='string'?v:JSON.stringify(v,null,2);
const content=$('#content'),intro=$('#intro'),dialog=$('dialog'),body=$('#body');
const pages={device:['smartphone','Device'],apps:['apps','Apps'],recovery:['settings_backup_restore','Recovery'],network:['wifi','Network'],tools:['square-terminal','Tools']};
let key=demo ? null : localStorage.avoKey, m,tools=[],page='',display=0,paused=false,streams=false,frameUrl,resize,wait,noticeTimer,refreshing=false,refreshId=0;
const samples=[],images=new Map();
const reduced=matchMedia('(prefers-reduced-motion: reduce)');
function enter(el,from){
 if(!reduced.matches&&!document.hidden)el.animate([from,{opacity:1,transform:'none'}],{duration:245,easing:'cubic-bezier(.2,0,0,1)'});
}
const nav=$('nav');
function alignTab(){
 const target=nav.querySelector(innerWidth<=800?'a.active .symbol':'a.active');
 if(!target)return;
 // Read layout coordinates, unaffected by the icon's press animation.
 let x=0,y=0;
 for(let el=target;el&&el!==nav;el=el.offsetParent){x+=el.offsetLeft;y+=el.offsetTop}
 nav.style.setProperty('--tab-x',x+'px');
 nav.style.setProperty('--tab-y',y+'px');
 nav.style.setProperty('--tab-width',target.offsetWidth+'px');
 nav.style.setProperty('--tab-height',target.offsetHeight+'px');
 nav.classList.add('aligned');
}
new ResizeObserver(alignTab).observe(nav);
document.fonts.ready.then(alignTab);
function toast(msg){$('#notice').textContent=msg;clearTimeout(noticeTimer);noticeTimer=setTimeout(()=>$('#notice').textContent='',3900)}
function failure(e){
 if(dialog.open){let p=$('#response')||body.appendChild(document.createElement('pre'));p.textContent=e.message}
 else toast(e.message)
}
async function api(path,a={},file){
 if(demo){
  const result=await demo(path,a);
  if(path==='call'&&['avo_tap','avo_key','avo_launch','avo_rotate'].includes(a.name))await refresh();
  return result;
 }
 const r=await fetch('/'+path,{method:'POST',headers:{Authorization:'Bearer '+key,...(file?{'X-File':encodeURIComponent(file.name)}:{'Content-Type':'application/json'})},body:file||JSON.stringify(a)});
 if(r.headers.get('content-type')==='image/png')return r.blob();
 const result=await r.json();
 if(!r.ok){if(r.status===401)delete localStorage.avoKey;throw Error(result.error)}
 return result;
}
const call=(name,args)=>api('call',{name:'avo_'+name,args});
function modal(title,html){
 $('#title').textContent=title;body.innerHTML=html;
 if(!dialog.open)dialog.showModal();
 else enter(body,{opacity:.25,transform:'translateY(6px)'});
 dialog.scrollTop=0;
 const input=body.querySelector('input:not([type=hidden]):not([type=file])');
 if(input&&matchMedia('(pointer:fine)').matches)input.focus();
 else $('#close').focus({preventScroll:true})
}
dialog.addEventListener('close',()=>{if(!dialog.open&&page==='device')schedule(0)});

$('#close').onclick=()=>dialog.close();
$('#close').innerHTML=icon('x');
let pendingStyle=0;
function shareStyle(patch){
 if(!m?.preferences||sessionStorage.isolatedUI)return;
 pendingStyle++;
 api('preferences',patch).catch(failure).finally(()=>pendingStyle--)
}
function receiveStyle(style){
 if(!style||pendingStyle||sessionStorage.isolatedUI)return;
 if(Object.hasOwn(palettes,style.tone)&&style.tone!==localStorage.avoTone)paint(style.tone);
 if(patterns.includes(style.pattern)&&style.pattern!==localStorage.avoPattern)setPattern(style.pattern);
 if(typeof style.dark==='boolean'&&style.dark!==document.body.classList.contains('dark'))theme(style.dark);
 if(Array.isArray(style.pins))localStorage.setItem(appKey(),JSON.stringify(style.pins));
 if(Array.isArray(style.stars)&&JSON.stringify(style.stars)!==JSON.stringify(favorites())){
  localStorage.setItem('avoPinnedTools',JSON.stringify(style.stars));
  if(page==='tools')$('#search')?.dispatchEvent(new Event('input'));
 }
}
const palettes=Object.fromEntries(tones.map(id=>[id,id[0].toUpperCase()+id.slice(1)]));
function paint(tone){
 document.body.dataset.tone=tone;
 localStorage.avoTone=tone;
 for(const button of all('.swatches button')){
  const active=button.dataset.tone===tone;
  button.setAttribute('aria-pressed',String(active));
  button.querySelector('span').innerHTML=active?icon('check'):'';
 }
}
paint(Object.hasOwn(palettes,localStorage.avoTone)?localStorage.avoTone:'mint');
$('#palette').innerHTML=icon('palette');
function setPattern(name){
 if(!patterns.includes(name))return;
 localStorage.avoPattern=name;
 for(const button of all('.patterns button'))button.setAttribute('aria-pressed',String(button.dataset.pattern===name));
 const art=$('.stage>.wallpaper');
 if(art){
  art.outerHTML=wallpaper(name);
  if(!reduced.matches) $('.stage>.wallpaper').animate([{opacity:.25},{opacity:1}],{duration:210,easing:'ease-out'});
 }
}
function selectPalette(){
 modal('Color palette',`<p>Choose a color for the dashboard and its wallpaper.</p><div class="swatches">${Object.entries(palettes).map(([id,label])=>`<button data-tone="${id}" aria-pressed="${id===document.body.dataset.tone}"><span>${id===document.body.dataset.tone?icon('check'):''}</span>${label}</button>`).join('')}</div><h3>Wallpaper</h3><div class="patterns">${patterns.map(name=>`<button data-pattern="${name}" aria-pressed="${name===currentPattern()}"><span>${wallpaper(name)}</span>${name}</button>`).join('')}</div>`);
 all('.patterns button').forEach(button=>button.onclick=()=>{
  const pattern=button.dataset.pattern;
  setPattern(pattern);shareStyle({pattern});
 });
 all('.swatches button').forEach(button=>button.onclick=()=>{
  paint(button.dataset.tone);shareStyle({tone:button.dataset.tone});
 });
}
$('#palette').onclick=selectPalette;
function theme(dark){
 document.body.classList.toggle('dark',dark);$('#theme').innerHTML=icon(dark?'sun':'moon');localStorage.appearance=dark?'dark':'light'
}
theme(localStorage.appearance==='dark');
$('#theme').onclick=()=>{const dark=!document.body.classList.contains('dark');theme(dark);shareStyle({dark})};
$('#prefs').innerHTML=icon('settings');
$('#prefs').title='Dashboard settings';$('#theme').title='Switch theme';
$('#prefs').onclick=()=>modal('Dashboard settings',`<p>Paired to this browser profile on this Mac. Background tabs stop updating the preview.</p><label>Preview mode<select id="previewMode"><option value="video">Smooth video · up to 1920 px</option><option value="compact">Compact video · up to 1280 px</option><option value="stills">Periodic screenshots</option></select></label><label>Screenshot interval<select id="rate">${[120,300,700,1500,3000].map(v=>opt(v,v+' ms')).join('')}</select></label><p>Video follows Android at up to 60 fps. The size limit applies to the longer edge. Full-resolution screenshots take over if video is unavailable.</p>${group(btn('mirror','monitor','Native mirror')+btn('forget','lock-keyhole','Unpair browser'))}<details class="credits"><summary>About Pixel Flight Deck &amp; credits</summary><p>Pixel Flight Deck is an independent dashboard for the Avo emulator. Android is a trademark of Google LLC.</p><p>The Android robot is reproduced or modified from work created and shared by Google and used according to terms described in the Creative Commons 3.0 Attribution License.</p><p>Google Sans Flex · SIL OFL 1.1<br>Material Symbols Rounded · Apache 2.0</p></details>`);
$('#prefs').addEventListener('click',()=>{if(demo)return;$('#rate').value=localStorage.rate||300;$('#previewMode').value=localStorage.previewMode||'video'});
document.addEventListener('change',e=>{if(e.target.id==='previewMode'){localStorage.previewMode=e.target.value;videoRetry=0;stopVideo(false);syncVideo();schedule(0)}if(e.target.id==='rate')localStorage.rate=e.target.value});
const badge=(text,active)=>`<span class="pill ${active?'':'offline'}"><i class="dot"></i>${esc(text)}</span>`;
function renderHeading(){
 const heading={device:m.s.androidVersion?.split(' (')[0]||'Android',apps:'Applications',network:'Network',recovery:'Recovery',tools:'Tool library'}[page];
 const detail={device:`${esc(m.name)} ${btn('copy','copy','','copy plain','Copy device ID')} · ${esc(m.s.renderer?.detail||'Avo')} · ${m.cores} vCPU · ${m.ram/1024} GB`,apps:`${m.apps.length} apps in Avo`,network:'Virtual network settings and connection history',recovery:`${m.points.length} checkpoints · Manual restore`,tools:`${tools.length} MCP tools · ${esc(m.name)}`}[page];
 const commands={device:btn('power','power','Power')+btn('save','plus','Checkpoint','primary'),apps:btn('upload','package-open','Add APK','primary'),recovery:btn('save','plus','Checkpoint','primary'),network:btn('network-clear','rotate-ccw','Clear events'),tools:btn('recent','logs','Activity')};
 intro.innerHTML=(demo?'<button class="demoInfo" data-do="guide">Interactive demo · Sample data '+icon('help')+'</button>':'')+`<div class="heading"><div>${group(`<h1>${heading}</h1>`+(page==='device'?badge(m.job||m.s.state[0].toUpperCase()+m.s.state.slice(1),m.s.state==='running'&&!m.job):''))}<div class="cluster sub">${detail}</div></div>${group(commands[page])}</div>`
}
function currentPattern(){
 return patterns.includes(localStorage.avoPattern)?localStorage.avoPattern:'Bloom';
}
function wallpaper(pattern=currentPattern()){
 return `<svg class="wallpaper" aria-hidden="true" viewBox="0 0 800 720" preserveAspectRatio="xMidYMid slice">${motifs[pattern]}</svg>`;
}
// scrcpy's stream has a 12-byte big-endian header per H.264 packet.
// The two high bits mark codec configuration and independently decodable frames.
let session=null,videoRetry=0;
function stopVideo(clear=true){
 const old=session;session=null;old?.abort();
 if(clear)$('#motion')?.classList.remove('streaming');
}
function syncVideo(){
 if(demo||page!=='device'||document.hidden||paused||!m?.views.some(d=>d.display===display)||localStorage.previewMode==='stills'){
  stopVideo(false);return
 }
 if(session?.display===display||!window.VideoDecoder||Date.now()<videoRetry)return;
 stopVideo(false);
 const ctrl=new AbortController();
 const job={display,abort:()=>ctrl.abort()};
 session=job;
 playVideo(job,ctrl).catch(()=>{
  if(session!==job)return;
  videoRetry=Date.now()+30000;
  stopVideo(false);schedule(0);
 });
}
async function playVideo(job,ctrl){
 const canvas=$('#motion'),ctx=canvas.getContext('2d',{alpha:false});
 const live=$('#live');
 const timer=setTimeout(job.abort,8000);
 let next,draw,decoder,config,first=true;
 const paint=()=>{
  draw=0;
  if(!next)return;
  const frame=next;next=null;
  try{
   if(session!==job||ctrl.signal.aborted)return;
   const w=frame.displayWidth,h=frame.displayHeight;
   const changed=canvas.width!==w||canvas.height!==h;
   if(changed){canvas.width=w;canvas.height=h}
   ctx.drawImage(frame,0,0);
   if(first||changed||live.textContent==='Service unavailable')live.textContent='Live · '+w+' × '+h;
   if(first){
    clearTimeout(timer);
    canvas.classList.add('streaming');
    first=false;size();
   }else if(changed)size();
  }finally{frame.close()}
 };
 const output=frame=>{
  if(ctrl.signal.aborted){frame.close();return}
  next?.close();next=frame;
  if(!draw)draw=requestAnimationFrame(paint);
 };
 try{
  const response=await fetch('/live',{method:'POST',headers:{Authorization:'Bearer '+key,'Content-Type':'application/json'},body:JSON.stringify({display:job.display,sharp:localStorage.previewMode!=='compact'}),signal:ctrl.signal});
  if(!response.ok)throw Error('Video unavailable');
  let tail=new Uint8Array();
  for await(const data of response.body){
   const buffer=tail.length?new Uint8Array(tail.length+data.length):data;
   if(tail.length){buffer.set(tail);buffer.set(data,tail.length)}
   const view=new DataView(buffer.buffer,buffer.byteOffset,buffer.byteLength);
   let i=0;
   while(i+12<=buffer.length){
    const n=view.getUint32(i+8);
    if(!n||n>16*1024*1024)throw Error('Invalid video packet');
    if(i+12+n>buffer.length)break;
    const flags=buffer[i],timestamp=Number(view.getBigUint64(i)&0x3fffffffffffffffn);
    let payload=buffer.subarray(i+12,i+12+n);i+=12+n;
    if(flags&128){
     config=payload.slice();
     const index=config[2]===1?3:4;
     if((config[index]&31)!==7)throw Error('Missing SPS');
     const codec='avc1.'+Array.from(config.subarray(index+1,index+4),b=>b.toString(16).padStart(2,'0')).join('');
     decoder?.close();
     decoder=new VideoDecoder({output,error:job.abort});
     decoder.configure({codec,optimizeForLatency:true});
     continue
    }
    if(!decoder)throw Error('Missing codec');
    if(config){
     const merged=new Uint8Array(config.length+n);
     merged.set(config);merged.set(payload,config.length);payload=merged;config=null;
    }
    if(decoder.decodeQueueSize>45)throw Error('Video behind');
    decoder.decode(new EncodedVideoChunk({type:flags&64?'key':'delta',timestamp,data:payload}));
   }
   tail=buffer.slice(i);
  }
  throw Error('Video ended');
 }finally{
  clearTimeout(timer);cancelAnimationFrame(draw);next?.close();
  if(decoder&&decoder.state!=='closed')decoder.close();
  job.abort()
 }
}

function setPaused(value){
 paused=value;
 syncVideo();
 const button=$('#pause');if(!button)return;
 const label=value?'Resume preview':'Pause preview';
 button.innerHTML=icon(value?'play':'pause');button.title=label;button.setAttribute('aria-label',label);
 $('.stage').classList.toggle('isPaused',value);
 $('#live').textContent=value?'Preview paused':'Connecting…';
 if(!value)schedule(0)
}
function rotation(){
 const current=display;
 modal('Rotation',`<p>Display ${current} · ${$('.stage').classList.contains('wide')?'Landscape':'Portrait'}</p><div class="angles">${['auto','0','90','180','270'].map(a=>btn('angle:'+a,a==='auto'?'rotate-cw':'smartphone',a==='auto'?'Auto':a+'°')).join('')}</div><p class="sub" id="angleState">Reading rotation…</p>`);
 const status=$('#angleState');
 call('display_info',{display:current}).then(r=>{
  if(!status.isConnected)return;
  const v=r.rotation==='free'?'auto':String(90*Number(r.rotation.split(' ')[1]));
  status.textContent=v==='auto'?'Auto-rotate is on.':`Locked at ${v}°. Choose Auto to unlock.`;
  all('.angles button').forEach(b=>b.setAttribute('aria-pressed',String(b.dataset.do==='angle:'+v)));
 }).catch(()=>{if(status.isConnected)status.textContent='Select a rotation to apply it.'})
}
function instantFeedback(screen,e){
 const parent=screen.parentNode,box=parent.getBoundingClientRect(),dot=document.createElement('span');
 dot.className='touchMark';
 dot.style.left=e.clientX-box.left+'px';dot.style.top=e.clientY-box.top+'px';
 parent.append(dot);setTimeout(()=>dot.remove(),440)
}
function device(){
 content.innerHTML=`<div class="layout"><section class="stage" aria-label="Android display">${wallpaper()}${row(`<label class="screenPicker">${icon('smartphone')}<select aria-label="Display" id="screens"></select>${icon('expand_more')}</label>`,group(btn('capture','camera','','','Save screenshot')+btn('mirror','monitor','','','Open native mirror')+btn('full','maximize','','','Full screen')))}
 <div class="viewer"><div class="phone"><canvas id="motion" class="liveVideo" aria-hidden="true"></canvas><img id="screen" draggable="false" alt="Live Android display"></div><div id="standby" hidden></div></div>
 <div class="rail">${[['back','chevron-left','Back'],['home','house','Home'],['switch','square','Recent apps'],null,['rotate','rotate-cw','Rotation'],['type','keyboard','Type text'],['sound','volume-2','Media controls']].map(v=>v?btn(v[0],v[1],'','',v[2]):'<hr>').join('')}</div>
 <footer><i class="dot"></i><span id="live">Connecting…</span><button id="pause" aria-label="Pause preview" data-do="pause">${icon('pause')}</button></footer></section>
 <aside><div class="card">${row('<h2>Performance</h2>',btn('performance','sliders-horizontal','','plain','Performance settings'))}<div id="metrics" class="metrics"></div><div id="facts" class="row facts"></div></div>
 <div class="card">${row('<h2>Quick actions</h2>')}<div class="actions" id="actions"></div></div>
 <div class="card quickApps">${row('<h2>App shortcuts</h2>',group(btn('editApps','tune','','plain','Choose app shortcuts')+'<a class="link" href="#apps">All apps '+icon('arrow-right')+'</a>'))}<div id="fav"></div></div></aside></div>`;
 $('#screens').onchange=e=>{display=Number(e.target.value);resetFrame();setPaused(false);updateDevice()};
 $('#pause').title='Pause preview';
 resize=new ResizeObserver(size);resize.observe($('.viewer'));
 const screen=$('#screen');
 let down;
 const point=e=>{const rect=screen.getBoundingClientRect();
 const guest=m.views.find(v=>v.display===display),video=$('#motion.streaming');
 let w=screen.naturalWidth,h=screen.naturalHeight;
 if(video&&guest){[w,h]=[guest.width,guest.height];if((w>h)!==(video.width>video.height))[w,h]=[h,w]}
 return {x:Math.min(w-1,Math.max(0,Math.floor((e.clientX-rect.left)/rect.width*w))),y:Math.min(h-1,Math.max(0,Math.floor((e.clientY-rect.top)/rect.height*h)))}};
 screen.onpointerdown=e=>{if(e.button||!e.isPrimary||paused||(!screen.naturalWidth&&!$('#motion.streaming')))return;instantFeedback(screen,e);screen.setPointerCapture(e.pointerId);down={...point(e),time:Date.now(),display}};
 screen.onpointercancel=()=>down=null;
 screen.oncontextmenu=e=>e.preventDefault();
 screen.onpointerup=e=>{
  if(!e.isPrimary||!down||paused||display!==down.display)return;
  const {x,y,time}=down,p=point(e),ms=Math.min(2400,Date.now()-time);down=null;
  const swipe=Math.hypot(p.x-x,p.y-y)>14;
  call(swipe?'swipe':ms>=500?'long_press':'tap',{display,x,y,...(swipe?{toX:p.x,toY:p.y,ms:Math.max(ms,60)}:ms>=500?{ms}:{})}).then(()=>schedule(60)).catch(failure)
 };
 let wheel=0;
 screen.addEventListener('wheel',e=>{if(paused)return;e.preventDefault();if(Date.now()-wheel<450)return;wheel=Date.now();call('scroll',{display,direction:e.deltaY>0?'down':'up'}).catch(failure)},{passive:false});
 updateDevice();
}
function size(){
 const img=$('#screen');if(!img)return;
 const view=m.views.find(v=>v.display===display);
 const video=$('#motion.streaming');
 const ratio=video?video.width/video.height:img.naturalWidth?img.naturalWidth/img.naturalHeight:(view?.width||824)/(view?.height||1784);
 const rotating=$('.stage').classList.contains('wide')!==(ratio>1);
 $('.stage').classList.toggle('wide',ratio>1);
 const v=$('.viewer'),phone=$('.phone'),p=parseFloat(getComputedStyle(phone).padding)*2;
 const stage=$('.stage');
 // Lower the phone only when the header controls would cover its corners.
 const header=stage.querySelector('.row');
 const clearance=Math.max(...Array.from(header.children,el=>el.offsetWidth))+26;
 const naturalWidth=(stage.clientHeight-76-p)*ratio+p;
 stage.classList.toggle('fit-low',innerWidth>1140&&ratio<=1&&stage.clientWidth-naturalWidth<clearance*2);
 const h=Math.min(v.clientHeight-p,(v.clientWidth-p)/ratio);
 if(rotating&&phone.style.width){
  enter(phone,{opacity:.75,transform:'scale(.965)'});
  const label=$('#actions [data-do="rotate"] small');
  if(label)label.textContent=ratio>1?'Landscape':'Portrait';
 }
 phone.style.width=`${h*ratio+p}px`;phone.style.height=`${h+p}px`;
}
function graph(i,color){
 const values=samples.map(v=>v[i]),step=180/Math.max(1,values.length-1),max=Math.max(i?256:15,...values)*1.1;
 const points=values.map((v,j)=>`${180-(values.length-1-j)*step},${42-v/max*39}`).join(' ');
 return `<svg class="spark" viewBox="0 0 180 45" preserveAspectRatio="none"><defs><linearGradient id="g${i}" x2="0" y2="1"><stop stop-color="${color}" stop-opacity=".2"/><stop offset="1" stop-color="${color}" stop-opacity=".01"/></linearGradient></defs><polygon points="${180-(values.length-1)*step},45 ${points} 180,45" fill="url(#g${i})"/><polyline points="${points}" fill="none" stroke="${color}" stroke-width="2" stroke-linejoin="round"/><circle cx="178" cy="${42-values.at(-1)/max*39}" r="2.5" fill="${color}"/></svg>`
}
// Let the SVG renderer interpolate between samples without a JS animation loop.
function easeCharts(previous){
 if(!previous.length||reduced.matches||document.hidden)return;
 all('#metrics .spark').forEach((chart,i)=>{
  const before=previous[i];
  if(!before||before.querySelector('polyline').points.numberOfItems!==chart.querySelector('polyline').points.numberOfItems)return;
  for(const tag of ['polygon','polyline','circle']){
   const el=chart.querySelector(tag),attr=tag==='circle'?'cy':'points';
   const from=before.querySelector(tag).getAttribute(attr),to=el.getAttribute(attr);
   if(from===to)continue;
   const anim=document.createElementNS(chart.namespaceURI,'animate');
   for(const [k,v] of Object.entries({attributeName:attr,from,to,dur:'380ms',calcMode:'spline',keyTimes:'0;1',keySplines:'.2 0 0 1'}))anim.setAttribute(k,v);
   el.append(anim);anim.beginElement();
  }
 });
}
function resetFrame(){stopVideo();videoRetry=0;refreshId++;if(frameUrl)URL.revokeObjectURL(frameUrl);frameUrl=null;$('#screen')?.removeAttribute('src');schedule(0)}
function updateDevice(){
 const s=$('#screens');if(!s)return;
 if(!m.views.some(d=>d.display===display)&&m.views.length){display=m.views[0].display;resetFrame()}
 const options=m.views.map(d=>opt(d.display,d.display===0?'Main display':(m.apps.find(a=>a[0]===d.package)?.[1]||d.package||'Display')+' · '+d.display)).join('')||opt('','No display');
 if(s.dataset.options!==options){s.innerHTML=options;s.dataset.options=options}
 if(s.value!==String(display)&&m.views.length)s.value=display;
 $('.phone').hidden=!m.views.length;$('#standby').hidden=!!m.views.length;$('.rail').hidden=!m.views.length;
 for(const button of all('.stage [data-do="capture"],#pause,#actions [data-do="rotate"]'))button.disabled=!m.views.length;
 $('#standby').innerHTML=m.job?esc(m.job)+'…':btn('start','play',m.s.state==='running'?'Reconnect':'Start Android');
 if(!m.views.length){$('#live').textContent='Preview unavailable';if(session||frameUrl||$('#motion.streaming'))resetFrame()}
 size();
 const mem=(m.rss||0)/1024/1024;
 const previous=all('#metrics .spark');
 $('#metrics').innerHTML=[['CPU usage','cpu',m.cpu==null?'—':m.cpu.toFixed(1)+'%','var(--chart)','Avo VM process. 100% equals one CPU core.'],['Memory','memory-stick',m.rss==null?'—':mem.toFixed(2)+' GB','var(--chart2)','Resident memory of the Mac VM process.']].map(([label,k,value,color,title],i)=>`<div title="${title}"><div class="metric">${icon(k)}<small>${label}</small></div><strong>${value}</strong>${samples.length?graph(i,color):''}</div>`).join('');
 easeCharts(previous);
 $('#facts').innerHTML=`<span><small>Renderer</small> <b>${esc(m.s.renderer?.mode.toUpperCase()||'—')}</b></span><span><small>Frame cap</small> <b>${m.fps} FPS</b></span>`;
 function tile(id,k,label,sub,active=false){
  return `<button data-do="${id}" class="${active?'selected':''}" aria-label="${label} ${sub}">${icon(k)}<span>${label}<small>${sub}</small></span></button>`
 }
 const tiles=tile('rotate','rotate-cw','Rotation',$('.stage').classList.contains('wide')?'Landscape':'Portrait')+tile('root','shield-check','Root',m.root?(m.root.magisk?'On':'Off'):'Check',m.root?.magisk)+tile('wifi',m.wifi?'wifi':'wifi-off','Wi-Fi',m.wifi?'On':'Off',m.wifi)+tile('upload','package-open','Add APK','From file');
 if($('#actions').dataset.tiles!==tiles){$('#actions').innerHTML=tiles;$('#actions').dataset.tiles=tiles}
 const appStamp=JSON.stringify([m.apps,saved(appKey()),m.views.map(v=>v.package),display]);
 if($('#fav').dataset.apps!==appStamp){ $('#fav').dataset.apps=appStamp;$('#fav').innerHTML=appRows(orderedApps().slice(0,3));loadImages() }
}
let lastInput=0;
function schedule(ms){
 if(session)return;
 if(ms<=60)lastInput=performance.now();
 clearTimeout(wait);
 if(page==='device'&&!paused&&!document.hidden&&!dialog.open)wait=setTimeout(frame,ms)
}
async function frame(){
 syncVideo();if(session)return;
 if(streams||page!=='device'||document.hidden||paused||dialog.open)return;
 if(!m?.views.length){schedule(750);return}
 const id=refreshId;streams=true;
 try{
  const blob=await api('frame',{display});
  if(id!==refreshId||paused||session||page!=='device')return;
  const old=frameUrl;frameUrl=URL.createObjectURL(blob);const img=$('#screen');img.src=frameUrl;await img.decode();if(old)URL.revokeObjectURL(old);
  if(id!==refreshId||page!=='device')return;
  if(session||paused)return;
  $('#motion').classList.remove('streaming');size();$('#live').textContent=demo?'Demo display':`Screenshots · ${img.naturalWidth} × ${img.naturalHeight}`;
 }catch{if($('#live')&&!$('#motion.streaming'))$('#live').textContent='Reconnecting…'}
 finally{streams=false;if(!demo)schedule(performance.now()-lastInput<800?75:Number(localStorage.rate)||300)}
}
function appRows(list,extra=false){
 return list.map(([p,n,v])=>`<div class="row deviceRow"><div class="item"><div class="avatar" data-pkg="${esc(p)}">${icon('boxes')}</div><div><h3>${esc(n)}</h3><small>${esc(extra?p:'v'+v)}</small></div></div>${group((extra?btn('inspect:'+p,'ellipsis','','plain','App details'):'')+btn('launch:'+p,'',m.views.some(v=>v.package===p)?'Show':'Open'))}</div>`).join('')||'<div class="blank">No apps here yet</div>'
}
function loadImages(){
 all('[data-pkg]:not(:has(img))').forEach(async el=>{
  const pkg=el.dataset.pkg;
  try{if(!images.has(pkg))images.set(pkg,URL.createObjectURL(await api('icon',{pkg})));el.innerHTML=`<img src="${images.get(pkg)}" alt="">`}catch{}
 })
}
const human=s=>s.replace(/^avo_/,'').replaceAll('_',' ').replace(/^./,c=>c.toUpperCase());
function saved(k){
 try{const list=JSON.parse(localStorage.getItem(k));return Array.isArray(list)?list.filter(s=>typeof s==='string'):[]}catch{return []}
}
const storeList=(k,v)=>localStorage.setItem(k,JSON.stringify(v));
const favorites=()=>saved('avoPinnedTools');
const appKey=()=>`avoPinned:${m.id}`;
function orderedApps(){
 const pins=saved(appKey());
 return [...m.apps].sort(([p],[q])=>(pins.includes(p)?pins.indexOf(p):999)-(pins.includes(q)?pins.indexOf(q):999))
}
function editApps(){
 const pins=saved(appKey()).filter(p=>m.apps.some(([id])=>p===id));
 modal('App shortcuts',`<p>Pin up to three apps in the order you want. The remaining slots fill automatically.</p><div id="pinRows"></div><div class="row pinFooter"><small id="pinCount"></small>${btn('pinDone','check','Save','primary')}</div>`);
 const update=()=>{
  $('#pinRows').innerHTML=m.apps.map(([id,n])=>`<button class="pinApp" data-pin="${esc(id)}" aria-pressed="${pins.includes(id)}"><span class="avatar" data-pkg="${esc(id)}">${icon('apps')}</span>${esc(n)}<span>${pins.includes(id)?pins.indexOf(id)+1:icon('plus')}</span></button>`).join('');
  $('#pinCount').textContent=pins.length+' of 3 pinned';
  all('.pinApp').forEach(b=>{b.disabled=pins.length===3&&!pins.includes(b.dataset.pin);b.onclick=()=>{
   const i=pins.indexOf(b.dataset.pin);if(i>=0)pins.splice(i,1);else pins.push(b.dataset.pin);
   update();all('.pinApp').find(x=>x.dataset.pin===b.dataset.pin)?.focus()
  }});
  loadImages()
 };
 update();
 $('[data-do="pinDone"]').onclick=()=>{
  storeList(appKey(),pins);shareStyle({pins});dialog.close();updateDevice();toast('App shortcuts saved')
 }
}
const searchButton=$('#find');
searchButton.innerHTML=icon('search')+'<span>Search</span><kbd>⌘ K</kbd>';
function launcher(){
 if(!m||(!demo&&!key))return;
 modal('Quick search',`<label class="finder">${icon('search')}<input type="search" id="findQuery" autocomplete="off" role="combobox" aria-label="Search apps, actions and tools" aria-autocomplete="list" aria-expanded="true" aria-controls="matches" placeholder="Find an app or tool"></label><div id="matches" role="listbox"></div><small class="hints">↑ ↓ Navigate &nbsp; · &nbsp; Enter Select &nbsp; · &nbsp; Esc Close</small>`);
 const input=$('#findQuery'),results=$('#matches');
 const entries=[
  ...orderedApps().map(([p,n])=>['launch:'+p,n,'App','apps',p]),
  ...[['save','Create checkpoint','save'],['rotate','Rotate display','rotate-cw'],['upload','Add APK','upload'],['performance','Performance settings','tune'],['power','Power menu','power'],['mirror','Native mirror','monitor']].map(([a,l,i])=>[a,l,'Action',i,'']),
  ...Object.entries(pages).map(([p,[k,n]])=>['page:'+p,n,'Page',k,'']),
  ...tools.map(t=>['tool:'+t.name.slice(4),human(t.name),'Tool','square-terminal',t.name+' '+t.description])
 ];
 const recent=saved('avoRecent'),pins=favorites();
 let active=0;
 function highlight(index){
  const options=[...results.children];if(!options.length)return;
  active=(index+options.length)%options.length;
  options.forEach((b,i)=>b.setAttribute('aria-selected',String(i===active)));
  const b=options[active];input.setAttribute('aria-activedescendant',b.id);b.scrollIntoView({block:'nearest'})
 }
 function show(){
  const q=input.value.trim().toLowerCase();
  const score=([a,n,type])=>q?(n.toLowerCase()===q?100:n.toLowerCase().startsWith(q)?80:n.toLowerCase().includes(q)?50:0):recent.includes(a)?200-recent.indexOf(a):pins.includes(a.slice(5))?100:type==='App'?50:0;
  const hits=entries.filter(([,n,,,detail])=>q.split(/\s+/).every(w=>(n+' '+detail).toLowerCase().includes(w))).sort((a,b)=>score(b)-score(a)).slice(0,q?30:10);
  results.innerHTML=hits.map(([id,n,type,k,detail],i)=>`<button type="button" role="option" tabindex="-1" id="hit-${i}" data-hit="${esc(id)}">${type==='App'?`<span class="avatar" data-pkg="${esc(detail)}">${icon(k)}</span>`:icon(k)}<span>${esc(n)}</span><small>${type}</small></button>`).join('');
  input.removeAttribute('aria-activedescendant');
  if(!hits.length){results.innerHTML='<p class="blank">No matches. Try a shorter search.</p>';return}
  loadImages();highlight(0);
 }
 input.oninput=show;
 input.onkeydown=e=>{
  if(['ArrowUp','ArrowDown','Enter'].includes(e.key)){
   e.preventDefault();
   if(e.key==='Enter')results.querySelector('[aria-selected=true]')?.click();
   else if(results.querySelector('button'))highlight(active+(e.key==='ArrowUp'?-1:1))
  }
 };
 results.onclick=e=>{
  const id=e.target.closest('[data-hit]')?.dataset.hit;if(!id)return;
  storeList('avoRecent',[id,...recent.filter(s=>s!==id)].slice(0,5));
  dialog.close();
  if(id.startsWith('page:'))location.hash=id.slice(5);
  else act(id).catch(failure)
 };
 show();input.focus()
}
searchButton.onclick=launcher;
document.addEventListener('keydown',e=>{
 if((!demo&&!key)||!m||dialog.open||e.isComposing||e.repeat)return;
 if((e.metaKey||e.ctrlKey)&&e.key.toLowerCase()==='k'){e.preventDefault();launcher();return}
 if(e.altKey||e.ctrlKey||e.metaKey||e.target.closest('input,textarea,select,[contenteditable]'))return;
 if(e.key==='/'){e.preventDefault();launcher()}
 if(page==='device'&&e.key.toLowerCase()==='f'){e.preventDefault();act('full').catch(failure)}
});
function star(on){
 return `<svg class="star" width="20" height="20" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3l2.8 5.8 6.4.9-4.6 4.5 1.1 6.4-5.7-3-5.7 3 1.1-6.4-4.6-4.5 6.4-.9Z" stroke="currentColor" stroke-linejoin="round" stroke-width="1.8" fill="${on?'currentColor':'none'}"/></svg>`
}
function graphicsFields(v){
 return `<label>Graphics setting<select id="override">${v.oneOf.map(o=>opt(o.properties.field.const,human(o.properties.field.const.replace(/([A-Z])/g,' $1').toLowerCase()))).join('')}</select></label><div id="overrideValue"></div>`
}
function configureForm(form,props){
 if(props.change?.oneOf){
  const picker=form.querySelector('#override');
  const update=()=>{
   const v=props.change.oneOf.find(o=>o.properties.field.const===picker.value).properties.value;
   $('#overrideValue').innerHTML=field('change',v,true);
   if(v.minimum!=null)$('#overrideValue').insertAdjacentHTML('beforeend',`<small>Range ${v.minimum}–${v.maximum}${picker.value==='renderScale'?'%':' px'}</small>`)
  };
  picker.onchange=update;update()
 }
 if(props.keys?.items){
  const keys=[];
  const render=()=>{
   $('#sequence').innerHTML=keys.map((k,i)=>`<button type="button" data-index="${i}" title="Remove ${esc(k)}">${esc(k)}${icon('x')}</button>`).join('');
   $('#addKey').disabled=keys.length>=10;
   $('#keyValues').value=JSON.stringify(keys);
   $('#sequence').onclick=e=>{const b=e.target.closest('button');if(b){keys.splice(+b.dataset.index,1);render()}}
  };
  $('#addKey').onclick=()=>{keys.push($('#keyOption').value);render()};render()
 }
}
function keyPicker(v){
 return `<label>Navigation keys (up to 10)<div class="row"><select id="keyOption">${v.items.enum.map(k=>opt(k)).join('')}</select><button id="addKey" type="button">${icon('plus')}Add</button></div></label><div id="sequence" class="cluster"></div><input type="hidden" name="keys" id="keyValues">`
}
const readable={checkpoint:'Create checkpoint',type:'Send text',set_app_graphics:'Apply graphics',key_sequence:'Send keys',set_fps:'Apply frame cap',set_animations:'Apply speed'};
function toolResult(name,out,r){
 if(name==='checkpoint'&&r?.id){
  out.textContent='Checkpoint saved · '+(r.detail||r.id);
  return
 }
 if(typeof r==='object'&&r!==null&&Object.hasOwn(r,'pass')){
  out.textContent=(r.pass===null?'Insufficient data':r.pass?'Passed':'Failed')+'\n'+pretty(r);
 }else out.textContent=r==='ok'?'Done':pretty(r)
}
function library(){
 content.innerHTML=`<div class="toolsbar"><label class="toolSearch">${icon('search')}<input type="search" id="search" aria-label="Search tools" placeholder="Search by name or function…"></label><select id="category" aria-label="Category">${['All tools','Starred','Device','Apps','Performance','Network','Lab','Input','Recovery'].map(x=>opt(x)).join('')}</select></div><div class="row results"><small id="count"></small><button class="link" id="clearTools">Reset filters</button></div><div class="grid"></div>`;
 const filter=()=>{
  const query=$('#search').value.trim().toLowerCase(),cat=$('#category').value,pins=favorites();
  const result=tools.filter(t=>{
   const s=t.name.slice(4),section=/^(apk_|assert_|lab_|test_|root)/.test(s)?'Lab':/^(app|user_apps|disabled|launch)/.test(s)?'Apps':/network|signal|radio|wifi|cellular/.test(s)?'Network':/recovery|checkpoint|storage/.test(s)?'Recovery':/cpu|memory|hardware|fps|thermal|graphics|gpu|balloon|refresh|power_policy/.test(s)?'Performance':/tap|swipe|press|drag|type|keyboard|key|scroll|rotate|volume|media/.test(s)?'Input':'Device';
   return (cat==='All tools'||cat===section||cat==='Starred'&&pins.includes(s))&&`${human(t.name)} ${t.name} ${t.description}`.toLowerCase().includes(query)
  });
  result.sort((a,b)=>Number(pins.includes(b.name.slice(4)))-Number(pins.includes(a.name.slice(4))));
  $('#count').textContent=result.length+' of '+tools.length+' tools';
  $('#clearTools').hidden=!query&&cat==='All tools';
  $('.grid').innerHTML=result.map(t=>{
   const id=t.name.slice(4),pinned=pins.includes(id);
   return `<article class="toolWrap"><button class="card tool" data-do="tool:${id}"><span class="toolTitle">${esc(human(t.name))}</span><small>${esc(t.description)}</small></button><button class="pinTool plain icon" aria-pressed="${pinned}" data-star="${id}" aria-label="${pinned?'Unstar':'Star'} ${esc(human(t.name))}">${star(pinned)}</button></article>`
  }).join('')||'<p class="blank">'+(cat==='Starred'&&!query?'Star any tool to keep it here.':'No matching tools')+'</p>'
 };
 $('.grid').onclick=e=>{
  const k=e.target.closest('[data-star]')?.dataset.star;if(!k)return;
  const pins=favorites(),on=pins.includes(k);
  storeList('avoPinnedTools',on?pins.filter(n=>n!==k):[k,...pins]);shareStyle({stars:favorites()});
  toast(on?'Removed from starred':'Starred · '+human(k));filter();
  $('[data-star="'+k+'"]')?.focus({preventScroll:true})
 };
 $('#clearTools').onclick=()=>{$('#search').value='';$('#category').value='All tools';filter();$('#search').focus()};
 $('#search').oninput=filter;$('#category').onchange=filter;filter();
}
function field(k,v,required){
 if(k==='change'&&v.oneOf)return graphicsFields(v);
 if(k==='keys'&&v.items)return keyPicker(v);
 let choice=v.enum||v.anyOf?.map(a=>a.const);
 const attrs=`name="${k}" ${required?'required':''}`;
 const initial=v.default??(k==='display'?display:'');
 const hint=v.minimum!=null?` min="${v.minimum}" max="${v.maximum}"`:'';
 if(v.type==='boolean')choice=['true','false'];
 let tag;
 if(choice)tag=`<select ${attrs}>${required?'':opt('','Default')}${choice.map(c=>opt(c)).join('')}</select>`;
 else if(v.oneOf||v.type==='array'||v.type==='object')tag=`<textarea ${attrs} rows="3" placeholder="${esc(k==='change'?'{"field":"orientation","value":"landscape"}':'["TAB","ENTER"]')}"></textarea>`;
 else tag=`<input ${attrs} ${hint} type="${['number','integer'].includes(v.type)?'number':'text'}" step="${v.type==='integer'?'1':'any'}" value="${esc(initial)}" ${k==='package'?'list="pkgList"':''} ${k==='file'||k==='before'||k==='after'?'list="apkList"':''}>`;
 return `<label>${human(k)}${required?'':' (optional)'}${tag}</label>`
}
function tool(name,defaults={}){
 const t=tools.find(t=>t.name==='avo_'+name),props=t.inputSchema.properties;
 const label=readable[name]||human(name);
 modal(label,`<p>${esc(t.description)}</p><form>${Object.entries(props).map(([k,v])=>field(k,v,t.inputSchema.required?.includes(k))).join('')}<button class="primary">${icon(name==='checkpoint'?'save':'play')} ${readable[name]||'Run tool'}</button></form><datalist id="pkgList">${m.apps.map(a=>opt(a[0],a[1])).join('')}</datalist><datalist id="apkList"></datalist><pre id="response"></pre><div id="shot"></div>`);
 if(name.startsWith('apk_'))call('apk_list').then(r=>{if($('#apkList'))$('#apkList').innerHTML=r.files.map(f=>opt(f)).join('')}).catch(failure);
 const form=body.querySelector('form');
 configureForm(form,props);
 for(const [k,v] of Object.entries(defaults))if(form.elements.namedItem(k))form.elements.namedItem(k).value=v;
 form.onsubmit=async e=>{
  e.preventDefault();const out=$('#response'),shot=$('#shot'),button=form.querySelector('button.primary');button.disabled=true;out.textContent='Running…';shot.innerHTML='';body.querySelector('[data-do=copyResult]')?.remove();
  try{
   const args={};
   for(const [k,s] of new FormData(form)){
    if(s==='')continue;
    const v=props[k];
    if(k==='change'&&v.oneOf){
     const control=form.elements.namedItem('change');
     args.change={field:$('#override').value,value:control.type==='number'?Number(s):s};continue
    }
    if(k==='keys'&&s==='[]')throw Error('Add a key before sending.');
    args[k]=v.type==='boolean'?s==='true':v.type==='integer'||v.type==='number'||v.anyOf?Number(s):v.type==='array'||v.oneOf||v.type==='object'?JSON.parse(s):s
   }
   const r=await call(name,args);
   if(r?.png){const image=new Image();image.src='data:image/png;base64,'+r.png;image.style.maxWidth='100%';shot.append(image);out.textContent=''}else toolResult(name,out,r);
   if(!out.isConnected)return;
   if(name==='type'||name==='checkpoint'){
    dialog.close();toast(name==='checkpoint'?'Checkpoint saved':'Text sent');schedule(0)
   }else if(out.textContent){
    out.insertAdjacentHTML('afterend',btn('copyResult','copy','Copy result','link'));
    const copy=out.nextElementSibling;
    copy.onclick=async()=>{try{await navigator.clipboard.writeText(out.textContent);copy.textContent='Copied'}catch{copy.textContent='Copy unavailable'}};
    out.scrollIntoView({block:'nearest'})
   }
   refresh();
  }catch(err){out.textContent=err.message}finally{button.disabled=false}
 };
}
async function apps(){
 content.innerHTML=`<div class="section"><div class="card">${row('<h2>Installed apps</h2>',btn('tool:launch','play','Launch by ID','link'))}${appRows(m.apps,true)}</div><div class="card">${row('<h2>APK library</h2>',btn('tool:apk_compare','layers','Compare','link'))}<div id="files">Loading…</div></div></div>`;
 loadImages();
 const data=await call('apk_list');
 if($('#files'))$('#files').innerHTML=data.files.map((file,i)=>`<div class="row deviceRow"><div class="item">${icon('file-box')}<div>${esc(file)}</div></div>${group(btn('review:'+i,'','Inspect')+btn('install:'+i,'','Install'))}</div>`).join('')||'<p class="muted">Add a local APK to review or install it.</p>';
 files=data.files;
}
let files=[];
async function recovery(){
 content.innerHTML=`<div class="section"><div class="card" id="watcher">Checking watcher…</div><div class="card">${row('<h2>Restore points</h2>',btn('save','plus','New','link'))}${m.points.map(p=>`<div class="deviceRow row"><div class="item"><span class="avatar">${icon('layers')}</span><div><h3>${esc(p.detail||human(p.reason))}</h3><small>${fmt(p.createdAt)} · ${esc(p.android)}${p.settings?.rooted?' · Rooted':''}</small></div></div>${btn('restore:'+p.id,'','Restore')}</div>`).join('')||'No restore points'}</div></div>`;
 const r=await call('recovery_status');
 if($('#watcher'))$('#watcher').innerHTML=row('<h2>Automatic recovery</h2>',badge(r.watcherRunning?'Watching':'Inactive',r.watcherRunning))+'<p class="muted">Keeps 7 daily, 5 close and 3 failure checkpoints on this Mac. Checkpoints save apps and disk data. Close and failure detection is best effort.</p>'+btn('tool:recovery_status','logs','View details','link')
}
let netTimer;
async function network(){
 clearTimeout(netTimer);
 content.innerHTML=`<div class="section"><div class="card">${row('<h2>Connection settings</h2>',badge(m.wifi?'Wi-Fi on':'Wi-Fi off',m.wifi))}${group(btn('wifi','wifi','Wi-Fi')+btn('tool:set_network_speed','gauge','Speed · '+m.speed)+btn('tool:set_cellular','radio','Cellular')+btn('tool:set_radio','radio-tower','Radio')+btn('tool:set_signal','activity','Signal'))}</div><div class="card"><div class="row"><h2>Socket monitor</h2><div id="netButton"></div></div><p class="muted">Avo VM connection metadata only. Brief connections may be missed. Monitoring continues here until stopped or the service restarts.</p><div id="events"></div></div></div>`;
 await net()
}
async function net(){
 clearTimeout(netTimer);if(page!=='network')return;
 if(document.hidden){netTimer=setTimeout(()=>net().catch(failure),3000);return}
 const data=await call('network',{action:'recent'});
 if(!$('#events'))return;
 $('#netButton').innerHTML=btn('network-'+(data.enabled?'off':'on'),data.enabled?'pause':'play',data.enabled?'Stop':'Start','primary');
 $('#events').innerHTML=data.events.reverse().map(e=>`<div class="row deviceRow"><div class="item">${badge(e.event,e.event==='seen')}<div>${esc(e.peer)}</div></div><small>${fmt(e.time)}</small></div>`).join('')||'<div class="blank">No connection events</div>';
 if(data.enabled)netTimer=setTimeout(()=>net().catch(failure),2000)
}
function navigate(){
 if(!m)return;
 if(location.hash.slice(1)!==page)window.scrollTo(0,0);
 paused=false;
 const k=location.hash.slice(1);page=Object.hasOwn(pages,k)?k:'device';
 stopVideo();resize?.disconnect();refreshId++;if(frameUrl)URL.revokeObjectURL(frameUrl);frameUrl=null;clearTimeout(wait);clearTimeout(netTimer);
 $('nav').innerHTML=Object.entries(pages).map(([p,[ic,title]])=>`<a href="#${p}" ${p===page?'aria-current="page"':''} class="${p===page?'active':''}">${icon(ic)}${title}</a>`).join('');
 alignTab();dialog.close();renderHeading();
 document.title=(demo?'Demo · ':'')+pages[page][1]+' · Pixel Flight Deck';
 Promise.resolve(({device,apps,tools:library,network,recovery})[page]()).catch(failure);
 if(page==='device'){schedule(0);syncVideo()}
}
async function refresh(){
 if(refreshing||document.hidden)return;
 refreshing=true;
 try{
  const old=m;m=await api('machine');receiveStyle(m.preferences);
  if(!old?.views.length&&m.views.length)schedule(0);
  samples.splice(0,samples.length,...m.stats);
  if(!page)navigate();
  else{
   if(old.s.state!==m.s.state||old.job!==m.job||old.points.length!==m.points.length||old.apps.length!==m.apps.length)renderHeading();
   if(page==='device'){updateDevice();syncVideo()}
   if(!dialog.open&&((page==='recovery'&&old.points.length!==m.points.length)||(page==='apps'&&JSON.stringify(old.apps)!==JSON.stringify(m.apps))))navigate()
  }
 }catch(e){if($('#live'))$('#live').textContent='Service unavailable';if(!m)throw e;if(!demo&&!localStorage.avoKey)location.reload()}
 finally{refreshing=false}
}
function confirmAction(title,text,label,fn){
 modal(title,`<p>${esc(text)}</p><form><button class="primary">${esc(label)}</button></form><pre id="response"></pre>`);
 const form=$('#body form');
 form.insertAdjacentHTML('beforeend','<button type="button" class="cancel">Cancel</button>');
 form.querySelector('.cancel').onclick=()=>dialog.close();
 form.onsubmit=async e=>{
  e.preventDefault();form.querySelector('.cancel').disabled=true;const b=e.target.querySelector('button'),out=$('#response');b.disabled=true;b.textContent='Working…';
  try{await fn();if(out.isConnected)dialog.close();await refresh();toast('Completed · '+title);if(page!=='device'&&!dialog.open)navigate()}
  catch(err){out.textContent=err.message;b.disabled=false;b.textContent=label;form.querySelector('.cancel').disabled=false}
 }
}
const manage=(command,extras={})=>api('command',{command,confirm:command,...extras});
function showDemoGuide(){
 modal('Try Pixel Flight Deck',`<p>This preview uses sample data. No device is connected.</p>
 <p>Open Clock, Gallery or Notes, use Home to return, or try Rotation. Save a sample checkpoint and find it under Recovery.</p>
 <p>Search all ${tools.length} tool forms. Try Status to see a simulated result. Reload to reset the device. Appearance choices stay in this browser.</p>${group(btn('tool:status','play','Try status','primary')+btn('reloadDemo','refresh-cw','Reset demo'))}`);
}
async function act(action){
 const [id,arg]=action.split(':');
 if(demo&&['power','restore','upload','root','mirror','forget','capture','type','sound','network-on'].includes(id))return showDemoGuide();
 switch(id){
 case 'guide':showDemoGuide();break;
 case 'reloadDemo':location.reload();break;
 case 'editApps':editApps();break;
 case 'copy':await navigator.clipboard.writeText(m.id);toast('Device ID copied');break;
 case 'forget':confirmAction('Unpair this browser?', 'To reconnect, open Dashboard.command from your Mac. Your Android apps and checkpoints will stay intact.', 'Unpair',async()=>{localStorage.removeItem('avoKey');location.reload()});break;
 case 'save':{
  const now=new Date();
  tool('checkpoint',{name:'Snapshot '+new Date(now-now.getTimezoneOffset()*60000).toISOString().slice(0,16).replace('T',' ').replace(':','-')});
  body.querySelector('input[name=name]').select();break
 }
 case 'power':modal('Power',`<p>Stopping or restarting closes Android apps. Avo will save a checkpoint first.</p>${group(btn('start','play','Start / resume')+btn('restart','refresh-cw','Restart')+btn('stop','power','Stop'))}`);break;
 case 'start':await call('start');dialog.close();await refresh();schedule(0);break;
 case 'stop':case 'restart':confirmAction(human(id)+' Android','Save edits before continuing. Android will close its current apps.',human(id),()=>manage(id));break;
 case 'root':{
  if(!m.root)return tool('root_status');
  const cmd=m.root.magisk?'root off':'root on';
  confirmAction('Turn '+cmd+'?','Changing Magisk restarts Android. The debug shell can still run as root with Magisk off. Save any open work first.','Turn '+cmd,()=>manage(cmd));break
 }
 case 'restore':confirmAction('Restore checkpoint?',`Roll back Android apps and data to ${m.points.find(p=>p.id===arg)?.detail||arg}. Avo will save the current disk before restoring.`,'Restore',()=>manage('restore',{id:arg}));break;
 case 'wifi':{const value=!m.wifi;confirmAction('Turn Wi-Fi '+(value?'on':'off')+'?',value?'Reconnect Android to Wi-Fi.':'This can interrupt current downloads and sessions.','Apply',()=>call('set_wifi',{value}));break}
 case 'mirror':await manage('mirror');toast('Opening native mirror on Mac');break;
 case 'full':if(document.fullscreenElement)await document.exitFullscreen();else await $('.stage').requestFullscreen();break;
 case 'capture':{
  const video=$('#motion.streaming');
  if(!frameUrl&&!video)throw Error('Wait for the first frame');
  const a=document.createElement('a');a.href=video?video.toDataURL('image/png'):frameUrl;a.download='Pixel Flight Deck-'+Date.now()+'.png';a.click();toast('Screenshot saved');break
 }
 case 'pause':setPaused(!paused);break;
 case 'back':case 'home':case 'switch':await call('key',{display,key:id==='switch'?'APP_SWITCH':id.toUpperCase()});schedule(0);break;
 case 'type':tool('type',{display});break;
 case 'rotate':rotation();break;
 case 'angle':await call('rotate',{display,mode:arg});dialog.close();toast(arg==='auto'?'Auto-rotate on':'Rotation set to '+arg+'°');await refresh();schedule(0);break;
 case 'sound':modal('Media controls',`<p>Android playback and volume</p>${group(btn('tool:media_control','play','Playback')+btn('vol:lower','volume-1','Lower')+btn('vol:raise','volume-2','Raise'))}<pre id="response"></pre>`);break;
 case 'vol':$('#response').textContent=pretty(await call('adjust_volume',{direction:arg}));break;
 case 'performance':modal('Performance',`<p>${m.cores} virtual CPUs · ${m.ram/1024} GB allocated · ${esc(m.s.renderer?.detail)}</p>${group(btn('tool:set_fps','gauge','Frame cap')+btn('tool:set_animations','zap','Animations')+btn('tool:graphics','monitor','Graphics')+btn('tool:cpu','cpu','CPU usage')+btn('tool:memory','memory-stick','Memory')+btn('tool:thermal','activity','Thermals'))}`);break;
 case 'tool':tool(arg);break;
 case 'launch':{
  const current=(await call('displays')).find(v=>v.package===arg);
  if(current){
   await refresh();display=current.display;
   if(page!=='device')location.hash='device';else{resetFrame();setPaused(false);updateDevice()}
   toast('Showing '+(m.apps.find(a=>a[0]===arg)?.[1]||arg));break
  }
  toast('Opening '+(m.apps.find(a=>a[0]===arg)?.[1]||arg)+'…');
  await call('launch',{package:arg,display:0});
  const view=await call('wait_app',{package:arg,timeout:10000});toast('App opened');
  await refresh();display=view.display;if(page!=='device')location.hash='device';else{resetFrame();setPaused(false);updateDevice()}
  setTimeout(async()=>{try{const other=(await call('displays')).find(d=>d.package===arg);if(other&&page==='device'&&display===view.display){await refresh();display=other.display;resetFrame();updateDevice()}}catch{}},2200);break
 }
 case 'inspect':modal('App controls',`<p>${esc(arg)}</p>${group(['app_info','app_frames','app_memory','app_graphics','set_app_graphics','app_settings'].map(k=>btn('pkg:'+k+':'+arg,'',human(k))).join(''))}`);break;
 case 'pkg':tool(arg,{package:action.split(':')[2]});break;
 case 'recent':modal('Recent activity',m.log.map(l=>`<div class="row deviceRow">${esc(human(l.name))} ${badge(l.ok?'Done':'Failed',l.ok)}<small>${fmt(l.at)}</small></div>`).join('')||'No recent actions');break;
 case 'network-clear':case 'network-on':case 'network-off':await call('network',{action:id.slice(8)});await net();break;
 case 'upload':modal('Add APK',`<p>Stage an authorized APK in your local library for inspection. Installation is a separate step. Maximum 512 MiB.</p><form><label>APK file<input required type="file" accept=".apk"></label><button class="primary">Add to library</button></form><pre id="response"></pre>`);
  $('#body form').onsubmit=async e=>{e.preventDefault();const b=e.target.querySelector('button');b.disabled=true;try{const file=e.target.querySelector('input').files[0];await api('upload',{},file);dialog.close();if(page==='apps')await apps();else location.hash='apps'}catch(err){failure(err)}finally{b.disabled=false}};break;
 case 'review':modal('APK inspection',`<p>${esc(files[arg])}</p>${group(['manifest','structure','signature','assert_hash','assert_signer'].map(k=>btn('apk:'+k+':'+arg,'',human(k))).join(''))}`);break;
 case 'apk':tool('apk_'+arg,{file:files[action.split(':')[2]]});break;
 case 'install':{const file=files[arg];confirmAction('Install APK?',`Install ${file} on Android? Only install apps from sources you trust.`,'Verify and install',()=>manage('install',{file}));break}
 }
}
document.addEventListener('click',async e=>{
 const b=e.target.closest('[data-do]');if(!b)return;
 const lock=/^(launch:|angle:|start$|mirror$)/.test(b.dataset.do);
 if(lock){b.disabled=true;b.setAttribute('aria-busy','true')}
 try{await act(b.dataset.do)}catch(err){failure(err)}
 finally{if(lock){b.disabled=false;b.removeAttribute('aria-busy')}}
});
window.onhashchange=navigate;
window.addEventListener('pagehide',()=>stopVideo());
document.addEventListener('visibilitychange',()=>{syncVideo();if(!document.hidden&&(demo||key)&&tools.length){refresh().catch(failure);schedule(0)}});
async function init(){
 if(demo){
  tools=await api('tools');
  $('#prefs').onclick=showDemoGuide;
  await refresh();
  return;
 }
 if(location.hash.startsWith('#pair=')){
  const code=location.hash.slice(6);history.replaceState(null,'','/');
  key=(await api('pair',{code})).key;localStorage.avoKey=key;
 }
 if(!key)throw Error('Browser not paired');
 tools=await api('tools');await refresh();
 setInterval(()=>refresh().catch(failure),3500)
}
init().catch(e=>{key=null;content.innerHTML=`<div class="card paired"><h2>Connect this browser</h2><p>${esc(e.message)}. On your Mac, open <b>Applications → Avo Controls → Dashboard.command</b> in your home folder to pair your browser.</p>${btn('reload','refresh-cw','Try again')}</div>`;content.querySelector('button').onclick=()=>location.reload()})
