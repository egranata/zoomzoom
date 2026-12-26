# M4.5 · Installed coverage inventory

The three installed sets contain every required cell under the [M3 geographic policy](../docs/geo/m3-regions.md). All 698 catalogued bands passed size and SHA-256 checks. Road connectivity, clipped approaches and station access still need review before the [M4 coverage gate](../docs/validation.md) can close.

## Reproduce

Run offline from the repository root using Python 3. The second command prints regional counts and hashes. Add `--details` to also emit JSON lines with suspect way IDs, degree-one endpoints and fuel building distances. The third command filters that output to potential ramp cuts.

```sh
python3 -B tools/m3/regions.py --check
python3 -B tools/coverage_audit.py
python3 -B tools/coverage_audit.py --details | grep '"link": true' | grep -v '"ends": \[\]'
```

The geographic check matched the frozen manifest and all 13 samples. The inventory requires matching source, terrain, catalog and band digests, consistent duplicate way records, exact agreement between each band’s physical tiles and owned catalog cells, and zero missing policy cells. All passed. The last command produced 41 ways for review.

The [independent damage test](../tests/review/m45_inventory.py) initially found a false pass when a disposable Elko pack lost a physical tile and its digests were regenerated. The audit now checks the full tile set for each band and rejects duplicates. I reran `python3 -B tests/review/m45_inventory.py`. It rejected the missing tile, a missing catalog cell, a missing band and a truncated band as expected. The original inventory counts remained unchanged.

| Installed set | Bands | Installed 250 m cells | Required cells | Missing |
|---|---:|---:|---:|---:|
| Missoula, Lolo and US 93 | 37 | 4,978 | 4,978 | 0 |
| Elko | 73 | 13,598 | 13,314 | 0 |
| Seattle | 588 | 9,072 | 43 | 0 |

- Montana includes the 2,727 city cells plus both installed US 93 strips. The inventory checks the compiled Mission and Bitterroot road records against the bands. The policy already uses a cell mask for the city. A recheck against the original Census polygons remains open.
- Elko uses WGS84 inverse distance to each cell center and the original packer's 185 m margin around the ten-mile radius. This covers the half diagonal of a cell plus projection tolerance. Extra cells include highway approaches.
- Seattle tests closed cell intersections with the archived South Lake Union polygon, checking perimeter segments and interior containment separately. The 43 cells address the neighborhood override. Citywide Seattle completeness needs separate review.

## Road and fuel leads

The audit counts each installed way ID once and excludes ways with explicit `private` or `no` on access, vehicle, motor vehicle or motorcar from its graph. It joins consecutive node IDs in both directions. Directional permissions, conditions, barriers, elevation and crossing legality require separate tests. The graph includes roads extending past cell boundaries.

| Set | Ways | Candidates | Components | Ways outside largest | Degree-one nodes | Link ways with a loose end | Fuel buildings within 30 m of service road / total |
|---|---:|---:|---:|---:|---:|---:|---:|
| Montana | 12,094 | 11,640 | 213 | 337 | 4,364 | 1 | 20 / 25 |
| Elko | 3,750 | 3,684 | 30 | 52 | 1,137 | 0 | 11 / 13 |
| Seattle | 79,794 | 74,720 | 595 | 21,437 | 25,385 | 40 | 0 / 0 |

Investigate Montana link `1541091922` at node `14029486745` and Seattle link `1067912206` at both endpoints. A degree-one node may be a legitimate dead end, a restricted connection or a clipped road. Seattle has the largest connectivity backlog. Identifying the reason for each split needs raw geometry and route checks.

Fuel proximity measures from the mean footprint vertex of each building tagged `amenity=fuel` to the nearest candidate service centerline. Seven footprints exceed the 30 m screening threshold. Seattle has no such tags on installed buildings. This leaves its access unassessed. This inventory excludes standalone POIs and runtime-generated scenery. It cannot establish whether a car can drive to a pump.

The counts describe compiled data. Accounting for every upstream drivable way, resolving disconnected components, checking driveable surfaces and auditing live providers remain open.

## Snapshot identifiers

Catalog SHA-256 values bind their band hashes. The tool also prints and checks terrain hashes.

| File | SHA-256 |
|---|---|
| game/m3/regions.json | `0a8b44ab87d47c6bf955044c04085c59184bcfdffbf57f5b12b0fea68104b3b8` |
| game/m3/pack/catalog.json | `2442b2be2c8a4428c49f21195d90bf1e3255dfbe7b7c444ecb241a1b8ecaa916` |
| game/m3/elko/catalog.json | `f3c08a0c0138b08805b125d81435b0d54f8e544c68e0267b6aff3d6979afbe0d` |
| game/m3/seattle/catalog.json | `df23dd59cb16a72a8ce62d9ef42156dfb7cbf5d7c36ca0ad1dd574ce4c299787` |
