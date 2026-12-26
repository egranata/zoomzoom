# M3.4 independent Elko review

## Source and itinerary

I used [the pinned Osmium extract](../docs/geo/m3-elko.md), verifying its SHA-256 independently of the packaged route. Node 150960267 version 44 fixes the WGS84 origin. The eastbound exit at Elburz is one-way link 14322790. It has a mapped stop at node 13981313758, 17.46 m before the junction. Way 228328337 crosses **under** both elevated carriageways. Way 316011662 continues to the unpaved Old Devils Gate Road (14360960). On the return, the westbound entrance is one-way link 14351514. I found no mapped turn restriction on these links. The simulation includes a free-terrain excursion. This check does not establish actual land access.

The initial proposed diversion exceeded chart coverage north of z = −13,250 m. I reported this and the stop requirement. The revised plan turns off the unpaved road near node 2536274939 and loops within the chart. The original road continues beyond the clipped geometry.

## Independent tests

Run from the repository root with Godot 4.5.1 and Python 3 with Pillow installed.

```sh
python3 tests/review/m3_policy.py
XDG_DATA_HOME=$(mktemp -d) .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/elburz.gd"
python3 tests/review/stream_counters.py
```

The policy regression passed all four cases, including 72 compass bearings sampled exactly 10 miles from Elko and 5 cm inside and outside. These use a Runge–Kutta direct geodesic solver independent of the implementation's inverse method.

The clearance fixture probes the ramp ends, both lanes of the underpass and part of the gravel road at half-metre intervals. It expects wheel support on the indicated surface, body clearance, at least 4.5 m separation and less than 15 cm change between successive center samples. It then forces retirement by focusing downtown and repeats after remount. Both passes together returned 3,454 good rays, minimum deck separation 5.93 m and maximum step 1.76 cm. This is a collision audit separate from the continuous drive.

The loopback fixture serves same-length damaged bytes for the required interchange chunk in a disposable cache. The expected and observed request counts were 3 at first launch, 0 during incomplete offline retry, 1 to repair the missing object and 0 in a healthy offline restart. The server log matched the attempt counter each time. The location was unavailable for both damaged launches. After repair all three chunks mounted, with three activation timings and eight completed tile timings. Disabling profiling produced no timings on the last restart.

I also ran the geometry and request tests against the updated Linux export. Both matched the source. For each of 12 ramp stops the geometry test required exactly one sign, its pole beyond the right shoulder and its STOP label facing approaching traffic. I compared all 73 packaged object sizes and digests with the catalog. Of the seven objects changed from 80521b0, removing the `stops` field from each decoded road restored the original object exactly. The extract comparison checks every stop node against the raw XML within one millimetre.

```sh
XDG_DATA_HOME=$(mktemp -d) dist/Drive --headless --fixed-fps 60 --script "$PWD/tests/review/elburz.gd"
python3 tests/review/stream_counters.py --release
```

For the direction filter I supplied `tools.m3.elko.parse` with an in-memory OSM document of three stop nodes, one unspecified, one forward and one backward. Only the first two were accepted as expected. The system Python initially lacked PyShp. I used the local PyShp package from the drive checkout to run this test.

## Drive trace

Run after preparing the XML and exporting the game. The driver and the independent trace checker use different road inputs. The checker reconstructs directed I-80 segments from the raw XML, traces the links on each side of the terrain loop, measures the deviation of the one-second samples and solves the chart boundary along each ray close to the ten-mile circle. It requires a stop before the line and checks sampled speed on the 30 mph exit.

```sh
logs="$(mktemp -d)/telemetry"
python3 tests/elko/roundtrip.py --release --logs "$logs"
python3 tests/review/roundtrip_trace.py .deps/geo/elko/map.osm "$logs"/{cold,warm,offline}.log
```

An early controller aimed the vehicle center 0.8 m before the line, leaving the nose across it. The independent check rejected the resulting 0.787 m clearance. Setting the target back to 2.8 m leaves room for the 2.07 m front half of the chassis. The test now requires 2.25 m center clearance.

The corrected release controller stopped 2.792 m short of the line in the cold trace. The highest sampled exit speed was 12.934 m/s. The four transitions appeared at simulated seconds 255, 1,319, 1,980 and 3,043. The car covered 40.097 km before the first east-side departure. Across 3,352 samples, the maximum centerline deviations on the outbound and return approaches were 3.339 and 2.899 m respectively. These checks use the first corrected cold trace, recorded before the subsequent cache-write fix. Replacing the controller's stop target in the earlier run was required for the clearance assertion to pass.

## Persistence regression

After a separate short-write test exposed an incomplete cache publication, I extended `stream_counters.py` to block the final rename by putting a nonempty directory at the expected object path under temporary player data. I expected the current drive to remain usable, a failure counter, no partially published files, an unavailable offline restart, and a nonzero preparation exit. The source run produced exactly one write failure, no residual staging file and preparation exit 1. It preserved the marker in the test directory. Removing that obstacle allowed complete preparation and offline verification.

I reran the geometry and expanded persistence fixtures against Linux pack `6a4685a7a294`. The blocked rename, repair, offline verification, stop controls and all 3,454 rays matched the source results. I also reran the stricter checker against the corrected cold trace.

This review did not independently drive the full route after the persistence change, measure rendering stalls or GPU usage, inspect stop-sign pixels, or assess real-world access to the terrain loop. One-second telemetry can miss brief excursions between samples. The independent stop check verifies a low-speed sample with clearance, while the driving harness counts the stationary physics ticks.

## Relief and abutment follow-up

I compared the Elko candidate `f1bb235812f3` with the unmodified terrain from commit `80521b0`. Use the [four 3DEP GeoTIFFs](../docs/geo/m3-elko.md) in `.deps/geo`. For this check the export was staged at `.deps/updated/Drive` and the trace was the preceding cold run on `6a4685a7a294`.

```sh
python3 tests/review/elko_grades.py game/m3/elko/terrain.bin "$logs/cold.log"
XDG_DATA_HOME=$(mktemp -d) .deps/updated/Drive --headless --fixed-fps 60 --script "$PWD/tests/review/elburz.gd"
```

The test measures distance to the original line segments for all 3,750 packaged road pieces. It bounds the support of every changed interpolation post by a grid diagonal, tightening to the actual adjacent square in close cases. The first diagonal-only bound was inconclusive by 4.2 cm. The square check confirmed an unchanged corridor at least 1.45 m beyond each modeled half-width plus 1.2 m of shoulder. The nearest modified post lies 60.68 m from a road segment. The 70 m protection applies around fit samples. All 3,352 recorded positions, including the diversion, were in unchanged terrain cells.

All 113,857 changed terrain posts moved closer to the interpolated elevation source. The table is restricted to changed posts or triangles in affected grid cells.

| Measure | Prior | Revised |
| --- | ---: | ---: |
| Median absolute elevation error | 2.238 m | 0.025 m |
| p95 absolute elevation error | 16.694 m | 9.220 m |
| Maximum absolute elevation error | 86.795 m | 83.695 m |
| p95 triangle slope, rise/run | 0.428 | 0.434 |
| Maximum slope, rise/run | 1.742 | 2.482 |
| Triangles steeper than 1:1 | 404 | 693 |

Narrower blending preserves more distant relief but increases steep off-road slopes. This check does not establish vehicle access on every hillside. The Elko candidate export `b704b2bfe89c` passed the earlier collision and sign tests. I also inspected the actual visual mesh at Elburz before and after eviction. Four full-height abutments and 410 approach panels per pass extended below terrain and left the lower carriageway clear. Three sampled fine/coarse patch boundaries each matched at 41 elevations and normals. Other overpasses and every possible level-of-detail transition were outside this visual mesh check.

## Focus and interruption checks

I reran the independent trace and terrain checks using the cold run of pack `b704b2bfe89c`. The 3,352 positions remained on unchanged terrain cells. Center clearance, sampled exit speed, crossing seconds and distance to the far edge matched the earlier figures. Peak deviations were 3.339 and 2.900 m.

```sh
python3 tests/review/roundtrip_interrupt.py
python3 tests/review/roundtrip_trace.py .deps/geo/elko/map.osm "$logs/cold.log"
python3 tests/review/elko_grades.py game/m3/elko/terrain.bin "$logs/cold.log"
```

The interruption test subclasses disposable copies of the two driving fixtures. It injects a focus-out notification and, separately, an extra 1.10 m of movement. The headless driver rejected each case as expected at tick 11. I also exercised the rendering script's event logic under the headless display. It resumed after the ordinary pause. At tick 23 I replaced the active cell's required object ID with a missing one, ran the scenery guard and sent a second focus-out notification. Despite the resulting P state, the test stopped on the missing stream with exit 1 as required.

The capture script identifies ordinary pauses through the P state, so it can also resume an Escape pause. The 1.2 m graphical threshold applies throughout a rendered run. The ordinary headless threshold remains 1 m. I left the optional `python3 tests/review/roundtrip_interrupt.py --gui` tests for a separate run to avoid stealing focus from the ongoing desktop capture. Synthetic focus events do not measure operating-system scheduling delays.
