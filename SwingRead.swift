import simd

enum SwingRead:String {
    case fore="Forehand", back="Backhand", serve="Serve", smash="Overhead volley"
    case foreCut="Forehand slice", backCut="Backhand slice"
    var cut:Bool {self == .foreCut || self == .backCut}
    var forehand:Bool {self != .back && self != .backCut}
}

struct SwingWindow {
    private var samples:[(time:Double,x:Float,y:Float)]=[]
    private var shafts:[(time:Double,v:V,face:V)]=[]
    mutating func observe(_ pose:CourtPose,_ left:Bool,_ width:Float,_ time:Double) {
        samples.removeAll {time-$0.time>0.38}
        guard let hand=left ? pose.lw:pose.rw else {return}
        let v=(hand-pose.center)/max(0.10,width)
        samples.append((time,left ? -v.x:v.x,v.y*0.75))
    }
    // The phone reports the shaft three times for every camera frame, so the
    // racket head is followed from its angle as well as from the wrist.
    mutating func observe(_ shaft:V,_ face:V,_ time:Double) {
        shafts.removeAll {time-$0.time>0.20}
        shafts.append((time,shaft,face))
    }
    // Estimated vertical speed of the racket head in metres per second.
    // Positive climbs through the ball, negative cuts down behind it. The
    // camera runs about a tenth of a second late, so it still sees the drop
    // when a topspin swing is already climbing. Lean on the shaft if it is live.
    func climb(_ time:Double)->Float {
        var speed:Float=0
        if let end=samples.last,time-end.time<0.22,
           let start=samples.last(where:{end.time-$0.time>=0.085}),end.time-start.time<0.24 {
            // Image Y points down. One unit is a shoulder width.
            speed-=(end.y-start.y)*(shafts.isEmpty ? 0.57:0.30)/Float(end.time-start.time)
        }
        if let end=shafts.last,time-end.time<0.06,let start=shafts.last(where:{end.time-$0.time>=0.045}) {
            speed+=(end.v.y-start.v.y)*0.42/Float(end.time-start.time)
        }
        return speed
    }
    // Turn of the racket around the player in radians per second. A forehand
    // comes round one way for its whole forward swing and a backhand the other,
    // while the hand itself moves out and then back across on both.
    func spin(_ time:Double)->Float {
        guard let end=shafts.last,time-end.time<0.06,let start=shafts.last(where:{end.time-$0.time>=0.045}) else {return 0}
        return simd_cross(start.v,end.v).y/Float(end.time-start.time)
    }
    // How fast the racket head turns towards the Mac, in metres per second.
    // Negative while it goes back. The camera cannot see this, the shaft can.
    func ahead(_ time:Double)->Float {
        guard let end=shafts.last,time-end.time<0.06,let start=shafts.last(where:{end.time-$0.time>=0.045}) else {return 0}
        return (start.v.z-end.v.z)*0.64/Float(end.time-start.time)
    }
    // Speed of the racket through the ball. Zero on the take-back and on the
    // return to ready.
    func through(_ time:Double,_ fore:Bool)->Float {
        let ahead=ahead(time)
        return max(0,ahead)+0.35*limit(ahead/0.6)*max(0,fore ? spin(time):-spin(time))
    }
    // Whether the racket is still being taken back. A backhand is often carried
    // across the front to load, so it also has to come round its own way.
    func loading(_ time:Double,_ fore:Bool)->Bool {
        ahead(time) < -0.5 || !fore && spin(time)>1
    }
    // A forehand's racket head lags behind the hand and whips round late, so
    // moving ahead is enough. A backhand comes round from the start.
    func swinging(_ time:Double,_ fore:Bool,_ least:Float)->Bool {
        through(time,fore)>least && (fore || spin(time) < -1.5)
    }
    // Upward tilt of the side that meets the ball, averaged on the way in. Every
    // stroke is nearly square at contact. A topspin swing arrives there from a
    // closed face and a slice from an open one. A forehand uses the side that
    // faced the Mac at rest, a backhand the one now towards the net.
    func open(_ normal:V?,_ fore:Bool)->Float {
        guard let n=normal else {return 0}
        let side:Float = !fore && n.z>0 ? -1:1
        if shafts.isEmpty {return n.y*side}
        return shafts.map{$0.face.y}.reduce(0,+)*side/Float(shafts.count)
    }
    func read(_ time:Double,_ normal:V?,_ templateFore:Bool,_ speed:Float,_ servePeak:Float,trust:Float=0.15)->SwingRead {
        let live=samples.filter {time-$0.time<0.4}
        // Weigh where the hand has been, which way the racket comes round and
        // whether the screen has turned in, as it does on most backhands.
        let place=live.isEmpty ? 0:live.map{$0.x}.reduce(0,+)/Float(live.count)
        var score=limit(place*1.2,-1,1)+limit(spin(time)*0.15,-1.2,1.2)+(templateFore ? trust:-trust)
        if let n=normal {score-=0.9*limit((n.z-0.15)/0.45)}
        let fore=score>0
        if let end=live.last,time-end.time<0.22 {
            // A serve is still overhead as the racket comes through. A slice
            // also starts high, but the hand has dropped by then.
            let recent=live.filter {end.time-$0.time<0.21}.map{$0.y}.min() ?? end.y
            if recent < -0.39 && end.y < -0.20 {
                return speed>max(135,servePeak*1.24) ? .smash:.serve
            }
            // A topspin swing also dips before it climbs. Only the direction
            // through the ball and the face angle separate it from a slice.
            let rise=climb(time),open=open(normal,fore)
            if rise < -0.95 && open > -0.16 || rise < -0.42 && open>0.17 {
                return fore ? .foreCut:.backCut
            }
        }
        return fore ? .fore:.back
    }
}
