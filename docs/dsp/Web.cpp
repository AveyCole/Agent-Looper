#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif
// GPL-2.0-or-later. Interleaved stereo followed by three send levels per frame.
#include "WindowsDSP.hpp"
static MasterFx *fx;
static float block[4096*5];
extern "C" float* init(){fx=new MasterFx();return block;}
static bool active=false;
extern "C" void parameter(int index,float value){active=true;switch(index){
case 0:fx->GrainMix=value;break;
case 1:fx->Position=value;break;
case 2:fx->GrainSize=value;break;
case 3:fx->GrainPitch=value;break;
case 4:fx->Spray=value;break;
case 5:fx->GrainJitter=value;break;
case 6:fx->GrainDetune=value;break;
case 7:fx->GrainTone=value;break;
case 8:fx->GrainShape=value;break;
case 9:fx->Density=value;break;
case 10:fx->GrainReverse=value;break;
case 11:fx->CloudFeedback=value;break;
case 12:fx->Cloudy=value;break;
case 13:fx->CloudWindow=value;break;
case 14:fx->Texture=value;break;
case 15:fx->Spread=value;break;
case 16:fx->CloudLoFi=value;break;
case 17:fx->Feedback=value;break;
case 18:fx->Time=value;break;
case 19:fx->DelaySync=value;break;
case 20:fx->Division=value;break;
case 21:fx->Feel=value;break;
case 22:fx->CrystalPitch=value;break;
case 23:fx->CrystalWindow=value;break;
case 24:fx->CrystalReverse=value;break;
case 25:fx->CrystalMix=value;break;
case 26:fx->CrystalWidth=value;break;
case 27:fx->TapeDrive=value;break;
case 28:fx->TapeWear=value;break;
case 29:fx->TapeTone=value;break;
case 30:fx->TapeFlutter=value;break;
case 31:fx->Size=value;break;
case 32:fx->HallTone=value;break;
case 33:fx->PsxPreset=value;break;
case 34:fx->BloomAttack=value;break;
case 35:fx->BloomDiffusion=value;break;
case 36:fx->BloomMotion=value;break;
case 37:fx->ResonRoot=value;break;
case 38:fx->ResonSpread=value;break;
case 39:fx->ResonExcite=value;break;
case 40:fx->ResonDetune=value;break;
case 41:fx->Filter=value;break;
}}
extern "C" void render(int frames,int grain,int delay,int verb,int route,int order,int bpm,int freeze){
  auto &f=*fx;
  f.GrainMode=grain;f.DelayMode=delay;f.ReverbMode=verb;
  f.Routing=route;f.SerialOrder=order;f.Tempo=bpm;f.Freeze=freeze;
  for(int i=0;i<frames;i++){
    float* p=block+5*i;
    f.Grain=p[2];f.Delay=p[3];f.Reverb=p[4];
    float l,r;f.ProcessBuiltin(p[0],p[1],l,r);
    if(active){float x,y;f.FilterOutput(p[0]+l,p[1]+r,x,y);l=x-p[0];r=y-p[1];}
    p[0]=l;p[1]=r;
  }
}

