import SceneKit
import simd

final class Player {
    let root=Node(), shirt=Node(), waist=Node(), head=Node(), racket=Node(), neck=Node()
    var parts=[String:Node]()
    let skin:Int, fabric:Int, trim:Int, shorts:Int
    let white=0xf5f8fb, dark=0x131f36
    init(_ parent:Node,_ cpu:Bool) {
        skin=cpu ? 0x994e31:0xc27c51
        fabric=cpu ? 0xff683b:0xeaf4fa
        trim=cpu ? 0x521c30:0x135697
        shorts=cpu ? 0xf5f7ef:0x102440
        parent.addChildNode(root)
        for n in [shirt,waist,head,racket,neck] {root.addChildNode(n)}
        shirt.loft([(-0.11,0.164,0.13),(-0.09,0.192,0.145),(-0.04,0.192,0.147),(0.01,0.183,0.133),(0.08,0.18,0.119),(0.16,0.165,0.112),(0.39,0.17,0.116),(0.64,0.193,0.13),(0.81,0.217,0.13),(0.91,0.222,0.113),(0.97,0.183,0.097),(1.025,0.086,0.076),(1.03,0.05,0.045)],fabric,0.022)
        shirt.loft([(0.98,0.162,0.095),(1.028,0.089,0.079),(1.042,0.068,0.071)],trim)
        for j in 0...2 {
            let x=Float(j-1)*0.021
            shirt.rod(V(x-0.007,0.795,0.134),V(x+0.007,0.85,0.13),0.005,trim)
        }
        waist.oval(V(0,-0.063,0),V(0.166,0.107,0.114),shorts)
        neck.loft([(-0.12,0.079,0.075),(0.5,0.065,0.067),(0.91,0.07,0.068)],skin)
        head.loft([(-0.135,0.03,0.05),(-0.105,0.074,0.081),(-0.056,0.087,0.099),(0.025,0.092,0.111),(0.085,0.083,0.093),(0.12,0.032,0.05)],skin)
        head.oval(V(0,-0.04,-0.099),V(0.017,0.026,0.021),skin)
        head.oval(V(0,-0.08,-0.09),V(0.026,0.004,0.006),0x76382a)
        head.oval(V(0,0.039,0.031),V(0.099,0.106,0.099),0x261916)
        for i:Float in [-1,1] {
            head.oval(V(i*0.09,-0.021,0.008),V(0.018,0.031,0.019),skin)
            head.oval(V(i*0.038,-0.012,-0.098),V(0.013,0.007,0.004),0x2e1b14)
            head.oval(V(i*0.039,0.004,-0.101),V(0.023,0.005,0.004),0x30201d)
            head.oval(V(i*0.078,0.008,0.044),V(0.022,0.062,0.067),0x271a16)
        }
        if cpu {
            head.loft([(0.007,0.101,0.117),(0.047,0.103,0.116)],white)
        } else {
            head.oval(V(0,0.069,0.008),V(0.107,0.087,0.127),white,28)
            head.oval(V(0,0.031,-0.108),V(0.101,0.012,0.084),white).eulerAngles.x = -0.12
            head.box(V(0,0.045,0.127),V(0.076,0.016,0.01),trim,0.003)
            head.oval(V(0,0.154,0),V(0.012,0.008,0.012),trim)
        }
        for side in ["L","R"] {
            func group(_ k:String)->Node {let n=root.add();parts[side+k]=n;return n}
            let upper=group("arm"), lower=group("fore"),thigh=group("thigh"),shin=group("shin"),foot=group("foot"),hand=group("hand")
            upper.loft([(0.24,0.056,0.052),(0.33,0.062,0.065),(0.61,0.055,0.061),(0.9,0.042,0.043),(1.09,0.034,0.033)],skin)
            upper.loft([(-0.235,0.002,0.002),(-0.165,0.063,0.065),(0.04,0.085,0.088),(0.33,0.078,0.082),(0.51,0.073,0.076),(0.53,0.056,0.06)],fabric,0.025)
            upper.loft([(0.44,0.077,0.081),(0.51,0.076,0.079)],trim)
            lower.loft([(-0.1,0.028,0.029),(0,0.043,0.044),(0.24,0.054,0.05),(0.65,0.039,0.037),(1.04,0.026,0.028)],skin)
            lower.loft([(0.69,0.042,0.041),(0.9,0.038,0.037)],white)
            lower.loft([(0.73,0.043,0.042),(0.76,0.043,0.042)],trim)
            hand.oval(.zero,V(0.043,0.056,0.037),skin)
            for j in 0...3 {hand.oval(V(0.023,Float(j)*0.018-0.029,-0.019),V(0.026,0.011,0.019),skin)}
            hand.oval(V(-0.027,0.025,-0.019),V(0.019,0.031,0.016),skin)
            thigh.loft([(0,0.079,0.09),(0.49,0.088,0.094),(0.78,0.069,0.072),(0.95,0.056,0.06),(1.09,0.046,0.048)],skin)
            thigh.loft([(-0.13,0.058,0.092),(0,0.106,0.121),(0.25,0.11,0.126),(0.57,0.102,0.116),(0.59,0.086,0.09)],shorts,0.04)
            thigh.loft([(0.53,0.106,0.123),(0.55,0.105,0.122)],cpu ? trim:0x44bcde)
            shin.loft([(-0.11,0.036,0.037),(0,0.056,0.056),(0.31,0.062,0.069),(0.49,0.056,0.06),(0.85,0.035,0.034),(1,0.031,0.034)],skin)
            shin.loft([(0.59,0.057,0.058),(0.68,0.052,0.054),(0.91,0.043,0.044),(1.08,0.043,0.042)],white,0.016)
            for f:Float in [0.63,0.68] {shin.loft([(f,0.057,0.058),(f+0.023,0.056,0.057)],trim)}
            foot.box(V(0,-0.067,-0.058),V(0.123,0.043,0.293),white,0.019)
            foot.oval(V(0,-0.029,-0.021),V(0.061,0.062,0.117),white)
            foot.oval(V(0,-0.042,-0.113),V(0.063,0.039,0.094),white)
            foot.box(V(0,-0.03,0.072),V(0.095,0.035,0.022),trim,0.009)
            for s:Float in [-1,1] {
                foot.rod(V(s*0.056,-0.036,-0.094),V(s*0.054,0,0.012),0.009,trim)
            }
        }
        racket.rod(V(0,-0.079,0),V(0,0.165,0),0.018,white)
        for j in 0...11 {let y=Float(j)*0.018-0.065;racket.rod(V(0,y,0),V(0,y+0.002,0),0.0184,0xbfc6cd)}
        for s:Float in [-1,1] {racket.rod(V(0,0.155,0),V(s*0.084,0.364,0),0.011,dark)}
        func rim(_ a:Float)->V {V(sin(a)*0.125,0.485+cos(a)*0.163,0)}
        for j in 0..<48 {
            let a=Float(j)*Float.pi/24
            racket.rod(rim(a),rim(a+0.134),0.011,(j%24<5 || j%24>18) ? dark:cpu ? 0xd9fb46:0xff552a)
        }
        for j in -8...8 {
            let f=Float(j)/9, q=sqrt(1-f*f)
            racket.rod(V(0.125*f,0.485-0.163*q,0),V(0.125*f,0.485+0.163*q,0),0.0017,0xd9e1e9,5)
            racket.rod(V(-0.125*q,0.485+0.163*f,0),V(0.125*q,0.485+0.163*f,0),0.0017,0xb6c5cc,5)
        }
        for n in [racket,head,shirt,waist,neck]+Array(parts.values) {
            let flat=n.flattenedClone();n.childNodes.forEach{$0.removeFromParentNode()};n.addChildNode(flat)
        }
    }
    func draw(_ a:Athlete,_ p:Pose,_ i:Int,_ ball:V) {
        root.simdPosition=a.pos;root.simdScale=V(repeating:a.size);root.eulerAngles.y=i==0 ? 0:.pi
        shirt.align(p[.pelvis],p[.neck],p[.RShoulder]-p[.LShoulder])
        waist.align(p[.pelvis],p[.neck],p[.RHip]-p[.LHip],false)
        neck.align(p[.neck],p[.head])
        head.simdPosition=p[.head]
        let look=local(ball-a.pos,i)-p[.head]
        head.eulerAngles.y=CGFloat(-limit(atan2(look.x,max(0.3,-look.z)),-1.12,1.12))
        head.eulerAngles.x=CGFloat(limit(atan2(look.y,max(1,simd_length(look))),-0.43,0.8))
        for (j,s) in [(3,"L"),(10,"R")] {
            let b=p.joints
            parts[s+"thigh"]!.align(b[j],b[j+1])
            parts[s+"shin"]!.align(b[j+1],b[j+2])
            let foot=parts[s+"foot"]!
            foot.simdPosition=b[j+2]
            let dir=b[j+3]-b[j+2]
            foot.eulerAngles.y=CGFloat(atan2(-dir.x,-dir.z))
            foot.eulerAngles.x=CGFloat(limit((dir.y+0.06)*6,-0.8,0.18))
            parts[s+"arm"]!.align(b[j+4],b[j+5])
            parts[s+"fore"]!.align(b[j+5],b[j+6])
            parts[s+"hand"]!.simdPosition=b[j+6]
        }
        let v=p[.racketTip]-p[.RHand]
        var x=simd_cross(v,front+up*a.open)
        if simd_length(x)<0.06 {x=right}
        racket.align(p[.RHand],p[.racketTip],x,false)
        parts["Rhand"]!.simdOrientation=racket.simdOrientation
    }
}
