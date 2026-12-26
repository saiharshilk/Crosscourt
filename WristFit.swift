import Foundation
import simd

/// Coordinates are relative to the hitting shoulder, in shoulder widths.
/// Always prefer the camera measurement. Never feed predictions back in.
struct WristFit {
    typealias Point=SIMD2<Float>
    static let weights:[Point] = {
        let data=try! Data(contentsOf:assets.appendingPathComponent("wrist.json"))
        let w=try! JSONDecoder().decode([[Float]].self,from:data)
        precondition(w.count==18)
        return w.map{Point($0[0],$0[1])}
    }()
    struct Sample {
        var elbow:Point,hand:Point,time:Double
        var fore:Point {hand-elbow}
    }
    var last:Sample?,previous:Sample?
    mutating func measure(_ p:CourtPose,_ left:Bool,_ t:Double)->Point? {
        let hand=left ? p.lw:p.rw
        guard let el=left ? p.le:p.re else {return hand}
        let shoulder=left ? p.left:p.right
        let scale=Point(left ? -1:1,-0.75)
        let width=simd_length((p.right-p.left)*scale)
        guard width>0.08 else {return hand}
        let e=(el-shoulder)*scale/width
        if let h=hand {
            let w=(h-shoulder)*scale/width
            if simd_length(e)<1.4 && simd_length(w-e)<1.4 && t>(last?.time ?? -1) {
                previous=last;last=Sample(elbow:e,hand:w,time:t)
            }
            return h
        }
        guard let a=last,let b=previous,t>a.time,t-a.time<=0.223,a.time-b.time<0.19,simd_length(e-a.elbow)<0.95 else {return nil}
        let f=a.fore,d=e-a.elbow
        let v=simd_clamp((a.fore-b.fore)*Float(1/(9*max(0.05,a.time-b.time))),Point(repeating:-0.6),Point(repeating:0.6))
        let x:[Float]=[1,a.elbow.x,a.elbow.y,f.x,f.y,d.x,d.y,Float(t-a.time),v.x,v.y,f.x*d.x,f.y*d.y,f.y*d.x,f.x*d.y,v.x*f.x,v.y*f.y,v.x*f.y,v.y*f.x]
        var prediction=a.hand
        for i in x.indices {prediction+=Self.weights[i]*x[i]}
        guard simd_length(prediction-e)<1.4 else {return nil}
        return shoulder+prediction*width/scale
    }
}

/// Web device angles are intrinsic Z-X-Y. In the player's local space the
/// outward display normal points down court (-Z), and the shaft points right.
struct ScreenFrame {
    var home:Q?, side:Float=1
    var rotation=Q(angle:0,axis:up)
    static let lead:Float=0.026
    private var attitude:Q?
    // Express a phone axis reading in the frame of the neutral grip, so the
    // direction of a swing does not depend on how far the wrist has rolled.
    func neutral(_ v:V)->V {
        guard let start=home,let q=attitude else {return v}
        return (start.inverse*q).act(v)
    }
    var lastAngleTime:Double = -1
    var shaft:V {rotation.act(right)}
    var normal:V {rotation.act(-front)}
    var calibrated:Bool {home != nil}
    static func attitude(_ a:[Float])->Q {
        let k=Float.pi/180
        return Q(angle:a[0]*k,axis:front)*Q(angle:a[1]*k,axis:right)*Q(angle:a[2]*k,axis:up)
    }
    mutating func sample(_ angles:[Float]?,_ time:Double,_ gap:Double,_ left:Bool,reset:Bool,_ rate:V = .zero) {
        guard let a=angles,a.count==3 else {return}
        let measured=Self.attitude(a)
        attitude=measured
        // The filter below trails by about one time constant. Turn the reading
        // ahead by that much with the gyro so fast swings are not shown late.
        let turn=rate*(Float.pi/180*Self.lead),amount=simd_length(turn)
        let q=amount>0.002 && !reset ? measured*Q(angle:min(amount,0.7),axis:turn/amount):measured
        if reset || home==nil {
            home=measured
            // Either end of the horizontal phone may point away from the hand.
            side=measured.act(right).z>=0 ? 1:-1
            rotation=Q(angle:0,axis:up)
        }
        let basis=Q(simd_float3x3(columns:(up*side,right*side,-front)))
        let relative=basis*home!.inverse*q*basis.inverse
        var target=relative.normalized
        if left {target=Q(ix:target.imag.x,iy:-target.imag.y,iz:-target.imag.z,r:target.real)}
        if simd_dot(target.vector,rotation.vector)<0 {target=Q(vector:-target.vector)}
        rotation=simd_slerp(rotation,target,Float(1-exp(-min(0.13,max(0.008,gap))*42))).normalized
        lastAngleTime=time
    }
}

// Compares both published gyro axis orders with the change in phone attitude.
struct GyroOrder {
    private var last:Q?,time=0.0,modern:Float=0,early:Float=0
    mutating func read(_ a:[Float],_ angles:[Float]?,_ stamp:Double)->V {
        let x=V(a[0],a[1],a[2]),z=V(a[1],a[2],a[0])
        guard let angles=angles,angles.count==3 else {last=nil;return early<modern*0.6 ? z:x}
        let q=ScreenFrame.attitude(angles),gap=Float(stamp-time)/1000
        if let from=last,gap>0.008,gap<0.10,max(simd_length(x),simd_length(z))>60 {
            var d=(from.inverse*q).normalized
            if d.real<0 {d=Q(vector:-d.vector)}
            let sine=simd_length(d.imag)
            let turned=sine<0.00001 ? V.zero:d.imag/sine*(2*atan2(sine,d.real)*57.29578/gap)
            modern=modern*0.97+simd_length(turned-x)
            early=early*0.97+simd_length(turned-z)
        }
        last=q;time=stamp
        return early<modern*0.6 ? z:x
    }
}
