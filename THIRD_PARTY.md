# ZoomZoom credits and third-party terms

The [Apache License 2.0](LICENSE) applies to the project's original code, documentation and original creative contributions to the extent the project can license them. External data, software, artwork, names and marks retain their respective terms. Screenshots and rendered scenes include material from the sources below. No endorsement or trademark rights are implied.

## Maps and derived databases

Map data © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), available under the [Open Database License 1.0](licenses/ODbL-1.0.txt). Extracts were obtained from [Geofabrik](https://download.geofabrik.de/). The game selects and projects features, estimates missing attributes, grades road corridors, and partitions roads, intersections, buildings and vegetation for streaming.

The corresponding machine-readable databases are freely available in [the source repository](https://github.com/egranata/zoomzoom/tree/master/game). For an exported build, use the matching Git revision in the accompanying `SOURCE.txt`. The following paths are relative to the repository root.

- Montana databases include `game/missoula.json`, `game/places.json`, `game/corridor.json`, `game/city.json`, `game/city_places.json`, `game/m3/bitterroot.json` and `game/m3/mission.json`.
- Seattle uses gzip-compressed UTF-8 JSON chunks in `game/m3/seattle/`, a USGS elevation grid and King County TIGER/Line water polygons. See the [Seattle and interstate guide](https://github.com/egranata/zoomzoom/blob/master/docs/geo/m35.md).
- The runtime databases in `game/m3/pack/` and `game/m3/elko/` contain JSON catalogs and UTF-8 JSON chunks with a `.bin` suffix. The separate `terrain.bin` files are graded elevation grids. See the [Montana](https://github.com/egranata/zoomzoom/blob/master/docs/geo/m3-us93.md) and [Nevada](https://github.com/egranata/zoomzoom/blob/master/docs/geo/m3-elko.md) format and rebuild guides.
- OSM-derived data in other geographic fixtures, the graded height fields, overview maps and land-cover layers also carry OpenStreetMap attribution. Keep the ODbL notice and access to the corresponding databases with redistributions. When distributing modified databases, provide the matching machine-readable data under ODbL.

## Optional runtime scenery
- Long road routes use [OSRM](https://project-osrm.org/) and © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright). The public [demo service](https://github.com/Project-OSRM/osrm-backend/wiki/Demo-server) is intended for reasonable noncommercial use. Operators can set `ZOOMZOOM_OSRM` to their own HTTPS routing server.
- The local place index includes [Jackpot, Nevada](https://edits.nationalmap.gov/apps/gaz-domestic/public/gaz-record/858035) from the USGS Geographic Names Information System.

- Vector features from [OpenFreeMap](https://openfreemap.org/) using [OpenMapTiles](https://openmaptiles.org/) and © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), under ODbL. The client extracts roads, building footprints, land use and land cover, projects the geometry and infers materials and widths. Source URLs, revision and response hashes accompany the generated database in each local tile. The public input reader is [source.py](game/live/source.py).
- Elevation from [Mapzen terrain tiles](https://registry.opendata.aws/terrain-tiles/). See the [per-source credits and terms](https://github.com/tilezen/joerd/blob/master/docs/attribution.md), including USGS 3DEP, NASA SRTM and other sources depending on coverage.
- US aerial observations from the [USDA NAIP ImageServer](https://naip-usdaonline.hub.arcgis.com/). The [USGS NAIP description](https://www.usgs.gov/centers/eros/science/usgs-eros-archive-aerial-photography-national-agriculture-imagery-program-naip) documents aerial coverage. The runtime measures colors, contrast and markings from orthophotos. Photographic pixels are kept in the local input cache. The game renders synthetic materials.
- The optional reader uses a separately installed [Pillow](https://pillow.readthedocs.io/en/stable/about.html#license) library.

## Additional sources

- Elevation from [USGS 3DEP](https://www.usgs.gov/3d-elevation-program). Ground and roof imagery, including [South Lake Union](reports/mercer.md) and [Elliott Bay](reports/seattle-views.md), from USDA NAIP via [The National Map](https://imagery.nationalmap.gov/arcgis/rest/services/USGSNAIPImagery/ImageServer). The repository records [imagery requests and hashes](https://github.com/egranata/zoomzoom/blob/master/reports/m25/aerial.txt). Missoula boundaries use [US Census Bureau TIGER/Line](https://www.census.gov/geographies/mapping-files/time-series/geo/tiger-line-file.html).
- South Lake Union planning boundary from [City of Seattle SDCI](https://data.seattle.gov/d/mu4n-mz8g), provided without warranty. See the [source, disclaimer and city policy](https://github.com/egranata/zoomzoom/blob/master/docs/geo/m3-regions.md).
- Sky from Poly Haven, [Kloofendal 48d Partly Cloudy Pure Sky](https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky), [CC0](https://polyhaven.com/license).
- The North Higgins model depicts Taäg Peterson's *Crossings* (1986). The café model includes a generated interior texture. [Landmark references](https://github.com/egranata/zoomzoom/blob/master/docs/geo/local-landmarks.md) document the real-world subjects. The project does not grant rights in underlying public art or third-party branding.

## Software

The build downloads [Godot 4.5.1](https://github.com/godotengine/godot/tree/4.5.1-stable) and [godot-cpp](https://github.com/godotengine/godot-cpp/tree/7d69bf214ce5f4bd2a75ce9047f606bdd536e679). Keep the [Godot MIT license](licenses/Godot-LICENSE.txt), [Godot third-party notices](licenses/Godot-COPYRIGHT.txt) and [godot-cpp MIT license](licenses/godot-cpp-LICENSE.md) with distributed builds.
