# Brooks Street to Lolo

The [corridor database](../../game/corridor.json) extends the [Missoula sample](README.md) without overwriting it. It uses the same horizontal coordinates and snapshot. © OpenStreetMap contributors, distributed under the [Open Database License 1.0](https://www.openstreetmap.org/copyright). Retain the attribution and provide the data files with releases.

## Build and check

Use the local M0 state PBF matching [inventory.json](../../docs/geo/inventory.json) and the shipped M2 JSON. Run these from the repository root.

```sh
python3 tools/pack/corridor.py
python3 tools/pack/test_corridor.py
python3 tools/pack/corridor.py --output /tmp/corridor-rebuild.json
cmp game/corridor.json /tmp/corridor-rebuild.json
```

The first build invokes Osmium CLI on Montana using complete ways and bounds −114.14, 46.725 to −114.025, 46.85. The cache defaults to `.deps/geo`. Use a fresh `--cache` containing the PBF to regenerate the XML. Later runs reuse the XML. Python requires only its standard library. The frozen XML digest is `f80da9752ff1cd69e966b1bc5c425aa673fa535d7155fad94d7a3152c14661fe`. The standalone tests require only the two shipped JSON packs.

## Runtime contract

- The 250 m grid uses floor division, including negative coordinates. Check `coverage.cells` for playable cells. `coverage.bounds` holds the coarser enclosing [west, north, east, south] in local meters. The polygon and road tails in neighboring visual tiles can extend beyond playable cells.
- The corridor follows both sides of the highway. It includes local streets near Lolo, a section of US 12 west of the split and the developed southern approach. The cell selection is a gameplay envelope around the route and town. It has no municipal boundary meaning. Lolo's OSM town node 150950805 projects to [−3266.649, 8863.630].
- `route` contains 279 southbound OSM centerline points, starting at Brooks and Reserve, running through Lolo and ending at [−3007.950, 12115.618]. The total polyline length is 15.383 km. `route_roads` lists the 32 constituent ways in travel order. Follow the actual northbound carriageway for the return drive wherever the road divides. The two `spawns` are already offset into right-hand lanes.
- The original road IDs, central junction, structures, parking and vegetation persist. Some clipped ways gain additional source nodes outside the M2 area. The same tile ownership and geometric lane inference rules apply. Additional trees follow the highway at fixed seeded intervals with most of the surrounding area sparsely populated to limit triangle counts.
- Tests check that every southbound segment follows an allowed graph direction, samples at 5 m intervals remain inside coverage, M2 geometry is retained, both new starts align with lanes, and all feature classes have unique tile owners. These checks do not establish exhaustive local traffic permissions, complete coverage of untagged features, or exact bridge heights.
