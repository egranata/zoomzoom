# M4.6 · Fuel station access

The [inventory](coverage-inventory.md) flagged seven buildings farther than 30 m from any mapped service line. All seven are OpenStreetMap fuel canopies. The installed building renderer had given them solid walls. The aerial references show several entrances directly from local streets or US 93, which explains why distance to a service road is an imperfect test.

The installed renderer now keeps the roof, leaves its sides open and adds pavement under each of the 35 `amenity=fuel` footprints tagged `building=roof`. Three other fuel buildings with `building=yes` retain their walls. Seattle's installed data has no fuel buildings carrying this tag combination. The seven flagged roofs also get estimated entrance pavement from aerial inspection. These surfaces follow the terrain triangles. Pump positions are illustrative, have no collision and disappear with visual enhancements disabled. The changes leave GPS routing and road access restrictions intact.

| Roof ID | Approach observed | Driven legs |
| --- | --- | ---: |
| 707080606 | Ronan, US 93 through the south opening beside the grass strip, then north under Cenex | 41 + 25 m |
| 707080612 | Ronan, Dayton Street Southwest across the apron at Exxon | 23 m |
| 881765685 | Ronan, from the service aisle south of the roof | 62 m |
| 698413644 | Hamilton, from East Ravalli Street | 18 m |
| 698413645 | Hamilton, from East Ravalli Street across the shared apron, then west under the second roof | 24 + 12 m |
| 1290671211 | Elko, from Silver Eagle Road at Sinclair | 33 m |
| 1087634409 | Elko, from 11th Street at Maverik | 34.4 m |

## Tests

Run from the project root on Linux with Godot 4.5.1. Use a disposable profile for both passes.

```bash
export XDG_DATA_HOME=$(mktemp -d)
.deps/godot --headless --path game --script "$PWD/tests/forecourts_geometry.gd"
for mode in "" --offline-cache; do
    .deps/godot --headless --path game --fixed-fps 60 --script "$PWD/tests/forecourts.gd" -- --menu $mode
done
```

The geometry test verified that all seven polygons triangulate, enclose each roof vertex and avoid adjacent building interiors. It also counted 35 roofs and three stores. The physical tests launch the default car in each installed location, place it on each test leg, settle for 60 ticks and apply W below 10 m/s. Each leg must stay on asphalt, move the expected distance and drift at most 1.5 m without pausing or making requests.

The first run found 116 dirt samples on the western leg at Hamilton. Extending the shared pad into the uncovered area south of the adjacent shop fixed the problem. The clean run and offline restart produced identical logs. Both passed all nine legs with no dirt or airtime and maximum lateral drift of 0.24 m. For two-part approaches the script repositions the car for the second heading. The intervening steering manoeuvres, other entrances and the 28 unflagged canopy approaches remain untested. Refueling mechanics remain in M6.

## Aerial evidence

I compared the archived road and building geometry with 160 m square USDA NAIP exports on 2026-12-26. Each image is centered on the mean vertex of its roof. Pavement outlines are conservative visual estimates in local metres. The imagery cannot establish current legal access or exact pump positions. No aerial image pixels are included. The following source URLs and SHA-256 hashes identify the inspected mosaic responses, which can change.

- [USDA NAIP 707080606](https://apps.geo.fpac.usda.gov/geo-imagery/rest/services/naip/conus_naip/ImageServer/exportImage?bbox=-12701265.90,6026910.45,-12701028.99,6027147.36&bboxSR=3857&imageSR=3857&size=512,512&format=jpg&f=image) `d2601ae4cd08bdc33fa77bf0faa13dce80cc73af5709f7b8ee4eaf0de86376da`
- [USDA NAIP 707080612](https://apps.geo.fpac.usda.gov/geo-imagery/rest/services/naip/conus_naip/ImageServer/exportImage?bbox=-12701404.53,6028072.19,-12701167.59,6028309.13&bboxSR=3857&imageSR=3857&size=512,512&format=jpg&f=image) `d784281ef846bf0f7258a62a693f62208869765df861a7578d71db4167aa3409`
- [USDA NAIP 881765685](https://apps.geo.fpac.usda.gov/geo-imagery/rest/services/naip/conus_naip/ImageServer/exportImage?bbox=-12701287.76,6027423.88,-12701050.84,6027660.81&bboxSR=3857&imageSR=3857&size=512,512&format=jpg&f=image) `f517837fc566c465ca87389f30e115813500494d2c926e2f1f94491a19302a6c`
- [USDA NAIP 1290671211](https://apps.geo.fpac.usda.gov/geo-imagery/rest/services/naip/conus_naip/ImageServer/exportImage?bbox=-12887162.11,4989752.61,-12886950.59,4989964.12&bboxSR=3857&imageSR=3857&size=512,512&format=jpg&f=image) `a71fc2683944799195b614de8b4a1737614255a36baa7ab6cfdbae5655043f9d`
- [USDA NAIP 698413644](https://apps.geo.fpac.usda.gov/geo-imagery/rest/services/naip/conus_naip/ImageServer/exportImage?bbox=-12707765.03,5819276.06,-12707533.69,5819507.41&bboxSR=3857&imageSR=3857&size=512,512&format=jpg&f=image) `dd15ca49d760fe841061c266f2c1ff39e44fee3853a0860094d4b5e20d46bad5`
- [USDA NAIP 698413645](https://apps.geo.fpac.usda.gov/geo-imagery/rest/services/naip/conus_naip/ImageServer/exportImage?bbox=-12707783.55,5819297.00,-12707552.20,5819528.35&bboxSR=3857&imageSR=3857&size=512,512&format=jpg&f=image) `e39444fe8ba4e8060f9d92f18ce2939540f7d42296d2167bb7783aec8f8e231d`
- [USDA NAIP 1087634409](https://apps.geo.fpac.usda.gov/geo-imagery/rest/services/naip/conus_naip/ImageServer/exportImage?bbox=-12886189.61,4988321.20,-12885978.13,4988532.68&bboxSR=3857&imageSR=3857&size=512,512&format=jpg&f=image) `54bd12c3a9357a0ea4da6c3c51d821b9eb1ceeb0b499d12658409151a5db023d`
