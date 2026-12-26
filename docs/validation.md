# Proving the drive works

Test all three regions with the same driving and safety standards. Record which paths were actually driven. Record the source snapshot, build, settings, vehicle, seed and input log alongside each run. Keep a fixed reference pack and review changes to it explicitly.

## Missoula, Montana · Brooks Street and South Reserve Street

1. Before generation, build an evidence sheet for each approach. Record street names, approach bearings, road widths, lane counts and movements, medians, stop lines, control type, nearby building masses and the mountain skyline. Attach permitted sources, dates and uncertainties. Check against independent public references where available. Never use the generated graph as its own ground truth.
2. Start two blocks back. Follow the road through the junction, repeat from the other approaches, exercise each legal turn, then take a side street and return. Check that a driver can anticipate turns from signs and paint. Compare fixed camera captures with the sheet. Ask a person familiar with the area to identify the junction without map labels.
3. Require all verified connections and restrictions to agree with the sheet. Automated probes follow every allowed lane path without crossing a curb or median. A traffic car must stop before its line on red, clear the intersection on green and yield on conflicting turns. Check for blocked exits and conflicting protected greens.
4. Run a red and cross a shoulder with the player. Record any feedback. The game allows both maneuvers. Drive back onto pavement and continue without a mission reset.

## East of Elko, Nevada · highway

1. Freeze both a western eastbound start and a separate eastbound start just east of town on modern I‑80. Record reference mileages, visible ridges, interchanges, grades, ramps, bridge levels and median breaks. Check both directions.
2. From the western start, drive east for at least 30 km without a loading screen on prepared data. At 75 mph this takes about 15 minutes. Include an exit, a legal return and a detour onto accessible unpaved terrain. Ensure traffic on the opposing carriageway stays separated.
3. Watch the horizon as well as the pavement. Check that distant relief agrees with the elevation source, terrain does not swallow bridges, and guardrails, paint, shadows and vegetation remain stable across tile boundaries. Log any unintended wheel lift, missing collider or discontinuity.
4. Repeat offline after restarting. Compare tile digests and landmark positions. Require zero network requests for covered data. Turn back at speed to exercise eviction and reverse travel.

## M3 boundary and offline acceptance

| Run | Required evidence |
| --- | --- |
| Missoula / Lolo | Start in the current set. Cross north toward Polson and south beyond Lolo toward Hamilton, each time continuing at least through the next generated junction. Turn back, cross in reverse and verify each curated feature returns exactly once. Log the farthest verified location in each direction. |
| Elko | Start outside the western disk edge and continue past the eastern edge, extending the 30 km minimum as necessary. Verify the curated disk against independent geodesic samples. Return via an interchange and include an off-road diversion. |
| Seattle | Select South Lake Union. Drive into generated Seattle, return from a different direction and cross a mixed tile near the neighborhood edge. Inspect street alignment, water, elevated streets, building ownership and recognizable reference features. |
| Interstate scale test | Plan Missoula to Seattle via I-90. Check cross-state inputs, route graph continuity, projection changes, source gaps and estimated storage. Test representative segments. A hypothetical route or collection of segments does not demonstrate a full drive. |

For each required boundary drive, start with an empty disposable source and derived cache against the test origin, repeat warm, then prepare, pin, restart and drive offline. Count attempted requests as well as downloaded bytes. Require zero offline requests. Log transfer bytes, generated tiles per second, p50/p95/p99 build and activation time, peak disk, resident tiles, RAM and GPU usage. Run at least three out-and-back passes. Compare like-for-like locations after warmup to detect retained resources. Record driver-visible stalls, unexpected resets, rebase distances and seam errors.

Test an unavailable next chunk, truncated response, changed snapshot and exhausted disk. The car must remain on verified collision. Show retry and return-to-menu options, then recover without mixing snapshots. Verify attribution and enhancement removal. Test the direct public-source acquisition path separately from loopback so local test success cannot mask a dependency on a private server.

## Automated checks and failure tests

Run corruption and low-space cases only in isolated disposable cache directories.

| Area | Test and pass condition |
| --- | --- |
| Coverage | Intersect requested polygons with the tile index. No unexplained gaps. Account for every imported drivable way as built or explicitly reviewed. Check disconnected components, clipped ramps, fuel access and road ends. Sample downtown, suburban, hillside, industrial, river crossing and highway starts. |
| Geometry | Synthetic skewed junction, divided road, roundabout, switchback, bridge over road and shared tile corners. Require matching IDs, no false connections, seam steps below 1 cm and projection round trips within 5 cm. These measure internal consistency, not source accuracy. |
| Reproducibility | Rebuild a fixed fixture with one and several workers on the same build. Require identical canonical geometry digests. Changing one input invalidates dependent tiles and leaves unrelated tiles intact. Verify placement stability across LOD changes. |
| Streaming | Test a 20 Mbps link at 100 ms latency, interrupted transfers, corrupt bytes, full disk, missing neighbors and a sudden U-turn. Measure stall distance and adapt prefetch. Never expose a missing collider. In a forced outage require a safe pause or uninterrupted cached play. |
| Cache | Verify zero chunk downloads on a warm unchanged trip, persistence of pinned areas under pressure, atomic recovery after interrupted writes and rollback to a prior pack. Compare geometry independently of traffic and weather. |
| Physics | On flat dry pavement target 0–60 times within 10%, top speeds within 5% and steady fuel economy within 10% of [vehicle targets](driving.md). Compare matched 60–0 tests on dry and wet asphalt. Wet stopping distance must increase. Check idle, hill starts, reversing and airborne landings. |
| Traffic | Run a 30-minute seeded flow. Inspect conflicting movements, red-light stops, queue discharge, cut-ins, merges and disabled cars. No overlapping spawns or simultaneous conflicting protected movements. Confirm player violations trigger no score, warning or punishment. |
| Options | Test all eight combinations of traffic, damage and unlimited fuel. Toggle mid-trip and reload. Check damage off still permits collision, limited gas still depletes without damage, and traffic off leaves signals working. |
| Performance | Run cold and warm passes plus a one-hour loop with traffic and changing conditions. Capture frame percentiles, RAM, GPU memory, cache hits, network bytes, queue depth, rebase events and tile latency against [budgets](architecture.md). No unbounded growth after warmup. |

Keep a smoke suite per change, full map audits per pack build and native visual/performance runs per release candidate. Attach an exact spawn, heading, seed, time, weather, settings and recent input history to each reported defect. Compare physics using tolerances across hardware.
