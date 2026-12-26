import Cocoa
final class HUD:NSView {
    let g:Match
    var racket:Racket?
    var fps=0
    private var lastStatus:Int?
    // Keep the Retina overlay cached between score, cue and menu changes.
    // During a swing only the timing strip needs to be repainted each tick.
    func refresh() {
        if racket != nil {needsDisplay=true;return}
        var status=Hasher()
        status.combine(g.mode);status.combine(g.state);status.combine(g.paused)
        status.combine(g.difficulty);status.combine(g.oneHand);status.combine(g.close)
        status.combine(g.weather);status.combine(g.fast);status.combine(g.mute)
        status.combine(g.showFPS ? fps : -1);status.combine(CACurrentMediaTime()<until)
        status.combine(g.score.games);status.combine(g.score.point);status.combine(g.serving)
        status.combine(g.hits);status.combine(g.attempts);status.combine(g.drill)
        status.combine(g.lock);status.combine(g.box);status.combine(g.second)
        status.combine(g.clock<5);status.combine(g.wantsInput)
        status.combine(g.result);status.combine(g.detail);status.combine(g.last)
        status.combine(g.feedback);status.combine(g.clock-g.stamp<1.75)
        let key=status.finalize()
        if key != lastStatus {
            lastStatus=key
            needsDisplay=true
        } else if g.wantsInput && !g.paused {
            setNeedsDisplay(NSRect(x:bounds.midX-205,y:bounds.height-130,width:410,height:130))
        }
    }
    var sky:String {["Automatic","Sun","Clouds","Rain","Mist"][g.weather]}
    var quality:String {g.fast ? "Performance":"Fidelity"}
    var previous="Automatic · Fidelity", until:Double=0
    let ink=0x0d2922, surface=0x1d4033, muted=0xb6c9d9, white=0xffffff, accent=0xe6f389, mint=0xbce2cd
    var w:CGFloat=0,h:CGFloat=0
    override var isFlipped:Bool {true}
    init(_ game:Match) {
        g=game;super.init(frame:.zero)
        wantsLayer=true
        setAccessibilityElement(true);setAccessibilityRole(.group)
        setAccessibilityLabel("Crosscourt. Escape opens the keyboard guide.")
    }
    required init?(coder:NSCoder){fatalError()}
    func rect(_ x:CGFloat,_ y:CGFloat,_ width:CGFloat,_ height:CGFloat,_ c:Int,_ r:CGFloat=0,_ opacity:CGFloat=1) {
        color(c,opacity).setFill()
        NSBezierPath(roundedRect:NSRect(x:x,y:y,width:width,height:height),xRadius:r,yRadius:r).fill()
    }
    func text(_ s:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat=14,_ c:Int=0xffffff,_ weight:NSFont.Weight = .semibold,_ align:CGFloat=0,_ italic:Bool=false) {
        let font=italic ? NSFont(name:"Arial-BoldItalicMT",size:size)!:NSFont.monospacedDigitSystemFont(ofSize:size,weight:weight)
        let a:[NSAttributedString.Key:Any]=[.font:font,.foregroundColor:color(c)]
        let dim=s.size(withAttributes:a)
        s.draw(at:NSPoint(x:x-align*dim.width,y:y-dim.height*0.5),withAttributes:a)
    }
    func logo(_ x:CGFloat,_ y:CGFloat) {
        for i in 0...2 {
            let t=x+CGFloat(i)*7
            let b=NSBezierPath()
            b.move(to:NSPoint(x:t,y:y+8));b.line(to:NSPoint(x:t+5,y:y+8));b.line(to:NSPoint(x:t+12,y:y-8));b.line(to:NSPoint(x:t+7,y:y-8))
            b.close();color(accent).setFill();b.fill()
        }
        text("Crosscourt",x+34,y,20,white,.heavy,0,true)
    }
    // Broadcast score bug. Each row carries the player's kit colour.
    func board() {
        let x:CGFloat=24,y:CGFloat=22
        if g.mode == .match {
            let kit=[0x1f7a54,0x7a4fb5]
            rect(x,y,228,20,0x081a15,5,0.92)
            rect(x,y+10,228,12,0x081a15,0,0.92)
            text("HARBOUR CLUB",x+12,y+11,9.5,0xd7c48a,.bold)
            text("GAMES",x+153,y+11,8.5,muted,.semibold,0.5)
            text("PTS",x+204,y+11,8.5,muted,.semibold,0.5)
            for i in 0...1 {
                let top=y+22+CGFloat(i)*29,cy=top+14
                rect(x,top,228,28,i==0 ? 0x123328:0x0f2c23,0,0.96)
                rect(x,top,5,28,kit[i])
                text(i==0 ? "ROWAN":"VALE",x+17,cy,14,white,.bold)
                if g.serving==i {
                    rect(x+100,cy-4.5,9,9,0xdff14a,4.5);rect(x+102.5,cy-3,3,2.2,0xffffff,1,0.75)
                }
                rect(x+132,top,42,28,0x1c4335,0,0.96)
                text(String(g.score.games[i]),x+153,cy,15,white,.bold,0.5)
                rect(x+180,top,48,28,accent)
                text(g.score.display(i),x+204,cy,16,ink,.heavy,0.5)
            }
            rect(x,y+79,228,3,0xb99545,1.5)
        } else {
            rect(x,y,228,62,0x0f2c23,6,0.96)
            rect(x,y+59,228,3,0xb99545,1.5)
            rect(x,y,5,59,0x1f7a54,2)
            text(g.mode.rawValue,x+17,y+18,15,white,.bold)
            text(g.mode == .practice ? g.pattern:(g.box>0 ? "Deuce court":"Ad court"),x+17,y+42,12,mint)
            text("\(g.hits)/\(g.attempts)",x+214,y+18,15,accent,.bold,1)
            text(g.lock ? "Fixed":"Random",x+214,y+42,11,muted,.medium,1)
        }
        let label=sky+" · "+quality
        if label != previous {until=CACurrentMediaTime()+2.5;previous=label}
        if g.showFPS || CACurrentMediaTime()<until {
            rect(w-218,y,194,g.showFPS ? 56:32,ink,6,0.92)
            text(label,w-121,y+16,13,mint,.semibold,0.5)
            if g.showFPS {text(fps>0 ? "\(fps) fps":"Measuring…",w-121,y+39,15,accent,.bold,0.5)}
        }
        if g.mute {text("Muted",w-30,y+73,13,white,.bold,1)}
    }
    func key(_ s:String,_ x:CGFloat,_ y:CGFloat,_ width:CGFloat=27,_ bright:Bool=false) {
        rect(x,y-12,width,24,bright ? accent:0x29435e,5)
        text(s,x+width/2,y,12,bright ? ink:white,.bold,0.5)
    }
    func guide() {
        let y=h-38
        rect(w/2-413,y-22,826,44,ink,8,0.96)
        var x=w/2-398
        for (k,s,width,advance) in [("WASD","Move",54,111),("← ↑ ↓ →","Aim",67,114),("Space","Flat",51,97),("J","Spin",27,78),("K","Slice",27,80),("L","Lob",27,71),("H","Drop",27,78),("B",g.oneHand ? "1H":"2H",27,66),("Esc","Menu",37,90)] {
            key(k,x,y,CGFloat(width));text(s,x+CGFloat(width)+7,y,13);x+=CGFloat(advance)
        }
    }
    func meter() {
        let y=h-68, x=w/2
        rect(x-160,y-32,320,64,ink,10,0.94)
        rect(x-160,y-32,4,64,0xb99545,2)
        let progress=limit(1-g.remaining/1.08)
        let l=CGFloat(progress)*284
        let strict=g.mode.strict
        let q=g.queued==nil ? "Prepare" : g.release != nil ? (g.power==0 && !strict ? "Control":g.label()) : "Release in green"
        text(g.racketMode ? (g.release==nil ? "Swing in green":g.label()):q,x-142,y-12,14,white,.semibold)
        var cue=g.state == .toss ? "Serve":g.queued?.rawValue ?? "Swing"
        if (g.chasing || g.volleyWindow),g.release==nil,let c=g.plan {
            switch c.track {
            case 6:cue="Overhead"
            case 7:cue="Forehand volley"
            case 5:cue="Backhand volley"
            case 2:cue="Forehand"
            default:cue="Backhand"
            }
        }
        text(cue,x+142,y-12,13,mint,.bold,1)
        // The scale warms towards contact. The green zone keeps its true width.
        let width:CGFloat=g.volleyWindow ? 126:strict ? 50:63
        let zone=g.volleyWindow ? x+16:x+105-width/2
        rect(x-142,y+6,284,11,0x17352b,5.5)
        for i in 0..<24 {
            let left=x-140+CGFloat(i)*11.7
            if left+9.5<zone || left>zone+width {
                rect(left,y+8,9.5,7,left<x-142+l ? (left<zone-70 ? 0x6f8f86:0xe0b04c):0x2b5243,2)
            }
        }
        rect(zone-2,y+3,width+4,17,0x0d2922,5)
        rect(zone,y+5,width,13,accent,4)
        rect(zone+width*0.36,y+5,width*0.28,13,0x6fe08a,3)
        rect(x-145+l,y-1,6,25,0x0d2922,3,0.85)
        rect(x-144+l,y,4,23,white,2)
    }
    func menu() {
        rect(0,0,w,h,0x030d19,0,0.60)
        let x=w/2-450,y=h/2-232
        rect(x,y,900,464,ink,16)
        logo(x+28,y+34)
        text("Esc   Resume",x+872,y+34,14,accent,.bold,1)
        rect(x+28,y+63,844,1,0x39594b)
        text("Start a session",x+28,y+93,22)
        let sessions = Mode.allCases.map { $0.rawValue } + ["Volley practice"]
        for (i,label) in sessions.enumerated() {
            let top=y+115+CGFloat(i)*51
            let chosen = g.volleyDrill ? i == 4 : i == Mode.allCases.firstIndex(of:g.mode)
            rect(x+28,top,262,45,chosen ? 0x214660:surface,8)
            key(String(i+1),x+42,top+22,27,chosen)
            text(label,x+82,top+22,16)
        }
        text("Keyboard",x+323,y+93,22)
        let pairs=[("C",g.close ? "Close camera":"High camera"),("B",g.oneHand ? "One-handed backhand":"Two-handed backhand"),("D","Opponent   ·   "+["Easy","Club","Pro","Expert"][g.difficulty]),("M",g.mute ? "Sound off":"Sound on"),("R","Restart session"),("F",g.lock ? "Fixed placement":"Random placement"),("N","Next drill pattern")]
        for (i,pair) in pairs.enumerated() {
            let cy=y+137+CGFloat(i)*34
            key(pair.0,x+323,cy);text(pair.1,x+366,cy,15)
        }
        text("Presentation",x+605,y+93,22)
        let settings=[("T","Weather · "+sky),("Q",quality),("I",g.showFPS ? "Frame rate on":"Frame rate off")]
        for (i,pair) in settings.enumerated() {
            let cy=y+137+CGFloat(i)*34
            key(pair.0,x+605,cy);text(pair.1,x+648,cy,15)
        }
        text("Headphones recommended",x+605,y+264,14,mint)
        text("for spatial audio.",x+605,y+284,14,mint)
        text("V    "+(racket==nil ? "Pair iPhone":"Disconnect iPhone"),x+605,y+333,15,accent)
        rect(x+28,y+378,844,1,0x39594b)
        text("Tap a shot for control or hold and release in green for power.",x+28,y+403,15)
        text("Manual drills require a timed release. Number keys start a new session.",x+28,y+431,14,muted,.medium)
    }
    override func draw(_ dirtyRect:NSRect) {paint(bounds.size)}
    func paint(_ size:CGSize) {
        NSGraphicsContext.saveGraphicsState()
        defer {NSGraphicsContext.restoreGraphicsState()}
        let scale=min(size.width/1050,size.height/660,1.25)
        NSGraphicsContext.current!.cgContext.scaleBy(x:scale,y:scale)
        w=size.width/scale;h=size.height/scale
        if racket?.mirror != true {board()}
        if let r=racket {
            if !r.playing || (g.state != .result && g.state != .over) {motionPanel(r);return}
            motionPanel(r)
        }
        if g.state == .ready {
            if g.clock<5 {guide()}
            let serve=g.serving==0
            let prompt=g.mode == .practice ? "Start feeds":serve ? (g.second ? "Second serve":g.mode.strict ? "Hold to toss":"Serve"):"Ready to return"
            let x=w/2, y=g.clock<5 ? h-96:h-39
            rect(x-111,y-19,222,38,ink,7)
            key("SPACE",x-103,y,54,true)
            text(prompt,x+29,y,15,white,.bold,0.5)
        } else if g.state == .result || g.state == .over {
            rect(w/2-155,h/2-43,310,86,ink,12)
            text(g.result,w/2,h/2-13,26,white,.bold,0.5)
            text(g.detail.isEmpty ? g.mode.rawValue:g.detail,w/2,h/2+18,15,accent,.semibold,0.5)
        } else if g.wantsInput {meter()}
        else if g.clock-g.stamp<1.75 && !g.feedback.isEmpty {
            rect(w/2-158,h-76,316,40,ink,8)
            text((g.last.isEmpty ? "Serve":g.last)+"   ·   "+g.feedback,w/2,h-56,14,accent,.semibold,0.5)
        }
        if g.paused {menu();guide()}
    }
}
