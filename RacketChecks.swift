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
        r.input(Packet(id:"test",seq:seq,time:t,rate:[x,y,z],gravity:[0,9.8,0],acceleration:[0,0,0],tap:0),t)
    }
    for _ in 0..<9 {packet(0,0,0)};r.stillSince-=1.3;packet(0,0,0)
    precondition(r.stage==1)
    for sign:Float in [1,-1,1] {
        r.coolUntil=0;packet(0,0,0);packet(46*sign,7,4);packet(0,0,0)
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
    let start=g.players[0].pos
    let c=Contact(tick:1,aim:.zero,body:start+V(0.58,0,0),track:2,shot:.drive)
    g.plan=c
    for _ in 0..<60 {g.humanMove(c)}
    precondition(g.players[0].pos==start)
    r.key(45);g.queued = .drive
    for _ in 0..<60 {g.humanMove(c)}
    precondition(g.players[0].pos==start)
    r.key(45)
    for left in [false,true] {
        g.leftGrip=left
        g.reset(.serve);r.pause();r.started=false;r.tap()
        precondition(g.state == .toss)
        while g.remaining>0.14 {g.step()}
        r.coolUntil=0;packet(0,0,0);packet(43,10,5)
        precondition(g.release != nil)
        for _ in 0..<100 {g.step()}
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
            r.coolUntil=0;packet(0,0,0);packet(41,9,6)
        }
        g.step()
        if g.rally==2 {break}
    }
    precondition(g.rally==2 && g.report.contains("rpm"))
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
