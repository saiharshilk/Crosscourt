import AVFoundation
import Vision
import CoreImage
import simd

struct CourtPose {
    typealias Point=SIMD2<Float>
    var left:Point,right:Point,lw:Point?,rw:Point?,le:Point?,re:Point?,hips:Point?,nose:Point?
    var profile=false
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
    private var tracker=TurnTracker()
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
            let pose=tracker.read(request.results?.first,stamp)
            frame?(preview,pose,stamp)
        }
    }
}

// Retain frontal scale through foreshortening. Only live landmarks can
// extend tracking, and a partial observation cannot drive footwork.
struct TurnTracker {
    private var anchor:CourtPose?
    private var lastFull = -Double.infinity
    mutating func read(_ person:VNHumanBodyPoseObservation?,_ t:Double)->CourtPose? {
        guard let person=person else {return nil}
        func joint(_ name:VNHumanBodyPoseObservation.JointName,_ threshold:Float=0.35)->CourtPose.Point? {
            guard let p=try? person.recognizedPoint(name),p.confidence>threshold else {return nil}
            return CourtPose.Point(1-Float(p.x),1-Float(p.y))
        }
        return resolve(t,joint)
    }
    mutating func resolve(_ t:Double,_ lookup:(VNHumanBodyPoseObservation.JointName,Float)->CourtPose.Point?)->CourtPose? {
        func joint(_ name:VNHumanBodyPoseObservation.JointName)->CourtPose.Point? {lookup(name,0.35)}
        let recent=t-lastFull<3 ? anchor:nil
        let l=joint(.leftShoulder),r=joint(.rightShoulder)
        let nose=joint(.nose),root=joint(.root)
        func pose(_ a:CourtPose.Point,_ b:CourtPose.Point,_ partial:Bool)->CourtPose {
            CourtPose(left:a,right:b,lw:joint(.leftWrist),rw:joint(.rightWrist),
                      le:joint(.leftElbow),re:joint(.rightElbow),hips:root,nose:nose,profile:partial)
        }
        if let a=l,let b=r,b.x-a.x>max(0.065,(recent?.width ?? 0)*0.63) {
            let full=pose(a,b,false)
            if full.width >= (recent?.width ?? 0)*0.88 || t-lastFull>1 {
                anchor=full;lastFull=t
            }
            return full
        }
        guard let base=recent else {return nil}
        var center=lookup(.neck,0.18)
        if center==nil,let a=l,let b=r {center=(a+b)/2}
        if center==nil,(l != nil || r != nil),let head=nose,let previous=base.nose {
            center=base.center+(head-previous)
        }
        guard let neck=center,
              l != nil || r != nil || nose != nil || root != nil,
              simd_distance(neck,base.center)<max(0.18,base.width*1.25) else {return nil}
        let shift=neck-base.center
        return pose(base.left+shift,base.right+shift,true)
    }
}
