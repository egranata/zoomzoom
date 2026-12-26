# Independent M2 review

See the [evidence sheet](m2-evidence.md) for observed facts, source links and uncertainties. Reproduce from the repository root with the cached extracts, pinned Godot, Pillow and release build.

```sh
export XDG_DATA_HOME=$(mktemp -d)
python3 tests/review/m2_map.py
.deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/m2_scene.gd"
.deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/m2_turns.gd"
python3 tests/review/m2_export.py
python3 tests/review/m1_export.py
python3 tests/review/m0_godot.py
```

- The XML and GeoTIFF review checked all four centerline ways, five nearby building footprints, signal coordinates, lane destinations, the nearby only-right restriction, slip access, tile ownership and distant relief along four bearings.
- The first graph incorrectly allowed two lanes into the separate southwest slip road. Its corrected graph sends only the outer lane into the slip and permits all four to continue toward the center. The initially empty development graph and a transient road script parse error were resolved.
- Independent surface raycasts sampled every 0.5 m or closer along each central lane and 0.86 m to either side. Three right turns initially left the asphalt. After extending the road surface around these curves, all 16 passed. All four starts were clear and straight acceleration traversed the junction from each. The signal clock showed no opposing-axis simultaneous greens over 3,000 ticks. Scene lamp visibility agreed at seven transition samples.
- The turn script instantiates the actual rigid body at each incoming lane, follows a short look-ahead target using only binary steering and throttle commands near 2.4 m/s, then checks exit, surface tag and lateral error. All 16 connections and the separate slip road reached their exits. Maximum observed error was 0.43 m and no dirt ticks were reported. This tests the driver vehicle, not future traffic AI.
- Initial map scaling clipped the longer starts. Updated dynamic projection places each initial position inside the overlay. Accelerated headless simulation occasionally reported a Jolt job-capacity warning and completed successfully.
- Relocated release tests passed all four 845-tick approaches, in-session start switches, map key sequences, and rejection of invalid approach numbers. Both M1 971-tick replays and the M0 smoke regression also passed, including rejection of a missing native library.
- The desktop captures show the four approaches and controls. Initial straight-throttle captures on 2 and 4 reached lane markings near transitions, so drivers should steer to follow the lane. The test does not assume automated lane centering. Recognition by someone who knows the area, exact phase timings, field measurements and traffic AI remain unverified.

## Revised headings and seam checks

After starts 2–4 were realigned, all four exported straight-through drives again passed. The closest approach distances to the center were 5.30, 1.38, 2.09 and 3.72 m. No dirt surface was reported on any inbound crossing.

The scene test now casts rays over the shared widths of two South Reserve road joints, using 10 cm lateral and 5 mm longitudinal spacing. The first revision showed 10 dirt hits at z≈49.692, including (6.692,49.562). A finer 0.2 mm resample isolated a submillimeter collision gap at the change of width. After a 1 cm overlap was added at each end, the rerun reported zero misses out of 29,237 and 34,983 probes at z=49.692 and z=52.204 respectively. All M2 source, scene, 17 path and exported replay checks passed.
