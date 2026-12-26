# M3.7 independent review

I used Godot 4.5.1 on Linux, the Python source reader, independent synthetic geometry, disposable caches and direct public data outside the curated sets. These tests exercise the implementation from service responses through the launcher and the car. The menu test drives with the game controls. Its missing-tile test injects a known velocity on a named road to isolate the safety margin.

## Reproduction

Run from a bootstrapped checkout with Python 3 and Pillow. The adjacent test uses a fixed public vector revision which the provider may eventually remove. The cache and driving tests contact the live providers. The control cancellation case can also start an online worker. Check process status, the final failure counts and any Godot script errors.

```bash
set -eu
python3 tests/review/m37_source.py -v
python3 tests/review/m37_source.py --adjacent
python3 tests/review/m37_cache.py
gd(){
  timeout 120 .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/$1.gd" -- "${@:2}"
}
export XDG_DATA_HOME=$(mktemp -d)
gd m37_menu --menu controls
export XDG_DATA_HOME=$(mktemp -d)
gd m37_menu --menu live
gd m37_menu --menu --offline-cache replay
gd m37_mesh
gd m37_district
gd selector 1280 720
gd split_menu --menu
```

## Outcomes

| Test | Expected | Observed |
| --- | --- | --- |
| Source fixtures | Reject invalid geometry, partial responses, exhausted budgets and stale or untrustworthy evidence | 12 passed. Includes exact compressed payload accounting, unreported stream lengths, identical DEM borders, an obscured strip, a shifted strip, a transverse crossing, a light median, repeated parking stripes, roof planes and simulated aerial timeout. |
| Direct border | Both sides own corresponding roads with less than half a metre centerline discrepancy | Boise 14/2903/5981 and 14/2904/5981, OpenFreeMap revision 20261220_080001_pt. 199,437 and 87,256 payload bytes. All 25 crossing classes agreed. The largest difference was 0.318 m using a nominal 1,770 m tile width. |
| Direct source job | Obtain dated imagery and playable geometry. Repeat with Python unavailable and zero network calls | 2025 Boise imagery. 8 requests, 2,434,160 bytes, 11,821 ms acquisition and 566 ms build. A fresh process with an empty executable search path had zero attempts, 23 ms cache read, 560 ms build and identical asphalt triangle bytes. |
| Damaged cache | Refuse unavailable data without mixing revisions | An unknown revision, a missing neighbor, a nonnumeric size and a one-bit payload change all failed closed offline. All damage used a private temporary directory. |
| Mesh assertions | Upward normals, exterior glazing, consistent grades, unchanged road collision after adding markings, bounded builds | Passed with an asymmetric stripe and a planar slope, including sample points on shared tile limits. A tiny memory budget rejected a tile even without buildings. |
| District assertions | Predict further with speed and latency. Require diagonal coverage. Cancel delayed work after a turn and retain nearby data under pressure | Passed. An obsolete worker returning a late error consumed its 300-byte allowance without publishing a tile or an error. Two slots retained the current and next tiles while retiring the distant one. A roadless tile did not launch a second load. |
| Pointer and keyboard sequence | Reject invalid inputs and stale launches, preserve opt-in, hold the car at a failed start, return from cancellation | Passed. Blank, out-of-range and nonfinite coordinates and unsuitable limits stayed in the menu. A stale start after switching to the track was ignored. The disconnected retry left the car stationary. Escape during loading returned to the menu. |
| Driver and controls | Grounded drive, quality changes without collider replacement, offline guard and return | Live and restarted cars drove 18.29 m on asphalt. Three F2 changes preserved collision nodes. A separate eastbound approach on East Garrison Road started 25 m before the missing tile at 37 m/s. The game paused on pavement 6.689 m before the edge at 36.71 m/s. Arrow retry held position, Escape returned to the menu, and the offline process made zero source attempts. |
| Launcher regression | Existing starts and split menu remain usable | 22 selector cases and the split menu sequence across four viewport sizes passed. |

## Integration rerun

After building the Linux export I also ran `python3 tests/review/m37_cache.py --export`. Cold acquisition used 8 requests and 2,434,160 bytes in 11,177 ms. Build time was 587 ms. A disconnected process read the cached scene in 31 ms and rebuilt it in 726 ms with the same road collision and zero source attempts. This separate fixture deliberately damages its cache after verifying the restart.

I repeated the source and menu suite after the road prediction, decoration and automatic range changes.

- At 40 m/s northbound, an eastern crossing 550 m to the side and 45 m ahead caused the adjacent tile to appear in the work list. Removing the crossing from the border index removed that candidate. The delayed detour and two-slot pressure tests still passed. This checks prioritization by geometry. It does not prove routing or legal reachability.
- A synthetic stripe centered between darker lanes produced a median. The resulting 1.30 m decorative strip preserved every asphalt collision vertex.
- Simulating 20 frames per second for two sampling windows reduced automatic reach from 500 m to 400 m. The accelerated headless drive increased it from 500 m to 570 m. F2 switched street furniture and detail together to 210 m, 950 m and back to automatic. All collision nodes survived. This checks policy response, not GPU throughput.
- Repeated control validation, pause and resume, the 37 m/s missing-neighbor approach, 22 selector cases and split-menu checks passed with no Godot script errors.

After the final switch and explanatory text changes, I reran the source `gd m37_menu --menu controls` check with a fresh temporary user directory. Both switches changed and restored their state on pointer clicks, downloads defaulted to off, all instruction lines were visible and the label did not intersect the start button. The input, cancellation and blocked retry checks again reported zero failures. This final layout check was headless at 1280 × 720.

I reran `gd m37_district` headless after the accounting change. Four independent cases covered closing while a worker waited for cancellation, closing after it finished but before processing, removing the district from the tree while it ran, and closing after normal processing. The worker returned a successful tile and reported 315 bytes over three attempts. The two waiting workers wrote their counters only after receiving cancellation. Starting from 50 bytes and two attempts, every case ended at exactly 365 bytes, five attempts and 635 bytes remaining after repeated closure. Only normal processing mounted the tile. No stale mesh, cost or statistics appeared in the other cases. This verifies draining a worker before diagnostics. A live district that continues processing can schedule new work afterward.

For the final focus change I inspected the fixture diff. The 5.5 s wait occurs only before graphical launch. The full drive still requires crossing by 25 m, reaching 30 m/s, at most a 1 m step, and no air or dirt samples after the initial settling period. I ran `dist/Drive --headless --fixed-fps 60 --script "$PWD/tests/live_drive.gd" -- --menu --offline-cache boise` with `XDG_DATA_HOME` pointing at a disposable copy of the prepared Boise route. It passed at 587.47 m, 32.05 m/s peak, 0.534 m maximum step and zero air, dirt, source calls or source bytes. Repeating with a temporary copy of the fixture that sets `paused=true` immediately after incrementing `steps` to 90 produced the expected exit code 1 and `FAIL Drive lost focus`. This simulated a non-scenery pause in headless mode. I did not change actual desktop focus or test graphical timing.

## Failures found and rerun

1. A zero-length segment and a line exactly on the positive tile edge both generated roads. Malformed paths could begin with LineTo or use an invalid ClosePath. The source fixtures now reject them and confirm ownership on the opposite edge.
2. Black masked pixels counted as strong road-edge contrast. Null dates prevented using valid neighboring Boise imagery. Sampling now rejects the black strip, and the imagery request locks to dated records. A positive line offset originally appeared on the opposite side of an eastbound road. Vertical crossing samples also began at the wrong end of the segment. The asymmetric mesh and vertical image tests pass after correction.
3. The first mesh failed to compile on inferred curb and shoulder types. In a disposable copy with explicit types, asphalt and paint normals pointed down, windows faced inward 9 cm behind the wall, and a one-byte budget accepted 2,553,600 estimated bytes when the tile had no buildings. The corrected production mesh passed all three regressions.
4. A valid tile with no start road scheduled a duplicate load immediately after mounting. The corrected scheduler holds that failure. The coordinate fallback also accessed missing dictionary fields on both a live drive and a replay. The revised origin makes the fallback work in both processes.
5. The original cancellation path recorded zero in-flight attempts. A rerun counted a ninth attempt during a cancelled neighboring fetch, with 65,536 bytes reserved in addition to the 2,434,160 verified start payload bytes. This reserve is an allowance, not a measured network payload.

## Limits

The 25 crossings are vector comparisons. They do not establish collision continuity on every road. The missing-tile test establishes a paused guard, not a braking simulation. Synthetic feature checks do not quantify photographic accuracy across regions. Independent review did not establish long-run memory stability, GPU frame pacing, arbitrary global coverage, complete interchange topology, source availability guarantees, or full cross-state travel. The implementer's drive and graphical tests have separate scope.
