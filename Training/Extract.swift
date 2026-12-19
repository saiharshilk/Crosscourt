import Foundation
import Vision
import CoreVideo

// Sample public clips only. Coordinates match the mirrored gameplay inset.
for file in CommandLine.arguments.dropFirst() {
    let pipe=Pipe(),p=Process()
    p.executableURL=URL(fileURLWithPath:"/usr/bin/env")
    p.arguments=["ffmpeg","-loglevel","error","-i",file,"-vf","fps=9,scale=640:480","-pix_fmt","bgra","-f","rawvideo","-"]
    p.standardOutput=pipe;try p.run()
    var index=0
    while true {
        let bytes=try pipe.fileHandleForReading.read(upToCount:640*480*4)
        guard let data=bytes,data.count==640*480*4 else {break}
        autoreleasepool {
            var buffer:CVPixelBuffer?
            CVPixelBufferCreate(nil,640,480,kCVPixelFormatType_32BGRA,nil,&buffer)
            let image=buffer!
            CVPixelBufferLockBaseAddress(image,[])
            data.withUnsafeBytes{raw in
                for row in 0..<480 {memcpy(CVPixelBufferGetBaseAddress(image)!+row*CVPixelBufferGetBytesPerRow(image),raw.baseAddress!+row*2560,2560)}
            }
            CVPixelBufferUnlockBaseAddress(image,[])
            let req=VNDetectHumanBodyPoseRequest()
            try? VNImageRequestHandler(cvPixelBuffer:image,orientation:.up).perform([req])
            guard let body=req.results?.first else {return}
            var row=[file,String(index)]
            for key:VNHumanBodyPoseObservation.JointName in [.leftShoulder,.rightShoulder,.rightElbow,.rightWrist,.nose,.root] {
                if let pt=try? body.recognizedPoint(key),pt.confidence>0.35 {row += [String(1-pt.x),String(1-pt.y)]}
                else {row += ["nan","nan"]}
            }
            print(row.joined(separator:","))
        }
        index+=1
    }
    p.waitUntilExit();fflush(stdout)
}
