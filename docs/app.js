(() => {
  'use strict';
  const motion = document.querySelector('#motion-toggle');
  const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)');
  function syncMotionPreference() {
    if (reducedMotion.matches) {
      motion.disabled = true;
      motion.textContent = 'Motion reduced';
    } else {
      motion.disabled = false;
      const paused = document.body.classList.contains('motion-paused');
      motion.innerHTML = paused ? 'Resume motion <span aria-hidden="true">▶</span>' : 'Pause motion <span aria-hidden="true">Ⅱ</span>';
    }
  }
  motion.addEventListener('click', () => {
    const paused = document.body.classList.toggle('motion-paused');
    motion.setAttribute('aria-pressed', String(paused));
    syncMotionPreference();
  });
  syncMotionPreference();
  reducedMotion.addEventListener('change', syncMotionPreference);

  const screens = {
    loops: {file: 'blueprint-loops.png', width: 1156, height: 736, caption: 'Blueprint · Dual loopers', alt: 'Actual Agent Looper Windows interface showing two loopers of different lengths, waveform handles and recording controls'},
    effects: {file: 'blueprint-effects.png', width: 1156, height: 736, caption: 'Preview · Right-click or tap an effect tab to swap it', alt: 'Actual Agent Looper Windows effects page showing looper A sends, effect routing, Freeze and granular controls'},
    lfo: {file: 'blueprint-lfo.png', width: 1156, height: 736, caption: 'Blueprint · LFO modulation', alt: 'LFO 1 settings with a tempo-locked sine wave assigned to the filter'}
  };
  document.querySelectorAll('[data-screen]').forEach(button => button.addEventListener('click', () => {
    const selected = screens[button.dataset.screen];
    document.querySelectorAll('[data-screen]').forEach(item => {
      const active = item === button;
      item.classList.toggle('is-active', active);
      item.setAttribute('aria-pressed', String(active));
    });
    const image = document.querySelector('#app-screen');
    image.src = selected.file;
    image.width = selected.width;
    image.height = selected.height;
    image.alt = selected.alt;
    document.querySelector('#screen-full').href = selected.file;
    document.querySelector('#screen-body').classList.toggle('effects-view', button.dataset.screen === 'effects');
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
    DELAY: ['Delay', 'Ping-Pong', 'POTS', 'Crystal'],
    REVERB: ['Hall', 'Room', 'PS1 SPU']
  };
  const choices = {};
  const screen = document.querySelector('#screen-body');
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
      const btn = screen.querySelector('[data-slot="'+key+'"]');
      btn.textContent = value || '';
      btn.setAttribute('aria-label','Swap '+(value || slots[key][0]));
      if (!anchor.isConnected) document.querySelector('#route-diagram [data-slot="'+key+'"]').focus({preventScroll:true});
    }
    heading(key+'  /  SWAP PREVIEW');
    slots[key].forEach(name => option(name,()=>choose(name === slots[key][0] ? null : name),name === (choices[key] || slots[key][0])));
    heading('REPLACE WITH VST3 · EXAMPLES');
    ['Tape Echo','Chorus','Phaser','Saturator'].forEach(name=>option(name,()=>choose(name),choices[key]===name));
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
  Object.keys(slots).forEach((key,i)=>{
    const button=document.createElement('button');
    button.dataset.slot=key;
    button.className='swap-tab';
    button.style.left=(21.25+24.62*i)+'%';
    button.setAttribute('aria-label','Swap '+slots[key][0]);
    button.title='Right-click or tap to swap';
    screen.append(button);
    bindSwap(button);
  });
  const play=document.querySelector('#listen'),dry=document.querySelector('#dry'),part=document.querySelector('#part'),volume=document.querySelector('#volume');
  let ctx,processor,playing=false,generation=0,previous='';
  function syncAudio(){
    if(!processor||!playing)return;
    const keys=Object.keys(slots);
    const state={names:keys.map(k=>choices[k]||slots[k][0]),mode:modeNow,
      order:(modeNow==='serial'?order:keys).map(k=>keys.indexOf(k)),
      level:knobs.map(k=>k.value/100),links:knobs.map(k=>k.lfo),
      mods:mods.map(({wave,rate,depth})=>({wave,rate,depth})),
      lead:+part.value,volume:+volume.value/100,mix:dry.getAttribute('aria-pressed')==='true'?0:1};
    const json=JSON.stringify(state);
    if(json!==previous){previous=json;processor.port.postMessage(state)}
  }
  dry.onclick=()=>{dry.setAttribute('aria-pressed',dry.getAttribute('aria-pressed')!=='true');syncAudio()};
  part.onchange=volume.oninput=syncAudio;
  function stopAudio(){
    playing=false;generation++;play.textContent='▶ Play';play.disabled=false;
    const old=processor,context=ctx;
    processor=ctx=null;previous='';
    if(old)old.port.postMessage({stop:true});
    if(context)setTimeout(()=>context.close().catch(()=>{}),90);
  }
  play.onclick=async()=>{
    if(playing){stopAudio();return}
    const id=++generation;
    play.disabled=true;play.textContent='Loading…';
    try{
      ctx=new AudioContext();
      await Promise.all([ctx.resume(),ctx.audioWorklet.addModule('preview.js?v=1')]);
      if(id!==generation)return;
      processor=new AudioWorkletNode(ctx,'agent-preview',{numberOfInputs:0,numberOfOutputs:1,outputChannelCount:[2]});
      processor.port.onmessage=e=>e.data.forEach((v,i)=>mods[i].phase=v);
      processor.connect(ctx.destination);
      playing=true;syncAudio();play.textContent='■ Stop';
    }catch(err){
      if(id===generation){stopAudio();play.textContent='Retry audio';console.error(err)}
    }finally{if(id===generation)play.disabled=false}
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
    k.dial.setAttribute('aria-valuenow',k.value);
    paint(k,k.value);
  }
  function paint(k,v){
    v=Math.max(0,Math.min(100,Math.round(v)));
    if(k.last===v)return;
    k.last=v;k.out.textContent=v+'%';
    k.dial.style.setProperty('--angle',v*2.7+'deg');
  }
  function assign(k,i){
    k.lfo=i;k.unlink.hidden=i<0;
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
    syncAudio();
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
      const target=document.elementFromPoint(e.clientX,e.clientY)?.closest('#route-diagram [data-slot]');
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
    modeNow = mode; let content;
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
  renderRoute('serial');
})();
