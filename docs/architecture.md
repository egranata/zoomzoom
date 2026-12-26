# Technical decisions

## Native stack

Target Fedora Linux x86‑64 first. Ship a native executable, resource pack, extension, starter data and notices. Use a pinned stable Godot 4 release with Jolt enabled, a matching godot-cpp API, C++20 and typed GDScript. Record exact versions and checksums after the M0 compatibility test. Keep the engine unmodified.

| Component | Choice and rationale |
| --- | --- |
| Presentation | [Godot](https://godotengine.org/license/) Vulkan, start with Forward+ for lighting, profile Mobile on the integrated GPU. Typed GDScript owns menus, input mapping, cameras, audio, HUD and scene lifecycle. |
| Simulation and geometry | C++20 via [godot-cpp GDExtension](https://docs.godotengine.org/en/stable/tutorials/scripting/cpp/about_godot_cpp.html). Keep algorithms engine-independent for tests and shared use in the packer. Pass packed buffers and batches across the language boundary. |
| Physics | Built-in Jolt backend, rigid chassis and custom wheel forces. [VehicleBody3D](https://docs.godotengine.org/en/stable/classes/class_vehiclebody3d.html) documents limitations for realistic driving. Prove the custom model on a small course first. |
| Offline tooling | CMake, Ninja, GCC or Clang, CTest. [libosmium](https://docs.osmcode.org/libosmium/latest/) for OSM PBF, GDAL and PROJ for raster and coordinate conversion, GEOS for polygon repair and clipping. Keep GIS dependencies out of the shipped game. |
| Runtime data | SQLite index, Zstandard chunks, Godot HTTPRequest pool for asynchronous transfers and FileAccess for local reads. Use Godot JSON for small manifests and settings. Document a bounds-checked little-endian binary tile format. |
| Art | Blender source → glTF 2.0 GLB, Godot PBR materials, instancing and mesh LOD. Use original vehicle meshes, procedural variants, and reviewed [Poly Haven CC0 assets](https://polyhaven.com/license) for suitable surfaces and nature. Bundle assets at build time. |

This combination provides native rendering, an editor and an established physics backend while sharing C++ between import and runtime. The main costs are extension compatibility and maintaining a custom handling model. A custom renderer would add work before the reference drives could be evaluated.

## M3 integration sequence

The [M3 reference implementation](../reports/M3-start.md) uses Python for the geographic policy, deterministic feature format and offline cache tests. Freeze test vectors before integrating these rules with the native scheduler. Check the same boundary classifications, ownership and canonical payload hashes in both implementations. Never run Python or storage operations inside the physics tick.

Separate the geographic chart from the curated override set. A trip follows the generator’s coverage, regardless of the menu start. Record applicable override hashes per feature. Never choose an entire mixed tile’s content using only the vehicle location. Keep one active snapshot while switching between downloaded, generated and enhanced areas.

The source adapter accepts locally prepared files and direct public downloads. Keep GIS dependencies in the offline preparation tool or a separate worker process. Distribute compact regional chunks as an optional acceleration path. Loopback is the reproducible transport test. It cannot establish public-source performance. Publishing a mirror is optional.

## Suggested ownership and interfaces

| Path | Owns |
| --- | --- |
| `game/` | Godot project, main-thread adapters, UI, scenes, materials and accessibility |
| `native/core/` | Units, IDs, pack reader, tile builder, vehicle force model, traffic logic, environment and tests |
| `native/extension/` | Physics queries, body integration, scheduling, mesh upload, runtime metrics |
| `tools/pack/` | CLI importer, coverage validation, source reports, catalogs and patch application |
| `content/` | Vehicle definitions, source art, presets, asset registry, attribution and world patches |
| `tests/` | Synthetic maps, small licensed real fixtures, drive scripts, telemetry baselines and visual references |

- A pack manifest names the region, projection, origin, vertical datum, version, coverage, source digests, chunk table, attribution and generator compatibility. Export spawn and map coordinates in both geographic and regional form. Keep one immutable snapshot active per trip.
- A tile request carries snapshot, grid ID, LOD and priority. A tile result contains local vertex/index buffers, collision surfaces with material IDs, instances, lane ports, controls and bounds. Reject mismatched epochs. Keep separate queues for downloads, disk, CPU builds and main-thread commits. Follow [Godot thread safety guidance](https://docs.godotengine.org/en/stable/tutorials/performance/thread_safe_apis.html). Workers never mutate the active scene.
- Use fixed 60 Hz physics with interpolated rendering. Sample driver commands once per tick. Cast below each wheel, compute spring and damping loads, slip ratio and slip angle, cap combined longitudinal and lateral forces by available grip, and apply at contacts. Guard low-speed divisions. Integrate wheel speed, drivetrain, brakes, drag and rolling resistance. Airborne wheels exert no road force. Log contact material, slip, normal load and tire force. Increase substeps only after measuring instability.
- AI planners run at staggered lower rates with physical motion every tick nearby. Use a spatial index and bounded active population. Keep lane plans and signal clocks independent of rendered tiles. Far traffic can be statistical. No player lane constraints.
- Rebase near 1 km from origin at a physics boundary. Shift bodies, scenery, cameras, particles and pending transforms together, preserve velocities and reset interpolation. Store global coordinates in doubles. Test using [Godot precision guidance](https://docs.godotengine.org/en/stable/tutorials/physics/large_world_coordinates.html). Save files never depend on the current floating origin.

## Performance and visuals

Observed host is Fedora 45 Cinnamon, Ryzen AI 9 HX PRO 370, Radeon 890M integrated graphics and about 86 GiB visible RAM. Mesa Vulkan packages are present. Use the [M2.5 desktop timings](../reports/M25.md) as a local comparison. Repeat measurements on each M3 route.

- Aim for 1080p at 60 fps, with 1600×900 or scaled rendering as a fallback. Initial release floor is 30 fps at 900p in dense traffic at night in rain. Report median, p95, p99 and worst frame times. Aim for p95 ≤ 16.7 ms on the standard dry drive and ≤ 33.3 ms on the fallback stress drive. Investigate every streaming hitch over 50 ms.
- Start with ≤ 2 ms main-thread tile work per frame and ≤ 8 GiB process resident memory. Measure shared GPU memory separately. Limit worker concurrency, pool props, instance repeated assets by spatial cell, use mipmaps, impostors, occlusion and distance fades. Reduce shadow range, reflections, density and render scale before shortening safety coverage.
- Author hero cars with separate wheels, steering, suspension travel, lamp meshes, glass and plausible visible interiors. Require coherent scale, paint roughness, panel gaps and clean silhouettes at chase distance. Inspect wheel contact and LOD transitions in motion. Reuse lower-detail variants for traffic. Favor readable lane paint, believable asphalt edges, distant ridges and local architecture over expensive reflections.

## Distribution gate

The project uses [Apache 2.0](../LICENSE) for original code and documentation. Keep [third-party terms](../THIRD_PARTY.md) separate. Maintain a registry of origin URL, author, version, license, modifications, checksum and notice text for every dependency, asset, audio clip and data layer. Block unreviewed or nonredistributable inputs. Ship engine and dependency notices. Review linked library obligations and package matching source or relinking materials where required.

Display © OpenStreetMap contributors with a link to the [copyright and ODbL page](https://www.openstreetmap.org/copyright) in map UI and credits. Follow [OSMF attribution guidance](https://osmfoundation.org/wiki/Licence/Attribution_Guidelines). Keep OSM-derived databases identifiable, distribute applicable derivatives under ODbL and offer the corresponding machine-readable database with the release. Review combined layers and generated outputs separately before publication. Verify rights per elevation, boundary and land-cover product. Never apply the code license indiscriminately to data.
