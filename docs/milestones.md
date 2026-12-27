# Implementation milestones

Proceed in order for a single implementer. Keep a runnable build after each gate. Track the build ID, commands, data snapshot, measurements, captures and known gaps in a milestone report. Do not mark an untested gate complete. Estimate calendar time after measuring the first real tile and car.

## M0 · Prove the native toolchain and data path

- Pin Godot, godot-cpp, compiler and data libraries. Create the directories in [architecture](architecture.md). Document clean build, test, pack, run and export commands. Provide a headless test entry point.
- Load a C++ extension, simulate a Jolt body, render a lit textured mesh and export a Linux build. Record GPU, Vulkan driver, renderer and baseline frame times on the desktop.
- Obtain sample PBF and elevation for both regions. Generate source inventories, inspect coverage, license and likely hosting size. Freeze scenario centers, boundaries and reference sheets. Keep large downloads outside source control.

**Exit** when a clean build runs outside the editor, tests pass, and a CLI probe can print real road tags and elevation for each start. Record unresolved source gaps.

## M1 · Make one car enjoyable

Build a synthetic track with an intersection, grade, curb, banked bend, dirt shoulder and obstacle. Implement the compact, keyboard assists, automatic gearbox, chase and overhead cameras, speedometer, pause and recovery. Add fixed-tick input recording and wheel telemetry.

**Exit** when a keyboard user can hold a lane, take a tight turn, stop, reverse, climb a grade and rejoin from dirt. Pass the compact calibration tests. Track down instability before adding more cars.

## M2 · Drive the first real street

Implement the regional packer, projection round trips, road graph, lane connectors, terrain and deterministic tile builder. Build a small Brooks and Reserve neighborhood with markings, signals, sidewalks, building masses and distant terrain. Add a map diagnostic showing inferred values, collision and allowed movements. Store reviewed fixes in the patch layer.

**Exit** when all verified approaches and turns are drivable, signal heads match movements, and the Missoula geometry checks pass from the chase camera. AI checks follow in M5.

## M2.5 · Recognize Missoula and Lolo

Verify Brooks and Reserve in the chase camera, extend the same treatment along US 93 through Lolo, then bring in the city and downtown. Check real landmarks, the Clark Fork crossing, signs and road continuity in both directions. See the [playable build and evidence](../reports/M25.md) and [independent review](../reports/review-m25.md). Local recognition and performance feedback guide later refinements.

## M3 · Prove continuous scenery generation

The [Montana checkpoint](../reports/M3-drive.md) implements the first two playable extensions. The full milestone remains open.

Build one road and terrain generator with optional local improvements. Crossing a curated boundary must never trigger a reset, menu, loading screen or change of scale. M2.5 already streams meshes from one packaged district. M3 must also acquire missing geography, generate and cache reusable tiles, and demonstrate travel beyond that district.

| Curated set | Generated surroundings | Driving demonstration |
| --- | --- | --- |
| Existing Missoula and Lolo | US 93 north toward Polson and south toward Hamilton, plus connecting roads | Leave each end of the existing pack, turn around and re-enter. Check the junction, landmark overrides and lane continuity. |
| Elko, Nevada | Every location outside the 10 statute mile disk, including highway margins | Drive modern I-80 across both boundaries. Use a ramp, rejoin and return. |
| South Lake Union, Seattle | The rest of Seattle and the approach from the east | Enter and leave the neighborhood from generated Seattle. Verify dense streets, structures, waterfront and grade separation. |

### M3.0 · Define the shared scenery contract

Freeze the three [curation footprints](geo/m3-regions.md). Separate availability, geographic coordinates, tile ownership and curation eligibility. See the [initial implementation and open gates](../reports/M3-start.md). Generate a canonical baseline everywhere and apply reviewed feature changes by stable ID and expected source version. Preserve existing Missoula work. A single tile may contain both curated and generated features. Test exact boundaries, negative grid indices, overlaps, stale overrides and deterministic regeneration. Demonstrate removal of an enhancement without removing the base road or building.

### M3.1 · Acquire and cache geography

Build a versioned catalog from redistributable public vectors, elevation and land cover. Support local imports and direct public-source preparation with reusable regional downloads. Prefer smaller indexed extracts when available. A local HTTP test origin supplies reproducible chunks and failure cases. Optional prepared mirrors must not require operating a game service. Instrument transfers, queue depth, storage and generation time before tuning. Test verified atomic writes, offline cache hits, corruption repair, low space and pinned data.

### M3.2 · Generate the regional baseline

Build source adapters, real-world road topology, grade-separated decks, intersection geometry, terrain and regional assets. Generate samples without overrides in each region before authoring local details. Compare them with independent map and photo references. Streets, heights and businesses keep evidence and confidence markers. Require stable seams across independently built tiles.

### M3.3 · Stream while driving

Connect background scheduling to the native game. Predict reachable branches and off-road travel, prioritize collision, support multiple levels of detail, cancel stale jobs, rebase coordinates and bound memory. Retain safe pavement until the replacement is ready. Inject lag, outages and abrupt U-turns. Replace the M2.5 edge reset on supported extensions with continuous travel and a recoverable stop for missing coverage.

### M3.4 · Validate Elko at highway speed

See the [playable Elko checkpoint](../reports/M3-elko.md) and [continuous Elburz round trip](../reports/M34.md) for evidence and limitations. Curate the disk around the frozen Elko center. Model interchanges, divided carriageways, shoulders, desert vegetation and surrounding relief. Offer eastbound starts west and just east of town via the menu. Generate margins through complete interchanges, extending as far as the test requires. Complete the [I-80 drive](validation.md) against the cold test origin and after an offline restart.

### M3.5 · Cross all three boundaries

Migrate Missoula and Lolo enhancements without losing custom models. Exercise both US 93 extensions. Author South Lake Union using the [scenery guide](scenery-agent.md), with the rest of Seattle generated. Expose the three working sets only through the startup selector. Verify transitions in both directions. Plan a Missoula–Seattle I-90 trip through Idaho and Washington. Outside the two curated endpoints, generate its geography from source. Record required inputs, continuity checks and partial runs separately from a completed end-to-end drive.

### M3.6 · Prepare trips and prove repeatability

Support route and area preparation with coverage and byte estimates, pinning, budget controls, explicit refresh and rollback. Confirm that the tested route and alternate exits survive a disconnected restart. Compare cold, warm and offline passes, including failure injection. Publish measured limitations and obtain independent review for each increment. Keep each approved increment in its own commit.

[Implementation and measurements](../reports/M36.md) cover preset routes and areas in the shipped catalogs, with [independent review](../reports/review-m36.md). M3.10 implements the GPS proposal below.

#### Proposal · GPS navigation

Let the driver enter a waypoint by street address, place name or latitude and longitude. Resolve text to coordinates using the prepared region’s search index, offer a choice for ambiguous matches and preview the destination on the map. Explain invalid coordinates, missing coverage and unreachable destinations. Offer to prepare missing scenery before departure.

Route from the vehicle to a reachable road near the confirmed waypoint, respecting one-way streets and turn restrictions. Show the route, next maneuver, distance to the turn and remaining driving distance. Update guidance as the car moves, recalculate after a missed turn, and support arrival, cancellation and changing the waypoint. Once M5 traffic exists, add an estimated arrival time that updates with observed delays.

Test offline lookup and guidance after a restart, duplicate place names, a waypoint beyond coverage, a detour across a tile boundary and arrival from either direction. Defer traffic-based ETA validation until M5.

### M3.7 · Generate scenery on demand from raw public data

As a driver approaches an unprepared area, predict reachable roads and off-road directions using speed, measured acquisition and build times, and a safety margin. With online access enabled, fetch the smallest available public vector, elevation and land-cover inputs. Verify source versions, attribution and coverage, generate tiles in background workers, and cache both inputs and reusable results within the driver's transfer, memory and disk budgets. Reuse the M3.6 preparation pipeline. Require no manual preprocessing or dedicated game server. If a regional download exceeds the available budget, show the estimate and wait for a budget change or cancellation. Cancel obsolete work after a detour.

Generate exterior detail at runtime for arbitrary areas, including places without authored assets. Fetch redistributable, georeferenced aerial imagery under the same cache and budget rules. Align it to the road graph and building footprints. Use visible evidence for roof shapes, colors, road edges, medians, lane markings, shoulders, crosswalks and parking layouts. Reject obscured, stale or misaligned observations, avoid baking cars or shadows into the scene and preserve verified road connectivity. Infer unseen façades from mapped use, height and regional materials. Generate no interiors. Fall back to vectors and procedural materials when suitable imagery is unavailable.

Use one visual standard across regions. Preserve mapped geometry, grades and collision at every quality setting. Use measured heights and licensed material references where available, then deterministic regional estimates for missing detail. Mark inferred features and avoid inventing business identities. Spend the rendering budget on visible nearby façades, street furniture and vegetation. Simplify distant features and refine them smoothly on approach. Offer automatic and fixed quality settings. Speed changes the lookahead distance. Authored landmarks remain optional overlays on the same baseline.

Prove this on an unprepared route starting with an empty cache and direct public sources. Include a high-speed approach, an unexpected turn, a slow or unavailable source and a disconnected repeat. Measure distance ahead, bytes, build time, frame stalls and peak memory. Stop safely on verified pavement and offer retry or return if generation falls behind. Test an arbitrary area outside the three working sets, both with aerial imagery and with it unavailable. Compare matching street-level views in Missoula, Elko and Seattle with enhancements disabled and enabled. Check that changing quality or crossing a boundary preserves alignment and collision.

[Runtime implementation and measurements](../reports/M37.md) and [independent review](../reports/review-m37.md) cover a coordinate start, direct provider requests, runtime generation, a Boise boundary drive, two offline repeats per imagery setting and street-level comparisons. M3.9 connects generated tiles to the authored sets. Photographic fidelity varies by data source.

### M3.8 · Start from a location

Use one location format for typed addresses, coordinates, suggested drives, recents and saved places. Prefer installed coverage and find an appropriate nearby road. Generate and cache new areas with permission. Keep settings and offline maps available. [Results](../reports/M38.md).

### M3.9 · Cross coverage boundaries

Predict and prepare missing surroundings while driving. Join generated roads and terrain to installed coverage, preserve vehicle state in both directions and repeat disconnected. Guard the car when the next area cannot be loaded. [Results](../reports/M39.md).

### M3.10 · Navigate to a second location

Implement the GPS proposal above with the same location picker. Show route, maneuver and distance, support cancellation, arrival and rerouting, and use route information for scenery prefetch. Traffic-based ETA stays in M5. [Local GPS implementation and coverage](../reports/M310.md) and [independent review](../reports/review-m310.md).

[Whole-drive GPS preparation](../reports/drive-cache.md) extends M3.10 to cache missing scenery along the route before departure. Verify the full route after routing, protect active downloads and stream the scenery from disk during the drive. [Independent review](../reports/review-drive-cache.md).

[Long drives](../reports/long-drives.md) remove the 50 km extension limit from generated drives, rebase the physics origin while moving and follow a road corridor through uncached terrain. [Independent review](../reports/review-long.md) includes the Elko to Jackpot route.

**M3 exit** requires all three sets in a playable export, both Montana extensions, the Elko highway run and the Seattle boundary drives in the [validation matrix](validation.md). Show repeatable offline generation, zero network use on prepared drives, stable memory over repeated passes, safe handling of missing data and measured network, generation and storage costs. The hypothetical interstate drive is a scale test. Mark full-route support only after actually driving it.

[M3 driving results](../reports/M3-closeout.md) and [independent review](../reports/review-closeout.md) cover the regional loops, offline US-93 generation and remaining limitations. See [Elko to Jackpot](../reports/continuous.md) for the end-to-end driving test. Tunnel pavement and scenery activation stalls remain open. I-90 has source and projection checks only.

## M4 · Expand coverage and trip management

Expand tested starts and arbitrary road selection across the three sets, add saved trips, map previews and a pack manager, and refine local vegetation, waterways, lots and fuel station access. Improve the public-source importer and optional mirrors. Review unresolved data gaps and high-priority landmarks.

**M4.1 · [Saved trips](../reports/saved-trips.md)**. Save a completed GPS preview with its starting pose, destination, driving directions and verified scenery. Reopen it after a disconnected restart or remove it while retaining data shared with other offline drives.

**M4.2 · [Interactive map previews](../reports/map-previews.md)**. Inspect the remaining drive, pan and zoom, pick a destination on the GPS map and preview saved trips before starting. Preserve offline behavior and the active drive until the driver confirms replacement.

**M4.3 · [Scenery pack manager](../reports/pack-manager.md)**. Show storage across regions, rollback copies and saved trips. Check pinned files offline, retain shared objects and let the driver reclaim unprotected storage. See [independent review](../reports/review-pack43.md).

**M4.4 · [Generated scenery and station access](../reports/generated-scenery.md)**. Place regional vegetation, follow water boundaries and channels, and add drivable parking bays and fuel forecourts using public map data. Preserve road routing and offline trip pins. See [independent review](../reports/review-m44.md).

**M4.5 · [Offline street selection](../reports/street-starts.md)**. Start or set GPS using a named road in any installed region. Exercise street launches, bridge decks and remote starts after a disconnected restart. Verify the [coverage inventory](../reports/coverage-inventory.md) against the compiled tiles. Track connectivity gaps and fuel access separately. See [independent review](../reports/review-m45.md).

**M4.6 · [Reconnect the Eastside and open fuel forecourts](../reports/regional-links.md)**. Restore the SR 520 crossing, route across Lake Washington and validate access to all seven flagged canopies. See the [ramp trace](../reports/ramp-review.md), [fuel checks](../reports/forecourts.md) and [independent review](../reports/review-m46.md).

**M4.6b · [Short ramp repairs](../reports/ramp-review.md)**. Restore twelve more ramp endpoints across six drives and check adjacent and overhead roads for obstructions. See the [independent review](../reports/review-m46b.md).

**M4.6c · [Stacked interchanges](../reports/regional-links.md)**. Reconnect three more ramps at Roanoke and I-90/I-405. Compare the surrounding lanes with the prior map in the [independent review](../reports/review-m46c.md).

**M4.6d · [Tunnel and boundary connections](../reports/regional-links.md)**. Follow the remaining ramp endpoints to public roads or signed private limits, add the underground merges and correct the [363 clearance flags](../reports/seattle-clearance.md). The new Seattle base requires a fresh offline pin. See the [independent review](../reports/review-m46d.md).

**Exit** when all three regions pass coverage audits, an exported client can prepare and extend trips from supported sources without a dedicated game server, and prepared areas work disconnected. Check snapshot migration and rollback on an existing installation.

## M5 · Share the road

Implement directional lanes, turn permissions, signal conflicts, stop logic, following, passing where permitted, merging, queues and collision handoff. Add adjustable density, traffic toggle and recovery from blocked lanes. Test following the rules and deliberately ignoring them.

Estimate arrival in the GPS preview and directions. Use the selected density and nearby simulated queues, and preserve guidance for saved routes that predate speed data. See the [independent traffic review](../reports/review-m5.md).

**Exit** when the full Missoula traffic tests and Elko merge tests pass. No scripted enforcement, persistent junction deadlocks in ordinary flows or visible spawn overlaps.

## M5.5 · Living streets

Add animated sidewalk pedestrians, marked crossings, walk indications and yielding drivers. Use available sidewalk and crossing data in prepared and generated scenery. Keep clear of motorways and unsafe or uncertain routes. Let the player disable pedestrians before and during a drive.

**Exit** when walkers cross on eligible phases, cars yield, conflict scenarios resolve without physical pedestrian impacts, and toggling or leaving a drive clears its actors. See the [independent pedestrian review](../reports/review-m55.md). Human review follows this milestone.

## M6 · Complete the garage and trip systems

Add the rally sedan and coupe, garage comparisons, detailed meshes, engine and surface audio, fuel simulation, stations, damage, towing and repair. Persist settings and trip state. Validate every combination of the three gameplay switches.

**Exit** when all cars meet calibration targets and are distinguishable in blind driving trials. Demonstrate depletion, refueling, disabled player and AI vehicles and recovery in all three regions.

[M6 implementation and human review guide](../reports/M6.md) · [Independent checkpoint review](../reports/review-m66.md). Human identification and listening remain open.

## M7 · Drive through changing conditions

Implement time controls, sky, lights, material wetness, rain, visibility, tire response and adaptive AI. Finish regional art, shadows, reflective markings, ambient sound and camera polish. Profile the full stress scene early in this milestone.

**Exit** when all reference drives pass during daylight, night and a transition into rain. Verify grip changes with measurements, legibility from both views and acceptable frame times.

[M7 implementation, measurements and review](../reports/M7.md) covers M7.0–M7.8. The automated regional drives and short GPU samples passed. Human driving and listening checks remain open.

## M8 · Release candidate

Run the complete validation matrix. Tune streaming and graphics presets on the target machine. Test clean install, offline mode, corrupted cache repair, upgrade and rollback. Review all distribution notices, data offers, attribution and asset provenance. Provide a short player guide, known geographic inaccuracies, actual coverage, storage estimates, build instructions and pack hosting procedure.

**Exit** when a fresh user can launch the packaged native game, choose any of the three regions and any car, complete the reference drives, restart offline and recover from an interrupted update. Publish measured limits and remaining cosmetic issues. Missing collision, broken verified approaches, repeatable crashes or missing redistribution rights block release.
