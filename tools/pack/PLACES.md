# Landmark evidence

Run `python3 tools/pack/places.py` and `python3 tools/pack/test_places.py` from the project root. The default uses [corridor footprints](../../game/corridor.json), the original Missoula XML and the adjoining [Lolo extract](CORRIDOR.md). For a different area, supply `--pack` with the matching footprint file and repeat `--xml` for each source extract. Use `--output` to stage a separate file.

[places.json](../../game/places.json) is keyed by building way ID. © OpenStreetMap contributors, licensed under [ODbL 1.0](https://www.openstreetmap.org/copyright). These are snapshot observations and can include stale tenants and names. They have not been checked against current storefronts.

- A footprint name takes precedence. A business node is considered only if it falls inside a single mapped footprint. No nearest-neighbor guessing. For unnamed multi-tenant buildings the lowest matching node ID supplies the primary display name. Other occupants are retained. This order has no commercial significance.
- `source` identifies the specific way or node. `confidence` describes the match (`footprint` or `inside`). The corridor has 245 entries, 170 named, retaining all 101 original Brooks and Reserve records. Examples include Lucky Diamond Casino on way 538398081 and Yoke's Fresh Market on node 4630434746 inside way 467098250.
- `category` is the selected raw OSM value. `type` is a rendering suggestion. Heights in meters use the pack's parsed height or story count when mapped, else a marked estimate per category. The original M2 buildings lack height, level, roof shape and color tags. Original building and roof hints are passed through if present in future packs. Treat any artistic color scheme as approximate.


## Lolo references

At the US 12 split, way 750627752 carries the name KT’s Hayloft Saloon. East of US 93, the mapped Exxon and Pilot points lie within ways 1226018240 and 1226018241. These are plausible canopy locations. Their source footprints are generic buildings, so the exact canopy structure is uncertain. The Town Pump convenience store, Magic Diamond Casino and McDonald’s have separate footprints nearby. West along US 12, way 750627756 is Holt Heritage Museum. Farther north at Harvest Foods, way 750627705 contains five separate tenant names. The default rendering label is one occupant, not the entire tenant list.
