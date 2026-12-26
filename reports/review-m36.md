# M3.6 independent review

I tested the game in fresh Linux processes with Godot 4.5.1. The independent harness starts a private loopback server, counts its requests, recomputes byte totals from the packaged catalogs, checks cache file contents and tests launches through the production menu. All damage and snapshot changes use disposable fixtures.

## Reproduction

After importing the game, run from the repository root. Require the final success line and zero script errors in each run. The menu processes must share the same fresh user directory.

```sh
python3 tests/review/m36_cache.py
python3 tests/review/m36_revision.py
python3 tests/review/m36_trace.py
export XDG_DATA_HOME=$(mktemp -d)
for mode in --create --drive --mt-create --mt-drive; do
  timeout 90 .deps/godot --headless --path game --fixed-fps 60 \
    --script "$PWD/tests/review/m36_menu.gd" -- --menu "$mode" || exit 1
done
```

## Results

| Exercise | Expected | Observed after fixes |
| --- | --- | --- |
| Inspect route and area estimates | No requests, unique known IDs, full region equals catalog | Passed for all three catalogs. The 15 start-centered areas included every prefetch neighbor at 72 perimeter samples per area. |
| Check I-80 branches | Include the neighborhood of each ramp vertex in the tested span | Passed at 193 vertices with absolute east coordinate up to 18.5 km, drawn from 34 mapped motorway links. |
| Westlake and Denny cold, warm, disconnected | Exact budget accepts, one byte short refuses before any request | 42 requests and 3,193,959 verified bytes cold. Zero requests and bytes on warm and offline preparation. Zero and negative disk limits and negative transfers refused. |
| Full disk and unpinned pressure | Pinned content stays intact, transient misses remain drivable | Two Elko bands decoded in memory without writes or eviction of the Seattle pin. After Seattle release, reducing the limit to 1,713,856 bytes retained only the 15 Hamilton bands. |
| Refresh | Check bytes even on cache hits. Reject short, modified, offline and over-budget transfers | Successful refresh fetched 42 chunks. A half response and a same-length mutation stopped on the first request with no change to the pin. Offline and one-byte-short cases made zero requests. |
| Replace pin and roll back | Account for overlap once and reject a damaged predecessor | Mercer added 12 chunks and 1,037,969 bytes. The combined 4,231,928-byte budget passed. One corrupted old object blocked rollback. Restoring that object allowed a disconnected rollback. |
| Strict pinned restart | Restrict access to the active pin even when others are cached | Decoded 46 I-80 bands offline after 4,570,756 bytes cold. Switching to the 16-band East hills area reused cached bytes. A fresh process decoded these but refused the prior-only bands. |
| Interrupted index and cancelled download | Keep existing data intact | Truncating the index blocked a one-byte resize. A delayed response let me cancel on request one. No pin or file change, and controls unlocked. |
| Compatible revision | Keep the old pin until refresh and restore either revision without source files | Changed two neighboring bands in a temporary copy. Both decoded as shipped before refresh and as the fixture revision afterward. Removed both sources and rolled back then forward. Neither replay mixed markers. Changing the geographic origin blocked rollback and both bands. |
| Pointer input and restart | Browse regions, return to starts, prepare, restart, then drive offline | Passed. The test track offered no plan. Seattle drove 25.7 m on asphalt after restart with 14 cache hits, zero attempts and zero source bytes. |
| Montana group selection | Offer different defaults and preserve a common pin | Highway offered Missoula to Hamilton. Missoula offered Brooks through Lolo. After pinning Brooks and restarting, both opened on Brooks. Drive Offline spawned on asphalt with no requests or source bytes. |
| Elko comparison diagnostics | Preserve exact equality and save all passes before reporting a trace mismatch | Synthetic telemetry accepted equal copies and rejected both short and long traces, missing and moved signs, and one floating-point step of speed drift. The first mismatches were correctly identified at warm ticks 0 and 60 and offline tick 120. All three logs were saved in every run. |

## Reproduced failures and retests

1. During integration an inferred type in the store prevented compilation. After correction, an exact-limit cold pin succeeded but the freshly parsed index was empty. Numeric JSON lengths became floating point values that failed string-based integer validation. I reported these failures and reran the cold and warm tests after the type fixes.
2. With Westlake pinned at its exact size, I blocked the last Mercer-only destination with a directory. The attempted budget increase failed but left 4,147,253 bytes under the old 3,193,959-byte limit. The revised writer reconciled against the previous budget, retained the old pin and allowed the subsequent retry.
3. After switching into the Elko planner, a late signal from the detached Seattle Drive Offline button launched Seattle. I repeated the same-frame transition with late drive and release signals after the controls gained ownership checks. Neither action affected the current selection or the pin.
4. Brooks through Lolo originally started on Brooks NE, facing away from Lolo. Changing it to Brooks SW left an outdated default in the planner. A fresh Missoula selection then opened on Hamilton. After the default was updated, all four menu processes passed and Drive Offline launched on Brooks SW at (159.21, −85.33) m with zero source attempts.

## Limits

The initial Elko run failed exact comparison. Its cold and warm distances differed by 4.28 mm over 98 km and its final ticks differed by one. The original samples were unavailable for diagnosis. The synthetic test replaces the game process, pinning and geographic checks. It verifies reporting and log retention only. The cause of the original discrepancy is unconfirmed.

These checks exercise prepared regional catalogs and a controlled origin. They do not establish public-source performance, a physically full filesystem, process death during a rename, concurrent writes from multiple game instances, GPU usage or a sustained drive. The area tests sample catalog availability, not actual driveability everywhere within a radius. The restart drive is a short input check. See the separate driving results for boundary and duration coverage.
