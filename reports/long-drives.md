# Long drives from installed regions

Start at **Downtown Elko**, press **G**, enable online lookup, enter **Jackpot, NV** and select **Preview route**. For a new route select **Find road route**, review the corridor and choose **Prepare full drive**. Leave vector scenery checked for a smaller transfer. **Start navigation** becomes available after successful preparation. A cached route skips the lookup. On a restart, choose the same places and imagery setting, disable online access and select **Check cached drive**.

![Offline route preview in the Linux export](scenery/jackpot.png)

## Implementation and scope

- Location-based drives with a generator now use geographic map limits instead of a fixed 50 km extension. The simulation recenters the car, camera and terrain together at 16,384 m from the local origin. Recovery poses, the odometer, the map, GPS and recorded positions use stable map coordinates. Generated-only worlds use the same Web Mercator projection for locations and tiles. Installed drives retain their original regional projection. Prepared-only launches and pinned itineraries keep their existing restrictions.
- When a trip longer than 20 km leaves installed coverage, GPS can ask [OSRM](https://project-osrm.org/) for a driving route. Confirmation sends both endpoints to the selected HTTPS service. The default is the public demo server. The guide includes geometry and maneuvers, and is cached alongside the reserved scenery. No automatic external rerouting occurs. The local graph still handles missed turns and shorter drives. Offline routing can also try a cached direct corridor when no guide is available.
- Long trips default to vector scenery. Clearing the checkbox retains aerial evidence when enabled in Settings. Detail, disk, transfer and memory limits apply. Geographic coverage is limited to the supported latitude range and longitude interval. The projection has regional scale error, and the route distance shown is measured along the projected in-game road. Crossings of the antimeridian, tunnels, intercontinental routing and changes to a different installed coordinate frame mid-drive are unsupported. Provider data can differ from the local road meshes.
- Matching route data and tile inputs are available after a restart subject to the normal cache and revision policies. Active routes reserve their files. Leaving the route can require additional data. Only nearby scenery is rendered. Mesh preparation produces vertex arrays on workers and creates engine resources on the main thread to avoid renderer waits while shutting down.

## Reproduction

Run from the repository root. The first run contacts the routing and map providers. The vector test uses a disposable profile and the default transfer budget. Allow several minutes for the cold run.

```bash
bash tools/export.sh
export XDG_DATA_HOME=$(mktemp -d)
check_jackpot() {
  dist/Drive --headless --fixed-fps 60 --script "$PWD/tests/jackpot.gd" -- --menu "$@"
}
check_jackpot
check_jackpot --offline-cache --drive
dist/Drive --audio-driver Dummy --disable-vsync --fixed-fps 60 \
  --script "$PWD/tests/jackpot.gd" -- --menu --offline-cache --picture
```

## Measurements

The live route lookup yielded 1,143 points on I-80 and US-93. A cold scenery preparation run using that geometry and the game’s tile worker cached 111 vector tiles. The Linux export repeated the live lookup in a fresh profile, then separately reopened the prepared profile offline. The preview showed a 117.6 mi drive and a 275 ft gap from the last road point to the town marker. Both the graphical and headless offline runs started navigation with zero network attempts.

The driving fixture placed the car on US-93 before the former northern limit, drove 220 m using normal controls, then repositioned it at the destination to check arrival. At the origin change the speed moved from 17.9106 to 17.9127 m/s. The largest position change was 0.303 m per tick. No samples were airborne or on dirt. The car crossed z = −81,960 without a forced turnaround and guidance still had about 50 km remaining. The final check found the car on asphalt in Jackpot with arrival indicated and one live tile resident. These checks do not constitute a continuous 117.6 mi drive or establish the accuracy of every intersection.

An early run evicted the forced destination tile during recovery. The streamer now waits until the reset pose takes effect. Another run hung at shutdown with a worker still building scenery. Moving engine mesh publication to the main thread fixed the exit. The initial direct collision array conversion failed the median geometry check. Using the published mesh's triangle faces restored exact collision geometry. The exported mesh check and both offline launch modes passed. [Independent checks](review-long.md) include route probes, malformed responses, cancellation accounting, recovery and previous GPS regressions.
