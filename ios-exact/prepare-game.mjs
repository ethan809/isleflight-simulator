import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';

// The website remains byte-for-byte original. On a real iPhone, WebKit can
// terminate its web-content process while allocating tens of thousands of
// detailed OSM buildings and simultaneous WebGL/WebGPU renderers. Build an
// iOS edition of the SAME simulator with bounded scenery density instead.
let html = readFileSync('index.html', 'utf8');

function replaceOne(oldText, newText, reason) {
  const start = html.indexOf(oldText);
  if (start < 0 || html.indexOf(oldText, start + oldText.length) !== -1) {
    throw new Error(`Could not safely apply iOS optimization: ${reason}`);
  }
  html = html.replace(oldText, newText);
}

// 42,942 Highland and 15,632 English OSM footprints are preserved in the
// bundled source data. Only their initial detailed 3D meshes are thinned.
// Roads, terrain, airports, airplane models, flight and crash physics,
// cockpit instruments, multiplayer and menus remain the original code.
replaceOne(
  'for(const raw of [...realBuildingFootprints,...(window.broraBuildingFootprints||[])]){',
  `for(const [iosBuildingIndex,raw] of [...realBuildingFootprints,...(window.broraBuildingFootprints||[])].entries()){
 // Keep extra street detail around Wick while limiting offscreen meshes.
 const nearWick=Math.hypot(raw[0]-113276,raw[1]-78830)<5000;
 if(iosBuildingIndex%(nearWick?2:6)!==0)continue;`,
  'Highland OSM scenery density'
);
replaceOne(
  'for(const [x,z,h,kind,...offsets] of realEnglandFootprints){',
  `for(const [iosBuildingIndex,[x,z,h,kind,...offsets]] of realEnglandFootprints.entries()){
 if(iosBuildingIndex%8!==0)continue;`,
  'English OSM scenery density'
);

// A single WebGL 2 renderer is already enough for the original visual style.
// Building WebGPU and WebGL simultaneously can double GPU memory on iOS.
replaceOne(
  'if(navigator.gpu)webGPUWorldRenderer()',
  'if(false&&navigator.gpu)webGPUWorldRenderer()',
  'iOS single GPU backend'
);

// The desktop version preloads every 3D airframe in parallel. On iOS, load
// only the selected aircraft after the player starts, and load road cars
// afterwards. Switching aircraft still fetches the chosen real model.
replaceOne(
  'await Promise.all(Object.keys(artistFiles).map(async name=>{',
  'await Promise.all([artistSources[fleet.value]].filter(Boolean).map(async name=>{\n  if(artistAirframes.has(name)){if(artistSources[fleet.value]===name)buildPlane();return;}',
  'selected 3D aircraft loading with cache'
);
replaceOne('void loadCarModels();', 'window.isleflightLoadCars=loadCarModels;', 'deferred car loading');
replaceOne(
  'buildPlane();void loadArtistAirframes();',
  'buildPlane();window.isleflightLoadAirframes=loadArtistAirframes;',
  'deferred aircraft loading'
);
replaceOne(
  'fleet.onchange=chooseAircraft;',
  'fleet.onchange=()=>{chooseAircraft();void loadArtistAirframes()};',
  'load real model on aircraft selection'
);
replaceOne(
  'quickFleet.onchange=()=>{fleet.value=quickFleet.value;chooseAircraft()};',
  `quickFleet.onchange=()=>{
 fleet.value=quickFleet.value;
 chooseAircraft();
 typeBadge.textContent=fleet.value.toUpperCase()+' · LOADING REAL 3D MODEL…';
 void loadArtistAirframes();
};`,
  'load real model from quick aircraft selector'
);
replaceOne(
  `}catch(err){console.warn('Airframe model unavailable:',name,err)}`,
  `}catch(err){
   console.warn('Airframe model unavailable:',name,err);
   if(artistSources[fleet.value]===name)typeBadge.textContent=fleet.value.toUpperCase()+' · MODEL LOAD FAILED';
  }`,
  'report failed aircraft model loads'
);
replaceOne(
  'updateTraffic(plane,0);requestAnimationFrame(frame);',
  `window.addEventListener('isleflight-game-started',()=>{
 setTimeout(()=>{(async()=>{
  try{await window.isleflightLoadAirframes?.();await window.isleflightLoadCars?.()}
  catch(error){console.warn('Deferred game models unavailable',error)}
 })()},1800);
},{once:true});
updateTraffic(plane,0);requestAnimationFrame(frame);`,
  'load game models after starting flight'
);
replaceOne(
  'const options={alpha:true,antialias:true,premultipliedAlpha:true,preserveDrawingBuffer:true,depth:true,stencil:false};',
  'const options={alpha:true,antialias:false,premultipliedAlpha:true,preserveDrawingBuffer:true,depth:true,stencil:false};',
  'lower-memory WebGL framebuffer'
);

// Do not initialize the graphics context or render a hidden world while the
// user is still looking at the main menu. Create it at the first flight frame.
replaceOne('let sceneryGPU=worldRenderer();', 'let sceneryGPU=null,gpuAttempted=false;', 'deferred GPU startup');
replaceOne(
  'function render(){\n const width=',
  'function render(){\n if(!gpuAttempted){gpuAttempted=true;sceneryGPU=worldRenderer();setRendererBadge()}\n const width=',
  'lazy renderer creation'
);
replaceOne(
  'function frame(now){\n let dt=',
  `function frame(now){
 if(document.getElementById('mainMenu')&&!document.getElementById('mainMenu').hidden){
  last=now;requestAnimationFrame(frame);return;
 }
 let dt=`,
  'no background 3D frames on the menu'
);

// Marker for build verification. This does not show inside the game.
html += '\n<!-- ISLEFLIGHT_IOS_MEMORY_SAVER -->\n';
mkdirSync('ios-exact/Game', { recursive: true });
writeFileSync('ios-exact/Game/index.html', html);
console.log(`Prepared iOS page: ${(html.length / 1024 / 1024).toFixed(1)} MB, fewer startup meshes, one deferred GPU renderer`);
