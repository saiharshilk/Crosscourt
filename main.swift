import Cocoa
import SceneKit
import simd

let app=NSApplication.shared
let windowTest=CommandLine.arguments.contains("--window-test")
if let i=CommandLine.arguments.firstIndex(of:"--link-test") {
    let link=RacketLink()
    link.patience=1.5
    link.ready={url,_ in print(url);fflush(stdout)}
    link.failed={reason in print(reason);exit(1)}
    link.receive={p in print("Accepted",p.seq);fflush(stdout)}
    link.start(test:URL(fileURLWithPath:CommandLine.arguments[i+1]))
    RunLoop.current.run(until:Date(timeIntervalSinceNow:12))
    link.stop();exit(0)
}
let game=Match(Motion(assets.appendingPathComponent("motions.json")))
if CommandLine.arguments.contains("--racket-test") {checkRacket(game);checkSwings(game);exit(0)}
let venue=Venue()
let hud=HUD(game)
if CommandLine.arguments.contains("--metal-test") {renderBenchmark(game,venue);exit(0)}

func capture(_ folder:String) {
    let r=SCNRenderer(device:nil,options:nil)
    r.scene=venue.scene;r.pointOfView=venue.camera
    func snap(_ name:String,_ display:Bool=true,_ w:Int=1920,_ h:Int=1080) {
        let stream=name=="StrokeVideo" || name=="RallyVideo"
        venue.draw(game,name=="RallyVideo" ? 1/60:stream && CommandLine.arguments.contains("--serve-review") ? 1/180:stream ? 1/60:name.hasPrefix("play") ? 1/60:1,hud.racket)
        if CommandLine.arguments.contains("--feet-review") {
            venue.camera.simdPosition=V(0,2.46,19.1)
            venue.camera.eulerAngles=SCNVector3(-0.215,0,0)
            venue.camera.camera!.fieldOfView=37
        }
        if name.hasPrefix("Stroke") {
            let target=game.players[0].pos+V(0,1.22,0)
            venue.camera.simdPosition=target+V(2.8,0.39,4.3)
            venue.camera.eulerAngles=SCNVector3(-0.076,atan2(2.8,4.3),0)
            venue.camera.camera!.fieldOfView=34
        }
        if name.hasPrefix("Player") {
            let opponent=name=="PlayerVale"
            let a=venue.athletes[opponent ? 1:0]
            let angle:Float=opponent ? -0.52:name=="PlayerRowan" ? .pi-0.52:name.hasSuffix("Front") ? .pi:name.hasSuffix("Side") ? 1.45:0
            let target=a.root.simdPosition+up*0.9
            venue.camera.simdPosition=target+V(4.2*sin(angle),0.36,4.2*cos(angle))
            venue.camera.eulerAngles=SCNVector3(-0.0855,angle,0)
            venue.camera.camera!.fieldOfView=27
        }
        let size=CGSize(width:w,height:h)
        let frame=r.snapshot(atTime:CFAbsoluteTimeGetCurrent(),with:size,antialiasingMode:.multisampling4X)
        let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:h,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:bitmap)
        frame.draw(in:CGRect(origin:.zero,size:size))
        if display {
            let t=NSGraphicsContext.current!.cgContext;t.translateBy(x:0,y:size.height);t.scaleBy(x:1,y:-1)
            let ctx=NSGraphicsContext(cgContext:NSGraphicsContext.current!.cgContext,flipped:true)
            NSGraphicsContext.current=ctx
            hud.paint(size)
        }
        NSGraphicsContext.restoreGraphicsState()
        let png=bitmap.representation(using:.png,properties:[:])!
        if stream {FileHandle.standardOutput.write(png)}
        else {try! png.write(to:URL(fileURLWithPath:folder+"/"+name+".png"))}
    }
    // Pipe original game renders to a video encoder without storing frames.
    if CommandLine.arguments.contains("--feet-review") {
        game.reset(.practice)
        game.weather=1
        game.state = .result
        let origin=V(0,0,12.2)
        for side:Float in [1,-1] {
            var a=Athlete(pos:origin)
            let strike=origin+V(2.6*side,0,0)
            let clip=side>0 ? 2:3
            let hit=strike+game.m.sample(clip,0).sweet
            game.players[0]=a
            venue.draw(game,1)
            for frame in 0..<165 {
                autoreleasepool {
                    let t=Float(frame)/60
                    let swing=t-1.14
                    a.split=t-0.26
                    for _ in 0..<4 {a.move(t<0.33 || t>1.34 ? origin:strike,5.3)}
                    a.clip=clip;a.time=swing
                    a.weight=ease((swing+0.57)/0.30)*ease((0.76-swing)/0.37)
                    game.players[0]=a
                    game.clock+=1/60
                    game.ball=hit+V(-side*abs(swing)*2,1.5*swing-4.9*swing*swing,-abs(swing)*16)
                    snap("RallyVideo",false,1280,720)
                }
            }
        }
        return
    }
    if CommandLine.arguments.contains("--net-video") {
        game.racketMode=true;game.close=true
        for x:Float in [-3.25,1.45,-1.45] {
            if x == -3.25 {game.reset(.practice)} else {game.press(23)}
            game.feedX=x;game.feedZ=9.6
            venue.draw(game,1);game.start()
            for _ in 0..<(x == -3.25 ? 134:88) {
                autoreleasepool {
                    if game.wantsInput && game.remaining<0.24 && game.release==nil {
                        game.swing(.drive,.zero,0,x>0,0)
                    }
                    for _ in 0..<4 {game.step()}
                    snap("RallyVideo",false,960,540)
                }
            }
        }
        return
    }
    if CommandLine.arguments.contains("--rally-video") {
        game.racketMode=true;game.close=true
        for x:Float in [-3.25,3.25] {
            game.reset(.practice);game.feedX=x;game.feedZ=8.9
            venue.draw(game,1);game.start()
            for _ in 0..<132 {
                autoreleasepool {
                    if game.wantsInput && game.remaining<0.15 && game.release==nil {
                        game.swing(.top,.zero,0,x>0,0)
                    }
                    for _ in 0..<4 {game.step()}
                    snap("RallyVideo",false,960,540)
                }
            }
        }
        return
    }
    if CommandLine.arguments.contains("--screenshots") {
        game.weather=1
        game.clock=6
        snap("court")
        snap("PlayerRowan",false,720,980)
        snap("PlayerVale",false,720,980)
        game.paused=true;snap("sessions");game.paused=false
        game.weather=3;game.close=true
        game.reset(.practice);game.oneHand=true;game.drill=1
        game.feedX = -1.04;game.feedZ=8.9
        game.start();game.press(38);game.lift(38)
        while game.state == .live && game.remaining>0.015 {game.step()}
        snap("rain")
        game.weather=1
        let origin=V(0,0,12.4)
        for (name,t) in [("load",Float(-0.19)),("impact",0),("finish",0.24)] {
            game.players[0]=Athlete(pos:origin,clip:4,time:t,weight:1)
            game.ball=origin+game.m.sample(4,0).sweet+V(0,t*2,-abs(t)*18)
            snap("Stroke-"+name,false,960,800)
        }
        return
    }
    if CommandLine.arguments.contains("--approach-review") {
        game.reset(.practice)
        game.weather=1
        game.state = .result
        for (clip,action) in [(7,NetAction.volley),(5,.volley),(5,.slice),(2,.slice),(6,.smash)] {
            let origin=V(0,0,6.5)
            let impact=origin+game.m.sample(clip,0).sweet
            let heading=simd_normalize(V(clip==5 ? -1:1,0,clip==6 ? 1:-1))
            var a=Athlete(netAction:action,pos:origin-heading*1.8,clip:clip)
            for frame in -42...42 {
                autoreleasepool {
                    let t=Float(frame)/60
                    for _ in 0..<4 {a.move(origin,4.6)}
                    a.time=t
                    a.weight=ease((t+0.56)/0.23)*ease((0.70-t)/0.32)
                    a.open=action == .slice ? 0.28:0
                    game.players[0]=a
                    game.clock+=1/60
                    let vertical:Float=clip==6 ? -4.6:t<0 ? -1.1:2.4
                    game.ball=impact+V(-abs(t)*0.6,t*vertical-4.9*t*t,-abs(t)*14)
                    snap("StrokeVideo",false,960,800)
                }
            }
        }
        return
    }
    let racketVideo=CommandLine.arguments.contains("--racket-video")
    let serveReview=CommandLine.arguments.contains("--serve-review")
    if serveReview || racketVideo || CommandLine.arguments.contains("--arms-video") {
        game.reset(.practice)
        let origin=V(0,0,12.4)
        for clip in (serveReview ? [6,4]:racketVideo ? [2,3,7,5]:[2,3,4,6]) {
            let impact=game.m.sample(clip,0).sweet
            game.state = .result;game.timer=3
            game.players[0]=Athlete(pos:origin,clip:clip,time:-1,weight:1)
            let rate=serveReview ? 180:60
            for frame in -rate...rate {
                autoreleasepool {
                    let t=Float(frame)/Float(rate)
                    if serveReview {game.players[0].time=t}
                    game.ball=origin+impact+V(-impact.x*abs(t)*1.5,(t<0 ? 2:clip==6 ? -2:4)*t-4.9*t*t,-abs(t)*18)
                    if clip==6 && t<0 {
                        let u=limit((t+0.95)/0.95)
                        game.ball=origin+mix(game.m.sample(6,min(t,-0.95))[.LHand],impact,u)+V(0,4.43*u*(1-u),0)
                    }
                    snap("StrokeVideo",false,960,800)
                    let ticks=(frame+rate)*240/rate
                    for _ in ticks..<((frame+rate+1)*240/rate) {game.step()}
                }
            }
        }
        return
    }
    if CommandLine.arguments.contains("--stroke-video") {
        game.reset(.practice)
        for clip in [2,3,6] {
            let impact=game.m.sample(clip,0).sweet
            for frame in -54...42 {
                autoreleasepool {
                    let t=Float(frame)/60
                    game.clock+=1/60
                    game.players[0]=Athlete(pos:V(0,0,12.4),clip:clip,time:t,weight:1)
                    let origin=game.players[0].pos
                    if clip==6 && t<0 {
                        let u=limit((t+0.95)/0.95)
                        game.ball=origin+mix(game.m.sample(6,-0.95)[.LHand],impact,u)+V(0,4.43*u*(1-u),0)
                    } else {
                        game.ball=origin+impact+V(-impact.x*abs(t)*2,(t<0 ? 2:clip==6 ? -2:4)*t-4.9*t*t,-abs(t)*18)
                    }
                    snap("StrokeVideo",false,832,720)
                }
            }
        }
        return
    }
    if CommandLine.arguments.contains("--posture") {
        game.reset(.practice)
        let origin=V(0,0,12)
        for (n,item) in [(0,Float(0)),(1,0),(2,-0.32),(2,0),(3,0),(6,0),(7,0)].enumerated() {
            let (clip,t)=item
            game.players[0]=Athlete(pos:origin,clip:clip,time:t,weight:clip==0 ? 0:1)
            game.ball=origin+V(0,1,-9)
            for view in ["Side","Back"] {snap("Player\(n)"+view,false,540,740)}
        }
        return
    }
    if CommandLine.arguments.contains("--players") {
        for view in ["Front","Back"] {snap("Player"+view,false,720,980)}
        game.reset(.practice)
        for clip in [2,3,6] {
            for (i,t) in [Float(-0.38),0,0.28].enumerated() {
                game.players[0]=Athlete(pos:V(0,0,12.4),clip:clip,time:t,weight:1)
                let contact=game.m.sample(clip,0).sweet
                game.ball=game.players[0].pos+contact+V(0,0,-abs(t)*16)
                snap("Stroke-\(clip)-\(i)",false,480,480)
            }
        }
        return
    }
    if CommandLine.arguments.contains("--mirror-demo") {
        let r=Racket(game);hud.racket=r;r.pause();r.paired=true
        for i in 0..<189 {
            autoreleasepool {
                let t=Double(i)/30,now=10+t
                r.simulationClock=now;r.poseAt=now
                var yaw:Float=0, pitch:Float=0, rate:Float=0
                for k in 0...2 {
                    let f=Float(t)-1.35-Float(k)*1.32
                    if f>0 && f<0.8 {
                        let angle=Float.pi*f/0.8
                        let v=sin(angle)*sin(angle)
                        rate=95*sin(2*angle)
                        if k==2 {pitch=v*0.57}
                        else {yaw=v*(k==0 ? 0.48:-0.62)}
                    }
                }
                let x:Float=0.76+yaw*0.32, y:Float=0.64-0.55*pitch-yaw*0.1
                r.pose=CourtPose(left:.init(0.34,0.45),right:.init(0.66,0.45),lw:.init(0.24,0.83),rw:.init(x,y),le:.init(0.28,0.66),re:.init(0.72+yaw*0.1,0.62-pitch*0.18),hips:.init(0.5,0.88),nose:.init(0.5,0.22))
                let acc:[Float]=[-9.8*sin(yaw),9.8*cos(yaw)*cos(pitch),9.8*sin(pitch)]
                let gyro:[Float]=[yaw>0 ? rate:yaw<0 ? -rate:0,pitch>0 ? rate:0,0]
                let angles:[Float]=[yaw*64,pitch*145,-90]
                r.input(Packet(id:"demo",seq:i,time:t*1000,rate:gyro,gravity:acc,acceleration:[0,0,0],tap:0,angles:angles),now)
                r.update(true)
                snap(String(format:"mirror%03d",i),true,1280,720)
            }
        }
        precondition(r.stage==4 && !r.playing)
        return
    }
    if CommandLine.arguments.contains("--controller-ui") {
        let r=Racket(game);hud.racket=r;r.pause()
        r.makeQR("https://127.0.0.1:12345/#DEMO-NOT-FOR-PAIRING")
        snap("Pairing",true,1280,720)
        r.paired=true;r.error="Phone disconnected · Open Safari"
        r.started=true
        snap("Disconnected",true,1280,720)
        r.started=false;r.stage=1;r.error=""
        r.pose=CourtPose(left:.init(0.34,0.45),right:.init(0.66,0.45),lw:nil,rw:.init(0.8,0.68),le:nil,re:.init(0.7,0.64),hips:nil,nose:.init(0.5,0.22))
        r.phoneAt=r.now;r.poseAt=r.now;r.armed=true;r.update(true)
        snap("Mirror",true,1280,720)
        r.phoneAt=r.now;r.poseAt=r.now;r.wrist=V(0.64,-0.5,0.23);r.level=78
        snap("Flick",true,1280,720)
        // Hand-entered normalized landmarks for the two reference poses.
        // No photo or camera data is read by this capture path.
        r.simulationClock=20;r.level=0;r.phoneAt=20;r.poseAt=20;r.stage=4;r.arm = .zero
        r.pose=CourtPose(left:.init(0.11,0.413),right:.init(0.401,0.41),lw:nil,rw:.init(0.732,0.753),le:nil,re:.init(0.57,0.57),hips:nil,nose:.init(0.25,0.21))
        r.screen.sample([0,0,-90],20,0.1,false,reset:true)
        r.update(true);snap("ForehandGrip",true,1440,900)
        r.simulationClock=21;r.phoneAt=21;r.poseAt=21
        r.pose=CourtPose(left:.init(0.38,0.46),right:.init(0.56,0.53),lw:nil,rw:.init(0.51,0.38),le:nil,re:.init(0.65,0.55),hips:nil,nose:.init(0.42,0.30))
        for _ in 0..<24 {r.screen.sample([-90,72,0],21,0.04,false,reset:false);r.update(true)}
        snap("ServeGrip",true,1440,900)
        for a:[Float] in [[0,0,-90],[0,90,-90],[27,12,-90],[0,5,-40]] {
            for _ in 0..<10 {r.screen.sample(a,21,0.05,false,reset:false)}
            venue.draw(game,1,r)
            let rot=venue.athletes[0].racket.simdOrientation
            precondition(abs(simd_dot(rot.act(front),r.screen.normal))>0.999)
            precondition(simd_dot(rot.act(up),r.screen.shaft)>0.999)
        }
        game.racketMode=true;game.close=true;game.reset(.match);r.tap()
        for _ in 0..<90 {game.step()}
        snap("PhoneServe",true,1440,900)
        print("3D string bed and shaft matched four simulated phone orientations")
        return
    }
    if CommandLine.arguments.contains("--stereo") {
        let audio=try! Soundstage(export:URL(fileURLWithPath:folder+"/stereo.wav"))
        audio.listen(game,0)
        for x:Float in [-6,6] {
            audio.play("power",at:V(x,1,11))
            for _ in 0..<60 {try! audio.writeFrame()}
        }
        audio.finish()
        return
    }
    if CommandLine.arguments.contains("--movie") {
        let audio=try! Soundstage(export:URL(fileURLWithPath:folder+"/audio.wav"))
        game.sound={ audio.play($0,at:game.ball) }
        var n=0
        func frame() {
            for _ in 0..<2 {
                autoreleasepool {
                    snap(String(format:"play%04d",n))
                    audio.listen(game,venue.air.state.z)
                    try! audio.writeFrame()
                    n+=1
                    if n==340 {game.weather=3}
                    for _ in 0..<4 {game.step()}
                }
            }
        }
        game.clock=6
        for _ in 0..<25 {frame()}
        game.press(49)
        for _ in 0..<56 {frame()}
        game.lift(49)
        var hit=0
        for _ in 0..<235 {
            if game.wantsInput,let c=game.plan {
                game.keys.remove(0);game.keys.remove(2)
                if abs(c.body.x-game.players[0].pos.x)>0.8 {
                    game.keys.insert(c.body.x>game.players[0].pos.x ? 2:0)
                }
                if game.queued==nil && game.remaining<0.8 {
                    let k=[38,40,49][hit%3]
                    game.press(k);game.lift(k);hit+=1
                }
            } else {game.keys.removeAll()}
            frame()
            if game.state == .result {break}
        }
        game.weather=4;game.reset(.practice);game.close=true;game.feedX=0.99;game.feedZ=8.45
        venue.draw(game,1)
        game.start();game.press(38);game.lift(38)
        for _ in 0..<60 {frame()}
        audio.finish()
        print("Rendered",n,"frames and",hit,"returns")
        return
    }
    game.clock=6
    if CommandLine.arguments.contains("--weather") {
        for (i,name) in ["Sun","Clouds","Rain","Mist"].enumerated() {
            game.weather=i+1
            snap(name)
        }
        return
    }
    snap("Serve")
    snap("Retina",true,2560,1440)
    for view in ["Front","Side","Back"] {snap("Player"+view,false,720,980)}
    venue.camera.eulerAngles=SCNVector3Zero
    game.paused=true;snap("Menu");game.paused=false
    game.press(49)
    for _ in 0..<434 {game.step()}
    snap("Timing")
    game.lift(49)
    for _ in 0..<92 {game.step()}
    snap("Rally")
    game.reset(.practice);game.feedX=0.99;game.feedZ=8.45;game.start();game.press(38);game.lift(38)
    while game.remaining>0.01 && game.state == .live {game.step()}
    game.close=true;snap("Forehand");game.close=false
    if CommandLine.arguments.contains("--poses") {
        game.reset(.practice);game.close=true
        for k in 1...8 {
            var a=Athlete(pos:V(0,0,12.5),clip:k,weight:1)
            let m=game.m
            for frame in stride(from:0,to:m.poses[k-1].count,by:k==6 ? 12:4) {
                autoreleasepool {
                    a.time=m.starts[k-1]+Float(frame)/Motion.rate(k)
                    game.players[0]=a
                    game.ball=V(0,1,-11)
                    snap("pose-\(k)-\(frame)",false,512,320)
                }
            }
        }
    }
}
if let i=CommandLine.arguments.firstIndex(of:"--capture") {
    capture(CommandLine.arguments[i+1]);exit(0)
}
class Window:NSWindow {
    override func sendEvent(_ e:NSEvent) {
        if e.type == .keyUp {game.lift(Int(e.keyCode));return}
        if e.type == .keyDown && e.modifierFlags.intersection([.command,.control,.option]).isEmpty {
            if !e.isARepeat {
                let code=Int(e.keyCode)
                if code==9 {
                    if let r=hud.racket {r.end();hud.racket=nil}
                    else {let r=Racket(game);hud.racket=r;r.begin()}
                    hud.needsDisplay=true
                } else if let r=hud.racket {r.key(code)}
                else {game.press(code)}
            }
            return
        }
        super.sendEvent(e)
    }
    override func resignKey() {
        super.resignKey()
        hud.racket?.focused=false;hud.racket?.pause()
        game.keys.removeAll()
        if game.state == .live || game.state == .toss {game.paused=true}
    }
}
if CommandLine.arguments.contains("--keys") {
    let window=Window(contentRect:NSRect(x:0,y:0,width:1024,height:640),styleMask:.borderless,backing:.buffered,defer:false)
    func event(_ k:UInt16,_ down:Bool) {
        let e=NSEvent.keyEvent(with:down ? .keyDown:.keyUp,location:.zero,modifierFlags:[],timestamp:0,windowNumber:window.windowNumber,context:nil,characters:"",charactersIgnoringModifiers:"",isARepeat:false,keyCode:k)!
        window.sendEvent(e)
    }
    func tap(_ k:UInt16){event(k,true);event(k,false)}
    tap(17);tap(12);tap(34)
    precondition(game.weather==1 && game.fast && game.showFPS)
    tap(53);precondition(game.paused)
    tap(19);precondition(game.mode == .practice && !game.paused)
    tap(11);tap(8);precondition(game.oneHand && game.close)
    tap(49);event(2,true);for _ in 0..<36 {game.step()};event(2,false)
    precondition(game.players[0].pos.x>0.1)
    tap(38);precondition(game.queued == .top && game.release != nil)
    tap(20);event(49,true);for _ in 0..<446 {game.step()};event(49,false)
    for _ in 0..<240 {game.step()}
    precondition(game.hits==1)
    print("Window events passed, including manual service")
    exit(0)
}
class Delegate:NSObject,NSApplicationDelegate,SCNSceneRendererDelegate {
    private var count=0, start:Double=0, testStart:Double=0
    private var previous:Double=0, frames=[Double]()
    private let v=SCNView(frame:.zero,options:nil)
    private var fast=false, testDone=false
    func renderer(_ renderer:SCNSceneRenderer,didRenderScene scene:SCNScene,atTime time:TimeInterval) {
        let now=CACurrentMediaTime()
        if start==0 {start=now;testStart=now;previous=now;return}
        if windowTest {
            if now-testStart>=2 {frames.append((now-previous)*1000)}
            previous=now
            if now-testStart>=12 && !testDone {
                testDone=true
                let times=frames.sorted()
                print("SCNView",times.count,"frames after 2s warmup,",Double(times.count)*1000/times.reduce(0,+),"fps,", times[times.count*95/100],"ms p95 frame interval")
                DispatchQueue.main.async {app.terminate(nil)}
            }
        }
        count+=1
        if now-start>=0.75 {
            let rate=Int((Double(count)/(now-start)).rounded())
            count=0;start=now
            DispatchQueue.main.async {hud.fps=rate}
        }
    }
    var window:Window!
    var display:CADisplayLink!
    var audio:Soundstage?
    var last:Double=0, accumulator:Double=0
    var idle=false
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool { true }
    func applicationDidFinishLaunching(_ notification:Notification) {
        let bar=NSMenu(), main=NSMenu()
        let item=NSMenuItem();bar.addItem(item);item.submenu=main
        main.addItem(withTitle:"Quit Crosscourt",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        app.mainMenu=bar
        let screen=NSScreen.main!.visibleFrame
        let w=min(1440,screen.width*0.94,(screen.height-56)*1.64)
        let bounds=windowTest ? NSRect(x:0,y:0,width:1280,height:720):NSRect(x:0,y:0,width:w,height:w/1.64)
        window=Window(contentRect:bounds,styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
        window.title="Crosscourt";window.collectionBehavior = .fullScreenPrimary
        window.contentMinSize=NSSize(width:840,height:520)
        let root=NSView(frame:bounds)
        root.wantsLayer=true
        v.frame=bounds;v.delegate=self
        v.scene=venue.scene;v.pointOfView=venue.camera
        v.antialiasingMode = .multisampling4X;v.preferredFramesPerSecond=60
        v.rendersContinuously=false;v.autoresizingMask=[.width,.height]
        hud.frame=bounds;hud.autoresizingMask=[.width,.height]
        root.addSubview(v);root.addSubview(hud)
        window.contentView=root
        do { audio=try Soundstage() }
        catch { NSLog("Audio unavailable, %@",error.localizedDescription) }
        game.sound={ [weak self] name in self?.audio?.play(name,at:game.ball) }
        venue.draw(game,1)
        window.center()
        if windowTest {
            game.mute=true;game.showFPS=true
            game.weather=CommandLine.arguments.contains("--rain") ? 3:1
            game.fast=CommandLine.arguments.contains("--fast")
            window.orderFront(nil)
            print("Backing pixels",v.convertToBacking(v.bounds).size,"fast",game.fast,"weather",game.weather,"audio graph",audio != nil)
            DispatchQueue.main.asyncAfter(deadline:.now()+20){app.terminate(nil)}
        } else {
            window.makeKeyAndOrderFront(nil)
            app.activate(ignoringOtherApps:true)
        }
        display=root.displayLink(target:self,selector:#selector(update))
        display.preferredFrameRateRange=CAFrameRateRange(minimum:30,maximum:60,preferred:60)
        display.add(to:.main,forMode:.common)
    }
    @objc func update(_ link:CADisplayLink) {
        if windowTest {
            if game.state == .ready {game.press(49);game.lift(49)}
            if game.wantsInput && game.queued==nil && game.remaining<0.7 {game.press(38);game.lift(38)}
        }
        if !windowTest && !window.isKeyWindow && idle {last=link.timestamp;return}
        idle = !window.isKeyWindow
        hud.racket?.update(!idle)
        let delta=min(0.067,max(0,link.timestamp-last))
        last=link.timestamp
        accumulator+=delta
        if fast != game.fast {
            fast=game.fast
            v.antialiasingMode=fast ? .multisampling2X:.multisampling4X
        }
        while accumulator>=Double(dt) {game.step();accumulator-=Double(dt)}

        SCNTransaction.begin();SCNTransaction.animationDuration=0;SCNTransaction.disableActions=true
        venue.draw(game,Float(delta),hud.racket,Float(accumulator)/dt)
        SCNTransaction.commit()
        audio?.listen(game,venue.air.state.z,!idle)
        hud.refresh()

    }
}
let delegate=Delegate()
app.setActivationPolicy(windowTest ? .accessory:.regular);app.delegate=delegate
app.run()
