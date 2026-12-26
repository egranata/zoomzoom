# M5.5 independent pedestrian review

Godot 4.5.1 on Linux, compact, Normal traffic, new disposable profiles. I recorded world positions, changes of walking state, the signal clock, vehicle heading and relative clearance. The tests include direct game input, accelerated movement, a forced player incursion, and deliberate obstruction of all safe retreats.

## Reproduce

```bash
set -e
check_street() {
    local test="$1"
    shift
    export XDG_DATA_HOME=$(mktemp -d)
    touch "$XDG_DATA_HOME/m5-review"
    if [[ "$test" == m5_live ]]; then
        cp -a "$GLASGOW/godot" "$XDG_DATA_HOME/"
    fi
    timeout 150 .deps/godot --headless --fixed-fps 60 --path game \
        --script "$PWD/tests/review/$test.gd" -- --menu "$@"
}
for index in 15 10 0; do check_street m55_streets "$index"; done
check_street m55_switch
check_street m5_flow --long --walk
# Optional external fixture from review-glasgow.md
GLASGOW=/tmp/glas/final
check_street m5_live --offline-cache --walk
```

## Findings and retests

- The first draft produced zero people on all four initial probes, including North Higgins with 23 candidate paths. Raycasts returned anonymous scene parents, which the importer mistook for missing sidewalks. I reported this to the implementer. After adding explicit sidewalk metadata, North Higgins, Downtown Elko and South Lake Union each produced 12 people. Brooks and Reserve produced nine people along the initial approach.
- I expected new crossings to start only during the parallel green, pedestrians to clear before conflicting green and drivers to detect a crossing on their own level. Across 165 seconds at each of the three downtown sites, sampled at 10 Hz, all these checks passed. The Missoula, Elko and Seattle runs used 1, 4 and 6 signalized sites respectively. They completed 3, 14 and 21 crossings. One additional Seattle crossing was underway when sampling ended. AI drivers yielded at crosswalks in Elko and Seattle. No car encountered the Missoula crossing closely enough to record a yield in this sample.
- No sampled walker stood inside an AI vehicle. The test forced the frozen player onto a person's position. The walker evaded without a collision body, recovered and continued. With dummy vehicles covering both curbs the walker disappeared and reappeared after clearance. The first version of this fixture leaked dummy mesh instances, so I attached them with ordinary vehicle setup and reran all three cases without those warnings.
- I checked 30 minutes of mixed planner activity at Brooks and Reserve with the M5 detector. It observed 111 junction entries, a longest stop of 32.9 seconds, 19 cars at peak and no overlap or signal failures. This run advances traffic at 15 Hz and does not simulate 30 minutes of player physics.
- The independent options test disabled pedestrians via the launcher, resumed them through pause, checked motion stopped while paused, rapidly selected Off, Busy, Light and Off, and verified that relaunch preserved the pedestrian preference. All controls and teardown checks passed.
- Glasgow's upgraded cache yielded seven walkers with 21 distinct moving traffic participants observed over 660 physics frames. No provider requests occurred. A previous version produced eight walkers before tightening placement. The test requires vehicle motion and at least one pedestrian, regardless of population count.
- The [Elko capture](scenery/elko-walk.png) shows a pedestrian mid-stride, the walking figure and orange hand indicators. I checked this image alongside the automated tests.

The probes do not validate every generated sidewalk, unsignalized gap, arrival angle, avatar animation or camera distance. Pedestrians are visual actors. Clearance tests cover simulated positions and retreat behavior without physical human impacts. In-motion visual review remains a human gate.
