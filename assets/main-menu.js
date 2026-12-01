(() => {
  const style=document.createElement('style');
  style.textContent=`#mainMenu{position:fixed;inset:0;z-index:40;display:grid;place-items:center;overflow:auto;background:linear-gradient(115deg,rgba(4,19,32,.94),rgba(8,30,42,.82) 55%,rgba(8,28,39,.92));backdrop-filter:blur(12px);padding:24px;color:#f6f8f5}#mainMenu[hidden]{display:none!important}.menuShell{width:min(850px,100%);display:grid;grid-template-columns:1.08fr .92fr;gap:28px;align-items:center}.menuLogo{font-size:clamp(50px,7vw,88px);font-weight:800;letter-spacing:-.075em;line-height:.94;margin:14px 0}.menuEyebrow{text-transform:uppercase;letter-spacing:.24em;color:#9edfc7;font:700 12px system-ui}.menuLead{font-size:17px;line-height:1.65;color:#bbd1d8;max-width:420px}.menuCard{border:1px solid #9ac2ca50;background:rgba(14,41,56,.9);box-shadow:0 20px 90px #03151fac;border-radius:22px;padding:25px;display:flex;flex-direction:column;gap:13px}.menuCard h2{font-size:20px;margin:0 0 4px}.menuCard button,.menuCard a.menuNative{font:700 16px system-ui;padding:15px 17px;background:#1e4556;color:white;border:1px solid #6694a677;border-radius:12px;cursor:pointer;text-align:left;text-decoration:none}.menuCard button:hover,.menuCard button:focus-visible,.menuCard a.menuNative:hover,.menuCard a.menuNative:focus-visible{background:#2b6677}.menuCard button.menuPrimary{background:#f3d29b;color:#1b3945;border-color:#f3d29b}.menuCard button.menuPrimary:hover{background:#ffe1ae}.menuCard a.menuNative{background:#1b5760;border-color:#61b9c0}.menuCard label{font-size:13px;color:#a9c8d2;font-weight:650}.menuCard select{width:100%;padding:13px;font:600 15px system-ui;border-radius:10px;border:1px solid #719aa9;background:#193b4a;color:white}.menuCard small{font-size:12px;color:#a2bec9;line-height:1.5}.menuFeature{display:flex;gap:11px;align-items:center;color:#bdd5d8;font-size:13px}.menuScene{font-size:clamp(110px,20vw,230px);line-height:1;text-shadow:0 16px 70px #0008;transform:rotate(-15deg);filter:drop-shadow(0 15px 20px #0006)}#mainMenuButton{min-width:70px}@media(max-width:700px){.menuShell{grid-template-columns:1fr}.menuScene{display:none}.menuCard{padding:20px}.menuLogo{font-size:54px}#mainMenu{padding:14px}}`;
  document.head.append(style);
  style.textContent += `
    #mainMenu .menuMobileRow{display:flex;justify-content:space-between;align-items:center;
      gap:15px;padding:12px 14px;border:1px solid #82babd60;
      background:#153b4b;border-radius:12px;cursor:pointer}
    #mainMenu .menuMobileCopy{display:flex;flex-direction:column;gap:3px}
    #mainMenu .menuMobileCopy strong{font:750 15px system-ui;color:#f5f8f2}
    #mainMenu .menuMobileCopy small{font:12px/1.3 system-ui;color:#b3cfda}
    #mainMenu .menuMobileRow input{appearance:none;-webkit-appearance:none;flex:none;
      position:relative;width:48px;height:28px;margin:0;border-radius:20px;
      border:1px solid #94c7cd;background:#365966;cursor:pointer}
    #mainMenu .menuMobileRow input::before{content:'';position:absolute;top:3px;left:3px;
      width:20px;height:20px;border-radius:50%;background:#f4fcf7;transition:transform .16s}
    #mainMenu .menuMobileRow input:checked{background:#2eab90}
    #mainMenu .menuMobileRow input:checked::before{transform:translateX(20px)}
    #mainMenu .menuMobileRow input:focus-visible{outline:2px solid #ffe2a8;outline-offset:3px}
  `;
  const quality={potato:.28,low:.48,medium:.85,high:1};
  let chosen=window.isleflightIOSApp?'medium':'potato';
  try{
    const stored=localStorage.getItem('isleflight-graphics');
    const manual=localStorage.getItem('isleflight-quality-user-choice')==='1';
    if(window.isleflightIOSApp && !manual && stored==='low'){
      chosen='medium';
      localStorage.setItem('isleflight-graphics','medium');
    } else if(manual && Object.hasOwn(quality,stored)) chosen=stored;
  }catch{}
  function setQuality(value){if(!quality[value])return;chosen=value;window.isleflightQuality=value;renderScale=quality[value];try{localStorage.setItem('isleflight-graphics',value)}catch{};document.getElementById('menuQuality').value=value}
  const menu=document.createElement('div');menu.id='mainMenu';menu.setAttribute('role','dialog');menu.setAttribute('aria-modal','true');menu.setAttribute('aria-label','Isleflight main menu');
  menu.innerHTML=`<div class="menuShell"><section><span class="menuEyebrow">Flight and driving simulator</span><div class="menuLogo">ISLE<br>FLIGHT<span style="color:#efcf92">.</span></div><p class="menuLead">Explore the Highlands, Britain and America from the cockpit or driver's seat. Choose your game mode and graphics quality.</p><div class="menuScene" aria-hidden="true">✈</div><div class="menuFeature">🌍 Open-world flying &nbsp; 🚗 Road driving &nbsp; 👥 P2P co-op</div></section><section class="menuCard"><h2>Ready for departure?</h2><button id="menuSingle" class="menuPrimary">▶ Single Player</button><button id="menuMulti">👥 Multiplayer</button><label for="menuQuality">GRAPHICS QUALITY</label><select id="menuQuality"><option value="potato">Potato — fastest</option><option value="low">Low — faster on Chromebooks</option><option value="medium">Medium — balanced</option><option value="high">High — longer view distance</option></select><small>Potato uses the lowest resolution and shortest view distance. You can change this whenever you like from Menu. Multiplayer works with a friend by exchanging WebRTC connection codes.</small><a class="menuNative" href="https://github.com/ethan809/isleflight-simulator/actions/workflows/build-ios-exact.yml" target="_blank" rel="noopener noreferrer">📱 iPhone app · original game</a><small>The same browser engine packaged as an offline iPhone app. Download its unsigned IPA from GitHub and sign it with your Apple account to install.</small></section></div>`;
  document.body.append(menu);
  const mobileRow=document.createElement('label');
  mobileRow.className='menuMobileRow';
  mobileRow.innerHTML='<span class="menuMobileCopy"><strong>📱 Mobile Mode</strong><small>One smooth yoke · cockpit · change aircraft · game speed</small></span><input id="menuMobileMode" type="checkbox" aria-label="Enable mobile touch controls">';
  menu.querySelector('#menuQuality').after(mobileRow);
  const mobileInput=mobileRow.querySelector('input');
  mobileInput.checked=document.body.classList.contains('isleflight-mobile-mode');
  if (!window.isleflightMobileControlsAvailable) {
    mobileInput.disabled=true;
    const controlsScript=document.createElement('script');
    controlsScript.src='assets/mobile-controls.js';
    controlsScript.onload=()=>{
      mobileInput.disabled=false;
      mobileInput.checked=document.body.classList.contains('isleflight-mobile-mode');
    };
    controlsScript.onerror=()=>{mobileRow.querySelector('small').textContent='Touch controls could not load';};
    document.body.append(controlsScript);
  }
  mobileInput.addEventListener('change',()=>window.isleflightSetMobileMode?.(mobileInput.checked));
  window.addEventListener('isleflight-mobile-mode-change',event=>{
    mobileInput.checked=Boolean(event.detail?.enabled);
  });
  const bar=document.querySelector('.toptools');const menuButton=document.createElement('button');menuButton.id='mainMenuButton';menuButton.textContent='☰ Menu';bar?.prepend(menuButton);
  setQuality(chosen);
  function closeMenu(){menu.hidden=true;keys.clear();menuButton.focus();window.dispatchEvent(new Event('isleflight-game-started'))}
  function openMenu(){menu.hidden=false;keys.clear();document.getElementById('menuSingle').focus()}
  menuButton.onclick=openMenu;
  document.getElementById('menuQuality').onchange=e=>{
    setQuality(e.target.value);
    try{localStorage.setItem('isleflight-quality-user-choice','1')}catch{}
  };
  document.getElementById('menuSingle').onclick=closeMenu;
  document.getElementById('menuMulti').onclick=()=>{closeMenu();document.getElementById('peerButton')?.click()};
  document.addEventListener('keydown',event=>{if(event.key==='Escape'&&!menu.hidden){closeMenu();event.stopPropagation()}else if(event.key==='Escape'&&document.getElementById('peerPanel')?.hidden){openMenu();event.stopPropagation()}},true);
})();
