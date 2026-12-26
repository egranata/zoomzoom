# M4.3 · Scenery storage

Open **Offline maps → Storage** to check the space used by scenery across all regions. The storage bar counts each cached file once. For each entry, compare the full size with the bytes used only by that entry. A saved drive and a regional pack can share most of their files.

![Scenery storage with three regional packs, a rollback copy and a saved trip](scenery/storage.png)

## Check or recover a drive

Selecting a pack shows whether its files are present and have the expected sizes. **Verify files** also checks the SHA-256 digest of each pinned file in a background thread. An exclamation mark identifies affected entries. Verification works offline. If you leave during verification, the screen waits for it to finish.

- **Manage region** opens the regional planner. Use **Refresh from source** to replace bad files or **Roll back** to return to the prior pack when available. **Release pins** in the regional planner releases both regional versions.
- **Discard rollback** releases just the previous pack. You lose the option to switch back to it.
- **Remove trip** removes that saved drive from the launcher. For a damaged drive, prepare and save the route again.
- **Clear unused scenery** deletes files outside current packs, rollback copies, saved drives and active reservations. Unpinned routes can require new downloads. The game installation and saved places stay intact.

Removing an entry releases its reservation. To reclaim the space immediately, clear unused scenery afterwards. Both operations require confirmation in Storage. Press **Esc** to cancel a confirmation. A changed selection or a different set of files requires a new confirmation.

The totals cover the cache’s content-addressed binary objects. They exclude the installed game, small lookup indexes and temporary files. Verification checks pinned file integrity. It cannot establish whether an entire road is drivable or a third-party data source is still available. An unreadable index disables cleanup. No migration is required for older trip indexes.

## Linux release checks

A fresh profile saved Seattle’s Space Needle route, prepared regional packs for all three areas and retained a previous Seattle pack. Verification found no damaged objects. Discarding the previous version left disk usage unchanged. Clearing unprotected data reduced usage from 10,786,494 to 10,469,664 bytes. The remaining regional drives stayed protected and the saved drive reopened with guidance after an offline restart.

The following commands reproduce the storage checks in a disposable profile. The graphical run writes the screenshot into that profile.

```sh
bash tools/export.sh
XDG_DATA_HOME=$(mktemp -d) dist/Drive --headless --script "$PWD/tests/pack_store.gd" -- --offline-cache
export XDG_DATA_HOME=$(mktemp -d)
touch "$XDG_DATA_HOME/pack-test"
dist/Drive --headless --fixed-fps 60 --script "$PWD/tests/saved_trips.gd" -- --menu --offline-cache
dist/Drive --audio-driver Dummy --disable-vsync --fixed-fps 60 --script "$PWD/tests/pack_panel.gd" -- --menu --picture
dist/Drive --headless --fixed-fps 60 --script "$PWD/tests/saved_trips.gd" -- --menu --offline-cache --reopen
python3 tests/review/m36_cache.py --export
bash tests/review/pack43.sh
```

See the [independent review](review-pack43.md) for failure cases and remaining gaps.
