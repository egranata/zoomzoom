# M3 driving and offline checks

The [continuous Elko to Jackpot test](continuous.md) uses steering, throttle and brake from downtown through GPS arrival. [Independent review](review-closeout.md) checks the full corridor with physics rays, repeated tile retirement and regeneration, and missing inputs. The [original preparation run](long-drives.md) records the public-provider path and download costs.

## Defects corrected

- GPS could verify the generated section yet stop as soon as I-80 needed a new regional band. Location starts now read verified installed bands when offline. Explicit prepared-only launches still enforce the pinned snapshot, and a configured remote origin remains off limits offline.
- Wide road triangles could pass below terrain ridges. Road overhangs at tile edges could also project a false ledge onto a neighbouring tile. The generator now clips motorway, trunk and primary surfaces and paint to the terrain grid, including each diagonal. A separable elevation filter attenuates local spikes while preserving identical borders between independently generated tiles. Cached raw data needs no migration.
- The synthetic ridge test checks interiors of 1,682 pavement triangles. Maximum vertical error was 0.050 mm with no tile overhang. Along the 189.23 km route, all 189,815 rays hit collision. Dirt samples fell from 2,380 to 154. Two remaining stretches of roughly 51 and 31 m correspond to mapped tunnels. The surface generator omits tunnels and the car crosses terrain there. Short losses of wheel contact are still possible.

## Regional regression

Seattle crossed Denny Way at two streets 100 m apart. Both Montana loops and Seattle returned on all three passes with identical sampled trajectories and zero rough ticks. All warm and offline drives made zero requests.

The **strict I-80 repeatability test failed on the first run**. All three passes completed 98.03 km with 1,978 off-road ticks, no wheel misses, identical landmark positions and verified cache digests. The independent geodesic audit passed on all three logs, including all four boundary crossings and the Elburz stop. Cold and warm traces were identical. In the offline trace the first difference at tick 146,340 was a speed difference of 0.0000038 m/s with identical position. Of 3,352 one-second samples, 910 differed, with maximum position and speed differences of 0.567 m and 0.248 m/s. The exact-equality assertion remains in place.

The Linux export at `c0b912a` ran the unchanged installed-region scenarios while the runtime generator was being fixed. These tests use a disposable loopback origin, then a warm restart and a separate pinned offline restart. The preparation step can fetch additional bands before the server shuts down. Cache sizes below count binary objects at pass end. Timings are p50 / p95 / p99 in milliseconds. Generation rates include time driving between activations. Elko RSS is the running high-water mark for child processes.

| Route and pass | Requests | Received B | Cache B | Built / peak tiles | Tiles/s | Build ms | Mount ms | Peak RSS MiB |
| --- | ---: | ---: | ---: | ---: | ---: | --- | --- | ---: |
| Mission cold | 3 | 200163 | 200163 | 200 / 69 | 12.15 | 0.54 / 2.69 / 4.29 | 3.67 / 12.40 / 12.40 | 876 |
| Mission warm | 0 | 0 | 200163 | 199 / 69 | 12.05 | 0.65 / 3.74 / 5.53 | 4.83 / 17.55 / 17.55 | 877 |
| Mission offline | 0 | 0 | 1462414 | 200 / 69 | 12.86 | 0.50 / 2.49 / 4.07 | 4.38 / 14.38 / 14.38 | 880 |
| Bitterroot cold | 3 | 88214 | 88214 | 81 / 41 | 18.35 | 0.32 / 2.96 / 3.37 | 2.92 / 5.32 / 5.32 | 868 |
| Bitterroot warm | 0 | 0 | 88214 | 80 / 41 | 16.88 | 0.47 / 4.11 / 5.21 | 3.71 / 5.36 / 5.36 | 863 |
| Bitterroot offline | 0 | 0 | 1713856 | 80 / 41 | 16.56 | 0.50 / 3.98 / 5.47 | 3.88 / 5.21 / 5.21 | 863 |
| Seattle cold | 16 | 1220190 | 1220190 | 83 / 83 | 10.42 | 7.06 / 16.40 / 19.23 | 10.55 / 32.02 / 32.02 | 705 |
| Seattle warm | 0 | 0 | 1220190 | 83 / 83 | 10.56 | 7.41 / 14.69 / 17.31 | 14.96 / 28.57 / 28.57 | 706 |
| Seattle offline | 0 | 0 | 3193959 | 83 / 83 | 10.59 | 7.38 / 14.60 / 20.10 | 14.60 / 32.12 / 32.12 | 705 |
| I-80 cold | 31 | 3752831 | 3752831 | 2977 / 95 | 19.05 | 0.73 / 1.34 / 3.07 | 16.71 / 58.60 / 95.96 | 636 |
| I-80 warm | 0 | 0 | 3752831 | 2977 / 95 | 16.00 | 0.89 / 1.50 / 3.07 | 20.47 / 67.89 / 92.24 | 636 |
| I-80 offline | 0 | 0 | 4570756 | 2977 / 95 | 18.65 | 0.77 / 1.34 / 2.85 | 17.73 / 71.53 / 106.98 | 636 |

## Rendered samples

The Linux export used local scenery at 960×540 with vsync disabled, six physics steps per rendered frame and other checks running concurrently. The timer measures elapsed wall time between process frames. These accelerated runs measure render workload and include stalls. They cannot predict real-time frame pacing on a player's machine. The Bitterroot outlier needs investigation. See [the earlier rendered Elko run](M34.md) for the longer highway test.

| Route | Frames | Video memory MiB | Frame ms p50 / p95 / p99 | Worst ms |
| --- | ---: | ---: | --- | ---: |
| Seattle | 1205 | 536.2 | 11.64 / 16.62 / 20.10 | 91.53 |
| Mission | 4181 | 513.1 | 5.81 / 8.28 / 11.74 | 28.01 |
| Bitterroot | 1115 | 504.2 | 5.76 / 7.77 / 9.62 | 473.14 |

## Other checks and limits

- Five repeated Montana spawn cycles finished with 1,201 nodes each, 55 mounts and 55 retirements. Release static memory counters returned zero, so use RSS and retained geometry for memory evidence.
- Missing, truncated and mismatched Elko chunks stopped the car. A failed retry kept it stationary and the menu stayed available. Restoring data and launching offline succeeded. The cache suite exercised budget exhaustion, interrupted writes, rollback and pinned-only reads.
- The I-90 survey reproduced 756.639 km of source geometry from 667 ways. All 37 strip joins matched. Regeneration was byte-identical and conflicting data or missing elevation inputs were rejected. A continuous Missoula to Seattle drive remains untested.
- These checks cover specific itineraries. Street-by-street accuracy, visual fidelity and real-time performance remain outside this evidence. Synchronous scenery activation can still exceed the frame budget.

## Reproduce

Use a built checkout. The survey also needs the [frozen interstate inputs](review-m35-interstate.md). The continuous and independent reports describe separate profiles for public inputs.

```sh
bash tools/export.sh
python3 tests/m35_drives.py
logs=$(mktemp -d)
python3 tests/elko/roundtrip.py --release --logs "$logs/i80"
python3 tests/review/roundtrip_trace.py .deps/geo/elko/map.osm "$logs"/i80/*.log
python3 tests/elko/interruptions.py --release
python3 tests/review/m36_cache.py
python3 tests/review/m35_interstate.py
XDG_DATA_HOME=$(mktemp -d) dist/Drive --headless --fixed-fps 60 --script "$PWD/tests/m3_residency.gd"
.deps/godot --headless --path game --script "$PWD/tests/m3_pavement.gd"
python3 tests/m3_render.py
```
