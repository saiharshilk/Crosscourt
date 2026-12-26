import SceneKit
import simd
final class Player {
    let root=Node(), racket=Node()
    let model:Human
    private var gaze=SIMD2<Float>.zero, rimAxis=right
    private var feet=CourtFeet()
    private var previous:Pose?
    private var priorClip=0
    private var priorTime:Float=0
    private var blendStart:Pose?
    private var change:Float=0
    init(_ parent:Node,_ cpu:Bool) {
        parent.addChildNode(root)
        root.addChildNode(racket)
        model=Human(cpu ? "Vale":"Rowan")
        model.rig(root)
        racket.geometry=Model(cpu ? "RacketVale":"RacketRowan").geometry(Finish.gear)
    }
    @discardableResult func draw(_ a:Athlete,_ input:Pose,_ i:Int,_ ball:V,_ dt:Float,_ face:V?=nil,_ mirrored:Bool=false) -> Pose {
        var p=input
        if dt>0.2 {previous=nil;change=0}
        if priorClip != a.clip && (priorTime<0 || priorTime<0.94 && a.weight>0.05) && a.time < -0.13 {
            blendStart=previous;change=1
        }
        if let start=blendStart,change>0 {
            p.blend(start,ease(change)*ease(-a.time/0.11))
            change=max(0,change-dt*9)
        }
        // Preserve the racket as one rigid object through pose crossfades.
        let shaft=direction(p[.racketTip]-p[.RHand])
        p[.racketThroat]=p[.RHand]+shaft*0.33
        p[.racketTip]=p[.RHand]+shaft*0.64
        previous=p;priorClip=a.clip;priorTime=a.time
        feet.solve(&p,a,i,dt,mirrored)
        root.simdPosition=a.pos;root.simdScale=V(repeating:a.size);root.eulerAngles.y=i==0 ? 0:.pi
        var aim=local(ball-a.pos,i)-p[.head]
        if a.clip==6 && a.time < -1.4 {aim=mix(aim,V(0.2,0,-4),ease((-a.time-1.4)/0.45))}
        let turn = limit(atan2(aim.x,max(0.3,-aim.z)),-1.1,1.1)
        let pitch=limit(atan2(aim.y,max(1,simd_length(aim))),-0.45,0.75)
        // Hold the contact point briefly through impact. Track the outgoing
        // ball after the eyes lead the head into recovery.
        let hold=a.weight>0.7 && a.time>0 && a.time<0.105 && !a.cancelled
        let target=SIMD2(turn,pitch)
        if dt>0.2 {gaze=target}
        else if !hold {gaze+=(target-gaze)*(1-exp(-dt*16))}
        p.finishArms(a)
        let v=p[.racketTip]-p[.RHand]
        // Keep live wrist control in ready mode. During a measured swing,
        // retain a smaller user adjustment to the captured string plane.
        let captured=front+p.faceOffset+up*(a.open*(1-p.markerWeight))
        var x=simd_cross(v,captured)
        if let phone=face {
            var live=simd_cross(v,phone)
            if simd_dot(live,x)<0 {live = -live}
            if simd_length(live)>0.01 {x=mix(live,x,0.75*p.markerWeight)}
        }
        // The head is symmetric about the shaft. Choose the nearest roll
        // when the shaft points into the camera during a backswing.
        if simd_dot(x,rimAxis)<0 {x = -x}
        let axis=direction(v)
        let tangent=rimAxis-axis*simd_dot(rimAxis,axis)
        let confidence=ease((simd_length(x)-0.035)/0.21)
        rimAxis=direction(mix(tangent,direction(x),confidence))
        if simd_length(rimAxis)<0.2 {rimAxis=right}
        // Use the visible string plane to carry the grip through pronation.
        let stroke=(a.clip==3 || a.clip==4 || a.clip==6 || a.netAction != .none) ? ease(a.weight):0
        model.pose(p,gaze.x,gaze.y,rim:rimAxis,stroke:stroke,elapsed:dt)
        racket.align(p[.RHand],p[.racketTip],rimAxis,false)
        return p
    }
}
