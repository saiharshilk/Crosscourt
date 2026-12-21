import SceneKit
import simd
final class Player {
    let root=Node(), racket=Node()
    let model:Human
    private var gaze=SIMD2<Float>.zero, rimAxis=right
    private var plant=[V?](repeating:nil,count:2)
    private var previous:Pose?
    private var priorClip=0
    private var priorTime:Float=0
    private var blendStart:Pose?
    private var change:Float=0
    let white=0xf9f9ee, dark=0x24272a
    init(_ parent:Node,_ cpu:Bool) {
        parent.addChildNode(root)
        root.addChildNode(racket)
        model=Human(cpu ? "Vale":"Rowan")
        model.rig(root)
        racket.rod(V(0,-0.079,0),V(0,0.165,0),0.018,white)
        for j in 0...11 {let y=Float(j)*0.018-0.065;racket.rod(V(0,y,0),V(0,y+0.002,0),0.0184,0xbfc6cd)}
        for s:Float in [-1,1] {racket.rod(V(0,0.155,0),V(s*0.084,0.364,0),0.0085,dark)}
        func rim(_ a:Float)->V {V(sin(a)*0.125,0.485+cos(a)*0.163,0)}
        for j in 0..<48 {
            let a=Float(j)*Float.pi/24
            racket.rod(rim(a),rim(a+0.134),0.0085,(j%24<5 || j%24>18) ? dark:cpu ? 0xd9fb46:0xad843a)
        }
        for j in -8...8 {
            let f=Float(j)/9, q=sqrt(1-f*f)
            racket.rod(V(0.125*f,0.485-0.163*q,0),V(0.125*f,0.485+0.163*q,0),0.001,0xd9e1e9,5)
            racket.rod(V(-0.125*q,0.485+0.163*f,0),V(0.125*q,0.485+0.163*f,0),0.001,0xb6c5cc,5)
        }

        let flat=racket.flattenedClone()
        racket.childNodes.forEach{$0.removeFromParentNode()}
        racket.addChildNode(flat)
    }
    func draw(_ a:Athlete,_ input:Pose,_ i:Int,_ ball:V,_ dt:Float,_ face:V?=nil) {
        var p=input
        if dt>0.2 {previous=nil;plant=[nil,nil];change=0}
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
        // Pin a planted ankle in court space. Release the constraint at
        // toe-off or when the next purposeful adjustment step begins.
        for (index,j) in [(0,3),(1,10)] {
            let candidate=a.pos+local(p.joints[j+2]*a.size,i)
            if p.joints[j+2].y<0.106 && simd_length(a.velocity)<1.4 {
                if let fixed=plant[index],simd_distance(candidate,fixed)<0.085 {
                    let shift=local(fixed-candidate,i)/a.size
                    p.joints[j+2]+=shift;p.joints[j+3]+=shift;p.joints[j+1]+=shift*0.44
                } else {plant[index]=candidate}
            } else {plant[index]=nil}
        }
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
    }
}
