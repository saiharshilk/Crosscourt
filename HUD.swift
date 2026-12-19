import Cocoa
final class HUD:NSView {
    let g:Match
    let ink=0x09192c, surface=0x122940, muted=0xb6c9d9, white=0xffffff, accent=0xc7fb56, mint=0x71edd9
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
    func board() {
        let x:CGFloat=28,y:CGFloat=26
        rect(x,y,228,94,ink,8,0.98)
        if g.mode == .match {
            text(g.score.tie ? "TIEBREAK":"EXHIBITION",x+15,y+15,11,mint,.bold)
            text("G",x+158,y+15,11,muted,.bold,0.5)
            text("PTS",x+202,y+15,11,muted,.bold,0.5)
            rect(x,y+29,228,1,0x294055)
            rect(x+181,y+30,46,63,surface,6)
            for i in 0...1 {
                let cy=y+46+CGFloat(i)*31
                if g.serving==i {rect(x+15,cy-4,8,8,accent,4)}
                text(i==0 ? "You":"Vale",x+33,cy,17)
                text(String(g.score.games[i]),x+158,cy,17,muted,.medium,0.5)
                text(g.score.display(i),x+202,cy,19,i==0 ? accent:white,.bold,0.5)
            }
        } else {
            text(g.mode.rawValue.uppercased(),x+15,y+17,12,mint,.bold)
            text(g.mode == .practice ? g.pattern:(g.box>0 ? "Deuce court":"Ad court"),x+15,y+45,19)
            text("\(g.hits) / \(g.attempts) in",x+15,y+75,14,accent)
            text(g.lock ? "Fixed":"Random",x+211,y+75,13,muted,.medium,1)
        }
        if g.state == .live || g.state == .result {
            rect(x,y+100,228,30,ink,6,0.94)
            text("\(g.speed) km/h",x+14,y+115,13)
            text("Rally   \(g.rally)",x+214,y+115,13,muted,.medium,1)
        }
        rect(w-190,y,162,42,ink,8,0.94)
        logo(w-176,y+21)
        if g.mute {text("Muted",w-30,y+61,13,white,.bold,1)}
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
        rect(x-160,y-32,320,64,ink,10)
        let progress=limit(1-g.remaining/1.08)
        let l=CGFloat(progress)*284
        let strict=g.mode.strict
        let q=g.queued==nil ? "Prepare" : g.release != nil ? (g.power==0 && !strict ? "Control":g.label()) : "Release in green"
        text(q,x-142,y-12,14,white,.semibold)
        text(g.state == .toss ? "Serve":g.queued?.rawValue ?? "Swing",x+142,y-12,13,mint,.bold,1)
        rect(x-142,y+7,284,9,0x38516a,4)
        rect(x-142,y+7,l,9,0x91b0cb,4)
        let width:CGFloat=strict ? 50:63
        rect(x+105-width/2,y+6,width,11,accent,3)
        rect(x-144+l,y+2,4,19,white,2)
    }
    func menu() {
        rect(0,0,w,h,0x030d19,0,0.60)
        let x=w/2-329,y=h/2-232
        rect(x,y,658,464,ink,16)
        logo(x+28,y+34)
        text("Esc   Resume",x+626,y+34,14,accent,.bold,1)
        rect(x+28,y+63,602,1,0x294055)
        text("Start a session",x+28,y+93,22)
        for (i,m) in Mode.allCases.enumerated() {
            let top=y+119+CGFloat(i)*61
            rect(x+28,top,262,52,g.mode==m ? 0x214660:surface,8)
            key(String(i+1),x+42,top+26,27,g.mode==m)
            text(m.rawValue,x+82,top+26,16)
        }
        text("Keyboard",x+323,y+93,22)
        let pairs=[("C",g.close ? "Close camera":"High camera"),("B",g.oneHand ? "One-handed backhand":"Two-handed backhand"),("D","Opponent   ·   "+["Easy","Club","Pro","Expert"][g.difficulty]),("M",g.mute ? "Sound off":"Sound on"),("R","Restart session"),("F",g.lock ? "Fixed placement":"Random placement"),("N","Next drill pattern")]
        for (i,pair) in pairs.enumerated() {
            let cy=y+137+CGFloat(i)*34
            key(pair.0,x+323,cy);text(pair.1,x+366,cy,15)
        }
        rect(x+28,y+378,602,1,0x294055)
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
        board()
        if g.state == .ready {
            guide()
            let serve=g.serving==0
            let prompt=g.mode == .practice ? "Start feeds":serve ? (g.second ? "Second serve":g.mode.strict ? "Hold to toss":"Serve"):"Ready to return"
            let x=w/2, y=h-108
            rect(x-137,y-24,274,48,ink,10)
            key("SPACE",x-119,y,64,true)
            text(prompt,x+36,y,17,white,.bold,0.5)
        } else if g.state == .result || g.state == .over {
            rect(w/2-155,h/2-43,310,86,ink,12)
            text(g.result,w/2,h/2-13,26,white,.bold,0.5)
            text(g.detail.isEmpty ? g.mode.rawValue:g.detail,w/2,h/2+18,15,accent,.semibold,0.5)
        } else if g.wantsInput {meter()}
        else if g.clock-g.stamp<1.75 && !g.feedback.isEmpty {
            rect(w/2-158,h-76,316,40,ink,8)
            text((g.last.isEmpty ? "Serve":g.last)+"   ·   "+g.feedback,w/2,h-56,14,accent,.semibold,0.5)
        }
        if g.paused {menu()}
    }
}
