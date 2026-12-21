import SceneKit
import simd
import AppKit

final class Venue {
    let pavilion=Pavilion()
    let grounds=Grounds(), air=Atmosphere()
    let scene=SCNScene(), camera=Node(), net=Node(), ball=Node(), shadow=Node(), marker=Node(), machine=Node()
    var athletes=[Player](), footShadows=[Node](), shadows=[Node](), crowd=[Node]()
    let navy=0x143228, teal=0x27583f, white=0xeff7fd
    var follow=V.zero
    let blur=Node()
    init() {
        let root=scene.rootNode
        scene.background.contents=color(0x07152b)
        camera.camera=SCNCamera();camera.camera!.zNear=0.12;camera.camera!.zFar=130
        for n in [camera,net,ball,shadow,marker,machine] {root.addChildNode(n)}
        air.install(scene,camera)
        let sm=map("shadow.png");sm.writesToDepthBuffer=false
        for i in 0...1 {
            athletes.append(Player(root,i==1))
            shadows.append(root.plane(.zero,1.31,0.68,sm,true))
            for _ in 0...1 {footShadows.append(root.plane(.zero,0.41,0.49,sm,true))}
        }
        // A short translucent exposure aligned with the physical flight.
        let streak=SCNSphere(radius:1);streak.segmentCount=10
        let felt=SCNMaterial();felt.lightingModel = .constant
        felt.diffuse.contents=color(0xedff61);felt.writesToDepthBuffer=false
        streak.firstMaterial=felt;blur.geometry=streak;blur.castsShadow=false
        root.addChildNode(blur)
        shadow.plane(.zero,0.38,0.29,sm,true)
        let g=SCNSphere(radius:CGFloat(radius));g.segmentCount=24
        let yellow=mat(0xe3ff28);yellow.emission.contents=color(0xaac200)
        g.firstMaterial=yellow;ball.add(g)
        let ring=SCNTorus(ringRadius:0.27,pipeRadius:0.016)
        let indicator=mat(0xe5ff77);indicator.lightingModel = .constant
        ring.firstMaterial=indicator;marker.add(ring)
        buildFeeder()
        buildNet();grounds.install(root)
        for s:Float in [-1,1] {
            stands(V(s*11.8,0,0),-s*Float.pi/2,39.5)

            let corner=root.add(nil,V(15.5*s,0,-23.1))
            corner.eulerAngles.y = CGFloat(-s*0.785)
            let trim=Node()
            trim.box(V(0,5,-3.9),V(16,12,0.3),navy)
            gallery(trim,16,-3.66)
            for row in 0..<12 {
                let h=Float(row)*0.46+2
                trim.box(V(0,h,3-Float(row)*0.55),V(Float(row)*0.75+3,0.42,0.72),0x233d36)
                for k in -2...2 {
                    trim.box(V(Float(k)*0.62,h+0.19,3.42-Float(row)*0.55),V(0.44,0.046,0.12),0x6fabbe)
                }
            }
            corner.addChildNode(trim.flattenedClone())
        }
        stands(V(0,0,-19.45),0,24)
    }
    func gallery(_ parent:Node,_ width:Float,_ depth:Float) {
        // Recessed club boxes above the final tier, with two continuous
        // brass rails, window mullions, and a slatted roof soffit.
        let frame=Node()
        frame.box(V(0,7.27,depth),V(width,0.35,1.4),teal)
        let span=Int(width/1.5)
        let size=width/Float(span)
        for j in 0..<span {
            let x=(Float(j)+0.5)*size-width/2
            let tint=[0x374a47,0x293c38,0x495953,0x263a39][(j*13+j/3)%4]
            let m=mat(tint)
            m.roughness.contents=0.19;m.metalness.contents=0.63
            frame.box(V(x,8.34,depth),V(size,1.95,0.08),tint)
            frame.box(V(x-size/2,8.34,depth+0.15),V(0.084,2,0.29),0x20362b)
            frame.rod(V(x,7.39,depth+0.56),V(x,8.07,depth+0.56),0.018,0xad843a)
        }
        for y:Float in [7.42,7.78,8.07,9.15] {
            frame.rod(V(-width/2,y,depth+0.56),V(width/2,y,depth+0.56),0.026,0xad843a)
        }
        for z in 0..<9 {frame.box(V(0,9.4,depth+Float(z)*0.23),V(width,0.19,0.15),0x20382b)}
        parent.addChildNode(frame.flattenedClone())
    }
    func buildFeeder() {
        let unit=Node()
        let dark=0x24272a
        unit.box(V(0,0.64,0),V(0.63,0.98,0.62),navy,0.085)
        unit.box(V(0,1.17,0),V(0.79,0.19,0.78),0x27583f,0.06)
        unit.box(V(0,1.26,0),V(0.83,0.038,0.82),0xe5e1cb,0.012)
        unit.rod(V(0,0.95,0.27),V(0,0.95,0.36),0.144,0x89928b,24)
        unit.rod(V(0,0.95,0.36),V(0,0.95,0.37),0.115,0x080f14,24)
        for s:Float in [-1,1] {
            unit.rod(V(s*0.26,0.145,0),V(s*0.37,0.145,0),0.145,dark,20)
            unit.rod(V(s*0.37,0.145,0),V(s*0.38,0.145,0),0.074,0x89928b)
        }
        for j in 0..<5 {unit.box(V(0,0.36+Float(j)*0.056,0.312),V(0.38,0.024,0.01),dark)}
        for j in 0..<8 {
            let x=Float(j)*0.085-0.30
            unit.oval(V(x,1.282+0.018*sin(Float(j)*4),0.24),V(repeating:0.042),0xd4e461,8)
        }
        machine.addChildNode(unit.flattenedClone())
        machine.simdPosition=V(0,0,-11.62)
    }
    func buildNet() {
        let mesh=map("net.png")
        mesh.diffuse.wrapS = .repeat;mesh.diffuse.wrapT = .repeat
        mesh.diffuse.contentsTransform=SCNMatrix4MakeScale(0.51,0.81,1)
        // Keep the tape legible when only a few screen pixels wide.
        let tape=mat(0xfaf9ef)
        tape.emission.contents=color(0x979991)
        mesh.shaderModifiers=[.fragment:"""
        #pragma transparent
        #pragma body
        _output.color.a = min(1.0, _output.color.a*1.45+0.055);
        """]
        for j in -10..<10 {
            let x=Float(j)*0.64, h=netHeight(x), h2=netHeight(x+0.64)
            net.plane(V(x+0.32,h/2,0),0.641,h,mesh)
            let band=net.box(V(x+0.32,(h+h2)/2-0.018,0),V(0.642,0.073,0.026),0xfaf9ef)
            band.eulerAngles.z=CGFloat(atan2(h2-h,0.64))
            net.rod(V(x,0.023,0),V(x+0.64,0.023,0),0.018,navy)
        }
        net.box(V(0,0.46,0),V(0.055,0.92,0.052),0xfaf9ef)
        for x:Float in [-6.4,6.4] {
            net.rod(V(x,0,0),V(x,1.13,0),0.075,navy)
            net.rod(V(x,1.11,0),V(x,1.15,0),0.079,teal)
            net.box(V(x,0.06,0),V(0.27,0.12,0.29),navy,0.03)
            net.box(V(x,0.73,0.043),V(0.22,0.46,0.12),navy,0.025)
            for j in 0...2 {net.rod(V(x-0.075+Float(j)*0.05,0.68,0.11),V(x-0.025+Float(j)*0.05,0.79,0.11),0.013,0xc7ff59)}
        }
    }
    func stands(_ p:V,_ angle:Float,_ width:Float) {
        let stand=scene.rootNode.add(nil,p);stand.eulerAngles.y=CGFloat(angle)
        let n=Node()
        if angle==0 {pavilion.install(stand)}
        // Break up the dark fascia with alternating deep and pale blooms.
        let garden=Node()
        for side:Float in [-1,1] {
            let x=width*side*0.386
            let length=width*0.145
            garden.box(V(x,2.77,-0.14),V(length,0.24,0.34),0x1e4232)
            for i in 0..<Int(length*17) {
                let t=Float(i)
                let pos=V(x-length/2+t/17,2.91+0.046*sin(t*2.4),-0.15+0.092*cos(t*1.62))
                garden.oval(pos,V(0.106,0.098,0.104),0x456634,6)
                let flower=[0x976abd,0x7752a0,0xfff6ef,0xcbabd7,0x64348e][i%5]
                garden.oval(pos+V(0,0.049,0.051),V(0.071,0.073,0.072),flower,7)
            }
        }
        let planter=garden.flattenedClone();planter.castsShadow=false;stand.addChildNode(planter)
        n.box(V(0,1.33,-0.15),V(width,2.66,0.28),navy)
        stand.plane(V(0,1.33,0.01),width,2.66,map("banner.png",true))
        n.box(V(0,2.66,-0.11),V(width,0.055,0.28),teal)
        // Use local seating blocks so SceneKit can cull sections behind
        // the camera without submitting the entire side stand to Metal.
        let rows=(0..<7).map{_ in Node()}
        var seed:UInt32=p.x<0 ? 713:p.x>0 ? 1537:2131
        func random(_ max:Int)->Int {seed=seed &* 1664525 &+ 1013904223;return Int(seed>>8)%max}
        func batch() {
            for a in rows {
                let f=a.flattenedClone();f.castsShadow=false;stand.addChildNode(f);crowd.append(f)
                a.childNodes.forEach{$0.removeFromParentNode()}
            }
        }
        for j in 0..<11 {
            if j==2 || j==6 {batch()}
            let y=2.42+Float(j)*0.425,z = -1-Float(j)*0.81
            n.box(V(0,y-0.32,z),V(width,0.59,0.89),0x203e34)
            for side:Float in [-1,1] {
                let x=side*width*0.27
                for k in 0...1 {
                    let step=V(x,y-0.09-Float(k)*0.2125,z+Float(k)*0.405)
                    n.box(step,V(1.12,0.21,0.41),0x586459)
                    n.box(step+V(0,0.1,0.195),V(1.1,0.035,0.04),0xc8c5a7)
                }
                if j%2==0 {n.rod(V(x,y,z),V(x,y+0.87,z),0.032,0x89928b)}
                if j<10 {n.rod(V(x,y+0.87,z),V(x,y+1.295,z-0.81),0.038,0x89928b)}
            }
            if j==6 {
                for side:Float in [-1,1] {
                    n.box(V(side*width*0.394,y+0.72,z+0.75),V(width*0.212-0.42,0.86,0.08),navy)
                }
                n.box(V(0,y+0.72,z+0.75),V(width*0.54-1.16,0.86,0.08),navy);continue
            }
            for k in 0..<Int(width/0.57) {
                let x=Float(k)*0.57-width/2+0.26
                if abs(abs(x)-width*0.27)<0.61 {

                    continue
                }
                let a=rows[min(rows.count-1,(k+random(3))/(Int(width/0.57)/rows.count+1))]
                let b=V(x,y,z)
                a.box(b+V(0,0.443,-0.16),V(0.484,0.69,0.083),0x214335)
                if random(10)==0 {continue}
                grounds.person(a,10+random(12),b,Float.pi+Float(random(12)-6)*0.064,0.79+Float(random(15))*0.011)
            }
            if j==0 || j==7 {
                let h=y+0.74
                for x:Float in [-0.46,-0.24,0,0.24,0.46] {
                    let left=width*(x-0.058),rightEdge=width*(x+0.058)
                    n.rod(V(left,h,z+0.52),V(rightEdge,h,z+0.52),0.018,0x89928b)
                    for i in [left,rightEdge] {n.rod(V(i,h-0.75,z+0.52),V(i,h,z+0.52),0.018,0x89928b)}
                }
            }
        }
        batch()
        gallery(n,width,-9.32)
        n.box(V(0,9,-12.7),V(width,1.9,0.48),navy)
        for k in -2...2 {
            let x=Float(k)*width/5
            n.box(V(x,10,-12.5),V(3.25,0.84,0.28),0x293c4a)
            for j in -4...4 {for y:Float in [9.84,10.2] {
                let m=mat(0xecfcff);m.lightingModel = .constant
                n.box(V(x+Float(j)*0.34,y,-12.33),V(0.286,0.24,0.11),0xecfcff)
            }}
        }
        stand.addChildNode(n.flattenedClone())
    }
    func draw(_ g:Match,_ delta:Float,_ r:Racket?=nil,_ phase:Float=0) {
        pavilion.update(g)
        blur.isHidden=true
        ball.isHidden=false;shadow.isHidden=false
        if let r=r,r.mirror {
            air.animate(g,scene:scene,lens:camera.camera!,dt:delta)
            mirrorPlayer(r,delta)
            return
        }
        for i in 0...1 {
            let a=g.players[i]
            athletes[i].root.isHidden=i==1 && g.mode == .practice
            shadows[i].isHidden=athletes[i].root.isHidden
            var pose=a.pose(g.m,g.clock,i)
            var face:V?
            if i==0,let r=r,r.paired,r.hasScreen,r.stage==4 {
                face=r.screen.normal
                // Preserve the authored hand at impact. During setup the
                // screen controls the entire racket, including its shaft.
                let free=g.state == .ready ? Float(1):1-ease(a.weight)
                if free>0 && r.fittedHand != nil {
                    let live=r.mirrorPose()
                    for joint in [Joint.RElbow,.RHand] {
                        pose[joint]=mix(pose[joint],live[joint],free)
                    }
                }
                let old=direction(pose[.racketTip]-pose[.RHand])
                let shaft=direction(mix(old,r.screen.shaft,free))
                if simd_length(shaft)>0.9 {
                    pose[.racketThroat]=pose[.RHand]+shaft*0.33
                    pose[.racketTip]=pose[.RHand]+shaft*0.64
                }
            }
            if !athletes[i].root.isHidden {pose=athletes[i].draw(a,pose,i,g.ball,delta,face,i==0 && g.racketMode && g.leftGrip)}
            if i==0 && g.racketMode && g.leftGrip {athletes[i].root.simdScale.x = -a.size}
            for (k,j) in [(0,3),(1,10)] {
                let foot=footShadows[i*2+k]
                let location=a.pos+local(g.grip(mix(pose.joints[j+2],pose.joints[j+3],0.42),i)*a.size,i)
                foot.simdPosition=V(location.x,0.013,location.z)
                foot.isHidden=athletes[i].root.isHidden
                foot.opacity=CGFloat(limit(1-(location.y-0.06)*6.5))
            }
            shadows[i].simdPosition=a.pos+up*0.007
        }
        machine.isHidden=g.mode != .practice
        net.simdPosition.z=sin(g.netShake*56)*g.netShake*0.19
        var visible=g.ball
        if !g.paused,g.state == .live,let flight=g.flight,g.tick<flight.end {
            visible=mix(g.ball,flight.samples[g.tick+1],limit(phase))
            if g.tick>0 && g.tick != flight.first && g.tick != flight.cord {
                let travel=g.ball-flight.samples[g.tick-1]
                let d=simd_length(travel)
                if d>0.035 {
                    blur.isHidden=false
                    blur.simdOrientation=simd_quatf(from:up,to:travel/d)
                    blur.simdPosition=visible-travel*0.64
                    blur.opacity=CGFloat(0.23*limit((d-0.035)*16))
                    blur.simdScale=V(0.03,d*0.83,0.03)
                }
            }
        }
        ball.simdPosition=visible
        shadow.simdPosition=V(visible.x,0.012,visible.z)
        shadow.opacity=CGFloat(0.94-0.52*limit(visible.y/2.5))
        marker.isHidden=g.bounce==nil || g.receiver != 0
        if let b=g.bounce {marker.simdPosition=V(b.x,0.021,b.z)}
        air.animate(g,scene:scene,lens:camera.camera!,dt:delta)
        let p=g.players[0].pos
        let zoom=g.close ? Float(1):0
        let chase=g.racketMode && g.close
        let target=chase ? V(p.x*0.76,2.98,p.z+5.85):V(p.x*(0.4+zoom*0.46),8.5-zoom*4.5,33.5+max(0,p.z-12.25)-zoom*14.6+min(0,p.z-12.4)*(0.3+zoom*0.58))
        follow=follow == .zero ? target:mix(follow,target,delta>0.5 ? 1:1-exp(-(chase ? 3.65:4.5)*delta))
        camera.simdPosition=follow
        camera.eulerAngles=SCNVector3(chase ? -0.204:-0.282+zoom*0.008,follow.x*(chase ? 0.032:0.017),0)
        camera.camera!.fieldOfView=CGFloat(20.7+zoom*24)
        ball.simdScale=V(repeating:max(1.15,simd_distance(follow,g.ball)*(0.042+zoom*0.026)))
        if !blur.isHidden {
            let r=radius*ball.simdScale.x*0.79
            blur.simdScale=V(r,blur.simdScale.y,r)
        }
        for (i,n) in crowd.enumerated() {n.simdPosition.y=0.006*sin(g.clock*(1.6+Float(i%4)*0.17)+Float(i)*3)}
    }
}
