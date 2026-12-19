import Foundation
import SceneKit
import Metal

// Fixed-resolution GPU playback path without window compositor or HUD.
func renderBenchmark(_ g:Match,_ v:Venue) {
    let device=MTLCreateSystemDefaultDevice()!
    let render=SCNRenderer(device:device,options:nil)
    render.scene=v.scene;render.pointOfView=v.camera
    let q=device.makeCommandQueue()!
    let size=CGRect(x:0,y:0,width:2560,height:1440)
    func attachment(_ fmt:MTLPixelFormat,_ multi:Bool=true)->MTLTexture {
        let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:fmt,width:2560,height:1440,mipmapped:false)
        if multi {d.textureType = .type2DMultisample;d.sampleCount=4}
        d.storageMode = .private;d.usage=[.renderTarget,.shaderRead]
        return device.makeTexture(descriptor:d)!
    }
    let pass=MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture=attachment(.bgra8Unorm_srgb)
    pass.colorAttachments[0].resolveTexture=attachment(.bgra8Unorm_srgb,false)
    pass.colorAttachments[0].storeAction = .multisampleResolve
    pass.colorAttachments[0].loadAction = .clear
    pass.depthAttachment.texture=attachment(.depth32Float)
    pass.depthAttachment.loadAction = .clear
    var times=[Double](),last=0.0
    var commands=[MTLCommandBuffer]()
    g.press(49)
    for i in 0..<270 {
        autoreleasepool {
            if i==30 {last=CACurrentMediaTime()}
            if i==112 {g.lift(49)}
            if g.wantsInput && g.state == .live && g.queued==nil {g.press(38);g.lift(38)}
            for _ in 0..<4 {g.step()}
            SCNTransaction.begin();SCNTransaction.disableActions=true
            v.draw(g,1/60);SCNTransaction.commit()
            let cmd=q.makeCommandBuffer()!
            render.render(atTime:Double(i)/60,viewport:size,commandBuffer:cmd,passDescriptor:pass)
            cmd.commit();commands.append(cmd)
            if commands.count>=3 {
                let done=commands.removeFirst()
                done.waitUntilCompleted()
                precondition(done.error==nil)
                if i>=30 {times.append((done.gpuEndTime-done.gpuStartTime)*1000)}
            }
        }
    }
    commands.last?.waitUntilCompleted()
    let elapsed=CACurrentMediaTime()-last
    times.sort()
    print(device.name,"2560x1440 4x MSAA",Double(times.count)/elapsed,"frames/s",times[times.count/2],"ms median GPU",times[times.count*95/100],"ms p95 GPU")
}
