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

## M3 · Prove continuous highway generation

Implement the catalog, local HTTP test server, download scheduling, disk cache, background generation, safe tile activation, LODs, rebasing and offline preparation. Build the Elko disk and margins. Include ramps, grade separations, shoulders and desert terrain. Add telemetry and failure injection before tuning.

**Exit** when the [highway drive](validation.md) passes with a cold cache against the test origin and again offline. Show stable memory on repeated passes and graceful behavior for missing data. Record bytes, generation throughput and peak storage. This is the first playable geography prototype.

## M4 · Expand to the complete launch map

Process the Missoula polygon and all Elko coverage. Build the scenario picker, map spawn, preview, pack manager, pinning, snapshot updates and resume. Implement regional kits, vegetation exclusions, waterways, lots and fuel station access. Check high-priority gaps manually. Publish test chunks to an authorized distribution origin when available.

**Exit** when coverage audits pass, both regions support arbitrary road starts, a fresh exported client streams beyond the starter area from the distribution origin and a prepared region works disconnected. If hosting is pending, continue gameplay work and keep the online gate open.

## M5 · Share the road

Implement directional lanes, turn permissions, signal conflicts, stop logic, following, passing where permitted, merging, queues and collision handoff. Add adjustable density, traffic toggle and recovery from blocked lanes. Test following the rules and deliberately ignoring them.

**Exit** when the full Missoula traffic tests and Elko merge tests pass. No scripted enforcement, persistent junction deadlocks in ordinary flows or visible spawn overlaps.

## M6 · Complete the garage and trip systems

Add the rally sedan and coupe, garage comparisons, detailed meshes, engine and surface audio, fuel simulation, stations, damage, towing and repair. Persist settings and trip state. Validate every combination of the three gameplay switches.

**Exit** when all cars meet calibration targets and are distinguishable in blind driving trials. Demonstrate depletion, refueling, disabled player and AI vehicles and recovery in both regions.

## M7 · Drive through changing conditions

Implement time controls, sky, lights, material wetness, rain, visibility, tire response and adaptive AI. Finish regional art, shadows, reflective markings, ambient sound and camera polish. Profile the full stress scene early in this milestone.

**Exit** when both drives pass during daylight, night and a transition into rain. Verify grip changes with measurements, legibility from both views and acceptable frame times.

## M8 · Release candidate

Run the complete validation matrix. Tune streaming and graphics presets on the target machine. Test clean install, offline mode, corrupted cache repair, upgrade and rollback. Review all distribution notices, data offers, attribution and asset provenance. Provide a short player guide, known geographic inaccuracies, actual coverage, storage estimates, build instructions and pack hosting procedure.

**Exit** when a fresh user can launch the packaged native game, choose either region and any car, complete both reference drives, restart offline and recover from an interrupted update. Publish measured limits and remaining cosmetic issues. Missing collision, broken verified approaches, repeatable crashes or missing redistribution rights block release.
