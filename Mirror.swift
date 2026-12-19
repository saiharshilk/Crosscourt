import Cocoa
import SceneKit
import simd

extension Racket {
    // Use the camera to locate the palm and phone rotation to articulate
    // the racket. Keep both feet in a fixed pose throughout the check.
    func mirrorPose()->Pose {
        var p=g.m.sample(1,-0.45)
        let shoulder=p[.RShoulder]
        let palm=arm == .zero ? V(0.42,1.13,-0.48):arm
        var target=hasScreen ? palm:palm+V(wrist.x*0.24+wrist.z*0.14,wrist.y*0.23,-0.09)
        target.z=min(target.z,shoulder.z-0.06)
        let ray=target-shoulder,axis=direction(ray)
        let reach=limit(simd_length(ray),0.29,0.685)
        var pole=V(0.6,-1,0.23)
        if let elbow=elbowTarget {
            var measured=elbow-shoulder
            // The elbow rises out beside the shoulder during a serve,
            // instead of projecting forward like a forehand.
            let high=ease((palm.y-1.30)/0.23)
            measured.z+=(0.03-measured.z)*high
            measured.x+=high*0.08
            let outside=measured-axis*simd_dot(measured,axis)
            let strength=ease(simd_length(outside)/0.14)
            pole=mix(pole,direction(outside),strength)
        }
        let bend=direction(pole-axis*simd_dot(pole,axis))
        let along=(reach*reach+0.32*0.32-0.38*0.38)/(2*reach)
        p[.RElbow]=shoulder+axis*along+bend*sqrt(max(0,0.32*0.32-along*along))
        p[.RHand]=shoulder+axis*reach
        let angle:Float=0.57+wrist.x*1.5-wrist.y*0.35
        let shaft=hasScreen ? screen.shaft:direction(V(sin(angle),cos(angle),-0.41+wrist.z*0.65+wrist.y*0.52))
        p[.racketThroat]=p[.RHand]+shaft*0.33
        p[.racketTip]=p[.RHand]+shaft*0.64
        p[.LElbow]=p[.LShoulder]+V(-0.12,-0.28,-0.08)
        p[.LHand]=p[.LElbow]+V(0.04,-0.26,-0.18)
        return p
    }
}

extension Venue {
    func mirrorPlayer(_ r:Racket,_ delta:Float) {
        let center=V(0,0,12.2)
        var a=Athlete(pos:center)
        a.open=r.wrist.z*0.8
        let pose=r.mirrorPose()
        let actor=athletes[0]
        actor.draw(a,pose,0,center+V(0,1.6,-4),delta,r.hasScreen ? r.screen.normal:nil)
        let sign:Float=r.g.leftGrip ? 1:-1
        actor.root.simdScale.x=sign
        actor.root.eulerAngles.y = .pi
        for (i,j) in [(0,Joint.LAnkle),(1,.RAnkle)] {
            footShadows[i].simdPosition=center+V(-pose[j].x*sign,0.013,-pose[j].z+0.05)
        }
        shadows[0].simdPosition=center+up*0.007
        for n in [athletes[1].root,shadows[1],footShadows[2],footShadows[3],machine,ball,shadow,marker] {n.isHidden=true}
        camera.simdPosition=center+V(0,1.81,4.2)
        camera.eulerAngles=SCNVector3(-0.20,0,0)
        camera.camera!.fieldOfView=40
        follow = .zero
    }
}

extension HUD {
    func mirrorGuide(_ r:Racket) {
        let x:CGFloat=24,y:CGFloat=22
        rect(x,y,282,300,ink,12,0.97)
        logo(x+18,y+27)
        text("Racket check",x+18,y+75,26)
        let stages=["Set the racket face","Forehand flick","Backhand flick","Short serve motion"]
        for i in 0..<4 {
            let cy=y+118+CGFloat(i)*33
            let active=i==r.stage
            rect(x+18,cy-10,20,20,i<=r.stage ? accent:surface,10)
            text(i<r.stage ? "✓":String(i+1),x+28,cy,12,i<=r.stage ? ink:mint,.bold,0.5)
            text(stages[i],x+49,cy,14,active ? white:mint,active ? .bold:.regular)
        }
        rect(x+18,y+241,246,1,surface)
        text("Wrist motion",x+18,y+259,12,mint)
        text(r.now-r.lastFlick<0.65 ? "Detected":"\(Int(r.level))°/s",x+262,y+259,12,accent,.bold,1)
        rect(x+18,y+275,246,6,surface,3)
        rect(x+18,y+275,246*CGFloat(limit(r.level/110)),6,accent,3)
        rect(x,y+308,282,39,ink,9)
        let degrees=Int((acos(limit(-r.screen.normal.z,-1,1))*180/Float.pi).rounded())
        text(r.hasScreen ? "Screen linked  ·  Face "+String(degrees)+"°":"Tilt only · Check motion access",x+17,y+327,13,r.hasScreen ? accent:mint)
        let cy=h-74
        rect(w/2-310,cy-37,620,96,ink,12,0.97)
        let message:String
        if !r.loss.isEmpty {message=r.loss}
        else if r.stage==4 {message="Ready  ·  Tap phone or press Space to play"}
        else if r.stage==0 {
            let side=g.leftGrip ? "left":"right"
            message=r.needsLevel ? "Turn the phone sideways · Screen toward the Mac":"Hold still on your "+side+" · Screen toward the Mac"
        }
        else if r.now<r.coolUntil || !r.armed {message="Return to a still grip"}
        else {message=stages[r.stage]+"  ·  Move gently, then hold still"}
        text(message,w/2,cy-10,17,accent,.bold,0.5)
        text("L  "+(g.leftGrip ? "Left":"Right")+" hand      T  "+r.tossName+" toss      N  "+(r.planted ? "Feet locked":"Step to move")+"      R  Reset      V  Exit",w/2,cy+26,13,mint,.semibold,0.5)
    }
}
