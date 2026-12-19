# Crosscourt • Harbour Club

Open the sibling Crosscourt.app on this Apple Silicon Mac. Keyboard play is offline. Press V to opt into local iPhone pairing and built-in Mac camera tracking. No microphone is used. The grass court is a visual change. Ball speed, bounce, scoring and the four modes keep the keyboard version's rules.

| Keys | Action |
|---|---|
| 1 / 2 / 3 / 4 | New exhibition, ball machine, manual serve, manual return |
| Space | Serve, start feeds, signal ready to receive, or play flat |
| WASD / arrows | Move / aim |
| J / K / L / H | Topspin, slice, lob, drop |
| C / B | Change view / switch backhand |
| Esc or P | Pause and open guide. D while paused changes AI difficulty |
| F / N | Lock drill placement / next pattern |
| M / R | Toggle sound / restart |
| T | Cycle Automatic, Sun, Clouds, Rain, Mist |
| Q | Choose Fidelity or Performance |
| I | Show or hide the rendered frame rate |

Tap for control. For power hold and release in green. In manual drills release within 95 ms of the cue. Move close to the predicted bounce and use a shot key to let the final step assist align the racket. Approach the net for volleys.

## iPhone racket preview

Read [the setup guide](Assets/Racket%20setup.txt) before pairing. Press V to open the QR panel and G there for the guide. Use your own private Wi-Fi. A one-time local certificate trust step on iPhone is needed for Safari motion. Only share the public Crosscourt.cer via AirDrop from your Mac. The app generates a local TLS identity with the system OpenSSL tool and binds the server to a private interface. The root signing key is discarded. The server credential stays in the user Application Support folder and is imported into memory on macOS 15 or later. The active QR contains a session secret and should stay private.

The Racket check opens after pairing. Rotation and tilt drive the racket and the Mac wrist estimate moves the hand. Hold still, then do the three compact gestures. The mirror stays open after calibration. With the default toss, one phone tap or Space begins the selected mode. Press N to lock both camera movement and the short contact assist, R to recalibrate, or V to exit. To walk, sustain a lateral torso shift for at least 160 ms. Apparent shoulder width no longer commands movement toward or away from the net.

A camera request follows the first paired motion packet. Vision processes the front-facing pose locally. Phone rotations, grip calibration and visible joints drive the controller. A signal gap longer than 450 ms pauses play. Tap to resume. V disconnects and resets the current point. Camera and phone tracking are experimental. The measured frame rates below are for keyboard play.

Run these checks from Source after building. They use synthetic inputs and loopback TLS. No camera, live network pairing or trust settings are needed.

```sh
../Crosscourt.app/Contents/MacOS/Crosscourt --racket-test
python3 Tests/link.py
node Tests/phone.js
```

Physical tests remain open on iPhone 11 and iPhone 15 Pro Max. Check permission prompts, a short neutral calibration and controlled swings in ball machine mode. Verify loss and recovery by leaving Safari and stepping out of view. Compare trajectory and timing against the keyboard version before relying on the estimates.

## Lighting and sound

Fidelity opens with four-sample antialiasing, 3072 px directional shadows, bloom and 22 slices of light scattering behind the net. Performance uses two samples, 2048 px shadows, less rain and mist, and skips the scattering and bloom. Both modes target 60 fps. The I readout averages completed SceneKit render callbacks over roughly three quarters of a second.

Automatic weather traverses four conditions in two minutes of game time. The visual treatment combines HDR lighting and tone mapping, a floating-point sky probe, baked indirect light on the turf, dynamic shadows, surface normals, roughness, wet highlights and fog. Wisps drift along the sidelines. The simulation keeps the same traction and ball physics through showers.

The listener follows the near player. Headphones give the clearest separation of binaural impact and footstep sounds. The stereo rain bed tracks the intensity of the shower. The sound fades to a lower level on pause and mutes when the window loses focus.

## Build and test

The source folder is the local Git root. There is no remote. The checked-in assets let this project build without Blender or Python. Run from this directory on the M3 with Xcode installed.

```sh
./build.sh
./test.sh
../Crosscourt.app/Contents/MacOS/Crosscourt --metal-test
```

The build script compiles and locally signs the sibling app. To regenerate models use Art/rebuild.sh with Blender 5.3.1 installed in Applications. Art/Players.blend and Art/Grounds.blend are editable. The MakeHuman inputs and licensing notes are in Art/Base and CREDITS.md. Run `python3 materials.py` with Pillow and NumPy to regenerate the court and lighting maps and synthesized audio. The geometry loaders use little-endian floats and four weighted influences per vertex. The game deforms bodies at runtime using the supplied motion samples. Clips are not baked as Blender actions.

## Reproducing the checks

`./test.sh` covers scoring, a tiebreak, missed serves, launch and bounce, contact accuracy, motion sampling, and key events. Run the following in this folder to time the app. The window test briefly opens a muted 1280 × 720 point window. The offscreen test measures command buffers at 2560 × 1440 without the HUD. Add `--rain` or `--fast` to either command.

```sh
bin=../Crosscourt.app/Contents/MacOS/Crosscourt
"$bin" --window-test
"$bin" --metal-test
```

To regenerate the stills and gameplay use a new empty directory with at least 4 GB available for temporary PNG frames. The movie path writes 60 fps frames and a matching float stereo WAV.

```sh
dir="$(mktemp -d)"
"$bin" --capture "$dir"
"$bin" --capture "$dir" --weather
"$bin" --capture "$dir" --movie
ffmpeg -framerate 60 -i "$dir/play%04d.png" -i "$dir/audio.wav" -c:v libx264 -crf 16 -pix_fmt yuv420p -c:a aac -b:a 192k -movflags +faststart -shortest "$dir/Gameplay.mp4"
```

## Measured on Apple M3

The latest window tests ran on battery at 2560 × 1440. Each row covers ten seconds of scripted play after a two-second warmup. The audio graph was connected with output muted. Frame intervals measure SceneKit render callbacks, so the figures exclude display scanout.

| Mode | Conditions | Average fps | 95th percentile interval |
|---|---|---:|---:|
| Fidelity | Sun | 59.99 | 17.88 ms |
| Fidelity | Rain | 59.99 | 17.95 ms |
| Performance | Sun | 60.01 | 17.91 ms |
| Performance | Rain | 59.99 | 17.93 ms |

An earlier build under heavier concurrent CPU load measured 39.7 fps in sun and 45.1 fps in rain in Fidelity. That same build averaged 60 fps in a later sun run under lower load. System load and frame pacing matter, and these short runs do not establish sustained performance. The final test suite completed a set and nine attempts in each of the three drill modes, with 447 contacts checked across all modes. The video was captured before the final seating and HUD optimizations.

## Limits

The indirect lighting and environment reflections use precomputed approximations. HDR is used internally and tone mapped for display. The air uses layered scattering and wisps. There is no ray tracing, full fluid simulation, hardware HDR output mode or motion capture. The uniforms follow the skeleton. Faces, grips and audience movement remain simplified. Rapid reversals can produce foot sliding or mesh intersections. The movie is an offline rendering of scripted inputs. Use the live benchmark to assess frame pacing.

## Screen-aligned racket

Restart the Mac app, pair with a fresh QR and hold the phone sideways at your hitting side with the screen facing the Mac. The mirror shows the face angle relative to the neutral position. Screen tilt and rotation set the string bed and shaft. The full pose appears in the mirror. During a live stroke the game blends to authored contact so the strings still reach the simulated ball. If orientation is unavailable, the HUD indicates a less precise tilt fallback. Press R to recalibrate.

The Mac uses a small local regression to bridge brief interruptions in the camera wrist track. See [training and limitations](Training/README.md).
