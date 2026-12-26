# Independent scenery and launch review

## Reference checks

- [Arts Missoula](https://artsmissoula.org/public-art/crossings/) describes **four** red metal X forms, a raised concrete support and stone ballast by the old railroad depot. OSM way 172098820 has a footprint centered near (3613.4, −4271.8) m in this map. Check the count, ground contact, approach from North Higgins and relationship to the depot.
- [Hunter Bay’s Toole café](https://www.hunterbay.com/pages/the-toole-ave-cafe-missoula) is at 812 Toole Avenue, suite D. OSM node 7752558349 is near (2816.35, −4622.14) m in Toole Crossing Apartments, building 822785942. The snapshot lists unit E. Use the café’s own suite D listing for signage. Check the street-level entrance, façade treatment and visibility from westbound Toole. Two other Hunter Bay records in the city pack belong to other locations.
- An independent segment intersection between the US 93 route and the 2025 TIGER place polygon for Missoula, GEOID 3050200, yielded one crossing at (−836.21, 423.69) m, 937 m along the route. A northbound approach should reach that crossing under power.

## Operations and expectations

Run from the repository root with an imported Godot project and the local map data prepared. Use a temporary XDG profile. The scripts send real Godot input events and inspect scene and physics state.

```bash
export XDG_DATA_HOME="$(mktemp -d)"
python3 tests/review/scenery_limits.py
for button in Circuit LimitsPin XXX CoffeePin Brooks BridgePin Lolo CircuitDot LimitsDot XXXDot CoffeeDot BrooksDot BridgeDot LoloDot; do
  timeout 90 .deps/godot --headless --fixed-fps 60 --path game \
    --script "$PWD/tests/review/scenery_menu.gd" -- --menu "$button" || exit 1
done
timeout 90 .deps/godot --headless --fixed-fps 60 --path game \
  --script "$PWD/tests/review/scenery_reload.gd"
timeout 90 .deps/godot --headless --fixed-fps 60 --path game \
  --script "$PWD/tests/review/scenery_places.gd"
timeout 90 .deps/godot --headless --fixed-fps 60 --path game \
  --script "$PWD/tests/review/m2_turns.gd" -- --crossings
python3 tests/review/scenery_export.py
python3 tests/review/scenery_startup.py dist
```

1. Launch without constructing a district or car behind the menu. Click outside the selector, alternate between scenery options, then double-click a start. Check button bounds, hidden stale choices, a single vehicle, correct street, direction, location and pavement. Verify the track alone loads for Circuit.
2. Drive forward from the three named starts in a relocated package. Hold R to recover and jump to Lolo then Brooks. Reject missing, misspelled and numeric start names. Verify explicit track launch.
3. Cycle between Brooks, downtown and Lolo three times. Check old nodes are freed, distant road collisions disappear, signs and lights return without duplicates and asphalt returns under the car. Trigger memory trimming twice after a shorter move and check it reclaims retained cells. Use a separate interrupted streaming test with the normal frame budget enabled.
4. Compare launch with the prior package using fresh profiles, a 30-tick direct drive at starts 1, 8 and 6 and the same headless engine options. Measure whole-process wall and CPU time including shutdown. The headless comparison cannot measure latency to the first rendered GPU frame.

## Outcomes

- Real button events selected all seven destinations after switching tabs twice. The first menu build launched one car per double-click, with each city start on asphalt. In desktop captures the original coffee viewpoint put a tree in the sightline, which I reported for correction. I also flagged the map circles as noninteractive and the numeric labels as ambiguous beside in-drive shortcuts.
- Two complete landmark passes checked the location, number and crossing directions of eight steel beams, their paired collision shapes and their line of sight from Higgins. All eight were accessible to rays. The Toole roof covered the business coordinate, two Hunter Bay sign faces had road sightlines and the unit read 812 D. All checked bodies were freed on departure to Lolo.
- Three Brooks–downtown–Lolo cycles reclaimed the old tile roots and asphalt colliders. Local signs matched across reloads. After a 900 m move I dispatched Godot’s OS memory warning and repeated the trim. Resident building tiles fell from 20 to 10 and road cells from 40 to 25, with 227 road cell evictions over the run. This isolates the reaction to a warning without exhausting actual system memory.
- The prior [M2.5 review suite](review-m25.md) now moves the tile focus along both routes and explicitly focuses each turn location. All 110,621 US 93 and 16,581 Brooks–Higgins pavement samples passed. The interrupted jumps, 31 physical turn paths, four Brooks and Reserve starts and original visual fixtures passed. The suite uses physics queries and steering operations at sample locations. It cannot prove complete coverage of every city street.

## Revision and comparison

All seven revised map dot targets passed the same double-click test. The selector now uses letters. The closer Toole and Higgins introduction cameras center their landmarks, with no tree masking the café. M kept each preview open. Holding W at the café or ↑ on Higgins for 125 ticks moved the car about 8 m on asphalt in chase view. Holding R restored the preview and C then entered overhead view. The limits sign was within 18 m of the independently measured crossing.

The revised Crossings model added a tall pine whose vertical collider counted as a ninth beam in my first height-based probe. Filtering for inclined axes resolved that test error. All eight inclined beams were visible to approach rays and all three Hunter Bay sign faces could be seen from sampled road positions. Desktop views showed a red awning, glazed entrance, furnished interior and outdoor seating. The modeled surfaces, trees and background architecture remain visibly stylized. Photographic fidelity is unverified.

### Direct launch timings in seconds

I retained a local copy of the previous release before rebuilding. Each run used a fresh profile, the same startup script and a separate process. Values include all 30 physics ticks and shutdown. OS file cache state was uncontrolled.

| Start | Previous wall | Revised wall | Previous CPU | Revised CPU |
| --- | ---: | ---: | ---: | ---: |
| 1 | 5.419 | 2.979 | 5.355 | 2.975 |
| 8 | 5.989 | 3.624 | 5.977 | 3.583 |
| 6 | 5.228 | 2.680 | 5.235 | 2.675 |

The median wall time fell by 45% in this comparison. It does not measure GPU shader compilation, first drive frame rate or sustained memory use. Base geography, elevation meshes, textures and road indexes remain loaded independently of tile eviction.

## Release sign-off

The earlier package with SHA-256 prefix `c1f18c9b` passed the M0 through M2.5 and Lolo export suite and supplied the revised launch timings above. The new named-start operation found a dirt wedge by the depot. From Crossings, 35 blank ticks followed by 225 W ticks put the car on dirt at ticks 255–260 near (3602.00, −4244.17) m as Higgins abruptly narrowed from 17.5 m to 3.5 m.

I retested after the pavement taper. The independent steering driver reached East Alder within 0.31 m of its path and spent zero ticks on dirt. All three named starts in the final relocated release stayed paved during the same launch sequence, recovered to their own starts and jumped to Lolo and Brooks. The limits approach starts 145.7 m south of the border and reaches the crossing within 6.62 m of the southbound reference at tick 618. Missing, misspelled, numeric and conflicting named starts were rejected. Explicit track launch worked.

Signed off for evaluation on `dist/Drive.pck` SHA-256 `bb405d732eb2500964a6ea392ce72055844f4dd82f2e3fd935b9505fef20126b`. The final retest targeted the changed road, named starts and track. Visual assessment used desktop captures from the implementation team. GUI input checks used the Godot headless viewport.
