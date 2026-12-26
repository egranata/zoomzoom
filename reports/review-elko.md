# Independent Elko drive review

## Test design

I extracted motorways, ramps and the city node from the cached Nevada PBF. The tests trace each directed carriageway independently, then collect all touching motorway links, including links attached via other links. This avoids treating generated route coordinates as truth. A first attempt west of the current motorway crossed ways marked construction. The final trace uses the connected motorway endpoints at nodes 139666691 and 1897425702 on the west and 1369161451 and 1369161479 on the east.

These commands use the repository's local Nevada PBF, generated Elko source JSON, 3DEP rasters, osmium and Pillow. The physics harnesses can run directly against the Linux release or against the local engine by replacing `dist/Drive` with `.deps/godot --path game`. For a source cache test omit `--release`.

```bash
python3 tests/review/elko_trace.py /tmp/elko-trace.json
python3 tests/review/elko_trace.py /tmp/elko-trace.json --check
python3 tests/review/elko_cache.py --release
elko_check() {
  local script="$1"
  shift
  XDG_DATA_HOME="$(mktemp -d)" timeout 300 dist/Drive --headless --fixed-fps 60 \
    --script "$PWD/tests/review/$script.gd" -- "$@"
}
elko_check elko_scene --main /tmp/elko-trace.json
elko_check elko_scene --ramps /tmp/elko-trace.json
elko_check elko_drive --elko --approach 3 /tmp/elko-trace.json
elko_check elko_starts --menu
for check in m2_scene m25_scene lolo_scene
do
  elko_check "$check" --missoula --lolo
done
```

## Findings and retests

- I required a correctly directed edge with projected endpoints accurate to 5 mm, continuous 250 m cell coverage sampled at most 3 m apart and no isolated ramp ends. All 739 segments passed over 51.450 km eastbound, 51.552 km westbound and 34 ramp ways, 118.872 km total. All chart cells had a corresponding grid entry. I checked size and SHA-256 of all 73 chunks and sampled the 10-mile disk at 0.1° intervals, at half radius and at full radius.
- The first streamed scene reported a missing connectors key during road construction. I reported this to the implementer. Adding the empty array cleared the script error on both sweeps.
- For each span of at most 3 m, I required asphalt down the center and 0.85 m inside each edge, clear driving space between 0.26 and 1.46 m above the deck across the road width less 0.3 m on each side, and no center height jump exceeding 0.2 m plus 14% of sample spacing. Additional center rays check every segment endpoint. The tests move focus every 240 m, then allow two physics ticks for world publication.
- Cache checks run only under temporary user data. A missing or corrupted downtown grid entry should pause the launch and keep it paused after B and arrow retry. Escape must return to the selector. Warm offline launches should read no source bytes and a single corrupt chunk must be replaced exactly. The first source run missed the one-repair assertion during development. I added catalog consistency checks and per-launch statistics. Reruns showed the expected one repair and byte-identical restoration. The initial counter failure's cause was not established.
- Montana source regressions passed for Brooks and Reserve, M2.5 landmarks and 110,621 Lolo highway probes. A concurrent Brooks run produced one Jolt job-capacity warning while the tests continued.

## Linux release

Pack `ccf17df8d0a5` passed the following operations.

- Four Elko launcher selections interleaved with Montana South and Brooks trips. Each trip checked location, region-specific credits, the map, 215 ticks of acceleration on asphalt, R recovery and Escape twice. The highway HUD included route 80. Invalid approach values 0, 5, east and a missing value all exited with status 1.
- Keyboard steering covered 4.106 km across four runs. An eastbound Elko exit, a westbound entrance and grid crossings at x=4000 and z=-8000 had zero dirt ticks or unavailable positions. Maximum deviation from the OSM centerline was 0.58 m. No simulation step exceeded 0.33 m.
- Empty offline cache, prepared data, offline reuse, same-length corruption and package-backed repair passed in sequence. Warm launch read four cached objects and zero source bytes. Repair replaced one 315,372-byte object and reused the remaining three. Source and release reruns agreed.

The source sweep passed 104,993 mainline rays, 16,422 ramp rays and 39,979 clearance boxes over 498 focus updates with up to nine active chunks. Elevation residuals against independent 3DEP samples after removing the median datum offset had 95th percentiles of 2.13 m along the interstate and 3.53 m on ramps. These include interpolation and roadway grading.

Both release sweeps repeated the same sample counts without any missing chunks, surface misses, clearance conflicts or flagged height jumps. The packaged Brooks regression also passed without the earlier job warning. This headless sign-off covers sampled collision geometry, scripted drives and cache behavior. It excludes desktop image quality, frame pacing, continuous keyboard traversals of all 118.872 km, socket delivery and every side street.
