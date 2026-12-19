import SceneKit
import simd
import AppKit
final class Grounds {
    var props=[String:SCNGeometry]()
    var people=[Int:SCNGeometry]()
    var shade=map("shadow.png")
    func prop(_ parent:Node,_ name:String,_ pos:V,_ yaw:Float=0) {
        if props[name]==nil {
            let d=try! Data(contentsOf:assets.appendingPathComponent(name+".prop"))
            let count=d.count/40
            func src(_ s:SCNGeometrySource.Semantic,_ offset:Int,_ components:Int=3)->SCNGeometrySource {
                SCNGeometrySource(data:d,semantic:s,vectorCount:count,usesFloatComponents:true,componentsPerVector:components,bytesPerComponent:4,dataOffset:offset,dataStride:40)
            }
            let indices=SCNGeometryElement(data:nil,primitiveType:.triangles,primitiveCount:count/3,bytesPerIndex:4)
            let g=SCNGeometry(sources:[src(.vertex,0),src(.normal,12),src(.color,24,4)],elements:[indices])
            let m=SCNMaterial();m.lightingModel = .physicallyBased;m.isDoubleSided=true;g.firstMaterial=m
            props[name]=g
        }
        let new=parent.add(props[name],pos);new.eulerAngles.y=CGFloat(yaw)
        shade.writesToDepthBuffer=false
        new.plane(V(0,0.009,0),name=="Bench" ? 4.5:1.6,name=="Tower" ? 2.35:1.23,shade,true)
    }
    // Shared posed LODs for spectators, judges, officials and ball crew.
    @discardableResult func person(_ parent:Node,_ id:Int,_ pos:V,_ yaw:Float,_ scale:Float=1)->Node {
        let fan=id>=10
        if people[id]==nil {
            let model=Human((id%3==1 ? "Vale":"Rowan")+(fan ? "Seats":"Staff"))
            model.bind(Node())
            let outfits=[0xe6e4d6,0x232943,0x5e7984,0x783c2e,0xb59976,0x465434,0xababac,0xf3f6ef,0xbd9054,0x495361,0x89a0a7,0x7f6d96]
            let shirt=fan ? outfits[(id-10)%12]:id==0 ? 0xe3decf:id==5 ? 0x384c59:0x253448
            let trousers=fan ? 0x404343:id==0 ? 0x475960:0x1d2a3b
            func tint(_ c:Int)->SIMD4<Float> {
                let v=SIMD4<Float>(Float(c>>16),Float((c>>8)&255),Float(c&255),255)/255
                return v*v
            }
            for k in model.vertices.indices {
                let v=model.vertices[k],p=v.p
                if v.color.z>0.38 && p.y>0.26 && p.y<1.6 {
                    model.vertices[k].color=tint(p.y>0.968 ? shirt:trousers)
                }
                if (id==1 || id==2 || id==6 || id==7) && p.y<0.81 && p.y>0.119 {model.vertices[k].color=tint(trousers)}
                if id%4==0 && p.y>1.77 {model.vertices[k].color=tint(fan ? 0xc59e76:0x35291d)}
            }
            let sitting=fan || id==0 || id==6 || id==7
            let crouch=(id==3 || id==4)
            let judge=(id==1 || id==2)
            let y:Float=sitting ? 0.57:crouch ? 0.48:judge ? 0.85:0.98
            let lean:Float=crouch ? 0.37:judge ? 0.31:sitting ? 0.09+Float(id%4)*0.042:0.04
            let top=y+sqrt(0.28-lean*lean)
            var p=Pose(joints:[V](repeating:.zero,count:19))
            p[.pelvis]=V(0,y,0);p[.neck]=V(0,top,-lean);p[.head]=V(0,top+0.216,-lean-0.079)
            for (j,s) in [(3,Float(-1)),(10,Float(1))] {
                p.joints[j]=V(s*0.104,y,0)
                p.joints[j+1]=sitting ? V(s*0.154,0.54,-0.43):crouch ? V(s*0.21,s>0 ? 0.114:0.53,s>0 ? -0.062:-0.41):V(s*0.201,0.52,judge ? -0.21:-0.068)
                p.joints[j+2]=V(s*(judge ? 0.36:0.19),0.09,sitting ? -0.45:crouch ? (s>0 ? 0.33:-0.26):0)
                p.joints[j+3]=p.joints[j+2]+V(0.02*s,-0.06,-0.17)
                p.joints[j+4]=V(s*0.195,top-0.05,-lean)
                var elbow=V(s*0.237,top-0.342,-lean-0.04)
                var hand=V(s*0.208,top-0.611,-lean-0.092)
                if sitting {
                    elbow=V(s*0.248,top-0.33,-0.19)
                    hand=V(s*0.127,0.649,-0.443)
                    if fan && id%3==1 {hand=V(s*0.039,0.93,-0.404)}
                    if fan && id%4==0 {hand=V(-s*0.04,0.765,-0.375)}
                } else if judge {hand=V(s*0.218,0.602,-0.262);elbow.z = -0.19}
                else if crouch {hand=V(s*0.24,0.192,-0.54);elbow.z = -0.458}
                else if id==5 {hand=V(s*0.16,1.55,-0.403);elbow=V(s*0.258,1.246,-0.24)}
                else {hand=V(s*0.117,0.907,0.19);elbow.z=0.135}
                p.joints[j+5]=elbow;p.joints[j+6]=hand
            }
            p[.racketTip]=p[.RHand]+up
            model.pose(p,Float(id%5-2)*0.081,judge ? 0.09:-0.09)
            people[id]=model.mesh.geometry
        }
        let a=parent.add(people[id],pos)
        a.eulerAngles.y=CGFloat(yaw)
        a.simdScale=V(scale*(1+Float(id%3-1)*0.08),scale,scale)
        a.castsShadow = !fan
        if !fan && id != 0 {parent.plane(pos+up*0.007,1.3,0.72,shade,true)}
        return a
    }
    func install(_ root:Node) {
        prop(root,"Tower",V(-7.85,0,0),-.pi/2)
        person(root,0,V(-7.85,1.696,0),-.pi/2)
        for s:Float in [-1,1] {
            prop(root,"Bench",V(-8.12,0,s*3.23),-.pi/2)
            prop(root,"Chair",V(8.65,0,s*4.62),.pi/2)
            person(root,s>0 ? 6:7,V(8.65,0.016,s*4.62),.pi/2,0.96)
            person(root,s>0 ? 3:4,V(7.65,0,0.82*s),1.58+s*0.67,0.88)
            person(root,s>0 ? 1:2,V(s*4.22,0,-17.48),.pi+s*0.13)
            person(root,s>0 ? 8:9,V(s*7.12,0,-17.35),.pi+s*0.32,0.94)
            for z:Float in [11,-11,-15] {prop(root,"Flowers",V(s*10.92,0,z),s*Float.pi/2)}
            for x:Float in [8.7,10.07] {prop(root,"Flowers",V(s*x,0,-18.02))}
        }
        prop(root,"Camera",V(9.35,0,-12.82),2.52)
        person(root,5,V(9.675,0,-13.25),2.52)
        root.box(V(8.1,0.426,0),V(0.95,0.85,1.01),0x19372c,0.015)
    }
}
