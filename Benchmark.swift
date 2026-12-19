import Foundation
import SceneKit
import Metal

// Fixed-resolution GPU playback path without window compositor or HUD.
func renderBenchmark(_ g:Match,_ v:Venue) {
    g.fast=CommandLine.arguments.contains("--fast")
    g.weather=CommandLine.arguments.contains("--rain") ? 3:1
    v.draw(g,1)
    let samples=g.fast ? 2:4
    let device=MTLCreateSystemDefaultDevice()!
    let render=SCNRenderer(device:device,options:nil)
    render.scene=v.scene;render.pointOfView=v.camera
    let q=device.makeCommandQueue()!
    let size=CGRect(x:0,y:0,width:2560,height:1440)
    func attachment(_ fmt:MTLPixelFormat,_ multi:Bool=true)->MTLTexture {
        let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:fmt,width:2560,height:1440,mipmapped:false)
        if multi {d.textureType = .type2DMultisample;d.sampleCount=samples}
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
    var times=[Double](),cost=[Double]()
    g.press(49)
    for i in 0..<270 {
        autoreleasepool {
            let start=CACurrentMediaTime()
            if i==112 {g.lift(49)}
            if g.wantsInput && g.state == .live && g.queued==nil {g.press(38);g.lift(38)}
            for _ in 0..<4 {g.step()}
            SCNTransaction.begin();SCNTransaction.disableActions=true
            v.draw(g,1/60);SCNTransaction.commit()
            let cmd=q.makeCommandBuffer()!
            render.render(atTime:Double(i)/60,viewport:size,commandBuffer:cmd,passDescriptor:pass)
            // Keep one frame in flight so GPU duration excludes the queue
            // for earlier frames. Simulate a 60 Hz refresh interval.
            cmd.commit()
            cmd.waitUntilCompleted()
            precondition(cmd.error==nil)
            let elapsed=CACurrentMediaTime()-start
            if i>=30 {
                times.append((cmd.gpuEndTime-cmd.gpuStartTime)*1000)
                cost.append(elapsed*1000)
            }
            if elapsed<1/60 {Thread.sleep(forTimeInterval:1/60-elapsed)}
        }
    }
    times.sort();cost.sort()
    print(device.name,"2560x1440",samples,"samples",g.weather==3 ? "rain":"sun",
          times[times.count/2],"ms median GPU",times[times.count*95/100],"ms p95 GPU",
          cost[cost.count*95/100],"ms p95 submit + wait")
}
