import Foundation
import simd

enum Joint:Int, CaseIterable {
    case pelvis,neck,head,LHip,LKnee,LAnkle,LToe,LShoulder,LElbow,LHand,RHip,RKnee,RAnkle,RToe,RShoulder,RElbow,RHand,racketThroat,racketTip
}
struct Pose {
    var joints:[V]
    subscript(j:Joint)->V {
        get { joints[j.rawValue] }
        set { joints[j.rawValue]=newValue }
    }
    var sweet:V { (self[.racketThroat]+self[.racketTip])*0.5 }
    mutating func blend(_ b:Pose,_ f:Float) {
        for j in Joint.allCases { self[j]=mix(self[j],b[j],f) }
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
    var poses=[[Pose]](), starts=[Float]()
    init(_ url:URL) {
        let data=try! JSONDecoder().decode(Pack.self,from:Data(contentsOf:url))
        for key in data.motions.keys.sorted() {
            let frames=data.motions[key]!.frames
            starts.append(frames.first!.t)
            poses.append(frames.map{ frame in
                Pose(joints:Joint.allCases.map{ j in
                    let v=frame.joints[String(describing:j)]!
                    return V(v[0],v[2],-v[1])
                })
            })
        }
    }
    func sample(_ k:Int,_ t:Float)->Pose {
        let rows=poses[k-1]
        let n=limit((t-starts[k-1])*60,0,Float(rows.count-1))
        let i=Int(n)
        var p=rows[i]
        if i+1<rows.count { p.blend(rows[i+1],n-Float(i)) }
        // Relax the wrists below the belt between points, then flow
        // into the authored backswing without moving the contact key.
        if k==6 && t < -1.4 {
            let f=ease((-1.4-t)/0.6)
            p[.RHand]=mix(p[.RHand],V(0.4,0.91,-0.002),f)
            p[.LHand]=mix(p[.LHand],V(0.435,0.955,-0.165),f)
            p[.RElbow]=mix(p[.RElbow],V(0.214,1.12,0.186),f)
            p[.LElbow]=mix(p[.LElbow],V(0.194,1.17,-0.181),f)
            let v=simd_normalize(mix(p[.racketTip]-p[.RHand],V(0.35,0.02,-0.53),f))
            p[.racketThroat]=p[.RHand]+v*0.33
            p[.racketTip]=p[.RHand]+v*0.64
        }
        return p
    }
}
struct Athlete {
    var pos=V.zero, velocity=V.zero, phase:Float=0, stride:Float=0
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
        phase+=(1.57+speed*0.145)*dt
        stride+=(limit(speed/3.5)-stride)*dt*17
    }
    func pose(_ m:Motion,_ clock:Float,_ side:Int=0)->Pose {
        // Footwork is authored in each player's forward frame.
        let travel=local(velocity,side)
        let speed=simd_length(travel)
        let heading=travel/max(0.1,speed)
        let breathing=sin(clock*2.25+Float(side)*2.2)
        let shift=sin(clock*3.9+Float(side))
        var p=m.sample(1,-0.45)
        if abs(split)<0.34 {p.blend(m.sample(1,split),ease((0.34-abs(split))/0.15))}
        let run=stride*(1-ease((weight-0.35)*1.55))
        let cycle=phase*2*Float.pi
        if run>0.001 {
            let direction=heading
            var wind=m.sample(8,0.23+0.19*sin(cycle))
            let shift=V(wind[.pelvis].x,0,0)
            for j in Joint.allCases {wind[j]-=shift}
            if direction.x<0 {wind.mirror()}
            p.blend(wind,run*abs(direction.x)*0.48)
            for (a,k,toe,sign) in [(Joint.LAnkle,Joint.LKnee,Joint.LToe,Float(-1)),(.RAnkle,.RKnee,.RToe,1)] {
                let lift=max(0,-sign*sin(cycle))
                let swing=sign*cos(cycle)
                let reach=min(0.49,speed/(4*(1.57+speed*0.145)))
                var foot=V(0.23*sign,0.09+0.21*lift,0)+direction*(reach*swing)
                // On side steps the trailing foot collects under the hip.
                // Offset it in depth to leave room for the lead shoe.
                foot.z -= 0.14*lift*abs(direction.x)
                foot.x=sign*max(0.075,sign*foot.x)
                p[a]=mix(p[a],foot,run)
                p[toe]=mix(p[toe],foot+V(sign*0.035,-0.055-0.1*lift,-0.15)+direction*0.07,run)
                p[k]=mix(p[k],V(foot.x*0.57+0.07*sign,0.49+lift*0.13,-0.16+foot.z*0.55),run)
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
            p.blend(a,weight)
        }
        return p
    }
}
