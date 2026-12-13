import {z} from 'zod';
import {setTimeout as sleep} from 'node:timers/promises';
import * as device from './device.mjs';

const int=(min,max)=>z.number().int().min(min).max(max);
const display=int(0,65535).default(0);
const xy=int(0,8191);
const point={display,x:xy,y:xy};
const pkg={package:z.string().max(210).regex(/^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$/)};
const timeout=int(100,20000).default(5000);

async function target(id,displays){
 const d=(await displays()).find(x=>x.display===id);
 if(!d)throw Error('Unknown display. Check avo_displays.');
 return d;
}
async function waitFor(test,ms){
 const until=Date.now()+ms;
 do{
  const result=await test();
  if(result)return result;
  await sleep(250);
 }while(Date.now()<until);
 throw Error('Condition timed out');
}
export function extend(register,api=device){
 const {shell,ctl,config,displays,waitReady}=api;
 const json=async(...args)=>JSON.parse(await ctl(...args));
 const read=(name,desc,args,fn,guest=true)=>register(name,desc,args,fn,guest,true);
 const host=(name,desc,fn)=>read(name,desc,{},fn,false);
 const configView=(name,desc,fields)=>host(name,desc,async()=>{
  const c=await config();
  return Object.fromEntries(fields.map(k=>[k,c[k]]));
 });
 function setting(name,desc,key,schema){
  register(name,desc,{value:schema},async({value})=>{
   await ctl('config',key+'='+value);
   const actual=(await config())[key];
   if(actual!==value)throw Error('Setting did not take effect');
   return {[key]:actual};
  },false);
 }
 host('identity','Stable virtual device storage ID and name shared with the local recovery controls.',async()=>{
  const data=(await json('storage')).data;
  const id=data.id.toLowerCase();
  return {id,name:'Pixel-'+id.slice(0,8),android:data.android};
 });
 host('recovery_status','Local checkpoint watcher state and managed recovery history.',api.recoveryStatus);
 host('storage','Virtual disk usage and checkpoint count.',async()=>(await json('storage')).data);
 host('gpu_cache','GPU shader cache size in bytes.',async()=>({bytes:(await json('gpu-cache')).bytes}));
 configView('graphics','Graphics profiles and overrides.',['appGraphics','gameGraphics','phoneGraphics','graphicsOverrides']);
 configView('hardware','Virtual hardware and renderer configuration.',['cpuCount','memoryMiB','rendererMode','renderer','glesVersion','deviceProfileID','dataDiskGiB']);
 configView('sharing','Mac integrations enabled for Android.',['shareClipboard','shareFolder','shareLocation','shareMacBluetooth','microphoneEnabled','camerasEnabled']);
 configView('network_config','Current virtual network conditions.',['wifiEnabled','networkSpeed','cellularEnabled','mobileNetworkType','cellularSignal']);
 configView('power_policy','VM idle and memory policy.',['balloonWhenIdle','autoPauseMinutes','fpsLimit']);
 read('app_graphics','Show per-app graphics overrides.',pkg,a=>json('app-graphics',a.package),false);
 setting('set_fps','Set the frame cap in Hz.','fpsLimit',z.union([30,60,90,120].map(n=>z.literal(n))));
 setting('set_network_speed','Simulate a network speed. Use full to remove throttling.','networkSpeed',z.enum(['full','nr','lte','hspa','umts','edge','gprs']));
 setting('set_signal','Set simulated cellular signal bars.','cellularSignal',int(0,4));
 setting('set_radio','Set the simulated cellular network type.','mobileNetworkType',z.enum(['nr','lte','hspa','umts','edge','gprs']));
 setting('set_wifi','Connect or disconnect guest Wi-Fi. May interrupt transfers.','wifiEnabled',z.boolean());
 setting('set_cellular','Toggle virtual cellular service.','cellularEnabled',z.boolean());
 setting('set_balloon','Allow the emulator to reclaim guest memory when idle.','balloonWhenIdle',z.boolean());
 register('set_app_graphics','Override one graphics field for an app. May resize its window.',{...pkg,change:z.discriminatedUnion('field',[
  z.object({field:z.literal('orientation'),value:z.enum(['portrait','landscape'])}),
  z.object({field:z.literal('mode'),value:z.enum(['fixed','followWindow','deviceProfile'])}),
  z.object({field:z.literal('renderScale'),value:int(67,100)}),
  z.object({field:z.literal('shortSide'),value:int(360,2160)})
 ])},async a=>{
  await ctl('app-graphics',a.package,a.change.field+'='+a.change.value);
  return json('app-graphics',a.package);
 },false);
 register('inherit_graphics','Return one app graphics field to its profile default.',{...pkg,field:z.enum(['orientation','mode','renderScale','shortSide'])},async a=>{
  await ctl('app-graphics',a.package,a.field+'=null');
  return json('app-graphics',a.package);
 },false);

 const queries={
  build:['Android release, API, patch date, model and supported ABIs.','for k in ro.build.version.release ro.build.version.sdk ro.build.version.security_patch ro.product.model ro.product.cpu.abilist; do echo "$k $(getprop $k)"; done'],
  uptime:['Time since guest boot and load averages.','uptime'],
  battery:['Virtual battery level, state and charging.','dumpsys battery'],
  memory:['Guest RAM and swap totals in kB.',"grep -E '^(MemTotal|MemAvailable|MemFree|Cached|SwapTotal|SwapFree):' /proc/meminfo"],
  disk:['Free space in Android data storage.','df -k /data'],
  cpu:['Guest CPU usage by process, top entries.','dumpsys cpuinfo | head -18'],
  thermal:['Guest thermal status and temperatures.',"dumpsys thermalservice | grep -E 'Thermal Status|Temperature\\{' | head -16"],
  features:['Advertised Android hardware and software capabilities.','pm list features'],
  locales:['Android language and timezone configuration.','getprop persist.sys.locale; getprop ro.product.locale; getprop persist.sys.timezone'],
  user_apps:['List third-party package IDs and version codes.','pm list packages -3 --show-versioncode'],
  disabled_apps:['List disabled packages.','pm list packages -d; echo end'],
  keyboard:['List enabled Android input methods.','ime list -s'],
  theme:['Read Android night mode.','cmd uimode night'],
  animations:['Read animation scales. Null means default.','for k in window_animation_scale transition_animation_scale animator_duration_scale; do echo "$k $(settings get global $k)"; done'],
  media_volume:['Read guest music volume and range.','cmd media_session volume --stream 3 --get'],
  font_scale:['Current Android font multiplier.','settings get system font_scale'],
  brightness:['Read guest brightness and auto mode.','settings get system screen_brightness; settings get system screen_brightness_mode'],
  screen_timeout:['Read Android screen timeout in milliseconds.','settings get system screen_off_timeout'],
  input_devices:['Guest input device names.',"grep '^N: Name=' /proc/bus/input/devices"],
  refresh_rates:['Active virtual display refresh rates.',"dumpsys display | grep 'DisplayDeviceInfo{' | cut -c1-170 | head -16"]
 };
 for(const [name,[desc,cmd]] of Object.entries(queries))read(name,desc,{},async()=>{
  const output=await shell(cmd);
  if(!output||/^(Error:|Permission Denial|Unknown command)/i.test(output))throw Error(output||'No data from Android');
  return output.slice(0,6000);
 });
 read('wait_ready','Wait for a running Android guest to finish booting.',{timeout},async a=>{await waitReady(a.timeout);return {ready:true}},false);
 read('wait_app','Wait for a package to appear on any display or a specified one.',{...pkg,display:int(0,65535).optional(),timeout},a=>waitFor(async()=>(await displays()).find(d=>d.package===a.package&&(a.display===undefined||a.display===d.display)),a.timeout));
 read('wait_display','Wait for a display to appear or disappear.',{display,present:z.boolean(),timeout},a=>waitFor(async()=>{
  const found=(await displays()).find(d=>d.display===a.display);
  return Boolean(found)===a.present&&(found||{present:false});
 },a.timeout));
 read('display_info','Resolution, density and rotation policy of one display.',{display},async a=>{
  const d=await target(a.display,displays);
  const [size,density,rotation]=await Promise.all(['size','density','user-rotation'].map(k=>shell('wm',k,'-d',a.display)));
  return {...d,size,density,rotation};
 });
 read('app_info','Package version, target SDK and installation dates.',pkg,async a=>{
  const info=await shell('dumpsys package '+a.package+' | grep -E "versionCode=|versionName=|firstInstallTime=|lastUpdateTime=" | head -8');
  if(!info)throw Error('Package not found');
  return info;
 });
 read('app_compilation','Android ART compilation state for a package.',pkg,async a=>{
  const status=await shell('pm art dump '+a.package+' | grep "status=" | head -12');
  if(!status)throw Error('No compilation information');
  return status;
 });
 read('app_process','Find running main process IDs for an app.',pkg,async a=>({pids:(await shell('pidof '+a.package+' || true')).split(' ').filter(Boolean).map(Number)}));
 read('app_memory','App RAM breakdown. Requires a running app.',pkg,a=>shell('dumpsys meminfo -s '+a.package+' | head -40'));
 read('app_frames','Rendered frames, jank and timing percentiles for a running app.',pkg,async a=>{
  const stats=await shell('dumpsys gfxinfo '+a.package+' | grep -E "Total frames|Janky frames|percentile:|^Number " | head -28');
  if(!stats)throw Error('No graphics stats for this app');
  return stats;
 });
 read('app_launcher','Resolve an app launcher activity without launching it.',pkg,a=>shell('cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -p',a.package));

 const action=(name,desc,schema,fn)=>register(name,desc,{display,...schema},async a=>{
  const d=await target(a.display,displays);
  for(const [x,y] of [[a.x,a.y],[a.toX,a.toY]])if(x>=d.width||y>=d.height)throw Error('Point outside display');
  return fn(a,d);
 });
 const input=(a,...args)=>shell('input','-d',a.display,...args);
 action('double_tap','Tap twice in quick succession.',point,a=>shell([1,2].map(()=>'input -d '+a.display+' tap '+a.x+' '+a.y).join(' && ')));
 action('long_press','Hold a point for 500–3000 ms.',{...point,ms:int(500,3000).default(750)},a=>input(a,'swipe',a.x,a.y,a.x,a.y,a.ms));
 action('drag','Hold and drag an item to a destination.',{...point,toX:xy,toY:xy,ms:int(100,3000).default(550)},a=>input(a,'draganddrop',a.x,a.y,a.toX,a.toY,a.ms));
 action('tap_relative','Tap by fraction of display width and height, from 0 to 1.',{horizontal:z.number().min(0).max(1),vertical:z.number().min(0).max(1)},(a,d)=>input(a,'tap',Math.round(a.horizontal*(d.width-1)),Math.round(a.vertical*(d.height-1))));
 action('scroll','Scroll toward more content in the named direction.',{direction:z.enum(['up','down','left','right']),ms:int(100,1200).default(350)},(a,d)=>{
  const x=Math.floor(d.width/2),y=Math.floor(d.height/2);
  const dx={right:1,left:-1}[a.direction]*Math.floor(x*.5)||0;
  const dy={down:1,up:-1}[a.direction]*Math.floor(y*.5)||0;
  return input(a,'swipe',x+dx,y+dy,x-dx,y-dy,a.ms);
 });
 action('key_sequence','Send up to ten navigation keys in order.',{keys:z.array(z.enum(['HOME','BACK','APP_SWITCH','ENTER','TAB','ESCAPE','DPAD_UP','DPAD_DOWN','DPAD_LEFT','DPAD_RIGHT','DPAD_CENTER','PAGE_UP','PAGE_DOWN'])).min(1).max(10)},a=>input(a,'keyevent',...a.keys));
 action('rotate','Lock display rotation in degrees relative to natural orientation or restore auto rotation.',{mode:z.enum(['auto','0','90','180','270'])},async a=>{
  const cmd=['wm','user-rotation','-d',a.display];
  await shell(...cmd,...(a.mode==='auto'?['free']:['lock',Number(a.mode)/90]));
  await shell('wm','fixed-to-user-rotation','-d',a.display,a.mode==='auto'?'default':'enabled');
  return shell(...cmd);
 });
 action('open_settings','Open a specific Android settings page.',{page:z.enum(['SETTINGS','DISPLAY_SETTINGS','SOUND_SETTINGS','WIFI_SETTINGS','BLUETOOTH_SETTINGS','ACCESSIBILITY_SETTINGS','APPLICATION_SETTINGS','DATE_SETTINGS','LOCALE_SETTINGS','INTERNAL_STORAGE_SETTINGS'])},a=>shell('am start --display',a.display,'-a','android.settings.'+a.page));
 action('app_settings','Open Android app details for an installed package.',pkg,a=>shell('am start --display',a.display,'-a android.settings.APPLICATION_DETAILS_SETTINGS -d','package:'+a.package));
 register('system_panel','Open notifications or quick settings, or dismiss the panel.',{panel:z.enum(['expand-notifications','expand-settings','collapse'])},a=>shell('cmd statusbar',a.panel));
 register('media_control','Send a playback command to the active guest media session.',{command:z.enum(['play','pause','play-pause','next','previous','stop'])},a=>shell('cmd media_session dispatch',a.command));
 register('adjust_volume','Change Android media volume by one step.',{direction:z.enum(['raise','lower'])},a=>shell('cmd media_session volume --stream 3 --adj',a.direction,'--get'));
 register('set_theme','Change Android night mode. Apps may redraw.',{mode:z.enum(['yes','no','auto'])},a=>shell('cmd uimode night',a.mode));
 register('set_animations','Set all three Android animation multipliers.',{scale:z.enum(['0','0.5','1','1.5','2'])},async a=>{
  for(const k of ['window_animation_scale','transition_animation_scale','animator_duration_scale'])await shell('settings put global',k,a.scale);
  return {scale:a.scale};
 });
 register('set_font_scale','Set Android text size. Apps may redraw.',{scale:z.enum(['0.85','1','1.15','1.3','1.5'])},a=>shell('settings put system font_scale',a.scale));
}
