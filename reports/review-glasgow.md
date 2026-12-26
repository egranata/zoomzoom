# Glasgow GPS independent review

The test started at Eugene’s Pizza (48.1944337, −106.6301787) and selected Red Barn Gifts (48.1915265, −106.6280947) in the running game. I used Godot 4.5.1 on Linux and disposable copies of pre-fix live scenery. No provider requests were made during the tests.

## Reproduction

The synthetic, cost and cache checks run without downloaded Glasgow scenery.

```bash
set -e
python3 -B tests/review/glasgow_source.py
export XDG_DATA_HOME=$(mktemp -d)
touch "$XDG_DATA_HOME/drive-cache-review"
for test in glasgow_weights drive_cache_tips drive_cache; do
    timeout 100 .deps/godot --headless --path game --fixed-fps 60 \
        --script "$PWD/tests/review/$test.gd" -- --menu
done
```

The real route check requires the local pre-fix photo tile fixtures for revision `20261220_080001_pt`. I used `FIX=/tmp/glas`. Its `m3` directory contained the two 3339 tiles. Its `profile/godot/app_userdata/Drive/m3` directory added both 3338 tiles. Both inputs include the original world4 index files and matching content objects. The optional `w5681` and `w5682` files are the 3338 raw vectors checked by SHA-256 in the source probe. These external fixtures are excluded from the commit.

```bash
set -e
python3 -B tests/review/glasgow_source.py "$FIX"
new_profile() {
    export XDG_DATA_HOME=$(mktemp -d)
    mkdir -p "$XDG_DATA_HOME/godot/app_userdata/Drive"
    cp -a "$1" "$XDG_DATA_HOME/godot/app_userdata/Drive/m3"
    touch "$XDG_DATA_HOME/glasgow-review"
}
route_probe() {
    local project="$1"
    shift
    timeout 80 .deps/godot --headless --fixed-fps 60 --path "$project" \
        --script "$PWD/tests/review/glasgow_route.gd" -- --menu "$@"
}
work=$(mktemp -d)
git archive fb2428e game | tar -x -C "$work"
cp -a game/bin game/.godot "$work/game/"
all="$FIX/profile/godot/app_userdata/Drive/m3"
new_profile "$all"
route_probe "$work/game" --offline-cache --no-route
new_profile "$FIX/m3"
route_probe game --offline-cache --no-route
new_profile "$all"
route_probe game --legacy --offline-cache
diff -qr "$all" "$XDG_DATA_HOME/godot/app_userdata/Drive/m3"
new_profile "$all"
route_probe game
route_probe game --offline-cache
```

## Results and retests

- At `fb2428e` I reproduced failure with all four relevant tiles cached. GPS requested eight neighbors and stopped at missing tile (3338, 5683). Neither short 6th Street span appeared in the northwest raw-vector import.
- The first importer trial allowed a `motorcar=no` span. Further negative tests admitted a parallel primary road through an underpass wall and a second tunnel crossing the candidate. I returned all three cases for correction. The final importer passed 29 synthetic cases in both input orders. Checks include 59.99, 60 and 60.01 m lengths, inaccessible approaches, missing approaches, no rail, clipped spans, footprints, conflicting roads and one-way direction. The two real west tiles produced two and zero qualifying spans respectively.
- With only the original east pair offline, the revised game offered a three-tile detour check. It reported missing cached coverage and kept Start navigation disabled. With all four older tiles offline, GPS offered a 1,566.58 m route through the 4th Street surface crossing and left the cache unchanged.
- Initially the preferred drive still used a track and alley after restoration of 6th Street. The alternate route is legitimate. OSM ways 830736607 and 171557916 share node 7756582214. I adjusted the negative test to remove both crossings and confirmed GPS then rejected the disconnected graph.
- After the routing cost changes, a zero-byte transfer budget with the importer enabled restored 6th Street from existing vectors. The running GPS selected a 1,623.16 m drive with 29 route points. It retained all four tiles, supported reverse routing and canceled cleanly. The same route returned after a disconnected restart. In both runs 216 probes on and beside the route at the rail crossing found asphalt and no body-height obstruction. The destination snapped to pavement 37.02 m (121 ft) from the supplied point.
- All 32 cost checks passed, including alternative paths one metre either side of the cost threshold, both input orders, restricted roads, isolated links and the real length of a partial service or track drive. The existing 144 junction checks and drive-cache suite also passed.

These checks exercise GPS acceptance, live tile mounting and physical clearance at the crossing. They do not measure full-route driving performance, validate a new network download or certify every possible railway layout.

## Additional implementation checks

I built the Linux release with `bash tools/export.sh` and ran the following drive in a disposable four-tile profile after the local upgrade.

```bash
timeout 70 dist/Drive --headless --fixed-fps 60 --script "$PWD/tests/glasgow.gd" -- --menu --offline-cache
```

The test steered the simulated car from the original spawn through both covered spans until the GPS arrival event. It expected no resets, gaps over one metre per frame, network attempts or deviations over four metres. The drive passed with a maximum deviation of 2.17 m and arrival at 1,611.08 m, within the 13 m arrival radius. The test used coordinates to isolate the drive from geocoder changes. Graphical appearance was not evaluated.

`python3 -B tests/fuel_source.py` passed all three importer checks. The existing `tests/router.gd` and `tests/map_gps.gd` headless regressions passed with no reported errors.
