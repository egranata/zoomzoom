# M3 geographic policy

The three overrides select where hand-authored scenery is eligible. Everywhere else resolves to `automatic`. Classification alone does not supply roads, terrain, network access, or playable coverage. A point inside an override can still be water.

## Contract

Use `from tools.m3.regions import lookup` and call `lookup(lat, lon)`. The result is one of the four strings below. The first call indexes the packaged manifest once per process. Pass an explicit deserialized manifest as the optional third argument for uncached checks. Supply finite WGS84 decimal degrees in **latitude, longitude** order, in the closed ranges ±90 and ±180 respectively. Invalid input raises `ValueError`.

[regions.json](../../game/m3/regions.json) schema 1 contains `crs`, `default`, `overrides`, `attribution` and `samples`. Each override carries a `kind` and a source path and SHA-256. The geometries are disjoint. Test them in the following order. Use double precision before conversion to local rendering coordinates.

1. **missoula_lolo** uses every one of the 2,727 cells from [city.json](../../game/city.json), including the highway corridor and existing edge buffers. Compute x as (longitude − origin longitude) × east_per_degree and z as (origin latitude − latitude) × north_per_degree. Divide each by tile_size (250 m), snap within 1e-11 cell of an integer for roundoff, then floor. Match the resulting [x index, z index] against `cells`. This assigns north and west edges to each cell. Preserve negative indices and gaps. See [city](../../tools/pack/CITY.md) and [corridor](../../tools/pack/CORRIDOR.md) for upstream geography.
2. **elko** is the closed WGS84 geodesic disk centered on OSM node 150960267, version 44, at 40.83269, −115.7630942. Its radius is 10 statute miles (16,093.44 m) from [coverage.json](coverage.json). The reference implementation rejects points a degree or more away on either axis before using Vincenty's inverse distance with 1 µm comparison tolerance. The short-distance optimization is specific to this location and radius.
3. **south_lake_union** uses the exact [archived feature](slu-feature.json) from the City of Seattle SDCI Neighborhood Design Guidelines, feature 34, NSDRGA_NAM South Lake Union. Its closed GeoJSON ring uses **longitude, latitude** order. Apply even-odd containment with straight segments in degree space and include the perimeter. The planning boundary includes some lake area. It is a reproducible proxy for the neighborhood.
4. **automatic** is the default everywhere else. Classify actual positions, since a tile can straddle a boundary.

## Sources and reproduction

Seattle's [open data entry](https://data.seattle.gov/d/mu4n-mz8g) links to the [dataset and disclaimer](https://www.arcgis.com/home/item.html?id=e984a09be4114398a32997b51fb1ea76). The archived feature was selected by ID and name from the [WGS84 feature query](https://services.arcgis.com/ZOyb2t4B0UYuYNYH/ArcGIS/rest/services/Neighborhood_Design_Guidelines/FeatureServer/0/query?where=1%3D1&outFields=*&outSR=4326&f=geojson). Credit City of Seattle SDCI. See section E of the [City Open Data Policy](https://www.seattle.gov/documents/Departments/Tech/OpenData/COS_OpenDataPolicy.pdf). No specific Creative Commons license is asserted. Data provided without warranty.

© [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), ODbL. The sample OSM node IDs identify points on US 93 in Montana and I-80 in Nevada from the [Geofabrik](https://download.geofabrik.de/north-america/us.html) state extracts dated 2026-12-24. To inspect the route nodes use `osmium tags-filter montana-latest.osm.pbf 'w/ref=*US 93*' -f osm` and the equivalent Nevada filter `'w/ref=*I 80*'`. Samples without IDs are local reference points. The ordered probes include Polson, Hamilton, Seattle and both sides of Elko. They do not imply continuous route generation. Existing Missoula city coverage also uses US Census Bureau TIGER/Line data.

Run these commands at the repository root with Python 3. No download is needed. The first regenerates the manifest from pinned files. The second compares bytes and verifies 13 sample outcomes. The point query prints `south_lake_union`.

```sh
python3 tools/m3/regions.py
python3 tools/m3/regions.py --check
python3 tools/m3/regions.py --point 47.623 -122.337
python3 tests/m3_regions.py
python3 tests/review/m3_policy.py
```
