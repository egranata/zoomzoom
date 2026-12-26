# M4.2 · Interactive map previews

## Pick a destination

Press **G**. Drag to pan and scroll to zoom around the pointer. The **+** and **−** buttons zoom around the center. **Fit** shows the car, route and destination together. The compass points north and the scale changes between feet and miles. The coordinates above the map follow the pointer.

Click a road to put its location in the coordinate fields and request a preview. Check how far the endpoint is from the requested pin before choosing **Start navigation**. Clicking a second point during local route calculation replaces the first request. Editing the fields or pressing **Esc** discards pending picks. GPS keeps the active destination until you confirm a replacement or end navigation.

![GPS preview from South Lake Union to the Space Needle](scenery/map-preview.png)

## Inspect a saved drive

Choose **Saved trips** on the start screen. Select a row to fit its route, then explore without moving either endpoint. The route snapshot is verified when selected. **Drive offline** verifies the full scenery reservation before launch. An unreadable route clears the previous map and can still be removed.

![Saved drive with read-only route preview](scenery/map-saved.png)

## Coverage and limits

The GPS map uses loaded streets and route data. Pan and zoom never fetch new streets. Blank areas can still contain real roads. The normal confirmation steps apply to online route lookup and scenery preparation. Saved previews include up to 128 KiB of surrounding streets when the local router supplied them. Long-distance OSRM routes can show the route alone. Trips saved before M4.2 fall back to the last road point and have no street backdrop. The scale uses chart metres, so distances are approximate over large areas.

## Checks

Run from the repository root with the native extension and Godot installed. The [independent review](review-map42.md) describes additional pointer and failure cases.

```sh
bash tools/export.sh
for test in map_camera map_gps map_saved review/m310_ui; do
  XDG_DATA_HOME=$(mktemp -d) dist/Drive --headless --fixed-fps 60 \
    --script "$PWD/tests/$test.gd" -- --menu --offline-cache --profile-map
done
bash tests/review/map42.sh
bash tests/review/saved_checks.sh "$ELKO_CACHE_HOME" "$BOISE_CACHE_HOME"
```

The Linux release passed the camera, queued GPS selection, saved map and existing navigation UI checks. A 20,000-segment synthetic map averaged 304 and 308 microseconds per headless frame at local and wide zoom. These timings exclude graphical rendering. The release also previewed the 1,143-point Elko–Jackpot route offline and checked ten tiles on the Boise–Meridian route with four resident at the end. The Seattle screenshots above came from separate graphical save and reopen processes using the release. The saved-trip regression suite passed shared storage, damaged snapshots, a rebased start and offline recalculation in development builds. Touch gestures and fresh online provider requests were outside this run.
