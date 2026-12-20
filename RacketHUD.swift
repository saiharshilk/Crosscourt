import Cocoa

extension HUD {
    func motionPanel(_ r:Racket) {
        if !r.paired {
            rect(0,0,w,h,0x081914,0,0.66)
            let x=w/2-364,y=h/2-191
            rect(x,y,728,382,ink,16)
            logo(x+28,y+34)
            text("V   Back to keyboard",x+700,y+34,14,mint,.medium,1)
            text("Pair your iPhone",x+28,y+92,28)
            text("1    Use the same private Wi-Fi as your Mac.",x+28,y+139,15)
            text("2    First time? Press F to reveal Crosscourt.cer.",x+28,y+176,15)
            text("AirDrop it to your iPhone and verify its name.",x+57,y+202,14,mint)
            text("Press G for the trust and removal guide.",x+57,y+225,14,mint)
            text("3    Scan in Safari and tap Enable motion.",x+28,y+263,15)
            text("Use a wrist strap and compact swings.",x+28,y+317,15,accent)
            text("Camera processing stays on this Mac.",x+28,y+342,14,mint)
            if let qr=r.qr {
                rect(x+469,y+83,228,228,white,8)
                NSGraphicsContext.current?.imageInterpolation = .none
                qr.draw(in:NSRect(x:x+483,y:y+97,width:200,height:200),from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
                text(r.identity.isEmpty ? "Private session":r.identity,x+583,y+337,13,mint,.medium,0.5)
            } else {text("Starting…",x+576,y+189,15,mint,.medium,0.5)}
            if !r.error.isEmpty {text(r.error,w/2,y+405,16,accent,.semibold,0.5)}
            return
        }
        let x=w-202,y:CGFloat=g.showFPS || CACurrentMediaTime()<until || g.mute ? 111:22
        rect(x,y,178,155,ink,9)
        let frame=NSRect(x:x+5,y:y+5,width:168,height:126)
        if let image=r.preview {
            NSImage(cgImage:image,size:frame.size).draw(in:frame,from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
        }
        if r.preview==nil && r.pose==nil {text("Waiting for camera",x+89,y+69,13,mint,.regular,0.5)}
        if let p=r.pose {
            func point(_ a:CourtPose.Point)->NSPoint {NSPoint(x:frame.minX+CGFloat(a.x)*frame.width,y:frame.minY+CGFloat(a.y)*frame.height)}
            let lines=NSBezierPath();lines.lineWidth=2.2
            for (a,b) in [(p.left,p.right as CourtPose.Point?),(p.left,p.le),(p.right,p.re),(p.center,p.hips),(p.center,p.nose),(p.le ?? p.left,p.lw),(p.re ?? p.right,p.rw)] {
                if let b=b {lines.move(to:point(a));lines.line(to:point(b))}
            }
            color(accent).setStroke();lines.stroke()
            for a in [p.left,p.right,p.le,p.re,p.lw,p.rw,p.nose,p.hips].compactMap({$0}) {
                let b=point(a);rect(b.x-3.5,b.y-3.5,7,7,accent,3.5)
            }
        }
        let turn=r.pose?.profile==true || r.now-r.poseAt>0.18
        rect(x+11,y+139,7,7,r.loss.isEmpty && !turn ? accent:0xffaf77,3.5)
        text(r.simulationClock != nil ? "Simulated motion":r.loss.isEmpty ? (g.chasing ? "Auto move · N":turn ? "Turn · Feet locked":r.footwork+" · N"):"Tracking paused",x+25,y+143,12,mint)
        if r.mirror,r.stage==4,r.loss.isEmpty,let shot=r.reading,r.now-r.readAt<1.35 {
            rect(x,y+161,178,32,ink,8)
            text(shot.rawValue,x+89,y+177,14,accent,.bold,0.5)
        }
        if r.mirror {mirrorGuide(r);return}
        if g.chasing && g.mode == .match {
            rect(x,y+161,178,30,ink,8)
            text(g.netRush ? "E   Return to baseline":"E   Approach net",x+89,y+176,13,accent,.semibold,0.5)
        }
        if r.menu {menu();return}
        if !r.playing {
            let setup=r.stage<4 && r.loss.isEmpty
            let a=w/2-231,b=h/2-83
            rect(a,b,462,166,ink,13)
            text(setup ? "CALIBRATION    \(r.stage+1) / 4":"PAUSED",a+231,b+26,13,accent,.bold,0.5)
            text(r.prompt,a+231,b+59,17,white,.semibold,0.5)
            text("L   "+(g.leftGrip ? "Left":"Right")+" hand     T   Toss · "+r.tossName+"     R   Recalibrate",a+231,b+99,13,mint,.medium,0.5)
            text("Esc   Menu        V   Disconnect        Space   Resume",a+231,b+134,13,mint,.medium,0.5)
        } else if g.state == .ready {
            let prompt=r.toss==1 ? "Raise your free hand":r.toss==2 ? "Starting automatically":g.serving==0 && g.mode != .practice ? "Tap phone to toss":"Tap phone to start"
            rect(w/2-135,h-79,270,46,ink,8)
            text(prompt,w/2,h-56,16,accent,.bold,0.5)
        } else if g.wantsInput && g.state == .toss {
            let cue=g.release != nil ? "Serve registered":g.remaining>0.95 ? "Get ready":"Swing through gently"
            rect(w/2-135,h-79,270,46,ink,8)
            text(cue,w/2,h-56,16,accent,.bold,0.5)
        } else if g.wantsInput {meter()}
        if r.playing && g.clock-g.reportTime<3.2 && !g.report.isEmpty {
            rect(w/2-285,22,570,40,ink,7)
            text(g.report,w/2,42,13,accent,.semibold,0.5)
        }
    }
}
