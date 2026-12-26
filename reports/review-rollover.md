# Independent rollover review

I ran the production scene at 60 fixed physics steps per second, first with the previous local export at `46ed27c` and then with the changed source. Each run used a new data directory. The fixture injects body motion and post-impact positions. It never sets a checkpoint or calls the recovery method.

```sh
run_rollover() {
    local scene=$1
    shift
    XDG_DATA_HOME=$(mktemp -d) "$@" --headless --fixed-fps 60 \
        --script "$PWD/tests/review/rollover.gd" -- $scene
}
run_rollover --track dist/Drive
run_rollover "--seattle --approach 4" dist/Drive
run_rollover --track .deps/godot --path game
run_rollover "--seattle --approach 4" .deps/godot --path game
```

The original export failed 21 assertions on track and five on the floating bridge. Both left the car inverted or balanced on either side with the wheels reporting air. After a 40 m/s impact at x = 3.7 on a 15° incline, the old car remained upside down at z = −88.42 m after 210 ticks.

The revised source passed both fixtures with zero failed assertions.

| Exercise | Expected | Observed |
| --- | --- | --- |
| Accelerate about 30 m, engage cruise, invert | Upright on local pavement, stopped, no cruise, original spawn retained | Rewound 10.11 m in each scene. The bridge car returned at y = 11.20 m on asphalt. |
| Hold R after automatic recovery | Manual reset still goes to the original start | Passed within 0.75 m in both scenes. |
| Settle on left and right sides | Return upright with low residual spin | Both directions passed twice, one test per scene. |
| Drop a level car from 3 m | No false reset mid-flight | Both fell normally and landed upright. |
| Spin at 9 rad/s, pause after tipping, resume | No motion while paused, then recover and accept throttle | Both remained frozen for 60 ticks and drove afterward. |
| Strike a disposable asymmetric ramp at 40 m/s | Real rollovers reset before the obstacle, upright collisions continue | At two lateral offsets each of 15°, 25° and 35°, all six tipped and recovered near z = −9.32 m. Both 45° cases stayed upright and continued past the ramp. |

One source track run warned that Jolt had to wait for jobs. The isolated repeat passed without that warning. This review does not establish behavior for every wall shape, slope, unloaded checkpoint or sustained accelerator input. The previous export was the negative control. The passing runs above used source.
