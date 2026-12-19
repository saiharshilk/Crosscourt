# Wrist prediction for short camera gaps

Source: Gourgari, S., Goudelis, G., Karpouzis, K., & Kollias, S. (2013). [THETIS: Three dimensional tennis shots, a human action dataset](https://openaccess.thecvf.com/content_cvpr_workshops_2013/W08/papers/Gourgari_THETIS_Three_Dimensional_2013_CVPR_paper.pdf). CVPR Workshops, 676–681. [Dataset and author credits](https://github.com/THETIS-dataset/dataset/tree/2c68a9426afb5a9528b8f7c58091fb8a254ccbea).

Use the first flat forehand and first flat serve of each of 30 participants. No user photos or game camera frames enter training. No public videos are distributed with the app. Check the source terms before redistribution.

Vision detects joints on frames sampled at 9 Hz. The target is the change in right wrist location relative to the right shoulder over one or two frames, measured in shoulder widths. The fit uses elbow motion, the previous forearm and its recent velocity. Ridge regression with robust residual weighting limits large outliers. The Mac uses these weights only when a wrist disappears but the elbow is still visible, for at most 223 ms. It mirrors the coordinates for left-handed play.

## Evaluation

After development on 24 players, six new participants (2, 11, 21, 35, 45, 53) formed the final test. The fit used 1,381 training pairs. Each of the 321 test pairs hid the current wrist and compared the prediction with the visible Vision detection.

| Method | Mean error | Median error |
|---|---:|---:|
| Keep the previous shoulder-relative wrist | 0.179 | 0.122 |
| Follow the elbow | 0.137 | 0.093 |
| Trained regression | 0.117 | 0.079 |

The test uses simulated gaps and Vision estimates as labels. Overlapping frames are correlated. These figures do not establish accuracy for real occlusions, phone angle, swing recognition, depth or a particular user. The model is independent of the phone orientation transform.

## Reproduce

From Source on macOS with Swift, FFmpeg, Python and NumPy, use a fresh scratch directory. Results may vary with the installed Vision version. The final command replaces Assets/wrist.json.

```sh
src="$PWD"
scratch="$(mktemp -d)"
cd "$scratch"
python3 "$src/Training/fetch.py"
swiftc -O "$src/Training/Extract.swift" -o extract
./extract *.avi > all.csv
python3 "$src/Training/train.py" --final
```
