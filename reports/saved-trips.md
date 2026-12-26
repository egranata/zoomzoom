# M4.1 · Saved trips

Choose **Save trip** after a GPS preview finishes. If the drive needs scenery, finish preparing it first. The saved start is the car’s position and heading at preview time, including after a long drive. **Start navigation** remains available after saving. Return to the launcher and open **Saved trips** to select a route, check its size, drive offline or remove it with confirmation.

![Preview a route and choose Save trip](scenery/save-drive.png)

![Select the drive from Saved trips](scenery/saved-drives.png)

## What stays available

Each trip records the chart origin, starting pose, destination, exact GPS polyline, maneuver instructions and generated road graph for recalculating directions. The route and its prepared bands and generated source tiles are verified by size and SHA-256 and pinned under the shared disk budget. Saved trips remain separate from regional maps and rollback versions. The existing index accepts an installation with no saved trips. Removal releases its references. Ordinary cache eviction can later reclaim unshared objects.

The list reports each trip’s size including shared scenery. Increase the disk limit under **Offline maps** if there is insufficient room. Saving may copy installed scenery to the cache. It never fetches a missing file from the network. Reopening verifies each pinned object before launching and uses the saved scenery mode and source versions even if mutable tile links have changed. A damaged file or incompatible base map prevents reopening. Remove the trip and prepare it again.

The reservation covers the route and its scenery margin. Detours and recalculation can require roads outside available coverage. The game rebuilds meshes as you drive, so memory limits and the existing imagery age check still apply. Saving does not resume a vehicle in motion or persist live traffic.

## Automated checks

Run from an imported checkout with the native extension built. Each script invocation creates a temporary data home and starts a fresh Godot process for each phase. The two optional examples need a disposable copy of a previously prepared route cache as the second argument. Use a cache without other saved trips.

```sh
tests/saved_trips.sh
tests/saved_trips.sh --meridian "$BOISE_CACHE_HOME"
tests/saved_trips.sh --jackpot "$ELKO_CACHE_HOME"
```

The save phase checks the disk budget protects the trip and that normal navigation can still begin. The restart phase drops mutable tile links and place history, compares the saved start, destination and complete route with the original, checks guidance and network counters, and mounts destination scenery for generated drives. Finally, the script damages the route in its temporary directory and verifies that launch is refused and two-step removal works.

The headless development runs exercised South Lake Union to Space Needle (63 GPS points), Boise to Meridian (374) and Downtown Elko to Jackpot (1,143). These checks exercise restart and scenery availability at sampled locations. See [independent review](review-saved.md) for wrong turns, rebased starts, shared pins and damaged data.

## Linux export

A separate release run saved Downtown Elko to Jackpot, removed the mutable tile links from the disposable profile and relaunched offline. The [saved-drive controller](../tests/saved_continuous.gd) drove 189,262 m in 394,562 physics ticks with nine origin shifts. GPS indicated arrival. There were zero network attempts, holds, resets or reroutes. The controller reported 1,697 dirt ticks and 48 airborne ticks. This through-drive preceded the offline recalculation fix. After that fix the export passed fresh-process save and restore for all three itineraries with mutable tile links removed. The independent reviewer checked off-route calculation separately on Boise to Meridian.

To repeat the continuous check, use a fresh copy of a prepared Elko profile with no other saved trips. Deleting the tile links here tests that saved trips can find their own pinned objects.

```sh
export XDG_DATA_HOME=$(mktemp -d)
cp -r "${ELKO_CACHE_HOME:?}/godot" "$XDG_DATA_HOME/"
dist/Drive --headless --fixed-fps 60 --script "$PWD/tests/saved_trips.gd" -- --menu --offline-cache --jackpot
find "$XDG_DATA_HOME" -type f -name 'world4_*.json' -delete
dist/Drive --headless --fixed-fps 15 --script "$PWD/tests/saved_continuous.gd" -- --menu --offline-cache
```

## Installed-region regression

I reran the full I-80 round trip on the integrated Linux export in isolation after [a baseline exact trace mismatch](M3-closeout.md). The unchanged `tests/elko/roundtrip.py` runner passed. Cold, warm and pinned offline passes each took 201,097 simulation ticks and all 3,352 sampled positions and speeds agreed exactly. The cache digests matched and warm and offline requests stayed at zero. The [independent geodesic audit](../tests/review/roundtrip_trace.py) also passed on all three logs. The original intermittent difference remains unexplained.
