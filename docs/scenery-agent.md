# Building a photographic driving location

Use this procedure for each new scenery region. Read [AGENTS.md](../AGENTS.md) and the [world pipeline](world.md) first. The working examples are [Missoula and Lolo](../tools/pack/CITY.md), [the landmark evidence](geo/local-landmarks.md) and [the runtime](../game/missoula.gd). Preserve offline play, driving behavior and the existing starts. A location is ready for evaluation when it can be recognized from a real driving approach as well as from a close view.

## M3 curation boundary

Check the [region registry](geo/m3-regions.md) before creating overrides. Missoula and Lolo share one set. Elko uses the ten-mile disk. In Seattle only South Lake Union receives curated enhancements. Use the regional generator elsewhere, including the US 93 and interstate extensions. Keep improvements to terrain, roads and general building styles reusable. Store specific corrections as evidence-backed, version-checked overrides. A mixed tile may combine generated features and individual improvements. Demonstrate that the base remains drivable with the enhancement removed. Do not let a curation boundary become a physical wall or a reason to reset the car.

## 1. Establish a reference sheet

- Name the playable boundary, approach roads, driving directions, representative intersections, characteristic terrain and a handful of recognizable stops. Work from one familiar intersection to the connecting road, then to the wider region. Inspect each phase on the desktop.
- Freeze a dated OpenStreetMap extract and a jurisdiction boundary. Track source URLs, snapshot dates, hashes, projection, licenses, object IDs and any manual overrides. Retain © OpenStreetMap contributors and [ODbL attribution and database access](https://www.openstreetmap.org/copyright). Keep original inputs separate from generated geometry.
- Use public-domain elevation and imagery or assets with an explicit right to redistribute. Missoula uses USGS 3DEP, USDA NAIP and a CC0 Poly Haven sky. See [image requests and checksums](../reports/m25/aerial.txt). Check the terms of each new source. An accessible web page alone does not grant reuse rights. Do not package screenshots of commercial maps, street views or third-party reference photos without appropriate rights.
- Obtain reference views showing the approach, primary façade and a side or detail angle where possible. Favor municipal art inventories, operator pages, architects, property galleries and locally supplied photos. Log which facts each image supports. Compare current and historical views. Record conflicts explicitly. At Hunter Bay the operator lists Suite D while the OSM node says E. We used the operator’s lettering and the mapped tenant position.
- For each hero feature, record the source way or node, coordinate frame, main axis, measured dimensions, estimated dimensions, tenant bay, roofline and camera sightlines. Separate observations from estimates. An original generated interior or estimated sign should be labeled as such in the evidence. Avoid implying that the scene is a survey or a current photograph.

## 2. Align the world and the starts

- Keep geometry in metres with Y up, X east and Z south. Convert coordinates using the region’s own origin and scales. Use floor division for negative tile indices. Never reuse the Montana scale at another latitude. Check projected anchor points against the source and round-trip them.
- Preserve lanes, medians, road widths, signals, ramps, bridges, controls, addresses and building heights where mapped. Infer missing properties deterministically by road class and neighborhood. Keep ambiguous intersections and edits in a reviewable exceptions list. Never move a road to improve a screenshot.
- Use the same terrain triangle diagonal for elevation queries, mesh and collision. Grade noisy samples near pavement, preserve valley relief, and check riverbanks and bridge abutments. Sample filtered imagery for regional cover and color. Prevent baked cars, duplicate structures or old lane markings from showing through.
- Choose starts in a legal travel lane with a clear camera, accurate heading, correct deck height and room to accelerate. Check a boundary against a polygon intersection. For a city entrance, place the car before it and label the approach. Our US 93 start is about 146 m south of the line. The green sign is illustrative.
- Add a region selector, labeled start rows and clickable markers in [launcher.gd](../game/launcher.gd). Regenerate the small vector guide using [overview.py](../tools/pack/overview.py) with that region’s bounds. Use the same transform for pins and roads. Make row, label and dot launch the same destination. Keep keyboard and replay identities stable. Initialize only the chosen world. For a new region, add its own data loader and menu dispatch in [main.gd](../game/main.gd). The existing Missoula indices are local to Missoula.

## 3. Model the hero features at street scale

1. Match the silhouette first. Trace footprint corners, façade setbacks and the orientation of the visible side. Estimate scale from a known footprint, door or story height and check perspective from two angles. Replace the generic footprint once. Keep its surrounding block intact.
2. Build depth into corners, reveals, ledges, roof caps, windows, flashing, railings, awnings and frames. Match counts and spacing before adding texture. For Crossings the source gives the long axis and roughly 6.3 m span. The photographs establish **four** paired red Xs, concrete fins, low walls, aggregate and a curb. Check the negative spaces between beams.
3. For storefronts, identify the correct bay within the whole building. Model glazing separately from the interior, with sill, mullions, door handles, a recessed counter, fixtures and furniture. Use a generated or licensed back-wall texture only where parallax is small. Keep foreground tables, posts and window frames in 3D. For Hunter Bay, compare the upper yellow bays, red cladding, dark balconies, red awnings and vertical address with the exterior reference. Check sign readability from both travel directions.
4. Paint original materials using plausible scale, roughness, reflections, subtle variation and weathering. Use sRGB color inputs, linear data maps and mipmaps. Validate under the game’s actual exposure, sun and sky. Check for floating contact shadows, glowing glass, coincident surfaces, mirrored text and repeated patterns. Keep text in separate legible sign geometry where appropriate.
5. Remove procedural trees, signs and parked cars that intersect the landmark. Keep credible street furniture and foliage where visible in photos. Use simplified physical bodies for substantial obstacles. Test impacts and clear paths along adjacent travel lanes. Keep collision and visible geometry on the same tile.
6. Frame a stationary landmark view when the travel direction hides a key feature. Do not change the lane heading to suit the camera. Show how to begin driving, restore chase view on input, and verify overhead view, pause and reset. The close-up supplements ordinary driving views.

## 4. Stream and release resources

Use [local_landmarks.gd](../game/local_landmarks.gd) for an example of local coordinates and material batches. Route all local nodes through one owner. Never attach a tile’s signs or collision to a permanent world root. Seed each feature from stable IDs or positions. Shared materials and meshes may outlive a tile.

| Layer | Current Missoula policy |
| --- | --- |
| Buildings, trees, parked cars, custom models | 250 m tiles. Build within 405 m of a start and 315 m in motion, prefetch to 1,180 m, evict beyond 1,650 m. |
| Roads and controls | 260 m cells. Load to 545 m on large jumps, 330 m in motion, prefetch to 1,360 m and keep to 1,820 m. Track overlapping references for long ways. |
| Terrain | Keep the indexed visual horizon. Create collision near the driver within 580 m of a block and remove it beyond 1,100 m. |
| Pressure | On an OS warning or less than 768 MiB available, trim road and scenery owners to 750 m for 15 s. Keep collision under the car. The source data, indexes, shared assets and visual terrain remain in memory. |

Prioritize the new focus on jumps. Clear pending work and partial offsets for evicted tiles. Remove references, detach old bodies immediately and release nodes safely. Keep world data local and reusable. This build regenerates detailed meshes after eviction. Test the costs before changing radii for a denser area.

## 5. Acceptance and handoff

- Capture an actual desktop frame at the menu, each start, a moving approach and a side view. Compare against the reference sheet for proportions, visible details, obstructions and omissions. Photograph-like fidelity is a visual judgment. Passing geometry tests alone does not establish it.
- Have a separate review agent design and execute independent operations. Include negative cell boundaries, long roads, repeated out-and-back drives, pressure during partial loads, fast location changes, clicks outside controls, double-clicks, window resizing, and relocated offline exports. Compare counts after re-entry and test for stale signs, invisible collision or missing surfaces. Resolve failures and have the reviewer rerun them.
- Record startup separately from frame timing. Use the same machine, route, renderer, resolution and flags for comparisons. Report first draw, median, p95, p99 and worst frame times. Inspect hitches and memory growth over repeated visits. OS-warning simulation verifies behavior without exhausting the host.
- Rebuild with `tools/export.sh`, keep the PCK, executable and native library together, and verify a clean copy. Include evidence, commands, screenshot paths, licensing, reproducible failures and untested cases in the handoff. Start from the [review operations](../tests/review/) and add region-specific checks.
