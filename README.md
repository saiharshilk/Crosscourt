# Crosscourt • Harbour Club

Open the sibling Crosscourt.app on this Apple Silicon Mac. The game is local, uses no network service and does not request the camera or microphone. The grass court is a visual change. Ball speed, bounce, scoring and the four modes keep the keyboard version's rules.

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

Tap for control. For power hold and release in green. In manual drills release within 95 ms of the cue. Move close to the predicted bounce and use a shot key to let the final step assist align the racket. Approach the net for volleys.

## Build and test

The source folder is the local Git root. There is no remote. The checked-in assets let this project build without Blender or Python. Run from this directory on the M3 with Xcode installed.

```sh
./build.sh
./test.sh
../Crosscourt.app/Contents/MacOS/Crosscourt --metal-test
```

The build script compiles and locally signs the sibling app. To regenerate models use Art/rebuild.sh with Blender 5.3.1 installed in Applications. Art/Players.blend and Art/Grounds.blend are editable. The MakeHuman inputs and licensing notes are in Art/Base and CREDITS.md. For the turf maps run python3 Art/grass.py with Pillow and NumPy. The geometry loaders use little-endian floats and four weighted influences per vertex. The game deforms bodies at runtime using the supplied motion samples. Clips are not baked as Blender actions.

## Quality checks on Apple M3

An automated set finished 6–0 and tested 468 contacts. Nine attempts in each drill completed in that run. Tests cover a 6–6 tiebreak, deuce and advantage, service faults, launch and bounce, and AppKit window events. Contact measurements check the modeled string center at the physics tick. Independent measurements of fingers, shoe drift and display latency remain open.

The offscreen 2560 × 1440 Metal test ran 240 timed frames at 4× MSAA with 7.04 ms median and 9.20 ms 95th percentile GPU intervals. The test excludes window compositing and HUD. The 30 fps silent gameplay preview uses scripted keys and the same SceneKit camera. It cannot establish live performance.

The first pass still has simplified facial detail, hand poses, crowd movement and fabric shading. Creases use modeled folds and a procedural material. No full cloth simulation, separate pore maps or motion capture was used. Rapid changes of direction can still slide, and some grips and hems intersect in extreme poses.
