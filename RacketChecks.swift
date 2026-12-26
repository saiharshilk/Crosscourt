import Cocoa
import simd

// Run from a separate CLI process. Do not start a camera or use stored credentials.
func checkRacket(_ g:Match) {
    var frame=ScreenFrame()
    frame.sample([0,0,-90],1,0.04,false,reset:true)
    precondition(simd_distance(frame.shaft,right)<0.001 && simd_distance(frame.normal,-front)<0.001)
    for _ in 0..<20 {frame.sample([-90,90,0],2,0.04,false,reset:false)}
    precondition(simd_distance(frame.shaft,up)<0.001 && simd_distance(frame.normal,-front)<0.001)
    for _ in 0..<20 {frame.sample([45,0,-90],3,0.04,false,reset:false)}
    precondition(abs(frame.normal.x)>0.69 && abs(simd_dot(frame.normal,frame.shaft))<0.0001)
    let r=Racket(g)
    let base=CourtPose(left:.init(0.36,0.48),right:.init(0.64,0.48),lw:nil,rw:nil,le:nil,re:nil,hips:.init(0.5,0.88),nose:nil)
    var tracker=TurnTracker()
    func observe(_ time:Double,_ profile:Bool)->CourtPose? {
        tracker.resolve(time) { key,_ in
            switch key {
            case .leftShoulder:return profile ? nil:base.left
            case .rightShoulder:return profile ? base.center:base.right
            case .neck:return base.center
            case .rightWrist:return .init(0.24,0.52)
            default:return nil
            }
        }
    }
    precondition(observe(0,true)==nil)
    precondition(observe(1,false)?.profile==false)
    let partial=observe(2.4,true)
    precondition(partial?.profile==true && partial?.width==base.width && partial?.rw?.x==0.24)
    precondition(observe(2.6,false)?.profile==false)
    precondition(observe(5.8,true)==nil)
    print("Single shoulder, reacquisition and profile expiry passed")
    var turned=base
    turned.profile=true;turned.left.x+=0.15;turned.right.x+=0.15;turned.hips?.x+=0.15
    precondition(Racket.movement(turned,base) == .zero)
    let probe=Racket(g)
    probe.pose=base;probe.stage=4;probe.simulationClock=5;probe.poseAt=3.8
    probe.phoneAt=5;probe.previewAt=5;probe.lastFlick=4.9
    precondition(probe.loss.isEmpty)
    probe.previewAt=4.5;precondition(!probe.loss.isEmpty)
    probe.previewAt=5;probe.poseAt=3.2;precondition(!probe.loss.isEmpty)
    // Synthetic inputs in the demonstrated order, in shoulder-width units.
    let examples:[(Float,Float,Float,Float,Float,SwingRead)]=[
        (0.8,0.3,0.1,-1,90,.fore),(-0.7,0.3,0.1,1,90,.back),
        (0.3,-0.5,-0.7,-1,130,.serve),(0.7,0.2,0,-1,80,.fore),
        (-0.6,0.2,0,1,110,.back),(0.4,-0.6,-0.8,-1,120,.serve),
        (0.7,0,0.5,-1,70,.foreCut),(-0.6,0,0.5,1,80,.backCut),
        (0.4,-0.8,-0.4,-1,210,.smash)]
    for (x,a,b,z,speed,expected) in examples {
        var history=SwingWindow(),body=base
        body.rw=base.center+CourtPose.Point(x,a)*base.width
        history.observe(body,false,base.width,1)
        body.rw=base.center+CourtPose.Point(x,b)*base.width
        history.observe(body,false,base.width,1.2)
        precondition(history.read(1.2,V(0,0,z),true,speed,125)==expected)
    }
    print("Nine synthetic swings and bounded camera dropout passed")
    var occlusion=base,fit=WristFit()
    occlusion.re = .init(0.74,0.61);occlusion.rw = .init(0.84,0.69)
    _=fit.measure(occlusion,false,1)
    _=fit.measure(occlusion,false,1.11)
    occlusion.rw=nil
    let guess=fit.measure(occlusion,false,1.22)
    precondition(guess != nil && simd_distance(guess!,SIMD2<Float>(0.84,0.69))<0.07)
    precondition(fit.measure(occlusion,false,1.4)==nil)
    print("Screen axis, neutral forehand, serve and brief wrist loss passed")
    var move=base
    move.left.x+=0.17;move.right.x+=0.17;move.hips?.x+=0.17
    precondition(Racket.movement(move,base).x>0.85 && Racket.movement(base,base) == .zero)
    move.left.x-=0.24
    precondition(Racket.movement(move,base) == .zero)
    r.paired=true;g.racketMode=true;r.pause();r.pose=base
    var seq=0
    func packet(_ x:Float,_ y:Float,_ z:Float) {
        seq+=1
        let t=r.now
        r.poseAt=t
        r.input(Packet(id:"test",seq:seq,time:Double(seq)*20,rate:[x,y,z],gravity:[0,9.8,0],acceleration:[0,0,0],tap:0),t)
    }
    for _ in 0..<9 {packet(0,0,0)};r.stillSince-=1.3;packet(0,0,0)
    precondition(r.stage==1)
    for sign:Float in [1,-1,1] {
        r.coolUntil=0;packet(0,0,0);for _ in 0..<20 {packet(20*sign,0,0)};packet(0,0,0)
    }
    precondition(r.stage==4 && r.patterns.count==3 && !r.playing)
    precondition(r.mirror)
    let before=r.mirrorPose()
    for i in 1...12 {
        r.phoneAt=r.now-0.017;packet(52,0,0)
        if i<6 {precondition(g.bodyInput == .zero)}
    }
    let after=r.mirrorPose()
    precondition(simd_distance(before[.RHand],after[.RHand])>0.01)
    precondition(simd_distance(before[.racketTip],after[.racketTip])>0.05)
    precondition(before[.RAnkle]==after[.RAnkle] && before[.LAnkle]==after[.LAnkle])
    precondition(g.chasing)
    r.key(45);precondition(r.planted)
    r.key(45);precondition(!g.chasing && !r.planted)
    let start=g.players[0].pos
    let c=Contact(tick:1,aim:.zero,body:start+V(0.58,0,0),track:2,shot:.drive)
    g.plan=c
    for _ in 0..<60 {g.humanMove(c)}
    precondition(g.players[0].pos==start)
    g.queued = .drive
    g.players[0].velocity=V(3,0,0)
    for _ in 0..<60 {g.humanMove(c)}
    precondition(g.players[0].pos==start && g.players[0].velocity == .zero)
    var lean=base
    lean.left.x+=0.09;lean.right.x+=0.09;lean.rw = .init(0.04,0.42)
    precondition(Racket.movement(lean,base) == .zero)
    r.playing=true;g.state = .live
    r.simulationClock=50
    for i in 0..<720 {
        r.simulationClock=50+Double(i)/240;r.phoneAt=r.now;r.poseAt=r.now
        var p=base
        p.left.x-=0.17;p.right.x-=0.17;p.hips?.x-=0.17
        r.pose=p;r.update(true);g.humanMove(c)
        precondition(g.players[0].pos.x<=start.x)
    }
    let step=start.x-g.players[0].pos.x
    precondition(step>1 && step<2.75)
    r.pose=base;r.update(true);precondition(g.bodyInput == .zero)
    r.simulationClock=nil;r.phoneAt=r.now;r.poseAt=r.now;r.pause()
    g.players[0].pos=start
    print("Stationary drift, opposing assist and bounded left step passed")
    r.key(45);r.key(45);g.queued = .drive
    for _ in 0..<60 {g.humanMove(c)}
    precondition(g.players[0].pos==start)
    r.key(45)
    r.key(45);precondition(g.chasing)
    for x:Float in [-3.5,3.5] {
        for hit in [false,true] {
            g.reset(.practice);g.feedX=x;g.feedZ=8.5;g.start()
            g.bodyInput=V(-x,0,0)
            for _ in 0..<600 where g.state == .live && g.rally==1 {
                if hit && g.remaining<=0.14 && g.release==nil {
                    g.swing(.drive,.zero,0,x>0,0)
                }
                g.step()
            }
            precondition(g.players[0].pos.x*x>1)
            precondition(hit ? g.rally==2:g.rally==1 && g.state == .result)
            if hit {
                let wide=abs(g.players[0].pos.x)
                for _ in 0..<100 {g.step()}
                precondition(abs(g.players[0].pos.x)<wide)
            }
        }
    }
    print("Auto footwork passed both wings, conflicting body input, no-swing misses and recovery")
    // Compare real first bounces for gentle and brisk wrist paths on
    // opposite boxes, including the reported 280 ms early release.
    for box in 0...1 {
        for remaining:Float in [0.89,0.42,0.06] {
            var landing:V?
            for rate:Float in [20,400] {
                g.reset(.serve);g.drill=box;g.setup();r.pause();r.started=false;r.tap()
                precondition(g.state == .toss && g.remaining<=0.95)
                while g.remaining>remaining {g.step()}
                r.coolUntil=0
                for _ in 0..<10 {packet(0,0,0)}
                precondition(g.release==nil)
                for _ in 0..<20 {packet(rate,0,0)}
                precondition(g.release != nil)
                for _ in 0..<480 where g.state != .result {g.step()}
                precondition(g.result=="In" && !g.report.contains("km/h"))
                let spot=g.flight!.landing
                if let previous=landing {precondition(simd_distance(spot,previous)<0.001)}
                landing=spot
            }
        }
    }
    print("12 assisted serves landed in, matching depth and position across wrist speeds")
    for left in [false,true] {
        g.leftGrip=left
        g.reset(.serve);r.pause();r.started=false;r.tap()
        precondition(g.state == .toss)
        while g.remaining>0.42 {g.step()}
        r.coolUntil=0;packet(0,0,0);for _ in 0..<20 {packet(20,0,0)}
        precondition(g.release != nil)
        for _ in 0..<120 {g.step()}
        precondition(!g.report.isEmpty && g.rally==1)
        r.phoneAt-=1;r.update(true)
        precondition(g.paused && !r.playing)
        let time=g.clock;g.step();precondition(g.clock==time)
        packet(0,0,0);r.update(true);precondition(g.paused)
        r.tap();r.poseAt-=1;r.update(true);precondition(g.paused && r.pose==nil)
        r.pose=base;r.poseAt=r.now
    }
    g.leftGrip=false;g.reset(.practice);g.feedX=0.95;g.feedZ=8.5
    r.pause();r.started=false;r.tap()
    for _ in 0..<650 {
        if g.wantsInput && g.remaining<0.155 && g.release==nil {
            r.coolUntil=0;packet(0,0,0);for _ in 0..<12 {packet(41,9,6)}
        }
        g.step()
        if g.rally==2 {break}
    }
    precondition(g.rally==2 && g.report.contains("deep"))
    r.update(false);precondition(!r.playing && g.paused)
    r.focused=true;r.poseAt=r.now;r.phoneAt=r.now
    g.reset(.match);r.pause();r.toss=1;r.tap()
    r.pose?.lw = .init(0.32,0.1);r.update(true)
    precondition(g.state == .toss)
    g.reset(.match);r.toss=2;r.update(true);g.clock+=2.1;r.update(true)
    precondition(g.state == .toss)
    print("Mirror pose, fixed feet, gentle flicks and shoulder rotation checks passed")
    print("Motion simulation passed. Calibration, movement, left and right serves, phone and pose loss, deliberate resume and forehand return.")
}

// Swing a captured stroke in front of a simulated camera and phone during a
// point. The phone sends what Safari would. The camera is noisy and 80 ms late.
struct SwingRig {
    var left=false, zFirst=false, inward=false
    let grip=Q(simd_float3x3(columns:(up,right,-front)))
    let room=Q(angle:.pi/2,axis:right)*Q(angle:0.7,axis:up)
    private var seed:UInt64=88172645463325252
    init(left:Bool,zFirst:Bool,inward:Bool) {self.left=left;self.zFirst=zFirst;self.inward=inward}
    mutating func noise(_ scale:Float)->Float {
        seed^=seed<<13;seed^=seed>>7;seed^=seed<<17
        return (Float(seed%20001)/10000-1)*scale
    }
    // Turn of the racket from a shaft to the right with its face to the Mac.
    func turn(_ shaft:V,_ face:V)->Q {
        let rest=simd_float3x3(columns:(right,-front,simd_cross(right,-front)))
        return Q(simd_float3x3(columns:(shaft,face,simd_cross(shaft,face)))*rest.transpose)
    }
    func racket(_ p:Pose)->(V,V) {
        let shaft=direction(p[.racketTip]-p[.RHand]),face=front+p.faceOffset
        return (shaft,-direction(face-shaft*simd_dot(face,shaft)))
    }
    // The drawn face may swap sides between frames. A phone cannot, so follow
    // one side outwards from contact.
    func path(_ m:Motion,_ clip:Int)->[Q] {
        var out=[Q](repeating:Q(ix:0,iy:0,iz:0,r:1),count:229)
        for way in [1,-1] {
            var last=racket(m.sample(clip,0)).1
            if (last.z>0) != inward {last = -last}
            for i in stride(from:0,through:way>0 ? 96:132,by:1) {
                var (shaft,face)=racket(m.sample(clip,Float(way*i)/240))
                if simd_dot(face,last)<0 {face = -face}
                last=face;out[132+way*i]=turn(shaft,face)
            }
        }
        return out
    }
    func angles(_ q:Q)->[Float] {
        let x=q.act(right),y=q.act(up),z=q.act(front)
        var a=atan2(-y.x,y.y),b=asin(limit(y.z,-1,1)),g=atan2(-x.z,z.z)
        if abs(g)>Float.pi/2 {g-=g>0 ? .pi:-Float.pi;a+=Float.pi;b=Float.pi-b}
        func degrees(_ v:Float)->Float {atan2(sin(v),cos(v))*57.29578}
        let turn=degrees(a)
        return [turn<0 ? turn+360:turn,degrees(b),degrees(g)]
    }
}
func checkSwings(_ g:Match) {
    // Clip, wing, and the shots a coach would accept for it.
    let strokes:[(Int,Bool,Set<Stroke>)]=[(2,true,[.top,.drive]),(3,false,[.top,.drive]),(4,false,[.top,.drive]),(5,false,[.slice])]
    var played=0,scored=[Float]()
    for (left,zFirst,inward) in [(false,false,false),(true,false,false),(false,true,false),(false,false,true)] {
        var rig=SwingRig(left:left,zFirst:zFirst,inward:inward)
        g.reset(.practice);g.leftGrip=left
        let r=Racket(g);r.paired=true;g.racketMode=true;g.close=true;g.autoFeet=true;g.setup();r.pause()
        var now=100.0,seq=0,frame=0,last:Q?,line=[(Double,CourtPose)]()
        var rest=g.m.sample(1,-0.45)
        rest[.RElbow]=rest[.RShoulder]+V(0.18,-0.24,-0.12);rest[.RHand]=rest[.RElbow]+V(0.12,-0.06,-0.26)
        func tick(_ pose:Pose,_ turn:Q) {
            now+=1/60;seq+=1;frame+=1;r.simulationClock=now
            let t=left ? Q(ix:turn.imag.x,iy:-turn.imag.y,iz:-turn.imag.z,r:turn.real):turn
            let q=(rig.room*t*rig.grip).normalized
            var w=V.zero
            if let before=last {
                var d=(before.inverse*q).normalized
                if d.real<0 {d=Q(vector:-d.vector)}
                let sine=simd_length(d.imag)
                if sine>0.00001 {w=d.imag/sine*(2*atan2(sine,d.real)*60*57.29578)}
            }
            last=q
            w=V(limit(w.x,-2000,2000)+rig.noise(1),limit(w.y,-2000,2000)+rig.noise(1),limit(w.z,-2000,2000)+rig.noise(1))
            let down=q.inverse.act(-front)*9.81
            r.input(Packet(id:"test",seq:seq,time:now*1000,rate:zFirst ? [w.z,w.x,w.y]:[w.x,w.y,w.z],gravity:[down.x,down.y,down.z],acceleration:[0,0,0],tap:0,angles:rig.angles(q)),now)
            if frame%3==0 {
                func point(_ j:Joint)->CourtPose.Point {
                    let v=pose[j],depth=2.3+v.z
                    return .init(0.5+(left ? -v.x:v.x)/depth*0.87+rig.noise(0.005),0.52-(v.y-1.25)/depth*1.16+rig.noise(0.005))
                }
                let near:Joint=left ? .RShoulder:.LShoulder,far:Joint=left ? .LShoulder:.RShoulder
                let a=point(near),b=point(far),profile=b.x-a.x<0.11
                let middle=(a+b)/2,half=r.neutral.map{$0.width/2} ?? 0.08
                let hand=point(.RHand),elbow=point(.RElbow)
                line.append((now+0.04,CourtPose(left:profile ? middle-CourtPose.Point(half,0):a,right:profile ? middle+CourtPose.Point(half,0):b,
                    lw:left ? hand:nil,rw:left ? nil:hand,le:left ? elbow:nil,re:left ? nil:elbow,hips:point(.pelvis),nose:nil,profile:profile)))
            }
            while let (stamp,body)=line.first,stamp+0.04<=now {
                line.removeFirst();r.pose=body;r.poseAt=stamp;r.previewAt=stamp
                r.window.observe(body,left,r.neutral?.width ?? body.width,stamp)
            }
            r.update(true)
            for _ in 0..<4 {g.step()}
        }
        let still=Q(ix:0,iy:0,iz:0,r:1)
        func swing(_ path:[Q],_ clip:Int,_ t:Float,_ size:Float) {
            let u=limit(t,-0.55,0.40),k=ease((t+0.75)/0.22)*(1-ease((t-0.38)/0.35))
            var arm=g.m.sample(clip,0);arm.blend(g.m.sample(clip,u),size)
            var pose=rest;pose.blend(arm,k)
            tick(pose,simd_slerp(still,simd_slerp(path[132],path[132+Int((u*240).rounded())],size),k))
        }
        for _ in 0..<130 {tick(rest,still)}
        precondition(r.stage==1)
        for clip in [2,3,6] {
            let path=rig.path(g.m,clip)
            for i in 0..<90 {swing(path,clip,Float(i)/60-0.75,0.7)}
            for _ in 0..<45 {tick(rest,still)}
        }
        precondition(r.stage==4)
        for (clip,fore,shots) in strokes where !inward || !fore {
            let path=rig.path(g.m,clip)
            for size:Float in [0.75,1] {
                g.reset(.practice);g.drill=fore ? 0:1
                g.feedX=(fore == left) ? -1.6:1.6;g.feedZ=8.9
                r.pause();r.coolUntil=0
                for _ in 0..<30 {tick(rest,still)}
                r.started=true;r.playing=true;g.paused=false;g.start()
                var t:Float?,shot:Stroke?,error:Float?
                for _ in 0..<420 where g.state == .live && g.rally<2 {
                    if t==nil && g.receiver==0 && g.plan != nil && g.remaining<0.75 {t = -0.75}
                    if let u=t {swing(path,clip,u,size);t=u+1/60} else {tick(rest,still)}
                    if g.receiver==0 {shot=g.queued ?? shot;error=g.release ?? error}
                }
                precondition(g.rally==2 && shot.map{shots.contains($0)} == true)
                played+=1;scored.append(abs(error ?? 1))
            }
        }
        g.leftGrip=false
    }
    scored.sort()
    // A swing that meets the ball must not be scored from its take-back.
    precondition(scored.last!<0.15 && scored[scored.count/2]<0.09)
    print("Phone swings passed",played,"captured strokes on both hands and gyro orders. Median timing error",Int(scored[scored.count/2]*1000),"ms, worst",Int(scored.last!*1000))
}
