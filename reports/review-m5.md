# M5 independent traffic review

I used Linux, Godot 4.5.1, the ordinary compact and disposable profiles. The final runs used the isolated M5 Linux export. The tests measure vehicle poses, actual pavement contacts and GPS/UI behavior independently of the implementation tests. The installed Elko map comes from the local package. A fresh profile with `--offline-cache` can lack its copied chunks, so that flag is reserved for the prepared Glasgow fixture.

## Reproduce

Build this revision with `bash tools/export.sh` and run from the repository root.

```bash
set -e
probe() {
    local test="$1"
    shift
    export XDG_DATA_HOME=$(mktemp -d)
    touch "$XDG_DATA_HOME/m5-review"
    if [[ "$test" == live ]]; then
        cp -a "$GLASGOW/godot" "$XDG_DATA_HOME/"
    fi
    timeout 135 dist/Drive --headless --fixed-fps 60 \
        --script "$PWD/tests/review/m5_$test.gd" -- --menu "$@"
}
for test in lanes contact pass player controls; do probe "$test"; done
probe flow --long
probe flow --long --heavy
probe flow --long --merge
# Use the upgraded Glasgow profile described in review-glasgow.md.
GLASGOW=/tmp/glas/final
probe live --offline-cache
```

## Observations

The long runs cover 1,800 simulation seconds each with initial planner seed 52391, 15 motion samples per second and an accelerated signal clock. The parked player's position leaves the test lanes clear. Each sample tests oriented chassis interiors (3.8 by 1.6 m), spawn separation, signal exclusivity and stalled cars. At Brooks and South Reserve, an independent detector checks the car nose against the 20.6 m stop bars, with 0.4 m longitudinal and 0.5 s phase-change tolerance. At the westbound I-80 merge near node 137662005, two gates measure approach and downstream travel. The ramp path enters from the right.

| Scenario | Distinct vehicles | Observed crossings | Longest sampled stop |
| --- | ---: | --- | ---: |
| Brooks, Normal | 640 | 123 across all four approaches | 33.1 s |
| Brooks, Busy | 958 | 177 across all four approaches | 41.7 s |
| Elko, Normal | 1,024 | 30 via ramp and 93 on mainline | 22.7 s |

No sampled interior overlaps, conflicting greens, entries on settled red or waits over two full cycles survived retest. Normal and Busy both produced three-car queues. Respectively 70 and 102 previously stopped cars crossed a bar before the observation window ended.

- An early Busy run left a car waiting 119.7 seconds near (1.23, −23.61). I sent this to the implementer. The exit check now tests actual vehicle extents. I also removed extra background physics steps from the accelerated test. The original Elko parking fixture put the player 2.48 m from a tertiary road center, causing a 90.5 s obstruction. The free-flow rerun moved the parked player away from the road.
- I expected 16 legal Brooks lane connections. All matched manually enumerated destination approaches and lanes. All 1,376 wheel probes found asphalt. My initial probe used an unreliable scene parent name, so I switched to the collision surface metadata. Synthetic one-way, directional mph, forbidden and mandatory turns passed.
- In a separate westbound I-80 check I parked the player on the outer lane of way 704700830. The AI refused all three prohibited lane markings and an overtaking ban on a disposable approach copy. On the unrestricted road the same car braked, moved left and passed the player by over eight metres. The closest centre separation was 3.50 m and no contact occurred.
- Holding W through a red at Brooks entered at 30.57 m/s and exited at 34.53 m/s. No resets, interruptions or banner appeared. I held new spawns during this violation to isolate signal enforcement.
- On I-80 I faced an oncoming car at 17 m/s. Its driver braked, the bodies exchanged momentum at frame 69 and the same vehicle recovered after I reversed away. The player stayed upright. A duplicate spawn was refused, and Off removed the body. I increased the fixture's initial separation from 40 to 48 m because 40 m was inside the freeway spawn exclusion.
- Cancel and apply in launcher settings, rapid changes while paused, persistence, resuming, stale navigation and return to menu passed. Signals reached all-red while traffic was off. Brooks to North Higgins estimated 421 s with traffic off and 502 s with Busy. A queue straddling a segment seam counted once. Cars behind, opposing, laterally removed or beyond range had no additional effect.
- The cached Glasgow start produced 21 distinct cars, movement over 20 m and zero requests. The fixture is external to version control.

These are sampled planner runs plus separate real physics and UI checks. They do not certify every junction, every signal transition at sub-frame resolution, graphical continuity, full-region performance, every passing opportunity, vehicle damage or disabled-car towing. The latter two are M6 work.

## Additional integration and rendering checks

The implementation run used a fresh profile for each test. Running `tests/eta.gd`, `tests/router.gd`, `tests/map_gps.gd`, `tests/review/long_gps.gd` (profile marked `long-review`) and `tests/review/guidance_flow.gd` with `.deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/eta.gd" -- --menu` and the corresponding script paths passed. These covered directional speed units, progress along a route, old save data, the long-trip request boundary, changing destinations and 52 guidance checks.

An early graphical run showed few nearby moving cars despite the expected active count. Initial placement now samples the road ahead before filling other lanes. On the combined build, this test froze each scene and compared the same view with the traffic layer visible and hidden. The first trial accidentally included the pause overlay, so I hid it before comparing.

```bash
export XDG_DATA_HOME=$(mktemp -d)
touch "$XDG_DATA_HOME/traffic-test"
.deps/godot --fixed-fps 20 --path game --resolution 940x529 \
    --script "$PWD/tests/traffic_view.gd" -- --menu --offline-cache
```

At Normal density all three scenes had 19 active vehicles. Brooks, downtown Elko and Westlake had a car in view within 54, 42 and 29 m respectively, with 219, 401 and 775 changed pixels. The check requires at least 20 changed pixels and a nearest in-view car within 120 m. This is a startup visibility check only.
