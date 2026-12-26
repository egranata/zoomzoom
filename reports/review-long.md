# Long journeys independent review

I ran headless Godot 4.5.1 from source. The new tests use disposable cache profiles, local sockets and synthetic route data. For the Jackpot test I copied the prepared Elko profile, then forced offline mode. No public downloads were needed.

## Reproduction

Run from the repository root in Bash. Each synthetic profile needs a marker before the fixture writes tile data. For the offline route, set JACKPOT_PROFILE to the data directory containing the prepared Downtown Elko to Jackpot guide and scenery.

```bash
review_game() {
    local script="$1"
    shift
    timeout 100 .deps/godot --headless --fixed-fps 60 --path game \
        --script "$PWD/tests/review/$script.gd" -- --menu "$@"
}
for test in long_parser long_rebase long_gps; do
    export XDG_DATA_HOME=$(mktemp -d)
    touch "$XDG_DATA_HOME/long-review"
    review_game "$test"
done
export XDG_DATA_HOME=$(mktemp -d)
cp -r "${JACKPOT_PROFILE:?}/." "$XDG_DATA_HOME/"
review_game long_cached --offline-cache
```

## Failures and retests

- The route decoder joined two disconnected steps, one ending at 10 km and the next beginning at 24 km, across an invented 14 km segment. After step boundary validation was added the decoder rejected the gap and still accepted a connected exit maneuver.
- I observed the local TCP connection opened by an explicit route lookup. Editing the waypoint canceled it but left the request counter at zero. After the accounting fix the counter showed one attempt. A separate partial response test delivered 20,000 of 50,000 declared bytes on a loopback HTTPRequest. Escape charged exactly 20,000 bytes and released the streamer's preparation state.

## Final observations

| Check | Expected | Observed |
| --- | --- | --- |
| Route and map validation | Reject malformed geometry, invalid locations, excessive gaps, endpoint errors and oversized bodies. Round-trip Mercator locations across long distances. | All 36 checks passed. |
| Moving origin | Keep speed, road contact, odometer, navigation coordinates, recent recovery poses and reset location continuous across both signed 16,384 m thresholds. | On both passes speed increased from 15.10 to 15.16 m/s under throttle. Maximum step was 0.36 m, with zero non-asphalt frames. Recovery and holding R returned to the expected map positions. |
| Recovery timing | A forced tile must survive idle processing until the car reaches it. Normal eviction should then resume. | On the final code I loaded a target 18 tiles away and forced three streaming updates while the car still reported the old pose. Both tiles survived. After landing on asphalt, the old tile was evicted. Holding R reloaded it and returned the car to the original position with no network attempts. |
| Permissions | Require explicit online consent and a positive transfer budget. Discard a delayed reply after editing the destination. | No socket opened while offline, during preview alone or with zero budget. Explicit HTTPS lookup reached only the local listener. The stale reply did not restore the canceled preview. |
| Route and scenery confirmation | Keep scenery acquisition separate. Cache the guide for offline replay, preserve its maneuver and release reservations on cancellation. | A valid synthetic response supplied at the completion callback produced a 13-tile offer. Offline preparation and startup succeeded with “Merge right · Hill” in 6.6 mi. Ending navigation released reservations. |
| Downtown Elko to Jackpot | Independently sample the road and ensure every required tile is offered and protected. | I walked the returned polyline at intervals of at most 1 m, checking the center and offsets of ±7 m on both axes. The 1,477,245 probes outside installed coverage required exactly 111 cells. All were offered and reserved. The 117.6 mi preview started and canceled with zero network attempts. |

I also reran the unchanged drive_cache, drive_cache_pinned, drive_cache_tips, m310_route, m310_ui (default and edge), and m310_elko (hills and city) fixtures with the commands in [the prior review](review-drive-cache.md). All passed, including the prior 13-tile local route, offline Seattle navigation and both Elko directions.

The physics fixture mounts the approach tiles ahead of time, disables automatic retirement for the two crossings and positions the car 34 m before each threshold. The driver input, origin shift, wheel contacts and resets then run in the game physics loop. The separate recovery test re-enables streaming and eviction. I did not drive the full Elko route, evaluate graphical output, test production TLS or run an exported build.

## Worker shutdown and collision publication

I tested the final change separating worker geometry from main-thread publication. Run after defining review_game above, with a 20-second timeout per worker test.

```bash
for iteration in {1..5}; do
    for mode in quit remove; do
        export XDG_DATA_HOME=$(mktemp -d)
        touch "$XDG_DATA_HOME/long-review"
        timeout 20 .deps/godot --headless --fixed-fps 60 --path game \
            --script "$PWD/tests/review/long_worker.gd" -- --menu "$mode"
    done
done
for test in m37_mesh m39_chart; do
    XDG_DATA_HOME=$(mktemp -d) timeout 20 .deps/godot --headless --path game \
        --script "$PWD/tests/review/$test.gd"
done
```

The fixture deliberately waits on the main thread throughout a build. It checks that the worker returns arrays and no mesh or collision resources. After mounting, I compared the faces of each collision shape against the rendered mesh and cast three physics rays. Road, roof and terrain heights matched the expected 0.105 m, 8 m and 0 m. All five process exits and five scene removals occurred with another scenery worker confirmed active. Every run finished before the timeout with zero failures.

I reran long_rebase, long_gps, long_cached, drive_cache, m37_mesh and m39_chart against the publication change. All passed, including the 111-tile offline preview, forced recovery and 4,218 chart assertions.
