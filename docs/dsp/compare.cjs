const fs=require('fs'), m=new WebAssembly.Module(fs.readFileSync('agent.wasm'));
const imports={};
console.log(WebAssembly.Module.imports(m));
for(const e of WebAssembly.Module.imports(m))(imports[e.module]??={})[e.name]=()=>{throw Error(e.name)};
const api=new WebAssembly.Instance(m,imports).exports;
api._initialize?.();
const ptr=api.init(),p=new Float32Array(api.memory.buffer,ptr,640);
const ref=fs.existsSync('reference.bin')?new Float32Array(fs.readFileSync('reference.bin').buffer):null;
let err=0,sum=0,peak=0,n=0;
for(let k=0;k<15;k++){
 const start=performance.now();
 for(let j=0;j<375;j++){
  for(let i=0;i<128;i++){
    const t=j*128+i;
    p[5*i]=((t*13%509)-254)/1024;
    p[5*i+1]=((t*17%257)-128)/512;
    p[5*i+2]=.6;p[5*i+3]=.4;p[5*i+4]=.5;
  }
  api.render(128,k%3,k%5,Math.floor(k/3)%5,k%3,k%6,100,+(j>250));
  for(let i=0;i<640;i++){
    if(i%5<2){peak=Math.max(peak,Math.abs(p[i]));if(ref){let d=p[i]-ref[n];err=Math.max(err,Math.abs(d));sum+=d*d}}
    n++;
  }
 }
 console.log(k,Math.round(performance.now()-start));
}
console.log({peak,err,rms:Math.sqrt(sum/1440000),ref:ref?.length});

