import Foundation
import AVFoundation
import ImageIO
import CoreMIDI
final class ClockTestMessages:@unchecked Sendable{let lock=NSLock();var bytes:[UInt8]=[];func append(_ values:[UInt8]){lock.lock();bytes+=values;lock.unlock()};func read()->[UInt8]{lock.lock();defer{lock.unlock()};return bytes}}

func swiftChecks()async throws {
    func check(_ value:Bool,_ message:String)throws{if !value{throw AppError(message)}}
    let decoder=MidiDecoder();var events:[(UInt8,UInt8,UInt8)]=[]
    decoder.feed([0x90,60]){events.append(($0,$1,$2))};decoder.feed([100,0xf8,61,0,0xf0,1,2,0xf7,0xb2,74,127,74,0]){events.append(($0,$1,$2))}
    try check(events.count==4&&events[0].0==0x90&&events[0].1==60&&events[0].2==100&&events[3].0==0xb2&&events[3].1==74&&events[3].2==0,"MIDI running status and packet boundaries")
    let midi=MIDIController(nil,persist:false);midi.learning="FX.7";midi.receive(0x90,60,100);try check(midi.bindings.isEmpty,"Knob learn ignores notes");midi.receive(0xb2,74,0);try check(midi.bindings.count==1&&midi.bindings[0].target=="FX.7","Knob learns CC zero");midi.learning="MASTER";midi.receive(0xb2,74,127);try check(midi.bindings.count==1&&midi.bindings[0].target=="MASTER","MIDI duplicate assignment replacement")
    print("PASS MIDI parser, multi-packet running status, realtime/sysEx handling and CC learning")
    let phase:Double=2*Double.pi*440/48000;let tone:[Float]=(0..<48000).map{Float(sin(Double($0)*phase)*0.2)};var l=Layer(name:"Codec fixture",left:tone,right:tone);l.stretch=1.5;l.pitch=7;l.start=0.2;l.length=1.5;l.reverse=true;l.formants=true;l.liveMode=false
    let encoder=PropertyListEncoder();encoder.outputFormat = .binary;let bytes=try encoder.encode(l);let copy=try PropertyListDecoder().decode(Layer.self,from:bytes);try check(copy.left==tone&&copy.right==tone&&copy.stretch==1.5&&copy.reverse&&copy.formants&&copy.length==1.5,"Binary PCM layer round trip")
    print("PASS compact binary PCM session layer with independent DSP settings")
    do {
        let original=AudioModel();original.single=false;original.set(0,4,0);original.install(0,Layer(name:"Session A",left:tone,right:tone));original.install(0,Layer(name:"Session overdub",left:tone,right:tone));original.set(0,23,321);original.set(0,22,321);original.layerSet(0,1,12,321);original.set(0,5,1);original.layerSet(0,0,6,0.5);original.layerSet(0,1,1,5);original.install(1,Layer(name:"Session B",left:tone,right:tone));original.set(0,9,5);original.set(1,9,3);original.bpm=137;original.beats=7;original.unit=8;original.fxSet(1,0,0.37);original.setMode(0,1)
        let saved=original.session();let payload=try encoder.encode(saved);let restored=AudioModel();try restored.restore(SessionCodec.decode(payload))
        try check(restored.get(0,0)==original.get(0,0)&&restored.get(0,23)==321&&restored.get(0,5)==1&&restored.layerGet(0,0,14)==original.get(0,0),"Warp session cycle and origin restoration")
        try check(restored.banks[0].layers.count==2&&restored.banks[1].destructive&&restored.banks[1].layers.count==1&&restored.layerGet(0,1,1)==5&&restored.mode(0)==1&&abs(restored.fxGet(1,0)-0.37)<0.0001&&restored.bpm==137&&restored.beats==7&&restored.unit==8&&restored.get(0,2)==0&&restored.get(0,9)==5&&restored.get(1,9)==3,"Two-bank session settings restoration")
        print("PASS full two-bank session restoration, locked Warp cycle, destructive mode and DSP settings")
    }
    do {let a=AudioModel();a.single=false;a.set(0,4,0);var l=Layer(name:"Windows project 🎛",left:Array(tone.prefix(1024)),right:Array(tone.prefix(1024)));l.dubDecay=0.75;l.playback=2;l.snap=true;l.cycle=37.5;a.install(0,l);a.updateLayer(0,0,a.banks[0].layers[0],l);a.layerSet(0,0,18,0.75);al_layer_id_set(a.handle,0,0,9_007_199_254_740_993);a.set(0,30,0.63);a.set(0,31,1);a.set(1,32,1);a.setMode(0,4);a.setMode(1,3);a.fxSet(0,43,0.7);a.fxSet(0,26,0.8);_ = al_mod_assign(a.handle,0,100,0);_ = al_mod_assign(a.handle,0,102,0);al_mod_set(a.handle,0,6,0.25);try a.captureScene(0);let original=a.session();let bytes=WindowsProject.encode(original);let decoded=try WindowsProject.decode(bytes);try check(decoded.banks[0].recordMono == true && decoded.banks[1].exportMono == true && decoded.banks[0].exportMono == false,"Independent channel formats");let json=try JSONEncoder().encode(original);let jsonState=try JSONDecoder().decode(SavedSession.self,from:json);try check(jsonState.banks[0].layers[0].playback==2&&jsonState.banks[0].layers[0].cycle==37.5,"Mac session sampler persistence");try check(decoded.banks[0].layers[0].playback==2&&decoded.banks[0].layers[0].snap&&decoded.banks[0].layers[0].cycle==37.5,"Windows 1.9 playback settings");try check(decoded.banks[0].layers[0].audioID==9_007_199_254_740_993,"64-bit Windows audio ID");try check(decoded.banks[0].layers[0].left==l.left&&decoded.banks[0].layers[0].name==l.name,"Windows PCM and UTF8 names");try check(decoded.banks[0].layers[0].dubDecay==0.75&&decoded.banks[0].dubFeedback==0.63,"Windows feedback persistence");try check(decoded.scenes?.count==8&&decoded.scenes?[0].state != nil,"Windows eight scene slots");let b=AudioModel();try b.restore(decoded);try check(b.mode(0)==4&&b.mode(1)==3&&abs(b.fxGet(0,43)-0.7)<0.0001,"Expanded FX project restore");try check(al_mod_get(b.handle,0,7)==2&&al_mod_get(b.handle,0,6)==0.25&&al_scene_get(b.handle,0)>0,"LFO links/phase and scene restore");try check(WindowsProject.encode(decoded)==bytes,"Windows project byte-exact roundtrip");var truncated=bytes;truncated.removeLast();do{_ = try WindowsProject.decode(truncated);throw AppError("Accepted truncated project")}catch let e as AppError{if e.localizedDescription=="Accepted truncated project"{throw e}};print("PASS Windows AGW byte-exact roundtrip: 64-bit IDs, PCM, UTF8, feedback, expanded FX, LFO multi-target/phase, 8 scenes and truncation rejection")}
    do {let c=ClockFollower();var now:UInt64=1_000_000_000;try check(c.receive(250,now)==0,"MIDI Start waits for pulse");try check(c.receive(248,now)==250,"MIDI Start applied on first pulse");for _ in 0..<48{now+=20_833_333;_ = c.receive(248,now)};try check(abs(c.bpm-120)<0.001&&c.locked(now),"24 ppqn MIDI clock tempo");try check(!c.locked(now+800_000_000),"Clock timeout");try check(c.receive(252,now)==252,"Immediate MIDI Stop");_ = c.receive(251,now);try check(c.receive(248,now+20_833_333)==251,"MIDI Continue on pulse");print("PASS MIDI clock tempo, Start/Continue/Stop and timeout")}

    do {let messages=ClockTestMessages(),a=AudioModel();a.install(0,Layer(name:"Clock loop",left:Array(tone.prefix(1024)),right:Array(tone.prefix(1024))));let clock=MIDIClockDriver(a.handle,send:{messages.append([$0])});clock.configure(2,"Test");try await Task.sleep(nanoseconds:80_000_000);a.set(0,2,1);try await Task.sleep(nanoseconds:80_000_000);a.set(0,2,0);try await Task.sleep(nanoseconds:50_000_000);a.set(0,2,1);try await Task.sleep(nanoseconds:50_000_000);clock.configure(0,"OFF");let bytes=messages.read();try check(bytes.filter{$0==248}.count>=6&&bytes.contains(250)&&bytes.contains(251)&&bytes.contains(252),"MIDI clock output pulses and transport");print("PASS MIDI clock output scheduler: 24 ppqn pulses, Start/Continue/Stop via injected transport")}

    if let resource=Bundle.main.url(forResource:"AgentLooper",withExtension:"icns") {try check(CGImageSourceCreateWithURL(resource as CFURL,nil) != nil,"App icon decoding");print("PASS bundled app icon decoding")}else{throw AppError("Missing app icon")}
    let dir=FileManager.default.temporaryDirectory.appendingPathComponent("AgentLooper-check-\(UUID().uuidString)");try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true);defer{try? FileManager.default.removeItem(at:dir)}
    var audio=[Float](repeating:0,count:tone.count*2);for i in tone.indices{audio[i*2]=tone[i];audio[i*2+1]=tone[i]}
    let monoFile=dir.appendingPathComponent("mono.wav")
    try Media.write([0.25,0.75,-0.75,0.25],monoFile,mono:true)
    let f=try AVAudioFile(forReading:monoFile)
    try check(f.fileFormat.channelCount==1 && f.length==2,"Mono WAV format")
    let buf=AVAudioPCMBuffer(pcmFormat:f.processingFormat,frameCapacity:2)!
    try f.read(into:buf)
    try check(buf.floatChannelData![0][0]==0.5 && buf.floatChannelData![0][1] == -0.25,"Mono export average")
    let wav=dir.appendingPathComponent("fixture.wav");try Media.write(audio,wav);let decoded=try await Media.read(wav);try check(decoded.left.count==48000&&decoded.right.count==48000&&zip(decoded.left,tone).allSatisfy({abs($0-$1)<0.00001}),"Float WAV import/export")
    print("PASS 48 kHz stereo Float32 WAV import/export")
    let finalized=dir.appendingPathComponent("fixture-final.m4a")
    try MediaDecoder.convertFixture(wav,finalized)
    let compressed=try await Media.read(finalized);try check(abs(compressed.left.count-48000)<4096&&compressed.left.contains(where:{abs($0)>0.05}),"AAC media decoding")
    print("PASS 48 kHz stereo Float32 WAV round trip and AAC/M4A import")
}
