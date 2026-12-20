// DSP adapted from published Agent Looper Windows 1.7.2 (GPL-2.0-or-later).
// POTS adaptation retains its MIT notice in Licenses/POTS.LICENSE.txt.
#include <vector>
#include <memory>
struct MasterFx;struct PluginRack;void pluginStep(PluginRack&,MasterFx&,float,float,float&,float&);
#include <array>
#include <cmath>
#include <algorithm>
#include <cstdint>
#include <string>
template<class A,class B> inline auto mx(A a,B b){using C=std::common_type_t<A,B>;return std::max(C(a),C(b));}
template<class A,class B> inline auto mn(A a,B b){using C=std::common_type_t<A,B>;return std::min(C(a),C(b));}
template<class T> inline void zero(std::vector<T>&v,int first,int n){std::fill(v.begin()+first,v.begin()+first+n,T{});}
struct FxOrder{inline static const std::array<std::array<int,3>,6> Orders={{{2,1,0},{2,0,1},{1,2,0},{1,0,2},{0,2,1},{0,1,2}}};static const std::array<int,3>&Items(int n){return Orders[std::clamp(n,0,5)];}static int Move(int code,int from,int to){auto a=Items(code);int moved=a[from];if(from<to)for(int i=from;i<to;i++)a[i]=a[i+1];else for(int i=from;i>to;i--)a[i]=a[i-1];a[to]=moved;for(int j=0;j<6;j++)if(a==Orders[j])return j;return 0;}};
struct MasterFx;

float fxRead(const std::vector<float>&,double);float fxGrainRead(const std::vector<float>&,double,int);const std::vector<float>&fxGrainWindow();float grainShape(float,float);
namespace AtmosFx{void reset(MasterFx&);}



/** SPU-style wet path: preset geometries, SAME/DIFF reflections, four comb taps,
 * two allpasses, signed 16-bit RAM and 22.05 kHz processing. 48 kHz I/O uses a new
 * bandlimited resampler; this is an original adaptation, not bit-exact emulation.
 * Topology/preset data: https://psx-spx.consoledev.net/soundprocessingunitspu/ */
struct PsxReverb {
 std::vector<float> ram=std::vector<float>(32768),inputL=std::vector<float>(64),inputR=std::vector<float>(64);
 int at=0,inputAt=0,phase=0;float wall=-.575f,tone=.35f,previousL=0,previousR=0,nextL=0,nextR=0,lowL=0,lowR=0,dcL=0,dcR=0;
 int silent=0;float energy=0,tailGate=1;bool asleep=0;
 float left=0,right=0;
 inline static std::vector<std::vector<int>> PROGRAMS=std::vector<std::vector<int>>{std::vector<int>{0x01A5,0x0139,0x6000,0x5000,0x4C00,0xB800,0xBC00,0xC000,0x6000,0x5C00,0x15BA,0x11BB,0x14C2,0x10BD,0x11BC,0x0DC1,0x11C0,0x0DC3,0x0DC0,0x09C1,0x0BC4,0x07C1,0x0A00,0x06CD,0x09C2,0x05C1,0x05C0,0x041A,0x0274,0x013A,0x8000,0x8000},std::vector<int>{0x007D,0x005B,0x6D80,0x54B8,0xBED0,0x0000,0x0000,0xBA80,0x5800,0x5300,0x04D6,0x0333,0x03F0,0x0227,0x0374,0x01EF,0x0334,0x01B5,0x0000,0x0000,0x0000,0x0000,0x0000,0x0000,0x0000,0x0000,0x01B4,0x0136,0x00B8,0x005C,0x8000,0x8000},std::vector<int>{0x00E3,0x00A9,0x6F60,0x4FA8,0xBCE0,0x4510,0xBEF0,0xA680,0x5680,0x52C0,0x0DFB,0x0B58,0x0D09,0x0A3C,0x0BD9,0x0973,0x0B59,0x08DA,0x08D9,0x05E9,0x07EC,0x04B0,0x06EF,0x03D2,0x05EA,0x031D,0x031C,0x0238,0x0154,0x00AA,0x8000,0x8000},std::vector<int>{0x033D,0x0231,0x7E00,0x5000,0xB400,0xB000,0x4C00,0xB000,0x6000,0x5400,0x1ED6,0x1A31,0x1D14,0x183B,0x1BC2,0x16B2,0x1A32,0x15EF,0x15EE,0x1055,0x1334,0x0F2D,0x11F6,0x0C5D,0x1056,0x0AE1,0x0AE0,0x07A2,0x0464,0x0232,0x8000,0x8000}};
 inline static std::vector<int> SIZES={0xADE0/2,0x26C0/2,0x6FE0/2,0xF6C0/2};
 int program=0,workSize=0xADE0/2;float modeGate=1;
 static const std::vector<std::vector<float>> KERNEL;
 inline static std::vector<std::vector<float>> makeKernel(){std::vector<std::vector<float>> table=std::vector<std::vector<float>>(256);for(int p=0;p<256;p++){table[p]=std::vector<float>(48);double sum=0;for(int t=0;t<48;t++){double x=t-23.5-p/256.0;double value=(std::abs(x)<1e-9?.4:std::sin(M_PI*.4*x)/(M_PI*x))*(.5-.5*std::cos(2*M_PI*t/47));table[p][t]=(float)value;sum+=value;}for(int t=0;t<48;t++)table[p][t]/=(float)sum;}return table;}
 static double seconds(float size,int preset){return (SIZES[mx(0,mn(3,preset))]/22256.0)* .13*std::log(.001)/std::log(.25+.65*mx(0,mn(1,size)));}
 float read(int offset){int i=(at+offset)%workSize;if(i<0)i+=workSize;return ram[i];}
 void write(int offset,float value){int i=(at+offset)%workSize;if(i<0)i+=workSize;ram[i]=(float)(std::floor(mx(-1,mn(32767.0f/32768,value))*32768+.5)/32768);}
 float coefficient(int k){int value=PROGRAMS[program][k];return (value>=32768?value-65536:value)/32768.0f;}
 int address(int k){return PROGRAMS[program][k]*4;}
 void tick(float l,float r){
  float iir=coefficient(2),wallScale=wall*std::abs(coefficient(7))/.5f;wallScale=mx(-.94f,mn(.94f,wallScale));l*=coefficient(30);r*=coefficient(31);
  float old=read(address(10)-1);write(address(10),old+(l+read(address(16))*wallScale-old)*iir);
  old=read(address(11)-1);write(address(11),old+(r+read(address(17))*wallScale-old)*iir);
  old=read(address(18)-1);write(address(18),old+(l+read(address(25))*wallScale-old)*iir);
  old=read(address(19)-1);write(address(19),old+(r+read(address(24))*wallScale-old)*iir);
  float a=read(address(12))*coefficient(3)+read(address(14))*coefficient(4)+read(address(20))*coefficient(5)+read(address(22))*coefficient(6);
  float b=read(address(13))*coefficient(3)+read(address(15))*coefficient(4)+read(address(21))*coefficient(5)+read(address(23))*coefficient(6);
  float apf=coefficient(8),dl=read(address(26)-address(0)),dr=read(address(27)-address(0));a-=dl*apf;b-=dr*apf;write(address(26),a);write(address(27),b);a=a*apf+dl;b=b*apf+dr;
  apf=coefficient(9);dl=read(address(28)-address(1));dr=read(address(29)-address(1));a-=dl*apf;b-=dr*apf;write(address(28),a);write(address(29),b);
  previousL=nextL;previousR=nextR;nextL=(a*apf+dl)*.65f;nextR=(b*apf+dr)*.65f;if(++at==workSize)at=0;
 }
 void process(float l,float r,float decay,float colour,int preset){
  preset=mx(0,mn(3,preset));if(preset!=program){modeGate+=(0-modeGate)*.003f;if(modeGate<.0001f){clear();program=preset;workSize=SIZES[preset];modeGate=0;}}else modeGate+=(1-modeGate)*.003f;
  if(std::abs(l)+std::abs(r)>1e-8){silent=0;asleep=false;}else if(asleep){left=right=0;return;}else silent++;
  wall+=(-(.25f+.65f*mx(0,mn(1,decay)))-wall)*.0004f;
  tone+=((.055f+.78f*mx(0,mn(1,colour)))-tone)*.0008f;
  inputL[inputAt]=l;inputR[inputAt]=r;phase+=22050;
  if(phase>=48000){phase-=48000;const auto &kernel=KERNEL[mn(255,phase*256/22050)];float il=0,ir=0;for(int t=0;t<48;t++){int i=(inputAt-t+64)&63;il+=inputL[i]*kernel[t];ir+=inputR[i]*kernel[t];}tick(il,ir);}
  inputAt=(inputAt+1)&63;float fraction=phase/48000.0f;
  lowL+=(previousL+(nextL-previousL)*fraction-lowL)*tone;lowR+=(previousR+(nextR-previousR)*fraction-lowR)*tone;
  dcL+=(lowL-dcL)*.0013f;dcR+=(lowR-dcR)*.0013f;left=lowL-dcL;right=lowR-dcR;
  // Console RAM is quantized; fade its inaudible limit-cycle residue to true silence.
  energy+=((std::abs(left)+std::abs(right))*.5f-energy)*.0002f;
  float target=silent>48000&&energy<.00006f?0:1;tailGate+=(target-tailGate)*.0008f;
  left*=tailGate*modeGate;right*=tailGate*modeGate;if(target==0&&tailGate<.00001f){clear();tailGate=0;asleep=true;}

 }
 void clear(){zero(ram,0,ram.size());zero(inputL,0,inputL.size());zero(inputR,0,inputR.size());at=inputAt=phase=silent=0;energy=0;tailGate=1;asleep=false;left=right=previousL=previousR=nextL=nextR=lowL=lowR=dcL=dcR=0;}
};


/** Variable-pitch forward/reverse crystal splices. Voices keep their settings until
 * the envelope ends; changing splice length never cuts an active voice. */
struct CrystalDelay {
 static constexpr int SIZE=65536;
 std::vector<float> historyL=std::vector<float>(SIZE),historyR=std::vector<float>(SIZE);
 std::vector<int> age=std::vector<int>(8),length=std::vector<int>(8);std::vector<double> start=std::vector<double>(8),rates=std::vector<double>(8),rightRates=std::vector<double>(8);
 std::vector<float> widths=std::vector<float>(8);int at=0,until=0,slot=0,previous=-1;uint32_t seed=13273;
 float inL=0,inR=0,softL=0,softR=0,lowL=0,lowR=0,dcL=0,dcR=0,mix=.82f,width=1,pitch=12,window=.128f;
 float left=0,right=0;
 static const std::vector<std::vector<float>> KERNEL;
 inline static std::vector<std::vector<float>> makeKernel(){std::vector<std::vector<float>> k=std::vector<std::vector<float>>(256);for(int p=0;p<256;p++){k[p]=std::vector<float>(16);double sum=0;for(int t=0;t<16;t++){double x=t-7-p/256.0;double v=(std::abs(x)<1e-9?.44:std::sin(M_PI*.44*x)/(M_PI*x))*(.5+.5*std::cos(M_PI*x/8));k[p][t]=(float)v;sum+=v;}for(int t=0;t<16;t++)k[p][t]/=(float)sum;}return k;}
 static float read(const std::vector<float>& data,double position){position=std::fmod(std::fmod(position,SIZE)+SIZE,SIZE);int i=(int)position,p=mn(255,(int)((position-i)*256));const auto &k=KERNEL[p];float y=0;int tap=(i-7+SIZE)&(SIZE-1);for(int t=0;t<16;t++){y+=data[tap]*k[t];tap=(tap+1)&(SIZE-1);}return y;}

 float random(){seed^=seed<<13;seed^=seed>>17;seed^=seed<<5;return (seed&0x7fffffff)/2147483648.0f;}
 float linear(const std::vector<float>& data,double position){position=std::fmod(std::fmod(position,SIZE)+SIZE,SIZE);int i=(int)position;float f=(float)(position-i);return data[i]+(data[(i+1)&(SIZE-1)]-data[i])*f;}
 double anchor(double rate,int count){double wanted=at-512-(rate>0?count*rate:0),best=wanted,errorBest=1e20;if(previous<0||age[previous]>=length[previous])return wanted;double energy=0;for(int j=0;j<64;j+=4){float x=linear(historyL,start[previous]+(age[previous]+j)*rates[previous]);energy+=x*x;}if(energy<1e-9)return wanted;for(int shift=-384;shift<=384;shift+=4){double error=std::abs(shift)*energy*1e-6;for(int j=0;j<64;j+=4){double reference=linear(historyL,start[previous]+(age[previous]+j)*rates[previous]),value=linear(historyL,wanted+shift+j*rate),d=reference-value;error+=d*d;}if(error<errorBest){errorBest=error;best=wanted+shift;}}return best;}
 void process(float l,float r,const MasterFx &fx);
 void clear(){zero(historyL,0,historyL.size());zero(historyR,0,historyR.size());zero(age,0,age.size());zero(length,0,length.size());zero(start,0,start.size());at=until=slot=0;previous=-1;left=right=inL=inR=softL=softR=lowL=lowR=dcL=dcR=0;}
};

struct TapeEcho {
 float left=0,right=0;double seconds=0,wowPhase=0,flutterPhase=0,lastOffset=0;float drive=.3f,wear=.25f,tone=.65f,flutter=.2f,lpL=0,lpR=0,dcL=0,dcR=0,alpha=.35f;int tick=0;bool primed=0;
 void process(const std::vector<float>& l,const std::vector<float>& r,int at,double target,float d,float w,float t,float f){
  if(!primed){seconds=target;primed=true;}drive+=(d-drive)*.001f;wear+=(w-wear)*.0002f;tone+=(t-tone)*.001f;flutter+=(f-flutter)*.001f;
  double delta=mx(-.000012,mn(.000012,(target-seconds)*.0007));seconds+=delta;
  wowPhase+=.00006937683777;flutterPhase+=.0009293878267;if(wowPhase>M_PI*2)wowPhase-=M_PI*2;if(flutterPhase>M_PI*2)flutterPhase-=M_PI*2;
  double offset=std::sin(wowPhase)*(2+238*wear)*wear+std::sin(flutterPhase)*(6*flutter);double speed=1-delta*48000+offset-lastOffset;lastOffset=offset;
  int band=mx(8,mn(32,(int)std::ceil(std::abs(speed)*16)));double pos=at-seconds*48000+offset;
  float a=fxGrainRead(l,pos,band),b=fxGrainRead(r,pos+.37*flutter,band);
  if((tick++&127)==0)alpha=(float)(1-std::exp(-2*M_PI*600*std::pow(25,tone)/48000));
  lpL+=(a-lpL)*alpha;lpR+=(b-lpR)*alpha;float gain=(float)(1-wear*.06*(.5+.5*std::sin(wowPhase)));
  float k=1+drive*7;float x=(float)(std::tanh(lpL*k)/k)*gain,y=(float)(std::tanh(lpR*k)/k)*gain;dcL+=(x-dcL)*.00039262f;dcR+=(y-dcR)*.00039262f;left=x-dcL;right=y-dcR;
 }
 void clear(){left=right=lpL=lpR=dcL=dcR=0;primed=false;}
};

struct BloomReverb {
 std::vector<int> lengths={2801,3253,3691,4253,4783,5501,6311,7489};std::vector<std::vector<float>> lines=std::vector<std::vector<float>>(8),diffuse=std::vector<std::vector<float>>(4);std::vector<int> at=std::vector<int>(8),da=std::vector<int>(4);std::vector<float> damp=std::vector<float>(8),gain=std::vector<float>(8),targetGain=std::vector<float>(8),work=std::vector<float>(8);std::vector<double> phase=std::vector<double>(8);
 std::vector<float> preL=std::vector<float>(96032),preR=std::vector<float>(96032);int preAt=0,tick=0;float left=0,right=0,alpha=.35f,alphaTarget=.35f,diff=.65f,motion=.25f;double attack=.35,outDcL=0,outDcR=0;
 BloomReverb(){std::vector<int> sizes={347,613,991,1559};for(int i=0;i<8;i++){lines[i]=std::vector<float>(lengths[i]+64);phase[i]=i*.73;}for(int i=0;i<4;i++)diffuse[i]=std::vector<float>(sizes[i]);}
 static double seconds(float size){return 1+23*size*size;}
 void process(float l,float r,float size,float tone,float rise,float diffusion,float movement){
  if((tick++&127)==0){alphaTarget=(float)(1-std::exp(-2*M_PI*400*std::pow(35,tone)/48000));for(int i=0;i<8;i++)targetGain[i]=(float)std::pow(.001,lengths[i]/(48000.0*seconds(size)));}
  alpha+=(alphaTarget-alpha)*.002f;diff+=((.25f+diffusion*.55f)-diff)*.001f;motion+=(movement-motion)*.001f;double wanted=.02+rise*1.78;attack+=mx(-.000015,mn(.000015,(wanted-attack)*.0004));
  float mid=(l+r)*.5f;for(int i=0;i<4;i++){float old=diffuse[i][da[i]],v=old-mid*diff;diffuse[i][da[i]]=mid+v*diff;da[i]=(da[i]+1)%diffuse[i].size();mid=v;}
  preL[preAt]=mid+(l-r)*.28f;preR[preAt]=mid+(r-l)*.28f;float sum=0;left=right=0;
  for(int i=0;i<8;i++){phase[i]+=.000005*(1+i*.17);if(phase[i]>M_PI*2)phase[i]-=M_PI*2;float tap=fxRead(lines[i],at[i]-lengths[i]-std::sin(phase[i])*motion*12);damp[i]+=(tap-damp[i])*alpha;work[i]=damp[i];sum+=work[i];gain[i]+=(targetGain[i]-gain[i])*.002f;left+=tap*((i&1)==0?1:-1);right+=tap*((i&2)==0?1:-1);}
  for(int i=0;i<8;i++){double fraction=(i+1)/8.0,delay=(.008+attack*fraction)*48000;float a=fxRead(preL,preAt-delay),b=fxRead(preR,preAt-delay*.973-13);float excitation=(a+b*.7f)*(float)(fraction*fraction)*.32f;lines[i][at[i]]=(work[i]-sum*.25f)*gain[i]+excitation*((i&1)==0?1:-1);at[i]=(at[i]+1)%lines[i].size();}
  preAt=(preAt+1)%preL.size();left*=.22f;right*=.22f;outDcL+=(left-outDcL)*.00065428;outDcR+=(right-outDcR)*.00065428;left=(float)(left-outDcL);right=(float)(right-outDcR);
 }
 void clear(){for(auto &line : lines)zero(line,0,line.size());for(auto &line : diffuse)zero(line,0,line.size());zero(preL,0,preL.size());zero(preR,0,preR.size());zero(damp,0,damp.size());outDcL=outDcR=0;left=right=0;}
};

struct TunedResonator {
 inline static std::vector<std::vector<int>> SCALES={std::vector<int>{0,12,19,24,28,31,36,40},std::vector<int>{0,3,7,10,12,15,19,22},std::vector<int>{0,4,7,11,12,16,19,23},std::vector<int>{0,2,4,7,9,12,14,16},std::vector<int>{0,7,12,19,24,31,36,43},std::vector<int>{0,1,2,3,4,5,6,7}};
 std::vector<std::vector<float>> l=std::vector<std::vector<float>>(8),r=std::vector<std::vector<float>>(8);std::vector<double> delayL=std::vector<double>(8),delayR=std::vector<double>(8),wantedL=std::vector<double>(8),wantedR=std::vector<double>(8);std::vector<float> lowL=std::vector<float>(8),lowR=std::vector<float>(8),feedback=std::vector<float>(8),wantedFeedback=std::vector<float>(8),excitation=std::vector<float>(8);
 TunedResonator(){for(int i=0;i<8;i++){l[i]=std::vector<float>(2048);r[i]=std::vector<float>(2048);}}
 int at=0,tick=0;float left=0,right=0,alpha=.3f,alphaTarget=.3f,spread=.7f,excite=.35f;double inputDcL=0,inputDcR=0,outDcL=0,outDcR=0;bool primed=0;
 static double seconds(float size){return .12+11.88*size*size;}
 void process(float il,float ir,float size,float tone,float root,int scale,float width,float drive,float detune){
  if((tick++&127)==0){double cutoff=600*std::pow(24,tone);alphaTarget=(float)(1-std::exp(-2*M_PI*cutoff/48000));int mode=mx(0,mn(5,scale));for(int i=0;i<8;i++){double midi=24+std::floor(root*60+.5)+SCALES[mode][i];while(midi>120)midi-=12;double hz=440*std::pow(2,(midi-69)/12);double omega=2*M_PI*hz/48000,phaseDelay=std::atan2((1-alphaTarget)*std::sin(omega),1-(1-alphaTarget)*std::cos(omega))/omega;double period=48000/hz;wantedL[i]=mx(4,period*std::pow(2,detune*25/1200)-phaseDelay);wantedR[i]=mx(4,period*std::pow(2,-detune*25/1200)-phaseDelay);wantedFeedback[i]=(float)std::pow(.001,period/(48000*seconds(size)));excitation[i]=(float)(std::sqrt(1-wantedFeedback[i]*wantedFeedback[i])*.3);if(!primed){delayL[i]=wantedL[i];delayR[i]=wantedR[i];}}primed=true;}
  alpha+=(alphaTarget-alpha)*.002f;spread+=(width-spread)*.002f;excite+=(drive-excite)*.002f;inputDcL+=(il-inputDcL)*.00065428;inputDcR+=(ir-inputDcR)*.00065428;float inL=(float)(std::tanh((il-inputDcL)*(1+excite*6))/(1+excite*3)),inR=(float)(std::tanh((ir-inputDcR)*(1+excite*6))/(1+excite*3));left=right=0;
  for(int i=0;i<8;i++){delayL[i]+=mx(-.04,mn(.04,(wantedL[i]-delayL[i])*.001));delayR[i]+=mx(-.04,mn(.04,(wantedR[i]-delayR[i])*.001));float a=fxRead(l[i],at-delayL[i]),b=fxRead(r[i],at-delayR[i]);lowL[i]+=(a-lowL[i])*alpha;lowR[i]+=(b-lowR[i])*alpha;feedback[i]+=(wantedFeedback[i]-feedback[i])*.002f;l[i][at]=(inL*.8f+inR*.2f)*excitation[i]+lowL[i]*feedback[i];r[i][at]=(inR*.8f+inL*.2f)*excitation[i]+lowR[i]*feedback[i];float pan=(i/7.0f*2-1)*spread;left+=a*(1-pan*.65f);right+=b*(1+pan*.65f);}
  at=(at+1)&2047;left=(float)std::tanh(left*.65);right=(float)std::tanh(right*.65);outDcL+=(left-outDcL)*.00019633;outDcR+=(right-outDcR)*.00019633;left=(float)(left-outDcL);right=(float)(right-outDcR);
 }
 void clear(){for(auto &a : l)zero(a,0,a.size());for(auto &a : r)zero(a,0,a.size());zero(lowL,0,lowL.size());zero(lowR,0,lowR.size());inputDcL=inputDcR=outDcL=outDcR=0;left=right=0;primed=false;}
};


// Eight-line orthogonal feedback network with input diffusion and damped, time-scaled decay.
struct HallFx {
 std::vector<std::vector<float>> lines=std::vector<std::vector<float>>(8),diffuse=std::vector<std::vector<float>>(4);std::vector<int> at=std::vector<int>(8),da=std::vector<int>(4);std::vector<double> dc=std::vector<double>(8);double outDcL=0,outDcR=0;std::vector<float> damp=std::vector<float>(8),gain=std::vector<float>(8),gainTarget=std::vector<float>(8),work=std::vector<float>(8);std::vector<float> preL= {},preR= {};int preAt=0,tick=0;float Tone=.5f;float previousTone=-1,toneAlpha=.23f,toneTarget=.23f;float previousSize=-1;
 bool room=0;
 HallFx():HallFx(false){}
 HallFx(bool room){this->room=room;preL=std::vector<float>(room?193:1201);preR=std::vector<float>(preL.size());std::vector<int> lengths=room?std::vector<int>{557,641,733,839,947,1061,1187,1327}:std::vector<int>{2503,2791,3079,3469,3907,4217,4639,5003};for(int i=0;i<8;i++)lines[i]=std::vector<float>(lengths[i]);std::vector<int> d=room?std::vector<int>{43,67,101,157}:std::vector<int>{149,241,353,547};for(int i=0;i<4;i++)diffuse[i]=std::vector<float>(d[i]);}
 static double Seconds(float size,bool room){double s=mx(0,mn(1,size));return room?.12+4.88*s*s:s<=.75?1.2+8*s:7.2*std::pow(18/7.2,(s-.75)/.25);}
 void Process(float l,float r,float size,float &left,float &right){if((tick++&255)==0&&(size!=previousSize||Tone!=previousTone)){previousSize=size;previousTone=Tone;double colour=(mx(0,mn(1,Tone))-.5)*2;toneTarget=(float)(.23*std::pow(colour<0?.2:3.5,colour<0?-colour:colour));double seconds=Seconds(size,room);for(int i=0;i<8;i++)gainTarget[i]=(float)std::pow(.001,lines[i].size()/(48000.0*seconds));}toneAlpha+=(toneTarget-toneAlpha)*.002f;float darkMix=(float)mx(0,(.23-toneAlpha)/.184);float pl=preL[preAt],pr=preR[preAt];preL[preAt]=l;preR[preAt]=r;preAt=(preAt+1)%preL.size();float input=(pl+pr)*.5f;for(int i=0;i<4;i++){float delayed=diffuse[i][da[i]],y=delayed-input*.65f;diffuse[i][da[i]]=input+y*.65f;da[i]=(da[i]+1)%diffuse[i].size();input=y;}left=right=0;for(int i=0;i<8;i++){float tap=lines[i][at[i]];damp[i]+=(tap-damp[i])*toneAlpha;dc[i]+=(damp[i]-dc[i])*.000654284;work[i]=(float)(damp[i]-dc[i]);gain[i]+=(gainTarget[i]-gain[i])*.002f;left+=(tap+(damp[i]-tap)*darkMix)*((i&1)==0?1:-1);right+=(tap+(damp[i]-tap)*darkMix)*((i&2)==0?1:-1);}for(int width=1;width<8;width*=2)for(int baseIndex=0;baseIndex<8;baseIndex+=2*width)for(int j=0;j<width;j++){float a=work[baseIndex+j],b=work[baseIndex+j+width];work[baseIndex+j]=a+b;work[baseIndex+j+width]=a-b;}float side=(pl-pr)*.2f;for(int i=0;i<8;i++){lines[i][at[i]]=work[i]*.35355339f*gain[i]+input*.35f+side*((i&1)==0?1:-1);at[i]=(at[i]+1)%lines[i].size();}left*=.18f;right*=.18f;outDcL+=(left-outDcL)*.001308141;outDcR+=(right-outDcR)*.001308141;left=(float)(left-outDcL);right=(float)(right-outDcR);}
 void Clear(){zero(dc,0,dc.size());outDcL=outDcR=0;for(auto &a : lines)zero(a,0,a.size());for(auto &a : diffuse)zero(a,0,a.size());zero(damp,0,8);zero(preL,0,preL.size());zero(preR,0,preR.size());}
};


// Eight-line orthogonal feedback network with input diffusion and damped, time-scaled decay.
struct CloudDiffusion {
 std::vector<std::vector<float>> lines=std::vector<std::vector<float>>(8),diffuse=std::vector<std::vector<float>>(4);std::vector<int> at=std::vector<int>(8),da=std::vector<int>(4);std::vector<float> damp=std::vector<float>(8),gain=std::vector<float>(8),work=std::vector<float>(8);std::vector<float> preL=std::vector<float>(1201),preR=std::vector<float>(1201);int preAt=0,tick=0;float previousSize=-1;
 CloudDiffusion(){std::vector<int> lengths={2503,2791,3079,3469,3907,4217,4639,5003};for(int i=0;i<8;i++)lines[i]=std::vector<float>(lengths[i]);std::vector<int> d={149,241,353,547};for(int i=0;i<4;i++)diffuse[i]=std::vector<float>(d[i]);}
 void Process(float l,float r,float size,float &left,float &right){if((tick++&255)==0&&size!=previousSize){previousSize=size;double seconds=1.2+mx(0,mn(1,size))*8;for(int i=0;i<8;i++)gain[i]=(float)std::pow(.001,lines[i].size()/(48000.0*seconds));}float pl=preL[preAt],pr=preR[preAt];preL[preAt]=l;preR[preAt]=r;preAt=(preAt+1)%preL.size();float input=(pl+pr)*.5f;for(int i=0;i<4;i++){float delayed=diffuse[i][da[i]],y=delayed-input*.65f;diffuse[i][da[i]]=input+y*.65f;da[i]=(da[i]+1)%diffuse[i].size();input=y;}left=right=0;for(int i=0;i<8;i++){float tap=lines[i][at[i]];damp[i]+=(tap-damp[i])*.23f;work[i]=damp[i];left+=tap*((i&1)==0?1:-1);right+=tap*((i&2)==0?1:-1);}for(int width=1;width<8;width*=2)for(int baseIndex=0;baseIndex<8;baseIndex+=2*width)for(int j=0;j<width;j++){float a=work[baseIndex+j],b=work[baseIndex+j+width];work[baseIndex+j]=a+b;work[baseIndex+j+width]=a-b;}float side=(pl-pr)*.2f;for(int i=0;i<8;i++){lines[i][at[i]]=work[i]*.35355339f*gain[i]+input*.35f+side*((i&1)==0?1:-1);at[i]=(at[i]+1)%lines[i].size();}left*=.18f;right*=.18f;}
 void Clear(){for(auto &a : lines)zero(a,0,a.size());for(auto &a : diffuse)zero(a,0,a.size());zero(damp,0,8);zero(preL,0,preL.size());zero(preR,0,preR.size());}
};


struct MasterFilter {
 double smooth=0,lp1L=0,lp1R=0,lp2L=0,lp2R=0,hp1L=0,hp1R=0,hp2L=0,hp2R=0,lowAlpha=1,highAlpha=0,lowMix=0,highMix=0,targetLow=1,targetHigh=0;int tick=0;
 void Process(float l,float r,float position,float &left,float &right){
 if(position==0&&smooth==0&&lowMix==0&&highMix==0){lp1L=lp2L=hp1L=l;lp1R=lp2R=hp1R=r;hp2L=hp2R=0;left=l;right=r;return;}
 smooth+=(mx(-1,mn(1,position))-smooth)*.0025;if(std::abs(smooth)<1e-7)smooth=0;
 if((tick++&31)==0){double low=mx(0,-smooth),high=mx(0,smooth);targetLow=1-std::exp(-2*M_PI*20000*std::pow(.0015,low)/48000);targetHigh=1-std::exp(-2*M_PI*20*std::pow(600,high)/48000);}
 // Coefficients and dry/filter crossfades evolve every sample, including the
 // center crossing. The cached cutoff calculation never steps the signal path.
 lowAlpha+=(targetLow-lowAlpha)*.003;highAlpha+=(targetHigh-highAlpha)*.003;
 double lowGoal=mn(1,mx(0,-smooth)/.04),highGoal=mn(1,mx(0,smooth)/.04);
 lowMix+=(lowGoal-lowMix)*.003;highMix+=(highGoal-highMix)*.003;
 if(lowMix<1e-12)lowMix=0;if(highMix<1e-12)highMix=0;

 lp1L+=lowAlpha*(l-lp1L);lp1R+=lowAlpha*(r-lp1R);lp2L+=lowAlpha*(lp1L-lp2L);lp2R+=lowAlpha*(lp1R-lp2R);
 hp1L+=highAlpha*(l-hp1L);hp1R+=highAlpha*(r-hp1R);double hl=l-hp1L,hr=r-hp1R;hp2L+=highAlpha*(hl-hp2L);hp2R+=highAlpha*(hr-hp2R);
 left=(float)(l+(lp2L-l)*lowMix+(hl-hp2L-l)*highMix);right=(float)(r+(lp2R-r)*lowMix+(hr-hp2R-r)*highMix);
 }
 void Clear(){smooth=lp1L=lp1R=lp2L=lp2R=hp1L=hp1R=hp2L=hp2R=lowMix=highMix=0;tick=0;lowAlpha=targetLow=1;highAlpha=targetHigh=0;}

};
// Floating-point adaptation of model27 POTS by durchgemacht and Claude (MIT).
// Uses the source's 12 kHz Hilbert/receiver/half-band and 8-bit mu-law tables.
// See POTS.LICENSE.txt; this is not a bit-exact ColdFire EMAC emulation.


struct PotsDelay {
 inline static std::vector<double> CODEC_T=std::vector<double>{8.65552574396133e-05,0.000265438109636307,0.000452304258942604,0.000647509470582008,0.000851428136229515,0.00106444768607616,0.00128697417676449,0.00151943042874336,0.0017622634768486,0.00201593339443207,0.00228092446923256,0.00255774147808552,0.00284691341221333,0.00314899161458015,0.00346455164253712,0.00379419513046741,0.00413854978978634,0.00449827313423157,0.00487405061721802,0.00526659935712814,0.00567666813731194,0.00610503740608692,0.00655252672731876,0.00701998546719551,0.00750830769538879,0.00801842473447323,0.00855130702257156,0.00910797156393528,0.00968948192894459,0.010296942666173,0.0109315160661936,0.0115944109857082,0.0122868902981281,0.0130102746188641,0.0137659423053265,0.014555336907506,0.0153799634426832,0.016241392120719,0.0171412657946348,0.0180813018232584,0.0190632902085781,0.0200891066342592,0.0211607050150633,0.022280128672719,0.0234495121985674,0.0246710851788521,0.0259471759200096,0.0272802207618952,0.0286727584898472,0.0301274452358484,0.0316470544785261,0.0332344844937325,0.0348927602171898,0.0366250462830067,0.0384346451610327,0.040325004607439,0.0422997325658798,0.0443625915795565,0.0465175174176693,0.0487686172127724,0.0511201824992895,0.0535766985267401,0.0561428498476744,0.0588235296308994,0.0616238471120596,0.0645491424947977,0.0676049944013357,0.0707972291857004,0.0741319339722395,0.0776154678314924,0.0812544692307711,0.0850558821111917,0.0890269502997398,0.0931752491742373,0.0975086856633425,0.102035524323583,0.106764396652579,0.111704317852855,0.116864707320929,0.122255407273769,0.12788669206202,0.133769303560257,0.139914456754923,0.146333865821362,0.153039775788784,0.160044969990849,0.167362807318568,0.175007238984108,0.182992842048407,0.191334843635559,0.20004915073514,0.209152376279235,0.21866187825799,0.228595791384578,0.238973056897521,0.24981345795095,0.261137668043375,0.272967277094722,0.285324843600392,0.298233930021524,0.311719147488475,0.325806211680174,0.340521983802319,0.355894520878792,0.371953135356307,0.388728445395827,0.406252440065145,0.424558531492949,0.443681623786688,0.46365818195045,0.484526295214891,0.50632575340569,0.529098123311996,0.552886825054884,0.577737217769027,0.603696683421731,0.630814723670483,0.659143043681979,0.688735658302903,0.71964899264276,0.751941991969943,0.785676227882504,0.820916026830673,0.857728580012918,0.896184077486396,0.936355847865343,0.978320486843586},CODEC_L=std::vector<double>{0,0.000175019726157188,0.000357851386070251,0.000548841431736946,0.000748356804251671,0.00095677562057972,0.00117449648678303,0.00140193291008472,0.00163952261209488,0.00188771449029446,0.00214698165655136,0.00241782143712044,0.00270074978470802,0.00299630500376225,0.00330504961311817,0.00362757407128811,0.0039644930511713,0.00431644730269909,0.00468411110341549,0.00506818294525146,0.00546939671039581,0.00588851608335972,0.0063263401389122,0.00678370520472527,0.0072614811360836,0.00776058249175549,0.00828195735812187,0.00882660038769245,0.00939555279910564,0.00998989678919315,0.0106107667088509,0.0112593453377485,0.0119368713349104,0.0126446336507797,0.0133839845657349,0.0141563322395086,0.0149631500244141,0.0158059764653444,0.0166864171624184,0.0176061540842056,0.0185669362545013,0.0195706002414227,0.0206190571188927,0.0217143073678017,0.0228584371507168,0.0240536313503981,0.0253021661192179,0.0266064237803221,0.0279688891023397,0.0293921623378992,0.0308789554983377,0.0324321053922176,0.034054571762681,0.0357494503259659,0.0375199690461159,0.0393695086240768,0.041301591321826,0.0433199033141136,0.0454282928258181,0.0476307813078165,0.0499315652996302,0.0523350350558758,0.0548457708209753,0.0574685595929623,0.0602084044367075,0.0630705300718546,0.0660603903234005,0.0691836904734373,0.0724463816732168,0.0758546888828278,0.0794151090085506,0.0831344295293093,0.0870197433978319,0.0910784602165222,0.0953183174133301,0.0997473988682032,0.104374151676893,0.109207397326827,0.114256348460913,0.119530636817217,0.125040316954255,0.130795892328024,0.136808341369033,0.14308912679553,0.149650223553181,0.156504141166806,0.163663949817419,0.171143302693963,0.178956458345056,0.187118316069245,0.195644438266754,0.204551080241799,0.213855227455497,0.223574619740248,0.233727788552642,0.24433409422636,0.255413759499788,0.266987910494208,0.279078617691994,0.291708933189511,0.304902940988541,0.318685797974467,0.333083784207702,0.348124355077744,0.363836186006665,0.380249235779047,0.397394802421331,0.415305577218533,0.434015709906816,0.453560877591372,0.473978348076344,0.495307050645351,0.517587654292583,0.540862644091249,0.565176395699382,0.590575274080038,0.617107704281807,0.644824277609587,0.673777844756842,0.70402361266315,0.735619248822331,0.768625000491738,0.803103800863028,0.839121393859386,0.876746453344822,0.916050720959902,0.957109140232205,1},HA=std::vector<double>{0.6995823597535491,0.9512177063152194,0.27890288876369596},HB=std::vector<double>{0.5056772083044052,0.8436019802466035,0.08058860525488853};
 inline static std::vector<std::vector<double>> RX=std::vector<std::vector<double>>{std::vector<double>{0.8487318437546492,-1.6974636875092983,0.8487318437546492,1.683131598867476,-0.7117957770824432},std::vector<double>{0.9269811622798443,-1.8539623254910111,0.9269811622798443,1.8383088810369372,-0.869615769945085},std::vector<double>{0.2598915323615074,0.5197830647230148,0.2598915323615074,0.0,-0.03956612944602966},std::vector<double>{0.3616156727075577,0.7232313454151154,0.3616156727075577,0.0,-0.4464626908302307},std::vector<double>{0.6013063071295619,-0.5671410672366619,0.20075228158384562,1.1311024324968457,-0.5996204009279609}};
 std::vector<double> line=std::vector<double>(262144),down=std::vector<double>(4),output=std::vector<double>(4),dec=std::vector<double>(4),odd=std::vector<double>(7),even=std::vector<double>(3),up=std::vector<double>(7),interp=std::vector<double>(3);
 std::vector<std::vector<double>> a=MakeHistory(4),b=MakeHistory(4),receiver=MakeHistory(7);
 int at=0,written=0,phase=0,block=0,fadeLeft=0,scatterLeft=0,gapWait=2250,gapOn=0;uint32_t rng=7;
 double delay=0,limiter=0,inputGain=1,env=0,gc=1,gw=1,fade=1,gcStep=0,gwStep=0,fadeStep=0,scatterStep=0,fadeW=0,fadeTarget=0,scatterW=0,scatterTarget=0,scatter=21,aPrev=0,pc=.9999,ps=0,drift1=0,drift2=0,cs=1,sn=0,txlp=0,txhp=0;
 inline static std::vector<std::vector<double>> MakeHistory(int n){auto a=std::vector<std::vector<double>>(n);for(int i=0;i<n;i++)a[i]=std::vector<double>(2);return a;}
 static void Fill(std::vector<double> &a,int unused){zero(a,0,a.size());}
 static double clamp(double x,double lo,double hi){return mx(lo,mn(hi,x));}
 double random(){rng^=rng<<13;rng^=(int)((uint32_t)rng>>17);rng^=rng<<5;return (rng&0x7fffffff)/2147483648.0;}
 int span(int lo,int hi){return lo+(int)(random()*(hi-lo));}
 double read(double back){if(back>written)return 0;double pos=std::fmod(at-back+line.size(),line.size());int i=(int)pos;return line[i]+(line[(i+1)%line.size()]-line[i])*(pos-i);}
 static double chain(std::vector<std::vector<double>> &history,const std::vector<double> &coefficients,double input){double x2=history[0][1];history[0][1]=history[0][0];history[0][0]=input;for(int k=0;k<3;k++){double y1=history[k+1][0],y2=history[k+1][1],y=coefficients[k]*(input+y2)-x2;history[k+1][1]=y1;history[k+1][0]=y;input=y;x2=y2;}return input;}
 double receive(int offset,int first,int count,double input){double x1=receiver[offset][0],x2=receiver[offset][1];receiver[offset][1]=x1;receiver[offset][0]=input;for(int k=0;k<count;k++){double y1=receiver[offset+k+1][0],y2=receiver[offset+k+1][1];const std::vector<double> &c=RX[first+k];double y=input*c[0]+x1*c[1]+x2*c[2]+y1*c[3]+y2*c[4];receiver[offset+k+1][1]=y1;receiver[offset+k+1][0]=y;input=y;x1=y1;x2=y2;}return input;}
 static double codec(double x){double value=std::abs(x);int lo=0,hi=127;while(lo<hi){int middle=(lo+hi)/2;if(value>=CODEC_T[middle])lo=middle+1;else hi=middle;}return x<0?-CODEC_L[lo]:CODEC_L[lo];}
 void controls(){double peak=0;for(int i=0;i<8;i++)peak=mx(peak,std::abs(read(mx(1,delay-i))));env+=(peak-env)*(peak>env?.5:.0017);gcStep=((env>.25?std::pow(.25/env,2.0/3):1)-gc)/8;gwStep=(clamp(std::sqrt(.15/mx(.000001,env)),.6,2.5)*1.5-gw)/8;
 if(--fadeLeft<=0){fadeTarget=random()*2-1;fadeLeft=span(45,225);}fadeW+=(fadeTarget-fadeW)*.0263;double target=std::pow(2,fadeW);if(gapOn>0){gapOn--;target*=.125;}else if(--gapWait<=0){gapOn=span(12,38);gapWait=span(2250,7500);target*=.125;}fadeStep=(target-fade)/8;
 if(--scatterLeft<=0){scatterTarget=random()*2-1;scatterLeft=span(750,3000);}scatterW+=(scatterTarget-scatterW)*.001332;scatterStep=(6+(scatterW+1)*15-scatter)/8;
 drift1+=392234/4294967296.0*2*M_PI;drift2+=987349/4294967296.0*2*M_PI;double theta=2*M_PI*2/12000*(1+.4*(.7*std::sin(drift1)+.3*std::sin(drift2)));cs=std::cos(theta);sn=std::sin(theta);double norm=.9999/std::sqrt(pc*pc+ps*ps);pc*=norm;ps*=norm;
 }
 double frame(double input,double seconds,float feedback){double target=clamp(seconds*12000,8,line.size()-64);if(delay==0)delay=target;delay+=(target-delay)/2048;if((block++&7)==0)controls();double x=read(delay)*.943879+read(delay+scatter)*.330358;scatter+=scatterStep;double va=chain(a,HA,x*.5),vb=chain(b,HB,x*.5),y=2*(aPrev*pc+vb*ps);aPrev=va;double next=pc*cs-ps*sn;ps=ps*cs+pc*sn;pc=next;
 y=receive(0,0,2,y*fade);double gate=clamp((env-.0025)/.0075,0,1);y+=(codec(y)-y)*gate;y=receive(3,2,3,y);double wet=y*gw;gc+=gcStep;gw+=gwStep;fade+=fadeStep;double f=clamp(feedback/.85,0,1);double sum=input+y*gc*(1.5*f-.5*f*f*f)*1.195;
 double u=clamp(clamp(sum,-.583333,.583333)*3+.12,-1.5,1.5);sum=(u-4*u*u*u/27-(.12-4*.12*.12*.12/27))/3;txlp+=(sum-txlp)*.876855;txhp+=(txlp-txhp)*.099423;line[at]=clamp(txlp-txhp,-2,2);at=(at+1)%line.size();written=mn(line.size(),written+1);return clamp(wet*1.84467,-.75,.75)*2.1684;
 }
 float process(float input,double seconds,float feedback){limiter=mx(std::abs(input),limiter*.99989584);inputGain+=(mn(1,.5/mx(.000001,limiter))-inputGain)/32;double limited=input*inputGain;float value=(float)output[phase];down[phase++]=limited;if(phase<4)return value;phase=0;
 double a0=-down[1]/32+9*dec[0]/32+dec[1]/2+9*dec[2]/32-dec[3]/32;dec[3]=dec[2];dec[2]=dec[0];dec[1]=down[0];dec[0]=down[1];
 double a1=-down[3]/32+9*dec[0]/32+dec[1]/2+9*dec[2]/32-dec[3]/32;dec[3]=dec[2];dec[2]=dec[0];dec[1]=down[2];dec[0]=down[3];
 double c1=657467934/2147483648.0,c3=-159656152/2147483648.0,c5=46504023/2147483648.0,c7=-6948224/2147483648.0;
 double x=even[2]*.5+(odd[2]+odd[3])*c1+(odd[1]+odd[4])*c3+(odd[0]+odd[5])*c5+(a1+odd[6])*c7;for(int k=6;k>0;k--)odd[k]=odd[k-1];odd[0]=a1;even[2]=even[1];even[1]=even[0];even[0]=a0;
 double y=frame(x,seconds,feedback),v0=up[3],v1=2*((up[3]+up[2])*c1+(up[4]+up[1])*c3+(up[5]+up[0])*c5+(up[6]+y)*c7);for(int k=6;k>0;k--)up[k]=up[k-1];up[0]=y;
 output[0]=interp[1];output[1]=(-interp[0]+9*interp[1]+9*interp[2]-v0)/16;interp[0]=interp[1];interp[1]=interp[2];interp[2]=v0;output[2]=interp[1];output[3]=(-interp[0]+9*interp[1]+9*interp[2]-v1)/16;interp[0]=interp[1];interp[1]=interp[2];interp[2]=v1;return value;
 }
 void clear(){Fill(line,0);Fill(down,0);Fill(output,0);Fill(dec,0);Fill(odd,0);Fill(even,0);Fill(up,0);Fill(interp,0);for(int i=0;i<(int)a.size();i++)Fill(a[i],0);for(int i=0;i<(int)b.size();i++)Fill(b[i],0);for(int i=0;i<(int)receiver.size();i++)Fill(receiver[i],0);at=written=phase=block=fadeLeft=scatterLeft=gapOn=0;gapWait=2250;delay=limiter=env=fadeW=fadeTarget=scatterW=scatterTarget=aPrev=ps=drift1=drift2=sn=txlp=txhp=0;gc=gw=fade=cs=inputGain=1;gcStep=gwStep=fadeStep=scatterStep=0;scatter=21;pc=.9999;}
};


// Original granular cloud/delay: bounded overlap, stereo scatter, diffused feedback.
struct CloudsFx {
 std::vector<float> left=std::vector<float>(384000),right=std::vector<float>(384000);
 CloudDiffusion diffusion=CloudDiffusion();
 struct Voice {int Age=0,Length=0,Band=0;double Position=0,Rate=0;float L=1,R=1,Texture=0;};
 std::vector<Voice> voices=std::vector<Voice>(32);int head=0,untilGrain=0;uint32_t seed=19830917;
 bool wasFrozen=false;int releaseAt=2400;float releaseL=0,releaseR=0;
 float diffusePrevL=0,diffusePrevR=0,diffuseHpL=0,diffuseHpR=0;
 double windowFrames=12000;float feedback=0,colourL=0,colourR=0,lofiL=0,lofiR=0,cloudySmooth=0;bool cloudyInitialized=false;
 CloudsFx(){for(int i=0;i<voices.size();i++)voices[i]=Voice();}
 float Random(){seed^=seed<<13;seed^=seed>>17;seed^=seed<<5;return (seed&0x7fffffff)/2147483648.0f;}
 static float Clamp(float x,float min,float max){return mx(min,mn(max,x));}
 static float Bound(float x){return x/(1+std::abs(x)*.35f);}
 void Process(float l,float r,const MasterFx &fx,float &wetL,float &wetR);
 void CopyFrozenTo(CloudsFx &target)const{target.left=left;target.right=right;target.cloudySmooth=cloudySmooth;target.cloudyInitialized=cloudyInitialized;target.wasFrozen=true;target.head=head;target.windowFrames=windowFrames;target.seed=seed;}
 void Clear(){diffusePrevL=diffusePrevR=diffuseHpL=diffuseHpR=0;cloudyInitialized=false;cloudySmooth=0;wasFrozen=false;releaseAt=2400;zero(left,0,left.size());zero(right,0,right.size());diffusion.Clear();for(auto &v : voices)v.Age=v.Length;head=untilGrain=0;windowFrames=12000;feedback=colourL=colourR=lofiL=lofiR=0;seed=19830917;}
};


struct MasterFx {
 int ResonScale=1;float BloomAttack=.1854f,BloomDiffusion=.75f,BloomMotion=.3f,TapeDrive=.3f,TapeWear=.25f,TapeTone=.65f,TapeFlutter=.2f,ResonRoot=.4f,ResonSpread=.7f,ResonExcite=.35f,ResonDetune=.2f;
 int PsxPreset=0;float CrystalPitch=12.0f,CrystalWindow=0.128f,CrystalReverse=1.0f,CrystalMix=0.82f,CrystalWidth=1.0f,GrainJitter=0.0f,GrainDetune=0.0f,GrainTone=1.0f,GrainShape=0.5f;
 TapeEcho tape=TapeEcho();BloomReverb bloom=BloomReverb();TunedResonator resonator=TunedResonator();float tapeBlend=0,bloomBlend=0,resonBlend=0;bool tapeActive=0,bloomActive=0,resonActive=0;
 int ReverbMode=0,DelayMode=0;float roomBlend=0,pingBlend=0,potsBlend=0,psxBlend=0,crystalBlend=0;bool potsActive=0,roomActive=0,psxActive=0,crystalActive=0;PsxReverb psx=PsxReverb();CrystalDelay crystal=CrystalDelay();HallFx room=HallFx(true);PotsDelay pots=PotsDelay();
 int Routing=1;
 float GrainMix=.5f;float mixSmooth=.5f,resetGate=1;bool resetRequested=false;int resetPhase=0;
 float HallTone=.5f;float Filter=0;MasterFilter masterFilter=MasterFilter();void FilterOutput(float l,float r,float &left,float &right){masterFilter.Process(l,r,Filter,left,right);}
 float Reverb=0,Size=.5f,Delay=0,Time=.375f,Feedback=.35f,Grain=0,GrainSize=.09f,GrainPitch=0,Spray=.3f;
 int GrainMode=0;float CloudFeedback=.45f,Cloudy=.65f,CloudWindow=.25f,Texture=.65f,Spread=.75f;bool CloudLoFi=false;CloudsFx cloud=CloudsFx();float cloudBlend=0;
 HallFx hall=HallFx();bool DelaySync=true,Freeze=false,GrainReverse=false;int Division=2,Feel=1;float Tempo=120,Density=4,Position=.15f;
 std::vector<float> delayL=std::vector<float>(960000),delayR=std::vector<float>(960000),historyL=std::vector<float>(384000),historyR=std::vector<float>(384000);int delayAt=0,historyAt=0,untilGrain=0;uint32_t random=1234567;float rs=0,ds=0,gs=0,feedbackSmooth=.35f;double time=.375;
 struct Voice {int Age=0,Length=0,Band=0;double Position=0,Rate=0;};std::vector<Voice> voices=std::vector<Voice>(24);
 MasterFx(){for(int i=0;i<voices.size();i++)voices[i]=Voice();}


 float grainShapeSmooth=.5f;float grainToneL=0,grainToneR=0,grainToneAlpha=1;
 float Random(){random^=random<<13;random^=random>>17;random^=random<<5;return (random&0x7fffffff)/2147483648.0f;}
 static float Read(const std::vector<float> &data,double position){position=std::fmod(std::fmod(position,data.size())+data.size(),data.size());int i=(int)position,j=(i+1)%data.size();double f=position-i;return (float)(data[i]*(1-f)+data[j]*f);}
 int SerialOrder=0;int activeRoute=1,activeOrder=0;float routeGate=1;std::vector<float> effectWetL=std::vector<float>(3),effectWetR=std::vector<float>(3);
 void SmoothRoute(){int route=mx(0,mn(2,Routing)),order=mx(0,mn(5,SerialOrder));if(route!=activeRoute||order!=activeOrder){routeGate+=(0-routeGate)*.004f;if(routeGate<.0001f){activeRoute=route;activeOrder=order;routeGate=0;}}else{routeGate+=(1-routeGate)*.004f;if(routeGate>.9999f)routeGate=1;}}
 std::shared_ptr<PluginRack>Plugins;PluginRack*renderedRack=nullptr;int pluginSwitch=0;bool pluginFirst=false;float pluginLastL=0,pluginLastR=0,pluginCorrectionL=0,pluginCorrectionR=0;
 void Process(float l,float r,float&wl,float&wr){if(renderedRack!=Plugins.get()){renderedRack=Plugins.get();pluginSwitch=960;pluginFirst=true;}if(Plugins)pluginStep(*Plugins,*this,l,r,wl,wr);else ProcessBuiltin(l,r,wl,wr);if(pluginSwitch>0){if(pluginFirst){pluginCorrectionL=pluginLastL-l-wl;pluginCorrectionR=pluginLastR-r-wr;pluginFirst=false;}float gain=pluginSwitch/960.f;gain*=gain;wl+=pluginCorrectionL*gain;wr+=pluginCorrectionR*gain;pluginSwitch--;}pluginLastL=l+wl;pluginLastR=r+wr;}
 void AdvancePlugin(){ResetRamp();SmoothRoute();grainShapeSmooth+=(GrainShape-grainShapeSmooth)*.001f;rs+=(Reverb-rs)*.003f;ds+=(Delay-ds)*.003f;gs+=(Grain-gs)*.003f;if(Grain==0&&gs<.00001f)gs=0;time+=(DelaySeconds()-time)*.0005;}
 void ProcessBuiltin(float l,float r,float &wetL,float &wetR){ResetRamp();SmoothRoute();grainShapeSmooth+=(GrainShape-grainShapeSmooth)*.001f;rs+=(Reverb-rs)*.003f;ds+=(Delay-ds)*.003f;gs+=(Grain-gs)*.003f;if(Grain==0&&gs<.00001f)gs=0;time+=(DelaySeconds()-time)*.0005;
 if(activeRoute==1){float stageL=l,stageR=r;auto order=FxOrder::Items(activeOrder);for(int i=0;i<3;i++){int id=order[i];Node(id,stageL,stageR);stageL+=effectWetL[id];stageR+=effectWetR[id];}}
 else if(activeRoute==2){Node(2,l,r);float stageL=l+effectWetL[2],stageR=r+effectWetR[2];Node(1,stageL,stageR);Node(0,stageL,stageR);}else{Node(2,l,r);Node(1,l,r);Node(0,l,r);}
 wetL=(effectWetL[0]+effectWetL[1]+effectWetL[2])*resetGate*routeGate;wetR=(effectWetR[0]+effectWetR[1]+effectWetR[2])*resetGate*routeGate;}
 void Node(int kind,float l,float r){if(kind==2)GrainNode(l,r);else if(kind==1)DelayNode(l,r);else ReverbNode(l,r);}
 // Splice resumed input to the frozen tail, not the stale sample at the write head.
 bool wasFrozen=false;int releaseAt=2400;float releaseL=0,releaseR=0;
 void GrainNode(float l,float r){if(Freeze)wasFrozen=true;else{if(wasFrozen){wasFrozen=false;releaseAt=0;int tail=(historyAt+historyL.size()-1)%historyL.size();releaseL=historyL[tail];releaseR=historyR[tail];}float blend=releaseAt<2400?(float)(.5-.5*std::cos(M_PI*releaseAt++/2400.0)):1;historyL[historyAt]=blend==1?l:releaseL+(l-releaseL)*blend;historyR[historyAt]=blend==1?r:releaseR+(r-releaseR)*blend;}if(--untilGrain<=0&&gs>.00001f){int length=(int)(mx(.002f,mn(1.0f,GrainSize))*48000);untilGrain=mx(1,(int)(length/mx(1,mn(12,Density))));if(GrainJitter>0)untilGrain=(int)mx(1,untilGrain*(1+(Random()*2-1)*.9f*GrainJitter));for(auto &v : voices)if(v.Age>=v.Length){v.Age=0;v.Length=length;v.Rate=std::pow(2,mx(-12,mn(12,GrainPitch))/12.0);if(GrainDetune>0)v.Rate*=std::pow(2,(Random()*2-1)*GrainDetune/1200.0);v.Band=mx(8,mn(32,(int)std::ceil(v.Rate*16)));v.Position=historyAt-length*mx(1,v.Rate)-64-mx(0,mn(1.5f,Position))*48000-Random()*mx(0,mn(4,Spray))*24000;if(GrainReverse){v.Position+=length*v.Rate;v.Rate=-v.Rate;}break;}}
 float gl=0,gr=0,weight=0;for(auto &v : voices)if(v.Age<v.Length){float w=GrainWindow[(int)((int64_t)v.Age*2047/v.Length)];w=grainShape(w,grainShapeSmooth);gl+=GrainRead(historyL,v.Position,v.Band)*w;gr+=GrainRead(historyR,v.Position,v.Band)*w;weight+=w;v.Age++;v.Position+=v.Rate;}if(!Freeze)historyAt=(historyAt+1)%historyL.size();float norm=1/mx(1,weight);float cl=0,cr=0;cloudBlend+=((GrainMode==0?0:1)-cloudBlend)*.003f;if(GrainMode!=0||cloudBlend>.00001f)cloud.Process(l,r,*this,cl,cr);gl=gl*norm*(1-cloudBlend)+cl*cloudBlend;gr=gr*norm*(1-cloudBlend)+cr*cloudBlend;float targetTone=GrainTone>=.99999f?1:(float)(1-std::exp(-2*M_PI*40*std::pow(500,GrainTone)/48000));grainToneAlpha+=(targetTone-grainToneAlpha)*.002f;grainToneL+=(gl-grainToneL)*grainToneAlpha;grainToneR+=(gr-grainToneR)*grainToneAlpha;gl=grainToneL;gr=grainToneR;mixSmooth+=(mx(0,mn(1,GrainMix))-mixSmooth)*.003f;if(std::abs(GrainMix-mixSmooth)<.00005f)mixSmooth=mx(0,mn(1,GrainMix));float amount=gs<.00005f?0:gs>.99995f?1:gs;float dry=1+(mn(1,2*(1-mixSmooth))-1)*amount,wet=mn(1,2*mixSmooth);effectWetL[2]=gl*gs*wet+l*(dry-1);effectWetR[2]=gr*gs*wet+r*(dry-1);}
 void DelayNode(float l,float r){ float dl=Read(delayL,delayAt-time*48000),dr=Read(delayR,delayAt-time*48000),fb=feedbackSmooth;feedbackSmooth+=(mx(0,mn(.85f,Feedback))-feedbackSmooth)*.003f;pingBlend+=((DelayMode==1?1:0)-pingBlend)*.003f;potsBlend+=((DelayMode==2?1:0)-potsBlend)*.003f;crystalBlend+=((DelayMode==3?1:0)-crystalBlend)*.003f;tapeBlend+=((DelayMode==4?1:0)-tapeBlend)*.003f;if(DelayMode==4||tapeBlend>.00001f){tape.process(delayL,delayR,delayAt,DelaySeconds(),TapeDrive,TapeWear,TapeTone,TapeFlutter);tapeActive=true;}else if(tapeActive){tape.clear();tapeActive=false;}dl+=(tape.left-dl)*tapeBlend;dr+=(tape.right-dr)*tapeBlend;float cl=dl,cr=dr;if(DelayMode==3||crystalBlend>.00001f){crystal.process(dl,dr,*this);cl=crystal.left;cr=crystal.right;crystalActive=true;}else if(crystalActive){crystal.clear();crystalActive=false;}float feedL=dl+(cl-dl)*crystalBlend,feedR=dr+(cr-dr)*crystalBlend;float mono=(l+r)*.5f;delayL[delayAt]=(l+(mono-l)*pingBlend)*ds+(feedL+(feedR-feedL)*pingBlend)*fb*(1-.12f*crystalBlend);delayR[delayAt]=r*(1-pingBlend)*ds+(feedR+(feedL-feedR)*pingBlend)*fb*(1-.12f*crystalBlend);delayAt=(delayAt+1)%delayL.size();if(DelayMode==2||potsBlend>.00001f){float pot=pots.process((l+r)*.5f*ds,DelaySeconds(),fb);dl+=(pot-dl)*potsBlend;dr+=(pot-dr)*potsBlend;potsActive=true;}else if(potsActive){pots.clear();potsActive=false;}
effectWetL[1]=(dl+(cl-dl)*crystalBlend)*.5f;effectWetR[1]=(dr+(cr-dr)*crystalBlend)*.5f;}
 void ReverbNode(float l,float r){ float reL=0,reR=0,rl=0,rr=0;roomBlend+=((ReverbMode==1?1:0)-roomBlend)*.003f;hall.Tone=room.Tone=HallTone;float hl=l*rs,hr=r*rs;hall.Process(hl,hr,Size,reL,reR);if(ReverbMode==1||roomBlend>.00001f){room.Process(hl,hr,Size,rl,rr);roomActive=true;}else if(roomActive){room.Clear();roomActive=false;}reL+=(rl-reL)*roomBlend;reR+=(rr-reR)*roomBlend;psxBlend+=((ReverbMode==2?1:0)-psxBlend)*.003f;if(ReverbMode==2||psxBlend>.00001f){psx.process(hl,hr,Size,HallTone,PsxPreset);psxActive=true;}else if(psxActive){psx.clear();psxActive=false;}reL+=(psx.left-reL)*psxBlend;reR+=(psx.right-reR)*psxBlend;bloomBlend+=((ReverbMode==3?1:0)-bloomBlend)*.003f;if(ReverbMode==3||bloomBlend>.00001f){bloom.process(hl,hr,Size,HallTone,BloomAttack,BloomDiffusion,BloomMotion);bloomActive=true;}else if(bloomActive){bloom.clear();bloomActive=false;}reL+=(bloom.left-reL)*bloomBlend;reR+=(bloom.right-reR)*bloomBlend;resonBlend+=((ReverbMode==4?1:0)-resonBlend)*.003f;if(ReverbMode==4||resonBlend>.00001f){resonator.process(hl,hr,Size,HallTone,ResonRoot,ResonScale,ResonSpread,ResonExcite,ResonDetune);resonActive=true;}else if(resonActive){resonator.clear();resonActive=false;}reL+=(resonator.left-reL)*resonBlend;reR+=(resonator.right-reR)*resonBlend;effectWetL[0]=reL;effectWetR[0]=reR;}
 void SnapRouting(){activeRoute=mx(0,mn(2,Routing));activeOrder=mx(0,mn(5,SerialOrder));routeGate=1;}
 void ResetDefaults(){AtmosFx::reset(*this);PsxPreset=0;CrystalPitch=12.0f;CrystalWindow=0.128f;CrystalReverse=1.0f;CrystalMix=0.82f;CrystalWidth=1.0f;GrainJitter=0.0f;GrainDetune=0.0f;GrainTone=1.0f;GrainShape=0.5f;ReverbMode=DelayMode=0;Routing=1;SerialOrder=0;Reverb=Delay=Grain=Filter=GrainPitch=0;Size=HallTone=GrainMix=.5f;Time=.375f;Feedback=.35f;GrainSize=.09f;Spray=.3f;GrainMode=0;CloudFeedback=.45f;Cloudy=Texture=.65f;CloudWindow=.25f;Spread=.75f;CloudLoFi=Freeze=GrainReverse=false;DelaySync=true;Division=2;Feel=1;Density=4;Position=.15f;resetRequested=true;}
 void ResetRamp(){if(resetRequested){resetRequested=false;resetPhase=1;}if(resetPhase==1){resetGate+=(0-resetGate)*.003f;if(resetGate<.0001f){Clear();resetPhase=2;}}else if(resetPhase==2){resetGate+=(1-resetGate)*.003f;if(resetGate>.9999f){resetGate=1;resetPhase=0;}}}
 void Clear(){tape.clear();bloom.clear();resonator.clear();tapeBlend=bloomBlend=resonBlend=0;tapeActive=bloomActive=resonActive=false;grainToneL=grainToneR=0;grainToneAlpha=1;wasFrozen=false;releaseAt=2400;masterFilter.Clear();cloud.Clear();cloudBlend=0;hall.Clear();room.Clear();pots.clear();psx.clear();crystal.clear();psxBlend=crystalBlend=0;psxActive=crystalActive=false;potsActive=roomActive=false;zero(delayL,0,delayL.size());zero(delayR,0,delayR.size());zero(historyL,0,historyL.size());zero(historyR,0,historyR.size());for(auto &v : voices)v.Age=v.Length;}


 void CycleType(int tab){if(tab==0)ReverbMode=(ReverbMode+1)%5;else if(tab==1)DelayMode=(DelayMode+1)%5;else GrainMode=(GrainMode+1)%3;}
 double DelaySeconds() {return DelaySync?60.0/mx(20,mn(300,Tempo))*BeatValues[mx(0,mn(5,Division))]*(Feel==1?1.5:Feel==2?2.0/3:1):mx(.04,mn(1.5,Time));}

 inline static std::vector<double> BeatValues={.125,.25,.5,1,2,4};
 static const std::vector<float> GrainWindow;static const std::vector<std::vector<float>> Kernels;
 static std::vector<float> MakeWindow(){auto w=std::vector<float>(2048);for(int i=0;i<w.size();i++)w[i]=(float)(.5-.5*std::cos(2*M_PI*i/2047));return w;}
 static std::vector<std::vector<float>> MakeKernels(){auto table=std::vector<std::vector<float>>(33*256);for(int b=8;b<=32;b++)for(int phase=0;phase<256;phase++){auto k=std::vector<float>(16);double sum=0,cut=mn(.95,15.2/b);for(int t=0;t<16;t++){double x=t-7-phase/256.0,z=M_PI*x*cut;double q=(std::abs(z)<1e-9?cut:std::sin(z)/(M_PI*x))*(.5+.5*std::cos(M_PI*x/8));k[t]=(float)q;sum+=q;}for(int t=0;t<16;t++)k[t]/=(float)sum;table[b*256+phase]=k;}return table;}
 static float GrainRead(const std::vector<float> &data,double position,int band){position=std::fmod(std::fmod(position,data.size())+data.size(),data.size());int at=(int)position;const auto &k=Kernels[band*256+mn(255,(int)((position-at)*256))];float value=0;for(int t=0;t<16;t++)value+=data[(at+t-7+data.size())%data.size()]*k[t];return value;}

};

inline const std::vector<float> MasterFx::GrainWindow=MasterFx::MakeWindow();
inline const std::vector<std::vector<float>> MasterFx::Kernels=MasterFx::MakeKernels();
inline void CloudsFx::Process(float l,float r,const MasterFx &fx,float &wetL,float &wetR){
  int mode=fx.GrainMode;float targetCloudy=Clamp(fx.Cloudy,0,1),texture=Clamp(fx.Texture,0,1);
  if(!cloudyInitialized){cloudySmooth=targetCloudy;cloudyInitialized=true;}else{cloudySmooth+=(targetCloudy-cloudySmooth)*.001f;if(std::abs(targetCloudy-cloudySmooth)<.00001f)cloudySmooth=targetCloudy;}
  float cloudy=cloudySmooth;
  feedback+=(Clamp(fx.CloudFeedback,-.92f,.92f)-feedback)*.001f;
  if(--untilGrain<=0){int length=(int)(Clamp(fx.GrainSize,.002f,1.0f)*48000);float baseDensity=Clamp(fx.Density,1,12),density=mode==2?Clamp(baseDensity*.5f+cloudy*(mn(24,baseDensity*3)-baseDensity*.5f),1,24):baseDensity;
   untilGrain=mx(32,(int)(length/density*(.85f+Random()*.3f)));if(fx.GrainJitter>0)untilGrain=(int)mx(32,untilGrain*(1+(Random()*2-1)*.9f*fx.GrainJitter));
   for(auto &v : voices)if(v.Age>=v.Length){v.Age=0;v.Length=length;
    v.Rate=std::pow(2,Clamp(fx.GrainPitch,-12,12)/12.0);if(fx.GrainDetune>0)v.Rate*=std::pow(2,(Random()*2-1)*fx.GrainDetune/1200.0);v.Band=mx(8,mn(32,(int)std::ceil(v.Rate*16)));
    double delay=mode==2?Clamp(fx.CloudWindow,.04f,1.5f)*48000:Clamp(fx.Position,0,1.5f)*48000;
    double scatter=Random()*Clamp(fx.Spray,0,4)*(mode==2?1200+cloudy*18000:24000);
    v.Position=head-length*mx(1,v.Rate)-64-delay-scatter;
    if(fx.GrainReverse){v.Position+=length*v.Rate;v.Rate=-v.Rate;}
    float pan=Clamp((Random()*2-1)*Clamp(fx.Spread,0,2),-1,1);v.L=(float)std::sqrt(1-pan);v.R=(float)std::sqrt(1+pan);v.Texture=texture;break;
   }
  }
  float gl=0,gr=0,wl=0,wr=0;
  for(auto &v : voices)if(v.Age<v.Length){float phase=v.Age/(float)v.Length;
   float hann=MasterFx::GrainWindow[(int)(phase*2047)],triangle=1-std::abs(phase*2-1);
   float window=grainShape(triangle+(hann-triangle)*v.Texture,fx.grainShapeSmooth);
   gl+=MasterFx::GrainRead(left,v.Position,v.Band)*window*v.L;
   gr+=MasterFx::GrainRead(right,v.Position,v.Band)*window*v.R;
   wl+=window*v.L;wr+=window*v.R;v.Age++;v.Position+=v.Rate;
  }
  gl/=mx(1,wl);gr/=mx(1,wr);
  // Keep Window tied to a coherent echo; granular taps add the surrounding cloud.
  windowFrames+=(Clamp(fx.CloudWindow,.04f,1.5f)*48000-windowFrames)*.001;
  if(mode==2){float cloudMix=cloudy*(.45f+.55f*cloudy);gl=MasterFx::Read(left,head-windowFrames)*(1-cloudMix)+gl*cloudMix;gr=MasterFx::Read(right,head-windowFrames)*(1-cloudMix)+gr*cloudMix;}

  // Remove sub-audible DC before the high-diffusion feedback path.
  diffuseHpL=gl-diffusePrevL+.99935f*diffuseHpL;diffuseHpR=gr-diffusePrevR+.99935f*diffuseHpR;diffusePrevL=gl;diffusePrevR=gr;
  float dl=0,dr=0;diffusion.Process(diffuseHpL,diffuseHpR,.15f+cloudy*.65f,dl,dr);
  // The upper range progressively replaces the clear taps with the diffused cloud.
  float diffuse=cloudy*cloudy;
  gl=gl*(1-diffuse*.85f)+dl*(diffuse*1.35f);gr=gr*(1-diffuse*.85f)+dr*(diffuse*1.35f);
  // Keep modulation and feedback bounded; lo-fi is an explicit performance option.
  colourL+=(gl-colourL)*(.08f+(1-texture)*.65f);colourR+=(gr-colourR)*(.08f+(1-texture)*.65f);
  float processedL=gl*(1-texture*.5f)+colourL*texture*.5f,processedR=gr*(1-texture*.5f)+colourR*texture*.5f;
  lofiL+=(processedL-lofiL)*.18f;lofiR+=(processedR-lofiR)*.18f;
  if(fx.CloudLoFi){processedL=(float)std::round(lofiL*256)/256;processedR=(float)std::round(lofiR*256)/256;}
  if(fx.Freeze)wasFrozen=true;else{
   if(wasFrozen){wasFrozen=false;releaseAt=0;int tail=(head+left.size()-1)%left.size();releaseL=left[tail];releaseR=right[tail];}
   float nextL=l+Bound(processedR)*feedback,nextR=r+Bound(processedL)*feedback;
   float blend=releaseAt<2400?(float)(.5-.5*std::cos(M_PI*releaseAt++/2400.0)):1;
   left[head]=blend==1?nextL:releaseL+(nextL-releaseL)*blend;right[head]=blend==1?nextR:releaseR+(nextR-releaseR)*blend;head=(head+1)%left.size();
  }
  wetL=processedL;wetR=processedR;
 }
inline float fxRead(const std::vector<float>&a,double p){return MasterFx::Read(a,p);}
inline float fxGrainRead(const std::vector<float>&a,double p,int band){return MasterFx::GrainRead(a,p,band);}
inline const std::vector<float>&fxGrainWindow(){return MasterFx::GrainWindow;}
inline float grainShape(float w,float v){return v<.5f?w+(w*(2-w)-w)*(1-v*2):w+(w*w-w)*(v*2-1);}
inline void CrystalDelay::process(float l,float r,const MasterFx &fx){
  mix+=(fx.CrystalMix-mix)*.001f;width+=(fx.CrystalWidth-width)*.001f;pitch+=(fx.CrystalPitch-pitch)*.001f;window+=(fx.CrystalWindow-window)*.001f;
  inL+=(l-inL)*.52f;inR+=(r-inR)*.52f;softL+=(inL-softL)*.52f;softR+=(inR-softR)*.52f;historyL[at]=softL;historyR[at]=softR;
  if(--until<=0){int count=mx(1920,mn(12000,(int)(window*48000)));until=mx(256,count/4);
   int chosen=-1;for(int k=0;k<8;k++){int v=(slot+k)&7;if(age[v]>=length[v]){chosen=v;break;}}
   if(chosen>=0){int v=chosen;double rate=std::pow(2,mx(-12,mn(12,pitch))/12.0);bool rev=fx.CrystalReverse>=.9999f||fx.CrystalReverse>.0001f&&random()<fx.CrystalReverse;rate*=rev?-1:1;rates[v]=rate*(1+.001*width);rightRates[v]=rate*(1-.001*width);start[v]=anchor(rates[v],count);age[v]=0;length[v]=count;widths[v]=width;previous=v;slot=(v+1)&7;}
  }
  float a=0,b=0,weight=0;for(int v=0;v<8;v++)if(age[v]<length[v]){float w=fxGrainWindow()[(int)((int64_t)age[v]*2047/length[v])]*.5f;a+=read(historyL,start[v]+age[v]*rates[v])*w;b+=read(historyR,start[v]-301*widths[v]+age[v]*rightRates[v])*w;weight+=w;age[v]++;}
  float norm=1/mx(1,weight);a*=norm;b*=norm;at=(at+1)&(SIZE-1);lowL+=(a-lowL)*.62f;lowR+=(b-lowR)*.62f;dcL+=(lowL-dcL)*.002f;dcR+=(lowR-dcR)*.002f;
  left=l*(1-mix)+(lowL-dcL)*mix;right=r*(1-mix)+(lowR-dcR)*mix;
 }
namespace AtmosFx{inline void reset(MasterFx&f){f.BloomAttack=.1854f;f.BloomDiffusion=.75f;f.BloomMotion=.3f;f.TapeDrive=.3f;f.TapeWear=.25f;f.TapeTone=.65f;f.TapeFlutter=.2f;f.ResonRoot=.4f;f.ResonScale=1;f.ResonSpread=.7f;f.ResonExcite=.35f;f.ResonDetune=.2f;}}

inline const std::vector<std::vector<float>> PsxReverb::KERNEL=PsxReverb::makeKernel();
inline const std::vector<std::vector<float>> CrystalDelay::KERNEL=CrystalDelay::makeKernel();
