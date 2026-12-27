# M7.5 independent traffic review

```sh
XDG_DATA_HOME="$(mktemp -d)" .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/m75.gd"
for region in '' --merge; do
  export XDG_DATA_HOME="$(mktemp -d)"
  mkdir -p "$XDG_DATA_HOME/godot/app_userdata/Drive"
  echo '{"options":{"hour":0,"rate":0,"weather":2,"changing":false}}' > "$XDG_DATA_HOME/godot/app_userdata/Drive/places.json"
  timeout 120s .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/m5_flow.gd" -- --menu --offline-cache --walk $region
done
```

I used the actual planner and movement loop at 60 Hz over a straight 500 m test route. The same driver started at 20 m/s with a 31 m/s limit. Unimpeded peak speeds were 31.00 m/s dry day, 29.20 dry night, 27.22 damp day without rain and 22.01 wet night in rain. I expected earlier braking and lower deceleration on wet pavement with no stop-line violation.

| Obstacle | First braking position dry / wet (m) | Final position dry / wet (m) |
| --- | --- | --- |
| Stopped player at 120 m | 31.07 / 14.84 | 109.93 / 109.87 |
| Red signal at 120 m | 28.70 / 12.71 | 119.91 / 119.91 |
| Occupied crossing at 116 m | 24.04 / 8.50 | 111.54 / 111.53 |

Peak deceleration fell from 7.00 to 4.76 m/s² in all three cases. The controlled fixture passed. I also ran the 15 Hz M5 observer for 180 simulated seconds each at Brooks and Reserve and the Elko merge with rain, midnight and walkers selected. Montana recorded 14 junction entries, six queue discharges and a maximum standstill of 38.67 s. Nevada recorded six through vehicles and four ramp arrivals. No overlap or red entry failures appeared. I did not evaluate rendering, a full-length drive or all junctions.
