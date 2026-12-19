import Cocoa
import SceneKit
import simd

let app=NSApplication.shared
let game=Match(Motion(assets.appendingPathComponent("motions.json")))
let venue=Venue()
let hud=HUD(game)

func capture(_ folder:String) {
    let r=SCNRenderer(device:nil,options:nil)
    r.scene=venue.scene;r.pointOfView=venue.camera
    func snap(_ name:String,_ display:Bool=true,_ w:Int=1920,_ h:Int=1080) {
        venue.draw(game,name.hasPrefix("play") ? 1/30:1)
        if name.hasPrefix("Player") {
            let a=venue.athletes[0]
            let angle:Float=name.hasSuffix("Front") ? .pi:name.hasSuffix("Side") ? 1.45:0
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
        try! bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:folder+"/"+name+".png"))
    }
    if CommandLine.arguments.contains("--movie") {
        var n=0
        func frame() {
            autoreleasepool {
                snap(String(format:"play%04d",n),true,1152,720)
                n+=1
                for _ in 0..<8 {game.step()}
            }
        }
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
        game.reset(.practice);game.close=true;game.feedX=0.99;game.feedZ=8.45
        venue.draw(game,1)
        game.start();game.press(38);game.lift(38)
        for _ in 0..<60 {frame()}
        print("Rendered",n,"frames and",hit,"returns")
        return
    }
    game.clock=6
    snap("Serve")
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
            for frame in stride(from:0,to:m.poses[k-1].count,by:4) {
                autoreleasepool {
                    a.time=m.starts[k-1]+Float(frame)/60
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
            if !e.isARepeat {game.press(Int(e.keyCode))}
            return
        }
        super.sendEvent(e)
    }
    override func resignKey() {
        super.resignKey()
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
class Delegate:NSObject,NSApplicationDelegate {
    var window:Window!
    var display:CADisplayLink!
    var audio=[String:NSSound]()
    var last:Double=0, accumulator:Double=0
    var frames=0,elapsed:Double=0
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool { true }
    func applicationDidFinishLaunching(_ notification:Notification) {
        let bar=NSMenu(), main=NSMenu()
        let item=NSMenuItem();bar.addItem(item);item.submenu=main
        main.addItem(withTitle:"Quit Crosscourt",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        app.mainMenu=bar
        let screen=NSScreen.main!.visibleFrame
        let w=min(1440,screen.width*0.94,(screen.height-56)*1.64)
        let bounds=NSRect(x:0,y:0,width:w,height:w/1.64)
        window=Window(contentRect:bounds,styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
        window.title="Crosscourt";window.collectionBehavior = .fullScreenPrimary
        window.contentMinSize=NSSize(width:840,height:520)
        let root=NSView(frame:bounds)
        root.wantsLayer=true
        let v=SCNView(frame:bounds,options:nil)
        v.scene=venue.scene;v.pointOfView=venue.camera
        v.antialiasingMode = .multisampling4X;v.preferredFramesPerSecond=60
        v.rendersContinuously=true;v.autoresizingMask=[.width,.height]
        hud.frame=bounds;hud.autoresizingMask=[.width,.height]
        root.addSubview(v);root.addSubview(hud)
        window.contentView=root
        for name in ["bounce","hit","power","step","point","cord"] {
            let s=NSSound(contentsOf:assets.appendingPathComponent(name+".wav"),byReference:false)
            s?.volume=0.44;audio[name]=s
        }
        game.sound={ [weak self] name in
            guard let sound=self?.audio[name] else {return}
            sound.stop();sound.play()
        }
        venue.draw(game,1)
        window.center();window.makeKeyAndOrderFront(nil)
        app.activate(ignoringOtherApps:true)
        display=root.displayLink(target:self,selector:#selector(update))
        display.preferredFrameRateRange=CAFrameRateRange(minimum:30,maximum:60,preferred:60)
        display.add(to:.main,forMode:.common)
    }
    @objc func update(_ link:CADisplayLink) {
        let delta=min(0.067,max(0,link.timestamp-last))
        last=link.timestamp
        accumulator+=delta
        let prev=Int(game.players[0].phase*2)
        while accumulator>=Double(dt) {game.step();accumulator-=Double(dt)}
        if game.players[0].stride>0.45 && prev != Int(game.players[0].phase*2) {game.sfx("step")}
        SCNTransaction.begin();SCNTransaction.animationDuration=0;SCNTransaction.disableActions=true
        venue.draw(game,Float(delta))
        SCNTransaction.commit()
        hud.needsDisplay=true
        if CommandLine.arguments.contains("--bench") {
            frames+=1;elapsed+=delta
            if elapsed>6 {print("Display callbacks",frames,elapsed,window.backingScaleFactor,window.contentView!.bounds);app.terminate(nil)}
        }
    }
}
let delegate=Delegate()
app.setActivationPolicy(.regular);app.delegate=delegate
app.run()
