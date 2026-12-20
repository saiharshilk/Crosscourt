import Foundation
import simd
typealias V = SIMD3<Float>
let dt:Float = 1/240, radius:Float = 0.0335
func limit(_ x:Float,_ lo:Float = 0,_ hi:Float = 1)->Float { min(max(x,lo),hi) }
func ease(_ x:Float)->Float { let u=limit(x); return u*u*(3-2*u) }
func mix(_ a:V,_ b:V,_ f:Float)->V { a+(b-a)*f }
func local(_ p:V,_ side:Int)->V { side==0 ? p : V(-p.x,p.y,-p.z) }
func netHeight(_ x:Float)->Float { 0.914+0.156*pow(abs(x)/6.4,1.6) }
enum Stroke:String,CaseIterable {
    case drive="Flat", top="Topspin", slice="Slice", lob="Lob", drop="Drop", serve="Serve", volley="Volley", overhead="Smash"
    var spin:Float {
        switch self {case .top:return 175; case .lob:return 95; case .slice,.drop:return -83; case .volley:return -24; default:return 35}
    }
}
struct Ball {
    var p:V, v:V, spin:Float
    mutating func step() {
        let speed=simd_length(v)
        let lift=spin == 0 ? 0 : (spin > 0 ? -1:Float(1))/(2+speed/(radius*abs(spin)))
        v -= v*(0.0186*speed*dt)
        v.y += dt*(0.0365*lift*speed*speed-9.81)
        p += v*dt
    }
    mutating func bounce() {
        p.y=radius
        v.y *= spin < 0 ? -0.63 : -0.75
        let k=limit(0.73+spin*0.00074,0.58,0.89)
        v.x *= k; v.z *= k; spin *= 0.53
    }
}
struct Flight {
    var samples:[V]=[]
    var first=0, end=0, net=0, cord=0
    var speed=0
    var landing:V {samples[first]}
    init(_ start:V,_ target:V,_ kind:Stroke,_ power:Float,_ error:Float=0,_ curve:Float=0,_ measuredSpin:Float?=nil) {
        let horizontal=V(target.x-start.x,0,target.z-start.z)
        let d=simd_length(horizontal)
        let dir=horizontal/max(d,0.01)
        let pace:Float
        switch kind {
        case .serve:pace=30+power*14
        case .top:pace=20+power*9
        case .slice:pace=17+power*6
        // Scale pace with distance so even a short lob volley climbs over a net player.
        case .lob:pace=d/limit(2.15-0.023*d-0.08*limit(power),1.45,1.9)
        case .drop:pace=10
        case .volley:pace=18+power*6
        case .overhead:pace=28+power*8
        default:pace=22+power*10
        }
        var vx=pace
        var vy:Float=0
        let spin=measuredSpin ?? kind.spin
        // Solve the vertical component at a fixed horizontal speed. Slow low balls
        // until a legal arc exists, then apply the player's timing error.
        for _ in 0..<7 {
            var low:Float = -16, high:Float=20, clearance:Float=0
            for _ in 0..<13 {
                vy=(low+high)*0.5
                var b=Ball(p:start,v:dir*vx+V(0,vy,0),spin:spin)
                for _ in 0..<850 {
                    let old=b.p
                    b.step()
                    if old.z*b.p.z<=0 {clearance=b.p.y-netHeight(b.p.x)}
                    if simd_dot(b.p-start,dir)>=d {break}
                }
                if b.p.y>radius {high=vy} else {low=vy}
            }
            if clearance > (kind == .serve ? 0.10 : 0.24) {break}
            vx *= 0.91
        }
        var b=Ball(p:start,v:dir*vx+V(0,vy+error,0),spin:spin)
        speed=Int(simd_length(b.v)*3.6)
        samples=[start]
        for i in 1...1200 {
            let last=b.p
            b.step()
            b.v.x+=curve*dt*(first==0 ? 1:0.35)
            if last.z*b.p.z<=0 && abs(b.p.x)<6.41 && b.p.y<netHeight(b.p.x)+radius {
                if b.p.y>netHeight(b.p.x)-0.025 {
                    cord=i; b.v *= 0.61; b.v.y=abs(b.v.y)*0.4+0.6
                } else {
                    net=i; b.p.z=0; samples.append(b.p); break
                }
            }
            if b.p.y<=radius {
                b.bounce()
                if first==0 {first=i} else {samples.append(b.p);break}
            }
            samples.append(b.p)
        }
        end=samples.count-1
        if first==0 {first=end}
    }
}
struct Score {
    var point=[0,0], games=[0,0], winner:Int?
    var tie:Bool {games==[6,6]}
    var total:Int {point[0]+point[1]}
    var server:Int {tie ? ((total+1)/2)%2 : (games[0]+games[1])%2}
    var box:Float {total%2==0 ? 1 : -1}
    func display(_ i:Int)->String {
        if tie {return String(point[i])}
        if point.min()!>=3 {return point[i]>point[1-i] ? "AD" : "40"}
        return ["0","15","30","40"][min(point[i],3)]
    }
    mutating func award(_ i:Int)->Bool {
        point[i]+=1
        guard point[i]>=(tie ? 7:4),point[i]-point[1-i]>=2 else {return false}
        point=[0,0]; games[i]+=1
        if games[i]==7 || (games[i]>=6 && games[i]-games[1-i]>=2) { winner=i }
        return true
    }
}
