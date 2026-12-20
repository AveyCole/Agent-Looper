class Capture extends AudioWorkletProcessor {
  constructor(){
    super();
    this.buffer=new Float32Array(sampleRate*30);
    this.n=-1;
    this.port.onmessage=e=>{
      if(e.data==='start')this.n=0;
      else if(this.n>=0)this.finish();
    };
  }
  finish(){
    const pcm=this.buffer.slice(0,this.n);
    this.n=-1;
    this.port.postMessage(pcm,[pcm.buffer]);
  }
  process(inputs){
    const channel=inputs[0][0];
    if(this.n>=0&&channel){
      if(this.n%4096===0)this.port.postMessage({seconds:this.n/sampleRate});
      const size=Math.min(channel.length,this.buffer.length-this.n);
      this.buffer.set(channel.subarray(0,size),this.n);
      this.n+=size;
      if(this.n===this.buffer.length)this.finish();
    }
    return true;
  }
}
registerProcessor('capture',Capture);
