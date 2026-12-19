import simd

enum SwingRead:String {
    case fore="Forehand", back="Backhand", serve="Serve", smash="Overhead volley"
    case foreCut="Forehand slice", backCut="Backhand slice"
    var cut:Bool {self == .foreCut || self == .backCut}
    var forehand:Bool {self != .back && self != .backCut}
}

struct SwingWindow {
    private var samples:[(time:Double,x:Float,y:Float)]=[]
    mutating func observe(_ pose:CourtPose,_ left:Bool,_ width:Float,_ time:Double) {
        samples.removeAll {time-$0.time>0.38}
        guard let hand=left ? pose.lw:pose.rw else {return}
        let v=(hand-pose.center)/max(0.10,width)
        samples.append((time,left ? -v.x:v.x,v.y*0.75))
    }
    func read(_ time:Double,_ normal:V?,_ templateFore:Bool,_ speed:Float,_ servePeak:Float)->SwingRead {
        let live=samples.filter {time-$0.time<0.4}
        let inward=(normal?.z ?? 0)>0.38
        let side=live.first?.x ?? 0
        let fore=inward ? false:abs(side)>0.28 ? side>0:templateFore
        if let end=live.last,time-end.time<0.22,let top=live.map({$0.y}).min() {
            if top < -0.39 {
                return speed>max(135,servePeak*1.24) ? .smash:.serve
            }
            let open=(normal?.y ?? 0)*(fore ? 1:-1)
            if end.y-top>0.16 && (open>0.07 || inward || (normal?.z ?? 0) < -0.48) {
                return fore ? .foreCut:.backCut
            }
        }
        return fore ? .fore:.back
    }
}
