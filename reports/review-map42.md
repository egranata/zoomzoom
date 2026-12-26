# Independent M4.2 map review

I exercised the GPS panel and saved trips with mouse events sent through the Godot viewport. The test uses temporary profiles and starts separate game processes for writing and reopening the two trips. It corrupts one snapshot only in that disposable profile.

## Reproduce

From an imported checkout with the native extension built, run these commands.

```bash
bash tests/review/map42.sh
bash tests/saved_trips.sh
for test in map_gps map_camera map_saved; do
    XDG_DATA_HOME=$(mktemp -d) .deps/godot --headless --path game --fixed-fps 60 \
        --script "$PWD/tests/$test.gd" -- --menu --offline-cache --profile-map
done
```

The first build failed at startup because the new saved route loader conflicted with the inherited trip store's `preview(Dictionary)` signature. I reported this to the implementer. The loader was renamed to `route_preview`. The final suite passed all four phases with zero errors. During test development I corrected two fixture assumptions, using the post-fit wheel anchor for the long-route check and panning west far enough to actually cross the longitude limit.

## Independent checks

| Expected behavior | Observed result |
| --- | --- |
| Zoom and pan keep map coordinates under the pointer. Only deliberate left clicks pick. | Plus, minus, Fit, right click, interrupted press, scroll during press, drag outside and read-only mode all passed. Zoom anchoring and drag displacement agreed within 10 cm. A 90-step zoom in and 180-step zoom out stayed finite. Fit restored the long route midpoint within 1 cm. |
| Clicking a road fills coordinates and prepares a route without driving. Changing the destination must not resurrect an old preview. | A Seattle click produced a 454 ft, seven-point route with the car paused. Panning, zoom and Fit retained that preview. Navigation began only after acceptance. Escape during a replacement kept the original destination. A typed Space Needle route and two rapid replacement clicks resolved correctly. Editing invalidated the pending selection. |
| A saved map cannot change its destination. Switching selections cancels removal confirmation. Drive rechecks data after display. | Two saved trips reopened offline. Map clicks and dragging emitted no picks. Switching during removal disarmed confirmation. Truncation after display blocked launch. Reselecting hid the bad preview and disabled Drive. Removing it left the intact trip drivable without requests. |
| A distant click must ask before sending coordinates online. Invalid locations must clear old actions. | With online lookup enabled in the paused picker, a click about 86 km away offered Find road route. No HTTP request, route or scenery transfer started. Panning past the western geographic boundary and clicking cleared the offer. Fit returned to the car. |

The prior save/reopen and damaged-trip regression passed, including removal. The three implementation fixtures also passed. The 20,000-segment headless probe measured mean process intervals of 373 and 367 microseconds at 0.6 and 0.04 pixels per metre respectively. These timings exclude GPU rendering.

I inspected the supplied Seattle GPS and saved panel captures. I did not independently run a packaged export, test touchscreen gestures, make a live routing request or verify the cursor readout on a physical display.
