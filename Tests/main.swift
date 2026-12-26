import Foundation
import simd
setbuf(stdout,nil)
let m=Motion(URL(fileURLWithPath:"Assets/motions.json"))
let g=Match(m)
var count=0, worst:Float=0
g.contactTest={i,c,x,y in
 count+=1
 let d=simd_distance(x,y)
 worst=max(worst,d)
 if d>0.05 && count<100 {print("bad",i,c,d,x,y)}
}
for mode in Mode.allCases {
 g.reset(mode)
 var n=0, high=0
 for _ in 0..<500000 {
    if g.state == .ready {g.press(49);if !mode.strict {g.lift(49)}}
    if g.wantsInput && g.queued==nil && g.remaining<0.7 {g.press(49); if !mode.strict {g.lift(49)}}
    if mode.strict && g.remaining<=0.14 {g.lift(49)}
    if let c=g.plan,g.receiver==0 {
      g.keys.remove(0);g.keys.remove(2)
      if abs(c.body.x-g.players[0].pos.x)>1.1 {g.keys.insert(c.body.x>g.players[0].pos.x ? 2:0)}
    }
    let before=g.state
    g.step()
    if before != g.state && g.state == .result {
      n+=1;high=max(high,g.rally)
      if n<6 {print(mode,g.result,g.detail,g.rally,g.ball)}
    }
    if g.state == .over || g.attempts>=9 {break}
 }
 print(mode,g.score,g.hits,g.attempts,n,high,count,worst)
}
precondition(worst<0.05)
var s=Score()
for i in 0..<12 {for _ in 0..<4 {_=s.award(i%2)}}
precondition(s.tie)
for i in 0..<12 {_=s.award(i%2)}
precondition(s.winner==nil)
_=s.award(1);_=s.award(1);precondition(s.winner==1)
s=Score()
for i in 0..<6 {_=s.award(i%2)}
precondition(s.display(1)=="40")
_=s.award(1);precondition(s.display(1)=="AD")
_=s.award(0);precondition(s.display(1)=="40")
g.reset(.match)
g.finish(1,"Net");precondition(g.second && g.score.point==[0,0])
g.setup();g.finish(1,"Out");precondition(!g.second && g.score.point==[0,1])
g.reset(.serve);g.press(49);g.lift(49)
for _ in 0..<482 {g.step()}
precondition(g.hits==0 && g.result=="Missed serve")
for shot in Stroke.allCases {
    let serve=shot == .serve
    let to=V(-2,0,serve ? -5.6:shot == .drop ? -3:-10)
    let f=Flight(V(0,serve ? 2.67:1,12),to,shot,0.4)
    precondition(f.net==0 && simd_distance(f.landing,to)<0.18)
}
print("Scoring, timing and trajectories passed")

// Opposing players running in opposite world directions should take the
// same local steps. Exercise both forward rushes and lateral changes of foot.
for i in 0..<120 {
    let cycle=Float(i)/60
    let velocity=V(5*cos(cycle*3),0,4*sin(cycle*3))
    let a=Athlete(velocity:velocity,phase:cycle,stride:1)
    let b=Athlete(velocity: -velocity,phase:cycle,stride:1)
    let near=a.pose(m,cycle,0), far=b.pose(m,cycle,1)
    for j in Joint.allCases {precondition(simd_distance(near[j],far[j])<0.00001)}
    precondition(near[.LAnkle].x<near[.RAnkle].x)
}
for track in 1...m.poses.count {
    for index in m.poses[track-1].indices {
        let at=m.starts[track-1]+Float(index)/Motion.rate(track)
        let player=Athlete(clip:track,time:at,weight:1)
        let pose=player.pose(m,at)
        precondition(pose.joints.allSatisfy{simd_length($0).isFinite})
    }
}
g.reset(.match)
for i in 1...5 {g.press(17);precondition(g.weather==i%5)}
g.press(12);g.press(34)
precondition(g.fast && g.showFPS && g.state == .ready)
print("All motion tracks, mirrored footwork and settings passed")

// Layered locomotion must not move the racket away from its authored
// impact key, even during a sprint or on the mirrored side.
for k in 2...7 {
    let authored=m.sample(k,0)
    for side in 0...1 {
        let runner=Athlete(velocity:V(5,0,1),phase:0.27,stride:1,clip:k,time:0,weight:1)
        let contact=runner.pose(m,0,side)
        precondition(simd_distance(contact.sweet,authored.sweet)<0.002)
    }
}
let moving=Athlete(velocity:V(5,0,0),phase:0.25,stride:1,clip:2,time: -0.46,weight:1)
let prepared=moving.pose(m,0)
let planted=Athlete(clip:2,time: -0.46,weight:1).pose(m,0)
precondition(prepared[.LAnkle].y>0.18 && simd_distance(prepared.sweet,planted.sweet)<0.001)
print("Layered footwork and six contact keys passed on both court ends")

// Verify the shipped capture really changes the legs without changing
// the authored sweet spot at impact, independently of the runtime sampler.
let source=try! JSONDecoder().decode(Motion.Pack.self,from:Data(contentsOf:URL(fileURLWithPath:"Assets/motions.json")))
for k in 2...4 {
    let track=source.motions[source.motions.keys.sorted()[k-1]]!
    var lift:Float=0
    for frame in track.frames {
        let pose=m.sample(k,frame.t)
        for foot:Joint in [.LAnkle,.RAnkle] {
            lift=max(lift,abs(pose[foot].y-frame.joints[String(describing:foot)]![2]))
        }
        if abs(frame.t)<0.0001 {
            for j:Joint in [.RHand,.racketTip,.racketThroat] {
                let a=frame.joints[String(describing:j)]!
                precondition(simd_distance(pose[j],V(a[0],a[2],-a[1]))<0.001)
            }
        }
    }
    precondition(lift>0.01 && lift<0.13)
}
print("Capture retargeting changed ankle paths and preserved authored impact positions")

for side:Float in [-1,1] {
    for phone in [false,true] {
        let volley=Match(m)
        volley.racketMode=phone;volley.press(23)
        precondition(volley.volleyDrill && volley.drill==2)
        volley.feedX=side*1.45;volley.feedZ=9.6
        volley.start()
        precondition(volley.volleyWindow)
        let contact=volley.plan!
        precondition(contact.tick<volley.flight!.first && contact.track==(side>0 ? 7:5))
        while volley.state == .live && volley.remaining>0.5 {volley.step()}
        if phone {volley.swing(.drive,.zero,0,side>0,0)}
        else {volley.press(49);volley.lift(49)}
        for _ in 0..<500 where volley.state == .live {volley.step()}
        print("Volley",side,phone,contact.track,contact.aim.y,volley.result,volley.rally)
        precondition(volley.rally==2 && volley.result=="In" && volley.drill==2)
    }
}
let net=Match(m)
net.racketMode=true;net.reset(.match);net.press(14)
precondition(net.netRush)
net.rally=2
net.players[0].pos=V(0,0,4.2)
net.send(1,V(0,1.4,-11),V(1,0,10),.drive,0.4,0)
precondition(net.volleyWindow)
for _ in 0..<500 where net.state == .live {net.step()}
precondition(net.rally==3 && net.state == .result)
net.setup();net.rally=2
net.send(0,V(0,1.1,11),V(0,0,-5.8),.slice,0.1,0)
for _ in 0..<600 where net.receiver==1 && net.state == .live {net.step()}
print("AI approach",net.aiRush,net.rally,net.players[1].pos)
precondition(net.aiRush)
for _ in 0..<130 where net.state == .live {net.step()}
net.send(0,V(0,1.25,10),V(-1.2,0,-10.1),.drive,0.3,0)
let interception=net.plan!
print("AI volley",interception.track,interception.tick,net.flight!.first)
precondition(interception.tick<net.flight!.first)
for _ in 0..<interception.tick {net.step()}
precondition(net.receiver==0)
print("Net rush, no-swing miss, AI approach and live volley passed")

for phone in [false,true] {
    let lob=Match(m)
    lob.racketMode=phone;lob.press(23);lob.feedX=1.45;lob.feedZ=9.6;lob.start()
    while lob.state == .live && lob.remaining>0.34 {lob.step()}
    if phone {lob.swing(.lob,V(1,0,0),0.95,true,0)}
    else {lob.press(124);lob.press(37);lob.lift(37)}
    for _ in 0..<900 where lob.state == .live {lob.step()}
    let f=lob.flight!
    print("Lob",phone,lob.result,f.landing,f.samples.map{$0.y}.max()!)
    precondition(lob.result=="In" && abs(f.landing.x)<3 && abs(f.landing.z+10.35)<0.15)
    precondition(f.samples.first{$0.z <= -4}!.y>3.2)
}
for depth:Float in [1,4,8,12,15] {
    for power:Float in [0,1] {
        let f=Flight(V(4,0.5,depth),V(-2.85,0,-10.35),.lob,power,0)
        precondition(f.net==0 && abs(f.landing.z+10.35)<0.15 && f.samples.first{$0.z <= -4}!.y>3.2)
    }
}
net.setup();net.rally=4;net.players[1].pos=V(0,0,-3.6);net.aiRush=true
net.send(0,V(0,1,11),V(0,0,-10.35),.lob,0,0)
precondition(!net.aiRush && net.plan!.tick>net.flight!.first)
for _ in 0..<240 {net.step()}
precondition(net.players[1].pos.z < -7)
for point in 0...1 {
    net.setup();net.rally=4;net.score.point=[point,0]
    net.recoverAI(4,true)
    if point==1 {precondition(net.aiRush);net.rally+=2;net.recoverAI(4,true)}
    precondition(!net.aiRush)
    net.rally+=2;net.recoverAI(6,false);precondition(!net.aiRush)
    net.rally+=2;net.recoverAI(6,false);precondition(net.aiRush)
}
print("Lob clearance, retreat and re-approach passed")

for clip in 1...7 {
    for frame in -30...30 {
        let t=Float(frame)/60
        let original=m.sample(clip,t)
        var p=original
        p.balanceTorso(clip==6 ? 1:0.6)
        precondition(abs(simd_distance(p[.pelvis],p[.neck])-0.526)<0.001)
        precondition(p.sweet == original.sweet && p[.RHand] == original[.RHand])
        precondition(p[.LAnkle] == original[.LAnkle] && p[.RAnkle] == original[.RAnkle])
    }
}
print("Torso length, feet and grip passed for 427 poses")

for k in [2,3,4,6] {
    let game=Match(m)
    game.state = .result;game.timer=2
    game.players[0]=Athlete(clip:k,time:0,weight:1)
    var previous=game.players[0].pose(m,0)
    let frames=source.motions[source.motions.keys.sorted()[k-1]]!.frames
    var changed:Float=0, peak:Float=0, angle:Float=0
    for n in 1...60 {
        for _ in 0..<4 {game.step()}
        let a=game.players[0],p=a.pose(m,game.clock)
        let shaft=simd_normalize(p[.racketTip]-p[.RHand])
        let prior=simd_normalize(previous[.racketTip]-previous[.RHand])
        if n>18 {
            peak=max(peak,simd_distance(previous[.RHand],p[.RHand]))
            angle=max(angle,acos(limit(simd_dot(shaft,prior),-1,1)))
        }
        if n<20 {
            let frame=frames.first{abs($0.t-a.time)<0.001}!
            let h=frame.joints["RHand"]!
            changed=max(changed,simd_distance(p[.RHand],V(h[0],h[2],-h[1])))
            if k==3 {precondition(simd_distance(p[.LHand],p[.RHand]+shaft*0.1)<0.005)}
        }
        if k==3 && n<=28 {precondition(simd_distance(p[.LHand],p[.RHand]+shaft*0.1)<0.005)}
        previous=p
    }
    precondition(peak<0.07 && angle<0.30)
    print("Recovery",k,changed,peak,angle)
    precondition(changed>0.02 && game.players[0].weight==0)
    let ready=Athlete().pose(m,game.clock)
    precondition(simd_distance(previous.sweet,ready.sweet)<0.001)
}

for k in [2,3,5,7] {
    let front=V(0,0,1)
    var last=V.zero, maxRoll:Float=0, maxShaft:Float=0, prior=V.zero
    for n in -30...30 {
        let p=m.sample(k,Float(n)/60)
        let shaft=simd_normalize(p[.racketTip]-p[.RHand])
        let normal=simd_normalize(simd_cross(shaft,simd_cross(front+p.faceOffset,shaft)))
        precondition(normal.x.isFinite && abs(simd_dot(normal,shaft))<0.001)
        if n == 0 {
            precondition(p.markerWeight==1 && abs(normal.y)>0.04)
            let key=source.motions[source.motions.keys.sorted()[k-1]]!.frames.first{abs($0.t)<0.001}!
            let head=key.joints["racketTip"]!
            precondition(simd_distance(p[.racketTip],V(head[0],head[2],-head[1]))<0.001)
        }
        if n==9 {precondition(p.markerWeight>0.99)}
        if n > -30 {
            maxRoll=max(maxRoll,acos(min(1,abs(simd_dot(normal,last)))))
            maxShaft=max(maxShaft,acos(limit(simd_dot(shaft,prior),-1,1)))
        }
        last=normal;prior=shaft
    }
    print("Racket steps",k,maxRoll,maxShaft)
    precondition(maxRoll<(k>=5 ? 0.35:0.72) && maxShaft<0.72)
}

for k in [6,4] {
    var prior=V.zero,last=V.zero
    for n in -48...30 {
        let p=m.sample(k,Float(n)/60)
        let shaft=simd_normalize(p[.racketTip]-p[.RHand])
        let z=V(0,0,1)+p.faceOffset
        let normal=simd_normalize(z-shaft*simd_dot(z,shaft))
        let step=acos(limit(simd_dot(prior,shaft),-1,1))
        let roll=acos(min(1,abs(simd_dot(last,normal))))
        if n > -48 {
            precondition(step < (k==6 ? 0.80:0.5) && roll < (k==6 ? 1:0.5))
        }
        if k==6 && n==12 {precondition(shaft.y < -0.8)}
        if k==4 {precondition(p.markerWeight==0)}
        if k==6 && n == -8 {precondition(shaft.y < -0.9 && p.markerWeight==1)}
        if k==6 && n==0 {precondition(shaft.y>0.95 && normal.z>0.95 && p.markerWeight==1)}
        precondition(normal.x.isFinite)
        prior=shaft;last=normal
    }
}

let serveKeys=m.poses[5]
precondition(serveKeys.count==3*(source.motions["06_serve_flat"]!.frames.count-1)+1)
for n in -32...35 {
    let p=m.sample(6,Float(n)/180)
    let dir=simd_normalize(p[.racketTip]-p[.RHand])
    let next=m.sample(6,Float(n+1)/180)
    precondition(simd_dot(dir,simd_normalize(next[.racketTip]-next[.RHand]))>0.93)
}
print("Serve drop, overhead contact, follow-through and one-hand wrist continuity passed")

let single=m.sample(4,0)
let shaftAtHit=simd_normalize(single[.racketTip]-single[.RHand])
let planeAtHit=V(0,0,1)+single.faceOffset
precondition(simd_normalize(planeAtHit-shaftAtHit*simd_dot(planeAtHit,shaftAtHit)).z>0.97)
let forward=m.sample(4,0.1)
precondition(forward[.racketTip].y>forward[.RHand].y+0.4)
precondition(forward[.RHand].z<single[.RHand].z)
print("Single-hand string plane and forward extension passed")

// Check post-blend elbow spacing without disturbing either grip or impact.
do {
    var checked=0
    for clip in 1...7 {
        for tick in -30...42 {
            let raw=Athlete(clip:clip,time:Float(tick)/60,weight:1).pose(m,0)
            var spaced=raw
            spaced.spaceElbows()
            precondition(spaced.sweet==raw.sweet && spaced[.RHand]==raw[.RHand] && spaced[.LHand]==raw[.LHand])
            for e in [Joint.RElbow,.LElbow] {
                precondition(simd_length(spaced[e]).isFinite)
            }
            checked+=1
        }
    }
    var tucked=Athlete().pose(m,0)
    tucked[.RElbow]=tucked[.RShoulder]+V(-0.09,-0.24,0)
    let x=tucked[.RElbow].x
    tucked.spaceElbows()
    precondition(tucked[.RElbow].x>x+0.04)
    print("Elbow clearance and fixed grips passed",checked)
}

// Sweep from preparation through recovery at the serve capture rate.
do {
    var samples=0
    for clip in [3,4,6] {
        var prior:Pose?
        var peak:Float=0
        for tick in -180...162 {
            let t=Float(tick)/180
            let a=Athlete(clip:clip,time:t,weight:1)
            let source=a.pose(m,t)
            var p=source
            p.finishArms(a)
            for j in [Joint.RHand,.racketThroat,.racketTip] {precondition(p[j]==source[j])}
            precondition(p.faceOffset==source.faceOffset)
            if clip==3 && (-60...75).contains(tick) {
                let target=p[.RHand]+simd_normalize(p[.racketTip]-p[.RHand])*0.10
                precondition(simd_distance(target,p[.LHand])<0.001)
            }
            if (clip==4 || clip==6) && tick==0 {
                let line=simd_normalize(p[.RHand]-p[.RShoulder])
                precondition(simd_length(simd_cross(line,p[.RElbow]-p[.RShoulder]))<0.085)
            }
            if let previous=prior {
                for j in [Joint.RElbow,.LElbow,.LHand] {
                    let step=simd_distance(p[j],previous[j])
                    precondition(step.isFinite)
                    peak=max(peak,step)
                }
            }
            prior=p
            samples+=1
        }
        precondition(peak<0.08)
        print("Arm sweep",clip,"peak step",peak)
    }
    print("Stroke grips, extension and impact passed",samples)
}

// Approach from both directions. The visual pass may shape the swing
// around impact but must leave the collision anchors intact at contact.
do {
    var count=0
    for (clip,action) in [(7,NetAction.volley),(5,.volley),(5,.slice),(2,.slice),(6,.smash)] {
        for x:Float in [-1,1] {
            let path=simd_normalize(V(x,0,clip==6 ? 1:-1))
            var a=Athlete(netAction:action,pos:path * -1.8,clip:clip)
            var prior:Pose?
            var peak:Float=0
            for n in -126...126 {
                if n%3==0 {for _ in 0..<4 {a.move(.zero,4.6)}}
                a.time=Float(n)/180
                a.weight=ease((a.time+0.56)/0.23)*ease((0.70-a.time)/0.32)
                let raw=a.pose(m,a.time)
                var p=raw
                p.finishArms(a)
                if n==0 {
                    precondition(p.sweet==raw.sweet && p[.RHand]==raw[.RHand] && p.faceOffset==raw.faceOffset)
                }
                precondition(simd_length(p[.racketTip]-p[.RHand]).isFinite)
                if let last=prior {
                    for j in [Joint.RElbow,.LElbow,.RHand,.LHand] {
                        let d=simd_distance(last[j],p[j])
                        precondition(d.isFinite)
                        peak=max(peak,d)
                    }
                }
                prior=p
                count+=1
            }
            precondition(peak<0.09)
            print("Approach",action,clip,x,peak)
        }
    }
    print("Moving net stroke samples",count)
}
// Measure world-space shoe drift during a split, wide run, hit and return.
// The ball of the foot is the contact point. The heel may rise around it.
do {
    var locked=0, lifts=0
    var slip:Float=0, reach:Float=0, bones:Float=0
    for end in 0...1 {
        for mirrored in [true,false] {
            for rate in [30,60,120] {
                var feet=CourtFeet()
                var a=Athlete(size:end==0 ? 1:0.95)
                for frame in 0..<(rate*3) {
                    let now=Float(frame)/Float(rate)
                    a.split=now-0.25
                    let target=local(V(now<0.33 || now>1.45 ? 0:3.7,0,0),end)
                    for _ in 0..<(240/rate) {a.move(target,6.4)}
                    a.clip=2;a.time=now-1.29
                    a.weight=ease((now-0.82)/0.24)*ease((2.02-now)/0.41)
                    var p=a.pose(m,now,end)
                    let old=feet
                    feet.solve(&p,a,end,1/Float(rate),mirrored)
                    for i in 0...1 {
                        let (hip,knee,ankle)=i==0 ? (Joint.LHip,Joint.LKnee,Joint.LAnkle):(.RHip,.RKnee,.RAnkle)
                        precondition(p[ankle].y>0.085 && p[knee].y>0.2)
                        reach=max(reach,simd_distance(p[ankle],p[hip]))
                        if feet.shoes[i].planted {
                            bones=max(bones,abs(simd_distance(p[hip],p[knee])-CourtFeet.thigh),abs(simd_distance(p[knee],p[ankle])-CourtFeet.shin))
                            if frame>0 && old.shoes[i].planted && !feet.wasAirborne {
                                slip=max(slip,simd_distance(feet.shoes[i].ball,old.shoes[i].ball)*a.size)
                                locked+=1
                            }
                        }
                        if p[ankle].y>0.125 {lifts+=1}
                    }
                }
            }
        }
    }
    print("Shoe contacts",locked,"lift samples",lifts,"max drift",slip,"reach",reach,"bone error",bones)
    precondition(locked>300 && lifts>300 && slip<0.0001 && reach<0.96 && bones<0.02)
}

// Walk through the order of play for the feet. Splits leave the ground and
// land low, runs alternate, strokes load before they step in, and a serve
// lands on the front foot with the back leg still in the air.
do {
    func bend(_ p:Pose,_ i:Int)->Float {
        let (hip,knee,ankle)=i==0 ? (Joint.LHip,Joint.LKnee,Joint.LAnkle):(.RHip,.RKnee,.RAnkle)
        let a=simd_normalize(p[hip]-p[knee]),b=simd_normalize(p[ankle]-p[knee])
        return 180-acos(limit(simd_dot(a,b),-1,1))*180 / .pi
    }
    let frame:Float=1/60
    for end in 0...1 {
        for side:Float in [-1,1] {
            // Side is the player's own right when positive.
            var feet=CourtFeet(),a=Athlete()
            var hover=0,low:Float=9,ready:Float=0,high:Float=0
            for n in 0..<110 {
                let t=Float(n)*frame
                a.split=t-0.6
                for _ in 0..<4 {a.move(local(V(t<0.66 ? 0:side*5,0,0),end),6.1)}
                var p=a.pose(m,t,end)
                feet.solve(&p,a,end,frame)
                if n==12 {ready=min(bend(p,0),bend(p,1))}
                if t<0.66 && !feet.shoes[0].planted && !feet.shoes[1].planted {hover+=1;high=max(high,feet.hips)}
                if t>0.6 && t<0.78 {low=min(low,feet.hips)}
                if t<0.45 {precondition(feet.steps.count<=2)}
            }
            // The two split landings come first, then the near foot leads.
            let run=Array(feet.steps.dropFirst(feet.steps.count-4))
            for (x,y) in zip(run,run.dropFirst()) {precondition(x != y)}
            print("Split and run",end,side,"airborne frames",hover,"ready knee",ready,"hips",high,low,feet.steps)
            precondition(hover>=5 && ready>45 && high-low>0.05)
        }
    }
    for (clip,back) in [(2,1),(3,0),(4,0),(5,0)] {
        var feet=CourtFeet(),a=Athlete(clip:clip),order=[(Int,Float)](),load:Float=0,heel:Float=0,moved:Float=0
        for n in -60...45 {
            a.time=Float(n)*frame
            a.weight=ease((a.time+0.85)/0.2)*ease((0.80-a.time)/0.35)
            let source=a.pose(m,0)
            var p=source
            let before=feet
            feet.solve(&p,a,0,frame)
            for i in 0...1 where n > -60 && feet.shoes[i].planted && !before.shoes[i].planted {order.append((i,a.time))}
            if a.time > -0.4 && a.time < -0.15 {load=max(load,bend(p,back))}
            if a.time>0 && a.time<0.16 {heel=max(heel,feet.shoes[back].heel)}
            if n==0 {
                moved=max(simd_distance(p.sweet,source.sweet),simd_distance(p[.RHand],source[.RHand]))
                precondition(feet.shoes[0].planted && feet.shoes[1].planted)
            }
        }
        let early=order.filter{$0.1<0},late=order.filter{$0.1>0.1}
        print("Stroke steps",clip,order.map{"\($0.0==0 ? "L":"R")@"+String(format:"%.2f",$0.1)},"load",load,"heel",heel,"grip",moved)
        // Load the back leg, step in with the front, then bring the back leg round.
        precondition(early.count>=2 && early[early.count-2].0==back && early.last!.0==1-back)
        precondition(late.first?.0==back && load>62 && heel>0.4 && moved<0.001)
    }
    do {
        var feet=CourtFeet(),a=Athlete(clip:6,weight:1),order=[(Int,Float)](),load:Float=0,air=0
        for n in -120...50 {
            a.time=Float(n)*frame
            a.weight=a.time>0.46 ? max(0,1-(a.time-0.46)/0.47):1
            var p=a.pose(m,0)
            let before=feet
            feet.solve(&p,a,0,frame)
            for i in 0...1 where n > -120 && feet.shoes[i].planted && !before.shoes[i].planted {order.append((i,a.time))}
            if a.time > -0.5 && a.time < -0.2 {load=max(load,min(bend(p,0),bend(p,1)))}
            if !feet.shoes[0].planted && !feet.shoes[1].planted {air+=1}
            if n==0 {precondition(!feet.shoes[0].planted && !feet.shoes[1].planted)}
        }
        let down=order.filter{$0.1>0}
        print("Serve steps",order.map{"\($0.0==0 ? "L":"R")@"+String(format:"%.2f",$0.1)},"load",load,"airborne frames",air)
        precondition(load>65 && air>=8 && down.count>=2 && down[0].0==0 && down[0].1<0.25 && down[1].0==1 && down[1].1>0.35)
    }
    print("Split step, alternating strides, loading, step-in and serve landing passed")
}

// Play on with both sets of legs attached. Strides must alternate, feet must
// stay above the grass and no foot may jump across the court between frames.
do {
    let match=Match(m)
    match.reset(.match)
    var feet=[CourtFeet(),CourtFeet()],prior:[(Pose,V)?]=[nil,nil],since=[0,0]
    var taken=0,repeated=0,fastest:Float=0
    for frame in 0..<7200 {
        for _ in 0..<4 {
            if match.state == .over {match.reset(.match)}
            if match.state == .ready && frame%90==0 {match.press(49);match.lift(49)}
            match.keys.removeAll()
            let x=match.players[0].pos.x
            if match.receiver==0,match.wantsInput,let c=match.plan {
                if abs(c.body.x-x)>0.9 {match.keys.insert(c.body.x>x ? 2:0)}
                if match.queued==nil && match.remaining<0.75 {let k=[38,40,49][frame%3];match.press(k);match.lift(k)}
            } else if match.state == .live && abs(x)>0.5 {match.keys.insert(x>0 ? 0:2)}
            match.step()
        }
        for i in 0...1 {
            let a=match.players[i],count=feet[i].steps.last
            var p=a.pose(m,match.clock,i)
            let before=feet[i].steps
            feet[i].solve(&p,a,i,1/60)
            let root=feet[i].lastRoot!
            precondition(p.joints.allSatisfy{simd_length($0).isFinite} && min(p[.LAnkle].y,p[.RAnkle].y)>0.08)
            if let (q,at)=prior[i],simd_distance(at,root)<0.3 {
                for j in [Joint.LAnkle,.RAnkle] {fastest=max(fastest,simd_distance(p[j]+root,q[j]+at)*60)}
            }
            if feet[i].steps != before,feet[i].walking {
                taken+=1
                if feet[i].steps.last==count && frame-since[i]<18 {repeated+=1}
                since[i]=frame
            }
            prior[i]=(p,root)
        }
    }
    print("Match footwork",taken,"running steps",repeated,"on the same foot, fastest",fastest)
    precondition(taken>200 && Float(repeated)<Float(taken)*0.02 && fastest<18)
}

// Reproduce the close-camera one-handed practice return. The intercept
// must leave space for the racket and release the free arm before impact.
do {
    let drill=Match(m)
    drill.reset(.practice);drill.oneHand=true;drill.drill=1
    drill.feedX = -1.04;drill.feedZ=8.9
    drill.start();drill.press(38);drill.lift(38)
    while drill.state == .live && drill.remaining>0.015 {drill.step()}
    let hitter=drill.players[0]
    precondition(hitter.clip==4 && abs(hitter.offset.z)<0.08)
    var p=hitter.pose(m,drill.clock)
    p.finishArms(hitter)
    precondition(p[.RHand].z < p[.RShoulder].z-0.25)
    precondition(p[.LHand].y < p[.LElbow].y && p[.LElbow].y < p[.LShoulder].y)
    print("Backhand spacing and support arm passed")
}
