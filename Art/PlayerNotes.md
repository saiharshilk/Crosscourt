# Player art and movement

Rowan and Vale start from the MakeHuman base in Art/Base. Art/human.py blends the face and body shapes, fits the CC0 garments and writes the model format. Art/atelier.py does the rest in Blender: it peels the hidden hems off the jersey, drapes the jersey and shorts with cloth simulation, fits headbands, socks and laces to the body, paints the kit in bind space and bakes ambient occlusion into vertex colour.

| Script | Output |
| --- | --- |
| atelier.py | Rowan.mesh, Vale.mesh, skin, kit, shoe, hair and face maps |
| gear.py | Rackets, net, posts, felt and cord maps |
| grounds.py | Umpire chair, benches, cameras, planters, seats and lights |
| crowd.py | Sixteen spectators with distant versions, seven officials and their atlases |
| sky.py, grass.py | Sky, light probe, concrete, court and blade detail. These run in plain Python with NumPy and Pillow |

Rebuild one player with

```sh
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P Art/atelier.py -- Rowan
./build.sh
```

Add `--draft` for a faster pass with smaller kit maps. Art/rebuild.sh runs every Blender script.

Model files begin with `CCM2`, then the vertex, group and skin counts, one name and index count per material, the 17 rest joints for skinned models, the interleaved vertices and the indices. Model.swift reads them and Finish picks the material for each group name. The motion tracks and the 23 bones are unchanged, so timing and contact points stay the same.

## Implementation references

- [UniRig skinning](https://github.com/VAST-AI-Research/UniRig/blob/HEAD/src/model/unirig_skin.py) and [Bevy joint buffers](https://github.com/bevyengine/bevy/blob/HEAD/crates/bevy_pbr/src/render/skin.rs) informed the rig review. Existing named bones already match the motion tracks, so new cloth and hair geometry reuse them.
- [Bevy animation transitions](https://github.com/bevyengine/bevy/blob/HEAD/crates/bevy_animation/src/transition.rs) informed the fade between locomotion and planting. The hitting arm retains the authored contact pose while moving.
- [HY-Motion motion processing](https://github.com/Tencent-Hunyuan/HY-Motion-1.0/blob/HEAD/hymotion/utils/motion_process.py) was reviewed for smoothing. Smoothing is confined to the transitions so the ball contact time stays fixed. No external network weights are loaded.

Use the built executable with `--capture <existing-folder> --players` to inspect preparation, impact and recovery from a fixed angle. The captures sample poses independently. They do not measure frame pacing.

## M3 offscreen measurements

These figures predate the current models and stadium. Run the Metal benchmark again before relying on them.

At 2560 × 1440 in sunny conditions, the previous Fidelity build took 12.60 ms median GPU time and 16.92 ms at the 95th percentile. The updated Fidelity build measured 14.58 and 18.55 ms. Performance mode measured 9.33 and 12.59 ms. These are single runs of the Metal benchmark without the window compositor, live tracking or HUD. Press Q to switch modes and I for the in-game FPS display.

The preview uses half-speed poses and illustrative ball paths. Generate it with the following command from Source.

```sh
../Crosscourt.app/Contents/MacOS/Crosscourt --capture . --stroke-video | ffmpeg -f image2pipe -framerate 30 -vcodec png -i - -c:v libx264 -crf 17 -preset veryfast -pix_fmt yuv420p -movflags +faststart ../StrokeReview.mp4
```

## Captured groundstroke footwork

Run `python3 Art/footwork.py` from Source with NumPy and curl to regenerate the curves. The app reads the bundled result offline. See [attribution and license](../Assets/Footwork-LICENSE.txt).

The extractor uses two 100 Hz OptiTrack sequences from one participant, 11 right-wrist speed peaks for the forehand and six for the backhand. A peak estimates contact and has no direct racket or ball measurement. The median across each set gives 1.6 seconds of lower-body motion. The one- and two-handed backhand tracks share one lower-body profile. Horizontal placement, locomotion, upper-body swing and scoring remain game-driven. The transitions start blending into the planted stance 380 ms before a forehand or 430 ms before a backhand.

Visual review of Takuya Komura's [baseline sequence](https://www.youtube.com/shorts/kEQPTF2zJjs), [compact preparation](https://www.youtube.com/shorts/qsF7OhFaMc0), and [crosscourt forehand](https://www.youtube.com/shorts/63vzFiPkzhw) informed the lower chase camera, visible shoe lift and brief exposure on the moving ball. No footage or likeness is included.

The `--rally-video` capture option streams two 60 fps game sequences as PNG frames to stdout. It uses scripted swing input and the live physics, camera and automatic movement paths.

## Running, braking and net play

Run `python3 Art/steps.py` from Source to rebuild steps.json. [CMU Graphics Lab](https://mocap.cs.cmu.edu/) clips [09_01](https://github.com/una-dinosauria/cmu-mocap/blob/09a07f54f3bbb58797325f009282d0b2048a2871/data/009/09_01.bvh) and [16_08](https://github.com/una-dinosauria/cmu-mocap/blob/09a07f54f3bbb58797325f009282d0b2048a2871/data/016/16_08.bvh) provide a running cycle and a sudden stop. A separate recovery step comes from the interval between consecutive [Caldas forehands](https://github.com/jdpulgarin/Tennis-MoCap/blob/9af88bb4df4e78b22127719744fdca993ced2733/data/adorozco_Derecha.bvh). Attribution is bundled in Footwork-LICENSE.txt.

The runtime steers the recorded stride along the player's path and blends braking by remaining distance. It mirrors the recovery across the court for the opposite direction. These are retargeted lower-body tracks. The character's court position, shot selection and actual contact still come from the simulation.

Press 5 for repeated volleys. In an exhibition with phone auto movement, press E to approach the net after your shot and E again to restore baseline recovery. Keyboard players move in with W. The phone volley uses a shorter wrist arc and accepts earlier preparation. The return of serve must still bounce.

For a 60 fps preview, use the capture command above with --net-video instead of --stroke-video and -framerate 60. This uses simulated phone shots.

## Player posture

The Blender player bake reshapes the upper torso and waistband and bridges the shirt across the lower back. Rebuild both player meshes and Players.blend with the atelier.py command from rebuild.sh.

Run python3 Art/footwork.py from Source to refit the final two channels of footwork.json. The inputs are 11 forehand and 6 backhand windows from the Caldas recordings, aligned to peak right wrist speed. A robust radial basis regression fits hip-to-neck displacement in the rotating shoulder frame. It is a phase model for these recordings, with no inference service or live video input. Motion.swift blends the curves at load and constrains spine length after pose interpolation. The stance uses a hip hinge informed by [The Athletic Ready Position](https://faulttoleranttennis.com/the-athletic-ready-position/).

Use --capture with an existing directory and --posture to render the stance, split, preparation and contact poses from behind and alongside the court.

## Arm follow-through and recovery

From Source, run `python3 Art/arms.py` with NumPy and curl to regenerate Assets/arms.json. Use the pinned [Caldas capture files](https://github.com/jdpulgarin/Tennis-MoCap/tree/9af88bb4df4e78b22127719744fdca993ced2733/data) and keep the accompanying Footwork-LICENSE.txt. The bake uses six forehands, four close-grip backhands, seven separated-hand backhands and five serves. The two backhand groups were selected by wrist spacing. The capture labels do not specify grip.

Each frame stores six directions in game coordinates. The first four describe the upper arms and forearms. The last two describe a virtual racket calibrated to the impact shaft and string plane, rotated by the captured right wrist relative to the shoulders. Timing is estimated from wrist speed and serve extension. The recordings have no separate racket or ball markers. Impact is constrained to the original shot and phone face input takes priority. The game blends the arm paths at load, then releases the support hand and fades into the moving ready pose.

Use --arms-video in the stroke-video command above for a half-speed review of all four strokes through one second after contact.

## Optical racket tracking

The used tennis motion capture dataset was obtained from https://tennisdb.cs.pollub.pl at the Lublin University of Technology.

Run `python3 Art/racket.py` from Source using NumPy, c3d 0.6.0 and curl. The bake reads player 2's with-ball trials at 100 Hz, transforms the coordinates to the court and fits seven markers to a rigid template. Impact indices are estimates selected near peak speed and a square face. The fit residual measures marker agreement only. Racket paths are relative to the pelvis, with a calibrated grip offset and an orthogonal string plane.

Motion.swift applies the baked data to forehand, two-handed backhand and both volley animations at load. The backhand volley and slice share track 5, so the slice also uses its motion. The one-handed groundstroke and serve retain the Caldas wrist reconstruction. The remaining Caldas keys provide preparation and recovery outside the recorded intervals. The authored impact position remains fixed for gameplay. The recorded face rotates with the contact height adjustment. In phone mode the live face has full control in setup and a 25% blend during the fully tracked portion of a swing.

Use --racket-video in the stroke-video command for the four optical tracks in half-speed review. This is a scripted visual review. The incoming and outgoing ball arcs in the review are illustrative.

## Serve and single-hand update

Run `python3 Art/serve.py` from Source with NumPy, SciPy and curl. This loads the [Bath dataset](https://doi.org/10.15125/BATH-01454) into memory and writes Assets/serve.json. The [capture method](https://www.mdpi.com/2504-4990/7/4/118) describes two rim markers and one at the base of the racket head. The MAT file has numeric trajectories without text labels. Their triangle dimensions, velocity and relative rigidity identify the first three channels. The waist reference, grip offset and impact frame 259 are estimates. A fixed hand-to-frame offset converts the triangle to a pose for the virtual racket.

The serve supersedes the previous wrist reconstruction during the recorded stroke. The optical weight rises from zero at −0.83 s to full at −0.57 s, then tapers from about +0.143 s through +0.228 s. The remaining follow-through and recovery use the arm animation. Clip 6 is also used for overheads. The game upsamples the body at load to match the 180 Hz racket clip. The rendering loop still interpolates two neighboring samples.

Track 4 uses seven Caldas separated-hand backhand takes. Its wrist reconstruction now fits a proper rotation matrix for both racket axes together. This is an inferred path and the hand spacing is a proxy for grip. No direct one-handed groundstroke racket data were used.

Use --serve-review with -framerate 60 in the capture command for a one-third-speed serve and one-handed backhand preview with illustrative ball arcs.

## One-handed swing reference

The [front view around 2:09–2:14](https://www.youtube.com/watch?v=RqosPKLtT-4&t=129s) shows the racket head below the hand in preparation, rising past the hand and continuing into a high finish. The [overhead lesson](https://www.youtube.com/watch?v=WPuWVWRXwTc&t=208s) provides another check on lag, forward extension and the separation of the arms. These views show different strokes. They cannot be triangulated.

The points in Motion.singleHand are approximate manual observations of the grip and string centre in a cropped front view, including consecutive frames around the change in ball direction. Times are retimed to gameplay, not YouTube time. A weighted fit adjusts the projected shaft at load. The existing motion supplies depth and wrist twist. The contact point stays fixed and the string plane squares through impact. No video frames are included. Run the --serve-review command above to see both strokes.

### Backhands and serve

The final player-space pass follows the live phone adjustment and pose blend. It preserves the dominant grip, measured shaft and impact. The two-handed backhand re-seats the upper hand 10 cm up the handle. The one-hander extends through the strike with the opposite arm opening for balance. The serve raises the elbow while the racket trails, lengthens into contact and folds on the way down. When the shaft and forearm nearly coincide, the palm follows the racket frame, then eases back toward the forearm as the bend returns.

Visual timing references include the [two-handed preparation and drive](https://www.youtube.com/watch?v=60WWCzZOf1k&t=106s), [one-handed extension](https://www.youtube.com/watch?v=kjCaVL-C7Qg&t=92s) and [serve drop and reach](https://www.youtube.com/watch?v=LY7n-pQ24IU&t=55s). These were visual checks, with the existing motion data supplying the 3D tracks.

### Running into net shots

Visual references included [volley preparation](https://www.youtube.com/watch?v=K-MRV14rG3Y&t=47s), [the split-arm slice finish](https://www.youtube.com/watch?v=DG03klySUs0&t=18s) and [moving under a lob](https://www.youtube.com/watch?v=wcO9M3aOJ1I&t=8s). The game adapts its existing clips with procedural corrections. The overhead uses the serve capture for the hitting arm, with a separate tracking arm and moving approach. The swing shaping fades out at contact. No video frames are distributed.

Run the app executable with `--capture . --approach-review` to stream PNG frames at 60 samples per second. The sequence uses scripted approaches for forehand and backhand volleys, backhand and forehand slices, then an overhead.

### Court contact and wrist alignment

The [slow-motion footwork study](https://www.youtube.com/watch?v=rZ60XGqzd3o&t=23s) informed the outside-leg load and trailing foot release. The [split-step lesson](https://www.youtube.com/watch?v=gCuHVsWKoUY&t=111s) informed the timing of the hop and landing. Crosscourt keeps the existing motion curves, with court-relative heel and toe placement during stance. In flight the feet can separate, then replant as the knees flex. The two hand rigs limit wrist flexion about the palm while preserving the racket centre.

Run `../Crosscourt.app/Contents/MacOS/Crosscourt --capture . --feet-review` to stream a fixed-camera PNG sequence at 60 Hz. The scripted player splits, runs to both wings and returns to the centre. The movement tests in `./test.sh` measure drift when the same shoe remains planted across successive frames at 30, 60 and 120 Hz.

## Step order

Footwork.swift owns the body from the hips down. It runs after the authored pose, so the swing, grip and contact point stay the same.

- Each shoe is anchored at the ball of the foot. The heel rolls up around that point, and two toe bones in the mesh let the sole bend.
- `CourtFeet.program` lists the steps for each stroke as lift and landing times relative to contact, with a hip-height curve for the load and drive. Edit those numbers to retime a stroke.
- Between strokes a gait clock alternates the feet. Cadence, stance and kick-up follow speed. Landing spots are ahead of the moving body, and widen for braking as `Athlete.goal` gets close.
- A planted foot never slides. When the leg runs out of length the heel lifts first, then the foot comes off the grass.

The timing came from stepping through the rallies and serves in the public [TopSpin 2K25 gameplay showcase](https://store.steampowered.com/app/1785650/TopSpin_2K25/) at 12 frames per second. It was a visual reference for step order, knee load and landing. No footage, animation data or code from that game is included.

`./test.sh` checks the order of steps for every groundstroke and the serve, alternating strides at both ends, split step height, knee angles, zero shoe drift and fixed bone lengths.
