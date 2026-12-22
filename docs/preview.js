import {renderPattern} from './pattern.js';
// Browser audition engine. Faded Signal factory pattern, D Dorian, 88 BPM.
const rates=[.5,.75,1.5,2],intervals=[.5,2,1.5,1];
const sr=sampleRate, tau=2*Math.PI;
// Shared Hann window avoids repeated transcendental calls in each grain.
const hann=Float32Array.from({length:4096},(_,i)=>.5-.5*Math.cos(tau*i/4096));
class Tape {
  constructor(data){
    this.data=data;this.pos=0;this.gain=0;this.low=0;this.pan=0;this.phase=0;this.delta=0;this.last=0;this.fade=0;
  }
  read(pos){
    const a=this.data,n=a.length,x=pos>=0&&pos<this.len?pos:pos-Math.floor(pos/this.len)*this.len;
    const i=Math.floor(x),idx=this.start+this.dir*i;
    const next=i+1===this.len?this.start:idx+this.dir;
    return a[idx]+(a[next]-a[idx])*(x-i);
  }
  setup(s){
    const n=this.data.length;
    this.dir=s.start>s.end?-1:1;
    this.start=Math.round(n*s.start)-(this.dir<0?1:0);
    this.len=Math.max(1,Math.abs(Math.round(n*s.end)-Math.round(n*s.start)));
    if(this.jump!==s.jump||this.pos>=this.len||this.origin!==this.start||this.direction!==this.dir){
      this.pos=0;this.jump=s.jump;this.origin=this.start;this.direction=this.dir;this.fade=1;this.old=this.last;
    }
    this.step=(this.scale||1)/s.stretch;this.shift=(this.scale||1)*2**(s.pitch/12)-this.step;
    this.alpha=1-Math.exp(-tau*s.filter/sr);
    this.target=s.on?s.level:0;this.balance=s.pan;this.dub=s.dub;
  }
  next(){
    this.gain+=(this.target-this.gain)*.003;
    this.pan+=(this.balance-this.pan)*.003;
    if(!this.target&&this.gain<.00001)return 0;
    this.delta+=(this.shift-this.delta)*.002;
    const p=this.pos,span=sr*.065;
    let y=this.read(p);
    if(Math.abs(this.delta)>.00001){
      const a=this.phase,b=(a+.5)%1,w=.5-.5*Math.cos(tau*a);
      y=w*this.read(p+(a-.5)*span*this.delta)+(1-w)*this.read(p+(b-.5)*span*this.delta);
    }
    this.phase=(this.phase+1/span)%1;
    if(this.dub)y+=.48*this.read(p*2-this.len/8);
    if(this.fade>0){y+=(this.old-y)*this.fade;this.fade-=1/(sr*.008)}
    this.last=y;this.pos+=this.step;
    if(this.pos>=this.len){this.pos%=this.len;this.wrapped=true;this.old=y;this.fade=1}
    this.low+=this.alpha*(y-this.low);
    return this.low*this.gain;
  }
}
class Effect {
  constructor(ch){
    this.ch=ch;
    this.buf=new Float32Array(2**Math.ceil(Math.log2(sr*1.3)));
    this.mask=this.buf.length-1;
    this.combs=[.0297,.0371,.0411,.0437,.0531,.0617].map(t=>new Float32Array(Math.round(sr*(t+.0013*ch))));
    this.name='';this.wet=0;
    this.damp=new Float32Array(6);
    this.diffusers=[.0047,.0023,.0017].map(t=>new Float32Array(Math.round(sr*(t+.00013*ch))));
    this.low=0;this.fb=0;this.z=new Float32Array(4);
  }
  // Invalidate old history by age instead of zeroing large buffers on the audio thread.
  read(pos){
    if(pos<this.since)return 0;
    const i=Math.floor(pos),a=pos-i;
    return this.buf[i&this.mask]*(1-a)+this.buf[(i+1)&this.mask]*a;
  }
  process(x,t,name){
    if(this.name!==name){
      if(this.wet>0){
        this.wet=Math.max(0,this.wet-1/(sr*.024));
      }else{
        this.name=name;this.since=t;this.grainPhase=0;this.low=this.fb=0;
        this.z.fill(0);this.damp.fill(0);
      }
    }else if(this.wet<1)this.wet=Math.min(1,this.wet+1/(sr*.045));
    return this.run(x,t,this.name)*this.wet;
  }
  run(x,t,name){
    const age=t-this.since;
    const b=this.buf,m=this.mask,c=this.ch;
    if(name==='Hall'||name==='Room'||name==='PS1 SPU'){
      let sum=0;
      const ps=name==='PS1 SPU',decay=name==='Room' ? .57:ps ? .81:.887;
      for(let j=0;j<6;j++){
        const line=this.combs[j];
        const i=t%line.length,v=age<line.length?0:line[i];
        this.damp[j]+=(v-this.damp[j])*(ps ? .32:.61);
        sum+=v;
        line[i]=x+this.damp[j]*decay;
      }
      // Short all-pass stages diffuse the parallel comb reflections.
      let y=sum*.19;
      for(let j=0;j<3;j++){
        const line=this.diffusers[j],i=t%line.length;
        const v=age<line.length?0:line[i];
        const next=v-.62*y;
        line[i]=y+.62*next;y=next;
      }
      this.low+=(y-this.low)*(ps ? .18:.65);
      return ps?Math.round(this.low*2048)/2048:this.low;
    }
    if(name==='Saturator')return Math.tanh(5*x)*.52;
    if(name==='Phaser'){
      let y=x,a=.55+.38*Math.sin(t*2.9/sr+c);
      for(let i=0;i<4;i++){const v=this.z[i]-a*y;this.z[i]=y+a*v;y=v}
      return (x+y)*.8;
    }
    if(name==='Chorus'){
      b[t&m]=x;
      return .65*(x+this.read(t-sr*(.015+.005*Math.sin(4*t/sr+c*2))));
    }
    const crystal=name==='Crystal',grain=crystal||name==='Granular'||name==='Clouds'||name==='Cloud Delay';
    if(grain){
      const cloud=name==='Clouds',echo=name==='Cloud Delay',len=sr*(cloud ? .19:.105);
      b[t&m]=x+this.fb*(echo ? .52:.22);
      let sum=0;
      for(let j=0;j<4;j++){
        let p=this.grainPhase+j*.25;if(p>=1)p--;const rate=crystal?2:cloud?rates[j]:intervals[j];
        const pos=t-sr*((echo||crystal ? .34:.025)+j*.024+c*.012)-len*(rate>1?(rate-1)*(1-p):(1-rate)*p);
        sum+=this.read(pos)*hann[(p*4096)|0];
      }
      this.grainPhase+=1/len;if(this.grainPhase>=1)this.grainPhase--;
      this.low+=(sum*.48-this.low)*.69;return this.fb=this.low;
    }
    const tape=name==='Tape Echo',pots=name==='POTS';
    const time=name==='Ping-Pong'?(c?1:.5):tape ? .75:.5;
    let y=this.read(t-sr*(time*60/88+(tape ? .002*Math.sin(t*5/sr):0)));
    if(pots)y=age<Math.round(sr*time*60/88)+Math.round(sr/12000)?0:Math.round(b[(t-t%Math.round(sr/12000)-Math.round(sr*time*60/88))&m]*128)/128;
    this.low+=(y-this.low)*(tape ? .14:.69);
    b[t&m]=x+this.low*(tape ? .58:.41);
    return this.low;
  }
}
class Preview extends AudioWorkletProcessor{
  constructor(options){
    super();
    this.dry=new Float32Array(4096*2);
    const module=options.processorOptions?.module;
    if(module&&sr===48000){
      try{
        const imports={};
        for(const entry of WebAssembly.Module.imports(module)){
          (imports[entry.module]??={})[entry.name]=()=>{throw Error(entry.name)};
        }
        this.engines=[0,1].map(()=>{
          const api=new WebAssembly.Instance(module,imports).exports;
          api._initialize?.();
          const ptr=api.init();
          return {api,block:new Float32Array(api.memory.buffer,ptr,4096*5)};
        });
        this.native=true;
      }catch(e){console.warn(e)}
    }
this.pattern=renderPattern(sr);this.tapes=[new Tape(this.pattern.chords),new Tape(this.pattern.lead)];this.t=0;this.effects=[0,1].map(c=>[0,1,2].map(()=>new Effect(c)));
    this.level=[0,0,0];this.mix=0;this.lead=0;this.volume=0;
    this.phase=[0,0,0,0];this.limit=1;
    this.port.onmessage=e=>{
      if(e.data.bank!==undefined){
        const {bank,pcm,rate}=e.data;
        const tape=new Tape(pcm||(bank?this.pattern.lead:this.pattern.chords));
        tape.scale=pcm?rate/sr:1;
        this.tapes[bank]=tape;return;
      }
      if(e.data.stop){this.stopping=true;return}const useNative=!!this.native&&e.data.types.every(n=>n>=0);
      if(useNative!==this.reported){
        this.reported=useNative;
        this.port.postMessage({engine:useNative?'App FX · 48 kHz':'Browser FX · simulation'});
      }
      e.data.native=useNative;
      if(this.state&&(this.state.native!==useNative||this.state.mode!==e.data.mode||this.state.order.join()!==e.data.order.join()))this.pending=e.data;else {this.pending=null;this.state=e.data}};
    const {initial,take}=options.processorOptions||{};
    if(take)this.port.onmessage({data:take});
    if(initial)this.port.onmessage({data:initial});
  }
  process(inputs,outputs){
    if(this.pending&&this.mix<.001){this.state=this.pending;this.pending=null}
    const s=this.state,out=outputs[0];
    if(!s)return true;
    const [a,b,c]=s.order;const [A,B]=this.tapes;
    const bar=Math.round(sr*240/s.bpm);
    for(let i=0;i<2;i++){const t=this.tapes[i];
      const config=s.tapes[i];
      const launch=config.on&&(!t.enabled||t.jump!==config.jump);
      t.setup(config);
      if(!config.on||this.sync!==s.sync)t.wait=false;
      if(launch&&this.t&&config.on){
        if(s.sync==='bar')t.wait='bar';
        if(i&&s.sync==='cycle'&&s.tapes[0].on)t.wait='cycle';
      }
      if(t.wait==='cycle'&&!s.tapes[0].on)t.wait=false;
      t.enabled=config.on;
    }
    this.sync=s.sync;
    const lock=s.sync==='lock'&&A.enabled&&B.enabled;
    if(lock){
      B.step=A.step*B.len/A.len;
      B.shift=(B.scale||1)*2**(s.tapes[1].pitch/12)-B.step;
      B.pos=A.pos*B.len/A.len;
    }
    const count=out[0].length;
    if(s.native&&this.loaded!==s){
      for(let k=0;k<2;k++){
        const api=this.engines[k].api;
        for(let j=0;j<s.params.length-1;j++)api.parameter(j,s.params[j]);
        api.parameter(s.params.length-1,s.banks[k].filter);
      }
      this.loaded=s;
    }
    for(let i=0;i<count;i++,this.t++){
      const t=this.t;
      this.lead+=(s.lead-this.lead)*.002;


      if(A.wait&&t%bar===0){A.wait=false;A.pos=0}
      if(B.wait&&(B.wait==='bar'?t%bar===0:A.wrapped)){B.wait=false;B.pos=0}
      A.wrapped=false;
      const va=A.wait?0:A.next(),vb=B.wait?0:B.next();
      for(let j=0;j<4;j++){this.phase[j]+=s.mods[j].rate/sr;if(this.phase[j]>=1)this.phase[j]--;}
      if(!s.native)for(let j=0;j<3;j++){
        let v=s.level[j],id=s.links[j];
        if(id>=0){
          const p=this.phase[id],m=s.mods[id];
          const wave=m.wave===0?Math.sin(tau*p):m.wave===1?1-4*Math.abs(p-.5):m.wave===2?(p<.5?1:-1):2*p-1;
          v=Math.max(0,Math.min(1,v+wave*m.depth/100));
        }
        this.level[j]+=(v-this.level[j])*.002;
      }
      if(s.native){
        const j=i*5;
        for(let h=0;h<2;h++){
          const block=this.engines[h].block,tape=this.tapes[h],x=h?vb:va,bank=s.banks[h];
          block[j]=x*Math.sqrt(1-tape.pan);block[j+1]=x*Math.sqrt(1+tape.pan);
          for(let k=0;k<3;k++){
            let v=bank.levels[k]/100;
            const id=bank.links[k];
            if(id>=0){
              const p=this.phase[id],m=s.mods[id];
              v+=m.depth/100*(m.wave===0?Math.sin(tau*p):m.wave===1?1-4*Math.abs(p-.5):m.wave===2?(p<.5?1:-1):2*p-1);
            }
            block[j+2+k]=Math.max(0,Math.min(1,v));
          }
        }
        this.dry[2*i]=this.engines[0].block[j]+this.engines[1].block[j];
        this.dry[2*i+1]=this.engines[0].block[j+1]+this.engines[1].block[j+1];
        continue;
      }
      for(let ch=0;ch<2;ch++){
        const side=ch?1:-1;const x=va*Math.sqrt(1+side*A.pan)+vb*Math.sqrt(1+side*B.pan);const fx=this.effects[ch],l=this.level,n=s.names;
        const first=fx[a].process(x,t,n[a])*l[a];
        const mid=x+first;
        const second=fx[b].process(s.mode==='parallel'?x:mid,t,n[b])*l[b];
        const last=fx[c].process(s.mode==='parallel'?x:s.mode==='split'?mid:mid+second,t,n[c])*l[c];
        this.dry[i*2+ch]=x;out[ch][i]=first+second+last;
      }
    }
    if(s.native)for(let h=0;h<2;h++)this.engines[h].api.render(count,...s.types,s.route,s.serial,s.bpm,s.banks[h].freeze?1:0);
    for(let i=0;i<count;i++){
      this.volume+=((this.stopping?0:s.volume)-this.volume)*.002;
      this.mix+=((this.pending?0:s.mix)-this.mix)*.002;
      for(let ch=0;ch<2;ch++){
        const wet=s.native?this.engines[0].block[i*5+ch]+this.engines[1].block[i*5+ch]:out[ch][i];
        out[ch][i]=this.dry[i*2+ch]+this.mix*wet;
      }
      // Linked peak control keeps quiet passages linear and preserves stereo balance.
      const peak=Math.max(Math.abs(out[0][i]),Math.abs(out[1][i]));
      this.limit=Math.min(this.limit+(1-this.limit)*.00015,.83/Math.max(.83,peak));
      const gain=this.volume*this.limit;
      for(let ch=0;ch<2;ch++){
        out[ch][i]*=gain;
      }
    }
    if(this.t%2048===0)this.port.postMessage({waiting:this.tapes.map(t=>!!t.wait),phase:this.phase,positions:this.tapes.map(t=>(t.start+t.dir*t.pos+(t.dir<0?1:0))/t.data.length)});
    return !this.stopping||this.volume>.00001;
  }
}
registerProcessor('agent-preview',Preview);
