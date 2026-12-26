# M4.6 · Ramp endpoint review

The [prior inventory](coverage-inventory.md) found 41 ramp ways with degree-one endpoints. There were 42 such ends because Seattle way 1067912206 had two. Statewide OpenStreetMap data identifies a continuation at every end. The city extract alone missed the continuations of two ways at the north edge.

| Finding | Ends | Disposition |
| --- | ---: | --- |
| Tunnel | 35 | All 35 now share their intended OSM node with a restored way. |
| Building passage | 2 | Both continue through their mapped passages. The 11th Avenue Southwest passage leads to a private road. |
| Outside installed cells | 4 | Extended the installed grid at the northern I-405 and southern SR 509 edges. All four now join. |
| Restricted continuation | 1 | Humdinger Lane in Montana is private on the source snapshot. Retain access restrictions. |

M4.6 joined five ends across SR 520 links 424807773 and 1249280748 and the Island Crest Way exit 160643778 on Mercer Island. M4.6b joined a further twelve ends. M4.6c joined eight more, including both ends of way 1067912206. M4.6d joined sixteen more, leaving only the intentional private-road end on Humdinger Lane. These results cover the original 42 flags. They measure shared node identity and access. Physical and routing checks are separate.

## Reproduce the trace

Run `python3 -B tools/ramp_review.py --check` from the repository root with osmium-tool and the pinned Geofabrik PBFs in `.deps/geo` or specify `--cache`. The script checks the Washington and Montana SHA-256 values in `SOURCES`, omits the M4.6d edge additions and replays the M4.5 tunnel exclusion except for the two Mercer Street bores, derives loose ends from shared node IDs and uses `osmium getparents` to identify adjacent ways. It reports the ramp continuation where a service way also joins. It checks that newly joined ends use that same source way and rejects new loose ramp ends. This tests topology independently of the visual overlay. It does not establish clearance or turn legality.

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

## M4.6d · Boundary extensions and restricted exits

The original installed mask cut two interchanges. The importer now includes 16 additional 250 m cells, adding 119 ways across four affected bands. Both edge areas fit within the existing Seattle terrain. The public source is the same statewide Washington PBF used for the endpoint check. The city extract omits two northern continuations. The new areas include mapped roads, traffic-signal nodes, building outlines and parking lots. Estimated building heights and the bridge tapers at Juanita-Woodinville Way are approximate. Only links with a reviewed onward connection are added. More distant exits still require streaming.

The Washington snapshot tags 11th Avenue Southwest way 223565744 as private. Its one-way entry through ramp 98239862 and passage 223565743 has no public way out. Montana's ramp 1541091922 terminates on the explicitly private Humdinger Lane way 5801206. Both entries receive a roadside warning. The location picker skips them and GPS does not route drivers down these one-way approaches. The physical road remains present.

To reproduce the edge import, run the following on the pinned Washington source. This checks repeatability on a disposable copy and compares all four output bands to the installed versions.

```bash
tmp=$(mktemp -d)
git archive e86d995 game/m3/seattle | tar -x -C "$tmp"
PYTHONPATH=tools EDGE_ROOT="$tmp" python3 -B - <<'PYTEST'
from os import environ
from pathlib import Path
from m3.edges import apply
p = Path(environ['EDGE_ROOT']) / 'game/m3/seattle'
apply(p)
first = (p/'catalog.sha256').read_text()
apply(p)
assert first == (p/'catalog.sha256').read_text()
for band in ('11_-13', '11_-14', '0_14', '0_15'):
    assert (p/(band+'.bin')).read_bytes() == (Path('game/m3/seattle')/(band+'.bin')).read_bytes()
PYTEST
export XDG_DATA_HOME=$(mktemp -d)
for mode in "" --offline-cache; do
    .deps/godot --headless --path game --fixed-fps 60 --script "$PWD/tests/interchange_edges.gd" -- --menu $mode
done
```

The first rebuild reordered roads when adding an adjacent band. Sorting by way ID fixed this. Both catalog digests then matched, as did all four installed bands. The first vehicle assertion compared the requested coordinate directly with the first physics sample, which ignored the launcher's padding around segment ends. The check now measures progress from the actual road spawn. Both the first launch and offline restart passed all four drives and both private-entry checks with identical results. The physical tests require the intended approach, asphalt throughout the crossing, no pause or network request and travel at least 38 m beyond the formerly disconnected node. Each isolated ramp chain must route forward and refuse reverse travel. The private-entry checks require both warning signs, no eligible spawn and no public routing edges on those terminal chains.

| Connection | Driven distance | Maximum lateral error |
| --- | ---: | ---: |
| 428239630 to 986179115 | 58.29 m | 0.07 m |
| 679646110 to 1029251075 | 68.99 m | 0.20 m |
| 174582796 to 746395735 | 68.74 m | 0.05 m |
| 6337786 to 428064426 | 67.28 m | 0.20 m |

The table below also includes the other twelve repaired ends, ten tunnels and two building passages. The boundary drives do not establish physical clearance in those tunnels.

## Source way IDs

| Region | Ramp | Endpoint node | Next or previous source way | Reason | Current topology |
| --- | --- | --- | --- | --- | --- |
| Seattle | 1029251075 | 698418510 | 679646110 | outside original cells | joined |
| Seattle | 1067912206 | 9804013460 | 4637363 | tunnel | joined |
| Seattle | 1067912206 | 9804013461 | 1067912205 | tunnel | joined |
| Seattle | 1165641298 | 1835833513 | 30617899 | tunnel | joined |
| Seattle | 1179848485 | 10958213943 | 1249280748 | tunnel | joined |
| Seattle | 14382132 | 5875079852 | 621898610 | tunnel | joined |
| Seattle | 160634175 | 1727193290 | 160643778 | tunnel | joined |
| Seattle | 160634196 | 1726883001 | 160634187 | tunnel | joined |
| Seattle | 160640906 | 1726882961 | 160640896 | tunnel | joined |
| Seattle | 160643780 | 1726893695 | 160643778 | tunnel | joined |
| Seattle | 160643782 | 308994069 | 160634187 | tunnel | joined |
| Seattle | 171121251 | 1822049809 | 106927268 | tunnel | joined |
| Seattle | 174582796 | 6985001240 | 746395735 | outside original cells | joined |
| Seattle | 243738295 | 5296760192 | 548597249 | tunnel | joined |
| Seattle | 30617902 | 288919725 | 966771537 | tunnel | joined |
| Seattle | 31884808 | 30234557 | 31884787 | tunnel | joined |
| Seattle | 344287120 | 1727193275 | 160640896 | tunnel | joined |
| Seattle | 428064426 | 4272135141 | 6337786 | outside original cells | joined |
| Seattle | 428227916 | 1822049816 | 171121268 | tunnel | joined |
| Seattle | 428239630 | 9116433566 | 986179115 | outside original cells | joined |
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
| Seattle | 4810376 | 30888242 | 4810379 | tunnel | joined |
| Seattle | 4848619 | 29484817 | 1067912205 | tunnel | joined |
| Seattle | 531647128 | 1726883195 | 42856600 | tunnel | joined |
| Seattle | 561381711 | 10958213939 | 1249280748 | tunnel | joined |
| Seattle | 608799189 | 5767180632 | 608799188 | building passage | joined |
| Seattle | 621898611 | 2516561450 | 621898610 | tunnel | joined |
| Seattle | 635713741 | 6211924167 | 635718966 | tunnel | joined |
| Seattle | 96260967 | 1115816551 | 106927268 | tunnel | joined |
| Seattle | 96260970 | 1115816566 | 96260963 | tunnel | joined |
| Seattle | 98239862 | 1136502915 | 223565743 | building passage | joined |
| Montana | 1541091922 | 14029486745 | 5801206 | restricted | unjoined |
