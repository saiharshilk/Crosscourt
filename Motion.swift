import Foundation
import simd

enum Joint:Int, CaseIterable {
    case pelvis,neck,head,LHip,LKnee,LAnkle,LToe,LShoulder,LElbow,LHand,RHip,RKnee,RAnkle,RToe,RShoulder,RElbow,RHand,racketThroat,racketTip
}
struct Pose {
    var joints:[V]
    var faceOffset=V.zero
    var markerWeight:Float=0
    subscript(j:Joint)->V {
        get { joints[j.rawValue] }
        set { joints[j.rawValue]=newValue }
    }
    var sweet:V { (self[.racketThroat]+self[.racketTip])*0.5 }
    mutating func blend(_ b:Pose,_ f:Float) {
        let z=V(0,0,1)
        var target=b.faceOffset
        if (markerWeight>0 || b.markerWeight>0) && simd_dot(z+faceOffset,z+target)<0 {
            target = -target-2*z
        }
        markerWeight+=(b.markerWeight-markerWeight)*f
        faceOffset=mix(faceOffset,target,f)
        for j in Joint.allCases { self[j]=mix(self[j],b[j],f) }
    }
    // Rebuild a neutral spine after blending. Keep the hinge at the hips,
    // preserve shoulder rotation and leave both grips and planted feet alone.
    mutating func balanceTorso(_ freedom:Float) {
        let base=self[.pelvis]
        let original=self[.neck]-base
        let lean=V(original.x,0,original.z)
        let length=simd_length(lean)
        let allowance:Float=0.069+0.094*freedom
        let slope=lean*min(1,allowance/max(0.001,length))
        let trunk=simd_normalize(V(slope.x,max(0.46,original.y),slope.z))*0.526
        let shift=trunk-original
        self[.neck]=base+trunk
        self[.head]=self[.neck]+V(trunk.x*0.30,0.235,trunk.z*0.30)
        for (shoulder,elbow) in [(Joint.LShoulder,Joint.LElbow),(.RShoulder,.RElbow)] {
            self[shoulder]+=shift
            self[elbow]+=shift*0.46
        }
    }
    // Resolve arm spacing after torso, reach, and live controller blending.
    // Only the elbows move. A high finish and a long reach need less bias.
    mutating func spaceElbows(_ influence:Float=1) {
        let line=self[.RShoulder]-self[.LShoulder]
        let side=line/max(0.001,simd_length(line))
        let center=(self[.RShoulder]+self[.LShoulder])*0.5
        let forward=simd_cross(self[.neck]-self[.pelvis],side)
        let front=forward/max(0.001,simd_length(forward))
        for (s,e,h,sign) in [(Joint.RShoulder,Joint.RElbow,Joint.RHand,Float(1)),
                              (.LShoulder,.LElbow,.LHand,Float(-1))] {
            let shoulder=self[s], hand=self[h], elbow=self[e]
            let span=hand-shoulder, d=simd_length(span)
            guard d>0.04 else {continue}
            let ray=span/d, out=side*sign
            let offset=elbow-center
            let nearBody=ease((0.32-simd_dot(offset,front))/0.19)
            let low=ease((shoulder.y+0.13-elbow.y)/0.20)
            let bend=ease((0.67-d)/0.19)
            let gap=limit(0.264-simd_dot(offset,out),0,0.16)
            let push=gap*nearBody*low
            let pole=elbow-shoulder+out*(push+0.046*bend*low)-V(0,0.032*bend*low,0)
            let radial=pole-ray*simd_dot(pole,ray)
            let radius=sqrt(max(0,0.322*0.322-d*d*0.25))
            let target=shoulder+span*0.5+radial*(radius/max(0.065,simd_length(radial)))
            var adjusted=mix(elbow,target,0.48+0.30*bend)
            let extra=limit(0.245-simd_dot(adjusted-center,out),0,0.11)
            adjusted+=out*(extra*nearBody*low*ease((0.74-d)/0.19))
            self[e]=mix(elbow,adjusted,influence)
        }
    }
    // Shape preparation and release around the measured contact. Never
    // retime the ball or move the hitting anchor at t == 0.
    mutating func prepareNetStroke(_ a:Athlete) {
        let t=a.time
        let w=ease(a.weight)
        guard w>0, a.netAction != .none else {return}
        let side=simd_normalize(self[.RShoulder]-self[.LShoulder])
        let up=V(0,1,0)
        let forward=simd_cross(up,side)
        let hand=self[.RHand]
        let shaft=simd_normalize(self[.racketTip]-hand)
        let sign:Float=a.clip==5 ? -1:1
        func pulse(_ start:Float,_ peak:Float,_ end:Float)->Float {
            ease((t-start)/(peak-start))*ease((end-t)/(end-peak))*w
        }
        func support(_ target:V,_ amount:Float) {
            let delta=(target-self[.LHand])*amount
            self[.LHand]+=delta
            self[.LElbow]+=delta*0.48
        }
        var shift=V.zero
        var targetAxis=shaft
        var amount:Float=0
        switch a.netAction {
        case .volley:
            // Keep the head up and the block in front of the sternum.
            let set=pulse(-0.57,-0.21,0)
            let block=pulse(0,0.17,0.47)
            let ready=self[.neck]+V(sign*0.24,-0.24,-0.41)
            shift=(ready-hand)*(0.65*set)
            shift+=(ready+V(sign*0.08,-0.08,-0.13)-hand)*(0.52*block)
            targetAxis=V(sign*0.56,0.77,-0.30)
            amount=0.59*set+0.36*block
            support(self[.LShoulder]-side*0.18+forward*0.31-up*0.23,
                    0.62*pulse(-0.29,0.045,0.39))
        case .slice:
            let load=pulse(-0.59,-0.22,0)
            let cut=pulse(0,0.18,0.56)
            shift=V(0,0.11,-0.025)*load+V(sign*0.04,-0.09,-0.085)*cut
            targetAxis=V(sign*0.72,t<0 ? 0.65:0.12,-0.5)
            amount=0.48*load+0.32*cut
            support(self[.LShoulder]-side*0.50-forward*0.16-up*0.19,
                    0.74*pulse(-0.115,0.19,0.61))
        case .smash:
            // Track the lob with the free arm instead of tossing a ball.
            support(self[.LShoulder]+up*0.53+forward*0.28,
                    0.91*pulse(-0.78,-0.30,-0.035))
            let set=pulse(-0.72,-0.43,-0.16)
            shift=(self[.RShoulder]+side*0.32+up*0.15-forward*0.11-hand)*(set*0.61)
            targetAxis=up-forward*0.42
            amount=set*0.48
        case .none:return
        }
        if t==0 {return}
        let rotation=simd_slerp(simd_quatf(ix:0,iy:0,iz:0,r:1),
                               simd_quatf(from:shaft,to:simd_normalize(targetAxis)),amount)
        let axis=rotation.act(shaft)
        self[.RHand]+=shift
        self[.RElbow]+=shift*0.48
        self[.racketThroat]=self[.RHand]+axis*0.33
        self[.racketTip]=self[.RHand]+axis*0.64
        faceOffset=rotation.act(V(0,0,1)+faceOffset)-V(0,0,1)
    }
    // Last pass in player space. Keep the measured hitting hand and shaft fixed.
    mutating func finishArms(_ a:Athlete) {
        let t=a.time
        let w=ease(a.weight)
        prepareNetStroke(a)
        guard w>0, a.clip==3 || a.clip==4 || a.clip==6 || a.netAction != .none else {spaceElbows();return}
        let shaft=simd_normalize(self[.racketTip]-self[.RHand])
        let side=simd_normalize(self[.RShoulder]-self[.LShoulder])
        let up=V(0,1,0)
        let forward=simd_cross(up,side)
        func window(_ start:Float,_ enter:Float,_ exit:Float,_ end:Float)->Float {
            w*ease((t-start)/(enter-start))*ease((end-t)/(end-exit))
        }
        // Re-seat the supporting hand after blends and controller offsets.
        if a.clip==3 {
            let grip=window(-0.68,-0.36,0.44,0.68)
            let delta=(self[.RHand]+shaft*0.10-self[.LHand])*grip
            self[.LHand]+=delta
            self[.LElbow]+=delta*0.48
        } else if a.clip==4 {
            // Let the free hand separate as the striking arm goes forward.
            let open=window(-0.29,-0.025,0.26,0.64)
            let rise=ease((t+0.08)/0.32)
            let spread=self[.LShoulder]-side*(0.36+0.10*rise)-forward*0.09-up*(0.44-0.19*rise)
            let delta=(spread-self[.LHand])*(0.94*open)
            self[.LHand]+=delta
            self[.LElbow]+=delta*0.54
        }
        // At mid-blend the hand can pass close to the shoulder. Trust
        // the interpolated elbows until a stable bend plane returns.
        let stable:Float=a.netAction == .none ? 1:0.15+0.85*ease(abs(2*w-1))
        spaceElbows(stable)
        // Shape the bend around the shoulder-to-grip line. Ease toward
        // extension near full reach so a nearly straight elbow cannot flip.
        func guide(_ shoulder:V,_ elbow:V,_ hand:V,_ pole:V,_ amount:Float)->V {
            let span=hand-shoulder
            let d=max(0.001,simd_length(span)), ray=span/d
            let bias=elbow-shoulder+pole
            let radial=bias-ray*simd_dot(ray,bias)
            let flex=ease((0.67-d)/0.19)
            let target=shoulder+span*0.485+radial*(0.22*flex/max(0.085,simd_length(radial)))
            return mix(elbow,target,amount*stable)
        }
        let s=self[.RShoulder], e=self[.RElbow], h=self[.RHand]
        switch a.clip {
        case 2,5,7:
            let firm=a.netAction == .volley
            let drive=window(firm ? -0.32:-0.44,-0.085,0.13,firm ? 0.36:0.52)
            let guided=guide(s,e,h,side*0.11-up*0.13+forward*0.06,drive*0.60)
            let reach=window(-0.15,0,0.11,0.36)*(firm ? 0.23:0.62)
            self[.RElbow]=mix(guided,mix(s,h,0.48)-up*0.036,reach)
        case 3:
            let drive=window(-0.5,-0.23,0.26,0.58)
            let lift=ease((t+0.015)/0.21)
            self[.RElbow]=guide(s,e,h,side*0.09+forward*0.11+up*(0.17*lift-0.06),drive*0.58)
            self[.LElbow]=guide(self[.LShoulder],self[.LElbow],self[.LHand],
                                -side*0.12+forward*0.08-up*0.085,drive*0.55)
        case 4:
            let drive=window(-0.32,-0.05,0.27,0.54)
            self[.RElbow]=mix(e,mix(s,h,0.485)-up*0.026,drive*0.79)
            // Keep the counterbalancing elbow below the extended free arm.
            let relaxed=mix(self[.LShoulder],self[.LHand],0.48)-up*0.064-forward*0.045
            self[.LElbow]=mix(self[.LElbow],relaxed,0.94*window(-0.26,-0.04,0.31,0.58))
        default:
            let drop=window(-0.71,-0.29,-0.10,-0.018)
            let reach=window(-0.105,-0.018,0.025,0.14)
            let wrap=window(0.045,0.18,0.32,0.58)
            let raised=guide(s,e,h,side*0.18+up*0.23+forward*0.13,drop*0.72)
            let extended=mix(raised,mix(s,h,0.48),reach*0.84)
            self[.RElbow]=guide(s,extended,h,forward*0.17+side*0.12+up*0.09,wrap*0.58)
        }
    }
    mutating func mirror() {
        for j in Joint.allCases {self[j].x *= -1}
        for i in 3...9 {joints.swapAt(i,i+7)}
    }
}
struct Motion {
    struct Frame:Decodable {var t:Float; var joints:[String:[Float]]}
    struct Track:Decodable {var frames:[Frame]}
    struct Pack:Decodable {var motions:[String:Track]}
    let steps:[[[Float]]]
    static func rate(_ track:Int)->Float {track==6 ? 180:60}
    var poses=[[Pose]](), starts=[Float]()
    init(_ url:URL) {
        let data=try! JSONDecoder().decode(Pack.self,from:Data(contentsOf:url))
        steps=try! JSONDecoder().decode([[[Float]]].self,from:Data(contentsOf:url.deletingLastPathComponent().appendingPathComponent("steps.json")))
        let captureURL=url.deletingLastPathComponent().appendingPathComponent("footwork.json")
        let curves=try! JSONDecoder().decode([[[Float]]].self,from:Data(contentsOf:captureURL))
        let racketURL=url.deletingLastPathComponent().appendingPathComponent("racket.json")
        var rackets=try! JSONDecoder().decode([String:[[Float]]].self,from:Data(contentsOf:racketURL))
        let serveURL=url.deletingLastPathComponent().appendingPathComponent("serve.json")
        rackets["6"]=try! JSONDecoder().decode([[Float]].self,from:Data(contentsOf:serveURL))
        let armURL=url.deletingLastPathComponent().appendingPathComponent("arms.json")
        let arms=try! JSONDecoder().decode([String:[[Float]]].self,from:Data(contentsOf:armURL))
        for key in data.motions.keys.sorted() {
            let frames=data.motions[key]!.frames
            starts.append(frames.first!.t)
            let track=poses.count+1
            let capture=arms[String(track)]
            var trackPoses=frames.enumerated().map{ index, frame in
                var p=Pose(joints:Joint.allCases.map{ j in
                    let v=frame.joints[String(describing:j)]!
                    return V(v[0],v[2],-v[1])
                })
                if (2...4).contains(track) {
                    Self.retarget(&p,frame.t,curves[track==2 ? 0:1])
                }
                if let rows=capture {
                    Self.arms(&p,track,frame.t,rows[index])
                    if track==4 {Self.singleHand(&p,frame.t)}
                }
                return p
            }
            if let rows=rackets[String(track)] {
                // Keep the native 180 Hz racket drop and pronation. Upsample
                // the body once, not on every call to the animation sampler.
                if track==6 {
                    let body=trackPoses
                    trackPoses=(0...3*(body.count-1)).map { n in
                        var p=body[n/3]
                        if n%3 != 0 {p.blend(body[n/3+1],Float(n%3)/3)}
                        return p
                    }
                }
                precondition(trackPoses.count==rows.count)
                Self.racket(&trackPoses,track,frames[0].t,rows)
            }
            poses.append(trackPoses)
        }
    }
    // Fit the measured grip path to the rig while retaining the gameplay
    // sweet spot. The string plane remains measured even on the impact frame.
    static func racket(_ poses:inout [Pose],_ k:Int,_ start:Float,_ rows:[[Float]]) {
        let zero=Int((-start*rate(k)).rounded())
        func v(_ i:Int,_ j:Int)->V {V(rows[i][j],rows[i][j+1],rows[i][j+2])}
        let anchor=poses[zero]
        let translation=anchor[.RHand]-anchor[.pelvis]-v(zero,0)
        let axisCorrection=simd_normalize(anchor[.racketTip]-anchor[.RHand])-v(zero,3)
        let front=V(0,0,1)
        for i in poses.indices {
            let w=rows[i][9]
            if w==0 {continue}
            var p=poses[i]
            let pin=1-ease(abs(Float(i-zero))/rate(k)/0.18)
            let grip=p[.pelvis]+v(i,0)+translation*pin
            let shift=(grip-p[.RHand])*(0.68*w)
            p[.RHand]+=shift
            p[.RElbow]+=shift*0.46
            let base=simd_normalize(p[.racketTip]-poses[i][.RHand])
            let measured=simd_normalize(v(i,3)+axisCorrection*pin)
            let axis=simd_slerp(simd_quatf(ix:0,iy:0,iz:0,r:1),simd_quatf(from:base,to:measured),w).act(base)
            if i != zero {
                p[.racketThroat]=p[.RHand]+axis*0.33
                p[.racketTip]=p[.RHand]+axis*0.64
            }
            if k==3 {
                let delta=p[.RHand]+axis*0.1-p[.LHand]
                p[.LHand]+=delta;p[.LElbow]+=delta*0.46
            }
            p.markerWeight=w
            if w==1 {
                let rotation=simd_quatf(from:simd_normalize(v(i,3)),to:axis)
                p.faceOffset=rotation.act(simd_normalize(v(i,6)))-front
            }
            poses[i]=p
        }
        // Carry the measured string plane through each taper. Interpolating
        // raw normals can flip the rim when the shaft points at the camera.
        func shaft(_ i:Int)->V {simd_normalize(poses[i][.racketTip]-poses[i][.RHand])}
        for step in [-1,1] {
            var start=zero
            while rows[start+step][9]==1 { start+=step }
            var end=start
            while rows[end][9]>0 { end+=step }
            var normal=front+poses[start].faceOffset
            for i in stride(from:start+step,through:end,by:step) {
                normal=simd_quatf(from:shaft(i-step),to:shaft(i)).act(normal)
                if i != end {poses[i].faceOffset=normal-front}
            }
            let goal=front+poses[end].faceOffset
            var angle=atan2(simd_dot(shaft(end),simd_cross(normal,goal)),simd_dot(normal,goal))
            // Both sides of the string bed represent the same plane.
            if angle > .pi/2 {angle -= .pi}
            if angle < -.pi/2 {angle += .pi}
            for i in stride(from:start+step,to:end,by:step) {
                let turn=simd_quatf(angle:angle*(1-rows[i][9]),axis:shaft(i))
                poses[i].faceOffset=turn.act(front+poses[i].faceOffset)-front
            }
        }
    }
    // Manual image-plane landmarks from the front view around 2:10.
    // Relative phase, grip x/y, string centre x/y. Y increases downwards.
    // The slow-motion clock is retimed to the game's contact, not real time.
    static let backhand:[(Float,Float,Float,Float,Float)] = [
        (-0.120,180,159,136,207),(-0.086,191,164,161,201),
        (-0.052,178,165,213,164),(-0.023,163,157,232,144),
        (-0.016,156,155,232,139),(-0.008,148,153,229,132),
        (0,139,150,222,126),(0.008,131,148,211,119),
        (0.016,123,145,200,113),(0.024,114,143,185,108),
        (0.032,105,140,171,101),(0.065,77,125,118,75),
        (0.10,49,110,65,59),(0.135,29,101,28,42),(0.19,16,92,-2,34)
    ]
    static func singleHand(_ p:inout Pose,_ t:Float) {
        guard t > -0.20 && t < 0.40 else {return}
        // A local weighted fit suppresses pixel jitter and blurred rim edges.
        var vector=V.zero
        for (time,x,y,cx,cy) in backhand {
            let phase=(limit(t,-0.12,0.19)-time)/(0.016+0.12*abs(t))
            vector+=V(x-cx,y-cy,0)*exp(-phase*phase)
        }
        let blend=ease((t+0.2)/0.12)*ease((0.40-t)/0.19)
        let shaft=simd_normalize(p[.racketTip]-p[.RHand])
        // Keep the depth of the captured wrist path. The 2D footage cannot
        // resolve it. Preserve all three collision anchors at the strike.
        var target=simd_normalize(vector)*sqrt(max(0,1-shaft.z*shaft.z))
        target.z=shaft.z
        let amount=blend*ease(abs(t)/0.067)*(t<0 ? 0.45:0.64)
        let axis=simd_normalize(mix(shaft,target,amount))
        let open=V(0,0,1)
        let plane=simd_quatf(from:shaft,to:axis).act(open+p.faceOffset)
        p.faceOffset=mix(plane,open,0.8*ease(1-abs(t)/0.055))-open
        if t==0 {return}
        // Carry the grip forward, then open the hitting arm into the finish.
        let reach=ease(t/0.10)*ease((0.34-t)/0.20)
        let shift=V(0.042,-0.024,-0.058)*reach
        p[.RHand]+=shift
        p[.RElbow]+=shift*0.54
        p[.racketThroat]=p[.RHand]+axis*0.33
        p[.racketTip]=p[.RHand]+axis*0.64
    }
    // Bake arm corrections once. At impact the existing collision and grip
    // keys win. The captured elbow plane continues through that constraint.
    static func arms(_ p:inout Pose,_ k:Int,_ t:Float,_ row:[Float]) {
        let fade=ease((t+1.12)/0.38)*ease((0.8-t)/0.32)
        guard fade>0 else {return}
        func vector(_ n:Int)->V { V(row[n],row[n+1],row[n+2]) }
        let free=fade*ease(abs(t)/0.115)
        let authored=simd_normalize(p[.racketTip]-p[.RHand])
        let measured=vector(12)
        // Cap uncertain wrist frames where the virtual mount opposes the grip.
        let trust=limit(0.48+0.30*simd_dot(authored,measured),0.15,0.68)
        let shaft=simd_normalize(mix(authored,measured,free*trust))
        p.faceOffset=(-vector(15)-V(0,0,1))*(free*0.42)
        if k==4 {
            // Rotate the reconstructed plane along with the constrained shaft.
            let correction=simd_quatf(from:simd_normalize(measured),to:shaft)
            let plane=correction.act(-vector(15))
            p.faceOffset=(plane-V(0,0,1))*(fade*0.72)
        }
        for (s,e,h,n) in [(Joint.RShoulder,Joint.RElbow,Joint.RHand,0),(.LShoulder,.LElbow,.LHand,6)] {
            let toss=h == .LHand && k==6
            let influence=toss ? fade*ease((t+0.95)/0.27):fade
            let elbow=p[s]+vector(n)*0.31
            let hand=elbow+vector(n+3)*0.32
            let amount=h == .RHand ? free : influence
            p[h]=mix(p[h],hand,amount*0.56)
            if k==3 && h == .LHand {
                p[h]=mix(p[h],p[.RHand]+shaft*0.10,influence)
            }
            // Solve the elbow against the retained hand target.
            let ray=p[h]-p[s], length=max(0.001,simd_length(ray))
            let axis=ray/length, pole=mix(p[e],elbow,0.63)-p[s]
            let across=pole-axis*simd_dot(axis,pole)
            let along=0.5*(length-0.0063/length)
            let height=sqrt(max(0,0.31*0.31-along*along))
            let solved=p[s]+axis*along+across*(height/max(0.03,simd_length(across)))
            p[e]=mix(p[e],solved,influence*0.74)
        }
        if free>0 {
            p[.racketThroat]=p[.RHand]+shaft*0.33
            p[.racketTip]=p[.RHand]+shaft*0.64
        }
    }
    // Resample the 100 Hz capture once at load. Retain the authored reach
    // and horizontal foot targets so the same grip still meets the ball.
    static func retarget(_ p:inout Pose,_ t:Float,_ samples:[[Float]]) {
        let fade=ease((t+0.8)/0.18)*ease((0.8-t)/0.22)
        guard fade>0 else {return}
        let x=limit(t*100+80,0,160),i=min(159,Int(x))
        func curve(_ n:Int)->Float {
            let a=samples[i][n]
            return a+(samples[i+1][n]-a)*(x-Float(i))
        }
        // Reorient the fitted Caldas trunk path into this player's unit turn.
        // Preserve hand targets and share the change with the elbow.
        var side=p[.RShoulder]-p[.LShoulder]
        side.y=0
        side=simd_normalize(side)
        let forward=simd_cross(V(0,1,0),side)
        let lean=side*curve(6)+forward*curve(7)
        var delta=lean-(p[.neck]-p[.pelvis])
        delta.y=0
        delta*=fade*0.48
        p[.neck]+=delta
        p[.head]+=delta
        let bank=simd_dot(delta,side)*0.36
        for (sh,el,sign) in [(Joint.LShoulder,Joint.LElbow,Float(1)),(.RShoulder,.RElbow,-1)] {
            let offset=delta+V(0,bank*sign,0)
            p[sh]+=offset
            p[el]+=offset*0.46
        }
        let pressure=limit(curve(1),-0.13,0.13)
        let height=limit(0.88+(curve(0)-0.79)*0.73,0.74,0.96)
        let centre=(p[.LAnkle].x+p[.RAnkle].x)*0.5
        let shift=V(limit(centre+pressure-p[.pelvis].x,-0.10,0.10),height-p[.pelvis].y,0)*fade*0.55
        for j:Joint in [.pelvis,.LHip,.RHip] {p[j]+=shift}
        let upper=shift*ease(abs(t)/0.22)*0.66
        for j:Joint in [.neck,.head,.LShoulder,.RShoulder,.LElbow,.RElbow,.LHand,.RHand,.racketTip,.racketThroat] {
            p[j]+=upper
        }
        for (hip,knee,ankle,toe,k) in [(Joint.LHip,Joint.LKnee,Joint.LAnkle,Joint.LToe,2),(.RHip,.RKnee,.RAnkle,.RToe,4)] {
            let lift=limit(curve(k)-0.012,0,0.105)
            let dy=(0.09+lift-p[ankle].y)*fade*0.64
            p[ankle].y+=dy
            p[toe].y=max(0.018,p[toe].y+dy*0.48)
            let axis=simd_normalize(p[ankle]-p[hip])
            let mid=(p[hip]+p[ankle])*0.5
            let old=p[knee]-mid
            let pole=old-axis*simd_dot(old,axis)
            let bend=0.43*sin(curve(k+1)*0.5)
            let goal=mid+pole*(bend/max(0.025,simd_length(pole)))
            p[knee]=mix(p[knee],goal,0.52*fade)
        }
    }
    func sample(_ k:Int,_ t:Float)->Pose {
        let rows=poses[k-1]
        let n=limit((t-starts[k-1])*Self.rate(k),0,Float(rows.count-1))
        let i=Int(n)
        var p=rows[i]
        if i+1<rows.count { p.blend(rows[i+1],n-Float(i)) }
        // Relax the wrists below the belt between points, then flow
        // into the authored backswing without moving the contact key.
        if k==6 && t < -1.4 {
            let f=ease((-1.4-t)/0.6)
            // Place both hands in front of the chest for any stance yaw.
            let side=simd_normalize(p[.RShoulder]-p[.LShoulder])
            let ahead=simd_cross(V(0,1,0),side)
            let centre=(p[.RShoulder]+p[.LShoulder])*0.5
            let rest=centre+ahead*0.31-V(0,0.42,0)
            let original=p[.racketTip]-p[.RHand]
            p[.RHand]=mix(p[.RHand],rest+side*0.13,f)
            p[.LHand]=mix(p[.LHand],rest-side*0.035+ahead*0.085+V(0,0.045,0),f)
            p[.RElbow]=mix(p[.RElbow],p[.RShoulder]+side*0.06+ahead*0.05-V(0,0.28,0),f)
            p[.LElbow]=mix(p[.LElbow],p[.LShoulder]-side*0.045+ahead*0.11-V(0,0.255,0),f)
            let v=simd_normalize(mix(original,ahead*0.39-side*0.49+V(0,0.07,0),f))
            p[.racketThroat]=p[.RHand]+v*0.33
            p[.racketTip]=p[.RHand]+v*0.64
        }
        return p
    }
}
enum NetAction { case none, volley, slice, smash }
struct Athlete {
    var netAction:NetAction = .none
    var pos=V.zero, velocity=V.zero, phase:Float=0, stride:Float=0
    var brake:Float=0, lastHeading=V.zero
    var cancelled=false, clip=0, time:Float=10, split:Float=10, weight:Float=0
    var offset=V.zero, open:Float=0
    var size:Float=1
    mutating func move(_ target:V,_ maxSpeed:Float) {
        let d=target-pos
        let v=d*min(16,maxSpeed/max(0.001,simd_length(d)))
        let dv=v-velocity
        velocity+=dv*min(1,dt*42/max(0.0001,simd_length(dv)))
        pos+=velocity*dt
        let speed=simd_length(velocity)
        if speed>0.15 {lastHeading=velocity/speed}
        // Slow the stride into the last metre, then settle on the plant.
        let stop=limit(1-simd_length(d)/1.75)
        brake+=(stop-brake)*min(1,dt*16)
        phase+=(1.12+speed*0.195)*dt
        stride+=(limit(speed/3.5)-stride)*dt*17
    }
    var splitLift:Float {
        let u=limit((split+0.105)/0.16)
        return 0.046*4*u*(1-u)*(1-ease(weight))*(1-stride*0.65)
    }
    func pose(_ m:Motion,_ clock:Float,_ side:Int=0)->Pose {
        // Footwork is authored in each player's forward frame.
        let travel=local(velocity,side)
        let speed=simd_length(travel)
        let heading=speed>0.15 ? travel/speed:local(lastHeading,side)
        let breathing=sin(clock*2.25+Float(side)*2.2)
        let shift=sin(clock*3.9+Float(side))
        var p=m.sample(1,-0.45)
        if abs(split)<0.34 {p.blend(m.sample(1,split),ease((0.34-abs(split))/0.15))}
        // The unit turn starts on the run. Give the legs to the stroke
        // only when planting, then free them as recovery begins.
        let quick=netAction == .volley
        let smash=netAction == .smash
        let plantStart:Float=quick ? 0.265:smash ? 0.34:clip==2 ? 0.38:0.43
        let plant=ease((time+plantStart)/(plantStart-0.09))*(1-ease((time-(quick ? 0.065:0.10))/(quick ? 0.19:0.28)))
        let travelLayer=clip==6 && !smash ? Float(0):stride*(1-plant)
        let run=stride*(1-weight*plant)
        let cycle=phase*2*Float.pi
        if run>0.001 {
            let direction=heading
            var wind=m.sample(8,0.23+0.19*sin(cycle))
            let shift=V(wind[.pelvis].x,0,0)
            for j in Joint.allCases {wind[j]-=shift}
            if direction.x<0 {wind.mirror()}
            p.blend(wind,run*abs(direction.x)*0.48)
            let walk=m.steps[0],stop=m.steps[1],shuffle=m.steps[2]
            func sample(_ rows:[[Float]],_ t:Float,_ channel:Int)->Float {
                let x=limit(t)*Float(rows.count-1)
                let i=min(rows.count-2,Int(x))
                return rows[i][channel]+(rows[i+1][channel]-rows[i][channel])*(x-Float(i))
            }
            let cycleTime=(phase+0.75).truncatingRemainder(dividingBy:1)
            let lateral=abs(direction.x)
            let recover=(2...5).contains(clip) || clip==7 || smash
            let collect:Float=recover ? ease((time-0.15)/0.18)*ease((1.14-time)/0.26)*lateral:0
            let lead=direction.x>=0 ? 1:0
            for (a,k,toe,index) in [(Joint.LAnkle,Joint.LKnee,Joint.LToe,0),(.RAnkle,.RKnee,.RToe,1)] {
                let sign:Float=index==0 ? -1:1
                func channel(_ n:Int)->Float {
                    let v=sample(walk,cycleTime,index*5+n)
                    let end=sample(stop,brake,(index==lead ? 1:0)*5+n)
                    return v+(end-v)*ease(brake)
                }
                let span=limit(speed/3.45,0.52,1.12)
                let advance=channel(0)*span*(1-0.32*lateral)
                let lift=max(0,channel(1)-0.085)*(1-0.54*lateral)
                var foot=V(sign*(0.135+0.086*lateral),0.09+lift,0)+direction*advance
                foot.z-=lift*0.39*lateral
                if collect>0 {
                    let t=(time-0.18)/0.83
                    let c=index==lead ? 2:0
                    let slide=sample(shuffle,t,c)
                    let rise=max(0,sample(shuffle,t,c+1))
                    foot=mix(foot,V(direction.x*slide,0.09+rise,-rise),collect)
                }
                foot.x=sign*max(0.077,sign*foot.x)
                let toeY=max(0.018,foot.y+channel(4))
                let tip=V(foot.x+sign*0.035,toeY,foot.z-0.15)+direction*0.05
                let knee=V(sign*0.13,channel(3),-0.12*lateral)+direction*channel(2)
                p[a]=mix(p[a],foot,run)
                p[toe]=mix(p[toe],tip,run)
                p[k]=mix(p[k],mix(knee,V(foot.x*0.64+sign*0.05,0.49,-0.15),collect),run)
            }
        }
        for j in Joint.allCases where ![Joint.LAnkle,.RAnkle,.LToe,.RToe].contains(j) {
            let h=limit((p[j].y-0.5)*1.25)
            let load=V(0.031*shift,0.011*breathing,-0.009*breathing)
            p[j]+=load*((1-run)*(0.35+0.65*h))
            p[j].y+=0.044*run*abs(sin(cycle))
            p[j]+=heading*(run*0.114*h)
        }
        // Counter-rotate the upper body over the loaded leg. Carry the
        // racket as a rigid unit and fade out before the contact pose.
        let twist=simd_quatf(angle:sin(cycle)*run*0.16,axis:V(0,1,0))
        let centre=p[.pelvis]
        for j:Joint in [.neck,.head,.LShoulder,.RShoulder,.LElbow,.RElbow,.LHand,.RHand,.racketThroat,.racketTip] {
            p[j]=centre+twist.act(p[j]-centre)
        }
        if clip>0 && weight>0 {
            var a=m.sample(clip,time)
            let w=ease(1-abs(time)/0.28)
            if clip==6 && time < -1.4 {
                let rest=ease((-1.4-time)/0.6)
                for j:Joint in [.neck,.head,.LShoulder,.RShoulder,.LElbow,.RElbow] {
                    a[j]+=V(0.012*shift,0.009*breathing,-0.008*breathing)*rest
                }
                for j:Joint in [.pelvis,.LHip,.RHip] {a[j].x+=rest*0.018*shift}
            }
            if clip==6 && time>0 {
                for j in Joint.allCases {a[j].z+=0.75*ease(time/0.94)}
            }
            // Distribute height and reach correction across the chain. At t=0
            // the centre of the strings coincides with the sampled ball.
            for j in Joint.allCases {
                let factor:Float
                switch j {
                case .LToe,.RToe,.LAnkle,.RAnkle: factor=0
                case .LKnee,.RKnee:factor=0.08
                case .RHand,.racketThroat,.racketTip:factor=1
                case .RElbow:factor=0.64
                case .LHand:factor=clip==3 ? 1:0.2
                case .LElbow:factor=clip==3 ? 0.65:0.18
                default:factor=0.23
                }
                a[j]+=offset*(w*factor)
            }
            if w>0 && clip != 6 {
                // Rotate the racket to share high and low adjustments with the
                // hand. Constrain the elbow to the original bending plane.
                let centre=a.sweet
                let from=a[.RHand]-centre
                let tilt=simd_quatf(angle:w*limit(offset.y*0.82,-0.76,0.76)*(from.x<0 ? 1:-1),axis:V(0,0,1))
                let direction=simd_normalize(tilt.act(-from))
                a.faceOffset=tilt.act(a.faceOffset)
                a[.RHand]=centre-direction*0.485
                a[.racketThroat]=centre-direction*0.155
                a[.racketTip]=centre+direction*0.155
                if clip==3 {a[.LHand]=a[.RHand]+direction*0.1}
                for (shoulder,elbow,hand) in [(Joint.RShoulder,Joint.RElbow,Joint.RHand),(.LShoulder,.LElbow,.LHand)] {
                    if shoulder == .LShoulder && clip != 3 {continue}
                    let ray=a[hand]-a[shoulder]
                    let dist=max(0.01,simd_length(ray))
                    let axis=ray/dist, old=a[elbow]-a[shoulder]
                    let pole=old-axis*simd_dot(axis,old)
                    let along=dist*0.5+0.0045/dist
                    let bend=sqrt(max(0.0004,0.31*0.31-along*along))
                    let solve=a[shoulder]+axis*along+pole*(bend/max(0.01,simd_length(pole)))
                    a[elbow]=mix(a[elbow],solve,w*limit(simd_length(offset)*2))
                }
            }
            if clip==5 {
                // Load the hitting side before contact, then let the
                // trailing shoe pivot and lift on the recovery step.
                let side:Float = -1
                let load=ease((time+0.58)/0.28)*ease(-time/0.30)
                let drive=ease(time/0.19)*ease((0.57-time)/0.38)
                let shift=V(side*(0.032*load-0.026*drive),-0.028*load,-0.027*drive)
                for j in Joint.allCases {
                    switch j {
                    case .LAnkle,.LToe,.RAnkle,.RToe: break
                    case .LKnee,.RKnee:a[j]+=shift*0.48
                    default:a[j]+=shift
                    }
                }
                let ankle:Joint = .LAnkle
                let toe:Joint = .LToe
                let pivot=simd_quatf(angle:side*0.34*drive,axis:V(0,1,0))
                a[ankle]=a[toe]+pivot.act(a[ankle]-a[toe])
                let step=ease((time-0.34)/0.17)*ease((0.75-time)/0.24)
                a[ankle].y+=step*0.044;a[toe].y+=step*0.026
            }
            let moving=travelLayer*weight
            if moving>0 {
                for j:Joint in [.LAnkle,.LToe,.RAnkle,.RToe,.LKnee,.RKnee] {
                    a[j]=mix(a[j],p[j],moving)
                }
                for j:Joint in [.pelvis,.LHip,.RHip] {
                    a[j]=mix(a[j],p[j],moving*0.52)
                }
            }
            p.blend(a,ease(weight))
            if clip==3 && time>0.28 && !cancelled {
                let grip=p[.RHand]+simd_normalize(p[.racketTip]-p[.RHand])*0.10
                let keep=ease((0.66-time)/0.18)*ease(weight/0.58)
                let shift=(grip-p[.LHand])*keep
                p[.LHand]+=shift
                p[.LElbow]+=shift*0.5
            }
        }
        if abs(split)<0.25 && weight<1 {
            let load=ease((split+0.24)/0.075)*ease((-0.09-split)/0.075)
            let land=ease((split-0.025)/0.075)*ease((0.24-split)/0.14)
            let strength=(1-ease(weight))*(1-stride*0.65)
            let rise=splitLift-(0.034*load+0.052*land)*strength
            for j in Joint.allCases {
                switch j {
                case .LToe,.RToe,.LAnkle,.RAnkle:
                    let sign:Float=(j == .LToe || j == .LAnkle) ? -1:1
                    p[j].x+=sign*0.055*strength*ease((split+0.10)/0.15)*ease((0.25-split)/0.12)
                case .LKnee,.RKnee:p[j].y+=rise*0.5
                default:p[j].y+=rise
                }
            }
        }
        let extensionWeight:Float = clip==6 ? 1:0.60
        p.balanceTorso(max(run*0.65,extensionWeight*ease(weight)))
        return p
    }
}

// A sole stays in court coordinates between landing and toe-off. Work in
// player-facing metres so the same solver serves both ends and both grips.
struct CourtFeet {
    struct Shoe {
        var point=V.zero, toe=V.zero, start=V.zero, startToe=V.zero
        var elapsed:Float=0, duration:Float=0
        var planted:Bool {duration==0}
    }
    var shoes=[Shoe(),Shoe()]
    var lastRoot:V?
    var next=0
    var wasAirborne=false

    mutating func solve(_ p:inout Pose,_ a:Athlete,_ end:Int,_ delta:Float,_ mirrored:Bool=false) {
        var root=local(a.pos,end)/a.size
        var velocity=local(a.velocity,end)/a.size
        if mirrored {root.x *= -1;velocity.x *= -1}
        let speed=simd_length(velocity)
        let reset=delta>0.15 || lastRoot==nil || simd_distance(root,lastRoot ?? root)>0.65
        lastRoot=root
        let hop=a.splitLift>0.001 || (a.clip==6 && a.weight>0.7 && p[.LAnkle].y>0.125 && p[.RAnkle].y>0.125)
        let moving=ease((speed-0.2)/2.5)
        let landing=wasAirborne && !hop
        wasAirborne=hop
        let lead=velocity.x>0 ? 1:0
        if reset || landing {next=lead}
        // Start the next step before the loaded leg reaches full extension.
        let travelTime=limit(0.53/max(speed,0.1),0.095,0.205)
        for i in [next,1-next] {
            let sign:Float=i==0 ? -1:1
            let ankle:Joint=i==0 ? .LAnkle:.RAnkle
            let toe:Joint=i==0 ? .LToe:.RToe
            let knee:Joint=i==0 ? .LKnee:.RKnee
            let hip:Joint=i==0 ? .LHip:.RHip
            let raw=p[ankle]
            let width:Float=0.21+0.03*abs(velocity.x)/max(speed,0.01)
            var goal=mix(raw,V(sign*width,0.09,sign*0.045),moving)
            goal.y=0.09
            let toeDir=mix(p[toe]-raw,V(sign*0.047,-0.06,-0.16),moving)
            let yaw=atan2(toeDir.x,-toeDir.z)
            let flat=V(sin(yaw)*0.16,-0.06,-cos(yaw)*0.16)
            var shoe=shoes[i]
            if reset || hop || landing {
                shoe=Shoe(point:root+goal,toe:flat)
                if hop {shoe.point.y=max(raw.y,0.09+a.splitLift)}
            } else {
                let other=shoes[1-i]
                let due=other.planted || other.elapsed>other.duration*limit(1.34-speed*0.155,0.52,1)
                let error=simd_distance(shoe.point,root+goal)
                let extended=simd_distance(shoe.point,root+p[hip]+velocity*0.033)>0.925
                let urgent=error>0.33 || (raw.y>0.14 && speed<1)
                let behind=simd_dot(root+goal-shoe.point,velocity)>=0
                let advance=error>0.095 && (i==next || speed<0.35) && behind
                if shoe.planted && ((extended && behind && error>0.10) || (due && (urgent || advance))) {
                    shoe.start=shoe.point;shoe.startToe=shoe.toe
                    shoe.duration=travelTime;shoe.elapsed=0
                    next=1-i
                }
                if !shoe.planted {
                    shoe.elapsed+=delta
                    let t=limit(shoe.elapsed/shoe.duration)
                    let anticipation=min(i==lead ? 0.14:0.17,speed*0.045)
                    let target=root+goal+velocity*(anticipation/max(speed,0.01))
                    shoe.point=mix(shoe.start,target,ease(t))
                    shoe.toe=mix(shoe.startToe,flat,ease(t))
                    let arc=sin(Float.pi*t)
                    shoe.point.y=0.09+arc*max(0.065+moving*0.07,raw.y-0.09)
                    shoe.toe.y-=arc*0.045
                    if t>=1 {shoe.duration=0;shoe.point.y=0.09}
                }
            }
            shoes[i]=shoe
            let foot=shoe.point-root
            p[ankle]=foot;p[toe]=foot+shoe.toe
            // Bend toward the original knee plane with a forward bias.
            let span=foot-p[hip], length=max(0.01,simd_length(span))
            let axis=span/length
            let pole=p[knee]-p[hip]+V(sign*0.04,0,-0.15)
            let bend=pole-axis*simd_dot(axis,pole)
            let radius=sqrt(max(0.001,0.441*0.441-length*length*0.25))
            p[knee]=p[hip]+span*0.50+bend*(radius/max(0.01,simd_length(bend)))
        }
    }
}
