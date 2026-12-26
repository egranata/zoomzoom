# Continuous Elko to Jackpot drive

The test starts at Downtown Elko, enters **Jackpot, NV** in GPS, prepares the route from cached vector tiles and accepts guidance. It steers, accelerates and brakes with W/A/S/D through the normal input path. It never places the car along the route or edits the guidance cursor. In headless mode it skips camera, model and map drawing. Physics runs at 60 Hz with four physics steps per process frame at `--fixed-fps 15`.

## Reproduction

From the repository root, use a disposable profile. The first command inside the profile prepares the route and scenery online as in [Long drives](long-drives.md). The second restarts the game offline.

```bash
export XDG_DATA_HOME=$(mktemp -d)
.deps/godot --headless --path game --fixed-fps 60 \
  --script "$PWD/tests/jackpot.gd" -- --menu
/usr/bin/time -v .deps/godot --headless --path game --fixed-fps 15 \
  --script "$PWD/tests/continuous.gd" -- --menu --offline-cache
```

The run used Godot 4.5.1 on Linux, the default compact and a copy of a prepared vector profile. The 69,702-byte OSRM response had SHA-256 `0027fadbed297c8195a1d073dab6c6e410fd036611fa4d9b81aac64dce8baa37`. It yielded 1,143 points covering 189,234 m. Fresh provider data can change these values.

Expect GPS arrival within 16 m of the road endpoint. The route snaps 275 ft from the requested place. Fail on a reset, edge warning, position step above 1.25 m, lateral error over 18 m, stalled route progress, lost guidance or a request by either scenery loader. The test counts scenery pauses and allows a retry once the needed collision is available. It logs surface changes and rebase counts. This continuity check targets 29 m/s (65 mph) on straights. It does not validate lane discipline, speed limits or visual fidelity.

## Findings

The original offline run stopped at map position (2843, −4000). The profile contained all 111 generated route tiles but only the starting installed chunks. The game treated unopened installed chunks as unavailable offline. The location-based launch now permits local reads from the shipped region pack while keeping network access disabled. An early test also misclassified a 5.58 km straight as a stall after 8,000 physics ticks. The progress timeout now allows 18,000 ticks per segment.

A subsequent stress run at 41 m/s (92 mph) left the road around km 68. The car lost contact over a steep rise near (55791, −29638) and reached 18.2 m lateral error at tick 102157. Lowering the target speed to 29 m/s alone led to another departure near km 76, after 88 ticks without wheel contact at (63347, −30480). The revised generated terrain filters the elevation samples and splits highway surfaces at grid edges and diagonals. Separate diagnostic probes initialized at route point 284, aligned with segment 285, and drove the rise at 29 and 41 m/s. Both reached segment 291 on asphalt with no airborne or dirt ticks. These temporary probes isolate the former failure. The entire drive at 41 m/s remains unverified.

## Full offline result

GPS reported **Arrived** on asphalt in Jackpot at tick 394,584, after 1 h 49 min 36.4 s of simulated driving. The game traversed both problem areas and the former northern limit in one session. The source build exited 0 after 4 min 12.37 s wall time with 1,077,464 KiB peak RSS.

| Measurement | Observed |
| --- | ---: |
| Odometer | 189,263.66 m |
| Peak speed | 29.87 m/s |
| Largest position change per physics tick | 0.504 m |
| Largest distance from active route segment | 15.00 m |
| Physics origin shifts | 9 |
| Scenery holds, resets, reroutes | 0 each |
| Generated and installed scenery requests | 0 each |
| Dirt contact | 1,711 ticks (28.52 s) |
| No wheel contact | 49 ticks (0.82 s across 5 episodes) |

The car touched dirt near East Jennings Way, on the highway and entering Jackpot. This measurement combines deviations by the automatic driver with any gaps in asphalt. The [independent review](review-closeout.md) probes road geometry separately. Jolt issued one warning that the physics job limit was exceeded and it waited for available jobs. The simulation continued. The wait duration and its impact on interactive frame times remain unknown.
