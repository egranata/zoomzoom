# M3 playable checkpoint · Elko, Nevada

Start `./drive.sh`, click **Elko, NV**, then choose one of four starting points. **I-80 eastbound** starts west of town. **I-80 westbound** approaches from the east. **East of Elko** heads into the hills. **Downtown Elko** starts on East Idaho Street near North 5th Street.

![Elko overview and start choices](scenery/elko.png)

## Coverage and behavior

The [Elko source and build instructions](../docs/geo/m3-elko.md) cover the ten-mile disk and the two I-80 approaches. The coverage circle on the menu marks the disk. The bright line follows the interstate beyond it. The game uses a single projection across the region. It constructs road, building and vegetation geometry as you drive, using the same verified source cache as Montana. It retains the surrounding elevation raster and coarse horizon. The packaged version works without a server. Run `tools/m3/prepare.sh --elko` to populate all 73 grid objects in advance, then `tools/m3/prepare.sh --elko --offline-cache` to check the cache. The complete grid payload totals 5,624,015 bytes, excluding the terrain, textures, catalog and filesystem overhead.

The renderer includes 14 interchange destination signs, 12 ramp stop signs, 17 speed-change signs, separately modeled carriageways, bridge approaches, shoulders, graded tracks and a desert ground material with instanced sagebrush. It uses real elevation samples and mapped streets and structures. The downtown material and sign choices are interpretations. The water mask colors the ground, and the region has no modeled water physics. Beyond mapped roads the player can explore the available terrain and press B to return. The roads end beyond the tested approaches. The game does not fetch new US regions on demand.

![Eastbound on I-80 in the Linux release](scenery/i80.png)

## Validation

The test car used binary throttle, brake and steering inputs with a target of 29–30 m/s. Starting at each highway approach, it completed the drive to within 15 m of the opposite endpoint. The eastbound test ended 14.82 m from the endpoint and westbound 14.88 m. Both stayed in coverage and recorded zero off-pavement ticks after settling. The controller follows the mapped route without testing obedience to traffic rules.

The [independent review](review-elko.md) checked both directions, including all 34 ramp ways, grade-separated crossings, actual exit and entrance drives, switching scenery, disk-cache recovery, and Montana regressions. The [isolated renderer checks](../tests/elko/README.md) include additional wheel and grade checks. Source builds and the Linux pack were both exercised. The shared DEM generator also reproduced Montana's terrain byte for byte.

With a cold cache the eastbound test fetched 31 objects totaling 3,752,519 bytes and retired 28. Worker decoding totaled 157 ms. The server-off repetition hit all 31 cached objects, read zero source bytes, spent 128 ms decoding and matched the previous endpoint and maximum lateral deviation. Five cycles through the four starts returned to the same 383 nodes and three mounted chunks. Headless debug static allocation varied by 656 bytes around 299.88 MB at the end of each cycle.

For performance, 1,500 rendered frames at 1920×1080 on the Radeon 890M covered 614 m at the east-of-town start. With fixed simulation steps and vsync disabled, the first draw took 2.98 seconds. Median, p95, p99 and maximum frame intervals were 3.60, 5.24, 10.54 and 20.95 ms. This short dry-weather sample does not characterize the entire route. Accelerated headless runs produced an intermittent Jolt job-capacity warning. Real-time frame pacing through dense streets, GPU memory and the one-hour stress drive remain open.

### Reproduce

Run after preparing the [local reference data](../docs/geo/m3-elko.md). The transport test creates a temporary cache and a loopback-only HTTP server, drives east once, shuts the server down and drives the same route in strict offline mode.

```sh
python3 tests/elko/transport.py
.deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/m3_highway.gd" -- --elko --approach 2
.deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/elko/residency.gd" -- --elko --approach 1
dist/Drive --disable-vsync --fixed-fps 60 --resolution 1920x1080 --script "$PWD/tests/elko/frames.gd" -- --elko --approach 3 "$PWD/.deps/geo/elko/elko.json"
```

### Open gates

The original approach runs, exit and entrance were separate drives. The [M3.4 round trip](M34.md) follows them with a continuous drive through Elburz and back. The wider M3 plan also includes Seattle, general geographic acquisition, rebasing, native disk limits and performance under adverse conditions.

### Downtown streetscape update

![East Idaho Street facing North 5th Street](scenery/downtown.png)

The downtown renderer uses mapped footprints and road proximity to orient signs, glazed doors, pilasters and fabric awnings. Concrete joints follow the street grid near the center. Upper windows have blinds and the glass simulates a changing skyline as the camera moves. The reflected buildings, finishes and generic storefront signs on unnamed buildings are artistic estimates. They do not identify actual tenants. The original building footprints still determine collisions.

The screenshot shows approach 4 in the source project with Godot 4.5.1 Forward+ on a Radeon 890M. The same view before the change showed bare ground and repeating dark panes. The visual check covered the spawn view, without a field survey or a full-route performance comparison.
