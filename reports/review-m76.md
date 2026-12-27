# M7.6 independent camera and sound review

```sh
for test in m76 m63; do
  XDG_DATA_HOME="$(mktemp -d)" timeout 35s .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/$test.gd" -- --menu --offline-cache || exit 1
done
```

I moved a track car vertically by 0.6 m and then 2 m. The small step was smoothed and the larger displacement snapped to the new height. With 12 m/s sideways velocity and 3 m/s vertical, the forward camera stayed aligned to the vehicle at 1 m/s and in reverse. At 45 m/s forward the heading shifted partway toward the slip direction, reaching (0.073, 0, −0.997), and chase distance increased. A wall three metres behind the car shortened the camera path. The overhead camera cleared that obstruction.

The directional light had shadows and blended splits enabled, with a range exceeding 110 m. A transition to rain reduced shadow opacity. The two ambient buffers differed and the four regional settings produced distinct landscape pitches. Nearby traffic increased urban ambience, high reverse speed suppressed it and the ambient slider silenced both voices. I also reran the M6.3 isolation and pause checks. Both commands passed. I did not evaluate rendered roof cutaways, shadow quality, subjective motion comfort or physical audio output.
