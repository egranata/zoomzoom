# M3 independent closeout checks

I reviewed [the acceptance matrix](../docs/validation.md) against the working tree and ran independent Godot 4.5.1 headless checks from source. This review separates collision coverage, vehicle travel, repeatability and frame performance.

## Failures and retests

- With the downloaded Jackpot guide and 111 generated tiles, offline access to installed I-80 chunks initially failed. My first failing focus was near (2941, −4122). Roughly 19.86 km of the installed leg then showed dirt. A control profile populated with SHA-verified Elko regional files eliminated the gap. After the launcher fix I repeated the scan on a fresh copy without those extra files. Both loaders reported zero network requests and every sampled position had collision. Pinned Seattle and Montana launches still worked after restarting offline.
- Separate road and terrain raycasts at (77152.05, −41885.14) found asphalt 1.239 m below terrain. At (83581.55, −101243.5) the deficit was 0.558 m. Although the elevation grids agreed at shared edges, the road quads at (91308.87, −124224.8) and (86193.70, −106509.6) dropped 0.383 m and 0.446 m respectively over 5 cm of forward travel. After smoothing and clipping the road mesh to ground triangles, the same four approaches had at least 0.1046 m road clearance. The largest 5 cm change was 0.0104 m along a slope.
- Dirt hits dropped from 2,380 to 154 of 189,815 centerline rays. **Two remaining gaps are mapped tunnels.** I decoded the cached vector payloads with the game's vector reader. The longest dirt spans measured 51.27 m near (76930.48, −41646.46) and 30.60 m near (80760.30, −57267.52). Features 6741474722 and 6741474882 in cells (2965, 6130) and (2967, 6121) are paved trunk roads with `brunnel=tunnel` and layer −1. The source adapter omits them. At those probe locations, the nearest imported road center is 25.50 m and 14.46 m away. Terrain still supports the vehicle. These checks do not establish continuous asphalt or tunnel support.

## Final observations

| Operation | Expected and observed |
| --- | --- |
| Full corridor | I moved the paused streaming focus along all 1,143 GPS points, sampling at intervals of at most 1 m with the car excluded from raycasts. Over 189.234 km all 189,815 probes hit collision. The largest adjacent height change was 0.192 m near (91408.8, −124362.9). All 111 generated tiles mounted, at most five at once. Nine origin shifts occurred. |
| Shared edges and projection | All 7,280 elevation pairs along 112 neighboring edges matched exactly before and after filtering. Tile corner and midpoint projection round trips were within 5 cm. |
| Synthetic geometry | The implementation's ridge fixture measured 1,682 triangles with 0.050 mm maximum center error. My additional worker test covered opposite directions, both diagonals, near-tangent and edge-aligned pavement. The 20,538 faces had zero overhang and at most 0.217 mm vertical error. Published meshes and collision faces matched. |
| Reload and eviction | Ten out-and-back sweeps through eleven real US-93 cells near Jackpot produced 210 probe visits and 153 mounts with identical geometry hashes and collision heights within 1 cm. Each sweep ended with three tiles and 14,208,300 bytes of accounted scenery. The peak was five resident tiles. RSS rose during warmup and ranged from 769,748 to 770,160 KiB over sweeps six to ten. No network attempts occurred. |
| Failure handling | A half-length payload and then a correctly hashed but incompatible snapshot for cell (2972, 6083) both blocked publication. The prior cell remained available with a stationary vehicle and retry and menu controls. Restoring the original index allowed a retry with revision 20261220_080001_pt and zero requests. |
| Offline Boise | From a separate two-tile photo cache, the GPS drive covered 587.65 m at up to 32.05 m/s, with no network calls, pauses, air or dirt frames. The earlier 13-tile synthetic route, origin recovery, mesh check and 8,214 chart assertions also passed. |

For the most recent 64 mounts in the ten-sweep run, worker build p50/p95/p99 was 100/148/191 ms. Main-thread activation was 24.73/34.26/43.90 ms. These forced loads ran alongside other tests. They exceed the initial 2 ms main-thread tile-work target in [the architecture notes](../docs/architecture.md). They cannot establish native frame rate.

## Reproduction

Run from the repository root in Bash. JACKPOT_PROFILE is a data directory prepared by the [Elko to Jackpot instructions](long-drives.md) with the guide and 111 vector tiles. BOISE_PROFILE contains the photographic Boise tiles (2903, 5981) and (2903, 5982). Only use fresh copies. The failure fixture intentionally changes files.

```bash
review_closeout() {
    local script="$1"
    shift
    timeout 240 .deps/godot --headless --fixed-fps 60 --path game \
        --script "$PWD/tests/$script.gd" -- --menu --offline-cache "$@"
}
for test in closeout_path closeout_contacts closeout_edges closeout_failure; do
    export XDG_DATA_HOME=$(mktemp -d)
    cp -r "${JACKPOT_PROFILE:?}/." "$XDG_DATA_HOME/"
    touch "$XDG_DATA_HOME/closeout-review"
    review_closeout "review/$test"
done
export XDG_DATA_HOME=$(mktemp -d)
cp -r "$JACKPOT_PROFILE/." "$XDG_DATA_HOME/"
review_closeout review/closeout_repeat --extended
for test in m3_pavement review/closeout_pavement review/m37_mesh review/m39_chart; do
    XDG_DATA_HOME=$(mktemp -d) .deps/godot --headless --path game --script "$PWD/tests/$test.gd"
done
export XDG_DATA_HOME=$(mktemp -d)
cp -r "${BOISE_PROFILE:?}/." "$XDG_DATA_HOME/"
review_closeout live_drive --gps boise
```

For the older launch, synthetic and recovery tests I reused the commands in [the cache review](review-drive-cache.md) and [the long-trip review](review-long.md). The centerline regression thresholds in closeout_path flag missing hits, unavailable cells, new requests, abrupt changes above 0.4 m, dirt above 0.1% or dirt runs longer than 60 m. These thresholds track the known route and do not certify roadway accuracy.

## Scope and outstanding gates

- The centerline and reload tests position a paused fixture and intentionally force loads. The separate continuous harness follows the path with steering, throttle and brakes. It automatically retries scenery holds and records air and dirt ticks. Its headless mode suppresses main visual updates. Successful arrival alone cannot establish stall-free rendering.
- I reviewed tests/m3_render.py and tests/m35_drive.gd and exercised the Seattle measurement path headlessly with the generated Seattle route and `--fixed-fps 10 --measure-render` in their respective engine and game arguments. It produced 1,205 intervals over 813.73 m with zero rough samples and requests. The graphical harness uses accelerated 960×540 sampling. I did not measure display performance or GPU memory.
- The [prior interstate audit](review-m35-interstate.md) covers source continuity and a route survey. It does not prove a continuous Missoula–Seattle drive. The separate [Elko](M34.md) and [boundary](M35.md) reports cover their own routes. I did not repeat every cold, warm and pinned boundary drive three times in the current export, verify every imported way or run a one-hour performance test. The ten US-93 reloads cover memory stability at those probes only.

## I-80 baseline trace audit

I reviewed the first export logs separately from the new route scans, using only recorded telemetry from the baseline reported in [M3 closeout](M3-closeout.md). With LOGS set to the folder containing cold.log, warm.log and offline.log, I ran the following read-only checks.

```bash
python3 tests/review/closeout_trace.py "$LOGS"
python3 tests/review/roundtrip_trace.py .deps/geo/elko/map.osm "$LOGS"/{cold,warm,offline}.log
```

**The first run failed exact trace equality.** Every cold and warm sample matched. Offline differed in 910 of 3,352 one-second records. The first difference at tick 146,340 was +0.000003815 m/s westbound at (894.617, −1893.080), with identical position. The first position difference appeared at tick 147,060. Peak speed difference was 0.247793 m/s.

The largest horizontal difference was 0.566622 m at tick 200,820. Of that, 0.566554 m lay along the travel direction. I estimated direction using the line between the neighboring cold samples. Across all recorded samples the largest estimated lateral displacement was 0.061061 m, and the largest elevation difference was 0.017080 m. Offline reached the finish one physics tick earlier. Its final odometer differed by 4.28 mm.

All three logs recorded the same 23 landmarks, 1,978 terrain ticks, 0 wheel misses, 0 failed chunk loads, 59 mounts and 56 retirements. Maximum per-tick step was 0.554811 m and worst tracking error was 3.348106 m on every pass. The only sampled residency difference was at startup, with ten resident tiles offline versus eleven cold and warm. The geodesic audit independently returned the same four crossing seconds (255, 1319, 1980, 3043), 40.097 km to the far boundary and 2.792 m center clearance at the stop for each trace.

The logs show small differences in vehicle progression without evidence of a collision interruption or a changed route. The cause of the divergence remains undetermined. One-second samples cannot establish the exact simulation tick at which the internal physics states first diverged. The comparison does not relax the original exact-equality requirement.
