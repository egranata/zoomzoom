# Lolo extension and location HUD review

Run these reviewer-authored checks from the root with cached Montana data and a current Linux export.

```sh
export XDG_DATA_HOME=$(mktemp -d)
python3 tests/review/lolo_source.py
.deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/lolo_scene.gd" -- --missoula
.deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/m2_turns.gd"
.deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/m2_scene.gd"
python3 tests/review/m2_map.py
python3 tests/review/lolo_export.py
python3 tests/review/m2_export.py
python3 tests/review/m1_export.py
python3 tests/review/m0_godot.py
```

- Independent extraction from the original Montana PBF traced 279 nodes across 32 ways using direction of travel from Brooks at Reserve to 46.7276068, −114.0789087. All coordinates and way IDs match the 15.383 km source route, which extends more than 3 km south of Lolo. Checked drivable direction for each segment and proximity to the OSM Lolo place node.
- Initial collision checks identified three dirt hits near merge points and width transitions. After the geometry fixes, 110,621 rays along the whole route hit asphalt. Samples were spaced at most one meter apart across seven offsets up to 2.5 m on either side. This checks pavement continuity independently of the compact's handling.
- At Lolo junction 44806155, two right turns initially exceeded the low-speed driver's 1.5 m deviation limit. After increasing curve lengths all 14 Lolo maneuvers and all 17 Missoula paths reached their exits without any reported dirt ticks. Worst Lolo deviation was 0.43 m.
- Synthetic key tests verified all six start labels, directional disambiguation at the main intersection, the near-South-Reserve fallback, coordinates away from named roads, location visibility with the map open and map placement outside the central vehicle region. Southbound start 5 correctly shows Brooks Street, which is the source road's name before US 93.
- The original scene and geographic tests passed. Headless tests do not measure desktop rendering speed. Use desktop measurements to assess the performance impact of the map.
- Final relocated export passed all six starts, M0 smoke and M1 regression. Identical 610-tick commands with the map open vs closed stayed within 2 cm and 0.02 mph on both additional starts. Headless startup plus simulation took 2.67–2.70 s.
