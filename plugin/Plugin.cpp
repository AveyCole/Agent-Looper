#include <juce_audio_utils/juce_audio_utils.h>
using namespace juce;
struct Looper : AudioProcessor {
 struct Bank {
  AudioBuffer<float> tape;
  int pos=0,len=0,mode=0;std::atomic<bool> reverse{false},mono{false};
  std::atomic<int> command{0},state{0},head{0},size{0};
  std::array<std::atomic<float>,320> peaks{};
  void prepare(int n){ tape.setSize(2,n); pos=len=mode=0; command=0; state=0;head=0;size=0; for(auto& v:peaks)v=0; }
  void start(){
   int c=command.exchange(0);
   if(c==1){ if(mode==1&&len>0){mode=2;pos=0;}else if(!len){mode=1;pos=0;} }
   if(c==2&&len&&mode!=1)mode=mode==3?2:3;
   if(c==3&&len){if(mode==1)pos=0;mode=mode==0?2:0;}
   if(c==4){len=pos=mode=0;for(auto& v:peaks)v=0;}
   if(c==5)pos=0;if(c==6)reverse=!reverse;
  }
  void tick(float l,float r,float& a,float& b,float gain){
   if(mono)l=r=(l+r)*.5f;
   if(mode==1){
    tape.setSample(0,len,l);tape.setSample(1,len,r);
    peaks[(len/1024)%320]=jmax(std::abs(l),std::abs(r));
    if(++len==tape.getNumSamples()){mode=2;pos=0;}return;
   }
   if(!mode||!len)return;
   float x=tape.getSample(0,pos),y=tape.getSample(1,pos);
   float fade=jmin(1.f,jmin(pos,len-1-pos)/96.f);
   a+=x*gain*fade;b+=y*gain*fade;
   if(mode==3){x+=l;y+=r;tape.setSample(0,pos,x);tape.setSample(1,pos,y);}
   int k=int(320.0*pos/len);
   float v=jmax(std::abs(x),std::abs(y));
   peaks[k]=(pos==0||int(320.0*(pos-1)/len)!=k)?v:jmax(v,peaks[k].load());
   pos=reverse?(pos?pos-1:len-1):(pos+1)%len;
  }
 } bank[2];
 AudioParameterFloat *level[2],*dry;
 std::atomic<bool> night{true};
 Looper():AudioProcessor(BusesProperties().withInput("Input",AudioChannelSet::stereo(),true).withOutput("Output",AudioChannelSet::stereo(),true)){
  addParameter(level[0]=new AudioParameterFloat("gainA","Loop A",0.f,1.f,0.8f));
  addParameter(level[1]=new AudioParameterFloat("gainB","Loop B",0.f,1.f,0.8f));
  addParameter(dry=new AudioParameterFloat("dry","Input",0.f,1.f,1.f));
 }
 bool isBusesLayoutSupported(const BusesLayout& l)const override{return l.getMainInputChannelSet()==l.getMainOutputChannelSet()&&(l.getMainOutputChannelSet()==AudioChannelSet::mono()||l.getMainOutputChannelSet()==AudioChannelSet::stereo());}

 double rate=0;
 void rescale(double sr){
  if(rate==sr)return;
  for(auto& b:bank){
   int n=rate>0?roundToInt(b.len*sr/rate):0;
   AudioBuffer<float> tmp(2,int(sr*60));
   n=jmin(n,tmp.getNumSamples());
   for(int ch=0;ch<2;ch++)for(int i=0;i<n;i++){
    double at=i*rate/sr;int j=jmin(b.len-1,int(at));
    tmp.setSample(ch,i,jmap(float(at-j),b.tape.getSample(ch,j),b.tape.getSample(ch,(j+1)%b.len)));
   }
   b.tape=std::move(tmp);b.pos=n?jmin(n-1,roundToInt(b.pos*sr/rate)):0;b.len=n;
   if(!n)b.mode=0;
  }
  rate=sr;
 }
 void prepareToPlay(double sr,int) override{if(sr>0)rescale(sr);}

 void releaseResources() override{}
 void processBlock(AudioBuffer<float>& buf,MidiBuffer&)override{
  ScopedNoDenormals guard;for(auto& b:bank)b.start();
  auto* l=buf.getWritePointer(0);auto* r=buf.getWritePointer(buf.getNumChannels()-1);
  for(int i=0;i<buf.getNumSamples();i++){
   float x=l[i],y=r[i],a=x*dry->get(),b=y*dry->get();
   for(int k=0;k<2;k++)bank[k].tick(x,y,a,b,level[k]->get());
   l[i]=a;r[i]=b;
  }
  for(auto& b:bank){b.state=b.mode;b.head=b.pos;b.size=b.len;}
 }
 const String getName()const override{return "Agent Looper";}
 bool acceptsMidi()const override{return false;}bool producesMidi()const override{return false;}bool isMidiEffect()const override{return false;}
 double getTailLengthSeconds()const override{return 60;}
 int getNumPrograms()override{return 1;}int getCurrentProgram()override{return 0;}
 void setCurrentProgram(int)override{}const String getProgramName(int)override{return "Default";}void changeProgramName(int,const String&)override{}

 void getStateInformation(MemoryBlock& m)override{
  MemoryOutputStream s(m,false);s.writeBool(night);for(auto* p:getParameters())s.writeFloat(p->getValue());
  s.writeInt(0x41474c32);for(auto& b:bank){s.writeBool(b.reverse);s.writeBool(b.mono);}
  const ScopedLock lock(getCallbackLock());
  s.writeDouble(rate>0?rate:48000);
  for(auto& b:bank){
   s.writeInt(b.len);s.writeInt(b.pos);s.writeBool(b.mode!=0);
   if(b.len)for(int c=0;c<2;c++)s.write(b.tape.getReadPointer(c),size_t(b.len)*sizeof(float));
  }
 }
 void setStateInformation(const void* d,int n)override{
  if(n<13)return;
  MemoryInputStream s(d,size_t(n),false);bool theme=s.readBool();
  float values[3];for(auto& v:values){v=s.readFloat();if(!std::isfinite(v))return;}
  if(n!=13){
   if(s.readInt()!=0x41474c32)return;
   bool rev[2],mon[2];for(int i=0;i<2;i++){rev[i]=s.readBool();mon[i]=s.readBool();}double sr=s.readDouble();if(!std::isfinite(sr)||sr<8000||sr>384000)return;
   AudioBuffer<float> audio[2];int frames[2],cursor[2];bool running[2];
   for(int k=0;k<2;k++){
    if(s.getNumBytesRemaining()<9)return;
    int count=frames[k]=s.readInt();cursor[k]=s.readInt();running[k]=s.readBool();
    if(count<0||count>sr*60||cursor[k]<0||cursor[k]>count||s.getNumBytesRemaining()<8LL*count)return;
    audio[k].setSize(2,int(sr*60));
    if(count)for(int ch=0;ch<2;ch++)s.read(audio[k].getWritePointer(ch),count*4);
   }
   if(s.getNumBytesRemaining()!=0)return;
   const ScopedLock lock(getCallbackLock());double target=rate;rate=sr;
   for(int k=0;k<2;k++){
    auto& b=bank[k];b.reverse=rev[k];b.mono=mon[k];b.tape=std::move(audio[k]);b.len=frames[k];b.pos=b.len?cursor[k]%b.len:0;b.mode=b.len&&running[k]?2:0;b.command=0;
    for(auto& v:b.peaks)v=0;
    for(int i=0;i<b.len;i++){auto& v=b.peaks[int(320.0*i/b.len)];v=jmax(v.load(),std::abs(b.tape.getSample(0,i)),std::abs(b.tape.getSample(1,i)));}
   }
   if(target>0)rescale(target);
  }
  night=theme;int k=0;for(auto* p:getParameters())p->setValueNotifyingHost(values[k++]);
 }
 bool hasEditor()const override{return true;}
 AudioProcessorEditor* createEditor()override;
};
struct Panel:AudioProcessorEditor,private Timer{
 Looper& fx;TextButton buttons[10],theme,rev[2],mono[2];Slider knobs[3];
 Panel(Looper& p):AudioProcessorEditor(p),fx(p){
  setSize(740,480);
  for(int i=0;i<2;i++){
   addAndMakeVisible(rev[i]);addAndMakeVisible(mono[i]);
   rev[i].setBounds(400,64+i*192,96,24);mono[i].setBounds(502,64+i*192,100,24);
   rev[i].onClick=[this,i]{fx.bank[i].command=6;};mono[i].onClick=[this,i]{fx.bank[i].mono=!fx.bank[i].mono;};
  }
  for(int i=0;i<10;i++){auto& b=buttons[i];addAndMakeVisible(b);b.setButtonText(StringArray{"Record","Dub","Stop","Clear","Rewind"}[i%5]);b.setBounds(24+i%5*118,194+i/5*192,110,38);b.onClick=[this,i]{fx.bank[i/5].command=i%5+1;};}
  for(int i=0;i<3;i++){auto& s=knobs[i];addAndMakeVisible(s);s.setSliderStyle(Slider::RotaryVerticalDrag);s.setTextBoxStyle(Slider::NoTextBox,false,0,0);s.setBounds(i==2?493:625,i==2?6:111+i*192,i==2?50:86,i==2?50:86);s.setRange(0,1,.001);auto* param=i==2?fx.dry:fx.level[i];s.onValueChange=[param,&s]{param->setValueNotifyingHost(float(s.getValue()));};s.onDragStart=[param]{param->beginChangeGesture();};s.onDragEnd=[param]{param->endChangeGesture();};}
  addAndMakeVisible(theme);theme.setBounds(560,13,156,36);theme.onClick=[this]{fx.night=!fx.night;refresh();};refresh();startTimerHz(25);
 }
 Colour ink,base,accent;
 void refresh(){bool n=fx.night;ink=Colour(n?0xfff7f4e6:0xff22262a);base=Colour(n?0xff123fa9:0xffe2dfd2);accent=Colour(n?0xffdaff54:0xfff7963d);theme.setButtonText(n?"Settings / Blueprint":"Settings / Studio");for(auto& s:knobs){s.setColour(Slider::rotarySliderFillColourId,accent);s.setColour(Slider::thumbColourId,ink);}for(auto& b:buttons)b.setColour(TextButton::textColourOffId,ink);repaint();}
 void timerCallback()override{
  for(int i=0;i<3;i++)if(!knobs[i].isMouseButtonDown())knobs[i].setValue((i==2?fx.dry:fx.level[i])->get(),dontSendNotification);
  for(int i=0;i<2;i++){rev[i].setButtonText(fx.bank[i].reverse?"Reverse":"Forward");mono[i].setButtonText(fx.bank[i].mono?"Mono":"Stereo");int m=fx.bank[i].state;mono[i].setEnabled(m!=1&&m!=3);buttons[i*5].setButtonText(m==1?"Finish":"Record");buttons[i*5+1].setButtonText(m==3?"Finish dub":"Dub");buttons[i*5+2].setButtonText(m?"Stop":"Play");for(int j=0;j<5;j++)buttons[i*5+j].setColour(TextButton::buttonColourId,((j==0&&m==1)||(j==1&&m==3))?accent:base.contrasting(.1f));}repaint();
 }
 void paint(Graphics& g)override{
  g.fillAll(base);g.setColour(ink);g.setFont(Font(30.f,Font::bold));g.drawText("AGENT LOOPER",24,6,360,48,Justification::centredLeft);g.setFont(15.f);g.drawText("INPUT",430,5,60,50,Justification::centred);
  for(int i=0;i<2;i++){int y=66+i*192;auto& b=fx.bank[i];g.setColour(ink);g.drawText(i?"B / LOOPER":"A / LOOPER",24,y,200,22,Justification::centredLeft);g.drawText("LEVEL",620,y+14,94,24,Justification::centred);g.setColour(Colour(0xff17171e));g.fillRect(24,y+26,580,92);g.setColour(fx.night?Colour(0xffe2ff82):Colour(0xfff6cd75));for(int k=0;k<320;k++){float v=jlimit(1.f,44.f,98*b.peaks[k].load());g.drawVerticalLine(24+k*580/320,y+72-v,y+72+v);}g.setColour(accent);g.drawVerticalLine(24+int(580.0*b.head/jmax(1,b.size.load())),float(y+26),float(y+118));}
 }
};
AudioProcessorEditor* Looper::createEditor(){return new Panel(*this);}
AudioProcessor* JUCE_CALLTYPE createPluginFilter(){return new Looper();}
