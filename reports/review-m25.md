# Independent M2.5 review

## Advancement criteria

1. At Brooks and Reserve compare all four approaching views against the [M2 evidence sheet](m2-evidence.md), the [USGS NAIP](https://imagery.nationalmap.gov/arcgis/rest/services/USGSNAIPImagery/ImageServer) ground sample and earlier captures. Look for distinct roof profiles, frontages, commercial signs, lot placement, nonuniform planting and pavement. Maintain signal visibility, readable paint and physical access from every approach. Screenshots and physical tests complement each other. Name labels alone cannot establish recognizability.
2. After inspecting those views, check the same visual treatment through Lolo. Compare a rural reach with commercial approaches. Verify the southbound PBF path and actual road surface through both divided and undivided parts and the US 12 split.
3. For downtown compare street and river geometry, bridge approaches, landmark locations and massing against independent geographic evidence. Verify continuous access, road labels, map and car recovery beyond Brooks and Reserve. Check native performance and re-run earlier releases' controls and drive checks.

## Reference details

- The [Missoula Redevelopment Agency memo](https://www.ci.missoula.mt.us/DocumentCenter/View/33109/Lucky-Diamond-3700-Brooks-Memo) identifies Lucky Diamond as a former service station with brick frontage on the southeast corner. The current snapshot places Montana Lil’s to the northwest, City Brew east along Brooks and the pizza restaurant on the southeast approach. The aerial sample distinguishes broad parking areas east from golf course greens to the northwest.
- [DJ&A’s project description](https://www.djanda.com/project/south-reserve-pedestrian-crossing/) describes a steel arch over Reserve with a roughly 58 m main span and 215 m ramp-to-ramp distance. OSM cycleway 810897580 crosses Reserve north of the junction. OSM way 53900290 is a disused rail line at the junction. The [historical report](https://930kmpt.com/intersection-at-reserve-and-brooks-closed-for-repairs-sunday-april-8/) documents the crossing but cannot establish contemporary rail operations.
- The [Montana History Portal](https://www.mtmemory.org/nodes/view/135275) identifies Beartracks Bridge on Higgins and the Clark Fork. The [Downtown Missoula guide](https://www.missouladowntown.com/wp-content/uploads/2025/06/DMP-Guide-042925-1.pdf) illustrates downtown landmarks. Independent extraction of the original statewide PBF identifies the Wilma Theatre 112540284 at 31.4 m, the Florence 767445681 at 26.5 m, First Interstate Bank 112540283 at 24.38 m, courthouse 124767159, Caras Park 172098818 and Northern Pacific depot 671009338.
- Building names and geometry from © OpenStreetMap contributors, [ODbL](https://www.openstreetmap.org/copyright). Historical views help assess character. They do not establish the current facade colors or tenancy.

## Reproduction

Run from the repository root with the frozen XML, statewide PBF, Pillow and pinned Godot. See [the prior test sequence](review-lolo.md) for driving, map and export checks.

```sh
export XDG_DATA_HOME=$(mktemp -d)
python3 tests/review/m25_places.py
.deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/m25_scene.gd"
```

## Phase 1 · Brooks and South Reserve

The first 101 place records and 24 interior tenant nodes matched independent XML checks, including seven named business classifications. All six sampled building names had line of sight from at least one of the four road approaches. I checked 529 nearby trunk positions against collision, paired near and distant instance counts and checked 304 lane clearance points under the new bridge. The original junction and physical turn regressions passed.

Two assumptions in the initial review script were corrected. Lane paint uses primary UVs without a second set, and the headless dummy renderer did not supply instance positions. Collision was retested against the original dataset positions, including the shortened shrub near Montana Lil's.

The initial north and south images showed missing crossing paint and obscured lettering. Revised desktop captures restored the north approach’s four arrow markings, stop bar, crosswalk and storefront lettering. The arch view shows the two-rib structure, vegetation and nearby auto shop. The south image shows distinct frontages and improved roadside detail. Parked vehicles are still simplified. These observations support advancing to the corridor. They do not substitute for recognition by a local driver.

## Phase 2 · US 93 to Lolo

The corridor-stage catalog matched 245 building records and 89 interior tenant nodes. I flagged two paint batches whose ends exceeded the culling distance and 14 signs placed inside footprints. After corrections the visibility test found no outlying paint batches or interior signs. Rays from the highway had sightlines to Havoline, Florence Coffee, Hayloft and Tractor Supply. Five guide signs include US 12 west on both approaches. The desktop views separate the commercial reach, with its stores, intersecting streets and guide boards, from the open valley with distant hills and scattered trees. Plantings and ground colors are approximations.

After the city expansion I repeated the 15,382.71 m US 93 surface test. All 110,621 samples hit asphalt. The Brooks and Reserve four-way drives, 16 physical intersection paths, slip lane and 14 Lolo turn paths passed. The tree instance test now compares both model distances with all trees from **resident** tiles, since the full city loads in stages. The 529 nearby trunk checks remain unchanged.

## Phase 3 · City and downtown

- I sampled all TIGER municipality vertices and scanlines at 20 m spacing. The pack included all 1,858 sampled cells. These checks do not establish completeness of every street, building or surface in those cells.
- I extracted ten features independently from the Montana PBF. Seven downtown footprints and three Higgins ways matched by name and vertex positions, including the bridge tag. The three tagged heights matched. City place checks matched 2,088 records and 678 contained tenant nodes.
- Forward and reverse graph searches connected Brooks and Reserve to Lolo and downtown. A separate search restricted to Brooks and Higgins found 213 segments. After advancing tile focus along this path, all 16,581 right-lane pavement samples over 5,208.69 m hit asphalt. Automatic steering and turn restrictions remain outside this geometry check.
- First launch exposed uninitialized road geometry when streaming. After correction, physical key events 8, 7, 9, 6, 8, 1 located the car on asphalt with correct HUD text. Both visits to Beartracks passed 3,355 deck height and surface probes and 12 lateral railing checks each. I raised the ray origin to 13 m above the channel to include the elevated deck.
- Physical roof checks passed for the Wilma, First Interstate Bank, Florence, County Courthouse and Northern Pacific Depot. The Wilma and Florence text was present. Desktop captures showed the bridge rails and water, downtown skyline, Wilma blade sign and courthouse dome. Storefronts still repeat, with simplified façades and sparse street furniture.
- The relocated Linux package passed M0 launch and M1 cold/warm 971-tick track replay. All four Brooks and Reserve approaches crossed under power and invalid approach 10 was rejected. Map-open drive resets on 8, 7, 9, 6 and back to 8 all stayed on asphalt, including two 263.5 m Beartracks drives. The 610-tick map-on and map-off pairs at starts 5 and 6 matched to 2 cm and 0.02 mph. Headless simulation does not measure GPU frame rate.

### Interrupted loading

I interrupted background work every three simulation ticks with 9, 5, 8, 3, 6, 7, 4, 9, 8, 1, 7. All eleven jumps landed on pavement. One run observed ten interruptions with incomplete road batches and eleven with partial building tiles. Once loading settled, every sampled road and tile within 750 m of the destination was present. The repeat checks found no duplicate city signs, missing landmark roofs or losses of bridge pavement or railing. Queue drain time varies with CPU load. [Higgins](m25/higgins.png), [Beartracks](m25/beartracks.png), [West Broadway](m25/courthouse.png) and [Lolo](m25/lolo.png) show representative desktop views.

## Repeat the city checks

Run from the repository root with the local Montana extract, municipality ZIP, clipped XML, prepared project, Godot and exported package in place. Using a temporary XDG directory avoids relying on an existing user profile.

```bash
export XDG_DATA_HOME="$(mktemp -d)"
python3 tests/review/m25_city.py "$XDG_DATA_HOME/route.json"
python3 tests/review/m25_places.py
for test in m25_scene m25_downtown m2_scene m2_turns lolo_scene; do
  timeout 90 .deps/godot --headless --fixed-fps 60 --path game \
    --script "$PWD/tests/review/$test.gd" -- --missoula --lolo --stress || exit 1
done
timeout 90 .deps/godot --headless --fixed-fps 60 --path game \
  --script "$PWD/tests/review/m25_route.gd" -- --missoula "$XDG_DATA_HOME/route.json"
for test in m0_godot m1_export m2_export lolo_export m25_export; do
  python3 "tests/review/$test.py" || exit 1
done
```

## Release sign-off

The source regression suite and all five package checks passed after the streaming change. The packaged replay also verified rapid resets 9, 6, 8, 7, 6, 9, 8 at four ticks per destination. I recommend this build for hands-on evaluation. This review covers sampled geography and driving behavior. Desktop frame timing and local recognition still require separate evaluation.

Reviewed SHA-256 for `dist/Drive.pck` was `a9ab5f950bf190252c1b3760d707bf1df4fd67c0a81271cae66359f53b20cecc`.
