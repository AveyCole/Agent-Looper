#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif
// GPL-2.0-or-later. Interleaved stereo followed by three send levels per frame.
#include "WindowsDSP.hpp"
static MasterFx *fx;
static float block[4096*5];
extern "C" float* init(){fx=new MasterFx();return block;}
extern "C" void render(int frames,int grain,int delay,int verb,int route,int order,int bpm,int freeze){
  auto &f=*fx;
  f.GrainMode=grain;f.DelayMode=delay;f.ReverbMode=verb;
  f.Routing=route;f.SerialOrder=order;f.Tempo=bpm;f.Freeze=freeze;
  for(int i=0;i<frames;i++){
    float* p=block+5*i;
    f.Grain=p[2];f.Delay=p[3];f.Reverb=p[4];
    float l,r;f.ProcessBuiltin(p[0],p[1],l,r);
    p[0]=l;p[1]=r;
  }
}

