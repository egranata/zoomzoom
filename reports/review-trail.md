# Independent trip map review

I exercised the source game with Godot 4.5.1. Each run used disposable player data. The new test measures movement from the car's horizontal position on each physics frame, independently of the map samples.

```sh
for test in trail controls; do
    XDG_DATA_HOME=$(mktemp -d) timeout 80 .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/$test.gd" -- --menu
done
```

| Expected result | Observed |
| --- | --- |
| Distance follows motion within half a metre, allowing one tick of sampling lag | 28.93 m forward with the map closed registered 28.70 m. Braking and reversing over 29.44 m registered 29.50 m. |
| Opening M retains prior samples. Pausing freezes the trip. | Earlier samples remained available. Holding R and tapping M while paused changed neither distance nor visibility. |
| B skips a recovery jump and breaks the line | After temporarily replacing the runtime coverage dictionary with an empty one, B returned 22.45 m to the designated safe position. Distance changed by only 0.16 m. No connected line remained. |
| Restart only after holding R, no carryover to Montana | 50 ticks preserved mileage, 68 ticks cleared it with the map open. Selecting Brooks released the previous map and started at zero. |
| Older points retire without losing mileage | Feeding 4,097 half-metre samples left 512 recent points and 2,048 m displayed as 1.27 mi. A line break retained that total. |

The trip test exited with zero failures. Headless checks do not verify rendered colors, clipping or frame pacing. The B test uses a simulated coverage gap. The long sample sequence bypasses vehicle physics.

The controls regression also exited zero. It preserved existing map visibility through resets, pause and resume behavior, menu returns, track driving without a map and Escape to exit.

## Release checks by the implementer

After running `tools/export.sh`, I ran these checks against the Linux export. Godot reported editor socket listen errors under sandbox restrictions but produced the pack. All three scripts reported zero failures, including 45 selector actions, both downtown drives and the trip checks.

```sh
export XDG_DATA_HOME=$(mktemp -d)
dist/Drive --headless --fixed-fps 60 --script "$PWD/tests/review/selector.gd" -- 1280 720
for test in downtown trail; do
    dist/Drive --headless --fixed-fps 60 --script "$PWD/tests/review/$test.gd" -- --menu
done
```

A temporary GPU capture harness opened the map and applied W for 340 physics ticks from Elko approach 4. The initial fixed-FPS capture stalled with default vsync and was stopped. With `--disable-vsync --fixed-fps 60` the exported game displayed the trail and 0.03 mi while crossing North 5th. Default-vsync frame pacing remains unverified.
