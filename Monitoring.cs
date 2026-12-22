using System;using System.Drawing;using System.Drawing.Drawing2D;using System.Windows.Forms;
namespace LoopPedal {
sealed class InputMonitorBuffer {
 readonly float[] data=new float[16384];int read,count;float lastL,lastR,recovery;
 public void Clear(){read=count=0;lastL=lastR=recovery=0;}
 public void Write(float l,float r){if(count==8192){read=(read+1)%8192;count--;recovery=0;}int at=(read+count)%8192;data[at*2]=l;data[at*2+1]=r;count++;}
 public void Mix(float[] output,int frames){for(int i=0;i<frames;i++){if(count>0){lastL=data[read*2];lastR=data[read*2+1];read=(read+1)%8192;count--;recovery+=(1-recovery)*.02f;}else{lastL*=.98f;lastR*=.98f;recovery*=.98f;if(recovery<1e-7f)lastL=lastR=recovery=0;}output[i*2]+=lastL*recovery;output[i*2+1]+=lastR*recovery;}}
}
sealed partial class Engine {
 public volatile bool InputMonitor;public volatile float InputMonitorGain=1;
 public void SetInputMonitor(bool enabled){lock(Gate){InputMonitor=enabled;foreach(var input in Inputs)if(enabled)input.EnableMonitor();}}
}
sealed class MonitorButton:PadButton {
 public MonitorButton(){Text="";AccessibleName="Input monitoring";AccessibleDescription="Headphones: enable or disable live input monitoring";}
 protected override void OnPaint(PaintEventArgs e){base.OnPaint(e);DrawHeadphones(e.Graphics,new PointF(Width/2f,Height/2f),Lit?Skin.Mint:Skin.Muted);}
 internal static void DrawHeadphones(Graphics g,PointF center,Color color){g.SmoothingMode=SmoothingMode.AntiAlias;using(var pen=new Pen(color,2)){pen.StartCap=pen.EndCap=LineCap.Round;g.DrawArc(pen,center.X-9,center.Y-9,18,18,180,180);g.DrawLine(pen,center.X-9,center.Y,center.X-9,center.Y+6);g.DrawLine(pen,center.X+9,center.Y,center.X+9,center.Y+6);}using(var brush=new SolidBrush(color)){g.FillRectangle(brush,center.X-11,center.Y-1,5,9);g.FillRectangle(brush,center.X+6,center.Y-1,5,9);}}
}
sealed class RestartButton:PadButton {
 public RestartButton(){Text="";AccessibleName="Return to start";AccessibleDescription="Return this looper to the beginning without changing play or stop";}
 protected override void OnPaint(PaintEventArgs e){base.OnPaint(e);float x=Width/2f,y=Height/2f;using(var b=new SolidBrush(Accent)){e.Graphics.FillRectangle(b,x-8,y-6,2,12);e.Graphics.FillPolygon(b,new[]{new PointF(x+6,y-6),new PointF(x-4,y),new PointF(x+6,y+6)});}}
}
partial class Pedal {
 MonitorButton monitorPad;
 void InstallRestart(int bank,Panel head,Label name,Label clock){var button=new RestartButton{Name="Restart"+bank,Size=new Size(34,30),Accent=bank==0?Skin.Mint:Skin.Gold};button.Click+=(s,e)=>{try{SelectBank(bank);loopers[bank].Restart();RefreshTracks(true);}catch(Exception ex){status.Text=ex.Message;}};RegisterMidi((bank==0?"A.":"B.")+"Restart",button);head.Controls.Add(button);button.BringToFront();head.Layout+=(s,e)=>button.Location=new Point(Math.Max(name.Right+8,clock.Left-42),2);}

 void InstallMonitor(Panel head,Label name,Label clock){monitorPad=new MonitorButton{Size=new Size(36,30),Accent=Skin.Mint};monitorPad.Click+=(s,e)=>{loopers[0].SetInputMonitor(!loopers[0].InputMonitor);monitorPad.Lit=loopers[0].InputMonitor;monitorPad.Invalidate();status.Text=monitorPad.Lit?"Input monitoring on · use headphones; avoid doubling hardware direct monitoring":"Input monitoring off";};head.Controls.Add(monitorPad);monitorPad.BringToFront();head.Layout+=(s,e)=>monitorPad.Location=new Point(Math.Max(name.Right+8,clock.Left-84),2);}
}
}

namespace LoopPedal {
 using System.IO;
 sealed class TransportIcon:PadButton {
  public bool Folder,Dragged;
  protected override void OnClick(EventArgs e){if(!Dragged)base.OnClick(e);}
  protected override void OnPaint(PaintEventArgs e){
   base.OnPaint(e);
   var g=e.Graphics;g.SmoothingMode=SmoothingMode.AntiAlias;
   int x=Width/2,y=Height/2;
   using(var pen=new Pen(Lit?BackColor:Accent,2)){
    if(Folder)g.DrawPolygon(pen,new[]{new Point(x-9,y-6),new Point(x-3,y-6),new Point(x,y-3),new Point(x+9,y-3),new Point(x+9,y+6),new Point(x-9,y+6)});
    else{
     g.DrawRectangle(pen,x-6,y-1,12,9);
     g.DrawArc(pen,x-(Lit?4:12),y-9,8,10,180,180);
     g.DrawLine(pen,x-4,y-4,x-4,y-1);
     if(Lit)g.DrawLine(pen,x+4,y-4,x+4,y-1);
    }
   }
  }
 }
 partial class Pedal {
  readonly TableLayoutPanel[] transports=new TableLayoutPanel[2];
  readonly PadButton[] undoButtons=new PadButton[2];
  readonly TransportIcon linkPad=new TransportIcon{Size=new Size(34,32),AccessibleName="Link play and stop",Accent=Skin.Mint};
  readonly ToolTip transportTips=new ToolTip();
  bool Linked {get{return !singleMode&&linkPad.Lit;}}
  bool BothPlaying {get{return loopers[0].Playing&&loopers[1].Playing;}}
  void InstallLink(TableLayoutPanel banks){
   var bridge=new Panel{Dock=DockStyle.Fill,Margin=Padding.Empty};
   banks.Controls.Add(bridge,1,0);bridge.Controls.Add(linkPad);
   transportTips.SetToolTip(linkPad,"Link A + B play / stop");
   Action align=()=>{
    int y=bankPanels[0].Top+transports[0].Top+playPads[0].Top+playPads[0].Height/2;
    linkPad.Location=new Point((bridge.Width-linkPad.Width)/2,y-linkPad.Height/2);
    bridge.Invalidate();
   };
   bridge.Resize+=(s,e)=>align();transports[0].LocationChanged+=(s,e)=>align();playPads[0].Resize+=(s,e)=>align();
   bridge.Paint+=(s,e)=>{int y=linkPad.Top+linkPad.Height/2;using(var p=new Pen(Linked?Skin.Mint:Skin.Line,2))e.Graphics.DrawLine(p,0,y,bridge.Width,y);};
   linkPad.Click+=(s,e)=>{linkPad.Lit=!linkPad.Lit;bridge.Invalidate(true);status.Text=Linked?"A + B linked · either play button controls both":"A + B independent";};
   align();
  }
  void SetTransportLayout(bool single){
   linkPad.Parent.Visible=!single;
   var t=transports[0];t.SuspendLayout();
   t.SetColumn(playPads[0],single?2:3);t.SetColumn(undoButtons[0],single?3:2);t.ResumeLayout(true);
  }
  void Transport(int bank){
   if(!Linked){
    var bus=loopers[bank];if(bus.Recording)bus.Finish(false);bus.TogglePlayback();
   }else{
    var a=loopers[0];var b=loopers[1];
    foreach(var bus in loopers)if(bus.Recording)bus.Finish(false);
    lock(a.TransportGate)lock(a.Gate)lock(b.Gate){
     bool run=!BothPlaying;
     a.PlaybackPending=b.PlaybackPending=false;
     a.Playing=b.Playing=run;
    }
   }
   RefreshTracks(true);
  }
  void InstallFolder(int bank,Panel head,Label clock){
   string id=bank==0?"A":"B";
   var icon=new TransportIcon{Folder=true,Size=new Size(34,30),AccessibleName="Export "+id+" WAV",Accent=bank==0?Skin.Mint:Skin.Gold};
   head.Controls.Add(icon);icon.BringToFront();
   head.Layout+=(s,e)=>icon.Location=new Point(clock.Left-(bank==0?124:82),2);
   transportTips.SetToolTip(icon,"Drag "+id+" to a folder as WAV · click to save as");
   Rectangle threshold=Rectangle.Empty;bool busy=false;
   icon.MouseDown+=(s,e)=>{
    if(e.Button!=MouseButtons.Left||busy)return;
    icon.Dragged=false;Size d=SystemInformation.DragSize;
    threshold=new Rectangle(e.X-d.Width/2,e.Y-d.Height/2,d.Width,d.Height);
   };
   icon.Click+=async(s,e)=>{if(!busy)await WriteWave(bank,null);};
   icon.MouseMove+=async(s,e)=>{
    if(busy||icon.Dragged||e.Button!=MouseButtons.Left||threshold.IsEmpty||threshold.Contains(e.Location))return;
    icon.Dragged=busy=true;icon.Capture=false;
    try{
     string dir=Directory.CreateDirectory(Path.Combine(Path.GetTempPath(),"AgentLooper","Drag")).FullName;
     string path=Path.Combine(dir,"Agent-Looper-"+id+"-"+DateTime.Now.ToString("yyyyMMdd-HHmmss-fff")+".wav");
     if(!await WriteWave(bank,path))return;
     if(IsDisposed)return;
     if(Control.MouseButtons!=MouseButtons.Left){status.Text="Keep holding until the copy cursor appears · WAV saved in "+dir;return;}
     var result=icon.DoDragDrop(new DataObject(DataFormats.FileDrop,new[]{path}),DragDropEffects.Copy);
     status.Text=result==DragDropEffects.Copy?"Copied "+Path.GetFileName(path):"Drag canceled";
     if(result==DragDropEffects.None)File.Delete(path);
    }catch(Exception ex){status.Text=ex.Message;}finally{busy=false;icon.Dragged=false;threshold=Rectangle.Empty;}
   };
  }
 }
}
