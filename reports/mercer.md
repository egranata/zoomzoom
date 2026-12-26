# Mercer Street and I-5

Select **Seattle → Mercer Street** or run `dist/Drive -- --seattle --approach 5`. Drive east through Fairview. Stay left for the northbound approach or right to descend into the southbound bore. Both exit ramps also return to Mercer.

![Eastbound toward Fairview and the I-5 split](scenery/mercer.png)

## Reconstruction

The [Seattle bake](../docs/geo/m35.md) includes two previously omitted OpenStreetMap tunnel ways, 22768206 and 22768212, and skips two restricted connectors. The [WSDOT Exit 167 diagram](https://wsdot.wa.gov/mapsdata/tools/InterchangeViewer/pdf/SR005/005X167.pdf#page=3) is a layout reference. Deck levels, terrain beneath the hillside, wall profiles, lighting and guide boards are approximations. The exit overpass uses 5.1 m of lift to meet the neighboring lane. The game leaves gaps in elevated freeway barriers where another carriageway merges at a similar height.

The bundled [USDA NAIP image from The National Map](https://imagery.nationalmap.gov/arcgis/rest/services/USGSNAIPImagery/ImageServer/exportImage?bbox=-122.355955454%2C47.611307563%2C-122.316044546%2C47.638290109&bboxSR=4326&imageSR=4326&size=3072%2C3072&format=jpg&f=image&adjustAspectRatio=false&compressionQuality=92) spans 3 km square around local (0, −200). The pinned 3072 × 3072 JPEG in `game/art/slu.jpg` has SHA-256 `4c52784602256f8f3601482779be0c602ebe0ce3084320945f6003afded3b484`. The live mosaic may change. Use the bundled snapshot when rebuilding.

Terrain samples a softened image to suppress baked cars and stripes. Low flat roofs under 26 m sample the photo more closely. Color fades to procedural materials at the boundary. The bake finds 137 additional tree candidates near the interchange using green clusters and exclusion masks. Road paint and collision still use road geometry. Facades remain largely procedural, and tall roofs can be displaced in aerial imagery. No online inference or imagery service is required to play. Generating new regions on demand remains M3.7 work.

![A raised review camera shows the aerial roof textures, ground color and ramp geometry in the Linux build](scenery/mercer-overhead.png)

## Verification

Run `tools/export.sh`, then `python3 tests/mercer_drives.py --export` and `python3 tests/m35_drives.py seattle`. The four Mercer drives follow connected one-way centerlines in the compact. Outbound drives use the menu. Inbound drives place the vehicle at the mapped exit deck. Before the barrier correction, the southbound car hit a rail near (561, 238) and stopped before reaching the mainline. See the [independent collision and source review](review-mercer.md) for lane probes and limitations.

### Linux export results

The north and south drives reached 1,095 m and 1,086 m. The returns from the north and south reached 848 m and 1,212 m. All four stayed on asphalt with maximum tracking errors of 0.30, 0.33, 0.54 and 0.24 m respectively. The first grouped run ended with SIGTERM after the outbound cases. The two inbound cases passed on a separate rerun using the same export and controller.

For each row below use a fresh XDG data directory and run `dist/Drive --headless --fixed-fps 60 --script "$PWD/tests/review/NAME.gd" -- ARGS`.

| NAME | ARGS | Expected and observed |
| --- | --- | --- |
| selector | 1280 720 | All 20 starts selectable |
| split_menu | --menu | Switching regions and launching at different viewport sizes passed |
| m35_seattle | --menu | All five starts on asphalt and the I-90 tunnel stop intact |
| rollover | --track | Six high-speed rollovers recovered upright, two glancing impacts continued |
| rollover | --seattle --approach 4 | Recovery stayed on the bridge deck |

All 588 compressed bands matched their declared lengths, raw sizes and hashes. The catalog and terrain checksums matched and the 9,072 tiles had distinct coordinates. Vulkan captures show the road signs, tunnel interior and roof sampling. A raised camera exposes the limits of the street-level draw distance.

The repeated Denny Way test passed cold, warm and offline with two boundary transitions on each pass, zero failed loads and no loss of asphalt. Only the cold pass requested data, transferring 1,215,923 bytes.
