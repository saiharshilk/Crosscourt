import Foundation
import simd

// Footwork for both players, in player-facing metres (net along -Z).
//
// The upper body keeps the authored swing. This layer owns everything from the
// hips down: which foot goes next, where it lands, how far the knees load and
// when the heel leaves the grass. The order follows match play. Hop into the
// split step, drive off one leg, step first with the near foot, cross over,
// shorten the stride, plant the outside leg, step in, then swing the trailing
// leg round and shuffle back.
struct CourtFeet {
    // A shoe is tracked by the ball of the foot, which is the part that stays
    // on the grass while the heel rises.
    struct Shoe {
        var ball=V.zero, yaw:Float=0, heel:Float=0
        var start=V.zero, startYaw:Float=0, startHeel:Float=0
        var goal=V.zero, goalYaw:Float=0
        var elapsed:Float=0, duration:Float=0
        var height:Float=0, kick:Float=0, landing:Float=0
        // Gait steps keep steering towards the moving body until they land.
        var steered=false
        var planted:Bool {duration==0}
        var forward:V {V(sin(yaw),0,-cos(yaw))}
        var ankle:V {ball-forward*(0.13*cos(heel)-0.09*sin(heel))+V(0,0.09*cos(heel)+0.13*sin(heel),0)}
        var toe:V {ankle+forward*(0.16*cos(heel)-0.06*sin(heel))-V(0,0.06*cos(heel)+0.16*sin(heel),0)}
    }
    // One authored step inside a stroke. Times are seconds from contact and
    // spots are measured from where the body will be at contact.
    struct Beat {
        var lift:Float, land:Float, x:Float, z:Float, yaw:Float
        var height:Float=0.07, kick:Float=0, landing:Float=0
    }
    struct Program {
        var beats:[[Beat]]
        var hips:[(Float,Float)]
        // The leg that carries the load, and when it hands over.
        var back:Int, transfer:Float
        var airborne=false
    }
    static let thigh:Float=0.455, shin:Float=0.462, reach:Float=0.905
    var shoes=[Shoe(),Shoe()]
    var lastRoot:V?
    var wasAirborne=false
    // Read by tests and tuning tools.
    private(set) var hips:Float=0.83, steps=[Int]()
    private(set) var walking=false
    private var body=V.zero, drift=V.zero, surge=V.zero, turn:Float=0, sway=V.zero
    private var beat:Float=0, next=0, settle:Float=0
    private var program:Program?, key=0, done=[0,0], anchor=V.zero, share:Float=0, clock:Float=0
    private var priorTime:Float=0
    // Seconds since each foot came down. The one that just landed holds.
    private var rested:[Float]=[9,9]

    // MARK: Stroke steps
    // Values were timed against broadcast-style gameplay footage. `wide` is one
    // when the player arrives at a run and hits from an open stance.
    static func program(_ a:Athlete,_ wide:Float)->Program? {
        func blend(_ a:Float,_ b:Float)->Float {a+(b-a)*wide}
        let drive:[(Float,Float)]=[(-0.70,0.83),(-0.32,0.755),(-0.07,0.815),(0.12,0.885),(0.30,0.86),(0.46,0.785),(0.72,0.83)]
        switch (a.clip,a.netAction) {
        case (2,.none),(2,.slice):
            // Outside leg down and loaded, inside leg steps in or braces open.
            return Program(beats:[
                [Beat(lift:-0.31,land:-0.11,x:blend(-0.13,-0.36),z:blend(-0.36,-0.05),yaw:blend(0.42,0.15),height:0.075)],
                [Beat(lift:-0.58,land:-0.37,x:0.30,z:0.17,yaw:0.95,height:0.085),
                 Beat(lift:0.16,land:0.42,x:0.35,z:-0.14,yaw:0.25,height:0.13,kick:0.16,landing:0.22)]],
                hips:drive,back:1,transfer:-0.12)
        case (3,.none):
            return Program(beats:[
                [Beat(lift:-0.60,land:-0.40,x:-0.29,z:0.15,yaw:-1.0,height:0.085),
                 Beat(lift:0.18,land:0.44,x:-0.35,z:-0.12,yaw:-0.25,height:0.13,kick:0.16,landing:0.22)],
                [Beat(lift:-0.34,land:-0.12,x:blend(0.07,0.26),z:blend(-0.37,-0.12),yaw:-0.5,height:0.075)]],
                hips:drive,back:0,transfer:-0.13)
        case (4,_):
            // The one-hander steps across and stays side-on through the finish.
            return Program(beats:[
                [Beat(lift:-0.64,land:-0.45,x:-0.27,z:0.20,yaw:-1.15,height:0.085),
                 Beat(lift:0.27,land:0.56,x:-0.37,z:-0.06,yaw:-0.3,height:0.13,kick:0.14,landing:0.22)],
                [Beat(lift:-0.39,land:-0.15,x:0.02,z:-0.45,yaw:-0.75,height:0.08)]],
                hips:[(-0.75,0.83),(-0.30,0.75),(-0.06,0.79),(0.14,0.86),(0.40,0.85),(0.60,0.785),(0.85,0.83)],back:0,transfer:-0.16)
        case (5,.slice),(5,.none):
            return Program(beats:[
                [Beat(lift:-0.62,land:-0.43,x:-0.25,z:0.22,yaw:-1.15,height:0.08),
                 Beat(lift:0.34,land:0.60,x:-0.34,z:-0.10,yaw:-0.3,height:0.10,kick:0.10,landing:0.2)],
                [Beat(lift:-0.36,land:-0.10,x:-0.02,z:-0.50,yaw:-0.7,height:0.075)]],
                hips:[(-0.75,0.83),(-0.32,0.77),(0,0.75),(0.22,0.76),(0.62,0.80),(0.85,0.83)],back:0,transfer:-0.14)
        case (5,.volley):
            // Push off the near foot and cross the far one into the ball.
            return Program(beats:[
                [Beat(lift:-0.46,land:-0.32,x:-0.27,z:0.06,yaw:-0.7,height:0.05),
                 Beat(lift:0.17,land:0.40,x:-0.40,z:-0.34,yaw:-0.2,height:0.08,kick:0.05,landing:0.2)],
                [Beat(lift:-0.27,land:-0.03,x:-0.08,z:-0.50,yaw:-0.6,height:0.09)]],
                hips:[(-0.55,0.81),(-0.25,0.765),(0,0.725),(0.16,0.74),(0.42,0.80),(0.6,0.82)],back:0,transfer:-0.08)
        case (7,_):
            return Program(beats:[
                [Beat(lift:-0.27,land:-0.03,x:0.08,z:-0.50,yaw:0.6,height:0.09)],
                [Beat(lift:-0.46,land:-0.32,x:0.27,z:0.06,yaw:0.7,height:0.05),
                 Beat(lift:0.17,land:0.40,x:0.40,z:-0.34,yaw:0.2,height:0.08,kick:0.05,landing:0.2)]],
                hips:[(-0.55,0.81),(-0.25,0.765),(0,0.725),(0.16,0.74),(0.42,0.80),(0.6,0.82)],back:1,transfer:-0.08)
        case (6,.smash):
            // Turn side-on, load the back leg, jump and switch feet in the air.
            return Program(beats:[
                [Beat(lift:-0.36,land:-0.20,x:-0.15,z:-0.24,yaw:0.6,height:0.07),
                 Beat(lift:-0.05,land:0.15,x:-0.16,z:0.10,yaw:0.2,height:0.10,landing:0.35)],
                [Beat(lift:-0.62,land:-0.44,x:0.22,z:0.24,yaw:1.2,height:0.08),
                 Beat(lift:-0.08,land:0.26,x:0.24,z:-0.42,yaw:0.1,height:0.22,kick:0.12,landing:0.3)]],
                hips:[(-0.75,0.82),(-0.32,0.75),(-0.12,0.88),(-0.05,0.99),(0.13,0.95),(0.25,0.78),(0.55,0.83)],back:1,transfer:-0.2,airborne:true)
        case (6,_):
            // Knees load under the toss, both legs drive up, the front foot
            // lands inside the baseline while the back leg kicks away behind.
            return Program(beats:[
                [Beat(lift:-0.055,land:0.16,x:-0.12,z:-0.50,yaw:0.35,height:0.10,landing:0.45)],
                [Beat(lift:-0.075,land:0.52,x:0.28,z:-0.50,yaw:0.05,height:0.34,kick:0.50,landing:0.3)]],
                hips:[(-1.5,0.965),(-0.95,0.95),(-0.62,0.84),(-0.35,0.705),(-0.21,0.80),(-0.09,0.99),(-0.03,1.05),(0.10,1.02),(0.17,0.92),(0.30,0.79),(0.48,0.83),(0.62,0.78),(0.88,0.83)],back:1,transfer:-0.55,airborne:true)
        default:return nil
        }
    }
    static func curve(_ keys:[(Float,Float)],_ t:Float)->Float {
        guard t>keys[0].0 else {return keys[0].1}
        for (a,b) in zip(keys,keys.dropFirst()) where t<=b.0 {return a.1+(b.1-a.1)*ease((t-a.0)/(b.0-a.0))}
        return keys.last!.1
    }
    // Resting spots. The server stands on a platform with the front foot
    // angled to the net post. Everyone else waits wide and low.
    private static func home(_ i:Int,_ serving:Bool)->(x:Float,z:Float,yaw:Float) {
        let s:Float=i==0 ? -1:1
        if serving {return i==0 ? (-0.17,-0.24,0.70):(0.14,0.22,1.30)}
        return (s*0.325,-s*0.02,s*0.30)
    }
    private func angle(_ from:Float,_ to:Float,_ f:Float)->Float {
        from+atan2(sin(to-from),cos(to-from))*f
    }
    private mutating func lift(_ i:Int,_ goal:V,_ yaw:Float,_ duration:Float,_ height:Float,_ kick:Float=0,_ landing:Float=0,_ steered:Bool=false) {
        var s=shoes[i]
        s.start=s.ball;s.startYaw=s.yaw;s.startHeel=s.heel
        s.goal=goal;s.goalYaw=yaw;s.elapsed=0;s.duration=max(0.09,duration)
        s.height=height;s.kick=kick;s.landing=landing;s.steered=steered
        shoes[i]=s;steps.append(i)
        if steps.count>64 {steps.removeFirst(32)}
    }
    // Change the destination of a foot already in the air without a jump.
    private mutating func redirect(_ i:Int,_ goal:V,_ yaw:Float,_ duration:Float,_ landing:Float,_ steered:Bool) {
        var s=shoes[i]
        s.start=s.ball;s.startYaw=s.yaw;s.startHeel=s.heel
        s.goal=goal;s.goalYaw=yaw;s.elapsed=0;s.duration=duration
        s.height=0.02;s.kick=0;s.landing=landing;s.steered=steered
        shoes[i]=s
    }
    private func forward(_ yaw:Float)->V {V(sin(yaw),0,-cos(yaw))}
    private func across(_ yaw:Float)->V {V(cos(yaw),0,sin(yaw))}

    // MARK: Per-frame update
    mutating func solve(_ p:inout Pose,_ a:Athlete,_ end:Int,_ delta:Float,_ mirrored:Bool=false) {
        var root=local(a.pos,end)/a.size
        var velocity=local(a.velocity,end)/a.size
        var target=local(a.goal ?? a.pos,end)/a.size
        if mirrored {root.x *= -1;velocity.x *= -1;target.x *= -1}
        let reset=delta>0.15 || lastRoot==nil || simd_distance(root,lastRoot ?? root)>0.65
        let step=min(max(delta,0.0001),0.05)
        clock+=step
        let T=a.time
        let smash=a.netAction == .smash
        let serving=a.clip==6 && !smash && a.weight>0.35 && !a.cancelled
        // The serve carries the body into the court. The clip walks it back
        // early, so hold that retreat until both feet are down.
        var lunge:Float=0
        if serving && T>0 {
            lunge = -0.34*ease(T/0.17)*(1-ease((T-0.36)/0.42))
            lunge -= 0.75*ease(T/0.94)*(1-ease((T-0.44)/0.50))
        }
        let ground=V(p[.pelvis].x,0,p[.pelvis].z+lunge)
        // Step around the pelvis rather than the simulation root, so the
        // recovery after a serve is walked instead of sliding.
        let centre=root+ground
        if reset {
            body=centre;drift=velocity;surge = .zero;turn=0;sway = .zero
            walking=false;program=nil;key=0;done=[0,0];share=0;settle=0;hips=0.83;wasAirborne=false
        }
        let raw=reset ? velocity:(centre-body)/step
        let follow=1-exp(-step*30)
        let earlier=drift
        drift+=(V(raw.x,0,raw.z)-drift)*follow
        surge+=((drift-earlier)/step-surge)*(1-exp(-step*14))
        body=centre;lastRoot=root
        let speed=simd_length(drift)
        let heading=speed>0.12 ? drift/speed:V.zero
        let run=ease((speed-1.9)/1.9)

        // MARK: Stroke program
        // Start a program once per swing and drop it as soon as recovery runs.
        let swinging=a.weight>0.3 && !a.cancelled && a.clip>=2 && a.clip<=7
        let tag=a.clip*8+[NetAction.none,.volley,.slice,.smash].firstIndex(of:a.netAction)!
        if !swinging || T<priorTime-0.25 || tag != key {program=nil;done=[0,0]}
        key=tag;priorTime=T
        if swinging && program==nil && T<0.95 {
            let side:Float=a.clip==2 || a.clip==7 ? 1:-1
            program=Self.program(a,ease((drift.x*side-0.9)/2.4))
        }
        // The body keeps moving until contact. Aim the plant at that spot.
        let remaining=max(0,-T)
        let gap=target-root
        let distance=simd_length(gap)
        let coming=distance<0.001 ? V.zero:gap*min(1,max(speed,simd_length(velocity))*remaining/distance)
        let active=program != nil
        if active && T<0 && !serving {anchor=root+coming}
        else if active && (reset || serving && T < -0.06) {anchor=root}
        if reset,let plan=program {snap(plan,T,serving,p)}
        else if reset {
            for i in 0...1 {
                let h=Self.home(i,serving)
                shoes[i]=Shoe(ball:centre+V(h.x,0,h.z),yaw:h.yaw,heel:serving ? 0:0.10)
            }
        }
        let airborneSplit=a.splitLift>0.004 && !active && speed<3.6
        if let plan=program {
            for i in 0...1 {
                guard done[i]<plan.beats[i].count else {continue}
                let b=plan.beats[i][done[i]]
                if T>max(b.land+0.10,b.lift+0.16) {done[i]+=1;continue}
                guard T>=b.lift else {continue}
                let spot=anchor+V(b.x,0,b.z)
                // A step can only reach so far. On the run, keep striding and
                // hit off whichever leg is down.
                let bodyThen=T<0 ? root+coming*limit((b.land-T)/max(0.05,remaining)):root
                if simd_distance(spot,bodyThen)>0.86 && b.lift<0 {continue}
                let other=shoes[1-i]
                if !plan.airborne && !other.planted && other.duration-other.elapsed>0.05 && shoes[i].planted && speed<1.2 {continue}
                let left=max(0.10,b.land-T)
                if shoes[i].planted {
                    done[i]+=1
                    if simd_distance(shoes[i].ball,spot)<0.05 && b.kick==0 && b.height<0.1 {shoes[i].goalYaw=b.yaw;continue}
                    lift(i,spot,b.yaw,left,b.height,b.kick,b.landing)
                } else if shoes[i].steered {
                    // Redirect a running stride into the plant.
                    done[i]+=1
                    let short=simd_distance(shoes[i].ball,spot)/11
                    redirect(i,spot,b.yaw,max(left,short,0.10),b.landing,false)
                }
            }
        }
        // Once recovery is under way, an authored step becomes a running one so
        // the trailing leg comes round with the body instead of staying behind.
        if active && T>0.03 && speed>0.9 && !(serving && T<0.62) {
            for i in 0...1 where !shoes[i].planted && !shoes[i].steered {
                let left=max(0.11,min(0.15,shoes[i].duration-shoes[i].elapsed))
                redirect(i,shoes[i].goal,shoes[i].goalYaw,left,0,true)
            }
            if let plan=program {done=plan.beats.map{$0.count}}
        }
        // MARK: Split step
        // Both feet leave together, spread in the air and land a beat apart.
        if airborneSplit && !wasAirborne && !reset {
            let away:Int=drift.x>0.3 ? 0:drift.x < -0.3 ? 1:0
            for i in 0...1 {
                let s:Float=i==0 ? -1:1
                let left=max(0.09,0.055-a.split)+(i==away ? 0:0.028)
                lift(i,body+drift*left+V(s*0.385,0,-s*0.02),s*0.36,left,0.085+a.splitLift*0.8,0,0.45)
            }
            walking=false;settle=0.05
        }
        wasAirborne=airborneSplit
        settle=max(0,settle-(shoes[0].planted && shoes[1].planted ? step:0))

        // MARK: Gait
        let sideways=abs(heading.x)
        let hurry=(2...7).contains(a.clip) && T > -0.80 && T < -0.30 && a.weight>0 ? Float(1.18):1
        let cadence=(3.1+0.30*speed)*(1+0.32*sideways*(1-run))*hurry
        let swing=0.86+0.40*run
        let stance=(2-swing)/cadence
        let locked=active && (T>(-0.40) && T<0.13 && !(serving && T>0) || serving)
        let programmed=active && ((0...1).contains(where:{done[$0]>0 && !shoes[$0].planted && !shoes[$0].steered}) || serving && T<0.56)
        let gaitReady = !airborneSplit && settle==0 && !programmed
        if !walking && gaitReady && speed>0.42 && (!locked || speed>1.6) {
            walking=true;beat=0
            // Near foot first. The far leg stays down and pushes.
            if sideways>0.45 {next=heading.x>0 ? 1:0}
            else {next=simd_dot(shoes[0].ball-body,heading)<simd_dot(shoes[1].ball-body,heading) ? 0:1}
            // Left follows right. Never hop on a foot that has just landed.
            if let last=steps.last,min(rested[0],rested[1])<0.30 || !shoes[last].planted {next=1-last}
        }
        if walking && (speed<0.24 || (locked && speed<1.2)) {walking=false}
        if walking && gaitReady {
            beat-=step*cadence
            if beat<=0 {
                if shoes[next].planted {
                    lift(next,.zero,0,swing/cadence,0.055+0.045*sideways*(1-run)+0.15*run,0.20*run,0.16-0.20*run,true)
                    next=1-next;beat+=1
                } else {beat=0}
            }
        }
        // Where a gait step should come down: ahead of the body by half a
        // stance, on the line of travel at speed and square when shuffling.
        func landing(_ i:Int,_ time:Float)->(V,Float) {
            let s:Float=i==0 ? -1:1
            // Close to the goal, reach past the body and brake on a wide base.
            let arrive=1-limit((distance-0.25)/1.0)
            let far=min(speed*(time+stance*0.47),distance+0.16*(1-arrive))
            let width=0.235-0.150*run+(0.325-(0.235-0.150*run))*arrive
            let face=turn*(1-0.7*arrive)
            return (body+heading*far+across(face)*(s*width),face*(0.55+0.40*run)+s*(0.22+0.08*arrive)*(1-run*(1-arrive)))
        }
        // MARK: Shoes
        var airborne=0
        for i in 0...1 {
            var s=shoes[i]
            let side:Float=i==0 ? -1:1
            if !s.planted {
                s.elapsed+=reset ? 0:step
                let u=limit(s.elapsed/s.duration)
                if s.steered && u<0.80 {(s.goal,s.goalYaw)=landing(i,s.duration-s.elapsed)}
                let e=ease(u)
                s.ball=mix(s.start,s.goal,e)
                let arc=sin(Float.pi*pow(u,0.76))
                s.ball.y=max(0,s.start.y*(1-e)+s.height*arc)
                // Heel flicks up behind after toe-off, then the ankle flexes to land.
                let back=s.steered && speed>0.3 ? -heading:-forward(turn)
                s.ball+=back*(s.kick*arc*(1-u))
                let flick=0.40+0.52*limit(s.height*4.2)
                s.heel=s.startHeel+(flick-s.startHeel)*ease(u/0.30)
                s.heel+=(s.landing-s.heel)*ease((u-0.42)/0.54)
                s.yaw=angle(s.startYaw,s.goalYaw,e)
                // A real foot has a top speed. If it cannot arrive in time it
                // lands short, and the next step makes up the ground.
                let from=shoes[i].ball,move=s.ball-from,quick=simd_length(move)
                let most=(11.5+speed*0.5)*step
                if quick>most && !reset {s.ball=from+move*(most/quick)}
                if u>=1 {s.duration=0;s.elapsed=0;s.ball.y=0;s.goal=s.ball;rested[i]=0}
                else {airborne+=1}
            }
            rested[i]+=step
            if s.planted {
                // Heel height comes from how far the body has travelled past the
                // foot, plus the push and pivot in each stroke.
                let past=speed>0.3 ? simd_dot(body-s.ball,heading):0
                var heel=ease((past-0.04)/0.42)*0.92*limit(speed/1.6)
                if let plan=program {
                    if i==plan.back && !plan.airborne {heel=max(heel,ease((T+0.10)/0.24)*0.80)}
                    if plan.airborne {
                        let push=ease((T+0.24)/0.15)*(1-ease((T-0.02)/0.1))
                        heel=max(heel,push*0.86)
                        if serving && i==1 {heel=max(heel,ease((T+0.80)/0.36)*0.42)}
                    }
                    if i != plan.back && !plan.airborne && done[i]==0 {heel=max(heel,ease((T+0.56)/0.2)*0.34)}
                } else if !serving && speed<0.5 {
                    // Waiting on the balls of the feet, never flat.
                    heel=max(heel,0.11+0.10*sin(clock*6.6+side*1.5))
                }
                s.heel+=(heel-s.heel)*(reset ? 1:1-exp(-step*26))
            }
            shoes[i]=s
        }
        // Tidy up when standing. One foot at a time, never both.
        if !walking && !active && !airborneSplit && !serving && settle==0 || serving && T < -1.05 {
            if shoes[0].planted && shoes[1].planted {
                let errors=(0...1).map { i -> Float in
                    let h=Self.home(i,serving)
                    return simd_distance(shoes[i].ball,body+V(h.x,0,h.z))+0.10*abs(atan2(sin(shoes[i].yaw-h.yaw),cos(shoes[i].yaw-h.yaw)))
                }
                let i=errors[0]>errors[1] ? 0:1
                if errors[i]>0.10 {
                    let h=Self.home(i,serving)
                    lift(i,body+V(h.x,0,h.z)+drift*0.12,h.yaw,0.19,0.055,0,0.14)
                }
            }
        }

        // MARK: Hips
        // Turn towards the run. Keep the authored coil during a stroke.
        let line=p[.RHip]-p[.LHip]
        let authored=atan2(line.z,line.x)
        let half=max(0.09,simd_length(line)*0.5)
        let bearing=atan2(heading.x,-heading.z)
        let facing=limit(bearing,-1.25,1.25)*(abs(bearing)<2.2 ? 1:0.55)
        let coil=active ? ease((T+0.62)/0.2)*(1-ease((T-0.16)/0.3)):0
        let aim=authored*(1+0.55*coil)+(facing*(0.25+0.60*run)*limit(speed/1.2)-authored)*(1-coil)*(speed>0.3 ? 1:0)
        turn=reset ? aim:angle(turn,aim,1-exp(-step*13))
        // Height: low while waiting, a dip under each stance, then the
        // stroke's own load and drive.
        let bob = -(0.018+0.020*run)*cos(2*Float.pi*((1-beat)-swing*0.5))*limit(speed/1.5)
        let brace=0.050*limit(-simd_dot(surge,heading)/26)*limit(speed/1.2)
        var level=0.825+0.030*run+(walking ? bob:0)-brace
        if !active {
            // Sink, spring off both legs, then absorb the landing.
            let calm=1-0.75*run
            let load=ease((a.split+0.32)/0.12)*ease((-0.09-a.split)/0.05)
            let soak=ease((a.split-0.02)/0.07)*ease((0.32-a.split)/0.18)
            level+=((walking ? 0:0.010*sin(clock*6.6))-0.080*load-0.110*soak+a.splitLift*1.9)*calm
        }
        let hold=active ? ease((T+0.72)/0.16)*(1-ease((T-(serving || smash ? 0.62:0.50))/0.26))*(walking && !serving ? 0.45:1):0
        share=reset ? hold:share+(hold-share)*(1-exp(-step*20))
        if let plan=program {
            let raise=plan.airborne ? 1-ease(abs(T-0.02)/0.10):0
            let script=Self.curve(plan.hips,T)
            level+=(script+(max(script,p[.pelvis].y)-script)*raise-level)*share
        } else if serving {level=0.965}
        hips=reset ? level:hips+(level-hips)*(1-exp(-step*(serving || smash ? 60:30)))
        // Carry the hips over the working leg, then through to the front foot.
        var support=V.zero
        if let plan=program {
            let through=ease((T-plan.transfer+0.10)/0.22)
            let loaded=mix(shoes[plan.back].ball,shoes[1-plan.back].ball,through)-body
            support=V(loaded.x,0,loaded.z)*0.30*share
            let size=simd_length(support)
            if size>0.10 {support*=0.10/size}
        } else if speed<0.5 {support=V(0.026*sin(clock*3.3),0,0)}
        sway=reset ? support:sway+(support-sway)*(1-exp(-step*(serving ? 30:16)))
        var tilt=surge*0.0085+drift*0.007
        let size=simd_length(tilt)
        if size>0.13 {tilt*=0.13/size}

        // MARK: Body
        // Lower and lean the trunk with the legs. Near contact the grip stays
        // exactly where the simulation expects it.
        let old=p[.pelvis]
        let pelvis=V(old.x+sway.x,hips,old.z+sway.z+lunge)
        let near=ease(a.weight)*ease(1-abs(T)/0.24)*(a.clip>1 ? 1:0)
        let drop=pelvis-old
        let trunk=drop*(1-0.55*near)+tilt*(1-0.6*near)
        // Shoulders share part of the hip turn while the racket is idle.
        let twist=simd_quatf(angle:-(turn-authored)*0.62*(1-ease(a.weight)),axis:V(0,1,0))
        for j:Joint in [.neck,.head,.LShoulder,.RShoulder,.LElbow,.RElbow,.LHand,.RHand,.racketThroat,.racketTip] {
            var v=old+twist.act(p[j]-old)
            switch j {
            case .LHand,.RHand,.racketThroat,.racketTip:v+=(drop+tilt)*(1-near)
            case .LElbow,.RElbow:v+=trunk*(1-0.5*near)
            case .head:v+=trunk+tilt*(0.35*(1-near))
            default:v+=trunk
            }
            p[j]=v
        }
        p.faceOffset=twist.act(p.faceOffset+V(0,0,1))-V(0,0,1)
        p[.pelvis]=pelvis
        // The swing-side hip drops a little with every step.
        let hang=(shoes[0].planted ? Float(0):1)-(shoes[1].planted ? Float(0):1)
        for (hip,s) in [(Joint.LHip,Float(-1)),(.RHip,1)] {
            p[hip]=pelvis+across(turn)*(s*half)+V(0,s*hang*0.012*limit(speed),0)
        }
        // MARK: Legs
        for i in 0...1 {
            let (hip,knee,ankle,toe)=i==0 ? (Joint.LHip,Joint.LKnee,Joint.LAnkle,Joint.LToe):(.RHip,.RKnee,.RAnkle,.RToe)
            var s=shoes[i]
            let origin=root+p[hip]
            // Roll onto the toes before the leg runs out of length. If that is
            // not enough the foot leaves the grass now instead of stretching.
            if s.planted {
                while simd_distance(s.ankle,origin)>Self.reach && s.heel<0.95 {s.heel+=0.02}
                shoes[i].heel=s.heel
                if simd_distance(s.ankle,origin)>Self.reach+0.004 {
                    lift(i,.zero,0,0.15,0.09,0.06,0.1,true)
                    (shoes[i].goal,shoes[i].goalYaw)=landing(i,0.15)
                    if walking {next=1-i;beat=max(beat,0.45)}
                    s=shoes[i]
                }
            }
            if !s.planted {
                for _ in 0..<3 {
                    let excess=simd_distance(s.ankle,origin)-Self.reach
                    if excess<=0 {break}
                    s.ball+=simd_normalize(origin-s.ankle)*(excess+0.001);s.ball.y=max(0,s.ball.y)
                }
                shoes[i].ball=s.ball
            }
            p[ankle]=s.ankle-root;p[toe]=s.toe-root
            // Two-bone solve. The knee tracks between the toes and the hips.
            let span=p[ankle]-p[hip], length=limit(simd_length(span),0.12,Self.thigh+Self.shin-0.002)
            let axis=span/max(0.001,simd_length(span))
            let side:Float=i==0 ? -1:1
            var pole=forward(turn)*0.55+forward(s.yaw)*0.60+across(turn)*(side*0.10)
            pole-=axis*simd_dot(axis,pole)
            let along=(length*length+Self.thigh*Self.thigh-Self.shin*Self.shin)/(2*length)
            p[knee]=p[hip]+axis*along+pole/max(0.02,simd_length(pole))*sqrt(max(0,Self.thigh*Self.thigh-along*along))
        }
    }
    // A still frame has no history, so rebuild the feet from the step list.
    private mutating func snap(_ plan:Program,_ T:Float,_ serving:Bool,_ p:Pose) {
        done=[0,0]
        for i in 0...1 {
            let h=Self.home(i,serving)
            var from=anchor+V(h.x,0,h.z),yaw=h.yaw
            shoes[i]=Shoe(ball:from,yaw:yaw)
            for b in plan.beats[i] where T>=b.lift {
                let to=anchor+V(b.x,0,b.z)
                done[i]+=1
                if T>=b.land {shoes[i]=Shoe(ball:to,yaw:b.yaw)}
                else {
                    shoes[i]=Shoe(ball:from,yaw:yaw)
                    lift(i,to,b.yaw,b.land-b.lift,b.height,b.kick,b.landing);shoes[i].elapsed=T-b.lift
                }
                from=to;yaw=b.yaw
            }
        }
        share=1
    }
}
