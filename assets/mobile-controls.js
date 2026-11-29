// iPhone flight controls for Isleflight.
// Mobile Mode is deliberately minimal: one smooth, spring-centred flight yoke,
// plus the original simulation-rate, cockpit-view and aircraft-selection actions.
(() => {
  const install = () => {
    if (!document.head || !document.body) { setTimeout(install, 50); return; }
    if (document.getElementById('iphoneFlightControls')) return;

    const style = document.createElement('style');
    style.textContent = `
      body.isleflight-mobile-mode #iphoneControlToggle{display:none!important}\n      #iphoneControlToggle{display:none!important}
      body.isleflight-mobile-mode footer,
      body.isleflight-mobile-mode footer .hud,
      body.isleflight-mobile-mode footer .controls,
      body.isleflight-mobile-mode #controllerStatus,
      body.isleflight-mobile-mode #cue,
      body.isleflight-mobile-mode #scope,
      body.isleflight-mobile-mode #walkHelp,
      body.isleflight-mobile-mode #rollHelp{display:none!important}

      /* Keep only the three flight actions requested for touch. */
      body.isleflight-mobile-mode .toptools #driveBtn,
      body.isleflight-mobile-mode .toptools #invernessJump,
      body.isleflight-mobile-mode .toptools #setupButton,
      body.isleflight-mobile-mode .toptools #chartButton{display:none!important}
      body.isleflight-mobile-mode .toptools #quickSwapBtn,
      body.isleflight-mobile-mode .toptools #viewBtn{display:inline-flex!important}
      body.isleflight-mobile-mode .flightbar button:not(#rateBtn){display:none!important}
      body.isleflight-mobile-mode .flightbar{
        position:fixed!important;left:auto!important;right:max(14px,env(safe-area-inset-right))!important;
        top:auto!important;bottom:max(18px,env(safe-area-inset-bottom))!important;
        transform:none!important;display:flex!important;z-index:8!important;
        width:auto!important;max-width:none!important;overflow:visible!important;
        gap:0!important
      }
      body.isleflight-mobile-mode #iphoneThrottleControls{
        position:fixed;right:max(14px,env(safe-area-inset-right));
        bottom:calc(78px + env(safe-area-inset-bottom));z-index:9;
        display:flex;gap:8px;align-items:center;touch-action:none
      }
      body.isleflight-mobile-mode #iphoneThrottleControls button{
        min-width:58px;min-height:48px;border-radius:12px;
        background:#102f3feF;border:1px solid #8bd3d1;color:#f5ffff;
        font:750 12px system-ui;box-shadow:0 5px 18px #00192399
      }
      body.isleflight-mobile-mode #iphoneFlightExtras{
        position:fixed;right:max(14px,env(safe-area-inset-right));
        bottom:calc(136px + env(safe-area-inset-bottom));z-index:9;
        display:flex;align-items:center;gap:7px;flex-wrap:wrap;justify-content:flex-end;
        max-width:min(58vw,310px);pointer-events:auto
      }
      body.isleflight-mobile-mode #iphoneFlightExtras button{
        min-width:54px;min-height:42px;padding:7px 10px;border-radius:11px;
        background:#102f3feF;border:1px solid #8bd3d1;color:#f5ffff;
        font:750 12px system-ui;box-shadow:0 5px 18px #00192399;touch-action:manipulation
      }
      body.isleflight-mobile-mode #iphoneFlightExtras .rudder{
        min-width:48px;font-size:15px
      }
      body.isleflight-mobile-mode #iphoneAirspeed{
        position:fixed;left:max(18px,env(safe-area-inset-left));
        bottom:calc( min(46vw,196px) + 54px + env(safe-area-inset-bottom));
        z-index:9;padding:8px 12px;border-radius:10px;
        color:#efffff;background:#071d2beF;border:1px solid #8bd3d1;
        box-shadow:0 5px 18px #00192399;font:800 15px ui-monospace,monospace;
        pointer-events:none;white-space:nowrap
      }
      body.isleflight-mobile-mode #iphoneThrottleControls button:active,
      body.isleflight-mobile-mode #iphoneFlightExtras button:active{
        background:#28788a;transform:scale(.97)
      }
      body.isleflight-mobile-mode .flightbar #rateBtn{
        display:inline-flex!important;align-items:center;justify-content:center;
        min-width:76px;min-height:46px;padding:10px 13px!important;
        border-radius:13px;font:750 14px system-ui!important;
        background:#102f3feF;border:1px solid #8bd3d1;color:#f5ffff;
        box-shadow:0 5px 18px #00192399
      }
      body.isleflight-mobile-mode .toptools{gap:6px;flex-wrap:nowrap}
      body.isleflight-mobile-mode .toptools button{
        min-height:42px;padding:8px 11px;font-size:12px
      }
      body.isleflight-mobile-mode .toptools .key{display:none!important}

      #iphoneFlightControls{display:none;position:fixed;left:max(18px,env(safe-area-inset-left));
        bottom:max(24px,env(safe-area-inset-bottom));z-index:7;pointer-events:none;
        width:min(196px,46vw);aspect-ratio:1;user-select:none;-webkit-user-select:none}
      body.isleflight-mobile-mode #iphoneFlightControls{display:block}
      #iphoneFlightControls *{box-sizing:border-box}
      #iphoneFlightControls .yokeBase{
        position:absolute;inset:0;border-radius:50%;pointer-events:auto;
        touch-action:none;display:grid;place-items:center;
        background:radial-gradient(circle at 35% 28%,#214b5cdd,#071d2bdd 72%);
        border:2px solid #8edbd0aa;
        box-shadow:inset 0 0 0 9px #c3fff018,0 8px 28px #00121bbd
      }
      #iphoneFlightControls .yokeBase:before,
      #iphoneFlightControls .yokeBase:after{
        content:'';position:absolute;background:#baf8ec36;pointer-events:none
      }
      #iphoneFlightControls .yokeBase:before{width:1px;height:78%;left:50%;top:11%}
      #iphoneFlightControls .yokeBase:after{height:1px;width:78%;left:11%;top:50%}
      #iphoneFlightControls .yokeRing{
        position:absolute;inset:19%;border:1px solid #b7f4e65a;border-radius:50%;
        pointer-events:none
      }
      #iphoneFlightControls .yokeKnob{
        position:absolute;left:50%;top:50%;width:31%;height:31%;
        transform:translate(-50%,-50%);border-radius:50%;pointer-events:none;
        background:radial-gradient(circle at 35% 28%,#8ff5e9,#237c91 72%);
        border:2px solid #e0fff6;box-shadow:0 3px 14px #00131dbb,inset 0 -4px 8px #06384988
      }
      #iphoneFlightControls .yokeLabel{
        position:absolute;left:0;right:0;bottom:-23px;text-align:center;
        color:#e9ffff;font:750 10px system-ui;letter-spacing:1.5px;
        text-shadow:0 2px 5px #00131d
      }
      @media(max-height:500px){
        #iphoneFlightControls{width:min(154px,38vw);bottom:max(12px,env(safe-area-inset-bottom))}
        body.isleflight-mobile-mode .flightbar{bottom:max(12px,env(safe-area-inset-bottom))!important}
      }
    `;
    document.head.appendChild(style);

    const root=document.createElement('div');
    root.id='iphoneFlightControls';
    root.innerHTML='<div class="yokeBase" role="group" aria-label="Flight yoke. Drag left and right to bank, push forward to lower the nose and pull back to raise it."><div class="yokeRing"></div><div class="yokeKnob"></div><span class="yokeLabel">FLIGHT YOKE</span></div>';
    document.body.appendChild(root);

    // Hold-to-adjust throttle: the simulator already maps W/S to throttle
    // increase/decrease, so use those same inputs rather than a fake HUD slider.
    const throttle=document.createElement('div');
    throttle.id='iphoneThrottleControls';
    throttle.innerHTML='<button type="button" data-key="s" aria-label="Decrease throttle">− THR</button><button type="button" data-key="w" aria-label="Increase throttle">+ THR</button>';
    document.body.appendChild(throttle);

    // Additional flight controls. Rudder is fed into the same flight model
    // channel used by physical gamepads; flaps use the simulator's real cycle.
    const extras=document.createElement('div');
    extras.id='iphoneFlightExtras';
    extras.innerHTML='<button type="button" class="rudder" data-rudder="-1" aria-label="Left rudder">◀ RUD</button><button type="button" data-flaps aria-label="Cycle flaps">FLAPS UP</button><button type="button" class="rudder" data-rudder="1" aria-label="Right rudder">RUD ▶</button>';
    document.body.appendChild(extras);
    let rudderValue=0;
    const rudderKeys=new Set();
    const setRudder=value=>{
      rudderValue=value;
      const wanted=value<0?['z']:value>0?['x']:[];
      ['z','x'].forEach(key=>{
        if(wanted.includes(key)&&!rudderKeys.has(key)){
          rudderKeys.add(key);
          window.dispatchEvent(new KeyboardEvent('keydown',{key,bubbles:true}));
        }else if(!wanted.includes(key)&&rudderKeys.has(key)){
          rudderKeys.delete(key);
          window.dispatchEvent(new KeyboardEvent('keyup',{key,bubbles:true}));
        }
      });
    };
    extras.querySelectorAll('[data-rudder]').forEach(button=>{
      const value=Number(button.dataset.rudder);
      const release=()=>{if(rudderValue===value)setRudder(0)};
      button.addEventListener('pointerdown',e=>{
        e.preventDefault();e.stopPropagation();button.setPointerCapture(e.pointerId);setRudder(value);
      });
      button.addEventListener('pointerup',release);
      button.addEventListener('pointercancel',release);
      button.addEventListener('lostpointercapture',release);
    });
    const flapButton=extras.querySelector('[data-flaps]');
    flapButton.addEventListener('click',()=>{
      try{if(typeof cycleFlaps==='function')cycleFlaps();else document.getElementById('flapBtn')?.click();}catch(_){}
      updateFlapLabel();
    });
    const updateFlapLabel=()=>{
      try{
        const names=['UP','TAKEOFF','LAND'];
        const index=typeof plane!=='undefined'?Math.max(0,Math.min(2,Math.round(plane.flapTarget))):0;
        flapButton.textContent='FLAPS '+names[index];
      }catch(_){}
    };

    const airspeed=document.createElement('div');
    airspeed.id='iphoneAirspeed';
    airspeed.textContent='0 KT';
    document.body.appendChild(airspeed);
    const updateInstruments=()=>{
      try{
        if(typeof plane!=='undefined'&&typeof knots==='function'){
          airspeed.textContent=knots(plane.speed)+' KT';
          updateFlapLabel();
        }
      }catch(_){}
    };
    const instrumentTimer=setInterval(updateInstruments,150);
    const throttleKeys=new Set();
    const pressThrottle=key=>{
      if(throttleKeys.has(key))return;
      throttleKeys.add(key);
      window.dispatchEvent(new KeyboardEvent('keydown',{key,bubbles:true}));
    };
    const releaseThrottle=key=>{
      if(!throttleKeys.has(key))return;
      throttleKeys.delete(key);
      window.dispatchEvent(new KeyboardEvent('keyup',{key,bubbles:true}));
    };
    throttle.querySelectorAll('button').forEach(button=>{
      const key=button.dataset.key;
      button.addEventListener('pointerdown',e=>{
        e.preventDefault();e.stopPropagation();
        button.setPointerCapture(e.pointerId);pressThrottle(key);
      });
      const release=e=>{if(e&&e.pointerId!==undefined&&!button.hasPointerCapture(e.pointerId))return;releaseThrottle(key)};
      button.addEventListener('pointerup',release);
      button.addEventListener('pointercancel',release);
      button.addEventListener('lostpointercapture',release);
    });

    const toggle=document.createElement('button');
    toggle.id='iphoneControlToggle';toggle.type='button';
    toggle.setAttribute('aria-controls',root.id);
    toggle.setAttribute('aria-expanded','false');
    toggle.textContent='Mobile controls';
    document.body.appendChild(toggle);

    const base=root.querySelector('.yokeBase');
    const knob=root.querySelector('.yokeKnob');
    let pointer=null, x=0, y=0, raf=0;

    // Gentle centre dead-zone and a progressive response make small corrections
    // predictable while preserving full authority near the edge of the yoke.
    const shape=value=>{
      const sign=Math.sign(value),magnitude=Math.abs(value),dead=.055;
      if(magnitude<=dead)return 0;
      const t=Math.min(1,(magnitude-dead)/(1-dead));
      return sign*(.72*t+.28*t*t*t);
    };
    // Drive the same keyboard input path as the desktop controls. This avoids
    // gamepad polling overwriting touch axes and makes the yoke affect the
    // actual flight model on every iPhone.
    const fallbackKeys=new Set();
    const writeAxes=()=>{
      const wanted=[];
      if(x<-.08)wanted.push('a');
      if(x>.08)wanted.push('d');
      if(y<-.08)wanted.push('arrowup');
      if(y>.08)wanted.push('arrowdown');
      ['a','d','arrowup','arrowdown'].forEach(key=>{
        if(wanted.includes(key)&&!fallbackKeys.has(key)){
          fallbackKeys.add(key);
          window.dispatchEvent(new KeyboardEvent('keydown',{key,bubbles:true}));
        }else if(!wanted.includes(key)&&fallbackKeys.has(key)){
          fallbackKeys.delete(key);
          window.dispatchEvent(new KeyboardEvent('keyup',{key,bubbles:true}));
        }
      });
    };

    const draw=()=>{
      raf=0;
      const radius=Math.max(0,base.clientWidth*.31);
      knob.style.transform=`translate(calc(-50% + ${x*radius}px),calc(-50% + ${y*radius}px))`;
      writeAxes();
    };
    const schedule=()=>{if(!raf)raf=requestAnimationFrame(draw)};
    const move=e=>{
      const rect=base.getBoundingClientRect();
      const radius=Math.min(rect.width,rect.height)*.39;
      const rawX=(e.clientX-(rect.left+rect.width/2))/radius;
      const rawY=(e.clientY-(rect.top+rect.height/2))/radius;
      x=shape(Math.max(-1,Math.min(1,rawX)));
      y=shape(Math.max(-1,Math.min(1,rawY)));
      schedule();
    };
    const release=e=>{
      if(e&&pointer!==e.pointerId)return;
      pointer=null;x=0;y=0;schedule();
    };
    base.addEventListener('pointerdown',e=>{
      e.preventDefault();e.stopPropagation();
      if(pointer!==null)return;
      pointer=e.pointerId;base.setPointerCapture(pointer);move(e);
    });
    base.addEventListener('pointermove',e=>{
      if(e.pointerId!==pointer)return;
      e.preventDefault();e.stopPropagation();move(e);
    });
    base.addEventListener('pointerup',release);
    base.addEventListener('pointercancel',release);
    base.addEventListener('lostpointercapture',release);

    const stop=()=>{
      pointer=null;x=0;y=0;
      throttleKeys.forEach(key=>window.dispatchEvent(new KeyboardEvent('keyup',{key,bubbles:true})));
      throttleKeys.clear();
      setRudder(0);
      fallbackKeys.forEach(key=>window.dispatchEvent(new KeyboardEvent('keyup',{key,bubbles:true})));
      fallbackKeys.clear();setRudder(0);schedule();
      rudderKeys.forEach(key=>window.dispatchEvent(new KeyboardEvent('keyup',{key,bubbles:true})));
      rudderKeys.clear();
    };
    const setMobileMode=enabled=>{
      enabled=Boolean(enabled);
      if(!enabled)stop();
      document.body.classList.toggle('isleflight-mobile-mode',enabled);
      try{localStorage.setItem('isleflight-mobile-mode',enabled?'1':'0')}catch(_){}
      window.dispatchEvent(new CustomEvent('isleflight-mobile-mode-change',{detail:{enabled}}));
    };
    window.isleflightSetMobileMode=setMobileMode;
    window.isleflightMobileControlsAvailable=true;
    let enabled=Boolean(window.isleflightIOSApp);
    try{
      const saved=localStorage.getItem('isleflight-mobile-mode');
      if(saved!==null)enabled=saved==='1';
    }catch(_){}
    setMobileMode(enabled);
    toggle.addEventListener('click',()=>setMobileMode(!document.body.classList.contains('isleflight-mobile-mode')));
    window.addEventListener('blur',stop);
    window.addEventListener('pagehide',()=>{clearInterval(instrumentTimer);stop()},{once:true});
    document.addEventListener('visibilitychange',()=>{if(document.hidden)stop()});
  };
  install();
})();
