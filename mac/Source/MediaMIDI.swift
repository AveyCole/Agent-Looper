import Cocoa
@preconcurrency import AVFoundation
import CoreMIDI

enum Media {
    static func read(_ url:URL)async throws->Layer {
        if ["wav","aif","aiff","caf"].contains(url.pathExtension.lowercased()),let file=try? AVAudioFile(forReading:url){
            let source=file.processingFormat;let duration=Double(file.length)/source.sampleRate
            guard duration.isFinite,duration>0,duration<=600 else{throw AppError("Import audio up to ten minutes long")}
            let format=AVAudioFormat(standardFormatWithSampleRate:48000,channels:2)!
            guard let input=AVAudioPCMBuffer(pcmFormat:source,frameCapacity:AVAudioFrameCount(file.length)),let converter=AVAudioConverter(from:source,to:format),let output=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(ceil(duration*48000)+64))else{throw AppError("Cannot convert this audio format")}
            converter.sampleRateConverterQuality=AVAudioQuality.max.rawValue
            try file.read(into:input);var supplied=false;var error:NSError?
            converter.convert(to:output,error:&error){_,status in if supplied{status.pointee = .endOfStream;return nil};supplied=true;status.pointee = .haveData;return input}
            if let error=error{throw error};guard let channels=output.floatChannelData,output.frameLength>0 else{throw AppError("No audio was decoded")}
            let n=Int(output.frameLength);let left=Array(UnsafeBufferPointer(start:channels[0],count:n)),right=Array(UnsafeBufferPointer(start:channels[1],count:n));return Layer(name:url.lastPathComponent,left:left.map{$0.isFinite ? $0:0},right:right.map{$0.isFinite ? $0:0})
        }
        return try MediaDecoder.read(url)
    }
    static func write(_ audio:[Float],_ url:URL,mono:Bool=false)throws{let format=AVAudioFormat(standardFormatWithSampleRate:48000,channels:mono ? 1:2)!;var settings=format.settings;settings[AVLinearPCMIsNonInterleaved]=false;let file=try AVAudioFile(forWriting:url,settings:settings);var offset=0;while offset<audio.count/2{let count=min(4096,audio.count/2-offset);let buffer=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(count))!;buffer.frameLength=AVAudioFrameCount(count);for i in 0..<count{let j=(offset+i)*2;if mono{buffer.floatChannelData![0][i]=(audio[j]+audio[j+1])*0.5}else{buffer.floatChannelData![0][i]=audio[j];buffer.floatChannelData![1][i]=audio[j+1]}};try file.write(from:buffer);offset+=count}}
}
struct MidiSettings:Codable {var bindings:[MidiBinding];var device:String;var clockMode:Int?;var clockOutput:String?}
struct MidiBinding:Codable {var kind:Int;var channel:Int;var number:Int;var target:String}
final class MidiDecoder {
    var realtime:((UInt8)->Void)?
    var status:UInt8=0,data:[UInt8]=[],system=false
    func feed(_ bytes:[UInt8],_ emit:(UInt8,UInt8,UInt8)->Void){for b in bytes{if b>=0xf8{realtime?(b);continue};if b==0xf0{system=true;status=0;data=[];continue};if b==0xf7{system=false;continue};if system{continue};if b&0x80 != 0 {status=b;data=[];if b>=0xf0{status=0};continue};guard status != 0 else{continue};data.append(b);let required=(status&0xf0==0xc0||status&0xf0==0xd0) ? 1:2;if data.count==required{if required==2{emit(status,data[0],data[1])};data=[]}}}
}
final class MIDIController {
    weak var app:App?;var clock:MIDIClockDriver?
    var client=MIDIClientRef(),port=MIDIPortRef();var decoders:[Int:MidiDecoder]=[:]
    var bindings:[MidiBinding]=[];var learning:String?;var high=Set<Int>();var lastNote:[Int:TimeInterval]=[:]
    var selected:Int32 = -1 // -2 selects all inputs; -1 disables input
    var epoch=0;var persist:Bool
    var message="MIDI: off"
    let storage=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("Agent Looper/MIDI.plist")
    init(_ app:App?,persist:Bool=true){self.app=app;self.persist=persist;if let app=app{clock=MIDIClockDriver(app.model.handle)}
        if persist,let data=try? Data(contentsOf:storage){if let saved=try? PropertyListDecoder().decode(MidiSettings.self,from:data){bindings=saved.bindings;clock?.configure(saved.clockMode ?? 0,saved.clockOutput ?? "OFF");if saved.device=="ALL INPUTS"{selected = -2}else if let i=names().firstIndex(of:saved.device){selected=Int32(i)}}else if let saved=try? PropertyListDecoder().decode([MidiBinding].self,from:data){bindings=saved}}
        if persist&&selected != -1{connect()}
    }
    var selectedName:String{selected == -2 ? "ALL INPUTS":selected == -1 ? "OFF":names()[safe:Int(selected)] ?? "OFF"}
    func save(){guard persist else{return};do{try FileManager.default.createDirectory(at:storage.deletingLastPathComponent(),withIntermediateDirectories:true);let e=PropertyListEncoder();e.outputFormat = .binary;try e.encode(MidiSettings(bindings:bindings,device:selectedName,clockMode:clock?.mode,clockOutput:clock?.destination)).write(to:storage,options:.atomic)}catch{app?.status.stringValue="MIDI settings: \(error.localizedDescription)"}}
    func close(){epoch+=1;if client != 0{MIDIClientDispose(client)};client=0;port=0;decoders=[:];high=[];lastNote=[:]}
    func names()->[String]{(0..<MIDIGetNumberOfSources()).map{i in var name:Unmanaged<CFString>?;MIDIObjectGetStringProperty(MIDIGetSource(i),kMIDIPropertyDisplayName,&name);return name?.takeRetainedValue() as String? ?? "MIDI \(i+1)"}}
    func connect(){close();let connectionEpoch=epoch;guard selected != -1 else{message="MIDI: off";save();return};MIDIClientCreateWithBlock("Agent Looper" as CFString,&client){_ in};MIDIInputPortCreateWithBlock(client,"Input" as CFString,&port){[weak self] list,context in
            let source=Int(bitPattern:context);let offset=MemoryLayout<MIDIPacketList>.offset(of:\.packet)!,dataOffset=MemoryLayout<MIDIPacket>.offset(of:\.data)!
            var packet=UnsafeRawPointer(list).advanced(by:offset).assumingMemoryBound(to:MIDIPacket.self)
            var bytes:[UInt8]=[];for _ in 0..<list.pointee.numPackets{let raw=UnsafeRawPointer(packet).advanced(by:dataOffset).assumingMemoryBound(to:UInt8.self);bytes.append(contentsOf:UnsafeBufferPointer(start:raw,count:Int(packet.pointee.length)));packet=UnsafePointer(MIDIPacketNext(packet))}
            let now=DispatchTime.now().uptimeNanoseconds;for byte in bytes where byte>=0xf8{self?.clock?.receive(byte,now)}
            DispatchQueue.main.async{guard let self=self,self.epoch==connectionEpoch else{return};let decoder=self.decoders[source] ?? MidiDecoder();self.decoders[source]=decoder;decoder.feed(bytes){status,a,b in self.receive(Int(status),Int(a),Int(b))}}
        }
        var count=0;for i in 0..<MIDIGetNumberOfSources() where selected == -2 || selected==Int32(i){if MIDIPortConnectSource(port,MIDIGetSource(i),UnsafeMutableRawPointer(bitPattern:i+1))==noErr{count+=1}};message="MIDI: \(count) input\(count==1 ? "":"s") connected";save()
    }
    func continuous(_ target:String)->Bool{target=="MASTER"||target.hasPrefix("FX.")||target.contains(".Layer.")}
    func learn(_ target:String){learning=target;high=[];lastNote=[:];if client==0{if selected == -1{app?.studio.midiDialog()}else{connect()}};app?.status.stringValue="MIDI LEARN · \(target) · \(continuous(target) ? "move a CC knob":"press a note or CC")"}
    func clear(_ target:String){bindings.removeAll{$0.target==target};if learning==target{learning=nil};save();app?.status.stringValue="MIDI cleared · \(target)"}
    func receive(_ status:Int,_ number:Int,_ value:Int){let kind=status&0xf0,channel=status&15,key=channel*128+number;guard [0x80,0x90,0xb0].contains(kind)else{return}
        if let target=learning,continuous(target),kind != 0xb0{return}
        if learning==nil,let map=bindings.first(where:{$0.kind==kind&&$0.channel==channel&&$0.number==number&&continuous($0.target)}){apply(map.target,Double(value)/127);return}
        let continuousLearning=learning.map{continuous($0)} ?? false
        if !continuousLearning{if kind==0xb0{let previous=high.contains(key);if value>=64{high.insert(key)}else{high.remove(key)};if value<64||previous{return}}else if kind==0x90&&value>0{let now=Date.timeIntervalSinceReferenceDate;if let previous=lastNote[key],now-previous<0.035{return};lastNote[key]=now}else{return}}
        if let target=learning{bindings.removeAll{($0.kind==kind&&$0.channel==channel&&$0.number==number)||$0.target==target};bindings.append(MidiBinding(kind:kind,channel:channel,number:number,target:target));learning=nil;save();app?.status.stringValue="MIDI learned · \(target) · \(kind==0xb0 ? "CC":"NOTE") \(number) / CH \(channel+1)";return}
        if let map=bindings.first(where:{$0.kind==kind&&$0.channel==channel&&$0.number==number}){trigger(map.target)}
    }
    func apply(_ target:String,_ v:Double){guard let app=app else{return};if let(t,a)=app.model.performanceTarget(target){al_perf_touch(app.model.handle,t,a,Float(v))};if target=="MASTER"{for k in 0..<2{app.model.set(k,3,v)};app.studio.syncSettings();return}
        let parts=target.split(separator:".").map(String.init)
        if parts.first=="FX"{let bank=parts.count==3 ? 1:0;if let id=Int(parts.last ?? ""){app.model.fxSet(bank,id,Float(v));app.studio.fxPage?.syncDials()};return}
        if parts.count==4,parts[1]=="Layer",let i=Int(parts[2]){let bank=parts[0]=="B" ? 1:0;guard app.model.banks[bank].layers.indices.contains(i)else{return};app.edit(bank,i,history:false){l in switch parts[3]{case "STRETCH":l.stretch=0.5+v*1.5;case "PITCH":l.pitch=v*24-12;case "FILTER":l.cutoff=40*pow(500,v);case "LEVEL":l.gain=Float(v*1.5);case "PAN":l.pan=Float(v*2-1);default:break}};app.studio.syncLayerDials()}
    }
    func trigger(_ target:String){guard let app=app else{return};if target.hasPrefix("Automation."){al_perf_command(app.model.handle,target=="Automation.Record" ? 0:1);return};let parts=target.split(separator:".").map(String.init);guard parts.count==2 else{return};let bank=parts[0]=="B" ? 1:0;guard !app.model.single||bank==0 else{return};switch parts[1]{case "Record":app.capture(bank,false);case "Overdub":app.capture(bank,true);case "PlayStop":app.toggle(bank);case "Restart":do{try app.model.command(bank,7);app.refresh()}catch{app.report(error)};case "Undo":app.model.undo(bank);app.refresh();case "Redo":app.model.undo(bank,redo:true);app.refresh();case "Clear":app.model.clear(bank);app.refresh();case "AutoOverdub":app.model.set(bank,10,app.model.get(bank,10)>0 ? 0:1);default:break}}
}
