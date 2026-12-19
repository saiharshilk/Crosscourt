import Vision
import Foundation
// Pipe a mirrored HUD crop flipped back to camera coordinates, BGRA 416x312 at 10 Hz.
@main struct Replay {
    static func main() throws {
        var tracker=TurnTracker(),i=0
        var last=[-100,-100]
        let bytes=416*312*4
        while true {
            var data=Data()
            while data.count<bytes {
                let chunk=FileHandle.standardInput.readData(ofLength:bytes-data.count)
                if chunk.isEmpty {return}
                data.append(chunk)
            }
            try autoreleasepool {
                try data.withUnsafeMutableBytes { ptr in
                    var pixel:CVPixelBuffer?
                    CVPixelBufferCreateWithBytes(nil,416,312,kCVPixelFormatType_32BGRA,ptr.baseAddress!,416*4,nil,nil,nil,&pixel)
                    let req=VNDetectHumanBodyPoseRequest()
                    try VNImageRequestHandler(cvPixelBuffer:pixel!,orientation:.up).perform([req])
                    let body=req.results?.first
                    func shoulder(_ name:VNHumanBodyPoseObservation.JointName)->CGPoint? {
                        guard let p=try? body?.recognizedPoint(name),p.confidence>0.35 else {return nil}
                        return p.location
                    }
                    var old=false
                    if let l=shoulder(.leftShoulder),let r=shoulder(.rightShoulder) {
                        old=hypot(l.x-r.x,l.y-r.y)>0.065
                    }
                    let pose=tracker.read(body,Double(i)/10)
                    for (j,ok) in [old,pose != nil].enumerated() {
                        if ok {
                            if i-last[j]>5 {print(j,"resumed",i)}
                            last[j]=i
                        } else if i-last[j]==5 {print(j,"paused",i)}
                    }
                }
            }
            i+=1
        }
    }
}
