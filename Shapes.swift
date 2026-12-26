import AppKit
import SceneKit
import simd

typealias Node=SCNNode
let up=V(0,1,0), right=V(1,0,0), front=V(0,0,1)
let assets=Bundle.main.resourceURL!
func color(_ n:Int,_ a:CGFloat=1)->NSColor {
    NSColor(srgbRed:CGFloat(n>>16)/255,green:CGFloat((n>>8)&255)/255,blue:CGFloat(n&255)/255,alpha:a)
}
var materials=[Int:SCNMaterial]()
func mat(_ n:Int)->SCNMaterial {
    if let m=materials[n] {return m}
    let m=SCNMaterial()
    m.diffuse.contents=color(n);m.lightingModel = .physicallyBased
    m.roughness.contents=0.72
    if [0x89928b,0xad843a,0x24272a,0xb9bec2,0xb99545].contains(n) {m.metalness.contents=0.85;m.roughness.contents=0.33}
    materials[n]=m;return m
}
func map(_ file:String,_ lit:Bool=false)->SCNMaterial {
    let m=SCNMaterial()
    m.diffuse.contents=NSImage(contentsOf:assets.appendingPathComponent(file))!
    m.diffuse.mipFilter = .linear;m.diffuse.maxAnisotropy=16
    m.lightingModel=lit ? .physicallyBased:.constant
    m.isDoubleSided=true;return m
}
extension SCNNode {
    @discardableResult func add(_ g:SCNGeometry?=nil,_ p:V = .zero,_ c:Int=0)->Node {
        let n=Node(geometry:g);n.simdPosition=p;addChildNode(n)
        if let g=g, g.materials.isEmpty || c != 0 {g.firstMaterial=mat(c)}
        return n
    }
    @discardableResult func box(_ p:V,_ size:V,_ c:Int,_ r:CGFloat=0)->Node {
        let b=SCNBox(width:CGFloat(size.x),height:CGFloat(size.y),length:CGFloat(size.z),chamferRadius:r)
        b.chamferSegmentCount=2
        return add(b,p,c)
    }
    // Box with metric texture coordinates, so tiled surfaces keep one scale.
    @discardableResult func slab(_ p:V,_ size:V,_ material:SCNMaterial,_ tile:Float=0.5)->Node {
        var v=[SCNVector3](),normal=[SCNVector3](),uv=[CGPoint](),index=[Int32]()
        for axis in 0..<3 {
            for sign:Float in [-1,1] {
                let a=(axis+1)%3,b=(axis+2)%3,base=Int32(v.count)
                for (s,t) in [(Float(-1),Float(-1)),(1,-1),(1,1),(-1,1)] {
                    var q=V.zero,n=V.zero
                    q[axis]=sign*size[axis]/2;q[a]=s*size[a]/2;q[b]=t*size[b]/2;n[axis]=sign
                    v.append(SCNVector3(q));normal.append(SCNVector3(n))
                    let along=axis==0 ? (q.z,q.y):axis==1 ? (q.x,q.z):(q.x,q.y)
                    uv.append(CGPoint(x:CGFloat((along.0+p.x)*tile),y:CGFloat(-(along.1+p.y)*tile)))
                }
                index += sign>0 ? [base,base+1,base+2,base,base+2,base+3]:[base,base+2,base+1,base,base+3,base+2]
            }
        }
        let g=SCNGeometry(sources:[SCNGeometrySource(vertices:v),SCNGeometrySource(normals:normal),SCNGeometrySource(textureCoordinates:uv)],elements:[SCNGeometryElement(indices:index,primitiveType:.triangles)])
        g.firstMaterial=material
        return add(g,p)
    }
    @discardableResult func oval(_ p:V,_ size:V,_ c:Int,_ segments:Int=16)->Node {
        let b=SCNSphere(radius:1);b.segmentCount=segments
        let n=add(b,p,c);n.simdScale=size;return n
    }
    @discardableResult func rod(_ a:V,_ b:V,_ r:Float,_ c:Int,_ segments:Int=10)->Node {
        let g=SCNCylinder(radius:CGFloat(r),height:1);g.radialSegmentCount=segments
        let n=add(g,(a+b)*0.5,c)
        n.simdOrientation=simd_quatf(from:up,to:simd_normalize(b-a));n.simdScale.y=simd_length(b-a)
        return n
    }
    @discardableResult func plane(_ p:V,_ w:Float,_ h:Float,_ m:SCNMaterial,_ floor:Bool=false)->Node {
        let g=SCNPlane(width:CGFloat(w),height:CGFloat(h));g.firstMaterial=m
        let n=add(g,p);if floor {n.eulerAngles.x = -CGFloat.pi/2};n.castsShadow=false;return n
    }
    func align(_ a:V,_ b:V,_ x:V=right,_ scale:Bool=true) {
        let y=simd_normalize(b-a)
        var z=simd_cross(x,y)
        if simd_length(z)<0.01 {z=simd_cross(front,y)}
        z=simd_normalize(z)
        simdOrientation=simd_quatf(simd_float3x3(columns:(simd_cross(y,z),y,z)))
        simdPosition=a
        if scale {simdScale.y=simd_length(b-a)}
    }
    // Elliptical rings describe anatomical and garment profiles along a bone.
    @discardableResult func loft(_ profile:[(Float,Float,Float)],_ c:Int,_ folds:Float=0)->Node {
        var v=[SCNVector3](),norm=[SCNVector3](),ix=[Int32]()
        let count=28
        for (i,row) in profile.enumerated() {
            let h=profile[min(i+1,profile.count-1)],l=profile[max(0,i-1)]
            for j in 0..<count {
                let a=Float(j)*2*Float.pi/Float(count),x=cos(a),z=sin(a)
                let wrinkle=1+folds*sin(a*7+row.0*4)*cos(a*3-row.0*8)
                v.append(SCNVector3(x*row.1*wrinkle,row.0,z*row.2*wrinkle))
                let slope=((h.1-l.1)*x*x+(h.2-l.2)*z*z)/max(0.0001,h.0-l.0)
                norm.append(SCNVector3(x,-slope,z*row.1/row.2))
                if i>0 {
                    let a=Int32(i*count+j), b=Int32(i*count+(j+1)%count),s=Int32(count)
                    ix += [a-s,a,b,b,b-s,a-s]
                }
            }
        }
        let g=SCNGeometry(sources:[SCNGeometrySource(vertices:v),SCNGeometrySource(normals:norm)],elements:[SCNGeometryElement(indices:ix,primitiveType:.triangles)])
        return add(g,.zero,c)
    }
}
