# M4.4 independent adversarial review

I tested generated terrain with synthetic geometry and disposable copies of pre-M4.4 caches. All final checks below passed on the Linux Godot 4.5.1 headless build.

## Commands

Run from the repository root. The two environment variables below refer to local XDG data directories with legacy world4 tiles containing verified raw vectors. I used two Boise photo tiles and ten vector tiles from Boise to Meridian. The cache test needs a fresh copy for each run.

```bash
XDG_DATA_HOME=$(mktemp -d) .deps/godot --headless --path game --script "$PWD/tests/review/m44_mesh.gd"

for profile in "$BOISE_PROFILE" "$MERIDIAN_PROFILE"; do
    for mode in 0 1; do
        export XDG_DATA_HOME=$(mktemp -d)
        cp -a "$profile/." "$XDG_DATA_HOME/"
        REVIEW_UPGRADE=$mode .deps/godot --headless --path game --script "$PWD/tests/review/m44_cache.gd" -- --offline-cache
    done
done
export XDG_DATA_HOME=$(mktemp -d)
cp -a "$BOISE_PROFILE/." "$XDG_DATA_HOME/"
.deps/godot --headless --path game --fixed-fps 60 --script "$PWD/tests/live_drive.gd" -- --menu --offline-cache boise
```

## Geometry and failures returned for repair

- The fixture uses a rolling heightfield and gives a chart the western 250 m. I expected grass to stay below puddles and lots and inside generated boundaries. Initially grass rose 2.686 m above the visible surface and six vertices escaped. I sent the reproducer to the implementer. After terrain draping and clipping changed, the highest sampled grass was 0.0179 m below the overlay, with zero escaped vertices.
- Vertical ray tests found parking collision on the lot and beside an aisle, none inside a hole or across the chart boundary. Streams and a lake with an island rendered without water collision. Underlying ground faces matched the bare fixture. The builder rejected a 10,000-byte budget.
- I raised the risk that a fuel apron could pave across a stream. After adding the guard, an intersecting stream suppressed the apron while retaining the roof. Repeated after the narrow driveway change. A separate unobstructed station had asphalt collision across the canopy and no solid building there. An adjacent shop retained its solid roof.
- The forest produced 19,734 vertices, zero in sampled road and exclusion interiors. Rebuilding produced identical faces and no foliage collision. With no mapped cover, the Great Basin fixture produced 1,968 triangles of low scrub and Boise produced none.

## Compatibility and cost

I expected identical vertices, colors and collision faces across two builds of each tile, unchanged road graphs and pinned object identities, and zero attempts or transferred bytes. All 48 builds across both modes met these conditions. With importing disabled, legacy references stayed intact. With importing enabled at zero transfer allowance, all twelve references upgraded from local inputs and were readable offline. The two photo tiles yielded six fuel records, 72 stream segments and 1,344 aisle segments. The ten vector tiles yielded 17, 478 and 3,131 respectively.

The table sums reported build milliseconds across repeated builds. Peak bytes use the game's mesh cost estimate. The baseline used the same build and digest loop on 860e9e7 before adding migration assertions.

| Mode | Four photo builds, ms | Twenty vector builds, ms | Peak bytes |
| --- | ---: | ---: | ---: |
| 860e9e7 | 1,342 | 5,652 | 52,323,000 |
| Legacy offline | 1,718 | 7,673 | 54,824,100 |
| Reimported | 2,044 | 8,894 | 56,083,800 |

Builds took longer. Concurrent work varied across runs, with an earlier upgraded run taking 1,818 and 7,451 ms. The offline Boise driving regression covered 587.65 m with no holds, airtime, dirt samples or downloads. The largest physics step was 0.535 m rounded up. The maximum reported frame was 355 ms, so smooth frame pacing remains unverified.

## Limits

These probes do not establish GPU performance, actual resident memory, visual fidelity, live server behavior, or global coverage. The cache tests exercised the worker directly, and the driving regression used legacy offline imagery. Fuel and aisle access were checked by sampling mesh collision rather than steering a vehicle through every station.

## Follow-up after clustering and parking changes

I repeated the mesh command and ran it again with `-- --no-enhancements` appended. I also reran the cache and Boise drive commands above.

- A 45-degree crossing between two 5 m service lanes left three stripe vertices inside a travel lane. The nearest was 2.268 m from its center. I sent the failing fixture to the implementer. After excluding the hosting segment from the wider clearance check and allowing for stripe width, the closest vertex was 2.538 m from center. The perpendicular crossing, merged pavement at a tile edge and chart boundary, and parking beside a narrow diagonal water polygon passed. The water polygon's bounding box contains a dry bay that still received pavement.
- Blocking all corner pump sites yielded four alternate pump islands on a long roof. Blocking their fallback positions too yielded zero. No pump vertices below 2 m entered the drive lanes.
- The synthetic district split into 40 detail and three street furniture groups. Toggling low, high, automatic, low and automatic again kept the correct distance and material layer for every group. The disabled-enhancements run hid every group. Fade was disabled in both runs. Triangle counts, estimated cost, and collision faces matched the unclustered fixture. The tests inspect node properties headlessly and cannot verify Vulkan rendering.
- The clustered legacy builds took 1,715 ms across four photo builds and 6,832 ms across twenty vector builds, peak estimated cost 54,824,100 bytes. The Boise drive repeated the 587.65 m run with zero airtime, dirt samples or requests. It had one 248 ms hold and a maximum reported frame of 149 ms. This remains a visible performance risk.
- After the final stripe clearance fix the upgraded cache suite passed again with zero transfer, identical road graphs, retained pins and deterministic geometry. The photo and vector batches took 2,079 and 8,421 ms respectively, with peak estimated cost 55,533,600 bytes.

## Final canopy fallback

After the Boise floating-roof finding I extended `pump_checks` and reran the mesh command both normally and with `-- --no-enhancements`. I cast horizontal rays 3 m above a flat forecourt through opposing column faces, then checked the distance from the pump mesh to each 5 m driveway edge. Both runs passed. Blocked roof corners left four inset columns with 0.80 m minimum clearance. Four parallel driveways now left a pair of central supports with 0.60 m clearance, superseding the previous no-support result. An asymmetric gap forced the pair 0.50 m off center, leaving 0.30 m clearance. With a fifth lane through the gap, no columns or pumps entered the lanes. The roof remained in all four cases, so a completely obstructed layout can still have a visually unsupported roof.
