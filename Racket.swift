import Cocoa
import simd
import CoreImage

final class Racket {
    let g:Match,link=RacketLink(),camera=CourtCamera()
    var window=SwingWindow(),reading:SwingRead?,readAt = -10.0
    // Integrated angular travel. Opposing jitter cancels and one spike
    // cannot reach the threshold. Timestamps on the phone are milliseconds.
    var path:[(Double,V)]=[]
    func travel(_ rate:V,_ elapsed:Float,_ stamp:Double)->V {
        path.removeAll {stamp-$0.0>0.52}
        let step=rate*min(0.06,max(0,elapsed))
        path.append((stamp,step/max(1,simd_length(step)/3)))
        return path.reduce(V.zero){$0+$1.1}
    }
    var needsLevel=false
    var screen=ScreenFrame(),fit=WristFit()
    var fittedHand:CourtPose.Point?, elbowTarget:V?
    var lastPoseStamp = -1.0
    var hasScreen:Bool {screen.calibrated && now-screen.lastAngleTime<0.55}
    var active=true, paired=false, focused=true,playing=false, menu=false
    var qr:NSImage?, certificate:URL?, preview:CGImage?
    var pose:CourtPose?, neutral:CourtPose?
    var identity="",error="", stage=0,tapCount=0,toss=0,previousSeq = -1
    var phoneAt=0.0, poseAt=0.0, previewAt=0.0, stillSince=0.0, coolUntil=0.0
    var gravity=V.zero,patterns=[V](),peak=V.zero,peakSpeed:Float=0
    var armed=false, raised=false,readyAt:Float?
    var mirror:Bool {paired && !started && !menu}
    var planted:Bool {get {g.lockFeet} set {g.lockFeet=newValue}}
    var footwork:String {g.chasing ? "Auto move":planted ? "Feet locked":"Step to move"}
    var stepOrigin:Float?
    var started=false, stepSince=0.0,stepSign:Float=0
    var lastUp=V.zero,lastTime:Double=0
    var wrist=V.zero, twist=V.zero, neutralUp=V.zero, arm=V.zero
    var calibrationSpeed:Float=0,servePeak:Float=0,level:Float=0, lastFlick=0.0, baseSamples=0
    var centreSum=SIMD2<Float>.zero,widthSum:Float=0
    var tossName:String {["Tap","Free hand","Automatic"][toss]}
    var simulationClock:Double?
    var now:Double {simulationClock ?? CACurrentMediaTime()}
    // Allow a brief complete Vision dropout only during a moving swing
    // with fresh video and phone packets. Never advance poseAt here.
    var bridging:Bool {
        stage>=1 && now-poseAt<=1.65 && now-previewAt<0.21 &&
            now-phoneAt<0.21 && lastFlick>0 && now-lastFlick<0.55
    }
    var loss:String {
        if !error.isEmpty {return error}
        if !focused {return "Return to Crosscourt"}
        if now-phoneAt>0.45 {return "Phone disconnected · Open Safari"}
        if (now-poseAt>0.45 && !bridging) || pose==nil {return "Step into view · Show both shoulders"}
        return ""
    }
    func updateHand() {
        let sign:Float=g.leftGrip ? -1:1
        if let p=pose {
            if lastPoseStamp != poseAt {
                fittedHand=fit.measure(p,g.leftGrip,poseAt);lastPoseStamp=poseAt
            }
            // Convert camera pixels to metres from the shoulder, correcting
            // the 4:3 aspect ratio. Do not inflate reach during a torso turn.
            let width=max(0.10,p.width,(neutral?.width ?? 0)*0.8)
            let scale:Float=0.43/width
            let sh=g.leftGrip ? p.left:p.right
            func position(_ v:CourtPose.Point)->V {
                V(0.20+(v.x-sh.x)*scale*sign,1.305-(v.y-sh.y)*scale*0.75,-0.25)
            }
            if let elbow=g.leftGrip ? p.le:p.re {
                let goal=position(elbow)
                elbowTarget=mix(elbowTarget ?? goal,goal,0.42)
            } else {elbowTarget=nil}
            if let hand=fittedHand {
                var target=position(hand)
                let high=ease((target.y-1.30)/0.23)
                let reach=limit(abs(target.x-0.21)/0.64)
                target.z = -0.48+reach*0.34+high*0.32
                target.z=min(target.z,-0.09)
                arm=mix(arm,target,arm == .zero ? 1:0.44)
            }
        }
    }
    var prompt:String {
        if !loss.isEmpty {return loss}
        return ["Hold still in a comfortable grip","Make a short forehand","Make a short backhand","Make a compact serve motion","Tap the phone to resume"][stage]
    }
    let previousCamera:Bool
    init(_ game:Match) {g=game;previousCamera=game.close}
    func pause() {
        path.removeAll();playing=false;stepOrigin=nil;stepSince=0;stepSign=0;g.paused=true;g.keys.removeAll();g.bodyInput = .zero;readyAt=nil;armed=false
    }
    func makeQR(_ url:String) {
            let filter=CIFilter(name:"CIQRCodeGenerator")!
            filter.setValue(Data(url.utf8),forKey:"inputMessage")
            let img=filter.outputImage!.transformed(by:CGAffineTransform(scaleX:9,y:9))
            if let cg=CIContext().createCGImage(img,from:img.extent) {self.qr=NSImage(cgImage:cg,size:img.extent.size)}
    }
    func begin() {
        pause()
        g.close=true;g.autoFeet=true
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
            if let body=body {
                self.pose=body;self.poseAt=time
                self.window.observe(body,self.g.leftGrip,self.neutral?.width ?? body.width,time)
            }
        }}
        link.start()
    }
    func end(){
        active=false;link.stop();camera.stop();preview=nil
        g.netRush=false;g.close=previousCamera;g.racketMode=false;planted=false;g.leftGrip=false;g.bodyInput = .zero;g.report=""
        g.setup();g.paused=true
    }
    func reset(){
        pause();window=SwingWindow();reading=nil;fit=WristFit();screen=ScreenFrame();fittedHand=nil;elbowTarget=nil;lastPoseStamp = -1;started=false;neutralUp = .zero;twist = .zero;stage=0;neutral=nil;patterns=[];stillSince=0;peak = .zero;coolUntil=0
    }
    func key(_ k:Int) {
        if k==5 {NSWorkspace.shared.open(assets.appendingPathComponent("Racket setup.txt"));return}
        if k==3 && !paired,let cert=certificate {NSWorkspace.shared.activateFileViewerSelecting([cert]);return}
        if k==37 && !playing {g.leftGrip.toggle();g.setup();reset();return}
        if !paired {return}
        if k==15 {reset();return}
        if k==45 && !menu {
            if g.chasing {g.autoFeet=false;planted=true}
            else if planted {planted=false}
            else {g.autoFeet=true}
            g.bodyInput = .zero;stepSign=0;stepOrigin=nil
            return
        }
        if k==17 && !playing {toss=(toss+1)%3;return}
        if [18,19,20,21,23].contains(k) {g.press(k);pause();started=false;menu=false;return}
        if k==53 || k==35 {pause();menu.toggle();return}
        if k==49 {tap();return}
        if [8,11,12,14,17,34,46,2,3,45].contains(k) {g.press(k)}
    }
    func tap() {
        guard stage==4 && loss.isEmpty else {return}
        if playing && (g.state == .live || g.state == .toss) {pause();return}
        if !playing {
            path.removeAll()
            started=true;playing=true;menu=false;g.paused=false;coolUntil=now+0.16
            if toss==0 && g.state == .ready {g.start()}
            return
        }
        if g.state == .over {g.reset(g.mode);return}
        if g.state == .ready {g.start();readyAt=nil}
    }
    func update(_ isFocused:Bool) {
        focused=isFocused
        updateHand()
        if !loss.isEmpty {
            if now-poseAt>0.45 {pose=nil}
            if now-previewAt>0.6 {preview=nil}
            stillSince=0;peak = .zero;pause();return
        }
        guard playing,let p=pose,let base=neutral else {return}
        // Map a held displacement to one bounded step, never a running command.
        let fresh = !g.chasing && !planted && now-poseAt<0.16 && g.state == .live
        let move=fresh ? Self.movement(p,base).x:0
        let signX:Float=move==0 ? 0:move>0 ? 1:-1
        if signX != stepSign {
            stepSign=signX;stepSince=now;stepOrigin=g.players[0].pos.x
        }
        g.bodyInput = .zero
        if signX != 0,now-stepSince>=0.20,let start=stepOrigin {
            let left=abs(move)*2.7-(g.players[0].pos.x-start)*signX
            g.bodyInput.x=signX*limit((left-0.04)*2)
        }
        if g.state == .ready {
            if readyAt==nil {readyAt=g.clock}
            let high = now-poseAt<0.18 && !p.profile && p.raised(!g.leftGrip)
            if (toss==1 && high && !raised) || (toss==2 && g.clock-(readyAt ?? g.clock)>2) {g.start();readyAt=nil}
            raised=high
        } else {readyAt=nil}
    }
    static func movement(_ p:CourtPose,_ base:CourtPose)->V {
        guard !p.profile else {return .zero}
        // A torso turn changes apparent width and can move just one
        // shoulder. Require both shoulders and a separate body landmark.
        let w=max(0.13,base.width)
        let l=(p.left.x-base.left.x)/w,r=(p.right.x-base.right.x)/w
        guard l*r>0,abs(l-r)<0.23 else {return .zero}
        let sign:Float=l>0 ? 1:-1
        let distance=min(abs(l),abs(r))
        if let h=p.hips,let start=base.hips {
            guard (h.x-start.x)*sign>w*0.22 else {return .zero}
        } else if let n=p.nose,let start=base.nose {
            guard (n.x-start.x)*sign>w*0.32 else {return .zero}
        } else {return .zero}
        return V(sign*limit((distance-0.34)*3.5),0,0)
    }
    func updateWrist(_ rate:V,_ down:V,_ gap:Double) {
        let t=Float(min(0.06,max(0.008,gap)))
        let vertical=direction(down)
        if neutralUp == .zero && simd_length(down)>4 {neutralUp=vertical}
        let tilt=simd_cross(neutralUp,vertical)
        twist=twist*exp(-t*3.3)+rate*(t*0.0174533)
        let sign:Float=g.leftGrip ? -1:1
        let x=sign*(tilt.z*1.55+twist.z+twist.y*0.65)
        let y=tilt.x*1.5+twist.x
        let turn=sign*(twist.y+tilt.y)
        let target=V(limit(x,-1,1),limit(y,-1,1),limit(turn,-1,1))
        wrist=mix(wrist,target,1-exp(-t*34))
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

        let a=packet.rate,b=packet.gravity,c=packet.acceleration
        var rate=V(a[1],a[2],a[0])
        let down=V(b[0]-c[0],b[1]-c[1],b[2]-c[2])
        // Some browser samples lack a gyro reading. Use the change in
        // gravity direction when both readings are close to one g.
        let elapsed=Float((packet.time-lastTime)/1000)
        if rate == .zero && elapsed>0.006 && elapsed<0.1 && lastUp != .zero && abs(simd_length(down)-9.81)<1.2 {
            let step=simd_cross(direction(down),lastUp)
            if simd_length(step)>0.013 {rate=step*(57.29578/elapsed)}
        }
        lastUp=abs(simd_length(down)-9.81)<1.2 ? direction(down):.zero
        lastTime=packet.time
        screen.sample(packet.angles,stamp,gap,g.leftGrip,reset:stage==0 && simd_length(rate)<22)
        updateWrist(rate,down,gap)
        let speed=simd_length(rate)
        if gap>0.15 || tapped {path.removeAll()}
        let arc=travel(rate,elapsed>0 && elapsed<0.15 ? elapsed:Float(gap),stamp)
        level=simd_length(arc)
        let moved=level>=7
        if moved {lastFlick=stamp}
        guard loss.isEmpty,let p=pose else {return}
        if tapped {tap();return}
        if stage==0 {
            needsLevel=packet.angles.map{abs(ScreenFrame.attitude($0).act(right).z)<0.76} ?? false
            if p.profile || needsLevel || speed>22 || simd_length(down)<4 {stillSince=0;return}
            if stillSince==0 {stillSince=stamp;gravity=down;baseSamples=0;centreSum = .zero;widthSum=0}
            gravity=mix(gravity,down,0.12)
            baseSamples+=1;centreSum+=p.center;widthSum+=p.width
            if stamp-stillSince>1.0 && baseSamples>=8 {
                var base=p
                let centre=centreSum/Float(baseSamples),half=widthSum/Float(baseSamples)*0.5
                base.left.x=centre.x-half;base.right.x=centre.x+half
                neutral=base;neutralUp=direction(gravity);twist = .zero;stage=1;armed=true
            }
            return
        }
        if playing,g.state == .live,g.wantsInput,g.release != nil,stamp<coolUntil-0.30,
           let side=g.forehand,hasScreen,g.queued != .slice,g.queued != .lob {
            let follow=window.read(stamp,screen.normal,side,speed,servePeak)
            if follow.cut && follow.forehand==side {
                g.queued = .slice;g.spinEstimate=Stroke.slice.spin*(0.48+0.6*g.power)
                g.predict()
            }
        }
        guard !menu && stamp>=coolUntil else {path.removeAll();return}
        if speed<22 {armed=true}
        if stage<4 {
            if armed {calibrationSpeed=max(calibrationSpeed,speed)}
            if armed && moved && simd_length(arc)>simd_length(peak) {peak=arc}
            if speed<10 && peak != .zero {
                if stage==3 {servePeak=calibrationSpeed}
                calibrationSpeed=0;path.removeAll();patterns.append(peak);stage+=1;peak = .zero;armed=false;coolUntil=stamp+0.32
            }
            return
        }
        guard let base=neutral else {return}
        let templateFore=simd_dot(direction(arc),direction(patterns[0]))>simd_dot(direction(arc),direction(patterns[1]))
        let gesture=window.read(stamp,hasScreen ? screen.normal:nil,templateFore,speed,servePeak)
        if mirror {
            // Let the wrist descend before committing to a slice. Keep
            // the peak label visible during the return to ready position.
            if speed<22 {peakSpeed=0}
            if moved && (speed>peakSpeed || (gesture.cut && stamp-readAt<0.24)) {
                peakSpeed=max(peakSpeed,speed);reading=gesture;readAt=stamp
            }
            return
        }
        guard playing else {return}
        if speed<20 && g.state == .ready && simd_length(down)>5 {gravity=mix(gravity,down,0.01)}
        let serving=g.state == .toss
        let reference=serving ? patterns[2]:(gesture.forehand ? patterns[0]:patterns[1])
        let delay=Float(min(0.06,max(0,now-stamp)))
        let window=g.tolerance
        guard g.wantsInput,g.release==nil,
              serving ? g.remaining<=0.95:abs(g.remaining-0.14+delay)<=window else {
            path.removeAll();return
        }
        guard moved || (g.volleyWindow && level>=4.5) else {return}
        path.removeAll();coolUntil=stamp+0.42
        let sign:Float=g.leftGrip ? -1:1
        let yaw=simd_dot(direction(gravity),direction(arc))
        let roll=simd_cross(direction(gravity),direction(down))
        let wrist=g.leftGrip ? p.lw:p.rw
        let height=wrist.map{(p.center.y-$0.y)/base.width} ?? 0
        let face=hasScreen && screen.normal.z>0.38 ? -screen.normal:screen.normal
        let lift=limit((hasScreen ? face.y*0.85:roll.x*0.65+roll.z*sign*0.55)+height*0.45,-1,1)
        let shot:Stroke=serving ? .serve:gesture.cut ? .slice:lift>0.52 ? .lob:lift>0.15 ? .top:lift < -0.55 ? .drop:lift < -0.18 ? .slice:.drive
        let side=serving || gesture.forehand
        let aimX=limit((yaw-simd_dot(direction(gravity),direction(reference)))*0.62+(hasScreen ? face.x*sign*0.84:roll.y*0.72)+(p.tilt-base.tilt)*0.4,-1,1)
        let aim=V(aimX,0,lift*0.25)
        g.swing(shot,aim,serving ? 0:yaw*sign*0.95,side,delay)
    }
}
