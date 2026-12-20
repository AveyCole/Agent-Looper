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
  function node(x, y, name, grain = false, width = 140) {
    return `<g role="button" tabindex="0" data-slot="${name}" aria-label="Swap ${choices[name] || name}"><rect class="node${grain ? ' grain-node' : ''}" x="${x}" y="${y}" width="${width}" height="54" rx="5"/><text x="${x + width / 2}" y="${y + 33}" text-anchor="middle">${choices[name] || name}</text></g>`;
  }
  function wire(path) { return `<path class="wire" d="${path}"/>`; }
  function renderRoute(mode) {
    modeNow = mode; let content;
    if (mode === 'serial') {
      content = '<text class="port" x="20" y="38">SOURCE</text><text class="port" x="660" y="224" text-anchor="end">FILTER → OUT</text>' +
        wire('M48 52V117H94 M234 117H270 M410 117H446 M586 117H632V197') +
        node(94, 90, 'GRAIN', true) + node(270, 90, 'DELAY') + node(446, 90, 'REVERB');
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
    const describe = text => text.replace(/Grain|Delay|Reverb/g, word => choices[word.toUpperCase()] || word);
    diagram.setAttribute('aria-label', describe(labels[mode]));
    document.querySelector('#route-description').textContent = describe(descriptions[mode]);
    document.querySelectorAll('[data-route]').forEach(button => {
      const active = button.dataset.route === mode;
      button.classList.toggle('is-active', active);
      button.setAttribute('aria-pressed', String(active));
    });
  }
  document.querySelectorAll('[data-route]').forEach(button => button.addEventListener('click', () => renderRoute(button.dataset.route)));
  renderRoute('serial');
})();
