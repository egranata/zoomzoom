# Independent M4.1 saved-trip review

## Reproduction

Run in a Godot 4.5.1 development checkout with the native extension built. The first command uses bundled Seattle data. The second adds copies of Elko–Jackpot and Boise–Meridian vector caches prepared before the test. Neither cache should already contain saved trips. Each run uses temporary profiles and separate processes. Generated trips lose their mutable tile links before restarting.

```bash
bash tests/review/saved_checks.sh
bash tests/review/saved_checks.sh "$ELKO_CACHE_HOME" "$BOISE_CACHE_HOME"
XDG_DATA_HOME=$(mktemp -d) PICTURES="" .deps/godot --headless --path game --fixed-fps 60 \
  --script "$PWD/tests/saved_trips.gd" -- --menu --offline-cache --pictures
```

## Failure returned for correction

I asked GPS to recalculate from the same Boise start to Meridian before and after an offline restart. Both should work with a verified 15,957 m corridor. Originally, the first process recalculated once with one resident tile and ten graph entries. The restarted game displayed the original route but had zero graph entries and failed recalculation. The implementation now saves the generated road graph along with the route. Repeating the test gave ten graph entries and one successful recalculation in each process, with zero network attempts. A separate restart using an earlier development snapshot without the graph also restored guidance. That old snapshot does not gain the missing graph.

I flagged an unchecked screenshot write. The third command above now exits 1 with a message about the missing output directory as expected. I inspected both captured screens. Place and trip actions are distinct and the saved-trip title, action buttons and size fit the sample layout.

## Other results

Both review runs passed. I used pointer events for buttons, programmatic place entry and explicit list selection. They covered the following cases.

- Seattle began with a legacy index missing the saved collection. The empty list disabled drive and removal. With a GPS preview open, saving and removing a place preserved the pending route. A 1 KiB limit rejected the trip, and increasing the limit allowed immediate retry. Editing the destination removed the stale save action.
- Two overlapping Seattle routes required 3,789,538 bytes. A one-byte deficit was rejected and the exact limit succeeded. Changing selection during confirmation disarmed removal. Deleting one trip and trimming to 3,701,659 bytes left the other drive on asphalt with guidance and no network requests.
- Truncating an installed band blocked launch. A same-length change and an omitted object reference also failed validation. After restoration, regional update and rollback preserved the trip. Removing it and trimming the cache retained all 54 objects for both regional versions.
- The hybrid test positioned the car at a sampled US 93 location to induce an 81,920 m east and 49,152 m north origin shift. It saved a 300 m route there. A fresh process restored the car within 4 cm on asphalt, with 984 ft remaining, no pause, no reroute and zero requests.

These are targeted checks. I reviewed the separate saved continuous-drive controller, which uses steering and throttle inputs after launching from the saved list. I did not independently drive the entire route, run the packaged export, simulate aged imagery or measure graphical performance.
