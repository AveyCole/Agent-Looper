import Cocoa
import AVFoundation
import CoreMIDI
import UniformTypeIdentifiers

struct Layer:Codable {
    var name:String;var left:[Float];var right:[Float]
    var stretch:Double=1,pitch:Double=0,gain:Float=1,pan:Float=0,cutoff:Double=20000,start:Double=0,length:Double=1
    var mute=false,solo=false,reverse=false,formants=false,liveMode=true
    var playbackMode:Int?=0;var snapPitch:Bool?=false;var cycleMs:Double?=22.7
    var playback:Int{get{playbackMode ?? 0}set{playbackMode=newValue}};var snap:Bool{get{snapPitch ?? false}set{snapPitch=newValue}};var cycle:Double{get{cycleMs ?? 22.7}set{cycleMs=newValue}}
    var playbackTime:Double{playback==1 ? stretch/pow(2,pitch/12):stretch};var playbackPitch:Double{playback==1 ? pitch-12*log2(stretch):pitch}
    func snapped(_ v:Double)->Double{let x=max(-12,min(12,v));return snap ? x.rounded():x}
    mutating func setPitch(_ v:Double){pitch=snapped(v);if playback==1{stretch=1}}
    mutating func setStretch(_ v:Double){let v=max(0.5,min(2,v));if playback==1{stretch=1;pitch=snapped(-12*log2(v))}else{stretch=v}}
    mutating func setPlayback(_ mode:Int){var time=playbackTime;let p=playbackPitch;if mode==1&&playback != 1{time/=pow(2,p/12)};playback=mode;if mode==1{setStretch(time)}else{stretch=max(0.5,min(2,time));pitch=snapped(p)}}
    var offset:Double=0;var audioID:Int64=0;var dubDecay:Double=1
}
struct Bank:Codable {var layers:[Layer]=[];var frames=0,position=0;var playing=false;var volume:Float=1;var destructive=true,warp=false,sync=false;var bars=1,quantize=0,inputMode=0;var automatic=false,waitInput=false;var triggerDb:Double = -40;var monitor=false;var origin:Double=0;var recordMono:Bool?;var exportMono:Bool?;var dubFeedback:Double?=1}
struct SavedSession:Codable {var version=2;var banks:[Bank];var bpm:Double;var beats:Int;var unit:Int;var countIn:Int;var click:Bool;var single:Bool;var fx:[[Float]];var modes:[Int];var performance:Data?;var rawFX:[[Double]]?;var scenes:[SavedScene]?;var plugins:[[PluginSpec?]]?}
struct SavedScene:Codable{var name:String;var state:SavedSession?}
final class AudioModel {
    let lock=NSRecursiveLock();let handle:UnsafeMutableRawPointer;let io:AudioIO
    var banks=[Bank(),Bank()];var revision = -1
    var inputs:[InputChoice]=[];var output:OutputChoice?
    let commitQueue=DispatchQueue(label:"Agent Looper take commits",qos:.userInitiated)
    var service:DispatchSourceTimer?
    var pluginSpecs=emptyPluginSpecs();var pluginSnapshot:(()->[[PluginSpec?]])?;var pendingError:String?;var scenes=(0..<8).map{SavedScene(name:"Scene \($0+1)",state:nil)}
    var rate:Double{48000}
    var running:Bool{io.running}
    var bpm:Double{get{get(-1,0)}set{set(-1,0,newValue)}}
    var beats:Int{get{Int(get(-1,1))}set{set(-1,1,Double(newValue))}}
    var unit:Int{get{Int(get(-1,2))}set{set(-1,2,Double(newValue))}}
    var countIn:Int{get{Int(get(-1,3))}set{set(-1,3,Double(newValue))}}
    var metronome:Bool{get{get(-1,4)>0}set{set(-1,4,newValue ? 1:0)}}
    var single:Bool{get{get(-1,5)>0}set{set(-1,5,newValue ? 1:0)}}
    var inputPeak:Float{Float(get(-1,6))};var outputPeak:Float{Float(get(-1,7))}
    var recording:Int?{(0..<2).first{get($0,13)>0}}
    var overdubbing:Bool{recording != nil && !(banks[recording!].layers.isEmpty)}
    init(){handle=al_create()!;io=AudioIO(handle);let choices=Hardware.inputs();if let first=choices.first(where:{$0.device==Hardware.defaultDevice(true)}){inputs=[first]};let outputs=Hardware.outputs();output=outputs.first(where:{$0.device==Hardware.defaultDevice(false)}) ?? outputs.first
        let timer=DispatchSource.makeTimerSource(queue:commitQueue);timer.schedule(deadline:.now(),repeating:.milliseconds(10));let h=handle;timer.setEventHandler{al_poll(h)};timer.resume();service=timer
    }
    deinit{service?.cancel();stopAudio();commitQueue.sync{};al_destroy(handle)}
    func get(_ k:Int,_ f:Int)->Double{al_bank_get(handle,Int32(k),Int32(f))}
    func set(_ k:Int,_ f:Int,_ v:Double){al_bank_set(handle,Int32(k),Int32(f),v)}
    func layerGet(_ k:Int,_ i:Int,_ f:Int)->Double{al_layer_get(handle,Int32(k),Int32(i),Int32(f))}
    func layerSet(_ k:Int,_ i:Int,_ f:Int,_ v:Double){al_layer_set(handle,Int32(k),Int32(i),Int32(f),v)}
    func fxGet(_ bank:Int,_ id:Int)->Float{al_fx_get(handle,Int32(bank),Int32(id))}
    func fxSet(_ bank:Int,_ id:Int,_ v:Float){al_fx_set(handle,Int32(bank),Int32(id),v)}
    func mode(_ id:Int)->Int{Int(al_fx_mode_get(handle,Int32(id)))}
    func setMode(_ id:Int,_ v:Int){al_fx_mode_set(handle,Int32(id),Int32(v))}
    func nativeError()->String{String(cString:al_error(handle))}
    func startAudio()throws{guard let output=output else{throw AppError("Select an available output in AUDIO")};try io.start(inputs,output)}
    func stopAudio(){io.stop()}
    func command(_ k:Int,_ command:Int)throws{guard al_command(handle,Int32(k),Int32(command)) != 0 else{throw AppError(nativeError())};sync()}
    @inline(never) @_optimize(none)
    func playButton(_ bank:Int,linked:Bool)throws {
        if single || !linked {try command(bank,2);return}
        finish()
        var value:Double=1
        if get(0,2)>0 && get(1,2)>0 {value=0}
        for j in 0..<2 {
            if get(j,21)>0 {try command(j,2)}
            set(j,2,value)
        }
        sync()
    }
    func record(_ k:Int,overdub:Bool)throws{try command(k,overdub ? 1:0)}
    func finish(){for k in 0..<2 where get(k,13)>0{try? command(k,6)};al_poll(handle);sync()}
    func undo(_ k:Int,redo:Bool=false){try? command(k,redo ? 4:3)}
    func clear(_ k:Int){try? command(k,5)}
    func checkpoint(_ k:Int){if !banks[k].layers.isEmpty{layerSet(k,0,100,0)}}
    func sync(force:Bool=false){
        lock.lock();defer{lock.unlock()}
        let next=Int(al_revision(handle));let reload=force || next != revision
        for k in 0..<2 {
            banks[k].frames=Int(get(k,0));banks[k].position=Int(get(k,1));banks[k].playing=get(k,2)>0;banks[k].volume=Float(get(k,3));banks[k].destructive=get(k,4)>0;banks[k].warp=get(k,5)>0;banks[k].sync=get(k,6)>0;banks[k].bars=Int(get(k,7));banks[k].quantize=Int(get(k,8));banks[k].inputMode=Int(get(k,9));banks[k].automatic=get(k,10)>0;banks[k].waitInput=get(k,11)>0;banks[k].triggerDb=get(k,12);banks[k].monitor=get(k,20)>0;banks[k].origin=get(k,23);banks[k].dubFeedback=get(k,30);banks[k].recordMono=get(k,31)>0;banks[k].exportMono=get(k,32)>0
            if reload {banks[k].layers=[];for i in 0..<Int(al_layer_count(handle,Int32(k))){let n=Int(al_audio(handle,Int32(k),Int32(i),nil,0));var audio=[Float](repeating:0,count:n*2);audio.withUnsafeMutableBufferPointer{_ = al_audio(handle,Int32(k),Int32(i),$0.baseAddress,Int32(n))};var l=Layer(name:String(cString:al_layer_name(handle,Int32(k),Int32(i))),left:[],right:[]);l.left.reserveCapacity(n);l.right.reserveCapacity(n);for j in 0..<n{l.left.append(audio[j*2]);l.right.append(audio[j*2+1])};l.stretch=layerGet(k,i,0);l.pitch=layerGet(k,i,1);l.gain=Float(layerGet(k,i,2));l.pan=Float(layerGet(k,i,3));l.cutoff=layerGet(k,i,4);l.start=layerGet(k,i,5);l.length=layerGet(k,i,6);l.mute=layerGet(k,i,7)>0;l.solo=layerGet(k,i,8)>0;l.reverse=layerGet(k,i,9)>0;l.formants=layerGet(k,i,10)>0;l.liveMode=layerGet(k,i,11)>0;l.playback=Int(layerGet(k,i,19));l.snap=layerGet(k,i,20)>0;l.cycle=layerGet(k,i,21);l.offset=layerGet(k,i,12);l.audioID=al_layer_id(handle,Int32(k),Int32(i));l.dubDecay=layerGet(k,i,18);banks[k].layers.append(l)}}
        }
        revision=next
    }
    func install(_ k:Int,_ layer:Layer){let n=min(layer.left.count,layer.right.count);var audio=[Float](repeating:0,count:n*2);for i in 0..<n{audio[i*2]=layer.left[i];audio[i*2+1]=layer.right[i]};audio.withUnsafeBufferPointer{p in layer.name.withCString{al_import(handle,Int32(k),p.baseAddress,Int32(n),$0)}};sync(force:true)}
    func updateLayer(_ k:Int,_ i:Int,_ old:Layer,_ l:Layer){let before=[old.stretch,old.pitch,Double(old.gain),Double(old.pan),old.cutoff,old.start,old.length,old.mute ? 1:0,old.solo ? 1:0,old.reverse ? 1:0,old.formants ? 1:0,old.liveMode ? 1:0,old.offset];let after=[l.stretch,l.pitch,Double(l.gain),Double(l.pan),l.cutoff,l.start,l.length,l.mute ? 1:0,l.solo ? 1:0,l.reverse ? 1:0,l.formants ? 1:0,l.liveMode ? 1:0,l.offset];for f in before.indices where before[f] != after[f]{layerSet(k,i,f==0 ? 27:f==1 ? 28:f,after[f])};if old.playback != l.playback{layerSet(k,i,29,Double(l.playback))};if old.snap != l.snap{layerSet(k,i,20,l.snap ? 1:0)};if old.cycle != l.cycle{layerSet(k,i,21,l.cycle)}}
    func session()->SavedSession{sync(force:true);return SavedSession(banks:banks,bpm:bpm,beats:beats,unit:unit,countIn:countIn,click:metronome,single:single,fx:(0..<2).map{k in (0..<48).map{fxGet(k,$0)}},modes:(0..<10).map{mode($0)},performance:performanceData(),rawFX:(0..<2).map{k in (0..<Int(al_fx_fields())).map{al_fx_field_get(handle,Int32(k),Int32($0))}},scenes:scenes,plugins:pluginSnapshot?() ?? pluginSpecs)}
    func restore(_ p:SavedSession,restoreScenes:Bool=true)throws{guard p.version==2,p.banks.count==2,(p.scenes==nil||p.scenes!.count==8),(p.plugins==nil||p.plugins!.count==2&&p.plugins!.allSatisfy{$0.count==3&&$0.allSatisfy{$0==nil||$0!.state.count<=33_554_440}}),(p.rawFX==nil||p.rawFX!.count==2&&p.rawFX!.allSatisfy{$0.count==Int(al_fx_fields())&&$0.allSatisfy{$0.isFinite}}),p.fx.count==2,p.fx.allSatisfy({[26,48].contains($0.count)&&$0.allSatisfy({$0.isFinite})}),p.modes.count==10,zip(p.modes,[4,4,2,2,5,1,5,2,1,1]).allSatisfy({$0>=0&&$0<=$1}),p.bpm.isFinite,(20...300).contains(p.bpm)else{throw AppError("Invalid session")};for b in p.banks{guard b.frames>=0,b.frames<=48000*600,b.volume.isFinite,(0...1.5).contains(b.volume),b.layers.count<=64,b.origin.isFinite,(0...8).contains(b.inputMode),abs(b.origin)<1e12 else{throw AppError("Invalid bank settings")};for l in b.layers{guard l.left.count==l.right.count,l.left.count<=48000*600,l.left.allSatisfy({$0.isFinite}),l.right.allSatisfy({$0.isFinite}),l.stretch.isFinite,(0.5...2).contains(l.stretch),l.pitch.isFinite,(-12...12).contains(l.pitch),l.start.isFinite,l.start>=0,l.length.isFinite,l.length>0,l.gain.isFinite,l.pan.isFinite,l.cutoff.isFinite,(0...2).contains(l.playback),l.cycle.isFinite,(5...100).contains(l.cycle) else{throw AppError("Invalid layer audio or settings")}}};al_reset(handle);for f in 0..<8{setMode(f,p.modes[f])};for k in 0..<2{set(k,4,0);for l in p.banks[k].layers{install(k,l);let i=banks[k].layers.count-1;let original=banks[k].layers[i];updateLayer(k,i,original,l);if l.audioID != 0{al_layer_id_set(handle,Int32(k),Int32(i),l.audioID)};layerSet(k,i,18,l.dubDecay)};let b=p.banks[k];set(k,24,b.destructive ? 1:0);set(k,3,Double(b.volume));set(k,31,b.recordMono == true ? 1:0);set(k,32,b.exportMono == true ? 1:0);set(k,30,b.dubFeedback ?? 1);set(k,6,b.sync ? 1:0);set(k,7,Double(b.bars));set(k,8,Double(b.quantize));set(k,9,Double(b.inputMode));set(k,10,b.automatic ? 1:0);set(k,11,b.waitInput ? 1:0);set(k,12,b.triggerDb);set(k,0,Double(b.frames));set(k,23,b.origin);set(k,22,b.origin);set(k,2,0);set(k,5,b.warp ? 1:0);for f in p.fx[k].indices where f != 24{fxSet(k,f,p.fx[k][f])}};bpm=p.bpm;beats=p.beats;unit=p.unit;countIn=p.countIn;metronome=p.click;single=p.single;setMode(8,0);setMode(9,0);if let raw=p.rawFX,raw.count==2{for k in 0..<2{for i in 0..<min(raw[k].count,Int(al_fx_fields())){al_fx_field_set(handle,Int32(k),Int32(i),raw[k][i])}}};if let data=p.performance{guard data.withUnsafeBytes({al_perf_read(handle,$0.bindMemory(to:UInt8.self).baseAddress,Int32(data.count))})>0 else{throw AppError("Invalid performance data")}};sync(force:true)
        if restoreScenes{scenes=p.scenes ?? (0..<8).map{SavedScene(name:"Scene \($0+1)",state:nil)};for i in 0..<8{al_scene_clear(handle,Int32(i));if scenes.indices.contains(i),let state=scenes[i].state{try restore(state,restoreScenes:false);for k in 0..<2{set(k,2,state.banks[k].playing ? 1:0)};al_scene_capture(handle,Int32(i))}};try restore(p,restoreScenes:false);pluginSpecs=p.plugins ?? emptyPluginSpecs()}
    }
}
func label(_ s:String)->NSTextField{NSTextField(labelWithString:s)}
final class App:NSObject,NSApplicationDelegate,NSWindowDelegate {
    let model=AudioModel();var studio:StudioSurface!;var window:NSWindow!;var keyMonitor:Any?;var timer:Timer?
    var status=label("AUDIO opens input and output settings.");var midiStatus=label("MIDI: not connected")
    var plugins:PluginController!;var midi:MIDIController!;var projectURL:URL?;var cleanProject:Data?;var closingApproved=false;var exportBusy=false
    func applicationDidFinishLaunching(_ notification:Notification){NSApp.appearance=NSAppearance(named:.darkAqua);window=NSWindow(contentRect:NSRect(x:0,y:0,width:1240,height:882),styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false);window.isReleasedWhenClosed=false;window.title="Agent Looper";window.minSize=NSSize(width:1100,height:760);window.delegate=self;studio=StudioSurface(self);studio.frame=window.contentView?.bounds ?? NSRect(x:0,y:0,width:1240,height:882);let root=NSViewController();root.view=studio;studio.wantsLayer=true;window.contentViewController=root;midi=MIDIController(self);plugins=PluginController(self)
        if CommandLine.arguments.contains("--ui-demo"){model.single=false;for k in 0..<2{model.set(k,4,0);for i in 0..<(k==0 ? 2:1){let n=k==0 ? 48000:144000;let values:[Float]=(0..<n).map{j in let phase=Double(j)*Double(i+1)*0.04;return Float(sin(phase)*exp(-Double(j%9000)/1600)*0.5)};model.install(k,Layer(name:k==0 ? "Layer \(i+1)":"Long loop",left:values,right:values))}};studio.single=false}
        refresh();cleanProject=projectStamp();window.center();window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
        let menu=NSMenu();let item=NSMenuItem();menu.addItem(item);let appMenu=NSMenu();appMenu.addItem(withTitle:"Quit Agent Looper",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q");item.submenu=appMenu;NSApp.mainMenu=menu
        keyMonitor=NSEvent.addLocalMonitorForEvents(matching:.keyDown){[weak self] e in guard let self=self,e.window===self.window else{return e};if e.keyCode==103{self.window.toggleFullScreen(nil);return nil};if e.keyCode==53&&self.window.styleMask.contains(.fullScreen){self.window.toggleFullScreen(nil);return nil};guard !(self.window.firstResponder is NSTextView),e.modifierFlags.intersection([.command,.control,.option]).isEmpty,!self.plugins.keyboardFocus(),!(self.window.firstResponder is Dial),!(self.window.firstResponder is Wave)else{return e};switch e.charactersIgnoringModifiers?.lowercased(){case "1":self.studio.select(0);case "2":self.studio.select(1);case "r":self.capture(self.studio.active,false);case "d":self.capture(self.studio.active,true);case " ":self.toggle(self.studio.active);default:return e};return nil}
        if AVCaptureDevice.authorizationStatus(for:.audio) == .authorized{DispatchQueue.main.async{self.enableAudio()}}
        timer=Timer.scheduledTimer(withTimeInterval:0.04,repeats:true){[weak self] _ in self?.updateMeters()}
        if ProcessInfo.processInfo.environment["AGENT_LOOPER_PLUGIN_CHECKS"]=="1"{Task{var log:[String]=[];do{try await pluginChecks{log.append($0)};log.append("PASS GUI plugin checks complete");if ProcessInfo.processInfo.environment["AGENT_LOOPER_DESKTOP_CHECKS"]=="1"{try await desktopAudioChecks{log.append($0)}};self.status.stringValue="Plugin checks passed"}catch{log.append("FAIL \(error)");self.status.stringValue="Plugin checks failed: \(error.localizedDescription)"};let url=Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("plugin-checks-results.txt");try? log.joined(separator:"\n").write(to:url,atomically:true,encoding:.utf8)}}
    }
    func windowDidEnterFullScreen(_ notification:Notification){studio.needsLayout=true};func windowDidExitFullScreen(_ notification:Notification){studio.needsLayout=true}
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{true}
    func applicationWillTerminate(_ notification:Notification){timer?.invalidate();plugins?.closeEditors();midi?.close();MediaDecoder.stopAll();model.stopAudio();if let monitor=keyMonitor{NSEvent.removeMonitor(monitor)}}
    func report(_ e:Error){status.stringValue=e.localizedDescription}
    func enableAudio(){if !model.inputs.contains(where:{!$0.isDesktop}){do{try model.startAudio();status.stringValue="Core Audio · internal audio only";studio.makeAudio()}catch{report(error)};return};status.stringValue="Requesting microphone access…";AVCaptureDevice.requestAccess(for:.audio){[weak self] granted in DispatchQueue.main.async{guard let self=self else{return};guard granted else{self.status.stringValue="Allow microphone access in System Settings → Privacy & Security → Microphone.";return};do{try self.model.startAudio();self.status.stringValue="Core Audio · 48 kHz stereo";self.studio.makeAudio()}catch{self.report(error)}}}}
    func reconfigureAudio(){if model.running{if model.recording != nil{model.finish()};do{try model.startAudio();status.stringValue="Audio channels updated"}catch{report(error)}};studio.makeAudio();studio.needsLayout=true}
    func capture(_ k:Int,_ overdub:Bool){if plugins?.busy==true{status.stringValue="Loading effects…";return};guard !model.single||k==0 else{return};studio.select(k);guard model.running else{enableAudio();return};do{try model.record(k,overdub:overdub);refresh()}catch{report(error)}}
    func toggle(_ k:Int){if plugins?.busy==true{status.stringValue="Loading effects…";return};guard !model.single||k==0 else{return};studio.select(k);guard model.running else{enableAudio();return};do{try model.playButton(k,linked:studio.linkPad.lit);refresh()}catch{report(error)}}
    func refresh(){model.sync();studio?.single=model.single;studio?.rebuildCards();studio?.syncSettings()}
    func edit(_ k:Int,_ i:Int,history:Bool=true,_ block:(inout Layer)->Void){model.lock.lock();defer{model.lock.unlock()};guard model.banks[k].layers.indices.contains(i)else{return};if history{model.checkpoint(k)};let old=model.banks[k].layers[i];block(&model.banks[k].layers[i]);model.updateLayer(k,i,old,model.banks[k].layers[i])}
    func updateMeters(){plugins?.tick();let before=model.revision;model.sync();if model.revision != before{studio.rebuildCards()};studio.tick();if let error=model.pendingError{status.stringValue=error;model.pendingError=nil};let error=model.nativeError();if !error.isEmpty{status.stringValue=error}}
    func connectMIDI(){midi.connect();midiStatus.stringValue=midi.message}
    func importAudio(_ k:Int){guard model.get(k,13)==0 else{status.stringValue="Finish recording before importing";return};let panel=NSOpenPanel();panel.title="Import audio or video";panel.canChooseFiles=true;panel.canChooseDirectories=false;panel.allowsMultipleSelection=false;guard panel.runModal() == .OK,let url=panel.url else{return};status.stringValue="Importing audio…";Task{do{let audio=try await Media.read(url);await MainActor.run{self.model.install(k,audio);self.refresh();self.status.stringValue="Imported \(url.lastPathComponent)"}}catch{await MainActor.run{self.report(error)}}}}
    func export(_ k:Int,to destination:URL?=nil,done:((Error?)->Void)?=nil){guard !exportBusy,model.get(k,13)==0,model.banks[k].frames>0 else{status.stringValue="Finish recording and create a loop before exporting";done?(AppError(status.stringValue));return};let url:URL;if let dest=destination{url=dest}else{let panel=NSSavePanel();panel.allowedContentTypes=[.wav];panel.nameFieldStringValue="Agent Looper \(k==0 ? "A":"B").wav";guard panel.runModal() == .OK,let chosen=panel.url else{return};url=chosen};let mono=model.get(k,32)>0;exportBusy=true;status.stringValue="Exporting…";let handle=model.handle;let specs=plugins.snapshot();let required=plugins.instances[k].map{$0 != nil};Task{let (ready,errors)=await plugins.prepared(specs,onlyBank:k);if (0..<3).contains(where:{required[$0]&&ready[k][$0]==nil}){await MainActor.run{self.exportBusy=false;done?(AppError("Effect load failed"));self.status.stringValue="Export effect could not load: \(errors[k].compactMap{$0}.joined(separator:" · "))"};return};await MainActor.run{self.plugins.native(ready,specs,export:true,onlyBank:k)};DispatchQueue.global(qos:.userInitiated).async{let n=Int(al_export(handle,Int32(k),nil,0,1));var audio=[Float](repeating:0,count:n*2);let count=audio.withUnsafeMutableBufferPointer{Int(al_export(handle,Int32(k),$0.baseAddress,Int32(n),1))};for bank in 0..<2{al_export_plugins_set(handle,Int32(bank),nil,0,nil,0,nil,0)};do{guard count>0 else{throw AppError("Export failed")};try Media.write(audio,url,mono:mono);DispatchQueue.main.async{self.exportBusy=false;done?(nil);self.status.stringValue="Exported \(url.lastPathComponent)"}}catch{DispatchQueue.main.async{self.exportBusy=false;done?(error);self.report(error)}}}}}
    func projectSession()->SavedSession{var p=model.session();let h=model.handle,temp=al_create()!;defer{al_destroy(temp)};for k in 0..<2{for i in 0..<Int(al_fx_fields()){al_fx_field_set(temp,Int32(k),Int32(i),p.rawFX![k][i])}};for k in 0..<2{for id in (k==0 ? Array(0..<48).filter{![9,11,16,17,24].contains($0)}:[0,2,5,18]){let t=Int32((k==0 ? 100:200)+id);al_fx_set(temp,Int32(k),Int32(id),al_perf_base(h,t,0))};for i in p.banks[k].layers.indices{let a=p.banks[k].destructive ? 0:p.banks[k].layers[i].audioID;let values=(0..<5).map{Double(al_perf_base(h,Int32(1000+k*8+$0),a))};p.banks[k].layers[i].stretch=0.5+values[0]*1.5;p.banks[k].layers[i].pitch=values[1]*24-12;p.banks[k].layers[i].cutoff=40*pow(500,values[2]);p.banks[k].layers[i].gain=Float(values[3]*1.5);p.banks[k].layers[i].pan=Float(values[4]*2-1)};p.banks[k].volume=al_perf_base(h,300,0)};p.fx=(0..<2).map{k in (0..<48).map{al_fx_get(temp,Int32(k),Int32($0))}};p.rawFX=(0..<2).map{k in (0..<Int(al_fx_fields())).map{al_fx_field_get(temp,Int32(k),Int32($0))}};return p}
    func projectStamp()->Data{var p=projectSession();for k in 0..<2{p.banks[k].position=0;p.banks[k].playing=false};return WindowsProject.encode(p)}
    func replaceGuard()->Bool{guard plugins?.busy != true,!exportBusy else{status.stringValue="Wait for effect loading to finish";return false};guard model.recording==nil else{status.stringValue="Finish recording before replacing the project";return false};if cleanProject==projectStamp(){return true};let alert=NSAlert();alert.messageText="Save changes to the current project?";alert.addButton(withTitle:"Save");alert.addButton(withTitle:"Discard");alert.addButton(withTitle:"Cancel");switch alert.runModal(){case .alertFirstButtonReturn:return saveProject(false);case .alertSecondButtonReturn:return true;default:return false}}
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply{(closingApproved||replaceGuard()) ? .terminateNow:.terminateCancel}
    func windowShouldClose(_ sender:NSWindow)->Bool{closingApproved=replaceGuard();return closingApproved}
    @discardableResult func saveProject(_ saveAs:Bool)->Bool{guard model.recording==nil,plugins?.busy != true else{status.stringValue="Finish recording or plugin loading before saving";return false};var url=projectURL;if saveAs||url==nil{let panel=NSSavePanel();panel.allowedContentTypes=[UTType(filenameExtension:"agw") ?? .data];panel.nameFieldStringValue=url?.lastPathComponent ?? "Untitled.agw";guard panel.runModal() == .OK else{return false};url=panel.url};guard let destination=url else{return false};do{try WindowsProject.encode(projectSession()).write(to:destination,options:.atomic);projectURL=destination;cleanProject=projectStamp();window.title="Agent Looper · \(destination.deletingPathExtension().lastPathComponent)";status.stringValue="Project saved";return true}catch{report(error);return false}}
    func save(){_ = saveProject(false)}
    func newProject(){guard replaceGuard()else{return};plugins.reset();al_reset(model.handle);model.bpm=120;model.beats=4;model.unit=4;model.countIn=0;model.metronome=false;model.single=true;al_fx_reset(model.handle);for i in 0..<8{al_scene_clear(model.handle,Int32(i))};model.scenes=(0..<8).map{SavedScene(name:"Scene \($0+1)",state:nil)};projectURL=nil;refresh();cleanProject=projectStamp();window.title="Agent Looper · Untitled"}
    func load(){guard replaceGuard()else{return};let panel=NSOpenPanel();panel.allowedContentTypes=[UTType(filenameExtension:"agw") ?? .data,UTType(filenameExtension:"agentloop") ?? .data];guard panel.runModal() == .OK,let url=panel.url else{return};do{let data=try Data(contentsOf:url);let p=try url.pathExtension.lowercased()=="agw" ? WindowsProject.decode(data):SessionCodec.decode(data);try model.restore(p);plugins.load(p.plugins ?? emptyPluginSpecs()){self.cleanProject=self.projectStamp()};projectURL=url.pathExtension.lowercased()=="agw" ? url:nil;studio.expanded=[:];refresh();cleanProject=projectStamp();window.title="Agent Looper · \(url.deletingPathExtension().lastPathComponent)";status.stringValue="Project loaded; playback stopped"}catch{report(error)}}

}
if CommandLine.arguments.contains("--self-test"){
    let native=al_native_tests();if native != 0{exit(native)}
    let finished=DispatchSemaphore(value:0);var result:Int32=0
    Task.detached{do{try await swiftChecks();if CommandLine.arguments.contains("--plugin-checks"){try await pluginChecks()}}catch{fputs("FAIL Swift checks: \(error)\n",stderr);result=1};finished.signal()}
    let deadline=Date(timeIntervalSinceNow:180);while finished.wait(timeout:.now()) != .success{if Date()>deadline{fputs("FAIL Swift checks timed out\n",stderr);exit(1)};RunLoop.current.run(until:Date(timeIntervalSinceNow:0.01))};exit(result)
}else{let app=NSApplication.shared;let delegate=App();app.delegate=delegate;app.setActivationPolicy(.regular);app.run()}
