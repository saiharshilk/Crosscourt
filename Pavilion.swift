import AppKit
import SceneKit

// The board is a single unlit texture refreshed only when its values change.
final class Pavilion {
    let display=SCNMaterial()
    private var previous=[String]()
    func install(_ parent:Node) {
        let frame=Node()
        frame.box(V(0,1.47,0.07),V(6.22,2.12,0.12),0x0b201d,0.05)
        frame.box(V(0,1.47,0.14),V(6.08,1.99,0.025),0xad843a)
        parent.addChildNode(frame.flattenedClone())
        display.lightingModel = .constant
        display.diffuse.mipFilter = .linear
        display.diffuse.maxAnisotropy=8
        parent.plane(V(0,1.47,0.16),6,1.92,display)
    }
    func update(_ g:Match) {
        let score=g.score
        let match=g.mode == .match
        let rows=match ? ["YOU","VALE",String(score.games[0]),String(score.games[1]),score.display(0),score.display(1)] :
            ["IN","TRIES","","",String(g.hits),String(g.attempts)]
        guard previous != rows else {return}
        previous=rows
        let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:1200,pixelsHigh:384,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        defer {NSGraphicsContext.restoreGraphicsState()}
        NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:bitmap)
        func bar(_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ c:Int) {
            color(c).setFill();NSRect(x:x,y:y,width:w,height:h).fill()
        }
        func label(_ s:String,_ x:Int,_ y:Int,_ size:CGFloat,_ c:Int) {
            let font=NSFont.monospacedDigitSystemFont(ofSize:size,weight:.semibold)
            (s as NSString).draw(at:NSPoint(x:x,y:y),withAttributes:[.font:font,.foregroundColor:color(c)])
        }
        bar(0,0,1200,384,0x092823)
        bar(0,284,1200,100,0x20473c)
        label("H A R B O U R    •    C O U R T   1",54,304,49,0xf5e3ac)
        bar(36,143,1128,3,0x426557)
        bar(935,17,3,250,0x426557)
        for i in 0...1 {
            let y=155-i*136
            label(rows[i],58,y,98,0xe1ebda)
            label(rows[i+2],780,y,98,0xe1ebda)
            label(rows[i+4],988,y,98,0xffda74)
        }
        display.diffuse.contents=bitmap.cgImage
    }
}
