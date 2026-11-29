// Shared by the website and offline iPhone app. The on-screen buttons send
// the game's original WASD, rudder and brake events; flight physics are
// unchanged. Mobile Mode can be selected from the main menu.
(() => {
  const install = () => {
  // The 3D scene can start drawing before the page's load event fires. Add
  // controls as soon as the document has a body, even during long asset loads.
  if (!document.head || !document.body) {
    setTimeout(install, 50);
    return;
  }
  if (document.getElementById('iphoneFlightControls')) return;
  const style = document.createElement('style');
  style.textContent = `
    #iphoneFlightControls.isCollapsed{display:none}
    #iphoneControlToggle{display:none;position:fixed;left:50%;right:auto;bottom:max(8px,env(safe-area-inset-bottom));
      transform:translateX(-50%);z-index:7;pointer-events:auto;
      padding:7px 11px;border:1px solid #a8cfcc99;border-radius:9px;
      background:#0b2839dd;color:#efffff;font:700 11px system-ui;
      touch-action:manipulation;-webkit-tap-highlight-color:transparent}
    @media(pointer:coarse){#iphoneControlToggle{display:block}}
    body.isleflight-mobile-mode #iphoneControlToggle{display:block}
    /* Mobile Mode replaces the desktop keyboard guide with touch controls. */
    body.isleflight-mobile-mode footer .controls,
    body.isleflight-mobile-mode footer #carControlGuide{display:none!important}
    body.isleflight-mobile-mode .toptools .key{display:none!important}
    /* Keep the flight toolbar and instrument strip clear of the touch surfaces. */
    body.isleflight-mobile-mode .flightbar{
      bottom:170px!important;right:12px!important;max-width:calc(100vw - 24px);
      flex-wrap:wrap;justify-content:flex-end
    }
    body.isleflight-mobile-mode footer .hud{
      position:fixed;left:max(12px,env(safe-area-inset-left));bottom:170px;
      z-index:4;max-width:calc(100vw - 24px)
    }
    body.isleflight-mobile-mode footer .hud>div{padding:0 6px}
    body.isleflight-mobile-mode footer .hud .number{font-size:16px}
    @media(max-height:410px){
      body.isleflight-mobile-mode .flightbar{bottom:155px!important}
      body.isleflight-mobile-mode footer .hud{bottom:155px}
    }
    #iphoneFlightControls{position:fixed;inset:auto 0 max(12px,env(safe-area-inset-bottom));display:flex;
      justify-content:space-between;align-items:flex-end;pointer-events:none;
      padding:0 max(12px,env(safe-area-inset-right)) 0 max(12px,env(safe-area-inset-left));
      z-index:5;font:800 11px system-ui;color:white;user-select:none;-webkit-user-select:none}
    #iphoneFlightControls *{box-sizing:border-box;touch-action:none}
    #iphoneFlightControls .mobilePad{width:116px;height:116px;position:relative;
      border-radius:50%;background:#0c2734b8;border:2px solid #8ac7cc9a;
      box-shadow:0 6px 20px #071b26aa;pointer-events:auto}
    #iphoneFlightControls .mobilePad:before,#iphoneFlightControls .mobilePad:after{
      content:'';position:absolute;background:#c6f4ed4a;left:50%;top:12px;width:1px;height:88px}
    #iphoneFlightControls .mobilePad:after{transform:rotate(90deg)}
    #iphoneFlightControls .mobileKnob{position:absolute;left:35px;top:35px;width:42px;
      height:42px;border-radius:50%;border:2px solid #c0fff5;background:#1b788c;
      box-shadow:0 0 13px #2bcde088;pointer-events:none}
    #iphoneFlightControls .mobileLabel{position:absolute;bottom:-20px;left:0;right:0;
      text-align:center;text-shadow:0 2px 5px #000}
    #iphoneFlightControls .mobileActions{pointer-events:auto;display:grid;
      grid-template-columns:repeat(3,64px);gap:6px;align-items:end}
    #iphoneFlightControls .mobileAction{border-radius:12px;width:64px;height:47px;
      background:#122f3edb;border:1px solid #b0d8d8a8;color:#f5ffff;
      font:800 10px/1.25 system-ui;padding:5px 2px;touch-action:none}
    #iphoneFlightControls .mobileAction.pressed{background:#72d4ca;color:#092632}
    #iphoneFlightControls .mobileAction.brake{border-color:#f5ba85}
    @media(max-height:410px){#iphoneFlightControls{bottom:max(12px,env(safe-area-inset-bottom))}
      #iphoneFlightControls .mobilePad{width:100px;height:100px}
      #iphoneFlightControls .mobileKnob{left:29px;top:29px}
      #iphoneFlightControls .mobileActions{grid-template-columns:repeat(3,56px);gap:4px}
      #iphoneFlightControls .mobileAction{width:56px;height:40px;font-size:9px}}
  `;
  document.head.appendChild(style);
  // Keep the original website unobstructed unless Mobile Mode is on.
  const root = document.createElement('div');
  root.id = 'iphoneFlightControls';
  root.classList.add('isCollapsed');
  root.innerHTML = `<div class="mobilePad" role="group" aria-label="Flight yoke or car steering">
    <div class="mobileKnob"></div><span class="mobileLabel">YOKE / STEER</span></div>
    <div class="mobileActions">
      <button class="mobileAction" data-hold="z">RUDDER<br>LEFT</button>
      <button class="mobileAction" data-hold="w">THROTTLE<br>+</button>
      <button class="mobileAction" data-hold="x">RUDDER<br>RIGHT</button>
      <button class="mobileAction" data-hold="arrowup">NOSE<br>DOWN</button>
      <button class="mobileAction brake" data-hold=" ">WHEEL<br>BRAKE</button>
      <button class="mobileAction" data-hold="s">THROTTLE<br>−</button>
    </div>`;
  document.body.appendChild(root);
  const toggle = document.createElement('button');
  toggle.id = 'iphoneControlToggle';
  toggle.type = 'button';
  toggle.textContent = '🎮 Show controls';
  toggle.setAttribute('aria-controls', root.id);
  toggle.setAttribute('aria-expanded', 'false');
  document.body.appendChild(toggle);

  const pressed = new Set();
  const setKey = (key, down) => {
    if (down === pressed.has(key)) return;
    if (down) pressed.add(key); else pressed.delete(key);
    window.dispatchEvent(new KeyboardEvent(down ? 'keydown' : 'keyup', {
      key, bubbles: true, cancelable: true
    }));
  };
  const activeAxes = new Set();
  const pad = root.querySelector('.mobilePad');
  const knob = root.querySelector('.mobileKnob');
  let padPointer = null;
  let lastAxes = [];
  const axisKeys = ['a','d','arrowup','arrowdown'];
  const setAxes = (x, y) => {
    const wanted = [];
    if (x < -.27) wanted.push('a');
    if (x > .27) wanted.push('d');
    if (y < -.27) wanted.push('arrowup');
    if (y > .27) wanted.push('arrowdown');
    axisKeys.forEach(key => setKey(key, wanted.includes(key)));
    lastAxes = wanted;
    const radius = pad.clientWidth / 2 - 22;
    knob.style.transform = `translate(${x * radius}px,${y * radius}px)`;
  };
  const movePad = event => {
    const box = pad.getBoundingClientRect();
    const x = (event.clientX - box.left - box.width / 2) / (box.width * .36);
    const y = (event.clientY - box.top - box.height / 2) / (box.height * .36);
    setAxes(Math.max(-1, Math.min(1, x)), Math.max(-1, Math.min(1, y)));
  };
  pad.addEventListener('pointerdown', e => {
    e.preventDefault();e.stopPropagation();
    if (padPointer !== null) return;
    padPointer = e.pointerId;pad.setPointerCapture(e.pointerId);movePad(e);
  });
  pad.addEventListener('pointermove', e => {
    if (e.pointerId !== padPointer) return;
    e.preventDefault();e.stopPropagation();movePad(e);
  });
  const endPad = e => {
    if (e.pointerId !== padPointer) return;
    e.preventDefault();e.stopPropagation();padPointer = null;setAxes(0, 0);
  };
  pad.addEventListener('pointerup', endPad);
  pad.addEventListener('pointercancel', endPad);
  pad.addEventListener('lostpointercapture', endPad);

  for (const button of root.querySelectorAll('[data-hold]')) {
    const key = button.dataset.hold;
    const release = event => {
      event?.preventDefault();event?.stopPropagation();
      button.classList.remove('pressed');setKey(key, false);
    };
    button.addEventListener('pointerdown', e => {
      e.preventDefault();e.stopPropagation();
      button.setPointerCapture(e.pointerId);
      button.classList.add('pressed');setKey(key, true);
    });
    button.addEventListener('pointerup', release);
    button.addEventListener('pointercancel', release);
    button.addEventListener('lostpointercapture', release);
  }
  const stopInputs = () => {
    [...pressed].forEach(key => setKey(key, false));
    knob.style.transform = '';
    padPointer = null;
    root.querySelectorAll('.pressed').forEach(node => node.classList.remove('pressed'));
  };
  // Remove PC shortcut prefixes from the action buttons while touch mode is active.
  // Keep the latest desktop label so dynamic labels (simulation rate, gear, view)
  // can still be restored correctly when Mobile Mode is switched off.
  const updateShortcutLabels = enabled => {
    document.querySelectorAll('.flightbar button, #viewBtn').forEach(button => {
      const current = button.textContent || '';
      if (enabled) {
        if (/^[A-Z] · /.test(current)) button.dataset.desktopShortcutLabel = current;
        const touchLabel = current.replace(/^[A-Z] · /, '');
        if (touchLabel !== current) button.textContent = touchLabel;
      } else if (button.dataset.desktopShortcutLabel && !/^[A-Z] · /.test(current)) {
        button.textContent = button.dataset.desktopShortcutLabel;
      }
    });
  };
  // The page creates some toolbar buttons after this file runs and updates
  // several labels during flight, so keep the touch labels in sync.
  const shortcutObserver = new MutationObserver(() => {
    updateShortcutLabels(document.body?.classList.contains('isleflight-mobile-mode'));
  });
  shortcutObserver.observe(document.documentElement, { childList: true, characterData: true, subtree: true });

  const setMobileMode = enabled => {
    enabled = Boolean(enabled);
    if (!enabled) stopInputs();
    root.classList.toggle('isCollapsed', !enabled);
    document.body.classList.toggle('isleflight-mobile-mode', enabled);
    updateShortcutLabels(enabled);
    toggle.textContent = enabled ? '✕ Hide controls' : '🎮 Show controls';
    toggle.setAttribute('aria-expanded', String(enabled));
    try { localStorage.setItem('isleflight-mobile-mode', enabled ? '1' : '0'); } catch {}
    window.dispatchEvent(new CustomEvent('isleflight-mobile-mode-change', { detail: { enabled } }));
  };
  window.isleflightSetMobileMode = setMobileMode;
  window.isleflightMobileControlsAvailable = true;
  let initiallyEnabled = Boolean(window.isleflightIOSApp);
  try {
    const savedMode = localStorage.getItem('isleflight-mobile-mode');
    if (savedMode !== null) initiallyEnabled = savedMode === '1';
  } catch {}
  setMobileMode(initiallyEnabled);
  toggle.addEventListener('click', () => setMobileMode(root.classList.contains('isCollapsed')));
  window.addEventListener('blur', stopInputs);
  document.addEventListener('visibilitychange', () => {
    if (document.hidden) stopInputs();
  });
  };
  install();
})();
