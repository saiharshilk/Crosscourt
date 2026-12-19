import SceneKit
import simd
import AppKit

final class Venue {
    let scene=SCNScene(), camera=Node(), net=Node(), ball=Node(), shadow=Node(), marker=Node(), machine=Node()
    var athletes=[Player](), shadows=[Node](), crowd=[Node]()
    let navy=0x143228, teal=0x27583f, white=0xeff7fd
    var follow=V.zero
    init() {
        let root=scene.rootNode
        scene.background.contents=color(0x07152b)
        camera.camera=SCNCamera();camera.camera!.zNear=0.12;camera.camera!.zFar=130
        for n in [camera,net,ball,shadow,marker,machine] {root.addChildNode(n)}
        let fill=root.add();fill.light=SCNLight();fill.light!.type = .ambient
        fill.light!.color=color(0xe0e9ff);fill.light!.intensity=510
        let key=root.add(nil,V(11,17,-7));key.light=SCNLight()
        let l=key.light!
        l.type = .directional;l.color=color(0xfff9ef);l.intensity=1040
        key.look(at:SCNVector3(0,0,0))
        l.castsShadow=true;l.shadowMapSize=CGSize(width:4096,height:4096)
        l.shadowColor=color(0x0a1f24,0.57);l.shadowMode = .deferred
        l.orthographicScale=19;l.shadowRadius=4;l.shadowSampleCount=12;l.shadowBias=0.002
        let rim=root.add(nil,V(8,6,10));rim.light=SCNLight();rim.light!.type = .directional
        rim.light!.intensity=275;rim.light!.color=color(0xc1e4ff);rim.look(at:SCNVector3(0,0,0))
        root.plane(.zero,24.32,40.96,map("court.jpg"),true)
        let sm=map("shadow.png");sm.writesToDepthBuffer=false
        for i in 0...1 {
            athletes.append(Player(root,i==1))
            shadows.append(root.plane(.zero,1.7,0.86,sm,true))
        }
        shadow.plane(.zero,0.38,0.29,sm,true)
        let g=SCNSphere(radius:CGFloat(radius));g.segmentCount=24
        let yellow=mat(0xe3ff28);yellow.emission.contents=color(0xaac200)
        g.firstMaterial=yellow;ball.add(g)
        let ring=SCNTorus(ringRadius:0.27,pipeRadius:0.016)
        let indicator=mat(0xe5ff77);indicator.lightingModel = .constant
        ring.firstMaterial=indicator;marker.add(ring)
        machine.box(V(0,0.6,-11.62),V(0.67,1.2,0.75),navy,0.1)
        machine.box(V(0,1.28,-11.62),V(0.82,0.39,0.85),teal,0.08)
        machine.rod(V(0,1.31,-11.3),V(0,1.31,-11.04),0.15,navy)
        buildNet()
        for s:Float in [-1,1] {
            stands(V(s*11.8,0,0),-s*Float.pi/2,39.5)
            bench(s)
            let corner=root.add(nil,V(15.5*s,0,-23.1))
            corner.eulerAngles.y = CGFloat(-s*0.785)
            corner.box(V(0,5,-2),V(14,12,0.3),navy)
            for row in 0..<12 {
                let h=Float(row)*0.46+2
                corner.box(V(0,h,3-Float(row)*0.55),V(Float(row)*0.75+3,0.42,0.72),0x233d36)
                for k in -2...2 {
                    corner.box(V(Float(k)*0.62,h+0.19,3.42-Float(row)*0.55),V(0.44,0.046,0.12),0x6fabbe)
                }
            }
            for j:Float in [-1,1] {official(root,V(s*8.25,0,j*16.8))}
        }
        stands(V(0,0,-19.45),0,24)
    }
    func buildNet() {
        let mesh=map("net.png")
        mesh.diffuse.wrapS = .repeat;mesh.diffuse.wrapT = .repeat
        mesh.diffuse.contentsTransform=SCNMatrix4MakeScale(0.51,0.81,1)
        for j in -10..<10 {
            let x=Float(j)*0.64, h=netHeight(x), h2=netHeight(x+0.64)
            net.plane(V(x+0.32,h/2,0),0.641,h,mesh)
            net.rod(V(x,h,0),V(x+0.64,h2,0),0.029,white)
            net.rod(V(x,0.023,0),V(x+0.64,0.023,0),0.018,navy)
        }
        net.box(V(0,0.46,0),V(0.055,0.92,0.052),white)
        for x:Float in [-6.4,6.4] {
            net.rod(V(x,0,0),V(x,1.13,0),0.075,navy)
            net.rod(V(x,1.11,0),V(x,1.15,0),0.079,teal)
            net.box(V(x,0.06,0),V(0.27,0.12,0.29),navy,0.03)
            net.box(V(x,0.73,0.043),V(0.22,0.46,0.12),navy,0.025)
            for j in 0...2 {net.rod(V(x-0.075+Float(j)*0.05,0.68,0.11),V(x-0.025+Float(j)*0.05,0.79,0.11),0.013,0xc7ff59)}
        }
    }
    func official(_ n:Node,_ p:V) {
        let a=n.add(nil,p)
        a.oval(V(0,1.39,0),V(0.104,0.132,0.116),0xba774b)
        a.oval(V(0,1.49,0.025),V(0.12,0.062,0.147),white)
        a.oval(V(0,1.07,0),V(0.213,0.305,0.131),0x13949a)
        for s:Float in [-1,1] {
            a.rod(V(s*0.14,1.22,0),V(s*0.23,0.71,0.15),0.059,0xab6841)
            a.rod(V(s*0.09,0.89,0),V(s*0.24,0.08,0.11),0.09,navy)
            a.oval(V(s*0.24,0.07,0.13),V(0.08,0.068,0.15),white)
        }
    }
    func bench(_ s:Float) {
        let base=scene.rootNode.add(nil,V(8.2*s,0,0))
        for z:Float in [-4,4] {
            base.box(V(0,0.48,z),V(0.67,0.1,3.3),white,0.04)
            base.box(V(0.29*s,0.83,z),V(0.08,0.64,3.3),navy,0.03)
            for j:Float in [-1,1] {
                base.box(V(0,0.23,z+j*1.32),V(0.53,0.46,0.08),navy)
                base.box(V(0,0.58,z+j),V(0.64,0.12,0.39),teal,0.052)
            }
            base.box(V(0,0.67,z),V(0.44,0.3,1.16),0x132b4b,0.145)
            base.box(V(0,0.37,z+2.1),V(0.67,0.74,0.68),navy,0.06)
            base.box(V(0,0.75,z+2.1),V(0.68,0.075,0.69),white,0.025)
        }
        if s<0 {
            base.box(V(0,1,0),V(0.98,2,1.05),navy,0.12)
            for j in 0...7 {base.rod(V(0.52,Float(j)*0.24+0.2,-0.4),V(0.52,Float(j)*0.24+0.2,0.4),0.031,white)}
            base.box(V(0,2.19,0),V(1.13,0.36,1.24),teal,0.07)
            official(base,V(0.06,1.57,0))
            base.rod(V(-0.3,2,0),V(-0.3,3.43,0),0.042,navy)
            base.box(V(0,3.44,0),V(1.63,0.12,1.68),white,0.05)
        } else {official(base,V(-0.56,0,0))}
    }
    func stands(_ p:V,_ angle:Float,_ width:Float) {
        let n=scene.rootNode.add(nil,p);n.eulerAngles.y=CGFloat(angle)
        n.box(V(0,1.33,-0.15),V(width,2.66,0.28),navy)
        n.plane(V(0,1.33,0.01),width,2.66,map("banner.png"))
        n.box(V(0,2.66,-0.11),V(width,0.055,0.28),teal)
        let rows=[Node(),Node(),Node()]
        let palette=[0x3b526a,0x233249,0x54607a,0x7b828b,0x3c506e,0x93715e,0x1e3758,0x454654,0x798b98,0x164054,0x28334e]
        let skins=[0x825841,0x9a6851,0x654435,0x583426]
        var seed:UInt32=713
        func random(_ max:Int)->Int {seed=seed &* 1664525 &+ 1013904223;return Int(seed>>8)%max}
        for j in 0..<15 {
            let y=2.42+Float(j)*0.425,z = -1-Float(j)*0.81
            n.box(V(0,y-0.32,z),V(width,0.59,0.89),0x203e34)
            if j==6 {
                n.box(V(0,y+0.72,z+0.75),V(width,0.86,0.08),navy);continue
            }
            for k in 0..<Int(width/0.57) {
                let x=Float(k)*0.57-width/2+0.26
                if abs(abs(x)-width*0.27)<0.61 {
                    if j%2==0 {n.box(V(x,y,z+0.4),V(0.55,0.06,0.08),0x859086)}
                    continue
                }
                let a=rows[random(3)],b=V(x,y+0.51+Float(random(14))*0.012,z)
                a.box(b,V(0.47,0.56,0.17),0x153b2e)
                if random(10)==0 {continue}
                let c=palette[random(palette.count)],h=skins[random(4)]
                a.oval(b+V(0,0,0.14),V(0.223,0.305,0.147),c,8)
                for side:Float in [-1,1] {
                    a.rod(b+V(side*0.16,0.16,0.16),b+V(side*0.235,-0.11,0.22),0.062,c,5)
                    a.rod(b+V(side*0.235,-0.11,0.22),b+V(side*0.076,-0.17,0.34),0.042,h,5)
                }
                let head=b+V(Float(random(9)-4)*0.01,0.35,0.18)
                a.oval(head,V(0.108,0.14,0.12),h,8)
                a.oval(head+V(0,0.082,-0.011),V(0.113,0.084,0.124),random(9)==0 ? 0xb5af9f:0x161621,8)
            }
        }
        for a in rows {let f=a.flattenedClone();f.castsShadow=false;n.addChildNode(f);crowd.append(f)}
        n.box(V(0,9,-12.7),V(width,1.9,0.48),navy)
        for k in -2...2 {
            let x=Float(k)*width/5
            n.box(V(x,10,-12.5),V(3.25,0.84,0.28),0x293c4a)
            for j in -4...4 {for y:Float in [9.84,10.2] {
                let m=mat(0xecfcff);m.lightingModel = .constant
                n.box(V(x+Float(j)*0.34,y,-12.33),V(0.286,0.24,0.11),0xecfcff)
            }}
        }
    }
    func draw(_ g:Match,_ delta:Float) {
        for i in 0...1 {
            let a=g.players[i]
            athletes[i].root.isHidden=i==1 && g.mode == .practice
            shadows[i].isHidden=athletes[i].root.isHidden
            athletes[i].draw(a,a.pose(g.m,g.clock),i,g.ball)
            shadows[i].simdPosition=a.pos+up*0.007
        }
        machine.isHidden=g.mode != .practice
        net.simdPosition.z=sin(g.netShake*56)*g.netShake*0.19
        ball.simdPosition=g.ball
        shadow.simdPosition=V(g.ball.x,0.012,g.ball.z)
        marker.isHidden=g.bounce==nil || g.receiver != 0
        if let b=g.bounce {marker.simdPosition=V(b.x,0.021,b.z)}
        let p=g.players[0].pos
        let zoom=g.close ? Float(1):0
        let target=V(p.x*(0.4+zoom*0.46),8.5-zoom*4.5,33.5+max(0,p.z-12.25)-zoom*14.6+min(0,p.z-12.4)*(0.3+zoom*0.58))
        follow=follow == .zero ? target:mix(follow,target,delta>0.5 ? 1:1-exp(-4.5*delta))
        camera.simdPosition=follow
        camera.eulerAngles=SCNVector3(-0.282+zoom*0.008,follow.x*0.017,0)
        camera.camera!.fieldOfView=CGFloat(20.7+zoom*24)
        ball.simdScale=V(repeating:max(1.15,simd_distance(follow,g.ball)*(0.042+zoom*0.026)))
        for (i,n) in crowd.enumerated() {n.simdPosition.y=0.018*sin(g.clock*2.2+Float(i)*3)}
    }
}
