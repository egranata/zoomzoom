# Elko, Nevada road source

The [curated Elko region](m3-regions.md) is a closed WGS84 geodesic disk with radius 16,093.44 m centered on OpenStreetMap place node 150960267. The local axes use 84,347.57754632861 m per degree east and 111,050.67529165931 m per degree south from 40.83269°, −115.7630942°. The origin is distinct from the nearby East Idaho Street and North 5th Street junction.

## Road coverage

The 250 m source grid includes every cell with its center within 185 m of the disk or inside it. This conservative allowance exceeds a local half-diagonal. Additional cells follow both carriageways of modern I-80, including a one-cell buffer. The [point policy](../../tools/m3/regions.py) still selects automatic scenery outside the disk. The 13,598 source cells occupy parts of the rectangle from (−21,000, −16,250) to (20,000, 16,250) m. Side roads carry one extra source edge at the boundary. Source coordinates are rounded to millimeters. Route lengths below use the local chart.

|Direction|Start node|End node|Distance|Ways|
|---|---|---|---:|---:|
|Eastbound|139666691|1369161451|51.45 km|50|
|Westbound|1369161479|1897425702|51.55 km|49|

The western endpoints avoid a mapped westbound construction segment on ways 704708510 and 704708828. Each direction includes exits 292, 298, 301, 303, 310, 314 and 317, plus the unnumbered check station. The two station paths use service drives between their departure and entry ramps. The west and east starts sit on the corresponding highway approaches. A third starts east of town on way 58792602. The fourth follows East Idaho Street toward downtown.

## Reproducible source

Use the M0 Osmium and PyShp toolchain. The [Geofabrik Nevada PBF](https://download.geofabrik.de/north-america/us/nevada.html) snapshot from 2026-12-24 is stored locally as `.deps/geo/nevada-latest.osm.pbf`. © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), ODbL 1.0.

```sh
python3 tools/m3/elko.py
python3 tools/m3/test_elko.py
sha256sum .deps/geo/nevada-latest.osm.pbf .deps/geo/elko/{map.osm,elko.json}
```

The generator reuses cached `map.osm`. For a clean run supply `--cache DIRECTORY` with only the PBF. The XML hash includes the Osmium 1.19.1 version. The complete-ways extraction box spans longitudes −116.09 to −115.425 and latitudes 40.61 to 41.06. The output is a build input for [the runtime packer](../../tools/m3/pack_elko.py).

|File|SHA-256|
|---|---|
|nevada-latest.osm.pbf|d176cbcc952e71832ebaa73b52229d7dfd119af148c7c51417b55150eb29ee7c|
|map.osm|f26b1a94e63330c18695f7f55ffd0b2988bacb53e77ec286c94801a00d8f6727|
|elko.json|cddd14feaa5bcace480ef4176f5de04919b73dd932c5447b25fa570242f4a57a|

## Data contract and limits

The source shares the [city pack](../../tools/pack/CITY.md) road schema and tile ownership. String IDs identify source ways. When a way needs multiple disjoint pieces, later IDs append an Elko suffix and retain the original number in `osm_id`. OpenStreetMap supplies centerlines, directed travel, exit destinations, bridge tags and mapped lane counts. One-way motorway links retain mapped stop nodes in travel order in the optional `stops` array. The importer excludes explicitly backward stops. The renderer infers the stop bar and right shoulder post from the approach tangent. Widths, missing lanes and movement curves are estimates. Tracks use 4.6 m inferred width. Mapped service and private roads can appear. This scenery does not establish legal access or current road conditions.

* The eastbound arrays are `route`, `route_nodes`, `route_edges` and `route_roads`. The westbound arrays replace `route` with `west`. Each adjacent pair of points has an edge ID. The roads array for each direction collapses consecutive repetitions.
* The source contains 3,750 road pieces, including 34 motorway links and 757 tracks, 5,448 shared-node junctions, 37 signal locations, 33 node-via turn restrictions and 256 inferred connectors. It includes 2,186 closed-way building footprints and 139 parking areas. Relation-only buildings are omitted.
* There are 2,576 trees. Of these, 262 mapped points passed clearance checks. A seeded algorithm places the rest near rivers and on residential streets in cells containing mapped buildings. The source also contains 588 simple land-cover polygons and 25 river centerline pieces with inferred widths. These auxiliary layers remain separate from the road and object tile arrays.
* The four offline tests verify disk cells, directed mainline routes, exit continuity through each interchange, unique feature ownership and spawn references. Runtime driving and rendering require separate checks.

## Runtime grid and elevation

Obtain the following four public USGS 3DEP one-arc-second tiles from [The National Map](https://www.usgs.gov/the-national-map-data-delivery). The source URLs follow `https://prd-tnm.s3.amazonaws.com/StagedProducts/Elevation/1/TIFF/current/{tile}/USGS_1_{tile}.tif`. Save them as `.deps/geo/{tile}.tif`. Validate the frozen inputs before reproducing the height grid.

|Tile|SHA-256|
|---|---|
|n41w116|a8a90bd6080d8cc33fe40dad6f9386905c7d4095db37b1d902f58643b5831b89|
|n41w117|b4293b3ab07a144b1afa495197f9b4bf6844ee512ee5195da3c2001acc2f9822|
|n42w116|5e171fba4266526c27f6be2734d423b7df24be9ae6c2e621742acf96369b34c4|
|n42w117|35e3dd9ad6a0668f6253357e24e2ec33edc6348fc88d5cd4a2b0dd789616d38e|

From the repository root with Python and Pillow installed, run `python3 -m tools.m3.pack_elko` after building the source. Run `tools/export.sh` to repackage. The DEM1 height raster uses a 1,550 m vertical offset, a 40 m horizontal step and a 5 cm quantization step. It covers 70.4 by 64 km, including the horizon. SHA-256 of this checkpoint's raster is `f1bb235812f3b22083ff0beb7fb12ed15f3c92b5763f3822242ec778c6b98c25`. The shared builder fits heights near roads to reduce sharp DEM artifacts. In Elko, the fit has full weight within 70 m of the sampled road positions and fades to the source elevation at 130 m. Montana retains its 200 m transition. See the [relief checks](../../reports/M34.md).

The loadable map uses 4 km squares with signed x and z grid coordinates, floored toward negative infinity. Each owns 250 m tiles and references whole OSM ways. The loader mounts surrounding squares within 3.1 km and retires them beyond 4.6 km. A shared way stays active until its final reference is retired. Vegetation, rocks and surface water use a 10 m mask rasterized from the source polygons and river lines. Water is visual ground cover. Sagebrush instances use the tile coordinate as a stable seed and avoid the road index.

Downtown storefronts use mapped building names, including the Pioneer Hotel and Western Folklife Center. Heights without measured values, accent colors and facade details are interpretations. The downtown street grid, exit destinations and road grades are the main recognition cues. The sample does not include photo-matched landmarks or live imagery.
