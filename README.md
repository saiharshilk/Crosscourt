# Crosscourt

A native macOS tennis game built in Swift and SceneKit. Play singles against the computer on grass, isolate a shot in practice, or try swinging an iPhone as your racket.

![Exhibition at Harbour Club, preview render](docs/images/court.jpg)

The stills on this page are preview renders of the game scene made outside macOS. The approach clip further down still shows the previous player models and footwork. Run the app with `--capture <folder> --screenshots` for native captures.

## Play your first point

On a Mac with macOS 14 or newer and the Xcode command line tools, run

```sh
git clone https://github.com/saiharshilk/Crosscourt.git
cd Crosscourt
./build.sh
open ../Crosscourt.app
```

The build creates or updates **Crosscourt.app** beside the checkout. All game assets are included. Keyboard play works offline without Blender, Python or a camera.

Press **1** for a match and **Space** to serve. Move with **WASD**. Tap a shot key for control or hold and release in the green zone for power. Leave the arrows alone for a safe target. When your opponent closes in, try **L** to lob over them.

| Keys | Action |
| --- | --- |
| 1 / 2 / 3 / 4 / 5 | Exhibition, ball machine, serve, return, volleys |
| WASD / arrows | Move / aim |
| Space / J / K | Flat, topspin, slice |
| L / H | Lob, drop shot |
| B / C | Switch backhand / camera |
| Esc or P | Pause and open the guide |
| T / Q / I | Weather, graphics quality, FPS counter |
| M / R | Sound / restart |

## Meet Rowan and Vale

![Rowan preparing to serve and Vale waiting to receive](docs/images/players.jpg)

Rowan (left) and Vale (right) share the grass court at Harbour Club. Both are built in Blender from CC0 MakeHuman anatomy, photo-based skin and fitted garments. Cloth simulation drapes the kit, and the artwork, shoes and rackets are original. Each player uses about 150,000 triangles on a 23-bone rig. Shoulder tilt moves independently of torso rotation, and the forearm shares the turn of the wrist as the racket changes direction.

The stands hold a lower bowl, a glazed club level and an upper deck. Spectators and officials start as full characters and are baked onto light meshes, so the crowd keeps faces and clothing without slowing the match. Press **Q** for Performance mode if the frame rate drops.

## Footwork

![Serve, step-in forehand, wide forehand and one-handed backhand from the feet up](docs/images/footwork.webp)

Preview render at two-thirds speed. Every step is planned in order, the way players move between shots.

1. **Split step.** Rowan sinks, hops as the opponent hits, and lands wide and low on both feet.
2. **First move.** One leg drives while the near foot steps, then the other crosses over. Strides alternate and shorten close to the ball.
3. **Plant and load.** The outside leg takes the weight with the knee bent, and the front foot steps in before contact. A ball on the run is hit from an open stance.
4. **Release.** The back heel lifts through the swing, then that leg comes round and lands before the shuffle back.
5. **Serve.** Both knees load under the toss. Rowan leaves the ground at contact, lands on the left foot inside the baseline and brings the right leg through.

To try it, press **2** for the ball machine and **Space** to start. Use **A** and **D** to move across the baseline. Press **I** to see the frame rate.

## From the approach to contact

![Running approaches into two volleys, two slices and an overhead](docs/images/approach.webp)

This slow-motion preview shows five scripted approaches rendered by the game. Watch the final step before each shot.

| Shot | What to look for |
| --- | --- |
| Forehand and backhand volley | A short block in front of the body and a quick return to ready |
| Backhand and forehand slice | A higher preparation, a downward cut and the free arm opening for balance |
| Overhead | Adjustment steps under the lob, the free hand tracking the ball and the elbow leading the racket |

Press **5** for volley practice. Move forward with **W** and use **Space** to intercept the ball before it bounces. The game chooses an overhead for a high ball in reach. Try **K** after a bounce to compare the slice with a volley.

## One-handed backhand

![Backhand preparation, contact and finish in three game frames](docs/images/backhand.jpg)

Press **B** to switch between one-handed and two-handed backhands. The one-handed shot meets the ball farther in front of the lead hip, giving the hitting arm room to extend as the free arm opens for balance. The one-hander combines wrist rotations from recorded tennis strokes with a manual 2D trace of the grip and string centre in [slow motion](https://www.youtube.com/watch?v=RqosPKLtT-4&t=129s). An [overhead breakdown](https://www.youtube.com/watch?v=WPuWVWRXwTc&t=208s) helped check the direction of extension. Depth and face angle are estimates. The game prepares the paths at load time.

![One-handed backhand during a wet-weather practice session](docs/images/rain.jpg)

## iPhone racket preview

On macOS 15 or newer, read the [pairing guide](Assets/Racket%20setup.txt) before pressing **V**. Safari requires a local certificate trust change on the iPhone. Use your own private Wi-Fi, keep the pairing QR private and remove the profile after testing. Camera processing stays on the Mac. Use a secure wrist strap and compact swings.

## Development

After building, run the gameplay and animation checks, simulated phone inputs and a short GPU benchmark.

```sh
./test.sh
../Crosscourt.app/Contents/MacOS/Crosscourt --racket-test
../Crosscourt.app/Contents/MacOS/Crosscourt --metal-test --fast
```

The public edition uses [procedural base poses](Art/poses.py). The earlier development history excludes private poses and fitted arm tracks. Build from the current main branch. See [player animation notes](Art/PlayerNotes.md), [asset credits](CREDITS.md) and [motion data licenses](Assets/Footwork-LICENSE.txt) before reusing assets.
