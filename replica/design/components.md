# Native game surfaces

The motion references supply joint positions. The court branding, HUD and menu are original. HUD.swift draws from a flipped AppKit coordinate system with native text and tabular scores. CSS and Tailwind files are optional palette references. The Mac app uses no web runtime.

* Score bug — 146 × 52, radius 5, 24 pt side inset. Service dot, player names, game totals and point columns. Tiebreak switches to numeric points. Drills show court or pattern, placement and attempts. The compact scoreboard stays in the upper left.
* Key guide — 44 pt strip in the pause menu and during the opening five seconds. Key caps are labels for physical keys. All key feedback is instantaneous. The game uses no decorative HUD transitions.
* Serve prompt — centered 222 × 38 with a lime Space label. Changes for feeds, second service and return. Hidden during points.
* Meter — 320 × 64, 284 pt track. A white marker crosses the green region centered 140 ms before contact. Release gives a text cue. Manual drills use a 190 ms window.
* Pause menu — Escape or P. Four numbered session shortcuts. The current mode uses an accent key and lighter fill. D changes AI only while paused. The menu lists the current backhand, view, placement and sound settings.
* Outcome — point, let, fault, miss, accuracy or set result. Space starts a new session after set completion.

Game interaction is keyboard only. The overlay exposes a group label to assistive technology. Live score announcements and screen reader gameplay are unverified.
