import Cocoa
import simd
import CoreImage

final class Racket {
    let g:Match,link=RacketLink(),camera=CourtCamera()
    var active=true, paired=false, focused=true,playing=false, menu=false
    var qr:NSImage?, certificate:URL?, preview:CGImage?
    var pose:CourtPose?, neutral:CourtPose?
    var identity="",error="", stage=0,tapCount=0,toss=0,previousSeq = -1
    var phoneAt=0.0, poseAt=0.0, previewAt=0.0, stillSince=0.0, coolUntil=0.0
    var gravity=V.zero,patterns=[V](),peak=V.zero,peakSpeed:Float=0
    var armed=false, raised=false,readyAt:Float?
    var tossName:String {["Tap","Free hand","Automatic"][toss]}
    var now:Double {CACurrentMediaTime()}
    var loss:String {
        if !error.isEmpty {return error}
        if !focused {return "Return to Crosscourt"}
        if now-phoneAt>0.45 {return "Phone disconnected · Open Safari"}
        if now-poseAt>0.45 || pose==nil {return "Step into view · Show both shoulders"}
        return ""
    }
    var prompt:String {
        if !loss.isEmpty {return loss}
        return ["Hold still in a comfortable grip","Make a short forehand","Make a short backhand","Make a compact serve motion","Tap the phone to resume"][stage]
    }
    init(_ game:Match) {g=game}
    func pause() {
        playing=false;g.paused=true;g.keys.removeAll();g.bodyInput = .zero;readyAt=nil;armed=false
    }
    func makeQR(_ url:String) {
            let filter=CIFilter(name:"CIQRCodeGenerator")!
            filter.setValue(Data(url.utf8),forKey:"inputMessage")
            let img=filter.outputImage!.transformed(by:CGAffineTransform(scaleX:9,y:9))
            if let cg=CIContext().createCGImage(img,from:img.extent) {self.qr=NSImage(cgImage:cg,size:img.extent.size)}
    }
    func begin() {
        pause()
        link.failed={ [weak self] reason in DispatchQueue.main.async {self?.error=reason;self?.pause()} }
        link.ready={ [weak self] url,cert in DispatchQueue.main.async {
            guard let self=self,self.active else {return}
            self.certificate=cert
            if let bytes=try? Data(contentsOf:cert),let issuer=SecCertificateCreateWithData(nil,bytes as CFData) {
                self.identity=SecCertificateCopySubjectSummary(issuer) as String? ?? ""
            }
            self.makeQR(url)
        }}
        link.receive={ [weak self] packet in
            let stamp=CACurrentMediaTime()
            DispatchQueue.main.async {self?.input(packet,stamp)}
        }
        camera.failure={ [weak self] reason in DispatchQueue.main.async {self?.error=reason;self?.pause()} }
        camera.frame={ [weak self] image,body,time in DispatchQueue.main.async {
            guard let self=self,self.active,self.now-time<0.45 else {return}
            self.preview=image;self.previewAt=time
            if let body=body {self.pose=body;self.poseAt=time}
        }}
        link.start()
    }
    func end(){
        active=false;link.stop();camera.stop();preview=nil
        g.racketMode=false;g.leftGrip=false;g.bodyInput = .zero;g.report=""
        g.setup();g.paused=true
    }
    func reset(){
        pause();stage=0;neutral=nil;patterns=[];stillSince=0;peak = .zero;coolUntil=0
    }
    func key(_ k:Int) {
        if k==5 {NSWorkspace.shared.open(assets.appendingPathComponent("Racket setup.txt"));return}
        if k==3 && !paired,let cert=certificate {NSWorkspace.shared.activateFileViewerSelecting([cert]);return}
        if k==37 && !playing {g.leftGrip.toggle();reset();return}
        if !paired {return}
        if k==15 {reset();return}
        if k==17 && !playing {toss=(toss+1)%3;return}
        if [18,19,20,21].contains(k) {g.press(k);pause();menu=false;return}
        if k==53 || k==35 {pause();menu.toggle();return}
        if k==49 {tap();return}
        if [8,11,12,17,34,46,2,3,45].contains(k) {g.press(k)}
    }
    func tap() {
        guard stage==4 && loss.isEmpty else {return}
        if playing && (g.state == .live || g.state == .toss) {pause();return}
        if !playing {playing=true;menu=false;g.paused=false;coolUntil=now+0.32;return}
        if g.state == .over {g.reset(g.mode);return}
        if g.state == .ready {g.start();readyAt=nil}
    }
    func update(_ isFocused:Bool) {
        focused=isFocused
        if !loss.isEmpty {
            if now-poseAt>0.45 {pose=nil}
            if now-previewAt>0.6 {preview=nil}
            stillSince=0;peak = .zero;pause();return
        }
        guard playing,let p=pose,let base=neutral else {return}
        let move=Self.movement(p,base)
        g.bodyInput=mix(g.bodyInput,move,0.26)
        if g.state == .ready {
            if readyAt==nil {readyAt=g.clock}
            let high=p.raised(!g.leftGrip)
            if (toss==1 && high && !raised) || (toss==2 && g.clock-(readyAt ?? g.clock)>2) {g.start();readyAt=nil}
            raised=high
        } else {readyAt=nil}
    }
    static func movement(_ p:CourtPose,_ base:CourtPose)->V {
        func axis(_ x:Float,_ dead:Float,_ gain:Float)->Float {
            (x<0 ? -1:1)*limit((abs(x)-dead)*gain)
        }
        let w=max(base.width,0.08)
        let lean=(p.hips != nil && base.hips != nil) ? (p.lean-base.lean)*0.38:0
        let x=(p.center.x-base.center.x+lean)/w
        let z=(base.width-p.width)/w
        return V(axis(x,0.13,4.2),0,axis(z,0.14,4.8))
    }
    func input(_ packet:Packet,_ stamp:Double) {
        guard active,now-stamp<0.25,packet.seq>previousSeq else {return}
        if !paired {
            paired=true;tapCount=packet.tap;g.racketMode=true;g.setup();pause();camera.start()
        }
        let gap=stamp-phoneAt
        if gap>0.45 {pause();stillSince=0;peak = .zero}
        phoneAt=stamp;previousSeq=packet.seq
        let tapped=packet.tap != tapCount;tapCount=packet.tap
        guard loss.isEmpty,let p=pose else {return}
        if tapped {tap();return}
        let a=packet.rate,b=packet.gravity,c=packet.acceleration
        let rate=V(a[1],a[2],a[0]),down=V(b[0]-c[0],b[1]-c[1],b[2]-c[2])
        let speed=simd_length(rate)
        if stage==0 {
            if speed>22 || simd_length(down)<4 {stillSince=0;return}
            if stillSince==0 {stillSince=stamp;gravity=down}
            gravity=mix(gravity,down,0.12)
            if stamp-stillSince>1.2 {neutral=p;stage=1;armed=true}
            return
        }
        if playing && g.wantsInput && g.release != nil && stamp<coolUntil-0.30 && speed>peakSpeed {
            // Keep the first crossing for timing and update speed from the
            // following 120 ms so a fast swing isn't scored at its threshold.
            peakSpeed=speed
            let strength=simd_length(patterns[g.state == .toss ? 2 : (g.forehand==true ? 0:1)])
            g.power=limit(speed/max(110,strength))
            g.swingEstimate=speed*0.0174533*0.68*3.6
            g.spinEstimate=(g.queued ?? .drive).spin*(0.48+0.6*g.power)
        }
        guard !menu && stamp>=coolUntil else {return}
        if speed<48 {armed=true}
        if stage<4 {
            if speed>simd_length(peak) && armed {peak=rate}
            if speed<55 && simd_length(peak)>110 {
                patterns.append(peak);stage+=1;peak = .zero;armed=false;coolUntil=stamp+0.65
            }
            return
        }
        guard playing,let base=neutral else {return}
        if speed<20 && g.state == .ready && simd_length(down)>5 {gravity=mix(gravity,down,0.01)}
        let serving=g.state == .toss
        let reference=serving ? patterns[2]:(simd_dot(direction(rate),direction(patterns[0]))>simd_dot(direction(rate),direction(patterns[1])) ? patterns[0]:patterns[1])
        let strength=simd_length(reference)
        guard armed,speed>max(82,min(170,strength*0.47)),g.wantsInput,g.remaining<0.53,g.release==nil else {return}
        armed=false;peakSpeed=speed;coolUntil=stamp+0.42
        let sign:Float=g.leftGrip ? -1:1
        let yaw=simd_dot(direction(gravity),direction(rate))
        let roll=simd_cross(direction(gravity),direction(down))
        let wrist=g.leftGrip ? p.lw:p.rw
        let height=wrist.map{(p.center.y-$0.y)/base.width} ?? 0
        let lift=limit(roll.x*0.65+roll.z*sign*0.55+height*0.45,-1,1)
        let strengthRatio=limit(speed/max(110,strength))
        let shot:Stroke=serving ? .serve:lift>0.65 && strengthRatio<0.8 ? .lob:lift>0.15 ? .top:lift < -0.18 ? (strengthRatio<0.53 ? .drop:.slice):.drive
        let side=reference==patterns[0]
        let aimX=limit((yaw-simd_dot(direction(gravity),direction(reference)))*0.62+roll.y*0.72+(p.tilt-base.tilt)*0.64,-1,1)
        let aim=V(aimX,0,limit(0.55-strengthRatio+lift*0.25,-1,1))
        let spin=shot.spin*(0.48+strengthRatio*0.6)
        let delay=Float(min(0.06,max(0,now-stamp)))
        g.swing(shot,strengthRatio,aim,yaw*sign*0.95,speed*0.0174533*0.68*3.6,spin,side,delay)
    }
}
