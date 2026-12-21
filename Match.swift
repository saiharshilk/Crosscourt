import Foundation
import simd

enum Mode:String, CaseIterable {
    case match="Exhibition", practice="Ball machine", serve="Serve drill", receive="Return drill"
    var strict:Bool {self == .serve || self == .receive}
}
enum State {case ready,toss,live,result,over}
struct Contact {
    var tick:Int, aim:V, body:V, track:Int, shot:Stroke
}
final class Match {
    var netRush=false,aiRush=false,volleyDrill=false
    var netHits=0, retreatUntil=0
    var volleyWindow:Bool {
        guard state == .live,receiver==0,let c=plan,let f=flight else {return false}
        return c.tick<f.first && (rally>1 || mode == .practice)
    }
    var tolerance:Float {mode.strict ? 0.095:volleyWindow ? 0.40:0.30}
    var autoFeet=true
    var chasing:Bool {racketMode && autoFeet && !lockFeet}
    var racketMode=false, leftGrip=false, lockFeet=false
    var bodyInput=V.zero, motionAim=V.zero
    var sideCurve:Float=0, spinEstimate:Float=0
    var forehand:Bool?
    var report="", reportTime:Float = -10
    func grip(_ p:V,_ i:Int)->V { i==0 && racketMode && leftGrip ? V(-p.x,p.y,p.z):p }
    func swing(_ stroke:Stroke,_ aim:V,_ curve:Float,_ side:Bool,_ delay:Float) {
        guard racketMode && !paused && wantsInput && release==nil && remaining<(state == .toss ? 0.96:volleyWindow ? 0.55:0.53) else {return}
        motionAim=aim;power=state == .toss ? 0.25:0.42;queued=stroke
        release=remaining-0.14+delay
        sideCurve=curve;spinEstimate=stroke.spin*(0.48+0.6*power);forehand=side
        if state == .live {predict()}
    }
    var weather=0, fast=false, showFPS=false
    let m:Motion
    var mode:Mode = .match, state:State = .ready
    var players=[Athlete(),Athlete(size:0.95)]
    var score=Score(), second=false, serving=0, box:Float=1
    var clock:Float=0, timer:Float=0, result="", detail="", last="", feedback="", stamp:Float=0
    var flight:Flight?, tick=0, receiver=0, rally=0, speed=0
    var ball=V.zero, plan:Contact?, bounce:V?, netShake:Float=0
    var keys=Set<Int>(), queued:Stroke?, held:Float=0, release:Float?, power:Float=0
    var oneHand=false, close=false, paused=false, mute=false, difficulty=1
    var feedX:Float=1, feedZ:Float=9, serveX:Float=2.32
    var drill=0, hits=0, attempts=0, lock=false
    var sound:((String)->Void)?
    var contactTest:((Int,Int,V,V)->Void)?
    var pattern:String { ["Forehand","Backhand","Volley"][drill%3] }
    var remaining:Float {
        if state == .toss {return timer}
        guard let c=plan else {return 5}
        return Float(c.tick-tick)*dt
    }
    var wantsInput:Bool { state == .toss && serving==0 || state == .live && receiver==0 && (mode != .serve) }
    var aimX:Float {racketMode ? motionAim.x:axis(124,123)}
    var aimZ:Float {racketMode ? motionAim.z:axis(125,126)}
    func axis(_ a:Int,_ b:Int)->Float {Float((keys.contains(a) ? 1:0)-(keys.contains(b) ? 1:0))}
    func sfx(_ n:String){if !mute {sound?(n)}}
    init(_ motion:Motion) {m=motion; setup()}
    func reset(_ new:Mode) {
        volleyDrill=false;mode=new; score=Score(); attempts=0; hits=0; second=false; drill=0; paused=false; setup()
    }
    func clear() {motionAim = .zero;sideCurve=0;spinEstimate=0;forehand=nil;queued=nil;held=0;power=0;release=nil}
    func setup() {
        aiRush=false;netHits=0;retreatUntil=0
        state = .ready; timer=0;clear(); rally=0; speed=0;flight=nil;plan=nil;bounce=nil
        last="";feedback="";result="";detail=""
        serving = mode == .match ? score.server : mode == .serve ? 0:1
        box = mode == .match ? score.box : (drill%2==0 ? 1:-1)
        players=[Athlete(),Athlete(size:0.95)]
        players[serving].pos=local(V(box*0.86,0,12.24),serving)
        players[1-serving].pos=local(V(box*2.05,0,12.45),1-serving)
        if !lock || attempts==0 {
            feedX=Float.random(in:0.7...2.45)*(drill%3==1 ? -1:1)
            if drill%3==2 {feedX=Float.random(in:-1.65...1.65)}
            feedZ=Float.random(in:7.9...9.6)
            serveX=Float.random(in:1.45...3.1)
        }
        if mode == .practice {
            players[0].pos=V(0,0,drill%3==2 ? 3.3 : 12.35)
            ball=V(0,1.35,-11.6)
        } else {
            var a=players[serving];a.netAction = .none;a.clip=6;a.time = -2;a.weight=1;players[serving]=a
            ball=world(m.sample(6,-2)[.LHand],serving)
        }
    }
    func world(_ p:V,_ i:Int)->V {players[i].pos+local(grip(p,i)*players[i].size,i)}
    func start() {
        if mode == .practice {
            send(1,ball,V(feedX,0,feedZ),.drive,0,0)
        } else {state = .toss; timer=racketMode && serving==0 ? 0.95:2}
    }
    static let shots:[Int:Stroke]=[49:.drive,38:.top,40:.slice,37:.lob,4:.drop]
    func press(_ k:Int) {
        if k==23 {
            reset(.practice);volleyDrill=true;drill=2;setup();return
        }
        if k==14 && chasing && mode == .match {
            netRush.toggle()
            if receiver==0 && state == .live && remaining>0.4 && queued==nil {plan=nil;predict()}
            return
        }
        if k==17 {weather=(weather+1)%5;return}
        if k==12 {fast.toggle();return}
        if k==34 {showFPS.toggle();return}
        if k==53 || k==35 {paused.toggle();keys.removeAll();return}
        if k==8 {close.toggle();return}
        if k==11 {oneHand.toggle();return}
        if k==46 {mute.toggle();return}
        if k==2 && paused {difficulty=(difficulty+1)%4;return}
        if let i=[18,19,20,21].firstIndex(of:k) {reset(Mode.allCases[i]);return}
        if k==15 { reset(mode);return }
        if k==3 && mode != .match {lock.toggle();return}
        if k==45 && mode != .match {volleyDrill=false;drill+=1;let fixed=lock;lock=false;setup();lock=fixed;return}
        if paused {return}
        keys.insert(k)
        guard let shot=Self.shots[k] else {return}
        if state == .over {reset(mode);return}
        if state == .ready {
            start()
            if serving==0 { queued=shot }
            return
        }
        if wantsInput && (queued==nil || release != nil) {clear();queued=shot}
    }
    func lift(_ k:Int) {
        keys.remove(k)
        if let q=queued, Self.shots[k]==q && wantsInput && release==nil {
            release=remaining-0.14
            power=held<0.18 ? 0:limit(held/0.75)
        }
    }
    func timing()->Float? {
        if racketMode {
            if state == .toss {return queued == .serve ? 0:nil}
            guard let d=release,abs(d)<=tolerance else {return nil}
            return d
        }
        if mode.strict {
            guard let delta=release,abs(delta)<=0.095 else {return nil}
            return delta
        }
        guard queued != nil else {return nil}
        if power==0 && release != nil {return 0}
        return release ?? -0.14
    }
    func label()->String {
        guard let d=release else {return "No release"}
        let ms=Int(abs(d)*1000)
        return ms<=12 ? "On time" : "\(ms) ms "+(d>0 ? "early":"late")
    }
    func send(_ i:Int,_ from:V,_ to:V,_ shot:Stroke,_ power:Float,_ err:Float) {
        if i==0 && shot == .lob && (aiRush || players[1].pos.z > -8) {
            retreat()
        }
        let tracked=racketMode && i==0
        let f=Flight(from,to,shot,power,err,tracked ? sideCurve:0,tracked ? spinEstimate:nil)
        if tracked {
            let spot=f.landing
            let zone=f.net>0 ? "Net":String(format:"%.1f m %@  ·  %.1f m deep",abs(spot.x),spot.x<0 ? "left":"right",abs(spot.z))
            report=shot.rawValue+"  ·  "+(shot == .serve ? "Assisted":label())+"  ·  "+zone
            reportTime=clock
        }
        flight=f;ball=from;tick=0;receiver=1-i;rally+=1;state = .live
        plan=nil;speed=f.speed;clear()
        bounce=f.net==0 ? f.landing:nil
        players[receiver].split=0
        sfx(power>0.55 ? "power":"hit")
        predict()
    }
    func serve() {
        let i=serving
        let start=world(m.sample(6,0).sweet,i)
        ball=start
        var target=V(-box*2.34,0,-5.4)
        var pace:Float=second ? 0:0.32, err:Float=0
        if i==0 {
            guard let delta=timing() else {finish(1,"Missed serve",label());return}
            if racketMode {
                target.x = -box*2.05+aimX*0.78
                target.z = -4.9
            } else {target.x+=aimX*1.31;target.z+=aimZ*0.69}
            pace=power;err=limit(delta,-0.36,0.36)*3.8
            feedback=racketMode ? "Assisted serve":mode.strict || power>0 ? label():"Control";stamp=clock
        } else {
            target.x+=Float.random(in:-0.48...0.48);pace=0.12+Float(difficulty)*0.13
            if mode == .receive {target.x = -box*serveX; pace=0.21}
        }
        contactTest?(i,6,world(players[i].pose(m,clock).sweet,i),start)
        send(i,start,local(target,i),.serve,pace,err)
    }
    // Search a band of reachable pre-bounce contacts. A descending lob
    // can be taken later, rather than rejected at the first high sample.
    func volleyPlan(_ f:Flight,_ i:Int,_ depth:Float)->Contact? {
        let a=players[i],pos=local(a.pos,i)
        let pace:Float=i==0 ? (chasing ? 7.6:6.1):4.05+Float(difficulty)*0.67
        var best:Contact?,cost=Float.infinity
        guard f.first>tick+42 && f.net==0 else {return nil}
        let anchors=[5,6,7].map{grip(m.sample($0,0).sweet,i)*a.size}
        for n in stride(from:tick+42,to:f.first,by:3) {
            let b=local(f.samples[n],i)
            if b.z<0.36 || b.y<0.33 || b.y>3.04*a.size {continue}
            let high=b.y>2.02*a.size
            let right=grip(b-pos,i).x>=0
            let k=high ? 6:right ? 7:5
            let anchor=anchors[k-5]
            var target=b-anchor;target.y=0
            let distance=simd_distance(target,pos)
            if distance>max(0,Float(n-tick)*dt-0.09)*pace+0.30 {continue}
            let penalty=abs(target.z-depth)+0.32*distance+abs(b.y-1.18)*0.65+(high ? 2.4:0)
            if penalty<cost {
                cost=penalty
                best=Contact(tick:n,aim:f.samples[n],body:local(target,i),track:k,
                             shot:high ? .overhead:i==0 && queued == .slice ? .slice:.volley)
            }
        }
        return best
    }
    func predict() {
        guard let f=flight else {return}
        let i=receiver
        if mode != .match && i==1 {return}
        if var c=plan,c.tick-tick<52 || (i==0 && chasing) || c.tick<f.first && (i==1 || c.shot == .volley || c.shot == .overhead) {
            if i==0,let shot=queued,c.shot != .overhead && (c.shot != .volley || (racketMode && shot == .slice)) {
                c.shot=shot;plan=c
            }
            return
        }
        let a=players[i]
        let pos=local(a.pos,i)
        let short=local(f.landing,i).z<6.2
        let advance=i==1 ? aiRush || (pos.z<6.6 && rally>=retreatUntil) :
            chasing ? (mode == .practice ? drill%3==2:netRush || short || pos.z<6.6):pos.z<7.5
        if advance && (rally>1 || mode == .practice),
           let c=volleyPlan(f,i,chasing || i==1 ? 3.7:pos.z) {
            plan=c;return
        }
        var z=pos.z
        if i==1 { z=rally==1 ? 12.25 : limit(local(f.landing,i).z+3.25,3.1,12.55) }
        if i==0 && chasing {
            // Pick contact depth once per flight so running cannot shift the intercept.
            let volley=mode == .practice && drill%3==2
            z=volley ? 5.4:limit(f.landing.z+3.4,5.5,13.4)
        }
        var lo=tick+1, hi=f.end
        while lo<hi {
            let mid=(lo+hi)/2
            if local(f.samples[mid],i).z<z-0.45 {lo=mid+1} else {hi=mid}
        }
        // A one-hander needs room ahead of the front hip. Keep the
        // original volley and serve-return bounce tests intact.
        let useSingle=i==0 ? oneHand:difficulty>1
        let probe=max(1,min(f.end-1,lo))
        let across=grip(local(f.samples[probe],i)-pos,i).x<0
        let cut=i==0 ? (queued == .slice || queued == .drop):rally%5==0
        if useSingle && across && !cut && probe>f.first {
            let reach=m.sample(4,0).sweet.z*a.size
            while lo>max(tick+1,f.first+1) && local(f.samples[lo-1],i).z>=z+reach {lo-=1}
        }
        var n=max(1,min(f.end-1,lo))
        // Near the bounce, wait for a rising half-volley. If there is
        // too little time, take the ball on its way down.
        if f.net==0 && f.samples[n].y<0.32 {
            var rising=max(n,f.first)
            while rising<f.end-1 && f.samples[rising].y<0.32 {rising+=1}
            if abs(f.samples[rising].z-f.samples[n].z)<1.25 {n=rising}
            else if n<f.first {
                while n>tick+1 && f.samples[n].y<0.32 {n-=1}
            }
        }
        if i==0 && chasing && n>f.first {
            // Take a wide ball later when the first choice is out of reach.
            while n+1<f.end && f.samples[n+1].z<15 && f.samples[n+1].y>0.32 {
                let d=f.samples[n]-pos
                if hypot(max(0,abs(d.x)-0.85),d.z+0.45)<Float(n)*dt*6.6 {break}
                n+=1
            }
        }
        let ball=local(f.samples[n],i)
        var right=grip(ball-pos,i).x>=0
        if i==0 && racketMode,let side=forehand,abs(ball.x-pos.x)<0.41 {right=side}
        let air=n<f.first && (rally != 1 || mode == .practice)
        let q:Stroke=i==0 ? queued ?? .drive : (rally%5==0 ? .slice:.top)
        let track:Int, shot:Stroke
        if air && ball.y>2.02*a.size { track=6;shot = .overhead }
        else if air {track=right ? 7:5;shot = i==0 && racketMode && q == .slice ? .slice:.volley}
        else if right {track=2;shot=q}
        else if q == .slice || q == .drop {track=5;shot=q}
        else {track=(i==0 && oneHand) || (i==1 && difficulty>1) ? 4:3;shot=q}
        let anchor=grip(m.sample(track,0).sweet,i)*a.size
        let target=ball-anchor
        let body=V(target.x,0,max(0.85,target.z))
        plan=Contact(tick:n,aim:f.samples[n],body:local(body,i),track:track,shot:shot)
    }
    func retreat() {
        aiRush=false
        netHits=0
        retreatUntil=rally+4
    }
    func recoverAI(_ depth:Float, _ air:Bool) {
        guard mode == .match, rally>=retreatUntil else {aiRush=false;return}
        if air && depth<8 {
            netHits+=1
            // Vary the length of an attack, then give the next reply room to bounce.
            if netHits>=1+score.total%2 {retreat();return}
        } else {netHits=0}
        aiRush = depth<9.3 || (rally>=3 && (rally+score.total)%4<2)
    }
    func strike(_ contact:Contact) {
        var c=contact
        // Keep the animation selected for contact, even on a lob volley.
        if receiver==0 && queued == .lob && c.track != 6 {c.shot = .lob}
        let i=receiver
        let a=players[i]
        if rally==1 && mode != .practice && tick<=flight!.first {return}
        let d=simd_distance(c.body,a.pos)
        let overhead=c.track==6
        let air=tick<(flight?.first ?? 0)
        let height=c.aim.y/a.size
        guard a.weight>=0.995,d<(air ? 0.78:0.48),
              air ? (0.28...3.10).contains(height):abs(height-1.02)<0.94 else {return}
        let sweet=world(a.pose(m,clock).sweet,i)
        guard simd_distance(sweet,ball)<0.045 else {return}
        var target=V.zero, pace:Float=0, err:Float=0
        if i==0 {
            guard let delta=timing() else {
                if mode.strict { finish(1,"Missed return",label()) }
                return
            }
            pace=power
            target.x=aimX*3.46-a.pos.x*0.14
            target.z = -9.4+aimZ*1.72
            err=limit(delta,-0.5,0.5)*(air ? 0.8:3.2)
            feedback=power>0 || mode.strict ? label():"Control";stamp=clock
            last=c.shot == .volley ? "Volley" : overhead ? "Overhead" : (c.track==2 ? "Forehand":"Backhand")+"  ·  "+c.shot.rawValue
        } else {
            recoverAI(-a.pos.z,air)
            let level=Float(difficulty)
            if Float.random(in:0...1)<0.025+Float(rally)*0.012-level*0.009 {err=Float.random(in:1.6...2.1)}
            pace=0.08+0.15*level
            let spread:Float=1.08+level*0.55
            target=V(Float.random(in:-spread...spread),0,Float.random(in:-10.2 ... -8.5))
            if rally%4==0 {target.x=players[0].pos.x>0 ? spread : -spread}
        }
        if c.shot == .drop { target.z = -3.25 }
        if c.shot == .lob {
            target.x=limit(target.x,-2.85,2.85)
            target.z = -10.35
            err=0;sideCurve=0;spinEstimate=Stroke.lob.spin
        }
        if c.shot == .volley {target.z = -7.8+(i==0 ? aimZ:0)}
        contactTest?(i,c.track,sweet,ball)
        send(i,ball,local(target,i),c.shot,pace,err)
    }
    func finish(_ winner:Int,_ why:String,_ info:String="") {
        let service=rally<=1 && mode != .practice && winner != serving && (why=="Net" || why=="Out" || why=="Missed serve")
        state = .result;timer=1.65; bounce=nil;plan=nil
        result=why; detail=info
        if why=="Let" {detail="Replay serve";return}
        if mode == .match {
            if service && !second {second=true;result="Fault";detail="Second serve";return}
            if service {result="Double fault"}
            second=false
            let game=score.award(winner)
            detail=winner==0 ? "Your point":"Point to Vale"
            if game {detail=winner==0 ? "Your game":"Game to Vale"}
            if score.winner != nil {state = .over;result=winner==0 ? "You win":"Vale wins";detail="Space to play again"}
        } else {
            attempts+=1
            if winner==0 {hits+=1;result="In"}
            if mode.strict && info.isEmpty {detail=feedback.isEmpty ? label():feedback}
            if !lock && !volleyDrill {drill+=1}
        }
        if winner==0 {sfx("point")}
    }
    func step() {
        if paused {return}
        clock+=dt;netShake=max(0,netShake-dt)
        if queued != nil && release==nil {held+=dt}
        for i in 0...1 {
            if players[i].cancelled {players[i].weight=max(0,players[i].weight-4*dt)}
            else {players[i].time+=dt}
            players[i].split+=dt
            // Allow the racket to finish before easing into the split step.
            let finish:Float = players[i].clip==6 ? 0.46:0.35
            if players[i].time>finish {
                let duration:Float = players[i].clip==6 ? 0.47:0.44
                players[i].weight=max(0,players[i].weight-dt/duration)
            }
        }
        if state == .over {return}
        if state == .result {
            timer-=dt
            if timer<=0 {setup();if mode == .practice || mode == .receive {start()}}
            return
        }
        if state == .ready || state == .toss {
            if state == .toss {timer=max(0,timer-dt)}
            if mode != .practice {
                let t:Float=state == .ready ? -2 : -timer
                players[serving].time=t
                players[serving].weight=1
                let hand=world(m.sample(6,min(t,-0.95))[.LHand],serving)
                let u=limit((t+0.95)/0.95)
                ball=mix(hand,world(m.sample(6,0).sweet,serving),u)+V(0,4.43*u*(1-u),0)
                if serving==1 {humanMove(nil)}
                if t == 0 {serve()}
                else if t > -0.2 {players[1-serving].split=t}
            }
            return
        }
        guard let f=flight else {return}
        tick+=1; ball=f.samples[tick]
        if tick==f.net {netShake=0.55;sfx("cord");finish(receiver,"Net");return}
        if tick==f.cord {netShake=0.55;sfx("cord")}
        if tick==f.first {
            bounce=nil;sfx("bounce")
            let p=local(ball,receiver)
            let service=rally==1 && mode != .practice
            if p.z<0 || p.z>(service ? 6.4:11.885)+radius || abs(p.x)>4.115+radius || (service && p.x*box < -radius) {
                finish(receiver,"Out");return
            }
            if service && f.cord>0 {finish(receiver,"Let");return}
            if receiver==1 && mode != .match {finish(0,"In");return}
        }
        if tick>=f.end {
            if mode != .match && receiver==0 {finish(1,"Out of reach",racketMode ? (release==nil ? "Swing as the ball arrives":"Try again"):mode.strict ? label():"Move closer with WASD")}
            else {finish(1-receiver,"Second bounce")}
            return
        }
        if tick%4==0 {predict()}
        humanMove(receiver==0 ? plan:nil)
        if mode == .match || mode == .receive {
            if receiver==1,let c=plan {
                players[1].move(c.body,4.05+Float(difficulty)*0.67)
            } else {players[1].move(V(0,0,aiRush ? -3.65:-11.8),aiRush ? 5.65:rally<retreatUntil ? 5.3:3.45)}
        }
        guard let c=plan else {return}
        let i=receiver, t = -remaining
        let a=players[i]
        let dist=simd_distance(c.body,a.pos)
        if t > -0.82 && t<=0 && dist<3.8 {
            let committed = i==1 || queued != nil
            // The unit turn starts on the read. A player who never swings
            // holds at the slot, then relaxes as the ball passes.
            let active = committed && dist<1.65
            var swingTime = active ? t : min(t,-0.23)
            // Time-stretch the held slot over the remaining contact ticks.
            // The regular step already advanced a.time by one tick.
            if active && a.clip==c.track && a.time<t && t > -0.23 {
                swingTime=(a.time-dt)*(remaining/(remaining+dt))
            }
            if c.track==6 {
                players[i].netAction = .smash
            } else if c.shot == .slice {
                players[i].netAction = .slice
            } else {
                players[i].netAction = c.tick < (flight?.first ?? 0) ? .volley:.none
            }
            players[i].clip=c.track;players[i].time=swingTime
            players[i].weight=min(1,a.weight+dt*6)
            let correction=grip(local(c.aim-a.pos,i),i)/a.size-m.sample(c.track,0).sweet
            players[i].offset=correction*min(1,1.1/max(0.01,simd_length(correction)))
            players[i].open=c.shot == .slice ? 0.28:0
            if active {players[1-i].split=t}
        }
        if tick==c.tick {
            strike(c)
            if receiver==i && state == .live {players[i].cancelled=true}
        }
    }
    func humanMove(_ c:Contact?) {
        if chasing {
            if let c=c,remaining>0 {
                let target=V(limit(c.body.x,-7.8,7.8),0,limit(c.body.z,0.9,16.1))
                players[0].move(target,7.6)
            } else if receiver==1 && tick>45 {
                let stayUp = (mode == .match && netRush) || (mode == .practice && drill%3 == 2)
                players[0].move(V(0,0,stayUp ? 3.7:11.95),stayUp ? 6.7:4.6)
            } else {
                players[0].velocity = .zero;players[0].stride=0
            }
            return
        }
        if racketMode && (lockFeet || bodyInput.x==0) {players[0].velocity = .zero;players[0].stride=0;return}
        var dir=racketMode ? bodyInput:V(axis(2,0),0,axis(1,13))
        dir/=max(1,simd_length(dir))
        let pos=players[0].pos
        var target=pos+dir
        var speed:Float=racketMode ? abs(dir.x)*4.3:6.1
        if let c=c,remaining>0 {
            let near=simd_distance(c.body,pos)<(volleyWindow ? 2.15:racketMode ? 0.64:1.32)
            if near && (!racketMode || (c.body.x-pos.x)*dir.x>0) && queued != nil && (dir.z==0 || remaining<0.35 || volleyWindow) {
                target=c.body;speed=volleyWindow ? 6.1:racketMode ? 2.2:4.9
            }
        }
        target.x=limit(target.x,-7.8,7.8);target.z=limit(target.z,0.9,16.1)
        players[0].move(target,speed)
    }
}
