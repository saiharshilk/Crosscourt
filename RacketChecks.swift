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
