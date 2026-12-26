# Whole-drive cache independent review

I used the Godot 4.5.1 source build in headless mode. The synthetic case uses the normal compressed tile format, worker, mesh builder, driving session, GPS controls and cache. It constructs an east-west road across 13 Web Mercator cells near Boise in a disposable data directory. Deliberately missing and incompatible cells make retry behavior reproducible without relying on a public server.

## Reproduction

Run from the repository root in Bash. The first fixture requires the marker before it will change cache contents.

```bash
export XDG_DATA_HOME=$(mktemp -d)
touch "$XDG_DATA_HOME/drive-cache-review"
review_game() {
    local script="$1"
    shift
    timeout 100 .deps/godot --headless --fixed-fps 60 --path game \
        --script "$PWD/tests/review/$script.gd" -- --menu "$@"
}
review_game drive_cache
export XDG_DATA_HOME=$(mktemp -d)
review_game drive_cache_pinned
.deps/godot --headless --path game --script "$PWD/tests/review/drive_cache_tips.gd"
.deps/godot --headless --path game --script "$PWD/tests/review/m310_route.gd"
python3 tests/review/m36_cache.py
export XDG_DATA_HOME=$(mktemp -d)
review_game m36_menu --create
review_game m36_menu --offline-cache --drive
review_game m36_menu --mt-create
review_game m36_menu --offline-cache --mt-drive
XDG_DATA_HOME=$(mktemp -d) review_game m310_elko hills
XDG_DATA_HOME=$(mktemp -d) review_game m310_elko city
XDG_DATA_HOME=$(mktemp -d) review_game m310_ui edge
XDG_DATA_HOME=$(mktemp -d) review_game m310_ui
```

## Failures and retests

1. After ending a trip I reduced the cache limit to one byte, evicting the file for a tile still in memory. Restoring the limit and planning again skipped that missing file. I reported the stale reservation to the implementer. The revised preview requested both (2903, 5981) and (2904, 5981) as expected.
2. A resident tile index containing a Boolean SHA field then caused an invalid comparison inside the reservation lock. The implementer added type validation. Rerunning with the malformed index requested the missing data without script errors.
3. The original M3.6 menu test attempted to click the retired PrepareTrip control. I migrated it to Offline and the regional tabs, including cancellation, invalid budgets, stale signals, switching regions and reconnecting pins. The complete cache suite then passed. Its delayed loopback transport received exactly one request before cancellation.

## Results

| Operation | Expected | Observed |
| --- | --- | --- |
| Missing fifth tile, wrong revision, retry with correct tile | Keep completed work, block incomplete navigation, then recover. | Both failures retained four verified tiles. Retry produced a 13.2 mi route with 13 reservations and just one mounted tile. |
| Final preview and retained graph | Count all prepared tiles and keep initially resident roads for reroutes. | The updated preview reported 13 cached tiles. Solving the reverse drive from the retained graph alone succeeded across 21,248.63 m. |
| Replacement and disk pressure | Preserve an active trip during a second preview. Release abandoned work and reject limits smaller than the protected data. | Esc during a replacement worker left one active reservation owner. A one-byte deficit was rejected. Exact fit evicted an unrelated object. Ending navigation allowed all 13 to be evicted. |
| Zero transfer, tiny worker memory and retry | Reject new downloads and oversized builds. Reuse verified cached data after restoring memory. | No network attempts. The GPS reported each limit and then offered a 1.1 mi route from two cached tiles. |
| Regional pins and shared reservations | Count a shared object once and protect it until the last owner releases it. Preserve the Seattle offline trip. | Final rerun passed at exact budget. The Seattle planner pinned 42 chunks. Space Needle navigation showed 63 points and the vehicle drove with zero network attempts. |
| Raw T-junction joins | Connect eligible dangling ends through 0.649 m and reject 0.651 m. Keep one-way restrictions, unrelated crossings, bridges, major highways and prepared node identity intact. | All 144 checks passed across positive, negative and zero grid boundaries. The earlier 33 router checks also passed. |
| Prior routes and UI | Preserve cached launches, GPS interactions and prepared route detours. | Seattle and Montana restarted offline on asphalt. Seattle drove 25.7 m with zero fetched bytes. Both Elko directions, Seattle reroute and arrival, and the unprepared offline edge fixture passed. |

The long-route test verifies preparation and startup. I did not drive the entire 13.2 mi, assess visual fidelity, run exports or measure public-provider reliability. The regional transport test used a local delayed server.
