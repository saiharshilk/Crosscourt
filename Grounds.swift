import SceneKit
import simd
import AppKit

// Everything around the court that is not architecture. Models are built by
// Art/grounds.py and Art/crowd.py, loaded once and shared between placements.
final class Grounds {
    private var models=[String:SCNGeometry]()
    private let shade=map("shadow.png")
    // The serve clock shows the pace of the latest shot.
    let speed=SCNMaterial()
    private var shown = -1
    func model(_ name:String)->SCNGeometry {
        if let g=models[name] {return g}
        let g=Model(name).geometry(Finish.gear);models[name]=g;return g
    }
    // A soft blob grounds each object where ambient light cannot reach.
    @discardableResult func prop(_ parent:Node,_ name:String,_ pos:V,_ yaw:Float=0,_ blob:V = .zero,_ scale:Float=1)->Node {
        let n=parent.add(model(name),pos);n.eulerAngles.y=CGFloat(yaw);n.simdScale=V(repeating:scale)
        if blob.x>0 {
            shade.writesToDepthBuffer=false
            n.plane(V(0,0.009,blob.y),blob.x,blob.z,shade,true)
        }
        return n
    }
    // Spectators face the court. Far variants carry a third of the triangles.
    func fan(_ parent:Node,_ id:Int,_ pos:V,_ yaw:Float,_ scale:Float,_ far:Bool) {
        let n=parent.add(model("Fan"+String(id%16)+(far ? "Far":"")),pos)
        n.eulerAngles.y=CGFloat(yaw);n.simdScale=V(repeating:scale);n.castsShadow=false
    }
    func install(_ root:Node) {
        let quarter=Float.pi/2
        prop(root,"Tower",V(-7.85,0,0),-quarter,V(1.7,0,2.3))
        prop(root,"Umpire",V(-7.83,1.705,0),-quarter)
        for s:Float in [-1,1] {
            prop(root,"Bench",V(-8.12,0,s*3.35),-quarter,V(4.6,0,1.35))
            prop(root,"Chair",V(8.65,0,s*4.62),quarter,V(0.95,0,0.95))
            prop(root,"Seated",V(8.63,0.05,s*4.62),quarter)
            prop(root,"BallKneel",V(7.65,0,0.82*s),1.58+s*0.67,V(1,0,1.2))
            prop(root,s>0 ? "Judge":"Line",V(s*4.22,0,-17.48),.pi+s*0.13,V(1.2,0,0.7))
            prop(root,"BallStand",V(s*7.12,0,-17.35),.pi+s*0.32,V(1,0,0.6))
            prop(root,"Line",V(s*9.9,0,5.5),s*quarter,V(1.1,0,0.6))
            for z:Float in [11,-11,-15] {prop(root,"Flowers",V(s*10.92,0,z),s*quarter,V(1.7,0,1.05))}
            for x:Float in [8.7,10.07] {prop(root,"Flowers",V(s*x,0,-18.02),0,V(1.7,0,1.05))}
            prop(root,"Clock",V(s*6.35,0,-18.55),.pi,V(1.3,0,0.6))
            root.plane(V(s*6.35,0.40,-18.455),0.84,0.56,speed)
        }
        prop(root,"Camera",V(9.35,0,-12.82),2.52,V(1.5,0,1.5))
        prop(root,"Operator",V(9.72,0,-13.35),2.52,V(1,0,0.6))
        prop(root,"Camera",V(-9.45,0,-12.6),-2.5,V(1.5,0,1.5))
        prop(root,"Operator",V(-9.84,0,-13.12),-2.5,V(1,0,0.6))
        Finish.glow(speed,2.6);speed.diffuse.mipFilter = .linear
        drawSpeed(0)
    }
    func update(_ g:Match) {
        if g.speed>0 && g.speed != shown {drawSpeed(g.speed)}
    }
    private func drawSpeed(_ value:Int) {
        shown=value
        let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:384,pixelsHigh:256,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        defer {NSGraphicsContext.restoreGraphicsState()}
        NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:bitmap)
        color(0x04100d).setFill();NSRect(x:0,y:0,width:384,height:256).fill()
        func label(_ s:String,_ y:CGFloat,_ size:CGFloat,_ c:Int) {
            let a:[NSAttributedString.Key:Any]=[.font:NSFont.monospacedDigitSystemFont(ofSize:size,weight:.bold),.foregroundColor:color(c)]
            let w=(s as NSString).size(withAttributes:a).width
            (s as NSString).draw(at:NSPoint(x:192-w/2,y:y),withAttributes:a)
        }
        label(value>0 ? String(value):"– –",70,128,0xffe27a)
        label("KM / H",22,38,0xcfe6d8)
        speed.diffuse.contents=bitmap.cgImage
    }
}
