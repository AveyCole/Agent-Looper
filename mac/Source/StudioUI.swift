import Cocoa

struct Skin {
    static func rgb(_ r: CGFloat,_ g: CGFloat,_ b: CGFloat) -> NSColor { NSColor(srgbRed:r/255,green:g/255,blue:b/255,alpha:1) }

    static var studio=UserDefaults.standard.bool(forKey:"StudioPalette")
    static func pair(_ a:Int,_ b:Int)->NSColor {
        NSColor(name:nil,dynamicProvider:{ _ in
            let v = Skin.studio ? b:a
            return rgb(CGFloat(v>>16),CGFloat((v>>8)&255),CGFloat(v&255))
        })
    }
    static let ink=pair(0x123fa9,0xe2dfd2),panel=pair(0x163795,0xcdcbbf),line=pair(0x819ee3,0x999a91)
    static let muted=pair(0xd5dfff,0x494b47),mint=pair(0xdaff54,0x994109),red=pair(0xffa48c,0xa2321e),gold=pair(0xffdb82,0x805200),paper=pair(0xf7f4e6,0x22262a)
    static func repaint(_ v:NSView){v.needsDisplay=true;for child in v.subviews{repaint(child)}}
    static func text(_ s:String,_ rect:NSRect,_ color:NSColor = Skin.paper,_ size:CGFloat=11,_ bold:Bool=false,_ mono:Bool=false,_ align:NSTextAlignment = .left) {
        let paragraph=NSMutableParagraphStyle();paragraph.alignment=align;paragraph.lineBreakMode = .byTruncatingTail
        let font:NSFont = mono ? .monospacedSystemFont(ofSize:size,weight:.regular) : .systemFont(ofSize:size,weight:bold ? .bold:.regular)
        (s as NSString).draw(in:rect,withAttributes:[.font:font,.foregroundColor:color,.paragraphStyle:paragraph])
    }
}
class FlatView:NSView {
    var fill=Skin.ink
    var radius:CGFloat=0
    override var isFlipped:Bool {true}
    override func draw(_ dirtyRect:NSRect) {fill.setFill();NSBezierPath(roundedRect:bounds,xRadius:radius,yRadius:radius).fill()}
}
class Pad:NSButton {
    var accent=Skin.muted
    var lit=false {didSet{needsDisplay=true}}
    var labelOnly=false
    var context:((NSView)->Void)?
    var run:(()->Void)?
    init(_ title:String,_ accent:NSColor=Skin.muted,_ run:(()->Void)?=nil) {
        super.init(frame:.zero);self.title=title;self.accent=accent;self.run=run
        isBordered=false;target=self;action=#selector(fire);font = .boldSystemFont(ofSize:11)
    }
    required init?(coder:NSCoder){fatalError()}
    override func rightMouseDown(with event:NSEvent){context?(self)}
    @objc func fire(){run?()}
    override func draw(_ dirtyRect:NSRect) {
        if labelOnly { Skin.text(title,NSRect(x:0,y:(bounds.height-16)/2,width:bounds.width,height:20),lit ? accent:Skin.muted,13,true);return }
        let base = isHighlighted ? Skin.line.withAlphaComponent(0.42):Skin.panel
        let shape=NSBezierPath(roundedRect:bounds,xRadius:8,yRadius:8);base.setFill();shape.fill()
        if lit {accent.withAlphaComponent(0.10).setFill();shape.fill()}
        Skin.line.setStroke();NSBezierPath(roundedRect:bounds.insetBy(dx:0.5,dy:0.5),xRadius:8,yRadius:8).stroke()
        let color = !isEnabled ? Skin.muted.withAlphaComponent(0.4):(lit || isHighlighted ? accent:Skin.paper.withAlphaComponent(0.92))
        Skin.text(title,NSRect(x:6,y:(bounds.height-14)/2,width:bounds.width-12,height:18),color,font?.pointSize ?? 11,true,false,.center)
        if window?.firstResponder === self {accent.withAlphaComponent(0.5).setStroke();NSBezierPath(rect:bounds.insetBy(dx:3,dy:3)).stroke()}
    }
}
final class HeadphonePad:Pad {
    override var isFlipped:Bool{true}
    override func draw(_ rect:NSRect){super.draw(rect);let cx=bounds.width/2,cy=bounds.height/2;let p=NSBezierPath();for i in 0...24{let angle=CGFloat.pi+CGFloat(i)/24*CGFloat.pi;let q=NSPoint(x:cx+cos(angle)*9,y:cy+sin(angle)*9);if i==0{p.move(to:q)}else{p.line(to:q)}};p.move(to:NSPoint(x:cx-9,y:cy));p.line(to:NSPoint(x:cx-9,y:cy+6));p.move(to:NSPoint(x:cx+9,y:cy));p.line(to:NSPoint(x:cx+9,y:cy+6));p.lineWidth=2;p.lineCapStyle = .round;let color=lit ? Skin.mint:Skin.muted;color.setStroke();p.stroke();color.setFill();NSRect(x:cx-11,y:cy-1,width:5,height:9).fill();NSRect(x:cx+6,y:cy-1,width:5,height:9).fill()}
}
final class RestartPad:Pad {
    override var isFlipped:Bool{true}
    override func draw(_ dirtyRect:NSRect){super.draw(dirtyRect);let x=bounds.midX,y=bounds.midY;accent.setFill();NSRect(x:x-8,y:y-6,width:2,height:12).fill();let arrow=NSBezierPath();arrow.move(to:NSPoint(x:x+6,y:y-6));arrow.line(to:NSPoint(x:x-4,y:y));arrow.line(to:NSPoint(x:x+6,y:y+6));arrow.close();arrow.fill()}
}
class Dial:NSControl {
    var caption:String
    var value:Double {didSet{needsDisplay=true}}
    var minValue:Double,maxValue:Double,defaultValue:Double
    var accent:NSColor
    var format:(Double)->String
    var context:((NSView)->Void)?
    var performanceDrop:((Int)->Void)?;var performanceRead:(()->Double)?
    var changeOnDrag=true,isDragging=false
    var change:((Double)->Void)?
    init(_ caption:String,_ value:Double,_ min:Double,_ max:Double,_ accent:NSColor=Skin.mint,_ format:@escaping(Double)->String,_ change:((Double)->Void)?=nil) {
        self.caption=caption;self.value=value;minValue=min;maxValue=max;defaultValue=value;self.accent=accent;self.format=format;self.change=change
        super.init(frame:.zero);setAccessibilityElement(true);setAccessibilityRole(.slider);setAccessibilityLabel(caption)
    }
    required init?(coder:NSCoder){fatalError()}
    override func accessibilityValue()->Any? { NSNumber(value:value) }
    override func setAccessibilityValue(_ newValue:Any?) { if let n=newValue as? NSNumber { set(n.doubleValue) } }
    override func accessibilityMinValue()->Any? { NSNumber(value:minValue) }
    override func accessibilityMaxValue()->Any? { NSNumber(value:maxValue) }
    override func accessibilityPerformIncrement()->Bool {set(value+(maxValue-minValue)/100);return isEnabled}
    override func accessibilityPerformDecrement()->Bool {set(value-(maxValue-minValue)/100);return isEnabled}
    override var isFlipped:Bool{true}
    override var acceptsFirstResponder:Bool{isEnabled}
    override func draggingEntered(_ sender:NSDraggingInfo)->NSDragOperation{performanceDrop == nil ? []:.copy}
    override func performDragOperation(_ sender:NSDraggingInfo)->Bool{guard let slot=Int(sender.draggingPasteboard.string(forType:lfoDragType) ?? ""),let drop=performanceDrop else{return false};drop(slot);return true}
    func set(_ v:Double){guard isEnabled else{return};value=max(minValue,min(maxValue,v));if !isDragging||changeOnDrag{change?(value)}}
    override func draw(_ dirtyRect:NSRect){
        let alpha:CGFloat=isEnabled ? 1:0.3
        Skin.text(caption,NSRect(x:0,y:7,width:bounds.width,height:22),Skin.muted.withAlphaComponent(alpha),9,true,false,.center)
        let scale=max(0.4,min(1,(bounds.height-40)/86));let center=NSPoint(x:bounds.width/2,y:24+34*scale),radius:CGFloat=min(28*scale,bounds.width/2-2)
        let ratio=CGFloat((value-minValue)/(maxValue-minValue))
        func arc(_ progress:CGFloat,_ color:NSColor){let p=NSBezierPath();for i in 0...80 {let a=(135+270*progress*CGFloat(i)/80)*CGFloat.pi/180;let q=NSPoint(x:center.x+cos(a)*radius,y:center.y+sin(a)*radius);if i==0{p.move(to:q)}else{p.line(to:q)}};p.lineWidth=4;p.lineCapStyle = .round;color.setStroke();p.stroke()}
        arc(1,Skin.line);arc(max(0.001,ratio),accent.withAlphaComponent(alpha))
        let disc=NSBezierPath(ovalIn:NSRect(x:center.x-radius+7,y:center.y-radius+7,width:(radius-7)*2,height:(radius-7)*2))
        NSGradient(starting:Skin.line.withAlphaComponent(0.42),ending:Skin.panel)?.draw(in:disc,angle:90)
        let angle=(135+270*ratio)*CGFloat.pi/180
        let tick=NSBezierPath();tick.move(to:NSPoint(x:center.x+cos(angle)*radius*0.32,y:center.y+sin(angle)*radius*0.32));tick.line(to:NSPoint(x:center.x+cos(angle)*radius*0.65,y:center.y+sin(angle)*radius*0.65));tick.lineWidth=2;accent.withAlphaComponent(alpha).setStroke();tick.stroke()
        Skin.text(format(value),NSRect(x:0,y:min(88,bounds.height-26),width:bounds.width,height:23),Skin.paper.withAlphaComponent(alpha),12,false,true,.center)
        if window?.firstResponder === self {accent.withAlphaComponent(0.4).setStroke();NSBezierPath(rect:bounds.insetBy(dx:2,dy:2)).stroke()}
    }
    override func rightMouseDown(with event:NSEvent){context?(self)}
    override func mouseDown(with event:NSEvent){
        guard isEnabled else{return};window?.makeFirstResponder(self)
        if event.clickCount==2 {set(defaultValue);return}
        let y=event.locationInWindow.y,initial=value
        isDragging=true
        while let e=window?.nextEvent(matching:[.leftMouseDragged,.leftMouseUp]) {if e.type == .leftMouseUp{break};let fine=event.modifierFlags.contains(.shift) ? 0.1:1.0;set(initial+Double(e.locationInWindow.y-y)*(maxValue-minValue)/150*fine)}
        isDragging=false;if !changeOnDrag{change?(value)}
    }
    override func scrollWheel(with event:NSEvent){set(value+Double(event.scrollingDeltaY)*(maxValue-minValue)/300)}
    override func keyDown(with event:NSEvent){if event.keyCode==123 || event.keyCode==125{set(value-(maxValue-minValue)/100)}else if event.keyCode==124 || event.keyCode==126{set(value+(maxValue-minValue)/100)}else{super.keyDown(with:event)}}
}
final class Wave:FlatView {
    var samples:[Float]=[]{didSet{cached=[];needsDisplay=true}}
    var accent=Skin.mint;var phase:Double=0{didSet{needsDisplay=true}};var level:Float=0
    var start:Double=0,length:Double=1,stretch:Double=1;var reverse=false,editable=false
    var change:((Double,Double,Bool)->Void)?;var direction:((Bool)->Void)?;var begin:(()->Void)?
    var origin:Double=0,span:Double=0;var dragging=false,selected=1;var dragSpan:Double=0,dragOrigin:Double=0
    private var cached:[(Float,Float)]=[];private var cacheWidth=0;private var cacheSpan:Double=0,cacheOrigin:Double=0
    override var acceptsFirstResponder:Bool{editable}
    var duration:Double{max(1.0/48000,Double(samples.count)/48000)}
    var fitSpan:Double{max(1,start+length)*1.12};var viewSpan:Double{dragging ? dragSpan:span==0 ? fitSpan:min(span,fitSpan)};var viewOrigin:Double{dragging ? dragOrigin:origin}
    var plotWidth:CGFloat{max(1,bounds.width-24)}
    func endpoint(_ end:Bool)->Double{start+((end != reverse) ? length:0)}
    func x(_ fraction:Double)->CGFloat{12+CGFloat((fraction-viewOrigin)/viewSpan)*plotWidth}
    func configure(_ layer:Layer){samples=layer.left;start=layer.start;length=layer.length;stretch=layer.playbackTime;reverse=layer.reverse;setAccessibilityElement(true);setAccessibilityRole(.image);setAccessibilityLabel("Loop waveform, Start and End grips")}
    override func draw(_ dirtyRect:NSRect){super.draw(dirtyRect);let width=max(1,Int(plotWidth)),mid=bounds.height/2
        if editable {accent.withAlphaComponent(0.085).setFill();NSRect(x:x(start),y:0,width:x(start+length)-x(start),height:bounds.height).fill()}
        Skin.line.withAlphaComponent(0.6).setStroke();let grid=NSBezierPath();for px in stride(from:CGFloat(12),to:bounds.width-12,by:32){grid.move(to:NSPoint(x:px,y:0));grid.line(to:NSPoint(x:px,y:bounds.height))};grid.stroke()
        if cached.count != width || cacheSpan != viewSpan || cacheOrigin != viewOrigin {cached=[(Float,Float)](repeating:(0,0),count:width);cacheWidth=width;cacheSpan=viewSpan;cacheOrigin=viewOrigin;for j in 0..<width{let first=min(samples.count,max(0,Int((viewOrigin+Double(j)*viewSpan/Double(width))*Double(samples.count))));let last=min(samples.count,max(first,Int((viewOrigin+Double(j+1)*viewSpan/Double(width))*Double(samples.count))));if first<last{for i in first..<last{cached[j].0=min(cached[j].0,samples[i]);cached[j].1=max(cached[j].1,samples[i])}}}}
        let peak=cached.reduce(Float(0)){max($0,abs($1.0),abs($1.1))};let gain:CGFloat=peak>0 ? min(1000000,0.9/CGFloat(peak)):1
        let selectedPath=NSBezierPath(),outside=NSBezierPath();for j in 0..<width{let px=CGFloat(j)+12;let pos=viewOrigin+(Double(j)+0.5)*viewSpan/Double(width);let path=(!editable || pos>=start&&pos<=start+length) ? selectedPath:outside;let top=mid-max(0.25,CGFloat(cached[j].1)*gain*bounds.height*0.42),bottom=mid-min(-0.25,CGFloat(cached[j].0)*gain*bounds.height*0.42);path.move(to:NSPoint(x:px,y:top));path.line(to:NSPoint(x:px,y:bottom))};accent.setStroke();selectedPath.lineWidth=1.2;selectedPath.stroke();Skin.line.withAlphaComponent(0.42).setStroke();outside.stroke()
        if !samples.isEmpty{let cursor=NSBezierPath();let p=editable ? start+length*(reverse ? 1-phase:phase):phase;cursor.move(to:NSPoint(x:x(p),y:7));cursor.line(to:NSPoint(x:x(p),y:bounds.height-7));Skin.paper.withAlphaComponent(0.7).setStroke();cursor.stroke()}
        if editable && !samples.isEmpty {for end in [false,true]{let px=x(endpoint(end));guard px>(-18),px<bounds.width+18 else{continue};let inwardRight=end ? endpoint(false)>=endpoint(true):endpoint(true)>=endpoint(false);let left=inwardRight ? px:px-16,top:CGFloat=end ? bounds.height-18:2;let active=window?.firstResponder===self && selected==(end ? 2:1);let color=active ? Skin.paper:accent;color.setStroke();let line=NSBezierPath();line.move(to:NSPoint(x:px,y:3));line.line(to:NSPoint(x:px,y:bounds.height-3));line.lineWidth=2;line.stroke();color.setFill();NSBezierPath(roundedRect:NSRect(x:left,y:top,width:16,height:16),xRadius:5,yRadius:5).fill();Skin.ink.setFill();if end{NSRect(x:left+5,y:top+5,width:6,height:6).fill()}else{let tri=NSBezierPath();tri.move(to:NSPoint(x:left+(reverse ? 5:11),y:top+8));tri.line(to:NSPoint(x:left+(reverse ? 11:5),y:top+4));tri.line(to:NSPoint(x:left+(reverse ? 11:5),y:top+12));tri.close();tri.fill()}}}
        if !editable{for j in 0..<34{(Float(j)/34<level ? (j>29 ? Skin.red:accent):Skin.line).setFill();NSRect(x:bounds.width-12-CGFloat(j)*7,y:bounds.height-12,width:4,height:4).fill()}}
    }
    func apply(_ handle:Int,_ value:Double,_ fixed:Double,_ commit:Bool){let minimum=max(1.0/(duration*48000),0.001/(duration*stretch)),maximum=max(300,duration*stretch)/(duration*stretch);let v=max(0,min(fixed+maximum,value));var a=handle==1 ? v:fixed,b=handle==2 ? v:fixed;var rev=a>b;if abs(b-a)<minimum{rev=reverse;if handle==1{a=b+(rev ? minimum:-minimum)}else{b=a+(rev ? -minimum:minimum)};if min(a,b)<0{a=rev ? minimum:0;b=rev ? 0:minimum}};reverse=rev;start=min(a,b);length=abs(b-a);direction?(rev);change?(start,length,commit);cached=[];needsDisplay=true}
    override func mouseDown(with event:NSEvent){guard editable,!samples.isEmpty else{return};window?.makeFirstResponder(self);if event.clickCount==2{span=0;origin=0;cached=[];needsDisplay=true;return};let p=convert(event.locationInWindow,from:nil);let a=x(endpoint(false)),b=x(endpoint(true));guard min(abs(p.x-a),abs(p.x-b))<12 else{return};selected=abs(p.x-a)<abs(p.x-b) ? 1:2;let initialStart=start,initialLength=length,initialReverse=reverse;let fixed=endpoint(selected==1);let initial=endpoint(selected==2),dragSpan=viewSpan;begin?();self.dragSpan=dragSpan;self.dragOrigin=origin;dragging=true
        while let e=window?.nextEvent(matching:[.leftMouseDragged,.leftMouseUp,.keyDown]){if e.type == .keyDown&&e.keyCode==53{reverse=initialReverse;start=initialStart;length=initialLength;direction?(reverse);change?(start,length,true);needsDisplay=true;break};if e.type == .leftMouseUp{change?(start,length,true);break};if e.type == .leftMouseDragged{let q=convert(e.locationInWindow,from:nil);let value=initial+Double(q.x-p.x)*dragSpan/Double(plotWidth);apply(selected,value,fixed,false)}};dragging=false;cached=[];needsDisplay=true
    }
    override func scrollWheel(with event:NSEvent){guard editable,!dragging else{return};let old=viewSpan;let delta=Double(event.scrollingDeltaY)/10;if event.modifierFlags.contains(.shift){span=old;origin=max(0,min(max(0,fitSpan-old),origin-delta*old*0.15))}else{let p=convert(event.locationInWindow,from:nil);let fraction=max(0,min(1,Double((p.x-12)/plotWidth)));let anchor=origin+fraction*old;span=max(min(fitSpan,32/Double(max(1,samples.count))),min(fitSpan,old*pow(1.4,-delta)));origin=max(0,min(max(0,fitSpan-span),anchor-fraction*span))};cached=[];needsDisplay=true}
    override func keyDown(with event:NSEvent){if event.charactersIgnoringModifiers=="s"{selected=1;needsDisplay=true;return};if event.charactersIgnoringModifiers=="e"{selected=2;needsDisplay=true;return};if [123,124,115,119].contains(event.keyCode){begin?();let step=(event.modifierFlags.contains(.shift) ? 0.001:0.01)/duration;let current=endpoint(selected==2);let value=event.keyCode==115 ? 0:event.keyCode==119 ? 1:current+(event.keyCode==123 ? -step:step);apply(selected,value,endpoint(selected==1),true)}else{super.keyDown(with:event)}}
}
final class MenuAction:NSMenuItem {let run:()->Void;init(_ title:String,_ run:@escaping()->Void){self.run=run;super.init(title:title,action:#selector(fire),keyEquivalent:"");target=self};required init(coder:NSCoder){fatalError()};@objc func fire(){run()}}
final class LayerCard:FlatView {
    weak var app:App?;let bank:Int,index:Int;var expanded:Bool;var destructive:Bool
    let title=NSTextField(labelWithString:"");let editPad:Pad,menuPad:Pad;let wave=Wave();var dials:[Dial]=[]
    init(_ app:App,_ bank:Int,_ index:Int,_ expanded:Bool){self.app=app;self.bank=bank;self.index=index;self.expanded=expanded;destructive=app.model.banks[bank].destructive;let accent=bank==0 ? Skin.mint:Skin.gold;editPad=Pad(expanded ? "EDIT ▴":"EDIT ▾",accent);menuPad=Pad("⋯",accent);super.init(frame:.zero);fill=destructive ? Skin.ink:Skin.panel;radius=10
        let l=app.model.banks[bank].layers[index];title.stringValue=String(format:"%02d  %@",index+1,l.name);title.font = .systemFont(ofSize:11);title.textColor=accent;title.lineBreakMode = .byTruncatingTail
        for v in [title,editPad,menuPad,wave]{addSubview(v);v.isHidden=destructive};editPad.run={[weak app] in guard let app=app else{return};app.studio.expanded["\(bank).\(index)"] = !expanded;app.studio.rebuildCards()};menuPad.run={[weak self] in guard let self=self else{return};self.app?.studio.layerMenu(bank,index,self.menuPad)};menuPad.lit=l.mute||l.solo
        wave.accent=accent;wave.editable=true;wave.configure(l);wireWave(wave,app,bank,index)
        let names=["STRETCH","PITCH","FILTER","LEVEL","PAN"],values=[l.playbackTime,l.playbackPitch,log(l.cutoff/40)/log(500),Double(l.gain),Double(l.pan)],mins=[0.5,-12,0,0,-1],maxs=[2,12,1,1.5,1],defaults=[1,0,1,1,0]
        for i in 0..<5 {let dial=Dial(names[i],values[i],mins[i],maxs[i],accent,{v in switch i{case 0:return String(format:"%.2f×",v);case 1:return String(format:"%+.1f st",v);case 2:let hz=40*pow(500,v);return hz>=1000 ? String(format:"%.1fk",hz/1000):String(format:"%.0f Hz",hz);case 3:return String(format:"%.0f%%",v*100);default:return abs(v)<0.001 ? "C":String(format:"%.0f %@",abs(v)*100,v<0 ? "L":"R")}}){[weak app] v in app?.edit(bank,index,history:false){l in switch i{case 0:l.setStretch(v);case 1:l.setPitch(v);case 2:l.cutoff=40*pow(500,v);case 3:l.gain=Float(v);default:l.pan=Float(v)}}};dial.defaultValue=Double(defaults[i]);dial.changeOnDrag=i>1 || l.liveMode || l.playback>0;app.studio.register(dial,"\(bank==0 ? "A":"B").Layer.\(index).\(names[i])");dials.append(dial);addSubview(dial);dial.isHidden = !expanded && !destructive}
    }
    required init?(coder:NSCoder){fatalError()}
    override func draw(_ rect:NSRect){super.draw(rect);if !destructive{(bank==0 ? Skin.mint:Skin.gold).setFill();NSRect(x:0,y:0,width:3,height:bounds.height).fill()}}
    override func layout(){super.layout();title.frame=NSRect(x:10,y:10,width:max(100,bounds.width-130),height:22);editPad.frame=NSRect(x:167,y:4,width:64,height:28);menuPad.frame=NSRect(x:237,y:4,width:36,height:28);wave.frame=NSRect(x:10,y:41,width:bounds.width-20,height:80);let width=(bounds.width-16)/5;let offset=destructive ? (bounds.width-width*5)/2:8;for(i,d)in dials.enumerated(){d.frame=NSRect(x:offset+CGFloat(i)*width,y:destructive ? 0:132,width:width,height:126)}}
    func syncDials(){guard let l=app?.model.banks[bank].layers[safe:index]else{return};let values=[l.playbackTime,l.playbackPitch,log(l.cutoff/40)/log(500),Double(l.gain),Double(l.pan)];for i in dials.indices{dials[i].value=values[i]}}
}
func wireWave(_ wave:Wave,_ app:App,_ bank:Int,_ index:Int){
    var baseline=app.model.banks[bank].layers[index]
    wave.begin={[weak app] in guard let app=app,let l=app.model.banks[bank].layers[safe:index]else{return};baseline=l;app.model.checkpoint(bank)}
    wave.direction={[weak app]v in guard let app=app,app.model.banks[bank].layers.indices.contains(index)else{return};app.model.banks[bank].layers[index].reverse=v}
    wave.change={[weak app]start,length,commit in guard let app=app,app.model.banks[bank].layers.indices.contains(index)else{return};app.model.banks[bank].layers[index].start=start;app.model.banks[bank].layers[index].length=length;if commit{app.model.updateLayer(bank,index,baseline,app.model.banks[bank].layers[index])}}
}
extension Array {subscript(safe index:Int)->Element?{indices.contains(index) ? self[index]:nil}}
final class LoopFolder:Pad,NSFilePromiseProviderDelegate,NSDraggingSource {
    weak var owner:App?
    var index=0
    override func mouseDown(with event:NSEvent){
        while let next=window?.nextEvent(matching:[.leftMouseDragged,.leftMouseUp]){
            if next.type == .leftMouseUp {owner?.export(index);return}
            let a=event.locationInWindow,b=next.locationInWindow
            if hypot(a.x-b.x,a.y-b.y)<4 {continue}
            let promise=NSFilePromiseProvider(fileType:"com.microsoft.waveform-audio",delegate:self)
            let item=NSDraggingItem(pasteboardWriter:promise)
            item.setDraggingFrame(bounds,contents:NSImage(systemSymbolName:"folder",accessibilityDescription:"WAV"))
            beginDraggingSession(with:[item],event:next,source:self)
            return
        }
    }
    func draggingSession(_ session:NSDraggingSession,sourceOperationMaskFor context:NSDraggingContext)->NSDragOperation{.copy}
    func filePromiseProvider(_ provider:NSFilePromiseProvider,fileNameForType type:String)->String{
        "Agent-Looper-\(index==0 ? "A":"B")-\(Int(Date().timeIntervalSince1970*1000)).wav"
    }
    func filePromiseProvider(_ provider:NSFilePromiseProvider,writePromiseTo url:URL,completionHandler: @escaping (Error?)->Void){
        DispatchQueue.main.async {
            guard let app=self.owner else{completionHandler(AppError("Looper closed"));return}
            app.export(self.index,to:url,done:completionHandler)
        }
    }
}
final class BankSurface:FlatView {
    let folder=LoopFolder("📁",Skin.mint)
    weak var studio:StudioSurface?;let bank:Int;let title:Pad,clock:NSTextField,menuPad:Pad,warp:Pad,inlineEdit:Pad,monitor:Pad,restart:Pad;let scope=Wave();let inlineWave=Wave();let scroll=NSScrollView(),document=FlatView();var pads:[Pad]=[],cards:[LayerCard]=[];var scopeVersion = -1
    init(_ studio:StudioSurface,_ bank:Int){self.studio=studio;self.bank=bank;let accent=bank==0 ? Skin.mint:Skin.gold;title=Pad("\(bank==0 ? "A":"B") / DESTRUCT",accent);title.labelOnly=true;clock=NSTextField(labelWithString:"0.000 s");clock.textColor=accent;clock.font = .monospacedSystemFont(ofSize:20,weight:.regular);clock.alignment = .right;menuPad=Pad("⋯",accent);warp=Pad("WARP",accent);inlineEdit=Pad("EDIT",accent);monitor=HeadphonePad("",accent);restart=RestartPad("",accent)
        super.init(frame:.zero);for v in [title,clock,menuPad,warp,inlineEdit,monitor,restart,scope,inlineWave,scroll]{addSubview(v)};title.run={[weak studio]in studio?.select(bank)};menuPad.run={[weak self]in guard let self=self else{return};self.studio?.bankMenu(bank,self.menuPad)};warp.run={[weak studio]in guard let app=studio?.app else{return};app.model.set(bank,5,app.model.get(bank,5)>0 ? 0:1);app.refresh()};inlineEdit.run={[weak self]in guard let self=self else{return};self.studio?.layerMenu(bank,0,self.inlineEdit)};monitor.run={[weak studio]in guard let app=studio?.app else{return};app.model.set(0,20,app.model.get(0,20)>0 ? 0:1)};monitor.toolTip="Input monitoring";monitor.setAccessibilityLabel("Input monitoring")
        folder.owner=studio.app;folder.index=bank;folder.toolTip="Drag WAV to Finder or click to export";folder.run={[weak studio] in studio?.app?.export(bank)};addSubview(folder)
        restart.run={[weak studio]in guard let app=studio?.app else{return};studio?.select(bank);do{try app.model.command(bank,7);app.refresh()}catch{app.report(error)}};restart.toolTip="Return to start without changing Play/Stop";restart.setAccessibilityLabel("Return to start");studio.register(restart,"\(bank==0 ? "A":"B").Restart")
        scope.accent=accent;inlineWave.accent=accent;inlineWave.editable=true
        for i in 0..<4{let pad=Pad(["● REC","+ DUB","▶ PLAY","↶ UNDO"][i],i==0 ? Skin.red:accent){[weak studio]in guard let app=studio?.app else{return};studio?.select(bank);switch i{case 0:app.capture(bank,false);case 1:app.capture(bank,true);case 2:app.toggle(bank);default:app.model.undo(bank);app.refresh()}};pads.append(pad);addSubview(pad);studio.register(pad,"\(bank==0 ? "A":"B").\(["Record","Overdub","PlayStop","Undo"][i])")}
        scroll.drawsBackground=false;scroll.hasVerticalScroller=true;scroll.scrollerStyle = .overlay;scroll.documentView=document
    }
    required init?(coder:NSCoder){fatalError()}
    func rebuild(){guard let app=studio?.app else{return};for c in cards{c.removeFromSuperview()};cards=[];let b=app.model.banks[bank];scope.isHidden=b.destructive;inlineWave.isHidden = !b.destructive;warp.isHidden=b.destructive;inlineEdit.isHidden = !b.destructive||b.layers.isEmpty;monitor.isHidden=bank != 0
        for i in b.layers.indices{let card=LayerCard(app,bank,i,studio?.expanded["\(bank).\(i)"] ?? false);cards.append(card);document.addSubview(card)}
        scopeVersion = -1;scope.samples=[];if let layer=b.layers.first{inlineWave.configure(layer);wireWave(inlineWave,app,bank,0)}else{inlineWave.samples=[]};needsLayout=true
    }
    override func layout(){super.layout();let w=bounds.width;title.frame=NSRect(x:0,y:0,width:120,height:32);let chip:CGFloat=(!warp.isHidden || !inlineEdit.isHidden) ? 66:0;warp.frame=NSRect(x:w-66,y:0,width:66,height:30);inlineEdit.frame=warp.frame;menuPad.frame=NSRect(x:w-chip-42,y:0,width:42,height:30);clock.frame=NSRect(x:w-chip-154,y:5,width:112,height:26);monitor.frame=NSRect(x:max(118,clock.frame.minX-84),y:0,width:36,height:30);restart.frame=NSRect(x:max(118,clock.frame.minX-42),y:0,width:34,height:30);folder.frame=NSRect(x:clock.frame.minX-(bank==0 ? 124:82),y:0,width:34,height:30);let extra=max(0,min(200,bounds.height-362));scope.frame=NSRect(x:0,y:36,width:w,height:96+extra);inlineWave.frame=scope.frame;for(i,p)in pads.enumerated(){let slot=studio?.single==true ? i:(bank==0 ? [0,1,3,2][i]:[1,2,0,3][i]);p.frame=NSRect(x:CGFloat(slot)*w/4+3,y:141+extra,width:w/4-6,height:56)};scroll.frame=NSRect(x:0,y:204+extra,width:w,height:max(0,bounds.height-204-extra));var y:CGFloat=4;let width=max(1,scroll.contentSize.width-14);for c in cards{c.frame=NSRect(x:0,y:y,width:width,height:c.destructive ? 132:c.expanded ? 266:134);y+=c.frame.height+9};document.frame=NSRect(x:0,y:0,width:scroll.contentSize.width,height:max(y,scroll.contentSize.height))}
}
final class StudioSurface:FlatView {
    weak var app:App?;let brand=BrandView();let menuPad=Pad("MENU",Skin.mint),audioPad=Pad("AUDIO  ▾",Skin.mint),fxPad=Pad("FX",Skin.mint),tempoPad=Pad("120 BPM",Skin.mint),exitPad=Pad("EXIT FULLSCREEN · ESC",Skin.mint)
    let linkPad=Pad("🔓",Skin.mint)
    let audioPanel=FlatView();var banks:[BankSurface]=[];var fxPage:FXPage?
    var audioOpen=false,fxOpen=false,single=true,active=0;var expanded:[String:Bool]=[:]
    var audioControls:[NSView]=[];let inputScroll=NSScrollView(),inputDocument=FlatView();var inputPads:[Pad]=[];var masterDial:Dial?;var status:NSTextField
    var midiWindow:NSWindow?;var performanceBar:PerformanceBar!
    init(_ app:App){self.app=app;status=app.status;super.init(frame:.zero);for v in [brand,menuPad,audioPad,fxPad,tempoPad,exitPad,audioPanel,status]{addSubview(v)};audioPanel.fill=Skin.panel;audioPanel.radius=12;status.font = .systemFont(ofSize:11);status.textColor=Skin.muted;status.lineBreakMode = .byTruncatingTail
        menuPad.run={[weak self]in guard let self=self else{return};self.mainMenu(self.menuPad)};audioPad.run={[weak self]in self?.toggleAudio()};fxPad.run={[weak self]in self?.toggleFX()};tempoPad.run={[weak self]in guard let self=self else{return};self.popup(self.timingMenu(),self.tempoPad)};exitPad.run={[weak app]in app?.window.toggleFullScreen(nil)}
        addSubview(linkPad);linkPad.toolTip="Link A + B play / stop";linkPad.run={[weak self] in guard let s=self else{return};s.linkPad.lit.toggle();s.linkPad.title=s.linkPad.lit ? "🔒":"🔓";s.tick()}
        for k in 0..<2{let bank=BankSurface(self,k);banks.append(bank);addSubview(bank)};let fx=FXPage(app);fxPage=fx;addSubview(fx);makeAudio();syncSettings();select(0);performanceBar=PerformanceBar(self);addSubview(performanceBar)
    }
    required init?(coder:NSCoder){fatalError()}
    override func layout(){super.layout();let w=bounds.width-48;brand.frame=NSRect(x:24,y:29,width:w-410,height:50);let x=bounds.width-418;menuPad.frame=NSRect(x:x,y:28,width:100,height:34);audioPad.frame=NSRect(x:x+110,y:28,width:100,height:34);fxPad.frame=NSRect(x:x+220,y:28,width:64,height:34);tempoPad.frame=NSRect(x:x+294,y:28,width:100,height:34)
        exitPad.isHidden = !(window?.styleMask.contains(.fullScreen) ?? false);exitPad.frame=NSRect(x:bounds.width-225,y:70,width:200,height:32)
        let audioHeight:CGFloat=audioOpen ? 190:0;audioPanel.isHidden = !audioOpen;audioPanel.frame=NSRect(x:24,y:116,width:w,height:audioHeight);if audioOpen{layoutAudio()};let top:CGFloat=116+audioHeight;let height=max(200,bounds.height-top-94);let bw=single ? w:(w-46)/2;linkPad.isHidden=single||fxOpen;linkPad.frame=NSRect(x:24+bw+6,y:top+153+max(0,min(200,height-362)),width:34,height:32)
        banks[0].isHidden=fxOpen;banks[1].isHidden=fxOpen||single;banks[0].frame=NSRect(x:24,y:top,width:bw,height:height);banks[1].frame=NSRect(x:24+bw+46,y:top,width:bw,height:height);fxPage?.isHidden = !fxOpen;fxPage?.frame=NSRect(x:24,y:top,width:w,height:height);performanceBar?.frame=NSRect(x:24,y:bounds.height-82,width:w,height:52);status.frame=NSRect(x:24,y:bounds.height-25,width:w,height:20);for b in banks{b.needsLayout=true};fxPage?.needsLayout=true
    }
    func select(_ k:Int){guard !single||k==0 else{return};active=k;for i in 0..<2{banks[i].title.lit=i==k}}
    func toggleAudio(){audioOpen.toggle();audioPad.title=audioOpen ? "AUDIO  ▴":"AUDIO  ▾";audioPad.lit=audioOpen;if audioOpen{makeAudio()};needsLayout=true}
    func toggleFX(){fxOpen.toggle();fxPad.lit=fxOpen;if fxOpen{fxPage?.rebuild()};needsLayout=true}
    func setSingle(_ value:Bool){app?.model.single=value;single=value;if value{select(0);fxPage?.sendBank=0};app?.refresh();fxPage?.rebuild();needsLayout=true}
    func rebuildCards(){guard let app=app else{return};app.model.lock.lock();defer{app.model.lock.unlock()};single=app.model.single;for b in banks{b.rebuild()};tick();needsLayout=true}
    func syncSettings(){guard let m=app?.model else{return};tempoPad.title=String(format:"%.0f BPM",m.bpm);masterDial?.value=Double(m.banks[0].volume)*100;fxPage?.syncDials()}
    func syncLayerDials(){for b in banks{for c in b.cards{c.syncDials()}}}
    func tick(){guard let app=app else{return};let m=app.model;performanceBar?.tick();fxPage?.syncDials();syncModDials(self);tempoPad.title=String(format:"%.0f BPM",m.bpm)
        for k in 0..<2{let b=m.banks[k],v=banks[k];let rec=m.get(k,13)>0,waiting=m.get(k,14)>0,counting=m.get(k,15)>0&&m.countIn>0&&m.get(-1,8)>=m.get(k,28),armed=m.get(k,15)>0||m.get(k,27)>0;v.title.title="\(k==0 ? "A":"B") / \(b.destructive ? "DESTRUCT":"LOOPER")";if waiting {v.clock.stringValue="WAIT INPUT"}
        else if counting {
            let beat:Double=11520000.0/m.bpm/Double(m.unit)
            let remaining=Int(ceil((m.get(k,16)-m.get(-1,8))/beat))
            v.clock.stringValue="COUNT "+String(max(1,remaining))
        } else if armed {v.clock.stringValue="ARMED"}
        else if rec {v.clock.stringValue="REC"}
        else if m.get(k,21)>0 {v.clock.stringValue="ARMED"}
        else {v.clock.stringValue=String(format:"%.3f s",Double(b.frames)/48000)}
        v.pads[0].title=waiting ? "ARMED":armed ? "CANCEL":rec ? "■ FINISH":"● REC";v.pads[0].lit=rec;v.pads[1].lit=rec&&m.get(k,29)>0;v.pads[2].title=(!single && linkPad.lit) ? (m.banks.allSatisfy{$0.playing} ? "Ⅱ BOTH":"▶ BOTH"):m.get(k,21)>0 ? "CANCEL":b.playing ? "Ⅱ STOP":"▶ PLAY";v.pads[2].lit=b.playing;v.warp.lit=b.warp||m.get(k,25)>0;v.warp.title=m.get(k,25)>0 ? "ARMED":"WARP";v.monitor.lit=m.get(0,20)>0
            let phase=b.frames>0 ? Double(b.position)/Double(b.frames):0;v.scope.phase=phase;v.scope.level=m.inputPeak;v.inlineWave.phase=phase
            let frame=m.get(k,22)
            for card in v.cards{let frames=max(1,m.layerGet(k,card.index,14)),offset=m.layerGet(k,card.index,12);let local=(frame-offset).truncatingRemainder(dividingBy:frames);card.wave.phase=b.warp ? phase:(local+frames).truncatingRemainder(dividingBy:frames)/frames}
            if !b.destructive,!b.layers.isEmpty{let version=Int(m.layerGet(k,0,16));if version != v.scopeVersion{var peaks=[Float](repeating:0,count:2048);peaks.withUnsafeMutableBufferPointer{al_peaks(m.handle,Int32(k),0,$0.baseAddress,2048)};v.scope.samples=peaks.flatMap{[-$0,$0]};v.scopeVersion=version}}
        }
    }
    func register(_ pad:Pad,_ key:String){pad.context={[weak self]anchor in self?.midiMenu(key,anchor)};pad.toolTip="Right-click for MIDI Learn"}
    func register(_ dial:Dial,_ key:String){dial.context={[weak self]anchor in self?.midiMenu(key,anchor)};dial.toolTip="Drag an LFO here to link; right-click for MIDI CC Learn";dial.registerForDraggedTypes([lfoDragType]);if let model=app?.model,let(t,a)=model.performanceTarget(key){let old=dial.change;dial.change={[weak dial,weak model]v in if let model=model,let d=dial{al_perf_touch(model.handle,t,a,Float((v-d.minValue)/(d.maxValue-d.minValue)))};old?(v)};dial.performanceDrop={[weak model]slot in if let model=model{_ = al_mod_assign(model.handle,Int32(slot),t,a)}};dial.performanceRead={[weak model]in guard let model=model else{return 0};return Double(al_perf_value(model.handle,t,a))}}}
    func midiMenu(_ key:String,_ anchor:NSView){let m=menu();item(m,key.contains("FX.")||key.contains(".Layer.")||key=="MASTER" ? "MIDI CC Learn":"MIDI Learn"){[weak app]in app?.midi.learn(key)};item(m,"Clear MIDI"){[weak app]in app?.midi.clear(key)};popup(m,anchor)}
    func makeAudio(){guard let app=app else{return};for v in audioControls{v.removeFromSuperview()};audioControls=[];for p in inputPads{p.removeFromSuperview()};inputPads=[]
        func add(_ v:NSView){audioPanel.addSubview(v);audioControls.append(v)}
        for name in ["INPUTS","DRIVER","OUTPUT"]{let l=NSTextField(labelWithString:name);l.font = .systemFont(ofSize:11);l.textColor=Skin.muted;add(l)}
        inputScroll.drawsBackground=false;inputScroll.hasVerticalScroller=true;inputScroll.scrollerStyle = .overlay;inputScroll.documentView=inputDocument;inputDocument.fill=Skin.panel;add(inputScroll)
        let driver=Pad("Core Audio",Skin.mint);driver.run={[weak self,weak driver]in guard let self=self,let driver=driver else{return};let m=self.menu();self.item(m,"Core Audio",checked:true){};self.popup(m,driver)};add(driver)
        let output=Pad((app.model.output?.name ?? "Choose output")+"  ▾",Skin.mint);output.run={[weak self,weak output]in guard let self=self,let output=output,let app=self.app else{return};let m=self.menu();for choice in Hardware.outputs(){self.item(m,choice.name,checked:app.model.output==choice){[weak app]in app?.model.output=choice;app?.reconfigureAudio()}};self.popup(m,output)};add(output)
        let enable=Pad(app.model.running ? "AUDIO ACTIVE":"ENABLE AUDIO",Skin.mint){[weak app]in app?.enableAudio()};enable.lit=app.model.running;add(enable)
        let master=Dial("MASTER",Double(app.model.banks[0].volume)*100,0,100,Skin.mint,{String(format:"%.0f%%",$0)}){[weak app]v in for k in 0..<2{app?.model.set(k,3,v/100)}};master.defaultValue=100;register(master,"MASTER");masterDial=master;add(master)
        let choices=Hardware.inputs();for choice in choices{let selected=app.model.inputs.contains(choice);let pad=Pad((selected ? "✓  ":"    ")+choice.name,Skin.mint);pad.lit=selected;pad.run={[weak app]in guard let app=app else{return};if let i=app.model.inputs.firstIndex(of:choice){app.model.inputs.remove(at:i)}else{app.model.inputs.removeAll{$0.device==choice.device && $0.isDesktop==choice.isDesktop && ([$0.left,$0.right].contains(choice.left)||[$0.left,$0.right].contains(choice.right))};app.model.inputs.append(choice)};app.reconfigureAudio()};inputPads.append(pad);inputDocument.addSubview(pad)};needsLayout=true
    }
    func layoutAudio(){let w=audioPanel.bounds.width,left=w*0.48,center=w*0.32;let frames=[NSRect(x:14,y:9,width:left-28,height:20),NSRect(x:left,y:9,width:center-12,height:20),NSRect(x:left,y:75,width:center-12,height:20),NSRect(x:14,y:32,width:left-28,height:144),NSRect(x:left,y:34,width:center-12,height:34),NSRect(x:left,y:99,width:center-12,height:34),NSRect(x:left,y:144,width:150,height:30),NSRect(x:left+center,y:6,width:w-left-center-14,height:150)];for i in audioControls.indices{audioControls[i].frame=frames[i]};let width=inputScroll.contentSize.width;for(i,p)in inputPads.enumerated(){p.frame=NSRect(x:0,y:CGFloat(i)*28,width:width,height:26)};inputDocument.frame=NSRect(x:0,y:0,width:width,height:max(inputScroll.contentSize.height,CGFloat(inputPads.count)*28))}
    func menu()->NSMenu{let m=NSMenu();m.autoenablesItems=false;return m}
    @discardableResult func item(_ m:NSMenu,_ title:String,checked:Bool=false,_ run:@escaping()->Void)->NSMenuItem{let item=MenuAction(title,run);item.state=checked ? .on:.off;m.addItem(item);return item}
    func submenu(_ m:NSMenu,_ title:String)->NSMenu{let i=NSMenuItem(title:title,action:nil,keyEquivalent:"");let sub=menu();i.submenu=sub;m.addItem(i);return sub}
    func popup(_ m:NSMenu,_ anchor:NSView){m.popUp(positioning:nil,at:NSPoint(x:0,y:anchor.bounds.height),in:anchor)}
    func number(_ title:String,_ value:Double,_ min:Double,_ max:Double,_ set:@escaping(Double)->Void){let alert=NSAlert();alert.messageText=title;alert.addButton(withTitle:"SET");alert.addButton(withTitle:"Cancel");let input=NSTextField(string:String(format:"%.3f",value));input.frame=NSRect(x:0,y:0,width:205,height:28);let formatter=NumberFormatter();formatter.numberStyle = .decimal;formatter.minimum=NSNumber(value:min);formatter.maximum=NSNumber(value:max);input.formatter=formatter;alert.accessoryView=input;alert.window.initialFirstResponder=input;if alert.runModal() == .alertFirstButtonReturn,let v=Double(input.stringValue),v.isFinite,v>=min,v<=max{set(v)}}
    func timingMenu()->NSMenu{let m=menu();guard let app=app else{return m};item(m,String(format:"Tempo · %.1f BPM",app.model.bpm)){[weak self,weak app]in guard let self=self,let app=app else{return};self.number("Tempo",app.model.bpm,20,300){app.model.bpm=$0;self.syncSettings()}};let signature=submenu(m,"Time signature");for pair in [(2,4),(3,4),(4,4),(5,4),(6,8),(7,8)]{item(signature,"\(pair.0)/\(pair.1)",checked:app.model.beats==pair.0&&app.model.unit==pair.1){[weak app]in app?.model.beats=pair.0;app?.model.unit=pair.1}};let count=submenu(m,"Count-in");for i in 0..<3{item(count,i==0 ? "Off":"\(i) measure\(i==1 ? "":"s")",checked:app.model.countIn==i){[weak app]in app?.model.countIn=i}};item(m,"Recording click",checked:app.model.metronome){[weak app]in guard let app=app else{return};app.model.metronome.toggle()};return m}
    func channels(_ m:NSMenu,_ k:Int,_ field:Int,_ title:String){
        guard let app=app else{return}
        let choices=submenu(m,title)
        for (label,v) in [("Stereo",0.0),("Mono",1.0)]{
            item(choices,label,checked:app.model.get(k,field)==v){[weak app] in app?.model.set(k,field,v);app?.refresh()}
        }
    }
    func mainMenu(_ anchor:NSView){guard let app=app else{return};let m=menu(),files=submenu(m,"Files · \(active==0 ? "A":"B")");let theme=submenu(m,"Theme");for (name,studio) in [("Blueprint",false),("Studio",true)]{item(theme,name,checked:Skin.studio==studio){[weak self] in Skin.studio=studio;UserDefaults.standard.set(studio,forKey:"StudioPalette");if let view=self{Skin.repaint(view)}}};item(files,"Import audio / video…"){[weak self,weak app]in app?.importAudio(self?.active ?? 0)};channels(files,active,31,"Record channels");channels(files,active,32,"Export channels");item(files,"Export WAV"){[weak self,weak app]in app?.export(self?.active ?? 0)};files.addItem(.separator());item(files,"New project"){[weak app]in app?.newProject()};item(files,"Save as…"){[weak app]in _ = app?.saveProject(true)};item(files,"Save"){[weak app]in app?.save()};item(files,"Load project…"){[weak app]in app?.load()};let timing=NSMenuItem(title:"Timing",action:nil,keyEquivalent:"");timing.submenu=timingMenu();m.addItem(timing);let layout=submenu(m,"Layout");item(layout,"Single looper",checked:single){[weak self]in self?.setSingle(true)};item(layout,"Dual loopers",checked: !single){[weak self]in self?.setSingle(false)};item(layout,"Fullscreen · F11"){[weak app]in app?.window.toggleFullScreen(nil)};item(m,"Audio devices"){[weak self]in self?.toggleAudio()};item(m,"MIDI"){[weak self]in self?.midiDialog()};let fx=submenu(m,"Master FX");item(fx,"Show / hide page"){[weak self]in self?.toggleFX()};item(fx,"Reset defaults and tails"){[weak app]in guard let app=app else{return};al_fx_reset(app.model.handle);app.studio.fxPage?.rebuild()};popup(m,anchor)}
    func bankMenu(_ k:Int,_ anchor:NSView){guard let app=app else{return};select(k);let model=app.model,b=model.banks[k],m=menu();let record=submenu(m,"Recording"),mode=submenu(record,"Mode");channels(record,k,31,"Record channels");channels(m,k,32,"Export channels");for (title,value)in [("Layers",false),("Destructive",true)]{item(mode,title,checked:b.destructive==value){[weak app]in app?.model.set(k,4,value ? 1:0);app?.refresh()}};item(record,"Auto overdub",checked:b.automatic){[weak app]in guard let app=app else{return};app.model.set(k,10,b.automatic ? 0:1)};item(record,"Wait for input",checked:b.waitInput){[weak app]in app?.model.set(k,11,b.waitInput ? 0:1)};item(record,String(format:"Trigger · %.0f dBFS",b.triggerDb)){[weak self,weak app]in self?.number("Input trigger dBFS",b.triggerDb,-72,-6){app?.model.set(k,12,$0)}}
        let sync=submenu(m,"Sync / Warp"),length=submenu(sync,"Length");item(length,"Free",checked: !b.sync){[weak app]in app?.model.set(k,6,0)};for n in [1,2,4,8,16,32,64]{item(length,"\(n) measure\(n==1 ? "":"s")",checked:b.sync&&b.bars==n){[weak app]in app?.model.set(k,6,1);app?.model.set(k,7,Double(n))}};let start=submenu(sync,"Start");for(i,title)in ["Now","Measure",k==0 ? "B loop":"A loop"].enumerated(){item(start,title,checked:b.quantize==i){[weak app]in app?.model.set(k,8,Double(i))}};if !b.destructive{item(sync,"Warp layers",checked:b.warp){[weak app]in app?.model.set(k,5,b.warp ? 0:1);app?.refresh()}}
        let input=submenu(m,"Input");let peer=k==0 ? "B":"A";let inputNames:[String]=["Live","Looper \(peer) · pre-FX","Live + \(peer) · pre-FX","Looper \(peer) · post-FX","Live + \(peer) · post-FX","Self · post-FX (resample)","Live + self · post-FX","A+B · post-FX (resample)","Live + A+B · post-FX"];for (index,inputTitle) in inputNames.enumerated(){item(input,inputTitle,checked:b.inputMode==index){[weak app]in app?.model.set(k,9,Double(index))}.isEnabled = !single || !(1...4).contains(index)};item(input,"Audio devices"){[weak self]in self?.toggleAudio()};let history=submenu(m,"History");item(history,"Undo · \(Int(model.get(k,18)))"){[weak app]in app?.model.undo(k);app?.refresh()};item(history,"Redo · \(Int(model.get(k,19)))"){[weak app]in app?.model.undo(k,redo:true);app?.refresh()};item(history,"Clear looper"){[weak self]in self?.clear(k)};let feedback=submenu(m,"Overdub feedback");for percent in [0,25,50,75,90,95,100]{item(feedback,"\(percent)%",checked:abs(app.model.get(k,30)-Double(percent)/100)<0.001){app.model.set(k,30,Double(percent)/100)}};item(feedback,"Custom…"){[weak self]in self?.number("Overdub feedback (%)",app.model.get(k,30)*100,0,100){app.model.set(k,30,$0/100)}};popup(m,anchor)
    }
    func clear(_ k:Int){app?.model.clear(k);expanded=expanded.filter{!$0.key.hasPrefix("\(k).")};app?.refresh()}
    func layerMenu(_ k:Int,_ i:Int,_ anchor:NSView){guard let app=app,let l=app.model.banks[k].layers[safe:i]else{return};select(k);let m=menu(),playback=submenu(m,"Playback");item(playback,"Mute",checked:l.mute){[weak app]in app?.edit(k,i){$0.mute.toggle()};app?.refresh()};item(playback,"Solo",checked:l.solo){[weak app]in app?.edit(k,i){$0.solo.toggle()};app?.refresh()};item(playback,"Reverse",checked:l.reverse){[weak app]in app?.edit(k,i){$0.reverse.toggle()};app?.refresh()};let algorithm=submenu(playback,"Pitch / stretch");for(n,title)in ["R3 Live · Music","R3 Live · Formants","R3 Render · Music","R3 Render · Formants","Repitch · linked speed / pitch","Cyclic · S950-style"].enumerated(){item(algorithm,title,checked:(l.playback>0 ? l.playback+3:(l.liveMode ? 0:2)+(l.formants ? 1:0))==n){[weak app]in app?.edit(k,i){$0.setPlayback(n<4 ? 0:n-3);$0.liveMode=n<2;$0.formants=n%2==1};app?.refresh()}}
        item(playback,"Snap pitch to semitones",checked:l.snap){[weak app]in app?.edit(k,i){$0.snap.toggle();$0.pitch=$0.snapped($0.pitch)};app?.refresh()};if l.playback==2{item(playback,String(format:"D-time · %.1f ms…",l.cycle)){[weak self,weak app]in self?.number("Cyclic D-time (ms)",l.cycle,5,100){v in app?.edit(k,i){$0.cycle=v};app?.refresh()}}};let region=submenu(m,"Region");let duration=max(0.001,Double(l.left.count)/48000);item(region,"Start…"){[weak self,weak app]in self?.number("Start (seconds)",l.start*duration,0,max(0,duration-0.001)){v in app?.edit(k,i){$0.start=v/duration};app?.refresh()}};item(region,"Length…"){[weak self,weak app]in self?.number("Length (seconds)",l.length*duration*l.playbackTime,0.001,max(300,duration*l.playbackTime)){v in app?.edit(k,i){$0.length=v/(duration*l.playbackTime)};app?.refresh()}};item(region,"Half length"){[weak app]in app?.edit(k,i){$0.length=max(0.001/duration,$0.length/2)};app?.refresh()};item(region,"Double length"){[weak app]in app?.edit(k,i){$0.length=min(600/duration,$0.length*2)};app?.refresh()};item(region,"Full take"){[weak app]in app?.edit(k,i){$0.start=0;$0.length=1};app?.refresh()};item(m,"Truncate to selection"){[weak app]in guard let app=app else{return};app.model.layerSet(k,i,102,0);app.refresh();let error=app.model.nativeError();if !error.isEmpty{app.status.stringValue=error}};item(m,"Delete layer"){[weak app]in app?.model.layerSet(k,i,99,0);app?.refresh()};popup(m,anchor)
    }
    func midiDialog(){guard let app=app else{return};if let w=midiWindow,w.isVisible{w.makeKeyAndOrderFront(nil);return};let w=NSWindow(contentRect:NSRect(x:0,y:0,width:440,height:340),styleMask:[.titled,.closable],backing:.buffered,defer:false);w.isReleasedWhenClosed=false;w.title="Agent Looper / MIDI";let view=FlatView();w.contentView=view
        let input=Pad(app.midi.selectedName+"  ▾",Skin.mint);input.frame=NSRect(x:16,y:16,width:408,height:34);view.addSubview(input);input.run={[weak self,weak input]in guard let self=self,let input=input,let app=self.app else{return};let m=self.menu();let choices=[("OFF",Int32(-1)),("ALL INPUTS",Int32(-2))]+app.midi.names().enumerated().map({($0.element,Int32($0.offset))});for (name,id) in choices{self.item(m,name,checked:app.midi.selected==id){[weak app,weak input]in app?.midi.selected=id;app?.midi.connect();input?.title=name;app?.status.stringValue=app?.midi.message ?? ""}};self.popup(m,input)}
        let target=Pad("A.Record  ▾",Skin.mint);target.frame=NSRect(x:16,y:70,width:235,height:34);view.addSubview(target);var selected="A.Record";target.run={[weak self,weak target]in guard let self=self,let target=target,let app=self.app else{return};let m=self.menu();var keys=["MASTER","Automation.Record","Automation.Play"];for bank in ["A","B"]{for action in ["Record","Overdub","PlayStop","Restart","Undo","Redo","Clear","AutoOverdub"]{keys.append("\(bank).\(action)")}};keys+=(0..<48).map{"FX.\($0)"};keys += [0,2,5,18].map{"FX.B.\($0)"};for k in 0..<2{for i in app.model.banks[k].layers.indices{for name in ["STRETCH","PITCH","FILTER","LEVEL","PAN"]{keys.append("\(k==0 ? "A":"B").Layer.\(i).\(name)")}}};for key in keys{self.item(m,key,checked:key==selected){selected=key;target.title=key+"  ▾"}};self.popup(m,target)}
        let learn=Pad("LEARN",Skin.mint){[weak app]in app?.midi.learn(selected)};learn.frame=NSRect(x:263,y:70,width:77,height:34);view.addSubview(learn);let clear=Pad("CLEAR",Skin.mint){[weak app]in app?.midi.clear(selected)};clear.frame=NSRect(x:348,y:70,width:76,height:34);view.addSubview(clear);let info=NSTextField(wrappingLabelWithString:"Right-click any supported transport, knob or switch to learn a note/CC. Continuous controls use absolute CC values 0–127. Assignments are saved automatically.");info.font = .systemFont(ofSize:11);info.textColor=Skin.muted;info.frame=NSRect(x:16,y:126,width:408,height:85);view.addSubview(info);let clock=Pad("CLOCK · \(["OFF","FOLLOW","SEND"][app.midi.clock?.mode ?? 0])",Skin.mint);clock.frame=NSRect(x:16,y:226,width:196,height:34);view.addSubview(clock);clock.run={[weak self,weak clock]in guard let self=self,let clock=clock else{return};let m=self.menu();for i in 0..<3{self.item(m,["Off","Follow incoming clock","Send clock"][i],checked:app.midi.clock?.mode==i){app.midi.clock?.configure(i,app.midi.clock?.destination ?? "OFF");app.midi.save();clock.title="CLOCK · \(["OFF","FOLLOW","SEND"][i])"}};self.popup(m,clock)};let destination=Pad("OUT · \(app.midi.clock?.destination ?? "OFF")",Skin.mint);destination.frame=NSRect(x:220,y:226,width:204,height:34);view.addSubview(destination);destination.run={[weak self,weak destination]in guard let self=self,let destination=destination else{return};let m=self.menu();for name in ["OFF"]+(app.midi.clock?.names() ?? []){self.item(m,name,checked:app.midi.clock?.destination==name){app.midi.clock?.configure(app.midi.clock?.mode ?? 0,name);app.midi.save();destination.title="OUT · \(name)"}};self.popup(m,destination)};let note=NSTextField(wrappingLabelWithString:"Clock: 24 pulses per quarter note, Start / Continue / Stop. Select a MIDI input to follow and an output to send.");note.font = .systemFont(ofSize:11);note.textColor=Skin.muted;note.frame=NSRect(x:16,y:276,width:408,height:50);view.addSubview(note);midiWindow=w;w.center();app.window.addChildWindow(w,ordered:.above);w.makeKeyAndOrderFront(nil)
    }
}

func syncModDials(_ view:NSView){for child in view.subviews{if let dial=child as? Dial,!dial.isDragging,let read=dial.performanceRead{dial.value=dial.minValue+read()*(dial.maxValue-dial.minValue)};syncModDials(child)}}
