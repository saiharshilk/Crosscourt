# Racket Check

After calibration, keep the phone connected and stay in the mirror. The label below the preview reports the swing estimate. The amber turn indicator means footwork is locked. Face the Mac again to resume footwork. A genuine pause still needs a tap to resume.

Approximate visual cues from the supplied recording

| Seconds | Motion |
| --- | --- |
| 1–4 | Forehand |
| 4–7 | Backhand with a torso turn |
| 8–10.6 | Serve |
| 10.7–13 | Forehand |
| 13–16 | Backhand with a torso turn |
| 16–19 | Serve |
| 19.6–23.5 | Forehand slice |
| 23.6–28.6 | Backhand slice with screen inward |
| 37.5–40 | Forceful overhead |

The mirror estimates a high swing from wrist height and compares its speed with the calibrated serve. During a point, the toss and ball height determine serve and overhead eligibility. A downward wrist path with a visible face angle can apply slice during a volley.

Run the synthetic tests with the built executable and --racket-test. For optional camera-only regression testing, run these commands from Source with MOV set to the original 3420 by 2224 recording path.

```sh
set -o pipefail
swiftc -O CourtCamera.swift Tests/Replay.swift -o /tmp/crosscourt-replay
ffmpeg -loglevel error -i "$MOV" -vf 'fps=10,crop=416:312:2660:260,hflip' -pix_fmt bgra -f rawvideo - | /tmp/crosscourt-replay
```

The output compares the former shoulder gate (0) with the current landmark gate (1) in tenths of a second. The inset includes graphics and lower-resolution video. It cannot reproduce the original camera feed, the phone-assisted dropout window or the phone sensor stream. The replay writes no video.
