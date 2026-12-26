# Brooks at South Reserve · review evidence before generation

Derived directly from the December 24, 2026 OSM snapshot archived for [M0](../docs/geo/inventory.json), © OpenStreetMap contributors, [ODbL](https://www.openstreetmap.org/copyright). The marking and connection expectations below were recorded before reading generated map output.

Local origin is node 7579296340 at 46.8365919, −114.0394796, USGS point elevation 964.25 m. X increases east, Z south. Bearings are approximate inbound headings along the mapped centerline. Lane order is left to right for the approaching driver. Widths assume 3.5 m per motor lane, excluding shoulders, cycle lanes and median space.

| Approach | OSM way | Heading | Inbound → destination by lane | Outbound | Width estimate | Limit | Signal node | Crossing node and center distance |
| --- | --- | ---: | --- | ---: | ---: | --- | --- | --- |
| Brooks SW | 1379416931 | 63° | N, N, NE, NE | 2 | 21 m | 35 mph | 7982643393 | 11023689895 at 20 m |
| Brooks NE | 1451428784 | 243° | S, SW, SW, N | 2 | 21 m | unknown | 7982643392 | 11023689898 at 16 m |
| South Reserve N | 812640086 | 179° | NE, S, SW, SW | 2 | 21 m | 45 mph | 7982643394 | 11023689900 at 27 m |
| South Reserve S | 96032045 | 359° | SW, N, N, NE | 1 | 17.5 m | 25 mph | 7982643395 | 11023689892 at 22 m |

- SW is internally inconsistent. OSM reports three forward lanes but lists four turn instructions. Upstream way 1379416930 has four incoming lanes. Use four as the working interpretation and seek field confirmation. The SW to S right movement branches around the junction via one-way trunk link 361929225 from (−53.5,27.4) to (1.0,49.7). Do not add a duplicate right at the center.
- Each arm has a separate directional signal node about 6–7 m from the center. The center itself is tagged as a railway crossing. [Montana DOT](https://www.mdt.mt.gov/pubinvolve/docs/eis-ea/fonsi-brooks-south-russellintx-msla.pdf#page=135) records signal improvements at Brooks. [Missoula Redevelopment Agency minutes](https://mt-missoula3.civicplus.com/ArchiveCenter/ViewFile/Item/8014#page=5) independently describe signalization and dual turning lanes. These historical records do not establish current timings, precise geometry or individual protected phases.
- No direct center restriction relation found. Nearby only-right restriction 16238516 via 7579411899 is separate. Stop-line offsets, refuge islands and medians are unverified. Do not use the signal point as an exact stop line.
- Nearby building footprints include a casino northwest (810645183), a casino just east (538398081), a cafe farther east (538398079), a pizza restaurant southeast (538398082), and a motel northwest (810645179). Heights and facade appearance remain inferred. A point elevation cannot verify the skyline, which requires regional relief data and matching view bearings.

Independent nearest-cell sampling of the USGS one-arc-second 3DEP GeoTIFFs using the same cardinal distances between 1.5 and 17.5 km gives skyline angles of approximately 1.6° north, 3.5° east, 2.8° south and 3.7° west. The terrain pack agrees within 0.06°. These are unobstructed elevations before any artistic exaggeration, haze, local buildings or tree cover.
