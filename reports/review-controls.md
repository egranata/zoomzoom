# Independent controls review

## Scope and expected behavior

The driving HUD should retain the road and map guidance while removing numeric shortcuts and their hints. Escape should pause a running drive. A fresh arrow press should resume it. A second Escape should return to the launcher, where another Escape should quit. Switching trips should release the previous vehicle and world and clear controls.

## Repeat the checks

Run from the repository root. The hardware-event harness injects key down, release, repeat and pointer events into Godot's viewport. Look for `PASS before menu Escape`, no `FAIL` lines and a zero process exit. The last marker matters because an accidental early quit could also return zero. The harness fails if ten more physics frames elapse after asking the launcher to exit.

```bash
export XDG_DATA_HOME="$(mktemp -d)"
review="$PWD/tests/review"
for mode in "--menu" "--missoula --approach 6"; do
  timeout 90 .deps/godot --headless --fixed-fps 60 --path game \
    --script "$review/controls.gd" -- $mode || exit 1
done
timeout 90 .deps/godot --headless --fixed-fps 60 --path game \
  --script "$review/m1_keys.gd" -- --track
timeout 10 dist/Drive --headless --fixed-fps 60 \
  --script "$review/controls.gd" -- --menu --exit-only
timeout 100 dist/Drive --headless --fixed-fps 60 \
  --script "$review/controls.gd" -- --menu
python3 "$review/m1_export.py"
python3 "$review/controls_export.py"
```

## Observed outcomes

- The source and exported launcher runs completed Circuit, a second Circuit with two distinct Escape taps in one simulation frame, Hunter Bay, Brooks and Reserve, and Circuit again. Direct launch from Lolo also passed. Every new trip had one camera, one car, closed map, chase mode, cruise off and no inherited signal. On return to the menu the old vehicle and district IDs became invalid and no drive camera remained.
- The visible HUD labels contained no numbered destination shortcuts on the sampled drives. Road labels remained readable as text before and after resuming. The first release still accepted number inputs, which I retested against the clarified scope.
- Holding Up through Escape and sending key-repeat events left the vehicle paused. Each fresh arrow resumed driving. Pressing W, C or an arrow repeat while paused kept the car stationary. The pause prompt named arrows and Escape correctly. Up exited the coffee introduction and drove away. Repeating Escape while entering the launcher left it open. A fresh Escape quit both the startup and return menus.
- Focus-loss recovery and the M1 key suite passed. Two fresh and warm 971-tick package replays remained stable with the existing P toggle.
- One concurrent source run reported a Jolt job-pool warning while switching trips. It completed successfully. The direct source run and packaged run did not reproduce the warning. An initial test harness left a suspended coroutine after a successful menu exit. Replacing it with a frame-count watchdog removed the warning about a leaked GDScript function state.

## Numeric shortcut removal

The initial build (SHA-256 prefix `fe09d5c1`) accepted the two-tick command file W followed by 1. The additional package harness copies the release to a disposable directory and tests each numeric command independently. Each must fail as an unknown replay key. The live harness sends every key from 1 to 9 on both the main keyboard row and keypad during a paused trip and during motion. It compares vehicle identity, position, speed, selected start and recovery point, then holds R to verify recovery still works.

All nine standalone numeric commands were rejected by the revised release. The repeated launcher trips passed all 108 numeric input trials across three drives, two motion states, two keyboard sections and nine digits. R returned each car to its own start. The map remained open across recovery where enabled. Direct automated Lolo launch and the focus-loss controls regression passed again. The revised package and direct tests completed without the earlier job-pool warning.

## Sign-off

The relocated release passed the controls suite with package SHA-256 `3f2bad5a5b83817003bbde628f804ab980c4a621c9f50a742622c229ba7a5bde`. Scripted runs can still choose an initial location. Code inspection confirmed interactive trips route through the selector. The headless harness explicitly requested the menu and did not independently test desktop startup flags, physical keyboard hardware or the GPU display.
