# Seattle landmark drives

Select **Seattle** on the left, then choose a start on the right. The two new starts briefly angle the chase camera toward the landmark. The camera straightens over the first 35 m. Steering always follows the car.

| Menu selection | Automated start | Route |
| --- | --- | --- |
| Space Needle | `--seattle --approach 6` | South on 5th Avenue North, past the museum and monorail. Continue across Denny, Spring and Madison toward Yesler. |
| Seattle Great Wheel | `--seattle --approach 7` | South on Alaskan Way past Union Street and Pier 57. Look right across the promenade. |
| South Lake Union | `--seattle --approach 1` | South along Westlake toward Denny. |
| Mercer Street | `--seattle --approach 5` | East to Fairview. Turn south toward Republican or continue to I-5. |

## Views from the Linux build

![Space Needle from Fifth Avenue North](scenery/space-needle.png)

The [Space Needle](https://www.spaceneedle.com/about/) stands about 184 m tall. The modeled profile uses three leg pairs, a central elevator shaft, a stepped observation deck and a spire. Its anchor comes from OSM way 12903132. The museum's curved metal panels, monorail beams and supports are approximations based on nearby footprints and rail alignments.

![Seattle Great Wheel from Alaskan Way](scenery/great-wheel.png)

The [Seattle Great Wheel](https://www.visitseattle.org/press/press-kit/seattles-major-attractions/) has 42 gondolas. The modeled rim follows OSM way 1582075567. The suspended cabins stay level as the wheel turns. Pier 57 has a pitched metal roof, waterfront facade and timber piles. This is the surface waterfront. [WSDOT placed SR 99 in a tunnel](https://wsdot.wa.gov/construction-planning/search-projects/sr-99-tunnel) when the viaduct was replaced. The underground drive is outside this scenery update.

![Westlake Avenue streetcar rails and Denny skyline](scenery/westlake-slu.png)

![Mercer Street heading to Fairview](scenery/fairview.png)

The core around Mercer, Westlake, Fairview, Republican and Denny adds storefronts, canopies, facade fins, reflected sky, streetcar tracks and 18 mapped tower components. Across the three districts, the bake adds 283 inferred street trees. Streetscape materials, trees, streetcar wiring and building details are interpretations. The screenshots show the current level of detail. The model lacks street-level photographic coverage, exact storefronts, a surveyed road surface and a complete distant skyline.

## Inputs and rebuilding

Follow the [Seattle bake](../docs/geo/m35.md). It uses the checked-in tower subset and aerial images. To rebuild the subset from the matching Seattle PBF, run the following in a fresh scratch directory from the repository root.

```sh
scratch=$(mktemp -d)
osmium extract -s complete_ways -b -122.353,47.604,-122.33,47.625 .deps/geo/seattle.osm.pbf -o "$scratch/core.osm.pbf"
osmium tags-filter "$scratch/core.osm.pbf" w/building:part -o "$scratch/parts.osm"
python3 -m tools.m3.seattle_parts "$scratch/parts.osm"
python3 -m tools.m3.seattle
```

The monorail centerline uses control points from the two mapped guideways including 293623341 and 916411049. The streetcar follows simplified sections of 34743863 and 170853813. Support placements allow for the game's lane widths. The rail meshes are decorative.

[USDA NAIP imagery via USGS](https://imagery.nationalmap.gov/arcgis/rest/services/USGSNAIPImagery/ImageServer/exportImage?bbox=-122.355955454%2C47.594218618%2C-122.316044546%2C47.621201164&bboxSR=4326&imageSR=4326&size=3072%2C3072&format=jpg&f=image&adjustAspectRatio=false&compressionQuality=92) extends the [SLU mosaic](mercer.md) to Elliott Bay. The 3072 × 3072 snapshot in `game/art/elliott.jpg` spans a 3 km square centered at local (0, 1700). SHA-256 is `71673339f1ae945537539522bf8e085da98fa5d195b347b9c4511e02972743da`. The live mosaic changes over time. Both images are bundled for offline use.

## Fifth Avenue correction

The eastern bridge profiles propagated along cross streets. Their approaches overlapped Fifth at different elevations, forming steps even where centerline nodes matched. The roadway now reduces the extra lift across the full intersection, retaining the bridge decks. A tapered binomial filter smooths the 40 m terrain grid along the steep southern blocks to keep the pavement above terrain. The [independent review](review-seattle-views.md) records the original failures, intermediate regressions, fixes and test coverage.

## Verification

```sh
tools/export.sh
python3 tests/seattle_views.py --export
python3 tests/m35_drives.py seattle
for test in selector split_menu m35_seattle m35_seattle_tiles; do
  args=--menu
  if [ "$test" = selector ]; then args="1280 720"; fi
  XDG_DATA_HOME=$(mktemp -d) dist/Drive --headless --fixed-fps 60 \
    --script "$PWD/tests/review/$test.gd" -- $args
done
```

The exported controller drives ran separately with the optional `Needle` and `Wheel` route filters. Both finished on asphalt without triggering a reset. Fifth covered 2,914 m with 1.01 m peak tracking error. Alaskan Way covered 633 m with 0.87 m peak error. Denny passed cold, warm and offline. The selector passed 22 choices. The split menu, seven Seattle launches, I-90 tunnel stop and three Seattle tile eviction cycles passed with zero failures.
