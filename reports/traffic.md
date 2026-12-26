# M5 traffic implementation

The simulator builds directional road segments near the player from loaded scenery. On installed roads, shared node IDs, turn permissions, lane counts, stop nodes and speed tags determine the candidate movements. The 16 central Brooks and South Reserve movements run along the prepared lane connectors. Elsewhere cars interpolate between lane tangents. Traffic uses the phase of the visible signal heads. A vehicle reserves its junction movement after checking for conflicting cars and a clear exit. Vehicles can pass a slower leader in a clear adjacent lane, brake for a cut-in, queue and leave gaps for merging.

Generated tiles supply fewer fields. Traffic uses road class defaults, local seam matching and inferred lanes there. It skips tracks and service alleys. Raw data cannot guarantee complete lane markings or signals. Population and route choice use a seeded generator with a bounded local field, so this is simulated traffic and not a live congestion feed. Initial traffic can be visible when the drive opens. Subsequent arrivals begin outside the camera or beyond the model visibility range. Long waits can trigger a lane change or removal of a stranded car.

A nearby car enables chassis contact on its existing rigid body. The solver transfers momentum and cancels player cruise on impact. The other vehicle shows hazards, pauses, then moves back into the lane only when clear. Wheels continue to sample scenery. The player retains driving control. There are no occupants, injuries, crash rewards or penalties. Vehicle damage simulation remains in M6.

## Implementation checks

Run from the repository root with Godot 4.5.1 and the native extension built. The fixtures use the installed Brooks and westbound I-80 scenery, the compact and seed 52391.

```bash
for args in "" "--merge"; do
    XDG_DATA_HOME=$(mktemp -d) timeout 120 .deps/godot --headless \
        --fixed-fps 60 --path game --script "$PWD/tests/traffic.gd" -- --menu $args
done
```

- A 26 m/s rear impact canceled cruise by frame 34 and reduced player speed to 13.74 m/s. After the test moved the player out of the way, the same car resumed by frame 279. No pause or reset occurred.
- A Reserve driver stopped 0.11 m short of its planned stop position and cleared on green. A stop-sign fixture on the same approach held for 11 tenths of a second before restarting. The initial short observation window ended during braking, so the test now observes 18 seconds of red.
- At the I-80 merge, a stopped ramp driver waited for mainline traffic and joined downstream on tick 89 after the mainline car crossed on tick 60. Minimum center separation was 3.22 m side by side with no intersecting chassis. Earlier fixtures gave the ramp driver an open gap, so the final setup starts the ramp vehicle at rest and the through vehicle moving at 30 m/s. A second pair on the mainline completed a pass using the adjacent lane.

The [independent checks](review-m5.md) include 30-minute simulated runs, lane probes and regression coverage. These checks do not certify every junction or the release performance budget.
