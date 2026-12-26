# M3.0 scenery tile contract

The Python reference packer operates offline. The current game continues to read its existing data. These tiles describe generation inputs. Runtime mesh generation, cache consumption and switching charts while driving belong to later milestones.

## Reproduce the mixed tile

Run these commands from the repository root with Python 3 and the existing city pack.

```sh
python3 -m tools.m3.demo_tiles
python3 -m unittest tools.m3.test_tiles
python3 tests/review/m3_tiles.py
```

[demo_tiles.py](demo_tiles.py) selects two real OpenStreetMap footprints from [city.json](../../game/city.json). Tile `13,-15` owns both. Way `112540284` retains the Wilma Theatre footprint and height, with a reviewed descriptor for [the existing landmark](../../game/landmarks.gd). Way `767445672` uses an original palette chosen deterministically from its identifier. [The patch](wilma_override.json) pins the baseline record. No supplied game geometry changes.

To remove the enhancement, call `build_curated_tiles(region, features, eligibility="missoula_lolo")` with the records returned by `demo_tiles.sample()`. Omitting the patch restores both generated buildings. Suppression would instead remove the entire feature for that build. Tests check the difference.

## Inputs

- `region` is a chart descriptor. Supply a stable `id`, immutable source `snapshot` and positive integer `tile_size` in metres (default 250). Include chart origin, projection, source hashes and attribution as appropriate. The entire descriptor contributes to the keys. Exclude session state, wall clock and download history.
- `features` contains unique records with `id`, `kind`, `points`, optional `shape` and optional JSON object `attrs`. Use namespaced identities such as `osm:way:112540284`. Each point is `[x,z]` in local metres east and south. Roads and rivers are polylines. Buildings, parking and land use are polygons. Other kinds default to points for one vertex and lines for multiple vertices. Specify `shape: "polygon"` for additional filled kinds.
- Inputs use JSON types only. Keep object keys as strings, numeric types consistent and all numbers finite. Identifiers and version tokens use ASCII alphanumerics followed by alphanumerics or `_.:-`. Positive width and height attributes are numeric metres. Feature validation checks minimum geometry and nonzero area. The importer remains responsible for polygon topology and relationships.
- `build_tiles(region, features, overrides=(), *, lod=0, quality="standard", seed=0, generator="1", assets="1")` assembles a local snapshot. Supply complete relevant features across the area before clipping or filtering. Use `resolve(features, overrides)` for a sorted, detached list of records. Both are geography-independent primitives.
- For a curated import, use `build_curated_tiles(..., eligibility="missoula_lolo")` or the corresponding `elko` or `south_lake_union` key. It requires an origin with `lat`, `lon`, `east_per_degree` and `north_per_degree`. It applies [the registry](../../docs/geo/m3-regions.md) to the lexicographically first coordinate of every edited feature, before and after the edit. This anchor rule grants eligibility once per feature, including ways crossing a boundary. Other features remain generated regardless of geographic footprint. Availability and the driver's position have no role in this decision.

## Changes

Every edit carries a stable `id`, `op`, nonempty provenance string `source` and optional `reason`. For all edits except additions, `expect` is `digest(base_feature)` from the exact reviewed input. Refresh it only after reviewing changed source geometry and attributes.

| Operation | Additional payload | Effect |
| --- | --- | --- |
| `override` | `attrs` | Shallow assignment of listed attributes. Nested objects are replaced as units. |
| `replace` | `feature` | Substitute the full record, retaining its ID. Recompute coverage. |
| `suppress` | None | Remove the feature from this build. |
| `add` | `feature` | Introduce an unused ID and full geometry. |

Duplicate bases, stale records, malformed input, two edits targeting the same ID and conflicting additions raise `ValueError` before publication. There is no order-dependent correction precedence. Combine intentional changes in one reviewed record. To publish a new snapshot, replace the complete tile index atomically. A removed feature may leave an empty cell with no entry.

## Ownership and dependencies

The owner is the cell containing the smallest `(x,z)` vertex, independent of vertex rotation and travel direction. Each axis uses floor division and half-open intervals. At 250 m, x values of −250, −0.001 and 0 occupy indices −1, −1 and 0. Cell IDs are signed decimal coordinates separated by a comma. A stable feature ID survives relocation even when its owner changes.

Line coverage splits at exact rational grid intersections. Endpoints and interior intervals are covered, including crossings at mixed-direction corners. A positive width expands each subsegment's bounds by half that width. Polygon bounds include interior cells. Conservative extra references are possible, especially for concave shapes. The reference packer rejects any single feature exceeding 65,536 cells. Simplify or partition very large inputs upstream with stable part IDs.

Each output cell carries `owned` records, `refs` with `id`, `owner` and feature `digest`, sorted unique `dependencies` and applied patch digests. Read referenced features **directly from the owner's owned records** in the same snapshot. Check ID and digest before use. Never recursively resolve an owner's other references. Two cells may legally reference different records in each other. A consumer should retain one physical instance per feature ID until its last reference leaves the active set.

## Cache identity

`canonical(obj)` returns compact sorted-key UTF-8 JSON bytes. `digest(obj)` is SHA-256 in lowercase hexadecimal. The schema is `drive.scenery/1`. Changes to a shared feature affect each referencing cell. Changes to another record in its owner's tile leave unaffected references reusable. A new chart snapshot, LOD, generator, asset catalog, quality variant or seed changes all corresponding keys.

The result maps cell IDs to payloads with an attached `key`. To cache bytes under that exact key, serialize the payload **excluding** the attached key. For a separate compressed transfer, compute the transport digest and byte count from the actual transferred bytes.

```python
payload = {k: v for k, v in tile.items() if k != "key"}
assert digest(payload) == tile["key"]
wire_bytes = canonical(payload)
```

The example keeps © OpenStreetMap contributors attribution in its region descriptor. Keep the source descriptor and edit provenance with a published catalog. See [the existing distribution gate](../../docs/architecture.md) for data and asset obligations.
