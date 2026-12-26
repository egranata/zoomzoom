# Seattle and Bellevue lane clearance

The [previous scan](review-m46c.md) reported 363 persistent flags on neighboring streets and decks near East Roanoke and I-405/I-90. The flags represented samples along roads. Several adjacent samples could report the same obstruction.

I reproduced all 363 flags and identified the colliding surfaces by recording the collider's shape, tile or road batch. I compared its position with the road ribbons, lot boundaries and building footprints. The initial breakdown was 218 overhead hits, 62 forward ray hits, 51 pavement gaps and 32 grade changes.

- One Bellevue parking polygon accounted for 104 collision flags. Its triangulated surface crossed the service drive above wheel height. The affected lots now follow the terrain triangles. Seattle's parking generator checks the active road grid before placing cars, including on streamed service roads.
- At the affected alleys, move encroaching building vertices outward to the modeled edge plus 35 cm. The rest of each footprint and the route graph stay unchanged.
- Shared junction surfaces replace conflicting estimated elevations over the intersection, blending into the existing approaches. The SR 520 ramp passes under Delmar Drive East. The I-5 split uses matching cuts for the two carriageway segments so the slip road cannot leave a wedge between lanes.
- Five streets and highway segments use smaller pavement triangles where coarse interpolation had submerged the road in the elevation model. Three localized corrections soften steep grade transitions.

## Reproduction

Run from the repository root on the Godot 4.5.1 Linux build. The scan needs a fresh output path.

```bash
export XDG_DATA_HOME=$(mktemp -d)
export M46C_OUTPUT="$XDG_DATA_HOME/lane-samples.json"
for script in review/m46c_compare review/m46c_routes clearance_drive; do
    .deps/godot --headless --path game --fixed-fps 60 --script "$PWD/tests/$script.gd" -- --menu
done
python3 -c 'import json, os; s=json.load(open(os.environ["M46C_OUTPUT"])); assert s["samples"]>=57680 and not s["flags"]'
```

The first terrain adjustment left 11.5 cm height differences at shared nodes. Its replacement uses finer tessellation. Further trials exposed grades on East Roanoke, an overlapping Bellevue ramp surface and the I-5 wedge. The final scan found no flags in 57,680 samples within 310 m of both centers. The 257 shared-height, direction and routing checks passed.

The driving fixture used the default compact with downloads disabled. It recovered to a measured start pose, settled for 60 ticks, then held W below 12 m/s with lane correction. Expected no pauses, provider requests, off-pavement samples or lateral deviation over 1.5 m.

| Departure | Forward travel | Maximum lateral deviation |
| --- | ---: | ---: |
| East Roanoke across Harvard | 67.12 m | 0.13 m |
| Bellevue service loop | 48.18 m | 0.15 m |
| I-405 over terrain seam | 63.49 m | 0.43 m |

All three passed. The scan does not test every possible vehicle path, and the corrected elevations and setbacks are local engineering estimates. Real-world grade fidelity and rendering performance remain unverified.
