# M4.6 · Ramp endpoint review

The [prior inventory](coverage-inventory.md) found 41 ramp ways with degree-one endpoints. There were 42 such ends because Seattle way 1067912206 had two. Statewide OpenStreetMap data identifies a continuation at every end. The city extract alone missed the continuations of two ways at the north edge.

| Finding | Ends | Disposition |
| --- | ---: | --- |
| Tunnel | 35 | Twenty-five joined through fourteen source ways. Ten await grade, crossing or portal work. |
| Building passage | 2 | Both meet a building footprint. Opening the route requires verified ground-level clearance. |
| Outside installed cells | 4 | Two on the northern I-405 edge, two on the southern SR 509 edge. No artificial edge junctions. |
| Restricted continuation | 1 | Humdinger Lane in Montana is private on the source snapshot. Retain access restrictions. |

M4.6 joined five ends across SR 520 links 424807773 and 1249280748 and the Island Crest Way exit 160643778 on Mercer Island. M4.6b joined a further twelve ends. M4.6c joined eight more, including both ends of way 1067912206. The remaining 17 flags affect 17 ways. They include ramps with additional unmodeled tunnel segments beyond the first portal. A graph edge across a missing bore alone would let GPS direct the driver into terrain, another carriageway or a building.

## Reproduce the trace

Run `python3 -B tools/ramp_review.py --check` from the repository root with osmium-tool and the pinned Geofabrik PBFs in `.deps/geo` or specify `--cache`. The script checks the Washington and Montana SHA-256 values in `SOURCES`, replays the M4.5 tunnel exclusion except for the two Mercer Street bores, derives loose ends from shared node IDs and uses `osmium getparents` to identify adjacent ways. It reports the ramp continuation where a service way also joins. It checks that newly joined ends use that same source way and rejects new loose ramp ends. This tests topology independently of the visual overlay. It does not establish clearance or turn legality.

## Drive and direction check

```bash
export XDG_DATA_HOME=$(mktemp -d)
for mode in "" --offline-cache; do
    .deps/godot --headless --path game --fixed-fps 60 --script "$PWD/tests/ramp_review_drive.gd" -- --menu $mode
done
```

The default compact started 24 m before the westbound bore and followed the public one-way exit through its mapped portals, stopping the test 20 m beyond the far portal. Both runs recorded 159.37 m of longitudinal progress at up to 12.79 m/s, 0.47 m maximum lateral error and zero dirt, airborne samples or network requests. The isolated three-way router initially rejected the forward route because all tunnels were excluded. After the reviewed crossing exception it returned a 161.19 m route to the target 22 m past the bore and rejected reverse travel in both runs.

## M4.6b · Six additional short ramp drives

```bash
export XDG_DATA_HOME=$(mktemp -d)
for mode in "" --offline-cache; do
    .deps/godot --headless --path game --fixed-fps 60 --script "$PWD/tests/short_ramps.gd" -- --menu $mode
done
```

The test launches the installed Seattle region, loads each approach, covered span and departure by OSM ID, verifies forward routing and rejects reverse routing on the isolated chain. It places the compact 20 m before the portal and steers along the road centerline through the full bore to at least 14 m beyond the far portal. The six crossings use seven restored source ways. The Bellevue pair meets at a shared node inside the tunnel.

| Covered way IDs | Covered distance | Driven distance | Maximum centerline error |
| --- | ---: | ---: | ---: |
| 4722412 | 117.51 m | 151.57 m | 0.21 m |
| 4722415 | 119.63 m | 153.74 m | 0.22 m |
| 30617899 and 966771537 | 284.37 m | 318.41 m | 0.14 m |
| 4810356 | 125.79 m | 159.81 m | 0.18 m |
| 621898610 | 48.53 m | 82.56 m | 0.11 m |
| 160634187 | 144.16 m | 178.17 m | 0.28 m |

The fresh and offline runs passed all six drives with zero dirt, airborne samples or network requests. Peak speed stayed below 8.67 m/s. No single physics step exceeded 0.15 m. Centerline drives do not establish all-lane clearance or the drivability of cross streets.

## M4.6c · Roanoke and I-405

The short ramp suite now includes three more drives. To repeat these separately, use the following commands.

```bash
export XDG_DATA_HOME=$(mktemp -d)
for mode in "" --offline-cache; do
    for id in 4637363 4744435 31884787; do
        .deps/godot --headless --path game --fixed-fps 60 --script "$PWD/tests/short_ramps.gd" -- --menu $mode --only "$id"
    done
done
```

| Covered way IDs | Covered distance | Driven distance | Maximum centerline error |
| --- | ---: | ---: | ---: |
| 4637363 and 1067912205 | 179.45 m | 230.41 m | 0.21 m |
| 4744435 | 132.98 m | 167.09 m | 0.22 m |
| 31884787 | 106.32 m | 140.45 m | 0.36 m |

After the Roanoke and I-405 overpass lift adjustments I reran all three drives in both modes. The Roanoke drive includes a 16.96 m open-air connector on way 1067912206 between its two covered spans. Each route uses the full installed approach and departure geometry for steering and direction checks. Forward routing succeeded and the isolated chains rejected reverse travel on both runs. The three centerline drives stayed on asphalt with zero airborne samples and no network requests. Peak speed stayed below 8.69 m/s and the largest physics step was less than 0.15 m.

## Source way IDs

| Region | Ramp | Endpoint node | Next or previous source way | Reason | Current topology |
| --- | --- | --- | --- | --- | --- |
| Seattle | 1029251075 | 698418510 | 679646110 | outside cells | unjoined |
| Seattle | 1067912206 | 9804013460 | 4637363 | tunnel | joined |
| Seattle | 1067912206 | 9804013461 | 1067912205 | tunnel | joined |
| Seattle | 1165641298 | 1835833513 | 30617899 | tunnel | joined |
| Seattle | 1179848485 | 10958213943 | 1249280748 | tunnel | joined |
| Seattle | 14382132 | 5875079852 | 621898610 | tunnel | joined |
| Seattle | 160634175 | 1727193290 | 160643778 | tunnel | joined |
| Seattle | 160634196 | 1726883001 | 160634187 | tunnel | joined |
| Seattle | 160640906 | 1726882961 | 160640896 | tunnel | unjoined |
| Seattle | 160643780 | 1726893695 | 160643778 | tunnel | joined |
| Seattle | 160643782 | 308994069 | 160634187 | tunnel | joined |
| Seattle | 171121251 | 1822049809 | 106927268 | tunnel | unjoined |
| Seattle | 174582796 | 6985001240 | 746395735 | outside cells | unjoined |
| Seattle | 243738295 | 5296760192 | 548597249 | tunnel | unjoined |
| Seattle | 30617902 | 288919725 | 966771537 | tunnel | joined |
| Seattle | 31884808 | 30234557 | 31884787 | tunnel | joined |
| Seattle | 344287120 | 1727193275 | 160640896 | tunnel | unjoined |
| Seattle | 428064426 | 4272135141 | 6337786 | outside cells | unjoined |
| Seattle | 428227916 | 1822049816 | 171121268 | tunnel | unjoined |
| Seattle | 428239630 | 9116433566 | 986179115 | outside cells | unjoined |
| Seattle | 437530484 | 30102552 | 4810356 | tunnel | joined |
| Seattle | 439148783 | 30078788 | 4722412 | tunnel | joined |
| Seattle | 439148787 | 30078800 | 4722415 | tunnel | joined |
| Seattle | 4636141 | 29464212 | 424807773 | tunnel | joined |
| Seattle | 4637359 | 29484803 | 4637363 | tunnel | joined |
| Seattle | 4722416 | 30078802 | 4722415 | tunnel | joined |
| Seattle | 4725280 | 30102557 | 4810356 | tunnel | joined |
| Seattle | 4729715 | 30078790 | 4722412 | tunnel | joined |
| Seattle | 4744405 | 30234556 | 31884787 | tunnel | joined |
| Seattle | 4744413 | 30234624 | 4744435 | tunnel | joined |
| Seattle | 4744417 | 30234507 | 4744435 | tunnel | joined |
| Seattle | 4810376 | 30888242 | 4810379 | tunnel | unjoined |
| Seattle | 4848619 | 29484817 | 1067912205 | tunnel | joined |
| Seattle | 531647128 | 1726883195 | 42856600 | tunnel | unjoined |
| Seattle | 561381711 | 10958213939 | 1249280748 | tunnel | joined |
| Seattle | 608799189 | 5767180632 | 608799188 | building passage | unjoined |
| Seattle | 621898611 | 2516561450 | 621898610 | tunnel | joined |
| Seattle | 635713741 | 6211924167 | 635718966 | tunnel | unjoined |
| Seattle | 96260967 | 1115816551 | 106927268 | tunnel | unjoined |
| Seattle | 96260970 | 1115816566 | 96260963 | tunnel | unjoined |
| Seattle | 98239862 | 1136502915 | 223565743 | building passage | unjoined |
| Montana | 1541091922 | 14029486745 | 5801206 | restricted | unjoined |
