import {renderPattern} from './pattern.js';
(() => {
  'use strict';
  const motion = document.querySelector('#motion-toggle');
  const minis=Array.from(document.querySelectorAll('.instrument .loop'));

  const miniWaves=[];
  const screens = {
    loops: {file: 'blueprint-loops.png', width: 1156, height: 736, caption: 'Drag handles to trim and knobs vertically to adjust. Dub adds an octave layer.', alt: 'Actual Agent Looper Windows interface showing two loopers of different lengths, waveform handles and recording controls'},
    effects: {file: 'blueprint-effects.png', width: 1156, height: 736, caption: 'Tap the selected effect again to swap. Drag tabs in Serial to reorder.', alt: 'Actual Agent Looper Windows effects page showing looper A sends, effect routing, Freeze and granular controls'},
    lfo: {file: 'blueprint-lfo.png', width: 1156, height: 736, caption: 'Drag an LFO onto a send or select a square and tap a destination.', alt: 'LFO 1 settings with a tempo-locked sine wave assigned to the filter'}
  };
  document.querySelectorAll('[data-screen]').forEach(button => button.addEventListener('click', () => {
    if(recording>=0&&button.dataset.screen!=='loops'){notice.textContent='Finish recording before changing tabs.';return}
    const selected = screens[button.dataset.screen];deck.hidden=button.dataset.screen!=="loops";if(deck.hidden&&recCtx)releaseMic();
    document.querySelectorAll('[data-screen]').forEach(item => {
      const active = item === button;
      item.classList.toggle('is-active', active);
      item.setAttribute('aria-pressed', String(active));
    });
    page=button.dataset.screen;renderRack();
    document.querySelector('#screen-full').href=selected.file;
    const caption = document.querySelector('#screen-caption');
    caption.replaceChildren(Object.assign(document.createElement('span'), {className: 'status-dot'}), document.createTextNode(selected.caption));
    caption.firstElementChild.setAttribute('aria-hidden', 'true');
  }));

  const descriptions = {
    serial: 'Serial follows the visible tab order. Hold and drag the tabs in the app to change the order.',
    parallel: 'The original source feeds Grain, Delay and Reverb independently. Their outputs are combined before the looper’s filter.',
    split: 'Grain feeds Delay and Reverb in parallel. The two branches are combined before the looper’s filter.'
  };
  const labels = {
    serial: 'Serial routing: source through Grain, Delay and Reverb, then filter and output.',
    parallel: 'Parallel routing: source to Grain, Delay and Reverb independently; combined through filter to output.',
    split: 'Split routing: source through Grain, then separate Delay and Reverb branches; combined through filter to output.'
  };
  const slots = {
    GRAIN: ['Granular', 'Clouds', 'Cloud Delay'],
    DELAY: ['Delay', 'Ping-Pong', 'POTS', 'Crystal', 'Tape Echo'],
    REVERB: ['Hall', 'Room', 'PS1 SPU', 'Bloom', 'Resonator']
  };
  const choices = {};
  const definitions="GrainMix Dry/Wet 0 1 .5 %\nPosition Position 0 1.5 .15 ms\nGrainSize Size .002 1 .09 ms\nGrainPitch Pitch -12 12 0 st\nSpray Spray 0 4 .3 ms\nGrainJitter Jitter 0 1 0 %\nGrainDetune Detune 0 100 0 ct\nGrainTone Tone 0 1 1 %\nGrainShape Envelope 0 1 .5 %\nDensity Density 2 12 4 x\nGrainReverse Reverse 0 1 0 x\nCloudFeedback Feedback -.92 .92 .45 %\nCloudy Cloudy 0 1 .65 %\nCloudWindow Window .04 1.5 .25 ms\nTexture Texture 0 1 .65 %\nSpread Spread 0 2 .75 %\nCloudLoFi Lo-Fi 0 1 0 x\nFeedback Feedback 0 .85 .35 %\nTime Time .04 1.5 .375 ms\nDelaySync Sync 0 1 1 x\nDivision Division 0 5 2 x\nFeel Feel 0 2 1 x\nCrystalPitch Pitch -12 12 12 st\nCrystalWindow Window .04 .5 .128 ms\nCrystalReverse Reverse 0 1 1 %\nCrystalMix Mix 0 1 .82 %\nCrystalWidth Width 0 1 1 %\nTapeDrive Drive 0 1 .3 %\nTapeWear Wear 0 1 .25 %\nTapeTone Tone 0 1 .65 %\nTapeFlutter Flutter 0 1 .2 %\nSize Decay 0 1 .5 %\nHallTone Tone 0 1 .5 %\nPsxPreset Preset 0 3 0 x\nBloomAttack Attack 0 1 .1854 %\nBloomDiffusion Diffusion 0 1 .75 %\nBloomMotion Motion 0 1 .3 %\nResonRoot Root 0 1 .4 %\nResonSpread Spread 0 1 .7 %\nResonExcite Excite 0 1 .35 %\nResonDetune Detune 0 1 .2 %\nFilter Filter -1 1 0 %".split('\n').map(row=>{
    const [name,label,min,max,initial,unit]=row.split(' ');
    return {name,label,min:+min,max:+max,initial:+initial,unit};
  });
  const params=definitions.map(d=>d.initial);
  const banks=[0,1].map(()=>({filter:0,freeze:false,levels:[67,37,87],links:[-1,-1,-1]}));
  let bank=0,tab='GRAIN',page='loops',rackReady=false;
  const live=document.querySelector('#live-rack');
  function button(parent,label,fn,lit=false){
    const b=document.createElement('button');b.textContent=label;b.onclick=fn;
    b.setAttribute('aria-pressed',lit);parent.append(b);return b;
  }
  function pot(parent,label,min,max,initial,value,change,display){
    const node=document.createElement('label');
    node.innerHTML='<small></small><span></span><output></output><input type="range">';
    node.firstChild.textContent=label;
    const r=node.lastChild;
    r.setAttribute('aria-label',label);r.min=min;r.max=max;r.step=(max-min)/1000;
    function paint(v){
      r.value=v;node.style.setProperty('--rot',270*(v-min)/(max-min)+'deg');
      node.querySelector('output').textContent=display(v);
    }
    r.oninput=()=>{paint(+r.value);change(+r.value)};
    r.onpointerdown=e=>{
      e.preventDefault();r.focus({preventScroll:true});r.setPointerCapture(e.pointerId);
      const y=e.clientY,start=+r.value;
      r.onpointermove=m=>{if(r.hasPointerCapture(m.pointerId)){r.value=start+(y-m.clientY)*(max-min)/140;r.oninput()}};
    };
    r.ondblclick=()=>{r.value=initial;r.oninput()};
    paint(value);parent.append(node);
    return paint;
  }
  function changeBank(i){
    bank=i;
    knobs.forEach((k,j)=>{setLevel(k,banks[i].levels[j]);assign(k,banks[i].links[j])});
    freeze.setAttribute('aria-pressed',banks[i].freeze);renderRack();
  }
  const auto={record:false,run:false,frames:[],keys:new Set(),index:0};
  const readers=()=>[...params,...banks.flatMap(b=>[...b.levels,b.filter])];
  function autoTick(now){
    if(auto.record){
      if(now-auto.time>=60000){finishAuto();return}
      const values=readers(),last=auto.frames[auto.frames.length-1].values;
      let changed=false;
      values.forEach((v,i)=>{if(v!==last[i]){changed=true;auto.keys.add(i)}});
      if(changed)auto.frames.push({time:now-auto.time,values});
    }else if(auto.run){
      const t=(now-auto.time)%auto.duration;
      if(auto.frames[auto.index].time>t)auto.index=0;
      while(auto.frames[auto.index+1]?.time<=t)auto.index++;
      const values=auto.frames[auto.index].values;
      for(const i of auto.keys){
        if(i<params.length)params[i]=values[i];
        else{
          const id=i-params.length,b=id>>2,k=id%4;
          if(k===3)banks[b].filter=values[i];
          else if(b===bank)setLevel(knobs[k],values[i]);
          else banks[b].levels[k]=values[i];
        }
      }
      for(const [i,paint] of visiblePots)if(auto.keys.has(i))paint(values[i]);
    }
  }
  function finishAuto(){
    auto.duration=Math.max(100,performance.now()-auto.time);
    auto.time=performance.now();auto.record=false;auto.run=!!auto.keys.size;auto.index=0;renderRack();
  }
  const visiblePots=new Map();
  function automationBar(){
    const bar=document.createElement('div');bar.className='fxrow automation';live.append(bar);
    button(bar,auto.record?'■ Finish':'● Auto Rec',()=>{
      if(auto.record){autoTick(performance.now());finishAuto();return}
      if(!playing)play.click();
      auto.record=true;auto.run=false;auto.time=performance.now();auto.frames=[{time:0,values:readers()}];auto.keys.clear();renderRack();
    },auto.record);
    button(bar,auto.run?'Ⅱ Auto':'▶ Auto',()=>{
      auto.run=!auto.run;auto.time=performance.now();auto.index=0;renderRack();
    },auto.run).disabled=auto.record||!auto.keys.size;
    button(bar,'Clear Auto',()=>{auto.run=auto.record=false;auto.keys.clear();auto.frames=[];renderRack()}).disabled=!auto.frames.length;
  }
  function renderRack(){
    if(!rackReady)return;
    visiblePots.clear();live.replaceChildren();live.hidden=page==='loops';
    if(live.hidden)return;
    const top=document.createElement('header');live.append(top);
    top.innerHTML='<strong>AGENT LOOPER</strong>';
    button(top,playing?'■ Stop':'▶ Play',()=>play.click(),playing);
    button(top,'Dry',()=>{dry.click();renderRack()},dry.getAttribute('aria-pressed')==='true');
    const vol=document.createElement('input');vol.type='range';vol.value=volume.value;vol.setAttribute('aria-label','Volume');
    vol.oninput=()=>{volume.value=vol.value;syncAudio()};top.append(vol);
    const status=document.createElement('small');status.textContent=engineStatus.textContent;top.append(status);
    const layout=document.createElement('div');layout.className='rack-layout';live.append(layout);automationBar();
    const side=document.createElement('aside'),main=document.createElement('div');layout.append(side,main);
    const pick=document.createElement('div');pick.className='fxrow';side.append(pick);
    banks.forEach((_,i)=>button(pick,i?'B sends':'A sends',()=>changeBank(i),i===bank));
    const sends=document.createElement('div');sends.className='pots sends';side.append(sends);
    for(const i of [2,1,0]){
      const k=knobs[i];
      k.rackPaint=pot(sends,choices[k.key]||slots[k.key][0],0,100,0,k.value,v=>setLevel(k,v),v=>Math.round(v)+'%');
      sends.lastChild.dataset.send=i;
    }
    visiblePots.set(params.length+bank*4+3,pot(sends,'Filter',-1,1,0,banks[bank].filter,v=>banks[bank].filter=v,v=>Math.abs(v)<.01?'Off':(v<0?'LP ':'HP ')+Math.round(Math.abs(v)*100)));
    if(page==='lfo'){
      const grid=document.createElement('div');grid.className='mod-grid';main.append(grid);
      squares.forEach((sq,i)=>{
        const btn=button(grid,'',()=>{select(i);renderRack()},selected===i);btn.innerHTML=sq.innerHTML;
        drag(btn,(e,done)=>{
          const dest=document.elementFromPoint(e.clientX,e.clientY)?.closest('[data-send]');
          if(dest){dest.classList.add('target');if(done){assign(knobs[+dest.dataset.send],i);renderRack()}}
        });
      });
      const settings=panel.querySelector('.mod-settings').cloneNode(true);main.append(settings);
      const [r,d]=settings.querySelectorAll('input'),sh=settings.querySelector('select');
      r.removeAttribute('id');d.removeAttribute('id');r.value=rate.value;d.value=depth.value;sh.value=shape.value;
      settings.oninput=()=>{rate.value=r.value;depth.value=d.value;shape.value=sh.value;panel.oninput();
        r.nextElementSibling.textContent=rate.nextElementSibling.textContent;d.nextElementSibling.textContent=depth.nextElementSibling.textContent;
        grid.children[selected].innerHTML=squares[selected].innerHTML};
      const targets=document.createElement('div');targets.className='fxrow';main.append(targets);
      knobs.forEach(k=>button(targets,(k.lfo>=0?'LFO '+(k.lfo+1)+' · ':'')+(choices[k.key]||k.label),()=>{assign(k,k.lfo===selected?-1:selected);renderRack()},k.lfo===selected));
      return;
    }
    for(const mode of ['serial','parallel','split'])button(side,mode,()=>renderRoute(mode),mode===modeNow);
    button(side,'FX reset',()=>{
      auto.run=auto.record=false;definitions.forEach((d,i)=>params[i]=d.initial);
      banks.forEach(b=>{b.levels.fill(0);b.links.fill(-1);b.freeze=false;b.filter=0});
      order.splice(0,3,...Object.keys(slots));Object.keys(slots).forEach(k=>choices[k]=null);
      dry.setAttribute('aria-pressed','false');changeBank(bank);renderRoute('serial');
    });
    const row=document.createElement('div');row.className='fxrow';main.append(row);
    (modeNow==='serial'?order:Object.keys(slots)).forEach((key,i)=>{
      const b=button(row,choices[key]||slots[key][0],()=>{
        if(tab===key)swap(key,b);else{tab=key;renderRack()}
      },tab===key);
      b.dataset.slot=key;b.oncontextmenu=e=>{e.preventDefault();swap(key,b)};
      if(modeNow==='serial')serialDrag(b,i);
    });
    const type=choices[tab]||slots[tab][0],id=slots[tab].indexOf(type);
    if(id<0){main.append('Browser plug-in preview · Use the send knob to adjust the mix.');return}
    if(playing&&engineStatus.textContent.includes('simulation')){
      main.append('Browser fallback · Built-in parameter editing requires the app FX engine.');return;
    }
    if(tab==='GRAIN')button(main,(bank?'B':'A')+' Freeze · '+(banks[bank].freeze?'On':'Off'),()=>{
      banks[bank].freeze=!banks[bank].freeze;freeze.setAttribute('aria-pressed',banks[bank].freeze);renderRack()
    },banks[bank].freeze);
    const pots=document.createElement('div');pots.className='pots params';main.append(pots);
    let indexes=tab==='GRAIN'?[0,1,2,3,4,5,6,7,8,9,10,...(id?[11,14,15,16]:[]),...(id===2?[12,13]:[])]:
      tab==='DELAY'?[17,19,...(params[19]?[20,21]:[18]),...(id===3?[22,23,24,25,26]:id===4?[27,28,29,30]:[])]:[32,31,...(id===2?[33]:id===3?[34,35,36]:id===4?[37,38,39,40]:[])];
    for(const i of indexes){
      const d=definitions[i];
      if(d.unit==='x'){
        const label=document.createElement('label'),sel=document.createElement('select');
        label.textContent=d.label;label.append(sel);pots.append(label);
        const opts=({9:[2,4,8,12],20:['1/32','1/16','1/8','1/4','1/2','1 bar'],21:['Straight','Dotted','Triplet'],33:['1','2','3','4']})[i]||['Off','On'];
        opts.forEach((v,j)=>sel.add(new Option(v,i===9?v:j)));
        sel.value=params[i];sel.onchange=()=>{params[i]=+sel.value;if(i===19)renderRack()};
      }else visiblePots.set(i,pot(pots,d.label,d.min,d.max,d.initial,params[i],v=>params[i]=v,v=>d.unit==='ct'?Math.round(v)+' ct':d.unit==='ms'?Math.round(v*1000)+' ms':d.unit==='st'?v.toFixed(1)+' st':Math.round(v*100)+'%'));
    }
  }

  const popup = document.createElement('dialog');
  popup.className = 'swap-dialog';
  popup.setAttribute('aria-label','Preview effect replacement');
  document.body.append(popup);
  popup.onclick = e => { if (e.target === popup) popup.close(); };
  let modeNow = 'serial';
  function swap(key, anchor) {
    const box = document.createElement('div');
    popup.replaceChildren(box);
    function heading(text) {
      const h = document.createElement('strong');
      h.textContent = text;
      box.append(h);
    }
    function option(name, run, active = false) {
      const btn = document.createElement('button');
      btn.textContent = name;
      btn.onclick = run;
      if (active) btn.setAttribute('aria-pressed','true');
      box.append(btn);
    }
    function choose(value) {
      choices[key] = value;
      popup.close();
      renderRoute(modeNow);
      if (!anchor.isConnected) document.querySelector('#route-diagram [data-slot="'+key+'"]').focus({preventScroll:true});
    }
    heading(key+'  /  SWAP PREVIEW');
    slots[key].forEach(name => option(name,()=>choose(name === slots[key][0] ? null : name),name === (choices[key] || slots[key][0])));
    heading('SIMULATED PLUG-INS · BROWSER FX');
    ['Chorus','Phaser','Saturator'].forEach(name=>option(name,()=>choose(name),choices[key]===name));
    option('Restore original',()=>choose(null));
    option('Close',()=>popup.close());
    const r = anchor.getBoundingClientRect();
    popup.showModal();
    popup.style.left = Math.max(8,Math.min(innerWidth-popup.offsetWidth-10,r.left))+'px';
    popup.style.top = Math.max(8,Math.min(innerHeight-popup.offsetHeight-10,r.bottom+4))+'px';
  }
  function bindSwap(el) {
    const open = e => {e.preventDefault();swap(el.dataset.slot,el);};
    el.onclick = el.oncontextmenu = open;
    el.onkeydown = e => {
      if (e.key==='Enter'||e.key===' '||e.key==='ContextMenu'||(e.shiftKey&&e.key==='F10')) open(e);
    };
  }
  const play=document.querySelector('#listen'),dry=document.querySelector('#dry'),part=document.querySelector('#part'),volume=document.querySelector('#volume');
  const engineStatus=document.querySelector('#engine-status'),freeze=document.querySelector('#freeze');
  let wasm;
  freeze.onclick=()=>{banks[bank].freeze=!banks[bank].freeze;freeze.setAttribute('aria-pressed',freeze.getAttribute('aria-pressed')!=='true');syncAudio()};
  let ctx,processor,playing=false,generation=0,previous='';
  function snapshot(){
    const keys=Object.keys(slots);
    const types=keys.map(k=>slots[k].indexOf(choices[k]||slots[k][0]));
    const state={types,params,banks,freeze:freeze.getAttribute('aria-pressed')==='true',
      serial:['012','021','102','120','201','210'].indexOf(order.map(k=>keys.indexOf(k)).join('')),
      route:['parallel','serial','split'].indexOf(modeNow),sync:transport.value,bpm:+tempo.value,tapes,names:keys.map(k=>choices[k]||slots[k][0]),mode:modeNow,
      order:(modeNow==='serial'?order:keys).map(k=>keys.indexOf(k)),
      level:knobs.map(k=>k.value/100),links:knobs.map(k=>k.lfo),
      mods:mods.map(({wave,rate,depth})=>({wave,rate,depth})),
      lead:+part.value,volume:+volume.value/100,mix:dry.getAttribute('aria-pressed')==='true'?0:1};
    return state;
  }
  function syncAudio(){
    if(!processor||!playing)return;
    const state=snapshot();
    const json=JSON.stringify(state);
    if(json!==previous){previous=json;processor.port.postMessage(state)}
  }
  dry.onclick=()=>{dry.setAttribute('aria-pressed',dry.getAttribute('aria-pressed')!=='true');syncAudio()};
  part.onchange=()=>{tapes[0].on=part.value!=="2";tapes[1].on=!!+part.value;refreshDeck()};volume.oninput=syncAudio;
  function stopAudio(){
    if(auto.record)finishAuto();auto.run=false;playing=false;generation++;play.textContent='▶ Play';play.disabled=false;
    const old=processor,context=ctx;
    processor=ctx=null;engineStatus.textContent="";banks.forEach(b=>b.freeze=false);freeze.disabled=true;freeze.setAttribute("aria-pressed","false");refreshDeck();previous='';
    if(old)old.port.postMessage({stop:true});
    if(context)setTimeout(()=>context.close().catch(()=>{}),90);
  }
  play.onclick=async()=>{
    if(playing){stopAudio();return}
    if(!tapes.some(t=>t.on)){tapes[0].on=part.value!=="2";tapes[1].on=!!+part.value}
    const id=++generation;
    play.disabled=true;all.disabled=true;play.textContent='Loading…';
    try{
      try{ctx=new AudioContext({sampleRate:48000,latencyHint:'balanced'})}
      catch{ctx=new AudioContext({latencyHint:'balanced'})}
      wasm??=fetch('agent.wasm?v=2').then(r=>r.arrayBuffer()).then(bytes=>WebAssembly.compile(bytes)).catch(()=>null);
      const [module]=await Promise.all([wasm,ctx.resume(),ctx.audioWorklet.addModule('preview.js?v=dual2')]);
      if(id!==generation)return;
      processor=new AudioWorkletNode(ctx,'agent-preview',{processorOptions:{module},numberOfInputs:0,numberOfOutputs:1,outputChannelCount:[2]});
      processor.port.onmessage=e=>{if(id!==generation)return;
        if(e.data.engine){
          engineStatus.textContent=e.data.engine;renderRack();
          freeze.disabled=!e.data.engine.startsWith('App');
          return;
        }
        e.data.phase.forEach((v,i)=>mods[i].phase=v);e.data.waiting.forEach((v,i)=>views[i].waiting(v));e.data.positions.forEach((v,i)=>miniWaves[i].querySelector("i").style.left=views[i].cursor.style.left=v*100+"%")};
      views.forEach((v,i)=>{if(v.take())sendTake(i)});processor.connect(ctx.destination);
      playing=true;syncAudio();play.textContent='■ Stop';
    }catch(err){
      if(id===generation){stopAudio();play.textContent='Retry audio';console.error(err)}
    }finally{if(id===generation){play.disabled=false;refreshDeck()}}
  };
  document.addEventListener('visibilitychange',()=>{if(document.hidden)stopAudio()});
  window.addEventListener('pagehide',stopAudio);
  const order = Object.keys(slots);
  const rack = document.querySelector('.effect-list');
  const panel = document.querySelector('.mod-panel');
  const waves = ['Sine','Triangle','Square','Saw'];
  const mods = waves.map((_,i)=>({wave:i, rate:[0.4,0.25,1,0.6][i],depth:25,phase:0}));
  const knobs = Array.from(rack.querySelectorAll('article'),(row,i)=>{
    const key=order[i], dial=row.querySelector('.dial'), initial=[67,37,87][i];
    const k={row,key,dial,initial,info:row.querySelector("div>span").textContent,types:row.querySelector("div>p").textContent,value:initial,lfo:-1,label:row.querySelector('h3').textContent};
    dial.removeAttribute('aria-hidden');
    dial.tabIndex=0;
    dial.setAttribute('role','slider');
    dial.setAttribute('aria-valuemin','0');
    dial.setAttribute('aria-valuemax','100');
    dial.setAttribute('aria-orientation','vertical');
    dial.title='Drag up or down · Double-click to reset';
    k.out=document.createElement('output');
    k.out.setAttribute('aria-live','off');
    row.append(k.out);
    k.unlink=document.createElement('button');
    k.unlink.className='unlink';k.unlink.hidden=true;
    k.unlink.onclick=()=>assign(k,-1);
    row.append(k.unlink);
    let grab;
    dial.onpointerdown=e=>{
      if(e.button!==0)return;
      grab={x:e.clientX,y:e.clientY,start:k.value};
      dial.setPointerCapture(e.pointerId);
    };
    dial.onpointermove=e=>{
      if(grab && dial.hasPointerCapture(e.pointerId))setLevel(k,grab.start+(grab.y-e.clientY+e.clientX-grab.x)*0.65);
    };
    dial.onlostpointercapture=()=>grab=null;
    dial.onclick=()=>{if(armed>=0){assign(k,armed);arm(-1)}};
    dial.ondblclick=()=>setLevel(k,initial);
    dial.onkeydown=e=>{
      const steps={ArrowUp:1,ArrowRight:1,ArrowDown:-1,ArrowLeft:-1,Home:-100,End:100};
      if(e.key in steps){e.preventDefault();setLevel(k,k.value+steps[e.key])}
      if(e.key==='Enter'||e.key===' '){e.preventDefault();dial.click()}
    };
    setLevel(k,initial);
    return k;
  });
  function setLevel(k,v){
    k.value=Math.max(0,Math.min(100,Math.round(v)));
    banks[bank].levels[Object.keys(slots).indexOf(k.key)]=k.value;
    k.dial.setAttribute('aria-valuenow',k.value);
    paint(k,k.value);
  }
  function paint(k,v){
    v=Math.max(0,Math.min(100,Math.round(v)));
    if(k.last===v)return;
    k.rackPaint?.(v);k.last=v;k.out.textContent=v+'%';
    k.dial.style.setProperty('--angle',v*2.7+'deg');
  }
  function assign(k,i){
    banks[bank].links[knobs.indexOf(k)]=i;k.lfo=i;k.unlink.hidden=i<0;
    k.unlink.textContent='LFO '+(i+1)+' ×';
    k.unlink.title='Remove modulation';
    k.row.classList.remove('target');
    if(i<0)paint(k,k.value);
    else select(i);
  }
  function sample(type,x){
    return [Math.sin(2*Math.PI*x),1-4*Math.abs(x-.5),x<.5?1:-1,2*x-1][type];
  }
  let selected=0,armed=-1,prev=0;
  const squares=Array.from(panel.querySelectorAll('.mod-grid button'));
  const rate=panel.querySelector('#mod-rate'),depth=panel.querySelector('#mod-depth'),shape=panel.querySelector('select');
  function arm(i){
    armed=i;
    squares.forEach((b,j)=>b.setAttribute('aria-pressed',j===i));
    rack.classList.toggle('armed',i>=0);
    panel.querySelector('p').textContent=i<0?'Drag a square onto a dial, or tap both.':'Tap a dial to assign LFO '+(i+1)+'. Tap the square to cancel.';
  }
  function select(i){
    selected=i;
    squares.forEach((b,j)=>b.classList.toggle('chosen',j===i));
    const m=mods[i];
    rate.value=m.rate;depth.value=m.depth;shape.selectedIndex=m.wave;
    rate.nextElementSibling.textContent=m.rate.toFixed(2)+' Hz';
    depth.nextElementSibling.textContent=m.depth+'%';
    const points=Array.from({length:81},(_,j)=>j+','+(14-11*sample(m.wave,j/81))).join(' ');
    squares[i].innerHTML='<svg viewBox="0 0 80 28" aria-hidden="true"><polyline fill="none" stroke="currentColor" stroke-width="2" points="'+points+'"/></svg>LFO '+(i+1);
  }
  panel.oninput=()=>{
    Object.assign(mods[selected],{wave:shape.selectedIndex,rate:+rate.value,depth:+depth.value});
    select(selected);
  };
  function animate(now){
    const dt=Math.min(.1,(now-prev)/1000);prev=now;
    autoTick(now);syncAudio();
    mods.forEach(m=>m.phase=(m.phase+dt*m.rate)%1);
    for(const k of knobs)if(k.lfo>=0){
      const m=mods[k.lfo];
      paint(k,k.value+m.depth*sample(m.wave,m.phase));
    }
    requestAnimationFrame(animate);
  }
  requestAnimationFrame(animate);
  function drag(el,finish){
    let start,ghost,skip=false;
    function clear(){
      ghost?.remove();ghost=null;start=null;
      document.querySelectorAll('.target').forEach(t=>t.classList.remove('target'));
    }
    el.addEventListener('click',e=>{if(skip && e.detail){e.stopImmediatePropagation();e.preventDefault()}},true);
    el.onpointerdown=e=>{
      if(e.button!==0||!e.isPrimary)return;
      skip=false;start=[e.clientX,e.clientY];el.setPointerCapture(e.pointerId);
    };
    el.onpointermove=e=>{
      if(!start)return;
      if(!ghost){
        if(Math.hypot(e.clientX-start[0],e.clientY-start[1])<6)return;
        skip=true;ghost=document.createElement('div');ghost.className='patch-ghost';
        ghost.textContent=el.textContent;document.body.append(ghost);
      }
      ghost.style.left=e.clientX+'px';ghost.style.top=e.clientY+'px';
      document.querySelectorAll('.target').forEach(t=>t.classList.remove('target'));
      finish(e,false);
    };
    el.onpointerup=e=>{if(ghost)finish(e,true);clear()};
    el.onlostpointercapture=el.onpointercancel=clear;
  }
  squares.forEach((b,i)=>{
    select(i);
    b.onclick=()=>{select(i);arm(armed===i?-1:i)};
    drag(b,(e,done)=>{
      const k=knobs.find(k=>{
        const r=k.row.getBoundingClientRect();
        return e.clientX>=r.left&&e.clientX<=r.right&&e.clientY>=r.top&&e.clientY<=r.bottom;
      });
      if(k){k.row.classList.add('target');if(done){assign(k,i);arm(-1)}}
    });
  });
  select(0);arm(-1);
  function moveSlot(key,to){
    if(to<0||to>2||order[to]===key)return;
    order.splice(order.indexOf(key),1);order.splice(to,0,key);
    renderRoute('serial');
    document.querySelector('#route-diagram [data-slot="'+key+'"]').focus({preventScroll:true});
  }
  function serialDrag(el,i){
    el.classList.add('movable');
    el.addEventListener('keydown',e=>{
      if(['ArrowLeft','ArrowRight'].includes(e.key)){
        e.preventDefault();moveSlot(el.dataset.slot,i+(e.key==='ArrowLeft'?-1:1));
      }
    });
    drag(el,(e,done)=>{
      const target=document.elementFromPoint(e.clientX,e.clientY)?.closest('#route-diagram [data-slot],#live-rack [data-slot]');
      if(!target)return;
      target.classList.add('target');
      if(done)moveSlot(el.dataset.slot,order.indexOf(target.dataset.slot));
    });
  }
  function node(x, y, name, grain = false, width = 140) {
    return `<g role="button" tabindex="0" data-slot="${name}" aria-label="Swap ${choices[name] || name}"><rect class="node${grain ? ' grain-node' : ''}" x="${x}" y="${y}" width="${width}" height="54" rx="5"/><text x="${x + width / 2}" y="${y + 33}" text-anchor="middle">${choices[name] || name}</text></g>`;
  }
  function wire(path) { return `<path class="wire" d="${path}"/>`; }
  function renderRoute(mode) {
    modeNow = mode;renderRack(); let content;
    if (mode === 'serial') {
      content = '<text class="port" x="20" y="38">SOURCE</text><text class="port" x="660" y="224" text-anchor="end">FILTER → OUT</text>' +
        wire('M48 52V117H94 M234 117H270 M410 117H446 M586 117H632V197') +
        order.map((key,i)=>node(94+176*i,90,key,key==='GRAIN')).join('');
    } else if (mode === 'parallel') {
      content = '<text class="port" x="340" y="28" text-anchor="middle">SOURCE</text><text class="port" x="340" y="232" text-anchor="middle">FILTER → OUT</text>' +
        wire('M340 41V65 M140 65H540 M140 65V90 M340 65V90 M540 65V90 M140 144V185H540V144 M340 144V210') +
        node(70, 90, 'GRAIN', true) + node(270, 90, 'DELAY') + node(470, 90, 'REVERB');
    } else {
      content = '<text class="port" x="20" y="133">SOURCE</text><text class="port" x="660" y="133" text-anchor="end">FILTER → OUT</text>' +
        wire('M80 127H116 M256 127H306 M306 74V180 M306 74H350 M306 180H350 M490 74H534V180H490 M534 127H560') +
        node(116, 100, 'GRAIN', true) + node(350, 47, 'DELAY') + node(350, 153, 'REVERB');
    }
    const diagram = document.querySelector('#route-diagram');
    diagram.setAttribute("role","group"); diagram.innerHTML = `<svg viewBox="0 0 680 258" role="group">${content}</svg>`;
    diagram.querySelectorAll('[data-slot]').forEach(bindSwap);
    if(mode==='serial')diagram.querySelectorAll('[data-slot]').forEach(serialDrag);
    const chain=order.map(key=>choices[key]||key).join(' → ');
    document.querySelector('.swap-hint').textContent=(mode==='serial'?'Drag effects to reorder. ':'')+'Right-click or tap to swap.';
    for(const k of knobs){
      const label=choices[k.key]||k.label;
      k.row.querySelector('h3').textContent=label;
      const external=choices[k.key] && !slots[k.key].includes(label);
      k.row.querySelector('div>p').textContent=external?'VST3 · Preview':k.types;
      k.row.querySelector('div>span').textContent=external?'Replacing '+k.label+'. Adjust the send or assign an LFO.':k.info;
      k.dial.setAttribute('aria-label',label+' level');
    }
    const describe = text => text.replace(/Grain|Delay|Reverb/g, word => choices[word.toUpperCase()] || word);
    diagram.setAttribute('aria-label', mode==='serial'?chain:describe(labels[mode]));
    document.querySelector('#route-description').textContent = mode==='serial'?chain+' → FILTER → OUT':describe(descriptions[mode]);
    document.querySelectorAll('[data-route]').forEach(button => {
      const active = button.dataset.route === mode;
      button.classList.toggle('is-active', active);
      button.setAttribute('aria-pressed', String(active));
    });
  }
  document.querySelectorAll('[data-route]').forEach(button => button.addEventListener('click', () => renderRoute(button.dataset.route)));
  const deck=document.querySelector('#deck');
  let micStream,recCtx,recNode,recording=-1,requestId=0;
  const mic=deck.querySelector('#mic'),notice=deck.querySelector('#mic-note');
  function releaseMic(){
    requestId++;
    micStream?.getTracks().forEach(t=>t.stop());
    micStream=null;recNode=null;recording=-1;
    if(recCtx)recCtx.close().catch(()=>{});
    recCtx=null;
    mic.disabled=false;mic.textContent='Enable mic';mic.setAttribute('aria-pressed','false');
    notice.textContent='';refreshDeck();
  }
  mic.onclick=async()=>{
    if(micStream){releaseMic();return}
    if(!navigator.mediaDevices?.getUserMedia||!window.AudioWorkletNode){
      notice.textContent='Open this page in a browser with microphone access.';return;
    }
    const token=++requestId;
    mic.disabled=true;notice.textContent='Allow microphone access in your browser.';
    try{
      const context=recCtx=new AudioContext();
      await context.resume();
      await context.audioWorklet.addModule('capture.js');
      if(token!==requestId)return;
      const stream=await navigator.mediaDevices.getUserMedia({audio:{echoCancellation:false,noiseSuppression:false,autoGainControl:false},video:false});
      if(token!==requestId){stream.getTracks().forEach(t=>t.stop());return}
      micStream=stream;
      stream.getAudioTracks()[0].onended=()=>{if(stream===micStream)releaseMic()};
      recNode=new AudioWorkletNode(context,'capture',{outputChannelCount:[1]});
      context.createMediaStreamSource(stream).connect(recNode);recNode.connect(context.destination);
      recNode.port.onmessage=({data})=>{
        if(token!==requestId)return;
        if(data.seconds!==undefined){notice.textContent='Recording '+(recording?'B':'A')+' · '+data.seconds.toFixed(1)+' / 30 s · Press Finish to loop';return}
        if(recording<0)return;
        const i=recording;recording=-1;
        if(data.length<context.sampleRate*.15){notice.textContent='Take too short. Record at least 0.15 seconds.';refreshDeck();return}
        if(!playing)tapes[1-i].on=false;views[i].load(data,context.sampleRate);
        tapes[i].on=true;part.value=tapes[0].on?(tapes[1].on?1:0):2;
        notice.textContent='Recorded locally · Undo restores the previous loop.';
        if(!playing)play.click();
        refreshDeck();
      };
      mic.disabled=false;mic.textContent='Disable mic';mic.setAttribute('aria-pressed','true');
      notice.textContent='Headphones recommended · REC replaces a loop · 30 s max · Local only';
      refreshDeck();
    }catch(err){
      if(token!==requestId)return;
      releaseMic();notice.textContent=err.name==='NotAllowedError'?'Mic blocked. Allow microphone access in site settings, then retry.':'Mic unavailable. Check your input and retry.';
    }
  };
  document.addEventListener('visibilitychange',()=>{if(document.hidden)releaseMic()});
  window.addEventListener('pagehide',releaseMic);
  function sendTake(i){
    if(!processor)return;
    const take=views[i].take();
    processor.port.postMessage({bank:i,pcm:take?.pcm,rate:take?.rate});
  }
  const transport=deck.querySelector('#sync-mode'),tempo=deck.querySelector('#deck-tempo');
  transport.onchange=()=>{refreshDeck()};
  tempo.onchange=()=>{tempo.value=Math.max(40,Math.min(240,+tempo.value||88));syncAudio()};
  const defaults=()=>({on:true,start:0,end:1,stretch:1,pitch:0,filter:20000,level:1,pan:0,jump:0,dub:false});
  const tapes=[defaults(),defaults()];
  const controls=[['stretch',.5,2,.01],['pitch',-12,12,1],['filter',0,1,.001],['level',0,1.5,.01],['pan',-1,1,.01]];
  const format=(key,v)=>({stretch:v.toFixed(2)+'×',pitch:v+' st',filter:v>=1000?(v/1000).toFixed(1)+'k':Math.round(v)+' Hz',level:Math.round(v*100)+'%',pan:v===0?'C':(v<0?'L':'R')+Math.round(Math.abs(v)*100)})[key];
  const pair=deck.querySelector('.pair'),all=deck.querySelector('#both');
  const link=document.createElement('button');
  link.className='link-play';link.title='Link A and B play / pause';
  link.setAttribute('aria-label',link.title);
  link.setAttribute('aria-pressed','false');
  link.innerHTML='<svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" stroke-width="2"><rect x="4" y="9" width="12" height="9" rx="2"/><path d="M6 10V6a4 4 0 1 1 8 0v4"/></svg>';
  pair.append(link);
  let linked=false;
  link.onclick=()=>{linked=!linked;link.setAttribute('aria-pressed',linked);refreshDeck()};
  function both(){
    if(!playing){tapes.forEach(t=>t.on=true);part.value=1;play.click();return}
    if(tapes.every(t=>t.on)){stopAudio();return}
    tapes.forEach(t=>t.on=true);part.value=1;refreshDeck();
  }
  async function renderWav(i){
    const state=structuredClone(snapshot()),rate=48000;
    const warp=i&&state.sync==='lock'&&state.tapes.every(t=>t.on);
    const frames=Math.max(128,Math.round(rate*views[warp?0:i].duration()));
    state.tapes.forEach((t,j)=>t.on=i===j);
    if(warp)state.tapes[i].stretch*=views[0].duration()/views[i].duration();
    state.sync='free';state.lead=i?2:0;
    const offline=new OfflineAudioContext(2,frames,rate);
    wasm??=fetch('agent.wasm?v=2').then(r=>r.arrayBuffer()).then(bytes=>WebAssembly.compile(bytes)).catch(()=>null);
    const take=views[i].take();
    await offline.audioWorklet.addModule('preview.js?v=dual2');
    const node=new AudioWorkletNode(offline,'agent-preview',{processorOptions:{module:await wasm,initial:state,take:take?{bank:i,pcm:take.pcm,rate:take.rate}:null},numberOfInputs:0,numberOfOutputs:1,outputChannelCount:[2]});
    node.connect(offline.destination);
    const audio=await offline.startRendering();
    const buf=new ArrayBuffer(44+frames*4),d=new DataView(buf);
    const tag=(at,s)=>[...s].forEach((c,j)=>d.setUint8(at+j,c.charCodeAt(0)));
    tag(0,'RIFF');tag(8,'WAVEfmt ');tag(36,'data');
    for(const [at,v] of [[4,buf.byteLength-8],[16,16],[24,rate],[28,rate*4],[40,frames*4]])d.setUint32(at,v,true);
    for(const [at,v] of [[20,1],[22,2],[32,4],[34,16]])d.setUint16(at,v,true);
    for(let c=0;c<2;c++){
      const chan=audio.getChannelData(c);
      for(let j=0;j<frames;j++)d.setInt16(44+j*4+c*2,Math.round(Math.max(-1,Math.min(1,chan[j]))*32767),true);
    }
    const url=URL.createObjectURL(new Blob([buf],{type:'audio/wav'}));
    setTimeout(()=>URL.revokeObjectURL(url),120000);
    return {url,name:'Agent-Looper-'+(i?'B':'A')+'-'+new Date().toISOString().replace(/\D/g,'')+'.wav'};
  }
  function folderFor(i){
    const btn=document.createElement('button');
    btn.draggable=true;btn.className='wav-out';
    btn.title='Hold until lit and drag WAV to desktop, or click to download '+(i?'B':'A');
    btn.setAttribute('aria-label',btn.title);
    btn.innerHTML='<svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" stroke-width="1.6"><path d="M1 4h6l3 3h9v10H1z"/></svg>';
    let pending,file;
    function prepare(){
      file=null;btn.classList.remove('lit');
      const job=pending=renderWav(i).then(result=>{
        if(job===pending){file=result;btn.classList.add('lit');setTimeout(()=>{if(job===pending)btn.classList.remove('lit')},4000)}
        return result;
      }).catch(()=>{alert('Could not render WAV in this browser.');return null});
    }
    btn.onpointerdown=e=>{if(!e.button)prepare()};
    btn.onclick=async e=>{
      if(!pending||!e.detail)prepare();
      const result=await pending;if(!result)return;
      const a=document.createElement('a');a.href=result.url;a.download=result.name;a.click();
    };
    btn.ondragstart=e=>{
      if(!file){e.preventDefault();btn.onclick({detail:1});return}
      e.dataTransfer.effectAllowed='copy';
      e.dataTransfer.setData('DownloadURL','audio/wav:'+file.name+':'+file.url);
    };
    return btn;
  }
  const views=tapes.map((s,i)=>{
    const el=document.createElement('section'),name=i?'B · Lead':'A · Chords',history=[];
    pair.append(el);
    el.innerHTML='<header><strong>'+name+'</strong><output></output><button title="Restart loop">|◀</button></header><div class="tape"><canvas width="960" height="300"></canvas><i></i><b></b></div><div class="transport"><button>Play</button><button>+ Dub</button><button>Undo</button><button>Reset</button></div><div class="pots"></div>';
    const [restart,toggle,dub,undo,reset]=el.querySelectorAll('button');
    el.querySelector('header').insertBefore(folderFor(i),restart);
    const wave=el.querySelector('.tape'),canvas=el.querySelector('canvas'),g=canvas.getContext('2d');
    const data=renderPattern(12000),original=i?data.lead:data.chords;
    let samples=original,take=null;
    const flip=document.createElement('button');
    flip.textContent='REV';flip.title='Swap start and end';
    flip.onclick=()=>{save();[s.start,s.end]=[s.end,s.start];update()};
    el.querySelector('header').insertBefore(flip,restart);
    const rec=document.createElement('button');
    el.querySelector('header').insertBefore(rec,restart);
    rec.onclick=()=>{
      if(!recNode)return;
      if(recording===i){recNode.port.postMessage('finish');return}
      if(recording>=0)return;
      recording=i;
      if(playing){s.on=false;syncAudio()}
      recNode.port.postMessage('start');refreshDeck();
    };
    function draw(){
      g.clearRect(0,0,960,300);g.fillStyle=i?'#ffb49f':'#e2ff82';
      for(let x=0;x<960;x++){
        let h=0;
        for(let j=Math.floor(x*samples.length/960);j<(x+1)*samples.length/960;j+=Math.max(1,Math.floor(samples.length/96000))){
          const relative=j/samples.length-s.start,len=s.end-s.start;
          const echo=Math.min(.99999999,s.start+((relative*2-len/8)%len+len)%len);
          h=Math.max(h,Math.abs(samples[j]+(s.dub?.48*samples[Math.floor(echo*samples.length)]:0)));
        }
        h=Math.min(146,h*(take?Math.min(2800,138/take.peak):i?620:290));g.fillRect(x,150-h,1,2*h);
      }
    }
    const save=()=>{history.push({state:{...s},take});if(history.length>16)history.shift();undo.disabled=false};
    const mini=minis[i],miniWave=wave.cloneNode(true);
    mini.querySelector('.loop-wave').replaceWith(miniWave);
    miniWaves.push(miniWave);
    const miniPlay=button(mini.querySelector('.loop-label'),'Play',()=>toggle.click());

    const ranges=[];
    function range(key,min,max,step,parent){
      const r=document.createElement('input');
      r.type='range';r.min=min;r.max=max;r.step=step;r.setAttribute('aria-label',name+' '+key);
      parent.append(r);ranges.push([key,r]);
      r.onpointerdown=save;
      r.onkeydown=e=>{if(e.key.startsWith('Arrow')||['Home','End'].includes(e.key))save()};
      r.oninput=()=>{
        let v=+r.value;
        if(key==='start'||key==='end'){
          const other=key==='start'?s.end:s.start;
          if(Math.abs(v-other)<.02){
            const dir=other<.02?1:other>.98?-1:v===other?Math.sign(s[key]-other):Math.sign(v-other);
            v=other+.02*dir;
          }
        }
        
        s[key]=key==='filter'?40*500**v:v;
        update();
      };
      r.ondblclick=()=>{save();s[key]=defaults()[key];update()};
      return r;
    }
    for(const key of ['start','end'])range(key,0,1,.001,wave).className=key;
    for(const [key,min,max,step] of controls){
      const label=document.createElement('label');
      label.innerHTML=key+'<span></span><output></output>';
      el.querySelector('.pots').append(label);
      const r=range(key,min,max,step,label);
      r.onpointerdown=e=>{save();r.setPointerCapture(e.pointerId);const y=e.clientY,start=+r.value;
        r.onpointermove=m=>{if(r.hasPointerCapture(m.pointerId)){r.value=start+(y-m.clientY)*(max-min)/120;r.oninput()}};
        e.preventDefault();r.focus({preventScroll:true});
      };
    }
    let prev='';
    function update(){
      flip.setAttribute('aria-pressed',s.start>s.end);rec.hidden=!micStream;rec.disabled=recording>=0&&recording!==i;
      rec.textContent=recording===i?'■ Finish':'● Rec';
      rec.className=recording===i?'recording':'';
      el.querySelector('strong').textContent=take?(i?'B · Mic':'A · Mic'):name;
      const stamp=[s.dub,s.start,s.end].join();
      if(prev!==stamp){
        draw();prev=stamp;
        miniWave.querySelector('canvas').getContext('2d').drawImage(canvas,0,0);
      }
      wave.style.setProperty('--in',Math.min(s.start,s.end)*100+'%');wave.style.setProperty('--out',Math.max(s.start,s.end)*100+'%');
      const locked=i&&transport.value==='lock'&&tapes[0].on&&s.on;
      const duration=locked?views[0].duration():seconds();
      el.querySelector('output').textContent=(s.start>s.end?'◀ REV ':'')+duration.toFixed(3)+' s';
      miniWave.style.cssText=wave.style.cssText;
      mini.querySelector('.loop-duration').textContent=el.querySelector('output').textContent;
      miniPlay.textContent=playing&&s.on?'Ⅱ Pause':'▶ Play';
      for(const [key,r] of ranges){
        r.value=key==='filter'?Math.log(s.filter/40)/Math.log(500):s[key];
        if(r.parentNode===wave){
          let copy=miniWave.querySelector('.'+key);
          if(!copy){
            copy=r.cloneNode();miniWave.append(copy);
            copy.oninput=()=>{r.value=copy.value;r.oninput()};
            copy.onpointerdown=save;copy.onkeydown=r.onkeydown;copy.ondblclick=r.ondblclick;
          }
          copy.value=r.value;continue;
        }
        r.disabled=!!locked&&key==='stretch';
        const label=r.parentNode;
        label.style.setProperty('--rot',270*(r.value-r.min)/(r.max-r.min)+'deg');
        r.setAttribute('aria-valuetext',label.querySelector('output').textContent=r.disabled?'SYNC':format(key,s[key]));
      }
      waiting(false);
      toggle.classList.toggle('lit',playing&&s.on);
      dub.textContent=s.dub?'− Dub':'+ Dub';dub.setAttribute('aria-pressed',s.dub);
      undo.disabled=!history.length;
      if(!i&&transport.value==='lock')views[1].update();
      if(!playing)miniWave.querySelector('i').style.left=wave.querySelector('i').style.left=s.start*100+'%';
    }
    restart.onclick=()=>{s.jump++;wave.querySelector('i').style.left=s.start*100+'%'};
    toggle.onclick=()=>{
      if(linked){both();return}
      if(!playing){tapes.forEach(t=>t.on=t===s);play.click()}
      else{s.on=!s.on;if(!tapes.some(t=>t.on))stopAudio()}
      part.value=tapes[0].on?(tapes[1].on?1:0):2;refreshDeck();
    };
    dub.onclick=()=>{save();s.dub=!s.dub;update()};
    undo.onclick=()=>{const old=history.pop();if(old){const {on,jump}=s;Object.assign(s,old.state,{on,jump});if(old.take!==take)replace(old.take);update()}};
    reset.onclick=()=>{save();Object.assign(s,defaults(),{on:s.on,jump:s.jump+1});update()};
    function replace(next){
      take=next;samples=take?take.pcm:original;prev='';sendTake(i);
    }
    function load(pcm,rate){
      save();let peak=.001;
      for(let j=0;j<pcm.length;j++){
        pcm[j]*=Math.min(1,j/(rate*.005),(pcm.length-1-j)/(rate*.005));
        peak=Math.max(peak,Math.abs(pcm[j]));
      }
      Object.assign(s,defaults());replace({pcm,rate,peak});update();
    }
    function seconds(){return Math.abs(s.end-s.start)*(take?samples.length/take.rate:240/88)*s.stretch}
    function waiting(v){toggle.textContent=linked?(playing&&tapes.every(t=>t.on)?'Ⅱ Both':'▶ Both'):v?'Cancel':playing&&s.on?'Ⅱ Pause':'▶ Play';toggle.classList.toggle('queued',v)}
    return {duration:seconds,waiting,load,take:()=>take,update,cursor:wave.querySelector('i')};
  });
  const row=pair.querySelector('.transport');
  pair.insertBefore(link,pair.querySelectorAll('section')[1]);
  new ResizeObserver(()=>pair.style.setProperty('--link-y',(row.getBoundingClientRect().top-pair.getBoundingClientRect().top+row.offsetHeight/2)+'px')).observe(pair);
  function refreshDeck(){
    all.textContent=playing&&tapes.every(t=>t.on)?'■ Stop':'▶ Play both';
    motion.textContent=all.textContent;motion.disabled=play.disabled;
    motion.setAttribute('aria-pressed',playing);
    all.disabled=play.disabled;renderRack();views.forEach(v=>v.update());syncAudio();
  }
  document.querySelector('.instrument-foot a').onclick=()=>document.querySelector('[data-screen=loops]').click();
  motion.onclick=()=>all.click();
  all.onclick=both;
  deck.querySelector('#rack-link').onclick=()=>document.querySelector('[data-screen=effects]').click();
  rackReady=true;refreshDeck();
  renderRoute('serial');
})();
