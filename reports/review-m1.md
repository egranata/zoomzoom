# M1 independent driving review

Run from the repository root using the pinned Godot and current Linux export. These tests are reviewer-authored. They use a disposable test runway, the actual generated course, Godot input events and a relocated release.

```sh
export XDG_DATA_HOME=$(mktemp -d)
.deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/m1_drive.gd"
.deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/m1_keys.gd"
python3 tests/review/m1_export.py
python3 tests/review/m0_godot.py
```

- Flat-track measurements passed at 8.40 seconds to 60 mph, 125.31 mph maximum and 33.67 US mpg at 60 mph. An accelerated headless run warned about Jolt job capacity and continued to completion.
- The course passed stationary spawn, straight-line lane hold, held-brake stop, release and repress for reverse, transition to forward, handbrake, 10 m climb, dirt recognition and pavement return, momentum reset, obstacle collision and tight turn. Physical probes detected the bank, raised curb and level crossroad. All four wheels reported data.
- The first dirt maneuver only reached x=6.88 m, still outside the pavement at x=6 m. Continuing forward for 87 more ticks on the same steering trajectory reached x=4.31 m on asphalt. No driving implementation change was required.
- Synthetic physical keyboard events accelerated the compact by nearly 12 m, caught a brief camera tap, paused after simulated focus loss, resumed with Escape and differentiated interrupted vs sustained recovery. This checks the Godot input path. Human comfort and real keyboard operation remain manual evaluation items.
- Two exported 971-tick replays with fresh and warm caches passed steering-independent driving, camera edge handling, pausing, stop, reverse, restart, recovery and per-tick trajectory comparison. Testing used a relocated export and paths containing spaces.
- The first runs during development exposed car and track parser errors that were fixed before the successful reruns. A regression check of the first M1 export found an unparented camera on the smoke-only path, despite the physics pass.
- Final export regression rerun passed after deferring camera construction. No camera leak was reported on either cold or warm smoke startup, and removing the native library in the disposable export was correctly rejected. All four review commands passed. M1 is ready for human evaluation.

## Control and roadside feedback update

The four commands above passed again against the revised project and Linux export. The revised input requirements supersede the original release-and-repress stop test.

- Holding S continuously crossed the stopped threshold at tick 76 and selected reverse at tick 97, exactly 0.35 seconds later. Holding Down also reversed. Up accelerated and both lateral arrows steered in the expected direction.
- Holding F produced exactly one cruise engagement. The 60 mph flat-road test stayed within 0.4 m/s of the selected speed after 30 seconds. F toggled off. Service brake, handbrake and recovery canceled cruise. Reverse and stationary engagement were rejected.
- Two complete Q flash cycles matched vehicle lamp emission and HUD direction. E switched sides, a second E canceled and both directions canceled after turning and straightening. The parking display tracked Space press and release.
- A direct roadside marker hit at x=7.1 m stopped the car at z=−15.86 m before the marker at −18 m. Both bends passed inner post and outer chevron collision probes. Re-entry from dirt between markers still worked.
- Two exported 971-tick recordings matched across restarts, including held reverse, cruise display, indicators, parking state and reset. The smoke regression still rejected a missing library. These operations used synthetic keyboard events and replay logs, without a physical keyboard or visual inspection of the HUD in this review session.
