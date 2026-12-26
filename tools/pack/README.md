# Missoula M2 pack

From the repository root, reproduce the frozen input using the [M0 source guide](../../docs/geo/README.md). The XML extract's SHA-256 must match the [inventory](../../docs/geo/inventory.json) to reproduce this snapshot.

```sh
python3 tools/pack/pack.py
python3 tools/pack/test_pack.py
```

The Python standard library suffices. Use `--input`, `--patches` and `--output` to test another snapshot without replacing the reference pack. [game/missoula.json](../../game/missoula.json) is a machine-readable derived database, © OpenStreetMap contributors, distributed under the [Open Database License 1.0](https://www.openstreetmap.org/copyright). Keep this attribution, license and database offer with releases. These data come from the Montana extract from Geofabrik dated 2026-12-24.

## Geometry

- Anchor WGS84 node 7579296340 at [0,0]. Each horizontal point is [x east, z south] in meters. Multiply longitude difference by `origin.east_per_degree` and negative latitude difference by `origin.north_per_degree`. These scales come from WGS84 ellipsoid radii at the origin. Divide by the same values to invert. Round projected points to millimeters. This first-order approximation suits the small M2 area only. The terrain import supplies heights separately.
- The core extends 600 m in each cardinal direction. Include 100 m extra on each side and one more segment at road ends. A road must have at least one vertex inside the sample. Footprints and parking retain complete closed OSM ways with the repeated closing point removed. Building heights come from tagged meters, levels at 3.4 m, or type defaults. Multipolygon courtyards, isolated crossings of the box without any in-bounds nodes and transitions to neighboring packs are outside this slice.
- The 250 m grid has half-open cells keyed by floor(x / 250), floor(z / 250). Each tile's arrays contain indices into the named global tables. The first point owns the complete feature. Draw owners once. `overlap` lists borrowed indices based on bounding boxes plus road and sidewalk width. Resolve these for partial loading and deduplicate by table and index. All tiles ship in one small JSON file at M2.
- No individual trees were mapped in the sample. Fixed-seed placements prefer street frontages. They exclude the central 36 m radius, pavement plus 3.75 m, buildings and mapped parking plus 2 m, and other trunks within 9 m.

## Junction diagnostics and corrections

Road IDs and node IDs are strings. Each road retains effective tags, its forward and backward travel counts, total lanes including shared turn lanes, and estimated width. `estimates` lists inferred fields, `inferred` flags estimated or corrected lane counts, and `diagnostics.patched` lists reviewed changes. Widths are class assumptions, including 3.5 m per arterial lane. Junctions reference shared OSM nodes. A signal within 12 m marks the junction as signalized. This is a proximity heuristic.

Each connector identifies the junction, source and destination way, direction relative to the way, zero-based lane from the driver's left and sampled cubic path. The 16 central incoming lanes use turn slots from OSM. A separate right turn from southwest Brooks follows slip way 361929225 from lane 3 of way 1379416930. Preserve all four approaching lanes on the continuing main road. The only in-area restriction relation (16238516) allows just the right from 1201690199 into 1201690203. Other local connections are geometric estimates intended for review. They do not establish verified legal routes, signal phases or right-of-way rules.

[patches.json](patches.json) records the original way version, expected source tags, replacement fields and rationale. A stale or missing patch target aborts the build. Way 1379416931 lists three forward lanes but four turn slots, and its upstream continuation has four forward lanes. The patch keeps four and retains the original tags as `source_tags`. Verify against current field evidence before widening the region. The tests check stale-patch rejection, local chart round trips, byte-identical regeneration, unique tile ownership, connector lane bounds and the southwest slip split.
