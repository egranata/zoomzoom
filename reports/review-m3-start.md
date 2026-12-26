# Independent review of the M3 plan and initial prototype

## Scope

The [plan](../docs/milestones.md) and [acceptance matrix](../docs/validation.md) separate eligibility for local enhancements from data availability. They preserve the existing Missoula and Lolo cells, the ten-mile Elko disk and the South Lake Union design-guideline area. Extensions toward Polson and Hamilton, surrounding Elko roads, the rest of Seattle and a proposed interstate drive rely on generated scenery. The planned I-90 checks distinguish sample segments from completing the whole trip.

## Reproduction

Run from the repository root. The tests use checked-in geography, synthetic geometry and temporary cache directories. The last command requires permission to bind a loopback socket.

```bash
python3 -W error tests/review/m3_policy.py
python3 -W error tests/review/m3_tiles.py
python3 -W error tests/review/m3_catalog.py
python3 -W error tests/review/m3_cache.py --memory-origin
python3 -W error tests/review/m3_cache.py
```

I ran all 22 cases locally, including eight cache cases with an in-memory response stream. All passed. My sandbox denied socket creation. The coordinating agent ran the same eight cache tests against their local HTTP fixture and reported all eight passed. The independent catalog tests used a network opener that fails immediately on any request.

## Geographic checks

| Expectation | Observation |
| --- | --- |
| Match current Montana coverage, including negative cells, narrow connections and gaps | All 7,313 sampled cell centers agreed with the city pack, including 2,727 curated cells. Each of 277 edge pairs changed classification across a 10 cm span. |
| Use a closed WGS84 disk centered on frozen Elko node 150960267 | I independently integrated short geodesics using the ellipsoid’s radii of curvature. At 72 bearings the 16,093.44 m boundary and points 5 cm inside were eligible. Points 5 cm outside were automatic. |
| Keep only South Lake Union eligible in Seattle | An independent winding-angle check on the [archived Seattle polygon](../docs/geo/slu-feature.json) agreed at 396 interior and 2,604 exterior samples. Vertices and edge midpoints were included. |
| Return automatic elsewhere and reject invalid inputs | Polson, Hamilton, central Seattle, other outlying samples and valid coordinate extremes returned automatic. Nonfinite and out-of-range inputs failed. |

## Tile and enhancement checks

- A synthetic cell on the eastern Elko edge contained a feature 5 m inside and another 5 m outside. Only the interior edit succeeded. Outside additions, overrides, suppressions and replacements crossing either way failed. Removing the edit reproduced the unmodified baseline.
- Reordering source records and edits 18 times preserved canonical bytes. Keys changed for the correct cells after an attribute edit and for all affected cells when region identity, snapshot, seed, LOD, quality, generator or assets changed. Duplicate, malformed, conflicting and stale inputs were rejected.
- Fifty generated line segments were reversed and sampled along the center and both width offsets at 351 positions per segment. All 52,650 samples had coverage. Corner contacts, a polygon interior and reciprocal owner references were checked separately. Reciprocal dependencies can occur. Direct owner-record lookup resolved the references without recursion.
- **Failure and retest.** A valid 1 m square translated to (100000000, 100000000) was rejected as collapsed because floating-point products canceled. I returned this case to the tile implementer. Exact decimal area calculation now passes at the origin and at both positive and negative translated positions.

## Storage and reproducibility

The cache tests exercised 24 simultaneous requests through one instance, repeated opens, pinned and unpinned eviction, reduced budgets, corrupt equal-size bytes, manifest size disagreement, truncated and excessive responses, wrong content, HTTP 404, simulated full-device failure during staging, and cleanup of interrupted files. Duplicate callers required one fetch. Failed downloads and staging left the prior working set readable. An unrelated file survived cleanup.

Using `Cache.store` to seed the catalog and input, disconnected preparation produced one 1,211-byte tile bundle with SHA-256 `8a643e599c44aba395031ca0ae2ec720a577ae85401857aca5737951974f2c41`. A warm reopen succeeded with the generator disabled. Equal-size corruption and deletion both triggered byte-identical offline reconstruction. An inconsistent expected result was rejected without installing the wrong data. A valid revision removing the Wilma enhancement restored both original features. No network opener was called.

## Decision

The reviewed prototype is suitable for the next implementation step. Native integration, route acquisition, live scheduling, real disk exhaustion, process crash recovery, GPU and driving performance, and full corridor or interstate travel remain unverified. The Seattle checks use the chosen design-guideline polygon as the neighborhood definition. This review does not establish playable M3 coverage.
