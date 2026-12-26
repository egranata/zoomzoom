# M4.3 independent storage review

I used Godot 4.5.1 from the imported development tree. The two new tests use disposable profiles. The UI fixture seeds two actual Elko plans from the local installation, then checks a pinned launch offline. Its tiny saved-trip entry is synthetic and exercises storage, without attempting to deserialize it as a route.

## Reproduction

```bash
bash tests/review/pack43.sh
python3 tests/review/m36_cache.py
XDG_DATA_HOME=$(mktemp -d) .deps/godot --headless --path game --fixed-fps 60 \
  --script "$PWD/tests/pack_store.gd" -- --offline-cache
export XDG_DATA_HOME=$(mktemp -d)
touch "$XDG_DATA_HOME/pack-test"
.deps/godot --headless --path game --fixed-fps 60 \
  --script "$PWD/tests/pack_panel.gd" -- --menu
```

## Findings and retests

Godot accepts both `("+"+"9".repeat(63)).is_valid_hex_number(false)` and the corresponding minus-prefixed string. That made the original cache predicate accept unrelated filenames. I reported this to the implementer. The final predicate excludes both signs. The retest left both sentinel files, an uppercase name, an unrelated binary and a temporary file intact.

I also flagged a gap between the new cleanup revision check and its caller. The final UI passes the displayed revision. During confirmation I replaced an unused 8-byte object with a different 8-byte object. Cleanup refused the stale confirmation, preserved the replacement and required a fresh pair of clicks. I reran after the wording fix for a single damaged entry.

| Operation | Expected and observed |
| --- | --- |
| Inventory and verification | Six files totaled 72 bytes, 55 protected and 17 unused. Exclusive sizes were 5, 0 and 13 bytes for current, previous and saved entries. Changing a shared file without changing its length flagged exactly two entries. |
| Reservations and stale metadata | Replacing a previous pack with different objects but matching title, catalog and size prevented its release under the old selection. Cleanup retained 53 bytes while active reservations existed, then 12 bytes after their release. Direct current removal and invalid slot requests failed. |
| Write failure and broken index | Blocking the stage path with a directory caused the release to fail and kept the reservation. Removing the obstruction allowed retry. Truncated metadata disabled Verify and cleanup and preserved files. |
| Interaction order | I used mouse events to open Storage, select rows and switch from rollback to saved trip during confirmation. The old confirmation did not carry over. Escape disarmed cleanup. With the writer held, Verify disabled cleanup and Escape deferred the return until the worker finished. |
| Offline regression | Verification detected one same-size corrupted trip. Removing that entry and the rollback retained the current Elko pack. Manage region went to Elko, rollback became unavailable and Drive offline launched on asphalt without a request. |

Both independent scripts reported zero failures. The older M3.6 suite passed, including loopback failures and recovery. I also reviewed and ran the two implementation fixtures. The three-region cleanup reduced object storage from 10,571,718 to 10,254,888 bytes and left all remaining packs valid.

I did not independently exercise a release binary, render screenshots, force a filesystem-level unlink failure, or test multiple game processes modifying a common index. The blocked stage path tests write failure only.
