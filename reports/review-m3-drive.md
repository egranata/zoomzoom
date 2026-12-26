# Independent drive review · US 93

Run from the repository root with the cached Montana PBF, 3DEP rasters and local Godot 4.5.1. The graph fixture independently selects US 93 ways from the PBF, respects one-way tags and traces each direction separately. Returning on a different carriageway exercises geometry the outbound trace misses. The end points are Lolo to Hamilton and I-90 to Polson, with the original city between the two sections.

```sh
python3 tests/review/m3_trace.py /tmp/m3-review-trace.json
python3 tests/review/m3_graph.py /tmp/m3-review-trace.json
python3 tests/review/m3_storage.py
export XDG_DATA_HOME="$(mktemp -d)"
review_drive() {
  local script="$1"
  shift
  .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/$script.gd" -- "$@"
}
review_drive m3_chunks
review_drive m3_surface --road-only /tmp/m3-review-trace.json
review_drive m3_surface /tmp/m3-review-trace.json
review_drive m3_clearance /tmp/m3-review-trace.json
review_drive m3_drive --missoula --approach 6
review_drive m3_starts --menu
for script in m2_scene m2_turns lolo_scene m25_scene
do
  review_drive "$script" --missoula --lolo
done
```

## Road and terrain results

All 3,058 directed edge endpoints agreed within 5 mm in the local projection. Every centerline probe spaced at most 3 m apart fell in covered cells. Generated coverage and curated cells were disjoint. The first pack build failed at an overlapping prop tile (-23, -45). Following the merge fix, running tools.m3.pack_drive.build in a temporary directory reproduced all 39 files byte for byte. I found no duplicate serialized buildings, parking or trees within overlapping tiles.

I required asphalt at the center and 0.78 m to each side at intervals up to 5 m over 311.28 km. All 200,553 rays passed both on an isolated road plane and with streamed terrain. Peak loaded road cells in the streamed sweep was 46. Elevations compare engine heights plus the city datum against DEM samples at original way nodes. These differences include interpolation and resolution effects.

| Trace | Ray hits | Misses | Median absolute error m | p95 m | Maximum m |
| --- | ---: | ---: | ---: | ---: | ---: |
| Hamilton | 35,484 | 0 | 0.14 | 0.72 | 1.97 |
| Hamilton return | 35,526 | 0 | 0.13 | 0.73 | 3.39 |
| Polson | 64,299 | 0 | 0.26 | 1.31 | 3.92 |
| Polson return | 65,244 | 0 | 0.25 | 1.31 | 3.92 |

I placed the car once at z=11900 on the highway and drove by keyboard events. It crossed the former Lolo edge, reached z=12924.31, braked and reversed across the edge to z=11999.83. Over 8,073 ticks the largest step was 0.353 m rounded up, with under 0.18 m lateral error and zero dirt ticks. The map and US 93 label remained available at every check. Four GUI selections in alternating directions passed coverage, acceleration for 215 ticks on asphalt, map toggle, recovery and return to menu. Brooks and Reserve approaches, signals, seam and turn tests, Lolo turns and route collision checks and M2.5 landmark checks passed.

## Fault injection

- Five cycles of partially loaded overlapping synthetic road chunks preserved shared road collisions until their final reference was released.
- In a disposable game and data directory, jumping between south and north then back mounted eight strips and retired five. Cold reads used 459,632 bytes. Warm reads used zero source bytes even with the southern source removed. Missing and same-length damaged source without cache stayed unavailable. Both truncated and same-length damaged cache failed strict offline reads and each caused exactly one repair on the next package-backed run. No staging files remained.
- With the next strip absent and offline mode active the game paused at z=12250.066. Arrow retry with no repair left the car stationary. Restoring verified bytes in the isolated cache let the next arrow retry continue driving on asphalt.
- Independent one-byte changes to the catalog, its digest and the terrain binary each produced a warning and a runnable core start at Brooks and Reserve.

## Limits

The route-wide test moves the streaming focus in steps and casts rays. Keyboard physics covered the boundary crossing and starts. Continuous full-length driving, visual quality, socket-based acquisition and frame timing are outside this headless review.

## Collision clearance follow-up

Asphalt directly underneath the centerline can coexist with vertical obstacles. A driving contact on southern way 92495238 prompted an additional swept-volume test across the entire route. The fixture covers straight segments with overlapping oriented boxes at most 4.06 m long, from 0.26 m to 1.46 m above deck, leaving 22.5 cm on each side of the mapped width. Suspect collisions also receive a 1.85 m wide lane-center check.

Restoring only the previous pole offset function in an isolated project caught the southern pole near (-8101, 46532). The new code cleared that site and the other 28,106 southern volumes. The northern return sweep separately identified guardrails across a ramp on way 5768538 and a tree in the eastbound lane of 41855916-mission-0. Both issues reproduced using lane-centered car width. The command below narrows retests to these three ways.

```sh
review_drive m3_clearance --critical-only /tmp/m3-review-trace.json
```

After the ramp lift was constrained to the approach path and two legacy trees were excluded at pack time, all 79,352 volumes across the four traces passed. The cache and damaged-input suite passed again. The regenerated 39 files again matched the staged pack.

## Release check

The Linux pack with SHA-256 prefix `5340ec83ce91` passed the four menu launches, forward and reverse Lolo test, warm offline repetition with three hits and zero source bytes, and 1,149 volumes on the affected roads. The final command uses local source JSON only for expected route IDs and widths. The engine loads actual geography from the release. F1 passed on the previous export before the collision corrections.

```sh
export XDG_DATA_HOME="$(mktemp -d)"
release_review() {
  local script="$1"
  shift
  dist/Drive --headless --fixed-fps 60 --script "$PWD/tests/review/$script.gd" -- "$@"
}
release_review m3_starts --menu
release_review m3_drive --missoula --approach 6
release_review m3_drive --missoula --approach 6 --offline-cache
release_review m3_clearance --source-data "$PWD/game/m3" --critical-only /tmp/m3-review-trace.json
```
