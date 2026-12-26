# M4.6 · Lake Washington and station access

The earlier [inventory](coverage-inventory.md) counted 21,437 Seattle ways outside the largest connected group. One component contained 20,485 ways around Bellevue. The importer had dropped public roads tagged as tunnels, including short covered parts of SR 520.

## Crossing Lake Washington

The Seattle pack now includes 19 one-way segments along SR 520 and its ramps plus the Island Crest Way exit on Mercer Island. All use original road nodes. A covered section opens only when the corresponding geometry is mounted. The portal stop remains active on older pinned maps. The Seattle catalog changed to `59cb55061778dd367d57464ee0d5d92e989498bac58b0e9f85d274fa7f767bb9`. The terrain, cell mask, start positions and portal list are unchanged.

Roads crossing over a lid receive estimated clearance and shared approach heights. At Montlake the merging ramp has an opening in the side wall. GPS includes the northern crossing, the I-405 approach and the East Channel route when planning between shores. The [independent review](review-m46.md) includes legacy snapshot tests and two GPS failures found and fixed during review.

The new inventory counted 943 Seattle ways outside the main component and 35 ramp ways with a loose end. Montana has one such ramp leading to private access and Elko has none. The [endpoint trace](ramp-review.md) accounts for all 42 original ends. Opening a bore requires a usable surface and clearance from other roads or buildings. The count of connected ways alone cannot establish driveability.

The [station checks](forecourts.md) cover the seven flagged entrances in Montana and Nevada. The remaining three tagged fuel stores kept their walls. The service-line distance flag still describes the underlying data because adding an apron does not create a new named road or change access permission.

## Verification

Run from the repository root. The repair generator requires the original Seattle extract in `.deps/geo` and osmium. The Seattle bake runs this step automatically. Reapplying to the same snapshot produced identical files.

```bash
PYTHONPATH=tools python3 -B -m m3.lids
python3 -B tools/coverage_audit.py
python3 -B tools/ramp_review.py --check
python3 -B tests/streets.py
bash tools/export.sh
export XDG_DATA_HOME=$(mktemp -d)
for mode in "" --offline-cache; do
    for direction in east west; do
        dist/Drive --headless --fixed-fps 60 --script "$PWD/tests/lake_drive.gd" -- --menu "--$direction" $mode
    done
done
```

The Linux Godot 4.5.1 export used the default compact and automatic detail. The script entered coordinates just beyond the portals, accepted in-game GPS guidance and steered toward the route with a speed target of 19 m/s. There was no randomized input. The test ends within four metres of the goal.

Both initial directions stopped near Medina where the DEM rose steeply from the lake. Blending the bridge approaches onto a common deck fixed the stops. The eastbound car then lost wheel contact for 15 frames near 92nd Avenue. Extending the road profile over the short DEM crest and applying it to the unraised road meshes eliminated that failure.

| Drive | GPS distance | Peak speed | Maximum centerline offset | Air / dirt samples |
| --- | ---: | ---: | ---: | ---: |
| East | 4.4 mi | 24.87 m/s | 0.47 m | 0 / 0 |
| West | 4.4 mi | 26.39 m/s | 2.50 m | 0 / 0 |

Both directions repeated after a disconnected restart with identical results and zero scenery requests. These are simulated driving checks. The deck heights are estimates. High-speed ride quality, real-world survey accuracy, and complete regional coverage remain open.

## M4.6b · Short ramps and adjacent streets

Seven additional covered ways restored twelve more endpoints. Seattle catalog `42a6938f51594b92baf5ed9cd5c511f0d48d62384fb9e11dec88f6247503d245` has 936 road records outside the largest undirected group, down from 943 after M4.6. That measure does not guarantee a legal route in either direction. The [endpoint trace and driving results](ramp-review.md) account for all 42 original flags.

The Bellevue bore uses a 6.4 m pavement without shoulders, shifted 0.75 m east for rendering and collision while preserving GPS nodes. At Beacon Hill the adjacent service lane shares the freeway profile. Seattle bridge rails now leave openings at streets on the same level. See the [independent clearance checks](review-m46b.md).

The exported game repeated all six drives from a fresh data directory and then with `--offline-cache` using `dist/Drive --headless --fixed-fps 60 --script "$PWD/tests/short_ramps.gd" -- --menu`. Both passes finished with zero failures, dirt samples, airborne samples or provider requests.

## M4.6c · Stacked interchanges

Seattle catalog `94bf52b110a4f70de31af151fc3ddac7591f2aa48ab0a9a652f01910f25fc62e` restores three one-way drives through four covered sections. Way 1067912206 remains open to the sky between the two Roanoke tunnels. At I-90/I-405, both lower ramps stay on the terrain surface. An additional 6.2 m of height for the upper roads tapers away between 78 and 190 m from the interchange core. All upper roads use the same offset at any given location to preserve the clearance between decks and avoid steps where adjacent lanes merge.

The first attempt applied a separate slope along each road. That reduced the clearance at one crossing over I-5 to about a metre. Raising those crossings still left obstacles along adjacent lanes and steep grades on East Roanoke Street. Extending a common plateau west over the steep approach resolved the remaining grade regressions. The [independent comparison](review-m46c.md) measured 57,680 samples within 310 m of the two interchanges. There were no new flags. The 363 flags also present on the previous map still need investigation.

### Outstanding access

The [source trace](ramp-review.md) lists every remaining ramp end. Four lie at coverage boundaries and one leads to private property. Ten lead into omitted tunnels and two into building passages. For example, ramp 160640896 runs alongside the missing four-lane I-90 tunnel 160637562 on Mercer Island. Their eastern portal centers are only about 9.5 m apart. The estimated pavement widths total 17.5 m before shoulders and walls. Separate full-width tunnel meshes would overlap. The ramp needs a shared cross-section or verified narrower geometry. These connections remain unavailable in GPS.

### Final regression checks

The final inventory counts 935 Seattle road records outside the largest connected group. Reapplying the bake left the catalog unchanged. The coverage audit, ramp trace and four street tests passed. The exported client passed nine short ramp drives and nine fuel access legs on each run with zero failures. The earlier crossing and lane scans passed again with 9,859 and 12,176 samples respectively.

```bash
set -e
PYTHONPATH=tools python3 -B -m m3.lids
python3 -B tools/coverage_audit.py
python3 -B tools/ramp_review.py --check
python3 -B tests/streets.py
bash tools/export.sh
export XDG_DATA_HOME=$(mktemp -d)
for test in review/m46b_parallel review/m46b_lanes review/m46_corridor; do
    dist/Drive --headless --fixed-fps 60 --script "$PWD/tests/$test.gd" -- --menu
done
for test in short_ramps forecourts; do
    export XDG_DATA_HOME=$(mktemp -d)
    for mode in "" --offline-cache; do
        dist/Drive --headless --fixed-fps 60 --script "$PWD/tests/$test.gd" -- --menu $mode
    done
done
```
