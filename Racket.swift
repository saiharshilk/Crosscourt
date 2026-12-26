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
    private var axes=GyroOrder()
    var steadyAt=0.0, swingPeak:Float=0, swingUntil=0.0
    // A small movement that has not come forward. It counts if nothing better follows.
    private struct Flick {var at:Double,level:Float,shot:Stroke,aim:V,curve:Float,side:Bool}
    private var flick:Flick?, loadedAt=0.0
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
    // Racket speed through the ball, or plain rotation without a screen angle.
    func strength(_ speed:Float,_ fore:Bool,_ stamp:Double)->Float {
        hasScreen ? window.through(stamp,fore)+speed*0.0004:speed*0.01
    }
    // Shot type from what the racket does: rising through the ball adds
    // topspin, an open face lifts a lob, and cutting down slices or drops.
    func choose(_ gesture:SwingRead,_ stamp:Double)->Stroke {
        guard hasScreen else {return gesture.cut ? .slice:.drive}
        let open=window.open(screen.normal,gesture.forehand),rise=window.climb(stamp)
        if open>0.50 && rise > -0.30 {return .lob}
        // A drop shot is a slice hit softly with the face well open.
        if gesture.cut {return open>0.58 && window.through(stamp,gesture.forehand)<2.4 ? .drop:.slice}
        // A closed face only clears the net by brushing up the ball.
        return rise>0.55 || open < -0.30 ? .top:.drive
    }
    // How much more the swing wraps around the body than its calibration did.
    func swerve(_ arc:V,_ reference:V)->Float {
        simd_dot(direction(gravity),direction(arc))-simd_dot(direction(gravity),direction(reference))
    }
    // Direction follows the string bed. The swing path adds a little, measured
    // against the same player's calibration swing.
    func aim(_ arc:V,_ p:CourtPose,base:CourtPose,_ shot:Stroke)->V {
        let sign:Float=g.leftGrip ? -1:1
        let normal=screen.normal
        let face=hasScreen && normal.z>0 ? -normal:normal
        let fore=shot == .serve || g.forehand ?? (simd_dot(direction(arc),direction(patterns[0]))>simd_dot(direction(arc),direction(patterns[1])))
        let reference=shot == .serve ? patterns[2]:fore ? patterns[0]:patterns[1]
        let x=limit(swerve(arc,reference)*(hasScreen ? 0.18:0.62)+(hasScreen ? face.x*sign*0.84:0)+(p.tilt-base.tilt)*0.4,-1,1)
        let lift=limit(window.open(hasScreen ? normal:nil,fore)*0.85,-1,1)
        return V(x,0,lift*0.25)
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
        // Reloading the page starts its count again, which is not a tap.
        let tapped=packet.tap>tapCount;tapCount=packet.tap

        let a=packet.rate,b=packet.gravity,c=packet.acceleration
        // Phones send rotationRate as x, y, z, but the first web spec listed z
        // first. Trust whichever order matches how the phone really turned.
        var rate=axes.read(a,packet.angles,packet.time)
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
        screen.sample(packet.angles,stamp,gap,g.leftGrip,reset:stage==0 && simd_length(rate)<22,rate)
        updateWrist(rate,down,gap)
        let speed=simd_length(rate)
        if hasScreen {
            window.observe(screen.shaft,screen.normal,stamp)
            if packet.angles != nil {rate=screen.neutral(rate)}
        }
        if gap>0.15 || tapped {path.removeAll()}
        let arc=travel(rate,elapsed>0 && elapsed<0.15 ? elapsed:Float(gap),stamp)
        level=simd_length(arc)
        let moved=level>=7
        if moved {lastFlick=stamp}
        guard loss.isEmpty,let p=pose else {return}
        if tapped {tap();return}
        if stage==0 {
            needsLevel=packet.angles.map{abs(ScreenFrame.attitude($0).act(right).z)<0.76} ?? false
            // One missed shoulder or a twitch should not restart the countdown.
            if p.profile || needsLevel || speed>22 || simd_length(down)<4 {
                if stamp-steadyAt>0.30 {stillSince=0}
                return
            }
            steadyAt=stamp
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
        // The swing registers as it starts forward so timing stays crisp. Shot and
        // direction are then refined up to its fastest point.
        if playing,g.state == .live,g.wantsInput,g.release != nil,hasScreen || stamp<swingUntil {
            // The ball decides the wing once the feet are set. Taking the racket
            // back for a backhand looks like a forehand on its own.
            let fore=g.plan.map{[2,7].contains($0.track)} ?? g.forehand ?? true
            let gesture=window.read(stamp,hasScreen ? screen.normal:nil,fore,speed,servePeak,trust:2)
            let force=strength(speed,fore,stamp)
            let late=stamp>=swingUntil
            if late ? force>swingPeak*1.2 && window.swinging(stamp,fore,0.85):force>swingPeak*1.02 {
                if late {
                    // The first movement was only a waggle. This is the swing.
                    g.release=g.remaining-0.14+Float(min(0.06,max(0,now-stamp)))
                    swingUntil=stamp+0.18
                }
                swingPeak=force
                let shot=choose(gesture,stamp)
                g.motionAim=aim(arc,p,base:neutral ?? p,shot)
                if shot != g.queued {
                    g.queued=shot;g.spinEstimate=shot.spin*(0.48+0.6*g.power)
                    g.predict()
                }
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
        // In a point the ball usually settles which wing it is.
        let likely=playing && hasScreen ? g.plan.map{[2,7].contains($0.track)} ?? templateFore:templateFore
        let gesture=window.read(stamp,hasScreen ? screen.normal:nil,likely,speed,servePeak,trust:playing && hasScreen ? 2:0.15)
        if mirror {
            // Judge the stroke at its fastest point, as in play. Keep that
            // label visible during the return to the ready position.
            if speed<22 && stamp-readAt>0.6 {peakSpeed=0}
            let force=gesture == .serve || gesture == .smash ? speed*0.012:strength(speed,gesture.forehand,stamp)
            // Follow a stroke up to its peak. Taking the racket back and coming to
            // rest are not strokes.
            let settling=stamp-readAt>0.12 && stamp-readAt<0.6
            if moved && force>max(hasScreen ? 0.9:0,peakSpeed*(settling ? 1.12:1)) {
                peakSpeed=force;reading=gesture;readAt=stamp
            }
            return
        }
        guard playing else {return}
        if speed<20 && g.state == .ready && simd_length(down)>5 {gravity=mix(gravity,down,0.01)}
        let serving=g.state == .toss
        let delay=Float(min(0.06,max(0,now-stamp)))
        let reach=g.tolerance
        guard g.wantsInput,g.release==nil,
              serving ? g.remaining<=0.95:abs(g.remaining-0.14+delay)<=reach else {
            // The take-back often starts before the timing window opens.
            if g.release==nil && g.state == .live && window.loading(stamp,likely) {loadedAt=stamp}
            path.removeAll();flick=nil;return
        }
        let started=moved || (g.volleyWindow && level>=4.5)
        let side=serving || gesture.forehand
        let shot:Stroke=serving ? .serve:choose(gesture,stamp)
        let aimed=aim(arc,p,base:base,shot)
        let curve=serving ? 0:swerve(arc,side ? patterns[0]:patterns[1])*(g.leftGrip ? -0.6:0.6)
        if hasScreen && !serving {
            // Time the hit from the forward swing. Taking the racket back is
            // preparation, however early it starts.
            let back=window.loading(stamp,likely)
            if back || !started || !window.swinging(stamp,likely,g.volleyWindow ? 0.45:0.85) {
                if back {loadedAt=stamp;flick=nil}
                else if started && stamp-loadedAt>0.6 && level>(flick?.level ?? 0) {
                    flick=Flick(at:flick?.at ?? stamp,level:level,shot:shot,aim:aimed,curve:curve,side:side)
                }
                // Once the ball is here, take a wrist flick from when it began,
                // or a swing that is still on its way.
                guard g.remaining<0.07 else {return}
                if let f=flick {
                    // A real swing in the last moments still takes over.
                    flick=nil;path.removeAll();coolUntil=stamp+0.42;swingPeak=0.85;swingUntil=stamp+0.18
                    g.swing(f.shot,f.aim,f.curve,f.side,delay+Float(stamp-f.at))
                    return
                }
                guard started && speed>45 else {return}
            }
            flick=nil
        } else if !started {return}
        path.removeAll();coolUntil=stamp+0.42
        swingPeak=strength(speed,side,stamp);swingUntil=stamp+(hasScreen ? 0.18:0.6)
        g.swing(shot,aimed,curve,side,delay)
    }
}
