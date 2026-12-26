# Proving the drive works

Treat these as two equally important release tests. A beautiful still image cannot demonstrate either one. Record the source snapshot, build, settings, vehicle, seed and input log alongside each run. Keep a fixed reference pack and review changes to it explicitly.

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
