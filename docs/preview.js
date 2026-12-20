import {renderPattern} from './pattern.js';
// Browser audition engine. Faded Signal factory pattern, D Dorian, 88 BPM.
const rates=[.5,.75,1.5,2],intervals=[.5,2,1.5,1];
const sr=sampleRate, tau=2*Math.PI;
class Tape {
  constructor(data){
    this.data=data;this.pos=0;this.gain=0;this.low=0;this.pan=0;this.phase=0;this.delta=0;this.last=0;this.fade=0;
  }
  read(pos){
    const a=this.data,n=a.length,x=((pos%this.len)+this.len)%this.len;
    const idx=this.start+x|0;
    return a[idx]+(a[(idx+1)%n]-a[idx])*(x%1);
  }
  setup(s){
    const n=this.data.length;
    this.start=Math.round(n*s.start);this.len=Math.round(n*s.end)-this.start;
    if(this.jump!==s.jump||this.pos>=this.len||this.origin!==this.start){
      this.pos=0;this.jump=s.jump;this.origin=this.start;this.fade=1;this.old=this.last;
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
    if(this.pos>=this.len){this.pos-=this.len;this.old=y;this.fade=1}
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
    this.low=0;this.fb=0;this.z=new Float32Array(4);
  }
  clear(){
    this.buf.fill(0);
    this.z.fill(0);
    for(const line of this.combs)line.fill(0);
    this.low=this.fb=0;
  }
  read(pos){
    const i=Math.floor(pos),a=pos-i;
    return this.buf[i&this.mask]*(1-a)+this.buf[(i+1)&this.mask]*a;
  }
  run(x,t,name){
    const b=this.buf,m=this.mask,c=this.ch;
    if(name==='Hall'||name==='Room'||name==='PS1 SPU'){
      let sum=0;
      const ps=name==='PS1 SPU',decay=name==='Room' ? .57:ps ? .81:.887;
      for(let j=0;j<6;j++){
        const line=this.combs[j];
        const i=t%line.length,v=line[i];sum+=v;
        line[i]=x+v*decay;
      }
      this.low+=(sum*.27-this.low)*(ps ? .18:.45);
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
        const p=(t/len+j*.25)%1,rate=crystal?2:cloud?rates[j]:intervals[j];
        const pos=t-sr*((echo||crystal ? .34:.025)+j*.024+c*.012)-len*(rate>1?(rate-1)*(1-p):(1-rate)*p);
        sum+=this.read(pos)*(.5-.5*Math.cos(tau*p));
      }
      return this.fb=sum*.57;
    }
    const tape=name==='Tape Echo',pots=name==='POTS';
    const time=name==='Ping-Pong'?(c?1:.5):tape ? .75:.5;
    let y=this.read(t-sr*(time*60/88+(tape ? .002*Math.sin(t*5/sr):0)));
    if(pots)y=Math.round(b[(t-t%Math.round(sr/12000)-Math.round(sr*time*60/88))&m]*128)/128;
    this.low+=(y-this.low)*(tape ? .14:.69);
    b[t&m]=x+this.low*(tape ? .58:.41);
    return this.low;
  }
}
class Preview extends AudioWorkletProcessor{
  constructor(){
    super();this.pattern=renderPattern(sr);this.tapes=[new Tape(this.pattern.chords),new Tape(this.pattern.lead)];this.t=0;this.effects=[0,1].map(c=>[0,1,2].map(()=>new Effect(c)));
    this.level=[0,0,0];this.mix=0;this.lead=0;this.volume=0;
    this.phase=[0,0,0,0];
    this.port.onmessage=e=>{
      if(e.data.bank!==undefined){
        const {bank,pcm,rate}=e.data;
        const tape=new Tape(pcm||(bank?this.pattern.lead:this.pattern.chords));
        tape.scale=pcm?rate/sr:1;
        this.tapes[bank]=tape;return;
      }
      if(e.data.stop){this.stopping=true;return}if(this.state&&(this.state.mode!==e.data.mode||this.state.names.join()!==e.data.names.join()||this.state.order.join()!==e.data.order.join()))this.pending=e.data;else {this.pending=null;this.state=e.data}};
  }
  process(inputs,outputs){
    if(this.pending&&this.mix<.001){for(let i=0;i<3;i++)if(this.state.names[i]!==this.pending.names[i]){
      this.effects[0][i].clear();this.effects[1][i].clear();
    }
    this.state=this.pending;this.pending=null}
    const s=this.state,out=outputs[0];
    if(!s)return true;
    const [a,b,c]=s.order;this.tapes.forEach((t,i)=>t.setup(s.tapes[i]));
    for(let i=0;i<out[0].length;i++,this.t++){
      const t=this.t;
      this.lead+=(s.lead-this.lead)*.002;
      this.volume+=((this.stopping?0:s.volume)-this.volume)*.002;
      this.mix+=((this.pending?0:s.mix)-this.mix)*.002;
      const A=this.tapes[0],B=this.tapes[1],va=A.next(),vb=B.next();
      for(let j=0;j<4;j++)this.phase[j]=(this.phase[j]+s.mods[j].rate/sr)%1;
      for(let j=0;j<3;j++){
        let v=s.level[j],id=s.links[j];
        if(id>=0){
          const p=this.phase[id],m=s.mods[id];
          const wave=m.wave===0?Math.sin(tau*p):m.wave===1?1-4*Math.abs(p-.5):m.wave===2?(p<.5?1:-1):2*p-1;
          v=Math.max(0,Math.min(1,v+wave*m.depth/100));
        }
        this.level[j]+=(v-this.level[j])*.002;
      }
      for(let ch=0;ch<2;ch++){
        const side=ch?1:-1;const x=va*Math.sqrt(1+side*A.pan)+vb*Math.sqrt(1+side*B.pan);const fx=this.effects[ch],l=this.level,n=s.names;
        const first=fx[a].run(x,t,n[a])*l[a];
        const mid=x+first;
        const second=fx[b].run(s.mode==='parallel'?x:mid,t,n[b])*l[b];
        const last=fx[c].run(s.mode==='parallel'?x:s.mode==='split'?mid:mid+second,t,n[c])*l[c];
        out[ch][i]=this.volume*Math.tanh(1.35*(x+this.mix*(first+second+last)));
      }
    }
    if(this.t%2048===0)this.port.postMessage({phase:this.phase,positions:this.tapes.map(t=>(t.start+t.pos)/t.data.length)});
    return !this.stopping||this.volume>.00001;
  }
}
registerProcessor('agent-preview',Preview);
