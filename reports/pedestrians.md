# M5.5 · Living streets

For a quick review, start at **Downtown Elko, NV** with **Traffic** set to **Normal** and **Pedestrians** enabled. Look toward the first signalized intersection. At the beginning of a walk phase, the far curb displays a white walking figure. An orange hand tells new arrivals to wait while anyone already crossing finishes. Try both controls again while paused. Turning off traffic clears the people and cars and keeps the pedestrian preference for the next drive.

![A walker in a blue jacket crossing a downtown Elko street. The white walk icon and orange wait hands are visible across the intersection.](scenery/elko-walk.png)

The figure uses the game renderer with a closer camera and the HUD hidden. The simulation clock, vehicle physics and walk phases run normally until the view freezes for capture.

## Behavior

The game selects short routes around the driver. In prepared scenery it samples physical sidewalk colliders and aligns crossings with painted signal approaches. In generated scenery it uses rendered sidewalk strips along named streets and any crosswalks inferred from aerial imagery. It checks nearby lanes, obstructions and grade before using a route. A crossing without a controller requires a gap in traffic. Generated sidewalk and crosswalk locations are estimates.

People change pace and face their direction of travel. Shared clothing and accessory meshes are animated at the shoulders, hips and knees. The curb signals use the same simulated clock as vehicle lamps. Each walk phase reserves enough time to reach the opposite curb. People also check the predicted travel of the player and nearby vehicles. Approaching AI drivers yield to the crossing.

An approaching vehicle prompts a quick retreat. If someone would already overlap a vehicle, including after a player reset, the walker moves immediately to a clear spot. With both retreats blocked the walker stays out of view until clear. There are no physical human collisions, injury effects, scores or penalties. Walkers stay on local routes and do not have persistent citywide destinations.

## Reproduction

From the repository root with Godot 4.5.1 and the native extension built, use a disposable profile.

```bash
export XDG_DATA_HOME=$(mktemp -d)
touch "$XDG_DATA_HOME/pedestrian-test"
for city in --missoula --elko --seattle; do
    timeout 100 .deps/godot --headless --path game --fixed-fps 60 \
        --script "$PWD/tests/pedestrians.gd" -- --menu --offline-cache "$city"
done
```

For the generated case, copy the original Glasgow aerial cache into the disposable profile as described in [the Glasgow report](review-glasgow.md). Use the same command with `--glasgow`. This test requires no provider requests. The cache is excluded from Git.

| Start | Walkers | Signalized walks | Result |
| --- | ---: | ---: | --- |
| North Higgins, Missoula | 12 | 1 | Passed |
| Downtown Elko | 12 | 4 | Passed |
| South Lake Union, Seattle | 12 | 6 | Passed |
| Glasgow near Eugene’s Pizza | 5 | 0 | Passed sidewalk checks and a synthetic crossing |

The tests check the initial population in the running game, then isolate a 75-second lamp cycle for the prepared cases. They check entry phases, continuous walking, driver yielding, stacked roads, late overlap, recovery and cleanup. An early run rejected every prepared path because the sidewalk body and its visible mesh are siblings. A dedicated collider flag fixed the lookup. Constructing the synthetic vehicle with its regular setup also removed an orphaned model from the test. No natural crossing was available in this Glasgow fixture. An additional test passed four synthetic stripe observations through the live mesh builder, used them temporarily on the in-memory Klein Avenue centerline and checked an 8.62 m unsignalized crossing and driver yielding. This exercises the handling of aerial evidence without verifying detection accuracy.

To reproduce the rendered view on a graphical display, keep the disposable profile and run

```bash
.deps/godot --audio-driver Dummy --fixed-fps 60 --path game \
    --script "$PWD/tests/pedestrians_view.gd" -- --menu --offline-cache
```

The test writes `$XDG_DATA_HOME/cross.png`. Early visual inspection advanced the planner in isolation, leaving vehicle bodies at their initial positions. The checked-in test advances the physics clock before capturing the view and checks both the rigid-body pose and the distance to occupied crossings. At 14.27 simulated seconds the nearby bodies agreed with their planned poses. The nearest car center stayed at least 6.14 m from all occupied stripe centerlines during the foreground crossing up to capture. Direct Wayland startup on the headless Weston compositor was unreliable. The successful run used Xwayland with the Forward+ software renderer.

## Combined release checks

Running `tests/review/m5_flow.gd` with `--menu --walk --heavy --long` on the headless Godot build simulated 30 minutes with Busy traffic and pedestrians enabled. All four Brooks approaches served traffic. Of 956 distinct vehicles, 165 crossed the junction. All 100 observed stopped vehicles tracked by the discharge check cleared the stop bar. The longest recorded stop was 40.33 seconds, with no sampled signal or overlap errors.

After `bash tools/export.sh`, I ran the headless Linux build using the same test scripts and fixed timestep. The pedestrian switch, North Higgins crossings, impact recovery, stop controls, Elko merge and overtaking checks passed. With the four-tile Glasgow cache in a disposable profile, `tests/review/m5_live.gd` with `--menu --offline-cache --walk` saw 21 different cars and up to six people without a network request. The count can vary as tiles mount. The artificial crossing fixture on Klein Avenue passed in this build too. The original `tests/glasgow.gd` steering regression used `--menu --offline-cache --no-traffic` to isolate the GPS route and reached the arrival radius on 1st Avenue South.
