import AVFoundation
import simd

/// Mono court sources use the environment's binaural renderer. Diffuse beds
/// stay stereo. The same graph can be rendered offline for gameplay previews.
final class Soundstage {
    let engine=AVAudioEngine(), space=AVAudioEnvironmentNode()
    let audience=AVAudioPlayerNode(), shower=AVAudioPlayerNode()
    var voices=[AVAudioPlayerNode](), clips=[String:AVAudioPCMBuffer]()
    var cursor=0, step=0
    private let stereo=AVAudioFormat(standardFormatWithSampleRate:44100,channels:2)!
    private let mono=AVAudioFormat(standardFormatWithSampleRate:44100,channels:1)!
    private var file:AVAudioFile?
    init(export:URL?=nil) throws {
        for name in ["hit","power","bounce","cord","sole0","sole1","sole2","crowd","shower","applause"] {
            let f=try AVAudioFile(forReading:assets.appendingPathComponent(name+".wav"))
            let clip=AVAudioPCMBuffer(pcmFormat:f.processingFormat,frameCapacity:AVAudioFrameCount(f.length))!
            try f.read(into:clip);clips[name]=clip
        }
        engine.attach(space)
        engine.connect(space,to:engine.mainMixerNode,format:stereo)
        space.distanceAttenuationParameters.distanceAttenuationModel = .inverse
        space.distanceAttenuationParameters.referenceDistance=4
        space.distanceAttenuationParameters.rolloffFactor=0.28
        space.reverbParameters.enable=true
        space.reverbParameters.loadFactoryReverbPreset(.mediumHall)
        space.reverbParameters.level = -9
        for _ in 0..<16 {
            let v=AVAudioPlayerNode()
            engine.attach(v);engine.connect(v,to:space,format:mono)
            v.renderingAlgorithm = .HRTF
            v.reverbBlend=0.12
            voices.append(v)
        }
        for node in [audience,shower] {
            engine.attach(node);engine.connect(node,to:engine.mainMixerNode,format:stereo)
            node.volume=0
        }
        if let url=export {
            try engine.enableManualRenderingMode(.offline,format:stereo,maximumFrameCount:2048)
            var settings=stereo.settings
            settings[AVLinearPCMIsNonInterleaved]=false
            file=try AVAudioFile(forWriting:url,settings:settings)
        }
        engine.prepare()
        try engine.start()
        audience.scheduleBuffer(clips["crowd"]!,at:nil,options:.loops,completionHandler:nil)
        shower.scheduleBuffer(clips["shower"]!,at:nil,options:.loops,completionHandler:nil)
        audience.play();shower.play()
    }
    private var previous=[0,0]
    func listen(_ match:Match,_ rain:Float,_ focused:Bool=true) {
        engine.mainMixerNode.outputVolume=match.mute || !focused ? 0:match.paused ? 0.18:0.86
        let p=match.players[0].pos
        space.listenerPosition=AVAudio3DPoint(x:p.x*0.83,y:1.75,z:p.z+2.65)
        for (i,a) in match.players.enumerated() {
            let current=Int(a.phase*2)
            if current != previous[i] && a.stride>0.45 && !(i==1 && match.mode == .practice) {
                play("step",at:a.pos)
            }
            previous[i]=current
        }
        shower.volume=rain*0.74
        audience.volume=match.mode == .match ? 0.53:0.21
    }
    func play(_ event:String, at p:V) {
        if event=="point" {
            for s:Float in [-1,1] {emit("applause",V(11*s,3,-5*s),0.63)}
        } else if event=="step" {
            step=(step+1)%3;emit("sole"+String(step),p,0.7)
        } else {emit(event,p,1)}
    }
    private func emit(_ name:String,_ p:V,_ gain:Float) {
        guard let b=clips[name] else {return}
        let node=voices[cursor];cursor=(cursor+1)%voices.count
        node.stop();node.position=AVAudio3DPoint(x:p.x,y:p.y,z:p.z)
        node.volume=gain
        node.scheduleBuffer(b,completionHandler:nil);node.play()
    }
    func writeFrame() throws {
        guard let sink=file else {return}
        let buf=AVAudioPCMBuffer(pcmFormat:stereo,frameCapacity:1470)!
        for _ in 0..<8 {
            let status=try engine.renderOffline(1470,to:buf)
            if status == .success {try sink.write(from:buf);return}
        }
        throw NSError(domain:"Crosscourt.Audio",code:1)
    }
    func finish() {engine.stop();file=nil}
}
