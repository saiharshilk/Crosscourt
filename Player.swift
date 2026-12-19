import SceneKit
import simd
final class Player {
    let root=Node(), racket=Node()
    let model:Human
    let white=0xf9f9ee, dark=0x24272a
    init(_ parent:Node,_ cpu:Bool) {
        parent.addChildNode(root)
        root.addChildNode(racket)
        model=Human(cpu ? "Vale":"Rowan")
        model.bind(root)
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
    func draw(_ a:Athlete,_ p:Pose,_ i:Int,_ ball:V) {
        root.simdPosition=a.pos;root.simdScale=V(repeating:a.size);root.eulerAngles.y=i==0 ? 0:.pi
        var aim=local(ball-a.pos,i)-p[.head]
        if a.clip==6 && a.time < -1.4 {aim=mix(aim,V(0.2,0,-4),ease((-a.time-1.4)/0.45))}
        let turn = limit(atan2(aim.x,max(0.3,-aim.z)),-1.1,1.1)
        let pitch=limit(atan2(aim.y,max(1,simd_length(aim))),-0.45,0.75)
        model.pose(p,turn,pitch)
        let v=p[.racketTip]-p[.RHand]
        var x=simd_cross(v,front+up*a.open)
        if simd_length(x)<0.06 {x=right}
        racket.align(p[.RHand],p[.racketTip],x,false)
    }
}
