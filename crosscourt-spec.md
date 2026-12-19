# Crosscourt • first playable specification

The first build runs offline as an Apple Silicon macOS application. Use Swift and SceneKit on the available Apple M3. Preserve disk space and avoid engine installs. Render original players, equipment and a floodlit hard court. Prioritize the timing and shape of the supplied right-handed motions over additional venues.

## Player decisions

* One scored singles set against an AI player, including deuce, alternating serves and a tiebreak. The near player stays near the camera.
* WASD controls the feet. A short approach assist corrects final alignment. Arrows change placement independently and neutral aims inside the court. Tap for a controlled shot or hold and release for power. Switch preferred backhand live.
* Default to an elevated behind-player view. Offer a closer look at footwork.
* Ball machine with randomized placement, plus manual serve and return drills. Let the player lock a feed for repetition. Start with a 95 ms tolerance either side of the release cue in manual drills and give feedback in milliseconds. Review this tolerance after hands-on play.
* Position, bounce, height and shot choice drive the stroke. Include forehands, both backhands, slice, volleys, lobs, drops and overheads. Meter and landing guides should remain clear of the ball.

## Review

Test complete scoring, movement keys, tap and release, drill transitions, net and line calls, and sample the racket centre at impact. Inspect the app on the target Mac. Treat the contact, foot-lock, input latency, animation and performance thresholds in the attached brief as quality targets. Report unverified targets.

Pause for playtest feedback before phone input. Later explore a phone swing sensor and optional camera-based position tracking, with calibration, permissions and a fallback for limited space. Form feedback is a separate third phase requiring validation. No sensor access in this version.
