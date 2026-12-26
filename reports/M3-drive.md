# M3 in progress · Montana highway drive

Run `./drive.sh` and choose **US 93**. Select **South of Lolo** for US 93 south to Hamilton. For Polson choose **West of Missoula** and take the US 93 exit at Wye from westbound I-90. The other two starts are close to the destination towns and face into them. You can also reach the extensions from the original Missoula scenery without returning to the menu.

![Highway selection screen](scenery/highway.png)

The [two source corridors](../docs/geo/m3-us93.md) extend the route network by about 155 km in the game's local projection. They include portions of the destination towns. Sweeney Creek Loop and Upper Sweeney Creek Loop are included. You can drive past the mapped footprint on the surrounding elevation mesh. Expect sparse ground beyond the last mapped features. Press **B** there to return to a recent grounded position inside the mapped area. The game records these positions at roughly 12 m intervals. Near the actual terrain limit the car stops and faces back into the terrain about 18 m from the safety boundary. Hold **R** only for a deliberate restart.

When a required strip is missing, the game pauses. Press an arrow to retry, **B** to return if a previous position is available, or Esc for the menu. A missing starting strip has no previous position.

## What the game loads

The export includes the original city, a 13,286,106-byte elevation raster, a catalog and 37 independently loadable data strips in `dist/Drive.pck` alongside the executable. Gameplay does not require network service or Python. The default origin is the bundled scenery. Generated road, tree, building and collision meshes are built locally and released at distance. The cache stores verified **source strips** under Godot's `user://m3/`, so a new session builds meshes again. The generator currently works from preprocessed OSM and USGS inputs. It cannot yet acquire arbitrary new territory from public data while driving.

- [Pack builder](../tools/m3/pack_drive.py) partitions the corridors into 4 km north-south bands. Whole roads can overlap bands and share reference counts. A building tile has one owner. At the city seam the builder includes any city features sharing a generated tile.
- [Native streamer](../game/highway_stream.gd) requests strips within 5.2 km along the north-south axis, retires beyond 7 km and verifies the size and digest before publication. Threads handle transfer and JSON decoding. The scene thread mounts indexes and prioritizes near collision. Spawn, retry and urgent local reads may wait for workers. The optional HTTP path uses a loopback server and fixed content lengths.
- [Terrain](../game/terrain_grid.gd) keeps the elevation raster in memory. Meshes vary in resolution, share edge samples and follow the car. The original city retains its existing heights. Outer ground cover is procedural. Several source attributes, including widths and building heights, are estimates.

## Reproduce

After the [source rebuild](../docs/geo/m3-us93.md), run the following from the project root to regenerate the strip catalog, menu artwork and package.

```sh
python3 -m tools.m3.pack_drive
python3 tools/m3/highway_map.py
tools/export.sh
```

To preload and verify all strips in the current game user's cache use `tools/m3/prepare.sh` and then `tools/m3/prepare.sh --offline-cache`. For an isolated loopback experiment, run `python3 tests/m3_http.py`. For interactive testing start `python3 -m http.server 8080 --bind 127.0.0.1 --directory game/m3/pack` in a separate terminal and run the following in the same shell for both launches. Stop the server between launches. Visit the same area again.

```sh
trial=$(mktemp -d)
XDG_DATA_HOME="$trial" ./drive.sh -- --origin-port 8080
XDG_DATA_HOME="$trial" ./drive.sh -- --offline-cache
```

Use a fresh cache for testing acquisitions. Warm hits bypass the origin. Strict offline mode prevents fallback to the bundled strips. Terrain and catalog still come from the package.

## Verification

```sh
python3 tests/m3_http.py
.deps/godot --headless --path game --fixed-fps 60 --script "$PWD/tests/m3_loop.gd"
.deps/godot --headless --path game --fixed-fps 60 --script "$PWD/tests/m3_residency.gd"
for start in north south; do
  .deps/godot --headless --path game --fixed-fps 60 --script "$PWD/tests/m3_highway.gd" -- --missoula --start "$start"
done
```

The loopback preload fetched 3,176,270 bytes over 37 requests. One run took 166 ms including 78 ms of worker JSON processing, with up to four active strips. The server-off pass completed with 37 cache hits and zero source bytes. Cache payload storage for this catalog is 3,176,270 bytes, excluding filesystem overhead. Oversized and corrupted responses were rejected. A truncated cached strip was refused in strict offline mode and repaired on the next bundled read. These are preload measurements, separate from rendering and physics.

The keyboard drive across the old Lolo edge and back completed twice in 8,073 ticks per run. The cold test fetched 88,222 bytes from loopback. After shutting down the server the same drive hit all three cached strips. Both runs kept the US 93 road label, stayed on asphalt and measured 0.178 m maximum lane error. Five laps switching between the four extension starts and Brooks returned to 1,199 nodes each time. Godot static memory settled at 826,931,114 bytes on laps two through five. This headless measurement excludes GPU memory and is specific to the test machine.

See the [independent review](review-m3-drive.md) for route probes and adverse cases. Graphical replays on the desktop started all four drives. Early long drives exposed an abrupt bridge grade at Wye and a signal mast in the southern travel lane. The revised overpass profile and mast clearance passed targeted car tests.

The automated outbound car tests used the actual compact with a steering controller and a 16–17 m/s target. The Hamilton run ended 14.94 m from the route endpoint and the Polson run 14.99 m away, within the 15 m stopping threshold. Both remained in coverage and recorded zero unpaved ticks after settling. These source-project runs preceded the final fixes for return travel. Each logged a Jolt job-capacity warning during parallel accelerated testing. The warning can indicate stalls. Real-time frame pacing remains unverified.

The return-lane review caught a tree in the highway and guardrails obstructing a Wye loop ramp. The catalog now excludes two old tree placements where new roads intersect them. Ramp height now follows travel along the approach, preventing a second rise where the ramp curls beneath the bridge. The reviewer cleared 79,352 swept volumes after corrections and verified the affected roads in the release. Full physical drives in the return direction remain untested.

## Remaining M3 work

Complete the other [milestone gates](../docs/milestones.md), including Elko and Seattle, broader on-demand source acquisition, general tile scheduling, native storage limits and pinning, coordinate rebasing and measured highway frame times. This Montana demonstration uses a fixed regional frame. The Python reference cache and native strip cache are separate implementations. The prototype does not yet persist generated render meshes.

## Sweeney Creek Loop follow-up

The [boundary review](review-sweeney.md) reproduced the former return to Brooks, then verified the replacement behavior in the packaged build. All 3,936 lane probes across six named pieces passed. B during a missing-strip pause prefers recent pavement within 250 m. In a forced empty offline cache, the last 135 m before the Lolo boundary may be dirt before the missing-strip pause.
