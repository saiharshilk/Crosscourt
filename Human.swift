import SceneKit
import simd
typealias M = simd_float4x4
typealias Q = simd_quatf
func direction(_ v:V)->V {v/max(0.0001,simd_length(v))}
func rotate(_ m:M,_ v:V,_ w:Float)->V {
    let r=m*SIMD4<Float>(v,w)
    return V(r.x,r.y,r.z)
}
func frame(_ x:V,_ y:V)->Q {
    let axis=direction(y)
    var z=simd_cross(x,axis)
    if simd_length(z)<0.001 {z=simd_cross(front,axis)}
    z=direction(z)
    return Q(simd_float3x3(columns:(simd_cross(axis,z),axis,z)))
}
func placement(_ source:V,_ dest:V,_ rotation:Q)->M {
    var t=M(rotation)
    t.columns.3=SIMD4(dest-rotation.act(source),1)
    return t
}
func segment(_ a:V,_ b:V,_ c:V,_ d:V,_ base:Q=Q(angle:0,axis:up))->M {
    let r=direction(b-a)
    let q=Q(from:base.act(r),to:direction(d-c))*base
    var t=M(q)
    let delta=(simd_length(d-c)/max(0.001,simd_length(b-a))-1)*q.act(r)
    for k in 0...2 {t[k]+=SIMD4(delta*r[k],0)}
    t.columns.3=SIMD4(c-rotate(t,a,0),1)
    return t
}
final class Human {
    let data:Data,n:Int,e:SCNGeometryElement
    var anchor=[V]()
    let mesh=Node()
    private var mapping:SCNGeometrySource?
    struct Skin {
        var p:SIMD4<Float>,normal:SIMD4<Float>,bones:SIMD4<UInt16>,weights:SIMD4<Float>
    }
    struct Vertex {
        var p:SIMD4<Float>,normal:SIMD4<Float>,color:SIMD4<Float>
    }
    var skin=[Skin](),vertices=[Vertex]()
    var transforms=[M](repeating:matrix_identity_float4x4,count:23)
    var cloth=SCNMaterial()
    private var bones=[Node]()
    init(_ file:String) {
        let raw=try! Data(contentsOf:assets.appendingPathComponent(file+".mesh"))
        func read<T>(_ offset:Int,_ type:T.Type)->T { raw.withUnsafeBytes{$0.loadUnaligned(fromByteOffset:offset,as:type)} }
        let count=Int(read(0,UInt32.self))
        n=count
        let m=Int(read(4,UInt32.self))
        for i in 0..<17 {
            let o=8+i*12
            anchor.append(V(read(o,Float.self),read(o+4,Float.self),read(o+8,Float.self)))
        }
        let start=8+17*12, end=start+count*52
        data=raw.subdata(in:start..<end)
        e=SCNGeometryElement(data:raw.subdata(in:end..<raw.count),primitiveType:.triangles,primitiveCount:m,bytesPerIndex:4)
        cloth.lightingModel = .physicallyBased;cloth.isDoubleSided=true
        cloth.diffuse.contents=NSColor.white
        if file=="Rowan" || file=="Vale" {
            cloth.diffuse.contents=NSImage(contentsOf:assets.appendingPathComponent("Cotton.png"))
            cloth.normal.contents=texture("Weave.png");cloth.normal.intensity=0.42
            cloth.roughness.contents=0.74
            cloth.shaderModifiers=[.surface:"""
            #pragma body
            float skin = smoothstep(0.48,0.52,_surface.diffuseTexcoord.x);
            _surface.roughness = mix(0.78,0.54,skin);
            float grazing=1.0-saturate(dot(_surface.normal,_surface.view));
            float edge=grazing*grazing;
            _surface.emission.rgb+=float3(0.12,0.14,0.16)*edge*edge*grazing;
            float2 uv=_surface.diffuseTexcoord;
            float fabric=(1.0-skin)*smoothstep(0.13,0.17,uv.y)*(1.0-smoothstep(0.45,0.48,uv.y));
            // Bind-space cloth coordinates keep seams fixed through skinning.
            float shorts=(1.0-skin)*smoothstep(0.501,0.507,uv.y)*(1.0-smoothstep(0.628,0.631,uv.y));
            float hem=smoothstep(0.61,0.612,uv.y)*(1.0-smoothstep(0.614,0.616,uv.y));
            float stripe=smoothstep(0.066,0.070,abs(uv.x-0.25));
            float3 kit=mix(float3(0.035,0.123,0.106),float3(0.22,0.39,0.32),max(hem,stripe));
            _surface.diffuse.rgb*=mix(float3(1.0),kit,shorts);
            float seam=abs(uv.y-0.278-0.26*abs(uv.x-0.25));
            float panel=1.0-smoothstep(0.002,0.006,seam);
            _surface.diffuse.rgb*=1.0+fabric*(0.11-0.55*panel+0.028*sin(uv.y*440.0));

            """]
            cloth.diffuse.mipFilter = .linear
            cloth.diffuse.maxAnisotropy=16
        }
    }
    func bind(_ parent:Node) {
        parent.addChildNode(mesh)
        data.withUnsafeBytes{ bytes in
            for i in 0..<n {
                let start=i*52
                func read<T>(_ offset:Int,_ type:T.Type)->T { bytes.loadUnaligned(fromByteOffset:start+offset,as:type) }
                let pos=SIMD4(read(0,Float.self),read(4,Float.self),read(8,Float.self),Float(1))
                let normal=SIMD4(read(12,Float.self),read(16,Float.self),read(20,Float.self),Float(0))
                let c=SIMD4<Float>(read(24,SIMD4<UInt8>.self))/255
                vertices.append(Vertex(p:pos,normal:normal,color:SIMD4(pow(c.x,2.2),pow(c.y,2.2),pow(c.z,2.2),1)))
                skin.append(Skin(p:pos,normal:normal,bones:read(28,SIMD4<UInt16>.self),weights:read(36,SIMD4<Float>.self)))
            }
        }
    }
    // Active players share a static vertex buffer between frames. The skeleton
    // matrices map directly from model bind space into the player's local frame.
    // Spectators are posed once on the CPU so they can be batched by section.
    func rig(_ parent:Node) {
        bind(parent)
        deform()
        let weights=SCNGeometrySource(data:skin.map{$0.weights}.withUnsafeBytes{Data($0)},semantic:.boneWeights,vectorCount:n,usesFloatComponents:true,componentsPerVector:4,bytesPerComponent:4,dataOffset:0,dataStride:16)
        let indices=SCNGeometrySource(data:skin.map{SIMD4<UInt8>(truncatingIfNeeded:$0.bones)}.withUnsafeBytes{Data($0)},semantic:.boneIndices,vectorCount:n,usesFloatComponents:false,componentsPerVector:4,bytesPerComponent:1,dataOffset:0,dataStride:4)
        bones=transforms.map{_ in Node()}
        for b in bones {parent.addChildNode(b)}
        let bind=bones.map{_ in NSValue(scnMatrix4:SCNMatrix4Identity)}
        let base=mesh.geometry!
        mesh.skinner=SCNSkinner(baseGeometry:base,bones:bones,boneInverseBindTransforms:bind,boneWeights:weights,boneIndices:indices)
        mesh.skinner?.skeleton=parent
        mesh.boundingBox=(SCNVector3(-2,-0.4,-2),SCNVector3(2,3,2))
    }
    func deform() {
        for i in 0..<n {
            let v=skin[i]
            var pt=SIMD4<Float>.zero,nor=pt
            for j in 0..<4 {
                if v.weights[j]<=0 {break}
                let m=transforms[Int(v.bones[j])]
                pt += (m*v.p)*v.weights[j]
                nor += (m*v.normal)*v.weights[j]
            }
            vertices[i].p=pt;vertices[i].normal=nor
        }
        let buffer=vertices.withUnsafeBytes{Data($0)}
        func source(_ s:SCNGeometrySource.Semantic,_ o:Int,_ width:Int=3)->SCNGeometrySource {
            SCNGeometrySource(data:buffer,semantic:s,vectorCount:n,usesFloatComponents:true,componentsPerVector:width,bytesPerComponent:4,dataOffset:o,dataStride:48)
        }
        if mapping==nil {
            let uv=skin.enumerated().map { index,v -> CGPoint in
                let uniform=vertices[index].color.z>0.37
                let u=(uniform ? 0.25:0.75)+v.p.x*0.36+v.p.z*0.05
                return CGPoint(x:CGFloat(u),y:CGFloat(0.99-v.p.y*0.507))
            }
            mapping=SCNGeometrySource(textureCoordinates:uv)
        }
        let geometry=SCNGeometry(sources:[source(.vertex,0),source(.normal,16),source(.color,32,4),mapping!],elements:[e])
        geometry.firstMaterial=cloth
        mesh.geometry=geometry
    }
    private var previousShaft=V(0,1,0)
    private var lastRim=V.zero
    private var palmGuide=[V.zero,V.zero]
    func pose(_ p:Pose,_ turn:Float,_ pitch:Float,_ update:Bool=true,
              rim:V = .zero,stroke:Float=0,elapsed:Float=0) {
        let carry=stroke>0 && elapsed>0 && elapsed<0.12 && simd_length(lastRim)>0.9
        let priorRim=lastRim
        lastRim=rim
        let pelvis=p[.pelvis], axis=p[.neck]-pelvis
        let hips=frame(p[.RHip]-p[.LHip],mix(up,direction(axis),0.27))
        // Preserve the high hitting shoulder on serves without bending the spine.
        let shoulders=p[.RShoulder]-p[.LShoulder]
        let level=frame(shoulders,axis)
        let tilt=asin(limit(simd_dot(direction(shoulders),direction(axis)),-0.28,0.28))
        let chest=level*Q(angle:tilt,axis:V(0,0,1))
        let neck=p[.neck]+direction(axis)*0.053
        let face=Q(angle:-turn,axis:up)*Q(angle:pitch,axis:right)
        for i in 0...4 {
            let t:[Float]=[0,0.18,0.39,0.66,1]
            transforms[i]=placement(mix(anchor[0],anchor[1],t[i]),mix(pelvis,neck,t[i]),simd_slerp(hips,chest,ease(t[i])))
        }
        // Keep the head supported by the cervical chain during deep lunges.
        let headBase=p[.head]-face.act(up*0.038)
        let reach=simd_length(headBase-neck)
        let head=neck+direction(headBase-neck)*limit(reach,0.082,0.142)
        transforms[5]=segment(anchor[1],anchor[2],neck,head,simd_slerp(chest,face,0.55))
        transforms[6]=placement(anchor[2],head,face)
        for s in 0...1 {
            let j=3+s*7,k=7+s*8
            let a=anchor,b=p.joints
            let foot=b[j+3]-b[j+2]
            let footRot=Q(angle:atan2(-foot.x,-foot.z),axis:up)*Q(angle:limit((foot.y+0.06)*5,-0.75,0.14),axis:right)
            transforms[k]=segment(a[j],a[j+1],b[j],b[j+1],hips)
            transforms[k+1]=segment(a[j+1],a[j+2],b[j+1],b[j+2],footRot)
            transforms[k+2]=placement(a[j+2],b[j+2]-up*0.011,footRot)
            let sh=b[j+4],el=b[j+5],hand=b[j+6]
            let ray=direction(hand-el)
            var wrist=hand-ray*0.086
            let handle = p[.racketTip]-p[.RHand]
            let palm=a[j+6]+V(s==1 ? -0.024:0.024,-0.0125,0.004)
            let separation=simd_distance(hand,p[.RHand]+direction(handle)*0.105)
            let grip:Float=s==1 ? 1:ease((0.125-separation)/0.09)
            var roll=simd_slerp(chest,hips,0.48)
            if grip>0 {
                let across=V(s==1 ? -0.03:0.03,0.035,-0.062)
                let rest=a[j+6]-a[j+5]
                let along=direction(handle)
                // Line the knuckles up with the handle. Keep a bend-plane
                // reference when the forearm points along the shaft on serves.
                let projected=ray-along*simd_dot(ray,along)
                let support=simd_cross(along,chest.act(right))
                var natural=projected+support*(0.14*ease(1-simd_length(projected)/0.23))
                // Transport the palm with the racket when arm and shaft align.
                // Only damp axial roll, never the direction or position of the handle.
                if carry && simd_length(palmGuide[s])>0.9 {
                    let prior=palmGuide[s]
                    let carried=frame(rim,along).act(frame(priorRim,previousShaft).inverse.act(prior))
                    let angle=atan2(simd_dot(along,simd_cross(carried,natural)),simd_dot(carried,natural))
                    let confidence=ease((simd_length(projected)-0.08)/0.42)
                    let gain=1-exp(-elapsed*(3+34*confidence))
                    let correction=limit(angle*gain,-elapsed*13,elapsed*13)
                    natural=mix(natural,Q(angle:correction,axis:along).act(carried),stroke*grip)
                }
                palmGuide[s]=direction(natural)
                let grasp=frame(simd_cross(along,natural),along)*frame(simd_cross(across,rest),across).inverse
                let loose=Q(from:roll.act(direction(rest)),to:ray)*roll
                var q=simd_slerp(loose,grasp,grip)
                let pivot=mix(a[j+6],palm,grip)
                // Centre the grip in the palm, then limit flexion against
                // the actual forearm. Preserve axial roll and racket position.
                let knuckles=direction(rest)
                let reach=pivot-a[j+5]
                let limitAngle:Float=0.15+0.18*stroke
                for _ in 0..<3 {
                    let forearm=direction(hand-q.act(reach)-el)
                    let straighten=Q(from:q.act(knuckles),to:forearm)
                    let angle=straighten.angle
                    if angle<=limitAngle {break}
                    q=Q(angle:(angle-limitAngle)*0.73,axis:straighten.axis)*q
                }
                wrist=hand-q.act(reach)
                transforms[k+7]=placement(pivot,hand,q)
                // Share pronation with the distal forearm, keeping the elbow stable.
                let aligned=Q(from:q.act(direction(a[j+5]-a[j+4])),to:direction(wrist-el))*q
                roll=simd_slerp(roll,aligned,0.68*grip)
            } else {
                palmGuide[s] = .zero
                transforms[k+7]=segment(a[j+5],a[j+6],wrist,hand,simd_slerp(chest,hips,0.48))
            }
            transforms[k+3]=segment(a[j+3],a[j+4],sh,el,chest)
            transforms[k+4]=segment(a[j+3],a[j+4],sh,el,simd_slerp(chest,hips,0.28))
            transforms[k+5]=segment(a[j+4],a[j+5],el,wrist,chest)
            transforms[k+6]=segment(a[j+4],a[j+5],el,wrist,roll)
        }
        previousShaft=direction(p[.racketTip]-p[.RHand])
        if !update {return}
        if bones.isEmpty {deform()}
        else {for j in bones.indices {bones[j].simdTransform=transforms[j]}}
    }
}
