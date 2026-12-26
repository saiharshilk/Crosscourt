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
        scene.background.contents=texture("Sky.jpg")
        scene.background.intensity=2.7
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
        let g=SCNSphere(radius:CGFloat(radius));g.segmentCount=48
        g.firstMaterial=Finish.felt;ball.add(g)
        let ring=SCNTorus(ringRadius:0.27,pipeRadius:0.016)
        let indicator=mat(0xe5ff77);indicator.lightingModel = .constant
        ring.firstMaterial=indicator;marker.add(ring)
        buildFeeder()
        buildNet();grounds.install(root)
        for s:Float in [-1,1] {
            stands(V(s*11.8,0,0),-s*Float.pi/2,39.5)
            corner(s)
        }
        stands(V(0,0,-19.45),0,24)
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
    // Cord, headband and strap move together on a net cord. Posts stay planted.
    func buildNet() {
        let cloth=net.add(Model("Net").geometry(Finish.gear))
        cloth.renderingOrder=4
        scene.rootNode.add(Model("Posts").geometry(Finish.gear))
    }
    // MARK: Stadium
    // Each stand is a lower bowl, a glazed club level, an upper deck and a
    // cantilevered roof. Rows share one builder so corners meet the sides.
    private let pitch:Float=0.57
    private var seed:UInt32=713
    private func random(_ max:Int)->Int {seed=seed &* 1664525 &+ 1013904223;return Int(seed>>8)%max}
    private func seating(_ chunks:[Node],_ width:Float,_ y:Float,_ z:Float,_ far:Bool,_ aisles:[Float]) {
        let count=Int(width/pitch)
        for k in 0..<count {
            let x=(Float(k)-Float(count-1)/2)*pitch
            if aisles.contains(where:{abs(x-$0)<0.62}) {continue}
            let chunk=chunks[min(chunks.count-1,k*chunks.count/count)]
            let seat=chunk.add(grounds.model("Seat"),V(x,y,z));seat.eulerAngles.y = .pi
            if random(100)<(far ? 9:6) {continue}
            grounds.fan(chunk,random(16),V(x,y+0.012,z+0.02),Float.pi+Float(random(13)-6)*0.05,0.95+Float(random(12))*0.0085,far)
        }
    }
    private func flush(_ chunks:[Node],_ stand:Node) {
        for a in chunks where !a.childNodes.isEmpty {
            let f=a.flattenedClone();f.castsShadow=false;stand.addChildNode(f);crowd.append(f)
            a.childNodes.forEach{$0.removeFromParentNode()}
        }
    }
    // Concrete tread with a pale nosing so rows stay readable at a distance.
    private func tread(_ n:Node,_ width:Float,_ y:Float,_ z:Float,_ depth:Float,_ rise:Float) {
        n.slab(V(0,y-rise/2-0.02,z),V(width,rise+0.05,depth),Finish.concrete)
        n.box(V(0,y-0.012,z+depth/2-0.035),V(width,0.03,0.075),0xc9c6b8)
    }
    private func railing(_ n:Node,_ a:V,_ b:V,_ height:Float,_ posts:Int,_ glass:Bool=false) {
        for h in glass ? [height]:[height,height*0.55] {n.rod(a+up*h,b+up*h,0.021,0xb9bec2,8)}
        for i in 0...posts {let p=mix(a,b,Float(i)/Float(posts));n.rod(p,p+up*height,0.017,0xb9bec2,6)}
        if glass {
            let pane=n.box((a+b)/2+up*(height*0.5),V(simd_length(b-a),height*0.86,0.012),0)
            pane.geometry!.firstMaterial=Finish.pane;pane.simdOrientation=simd_quatf(from:right,to:direction(b-a))
        }
    }
    private func stairs(_ n:Node,_ x:Float,_ y:Float,_ z:Float,_ depth:Float,_ rise:Float) {
        for k in 0...1 {
            let step=V(x,y-0.09-Float(k)*rise/2,z+Float(k)*depth/2)
            n.slab(step,V(1.14,0.20,depth/2),Finish.concrete)
            n.box(step+V(0,0.102,depth/4-0.03),V(1.1,0.012,0.05),0xe8c65a)
        }
    }
    // Glazed hospitality level with mullions, a lit interior and a planted edge.
    private func club(_ n:Node,_ width:Float,_ depth:Float) {
        n.slab(V(0,7.12,depth+0.35),V(width,0.34,2.1),Finish.concrete)
        n.box(V(0,7.12,depth+1.42),V(width,0.42,0.06),0x133d2e)
        n.box(V(0,7.345,depth+1.42),V(width,0.035,0.10),0xb99545)
        n.box(V(0,8.3,depth-1.7),V(width,2.2,0.1),0x6b5a45)
        let span=max(2,Int(width/1.9)),size=width/Float(span)
        for j in 0...span {
            let x=Float(j)*size-width/2
            n.box(V(x,8.33,depth),V(0.07,2.12,0.13),0x20302a)
            if j<span {
                let p=n.box(V(x+size/2,8.33,depth),V(size-0.05,2.08,0.03),0);p.geometry!.firstMaterial=Finish.pane
                if j%2==0 {let l=n.box(V(x+size/2,9.22,depth-0.8),V(size*0.6,0.035,0.4),0);l.geometry!.firstMaterial=Finish.lamp}
                // Guests, tables and curtains read as soft shapes behind the glass.
                n.box(V(x+size*0.3,7.75,depth-1.0),V(0.5,0.9,0.4),[0x3a4650,0xb8a98e,0x58433a,0x2c4a3e][random(4)],0.12)
                n.box(V(x+size*0.72,7.86,depth-0.8),V(0.42,1.15,0.32),[0xd8d2c4,0x28344a,0x7c2f3b,0x8d9aa4][random(4)],0.13)
            }
        }
        railing(n,V(-width/2,7.29,depth+1.36),V(width/2,7.29,depth+1.36),0.98,max(3,Int(width/2.4)),true)
    }
    // Steel cantilevers carry a translucent canopy over the upper deck.
    private func roof(_ n:Node,_ width:Float,_ front:Float,_ back:Float) {
        let frames=max(2,Int(width/6.5))
        let tip=V(0,15.35,front),rear=V(0,16.6,back)
        for i in 0...frames {
            let x=V((Float(i)/Float(frames)-0.5)*(width-0.4),0,0)
            n.rod(x+tip,x+rear,0.10,0xe9ebe8,10)
            n.rod(x+tip+up*0.1,x+mix(tip,rear,0.62)+up*1.15,0.055,0xe9ebe8,8)
            n.rod(x+mix(tip,rear,0.62)+up*1.15,x+rear,0.055,0xe9ebe8,8)
            for t:Float in [0.32,0.62,0.86] {
                let base=mix(tip,rear,t)
                n.rod(x+base,x+base+up*(t<0.62 ? 1.25*t/0.62:1.15*(1-t)/0.38),0.032,0xe9ebe8,6)
            }
            n.rod(x+V(0,8.9,back+0.4),x+rear,0.17,0xdfe2de,12)
        }
        let canopy=n.box((tip+rear)/2+up*0.16,V(width,0.05,simd_length(rear-tip)+0.5),0)
        canopy.geometry!.firstMaterial=Finish.canopy
        canopy.simdOrientation=simd_quatf(from:front_,to:direction(tip-rear))
        n.box(tip+up*0.10,V(width,0.40,0.12),0xf0f0ea)
        n.box(tip-up*0.12,V(width,0.05,0.16),0xb99545)
        n.slab(V(0,12.7,back),V(width,8.2,0.3),Finish.concrete)
        for i in 0..<max(1,frames-1) {
            let x=(Float(i)+1)/Float(frames)*width-width/2
            grounds.prop(n,"Lights",V(x,14.95,front+0.1),.pi)
            if i%2==0 {grounds.prop(n,"Speaker",V(x+1.9,14.7,front+0.7),.pi,.zero,0.9)}
        }
    }
    private let front_=V(0,0,1)
    // Lower rows start just behind the canvas. Upper rows sit above the club.
    private func bowl(_ stand:Node,_ n:Node,_ chunks:[Node],_ lower:(Int)->Float,_ upper:(Int)->Float,_ squash:Float=1,_ aisle:(Float)->[Float]) {
        for j in 0..<11 {
            if j==3 || j==6 {flush(chunks,stand)}
            let y=2.42+Float(j)*0.425,z = -(1+Float(j)*0.81)*squash,width=lower(j),aisles=aisle(width)
            tread(n,width,y,z,0.81*squash,0.425)
            for x in aisles {
                stairs(n,x,y,z,0.81,0.425)
                if j%2==0 {n.rod(V(x,y,z),V(x,y+0.9,z),0.022,0xb9bec2,6)}
                if j<10 {n.rod(V(x,y+0.9,z),V(x,y+1.325,z-0.81),0.024,0xb9bec2,8)}
            }
            // The cross aisle carries an illuminated ribbon.
            if j==6 {
                n.slab(V(0,y+0.42,z-0.36),V(width,0.86,0.09),Finish.concrete)
                let sign=stand.plane(V(0,y+0.44,z-0.305),width,0.62,Finish.ribbon(width))
                sign.castsShadow=false
                railing(n,V(-width/2,y+0.85,z-0.36),V(width/2,y+0.85,z-0.36),0.42,max(2,Int(width/2)))
                continue
            }
            seating(chunks,width,y,z,j>3,aisles)
        }
        flush(chunks,stand)
        for j in 0..<7 {
            let y=10.05+Float(j)*0.47,z = -(9.5+Float(j)*0.80)*squash,width=upper(j),aisles=aisle(width)
            tread(n,width,y,z,0.80*squash,0.47)
            for x in aisles {stairs(n,x,y,z,0.80,0.47)}
            if j==0 {
                n.box(V(0,9.78,-9.02*squash),V(width,0.62,0.12),0x133d2e)
                n.box(V(0,10.10,-9.02*squash),V(width,0.035,0.16),0xb99545)
                railing(n,V(-width/2,10.1,-9.02*squash),V(width/2,10.1,-9.02*squash),0.82,max(3,Int(width/2)),true)
            }
            seating(chunks,width,y,z,true,aisles)
        }
        flush(chunks,stand)
    }
    func stands(_ p:V,_ angle:Float,_ width:Float) {
        let stand=scene.rootNode.add(nil,p);stand.eulerAngles.y=CGFloat(angle)
        let n=Node()
        seed=p.x<0 ? 713:p.x>0 ? 1537:2131
        if angle==0 {pavilion.install(stand)}
        n.box(V(0,1.33,-0.15),V(width,2.66,0.28),navy)
        stand.plane(V(0,1.33,0.01),width,2.66,Finish.canvas)
        n.box(V(0,2.675,-0.11),V(width+0.1,0.05,0.34),0x1c5540,0.012)
        n.box(V(0,0.05,0.02),V(width,0.10,0.05),0x0d2b22)
        // Planters soften the lip of the front row.
        for side:Float in [-1,1] {
            let length=width*0.145,count=max(2,Int(length/1.25))
            for i in 0..<count {
                let x=width*side*0.386+(Float(i)-Float(count-1)/2)*1.24
                let f=stand.add(grounds.model("Flowers"),V(x,2.52,-0.42));f.simdScale=V(0.94,0.72,0.62);f.castsShadow=false
            }
        }
        railing(n,V(-width/2,2.70,-0.62),V(width/2,2.70,-0.62),0.72,Int(width/1.6),true)
        let chunks=(0..<7).map{_ in Node()}
        bowl(stand,n,chunks,{_ in width},{_ in width},1,{w in [-w*0.27,w*0.27]})
        club(n,width,-9.32)
        roof(n,width,-7.9,-16.0)
        stand.addChildNode(n.flattenedClone())
    }
    // Rows widen with depth to close the gap between two stands.
    private func corner(_ s:Float) {
        let stand=scene.rootNode.add(nil,V(11.9*s,0,-19.6))
        stand.eulerAngles.y=CGFloat(-s*Float.pi/4)
        seed=s<0 ? 4099:5881
        let n=Node(),chunks=(0..<3).map{_ in Node()}
        // A row at depth d in the neighbouring stands meets this one on a chord.
        let squash=Float(0.5).squareRoot()
        func spread(_ depth:Float)->Float {max(0.5,depth/squash)}
        bowl(stand,n,chunks,{j in spread(1+Float(j)*0.81)},{j in spread(9.5+Float(j)*0.80)},squash,{w in w>5 ? [0]:[]})
        n.box(V(0,1.33,-0.15),V(0.5,2.66,0.4),navy)
        club(n,spread(9.32),-9.32*squash)
        roof(n,spread(16),-7.9*squash,-16*squash)
        stand.addChildNode(n.flattenedClone())
    }
    func draw(_ g:Match,_ delta:Float,_ r:Racket?=nil,_ phase:Float=0) {
        pavilion.update(g);grounds.update(g)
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
            // Keep the soft shadow under the hips as they shift and lunge.
            let under=local(g.grip(V(pose[.pelvis].x,0,pose[.pelvis].z),i)*a.size,i)
            shadows[i].simdPosition=V(a.pos.x+under.x,0.007,a.pos.z+under.z)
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
        let target=chase ? V(p.x*0.76,2.98,p.z+5.85):V(p.x*(0.44+zoom*0.42),7.6-zoom*3.6,30.8+max(0,p.z-12.25)-zoom*11.9+min(0,p.z-12.4)*(0.3+zoom*0.58))
        follow=follow == .zero ? target:mix(follow,target,delta>0.5 ? 1:1-exp(-(chase ? 3.65:4.5)*delta))
        camera.simdPosition=follow
        camera.eulerAngles=SCNVector3(chase ? -0.204:-0.238-zoom*0.030,follow.x*(chase ? 0.032:0.017),0)
        camera.camera!.fieldOfView=CGFloat(25.2+zoom*18.6)
        ball.simdScale=V(repeating:max(1.15,simd_distance(follow,g.ball)*(0.042+zoom*0.026)))
        if !blur.isHidden {
            let r=radius*ball.simdScale.x*0.79
            blur.simdScale=V(r,blur.simdScale.y,r)
        }
        for (i,n) in crowd.enumerated() {n.simdPosition.y=0.006*sin(g.clock*(1.6+Float(i%4)*0.17)+Float(i)*3)}
    }
}
