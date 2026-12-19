import AVFoundation
import Vision
import CoreImage
import simd

struct CourtPose {
    typealias Point=SIMD2<Float>
    var left:Point,right:Point,lw:Point?,rw:Point?,le:Point?,re:Point?,hips:Point?,nose:Point?
    var center:Point {(left+right)/2}
    var width:Float {simd_distance(left,right)}
    var lean:Float {center.x-(hips?.x ?? center.x)}
    var tilt:Float {(right.y-left.y)/max(0.08,width)}
    func raised(_ rightHand:Bool)->Bool {
        guard let wrist=rightHand ? lw:rw else {return false}
        return wrist.y<center.y-width*0.36
    }
}

final class CourtCamera:NSObject,AVCaptureVideoDataOutputSampleBufferDelegate {
    private let session=AVCaptureSession(),queue=DispatchQueue(label:"club.harbour.camera",qos:.userInitiated)
    private let context=CIContext(options:[.cacheIntermediates:false])
    private var last=0.0
    var frame:((CGImage,CourtPose?,Double)->Void)?
    var failure:((String)->Void)?
    func start() {
        AVCaptureDevice.requestAccess(for:.video){[weak self] allowed in
            guard let self=self else {return}
            guard allowed else {self.failure?("Allow Camera in System Settings, then retry.");return}
            self.queue.async { [weak self] in self?.configure() }
        }
    }
    private var stopped=false
    private func configure() {
        guard !stopped else {return}
        let devices=AVCaptureDevice.DiscoverySession(deviceTypes:[.builtInWideAngleCamera],mediaType:.video,position:.unspecified).devices
        guard let device=devices.first,let input=try? AVCaptureDeviceInput(device:device),session.canAddInput(input) else {failure?("Built-in Mac camera unavailable");return}
        session.addInput(input)
        if session.canSetSessionPreset(.vga640x480) {session.sessionPreset = .vga640x480}
        let out=AVCaptureVideoDataOutput()
        out.alwaysDiscardsLateVideoFrames=true
        out.setSampleBufferDelegate(self,queue:queue)
        guard session.canAddOutput(out) else {failure?("Camera output unavailable");return}
        session.addOutput(out)
        if let c=out.connection(with:.video),c.isVideoMirroringSupported {
            c.automaticallyAdjustsVideoMirroring=false;c.isVideoMirrored=false
        }
        session.startRunning()
    }
    func stop(){queue.async { [self] in stopped=true;session.stopRunning()}}
    func captureOutput(_ output:AVCaptureOutput,didOutput sample:CMSampleBuffer,from connection:AVCaptureConnection) {
        let stamp=CACurrentMediaTime()
        guard stamp-last>0.052,let buffer=CMSampleBufferGetImageBuffer(sample) else {return}
        last=stamp
        autoreleasepool {
            let request=VNDetectHumanBodyPoseRequest()
            try? VNImageRequestHandler(cvPixelBuffer:buffer,orientation:.up).perform([request])
            let image=CIImage(cvPixelBuffer:buffer).oriented(.upMirrored)
            let small=image.transformed(by:CGAffineTransform(scaleX:288/image.extent.width,y:216/image.extent.height))
            guard let preview=context.createCGImage(small,from:small.extent) else {return}
            var pose:CourtPose?
            if let person=request.results?.first {
                func joint(_ name:VNHumanBodyPoseObservation.JointName)->CourtPose.Point? {
                    guard let p=try? person.recognizedPoint(name),p.confidence>0.35 else {return nil}
                    return CourtPose.Point(1-Float(p.x),1-Float(p.y))
                }
                if let l=joint(.leftShoulder),let r=joint(.rightShoulder),simd_distance(l,r)>0.065 {
                    pose=CourtPose(left:l,right:r,lw:joint(.leftWrist),rw:joint(.rightWrist),le:joint(.leftElbow),re:joint(.rightElbow),hips:joint(.root),nose:joint(.nose))
                }
            }
            frame?(preview,pose,stamp)
        }
    }
}
