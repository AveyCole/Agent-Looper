const tau=2*Math.PI;
export function renderPattern(sr) {
  const step=sr*60/88/4,n=Math.round(step*16);
  const chords=new Float32Array(n),lead=new Float32Array(n);
  function note(buffer,s,key,level,decay,bright){
    const start=Math.round((s+(s%2)*.2)*step),w=tau*440*2**((key-69)/12);
    for(let j=0;j<sr*decay*7;j++){
      const t=j/sr,p=w*t+.018*Math.sin(30*t),a=level*Math.min(1,t/.009)*Math.exp(-t/decay);
      buffer[(start+j)%n]+=a*(Math.sin(p+bright*Math.exp(-9*t)*Math.sin(2*p))+.22*Math.sin(2.004*p)+.09*Math.sin(3*p));
    }
  }
  [[38,50,53,57,60],[36,48,52,55,59]].forEach((notes,i)=>notes.forEach((key,j)=>note(chords,i*8,key,j ? .095:.13,.53,.6)));
  [0,4,7,10,14].forEach((s,i)=>note(lead,s,[62,65,69,67,64][i],.17,.16,1.7));
  return {chords,lead};
}
