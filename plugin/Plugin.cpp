#include <juce_audio_utils/juce_audio_utils.h>
using namespace juce;
struct Looper : AudioProcessor {
 struct Bank {
  AudioBuffer<float> tape;
  int pos=0,len=0,mode=0;
  std::atomic<int> command{0},state{0},head{0},size{0};
  std::array<std::atomic<float>,320> peaks{};
  void prepare(int n){ tape.setSize(2,n); pos=len=mode=0; command=0; state=0;head=0;size=0; for(auto& v:peaks)v=0; }
  void start(){
   int c=command.exchange(0);
   if(c==1){ if(mode==1&&len>0){mode=2;pos=0;}else if(!len){mode=1;pos=0;} }
   if(c==2&&len&&mode!=1)mode=mode==3?2:3;
   if(c==3&&len){if(mode==1)pos=0;mode=mode==0?2:0;}
   if(c==4){len=pos=mode=0;for(auto& v:peaks)v=0;}
   if(c==5)pos=0;
  }
  void tick(float l,float r,float& a,float& b,float gain){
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
   if(++pos==len)pos=0;
  }
 } bank[2];
 AudioParameterFloat *level[2],*dry;
 std::atomic<bool> night{false};
 Looper():AudioProcessor(BusesProperties().withInput("Input",AudioChannelSet::stereo(),true).withOutput("Output",AudioChannelSet::stereo(),true)){
  addParameter(level[0]=new AudioParameterFloat("gainA","Loop A",0.f,1.f,0.8f));
  addParameter(level[1]=new AudioParameterFloat("gainB","Loop B",0.f,1.f,0.8f));
  addParameter(dry=new AudioParameterFloat("dry","Input",0.f,1.f,1.f));
 }
 bool isBusesLayoutSupported(const BusesLayout& l)const override{return l.getMainInputChannelSet()==l.getMainOutputChannelSet()&&(l.getMainOutputChannelSet()==AudioChannelSet::mono()||l.getMainOutputChannelSet()==AudioChannelSet::stereo());}
 void prepareToPlay(double sr,int) override{for(auto& b:bank)b.prepare(jmax(1,int(sr*60)));}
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
 void getStateInformation(MemoryBlock& m)override{MemoryOutputStream s(m,false);s.writeBool(night);for(auto* p:getParameters())s.writeFloat(p->getValue());}
 void setStateInformation(const void* d,int n)override{if(n!=13)return;MemoryInputStream s(d,size_t(n),false);night=s.readBool();for(auto* p:getParameters())p->setValueNotifyingHost(s.readFloat());}
 bool hasEditor()const override{return true;}
 AudioProcessorEditor* createEditor()override;
};
struct Panel:AudioProcessorEditor,private Timer{
 Looper& fx;TextButton buttons[10],theme;Slider knobs[3];
 Panel(Looper& p):AudioProcessorEditor(p),fx(p){
  setSize(740,480);
  for(int i=0;i<10;i++){auto& b=buttons[i];addAndMakeVisible(b);b.setButtonText(StringArray{"Record","Dub","Stop","Clear","Rewind"}[i%5]);b.setBounds(24+i%5*118,194+i/5*192,110,38);b.onClick=[this,i]{fx.bank[i/5].command=i%5+1;};}
  for(int i=0;i<3;i++){auto& s=knobs[i];addAndMakeVisible(s);s.setSliderStyle(Slider::RotaryVerticalDrag);s.setTextBoxStyle(Slider::NoTextBox,false,0,0);s.setBounds(i==2?493:625,i==2?6:111+i*192,i==2?50:86,i==2?50:86);s.setRange(0,1,.001);auto* param=i==2?fx.dry:fx.level[i];s.onValueChange=[param,&s]{param->setValueNotifyingHost(float(s.getValue()));};s.onDragStart=[param]{param->beginChangeGesture();};s.onDragEnd=[param]{param->endChangeGesture();};}
  addAndMakeVisible(theme);theme.setBounds(560,13,156,36);theme.onClick=[this]{fx.night=!fx.night;refresh();};refresh();startTimerHz(25);
 }
 Colour ink,base,accent;
 void refresh(){bool n=fx.night;ink=Colour(n?0xfff2ded3:0xff22262a);base=Colour(n?0xff16141c:0xffe2dfd2);accent=Colour(n?0xffeda393:0xfff7963d);theme.setButtonText(n?"Settings / Nocturne":"Settings / Studio");for(auto& s:knobs){s.setColour(Slider::rotarySliderFillColourId,accent);s.setColour(Slider::thumbColourId,ink);}for(auto& b:buttons)b.setColour(TextButton::textColourOffId,ink);repaint();}
 void timerCallback()override{
  for(int i=0;i<3;i++)if(!knobs[i].isMouseButtonDown())knobs[i].setValue((i==2?fx.dry:fx.level[i])->get(),dontSendNotification);
  for(int i=0;i<2;i++){int m=fx.bank[i].state;buttons[i*5].setButtonText(m==1?"Finish":"Record");buttons[i*5+1].setButtonText(m==3?"Finish dub":"Dub");buttons[i*5+2].setButtonText(m?"Stop":"Play");for(int j=0;j<5;j++)buttons[i*5+j].setColour(TextButton::buttonColourId,((j==0&&m==1)||(j==1&&m==3))?accent:base.contrasting(.1f));}repaint();
 }
 void paint(Graphics& g)override{
  g.fillAll(base);g.setColour(ink);g.setFont(Font(30.f,Font::bold));g.drawText("AGENT LOOPER",24,6,360,48,Justification::centredLeft);g.setFont(15.f);g.drawText("INPUT",430,5,60,50,Justification::centred);
  for(int i=0;i<2;i++){int y=66+i*192;auto& b=fx.bank[i];g.setColour(ink);g.drawText(i?"B / LOOPER":"A / LOOPER",24,y,200,22,Justification::centredLeft);g.drawText("LEVEL",620,y+14,94,24,Justification::centred);g.setColour(Colour(0xff17171e));g.fillRect(24,y+26,580,92);g.setColour(fx.night?Colour(0xffd9b8ef):Colour(0xfff6cd75));for(int k=0;k<320;k++){float v=jlimit(1.f,44.f,98*b.peaks[k].load());g.drawVerticalLine(24+k*580/320,y+72-v,y+72+v);}g.setColour(accent);g.drawVerticalLine(24+int(580.0*b.head/jmax(1,b.size.load())),float(y+26),float(y+118));}
 }
};
AudioProcessorEditor* Looper::createEditor(){return new Panel(*this);}
AudioProcessor* JUCE_CALLTYPE createPluginFilter(){return new Looper();}
