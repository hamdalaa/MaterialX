// The demo runs entirely in the tab. No device bridge, uploads or pairing.
const apps=[
  ['demo.clock','Clock','8.1','#f2b8ba','<circle r="14" fill="#fff"/><path d="M0 -10V0L7 5" fill="none" stroke="#492135" stroke-width="3" stroke-linecap="round"/>'],
  ['demo.gallery','Gallery','3.2','#a4d5ff','<path d="M-17 11L-5 -6L1 2L7 -5L17 11Z" fill="#204994"/><circle cx="5" cy="-10" r="4" fill="#fff"/>'],
  ['demo.notes','Notes','2.4','#ffdf8b','<rect x="-11" y="-14" width="22" height="28" rx="4" fill="#fff"/><path d="M-6 -6h12M-6 0h12M-6 6h7" stroke="#b47219" stroke-width="2"/>']
];
const svg=(width,height,body)=>new Blob([
  '<svg xmlns="http://www.w3.org/2000/svg" width="'+width+'" height="'+height+'" viewBox="0 0 '+width+' '+height+'">'+body+'</svg>'
],{type:'image/svg+xml'});
const icon=app=>'<circle r="24" fill="'+app[3]+'"/>'+app[4];
const unavailable=()=>{throw Error('Preview only. This action needs a connected device outside the demo.')};

function screen(view){
  const {width:w,height:h}=view;
  const app=apps.find(row=>row[0]===view.package);
  const contents={
    'demo.clock':'09:41',
    'demo.gallery':'3 photos',
    'demo.notes':'Ideas'
  };
  const tiles=apps.map((item,i)=>'<g transform="translate('+((i-1)*82)+' 0)">'+icon(item)+'</g>').join('');
  const home=`<text x="${w/2}" y="${h*.34}" font-size="68" font-weight="400" letter-spacing="-2">09:41</text>
    <text x="${w/2}" y="${h*.34+29}" font-size="15">Tue, Jun 9 · 24°</text>
    <g transform="translate(${w/2} ${h-83})">${tiles}</g>`;
  const open=app?`<rect width="${w}" height="${h}" fill="${app[3]}"/>
    <g transform="translate(${w/2} ${h/2-76}) scale(1.8)">${icon(app)}</g>
    <text x="${w/2}" y="${h/2}" font-size="18">${app[1]}</text>
    <text x="${w/2}" y="${h/2+56}" font-size="42">${contents[app[0]]}</text>`:home;
  return svg(w,h,`<rect width="100%" height="100%" fill="#d9e6ff"/>
    <svg width="100%" height="100%" viewBox="0 0 360 780" preserveAspectRatio="none">
      <path fill="#b2ccff" d="M0 0H360V310Q254 150 0 305Z"/>
      <path fill="#81a8f1" d="M0 405Q185 376 360 142V780H0Z"/>
      <path fill="#405fbb" d="M0 305Q330 445 360 665V780H0Z"/>
      <path fill="#263978" d="M0 710Q176 434 360 516V780H0Z"/>
      <circle cx="310" cy="420" r="116" fill="#ffbc9c"/>
      <circle cx="310" cy="420" r="67" fill="#ed8459"/>
    </svg>
    <g font-family="Helvetica Neue,Arial,sans-serif" text-anchor="middle" fill="#182b54">${open}
      <text x="38" y="22" font-size="12" font-weight="bold">9:41</text>
      <rect x="${w-38}" y="12" width="18" height="9" rx="2"/>
      <circle cx="${w/2}" cy="16" r="6" fill="#14151b"/>
      <rect x="${w/2-53}" y="${h-14}" width="106" height="4" rx="2" fill="${app?'#182b54':'white'}"/>
    </g>`);
}

export function createDemo(tools) {
  const view={display:0,width:360,height:780,package:'demo.home'};
  const stats=Array.from({length:31},(_,i)=>[13+4*Math.sin(i*1.4)+i%7,1810+55*Math.sin(i/4)+i*6]);
  const state={
    id:'preview',name:'Demo device',s:{state:'running',androidVersion:'Android 17',renderer:{detail:'Apple silicon',mode:'GPU'}},
    views:[view],apps:apps.map(row=>row.slice(0,3)),root:{magisk:false},wifi:true,speed:'Full',
    stats,cpu:stats.at(-1)[0],rss:stats.at(-1)[1]*1024,ram:8192,cores:8,fps:60,
    points:[{id:'first',detail:'Clean install',createdAt:Date.now()-3600000,android:'Android 17'}],log:[]
  };
  let rotation='free';
  function call(name,args={}){
    switch(name){
      case 'avo_status': return state.s;
      case 'avo_display_info': return {rotation};
      case 'avo_displays': return [view];
      case 'avo_wait_app': return view;
      case 'avo_launch':
        if(!apps.some(row=>row[0]===args.package))return unavailable();
        view.package=args.package;
        return view;
      case 'avo_key':
        if(!['HOME','BACK'].includes(args.key))return unavailable();
        view.package='demo.home';
        return {};
      case 'avo_tap': {
        const index=Math.round((args.x-view.width/2)/82)+1;
        if(view.package!=='demo.home'||!apps[index]||
           Math.hypot(args.x-view.width/2-(index-1)*82,args.y-view.height+83)>26)return unavailable();
        view.package=apps[index][0];
        return {};
      }
      case 'avo_rotate': {
        if(!['auto','0','90','270'].includes(args.mode))return unavailable();
        const wide=['90','270'].includes(args.mode);
        rotation=args.mode==='auto'?'free':'lock '+Number(args.mode)/90;
        Object.assign(view,{width:wide?780:360,height:wide?360:780});
        return {};
      }
      case 'avo_set_wifi': state.wifi=args.value;return {wifi:state.wifi};
      case 'avo_apk_list': return {files:[]};
      case 'avo_network': if(args.action==='recent')return {events:[],enabled:false};return unavailable();
      case 'avo_recovery_status': return {watcherRunning:false};
      case 'avo_checkpoint': {
        const point={id:String(state.points.length),detail:args.name,createdAt:Date.now(),android:'Android 17'};
        state.points.unshift(point);
        return point;
      }
      default:return unavailable();
    }
  }
  return async (path,args={})=>{
    switch(path){
      case 'machine':return structuredClone(state);
      case 'tools':return tools;
      case 'frame':return screen(view);
      case 'icon':return svg(48,48,'<g transform="translate(24 24)">'+icon(apps.find(row=>row[0]===args.pkg))+'</g>');
      case 'call':return structuredClone(call(args.name,args.args));
      default:return unavailable();
    }
  };
}
