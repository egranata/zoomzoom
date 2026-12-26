# M3 start · Geography, tile ownership and offline reuse

**Status** — The [plan](../docs/milestones.md) is updated. The M3.0 reference tools and an early M3.1 cache experiment run on the host. The native game still uses the M2.5 scenery path. No additional drivable roads, menu locations or release package are claimed here.

## What runs

- The [geographic policy](../docs/geo/m3-regions.md) freezes Missoula and Lolo’s existing 2,727 coverage cells, the Elko disk of 16,093.44 m radius and Seattle SDCI’s South Lake Union design area. A lookup returns the eligible set or `automatic`. The Seattle planning area includes some water. Eligibility does not imply drivability.
- The [tile builder](../tools/m3/TILES.md) assigns one owner per stable feature and creates references for neighboring tiles. The sample uses real footprints from the existing OSM-derived city database. The Wilma Theatre receives an enhancement and its neighbor uses the generator. Removing the enhancement restores the generated building. The output is a descriptor for future mesh construction.
- The [cache](../tools/m3/cache.py) stores immutable objects in separate source and derived directories with SQLite indexes, temporary staging, content verification, pins and least-recently-used eviction. The [demo](../tools/m3/cache_demo.py) uses a temporary private cache and a loopback-only HTTP server. It shuts down the server before the offline pass, damages one disposable derived object and reconstructs it from pinned source bytes.

## Reproduce from the repository root

Use Python 3 with the standard library. Only the cache transport checks need a loopback socket.

```sh
python3 tools/m3/regions.py --check
python3 tools/m3/regions.py --point 47.623 -122.337
python3 -m tools.m3.demo_tiles
python3 -W error -m tools.m3.cache_demo
python3 tests/m3_regions.py
python3 -m unittest tools.m3.test_tiles
python3 tests/review/m3_policy.py
python3 tests/review/m3_tiles.py
python3 -W error tests/review/m3_cache.py
python3 -W error tests/review/m3_catalog.py
```

All 34 unit and independent tests passed, plus 13 geographic sample checks. See the [adversarial review](review-m3-start.md) for operations, fixes and limits. The reviewer used a simulated origin in its restricted environment. The parent ran the same eight cache checks using a local HTTP socket.

## One measured run

| Pass | HTTP objects | Payload bytes | Derived tile | Generation time |
| --- | ---: | ---: | --- | ---: |
| Cold | 2 | 1,536 | Generated | 1.293 ms |
| Warm after reopening the indexes | 0 | 0 | Reused | — |
| Offline after server shutdown | 0 | 0 | Reused | — |
| Offline after corruption | 0 | 0 | Rebuilt | 1.162 ms |

All four passes produced one 1,211-byte result with SHA-256 `8a643e599c44aba395031ca0ae2ec720a577ae85401857aca5737951974f2c41`. The two stores occupied 27,323 logical file bytes at the end of each pass. The count excludes HTTP headers and the run did not sample peak staging space. The timings cover only descriptor generation on this small fixture.

## Open work

1. Exercise larger geographic inputs. The demo precomputes a trusted catalog entry locally. Add public-source acquisition, provider-specific chunking, cross-state handoffs, cancellation and measured scheduling. The reference cache serializes calls within a single instance, caps each object at 64 MiB, and budgets committed payloads separately from indexes and temporary space. Keep large archive preparation separate.
2. Port or connect the reference format to the native workers. Verify the same policy and ownership on both sides. Generate meshes, collision, terrain and levels of detail. Test cross-tile activation, coordinate rebasing and missing-data behavior before expanding gameplay.
3. Author and visually evaluate Elko and South Lake Union. Test the [boundary drives](../docs/validation.md), disk limits, live memory, sustained throughput and disconnected restarts. The Missoula–Seattle route remains a proposed scale test. A point classification or cache hit cannot establish road connectivity.
