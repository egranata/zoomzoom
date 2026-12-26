# Missoula city pack

Run from the repository root after [M0 acquisition](../../docs/geo/README.md) and [corridor generation](CORRIDOR.md). Use Osmium CLI and PyShp from the M0 toolchain. The offline tests only need Python and the shipped JSON files.

```sh
python3 tools/pack/city.py
python3 tools/pack/test_city.py
```

The generator consumes the frozen Montana PBF, [Census TIGER/Line 2025 place boundary](https://www2.census.gov/geo/tiger/TIGER2025/PLACE/tl_2025_30_place.zip), corridor and places JSON. To rerun in isolation supply `--cache DIRECTORY --output /tmp/city.json --places /tmp/city_places.json`. A fresh cache needs the Montana PBF and Census ZIP. The first run extracts complete ways to city.osm. Cached XML takes precedence on later runs. Keep source snapshots together. SHA-256 digests for both original corridor layers, city XML and Census boundary are in the pack.

[City geometry](../../game/city.json) and [business evidence](../../game/city_places.json) derive from © OpenStreetMap contributors under [ODbL 1.0](https://www.openstreetmap.org/copyright). Retain the attribution and make the databases available with releases.

## Coverage and assumptions

- Project all municipal parts of GEOID 3050200 into the existing Brooks and Reserve chart. Fill 250 m scanlines by odd/even crossing, sample boundaries at most 50 m apart and expand the resulting grid by one cell. Merge with the corridor. The local frame approximates WGS84 and treats Census NAD83 coordinates as coincident for cell assignment. Use the shared grid for alignment. It is not survey grade.
- Keep existing roads by ID, extending point arrays where the corridor previously clipped a way. Append city data. Preserve mapped one-way directions, highway classes including Interstate ramps, restrictions, bridge labels, levels, footprint dimensions, business metadata and mapped elevation hints. Owner indices point to shared geometry. Render each owner once.
- The snapshot contains 9,399 road ways, 37,513 building footprints and 30,168 trees. The city import accepted 656 mapped individual trees that cleared exclusion masks. The remaining new trees use deterministic infill. Building geometry uses closed ways. Complex multipolygons and missing or stale features need further review. The 2,088 place records include a mix of named businesses and type-only records. Consult [place evidence](PLACES.md) for uncertainty.
- Additional starts are North Higgins Avenue, Beartracks Bridge northbound, and West Broadway eastbound approaching the courthouse. The courthouse receives a 15 m estimated mass. The Wilma Theatre and Florence Building carry OSM heights of 31.4 m and 26.5 m.
- The Clark Fork follows seven selected OSM river polylines. Width is 91 m on tagged central stretches and an estimated 30 m where missing. These centerlines approximate the banks. On Beartracks Bridge the source lacks a lane count. Model two driving lanes and a central buffer consistent with the [city's Higgins corridor plan](https://www.engagemissoula.com/higgins-ave-multi-modal-improvements/widgets/110993/faqs). The planned striping is not independently confirmed as built.
- Signalized city junctions and Higgins receive estimated lane connectors. Other new junctions retain shared road IDs for connectivity. Exhaustive movement rules, reliable grade separation at every overpass and verified signal phases remain future work. Do not treat the graph as navigation guidance.
