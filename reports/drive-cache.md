# GPS whole-drive scenery preparation

The GPS preview now uses the same geographic bounds as the car. The previous 15 km destination check and 1.45-tile download radius have been removed. A purely generated world still extends roughly 50 km in each direction from its initial tile. Installed regions use their terrain bounds plus the existing 50 km extension. There is no intercontinental routing or coordinate rebasing.

## What the driver sees

Choose a destination with **G**. GPS first uses the installed network when both endpoints are inside it. Otherwise it checks a strip between the car and destination. **Prepare full drive** uses the current transfer, disk, detail and aerial settings. **Check cached drive** checks for local data with downloads disabled. A wider search is available if roads in the first strip do not connect. GPS checks the resulting driving path and a margin on each side before enabling navigation. If the actual path needs additional tiles it asks to prepare them. The route can still fail on disconnected roads, missing source data or insufficient budgets.

The worker processes one additional tile at a time, verifies and caches its source bundle, builds it to validate memory requirements and keeps its roads for routing. Only nearby meshes remain in the world. The active route and its replacement preview have separate reservations in the shared cache. Esc cancels preparation, releases the preview's reservations and keeps completed files available for reuse. Arrival, ending guidance or exiting releases drive reservations. Normal eviction can then remove files. To prepare for an offline restart, use the same aerial setting and repeat the destination. Pinned regional trips keep their original coverage limits.

An unexpected detour can still need new tiles. Road connectivity is inferred from vector geometry where node IDs are absent. Raw street ends within 0.65 m of a through road can join it, with exclusions for marked bridges and major highways. Incomplete source attributes and geometry can still produce errors.

## Verification

From the repository root, use disposable data directories. The online commands contact the public scenery providers.

```bash
bash tools/export.sh
check_drive() {
  dist/Drive --headless --fixed-fps 60 --script "$PWD/tests/drive_cache.gd" -- --menu "$@"
}
export XDG_DATA_HOME=$(mktemp -d)
.deps/godot --headless --path game --fixed-fps 60 --script "$PWD/tests/drive_cache.gd" -- --menu --online --meridian
check_drive --offline-cache --meridian
check_drive --montana
export XDG_DATA_HOME=$(mktemp -d)
check_drive --online --aerial
check_drive --offline-cache --aerial
```

- Boise (43.615, −116.2023) to Meridian (43.619, −116.394) produced a 9.9 mi route. The cold vector run charged 3,595,634 bytes for 41 provider requests. All ten route tiles were prepared with only the departure tile mounted. On restart the Linux export loaded all ten by advancing streaming focus across the route with zero download attempts. Four were resident at the end.
- Brooks & Reserve to Hamilton produced a 43.2 mi route from installed roads with zero raw requests.
- The first Boise to Old Penitentiary test failed even after widening the search. A street tip was 0.04 m from East Warm Springs Avenue. Restoring this missing junction produced a 2.5 mi route through the original four tiles without needing the wider search.
- The long tests exercised routing, preparation and streaming focus. They did not drive every mile or validate visual realism. The [independent review](review-drive-cache.md) covers cancellation, stale resident metadata, transfer and memory limits, disk pressure, disconnected roads, long routes and older pinned trips.
- With aerial imagery enabled, the cold 2.5 mi Boise export used 22 requests and 8,488,365 bytes. All four tiles loaded with 2025 imagery after restarting offline, with zero requests.
- With the same Boise cache, run `dist/Drive --headless --fixed-fps 60 --script "$PWD/tests/live_drive.gd" -- --menu --offline-cache --paced --gps boise`. A 587.47 m physical drive crossed the first boundary and reached the GPS destination with zero requests, air or dirt samples. At wall-clock speed there were no holds. Under accelerated headless simulation without `--paced` one 51 ms safety hold occurred during mesh loading.
