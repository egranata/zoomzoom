# M0 geography checks

## Frozen M0 snapshot

[Source inventory](inventory.json) records real road tags, coordinates, observed heights and hashes. [Coverage manifest](coverage.json) pins both city centers and launch boundaries. The PBF replication timestamp for both is 2026-12-24T21:21:14Z.

- Missoula uses TIGER/Line 2025 Montana place GEOID 3050200, a 4,349-point multipolygon covering 90.73 km² land and 0.49 km² water. Preserve detached portions and reproject from NAD83. Brooks and Reserve share OSM node 7579296340 at 46.8365919, −114.0394796. EPQS reports 964.25 m (acquired May 3, 2024). Four approaches have lane counts 5–6. One lacks speed information. Check conflicting lane and turn counts on way 1379416931 and the disused railway crossing before building the junction.
- Elko uses a 16,093.44 m geodesic radius around OSM node 150960267 at 40.83269, −115.7630942. The I‑80 sample at node 728623421 (40.8795359, −115.7178156) measures 1,562.66 m (acquired August 3, 2023). Way 58792602 is a two-lane one-way motorway tagged 80 mph. It runs northeast to −115.6694524 longitude, consistent with eastbound travel.
- Combined statewide PBFs take 226.8 MB and the Census archive takes 2.3 MB. For initial hosting estimates, 905 km² of base area at 10 m spacing needs roughly 18 MB of raw 16-bit heights. Allow additional storage for buffers, distant relief, vectors and road graph data. Re-estimate with measured M3 packs.

## Collect and verify samples

Run from the repository root with Python 3.11+ and the [Osmium CLI](https://osmcode.org/osmium-tool/) on PATH. Tested with osmium-tool 1.19.1, libosmium 2.23.1 and PyShp 3.1.14 for Census polygons. Keep each snapshot in its own cache directory. A new directory fetches a new snapshot.

```sh
cache="${XDG_CACHE_HOME:-$HOME/.cache}/drive/m0"
python3 tools/geo/probe.py --cache "$cache" --fetch
python3 tools/geo/probe.py --cache "$cache" > "$cache/inventory.json"
python3 tools/geo/probe.py --cache "$cache" --region elko
python3 tools/geo/coverage.py --cache "$cache" --fetch > "$cache/coverage.json"
```

The first command downloads statewide PBFs from Geofabrik ([Montana](https://download.geofabrik.de/north-america/us/montana.html) and [Nevada](https://download.geofabrik.de/north-america/us/nevada.html)). Allow about 220 MB plus working space for XML. This estimates source data only. Measure gameplay pack sizes in M3 after quantization and compression. A preexisting `montana-latest.osm.pbf` or `nevada-latest.osm.pbf` is reused. [Osmium extract](https://docs.osmcode.org/osmium/latest/osmium-extract.html) clips complete ways to each search window. Two [USGS EPQS](https://epqs.nationalmap.gov/v1/docs) queries ask for meters at the selected road nodes. These are point samples of terrain, unsuitable as bridge deck heights or a replacement for DEM rasters in M2.

Without `--fetch`, the probe reads only cached XML and JSON, reports OSM IDs, tags, coordinates, elevation, counts and hashes. Archive matching PBFs, XML, EPQS responses and inventory together. Review actual coordinates before freezing release starts. Use a clean cache if interrupted data or stale files are detected. The tool reports hashes of supplied files and does not verify that externally substituted XML was generated from the adjacent PBF.

© OpenStreetMap contributors, [ODbL](https://www.openstreetmap.org/copyright). Keep the extracts under ODbL, track USGS elevation separately and preserve each inventory. See [distribution requirements](../architecture.md).

## Reference sheets

| Region | Search and selection | Verify before freeze |
| --- | --- | --- |
| Missoula | West −114.066, south 46.81, east −113.99, north 46.86. Select a node shared by Brooks Street and South Reserve Street. | Inspect each carriageway, turn lanes, stop lines, signals, medians and mountain profile. The shared node anchors the junction. Place playable starts two blocks back. Compare with [Missoula County survey records](https://www.missoulacounty.gov/departments/surveyors-office/surveying-data). |
| Elko | West −115.735, south 40.81, east −115.66, north 40.91. Select an eastbound I‑80 motorway node east of town by local segment direction. | Check direction across the entire way, valley profile, posted speed, exit and ramp continuity, separated westbound lanes and bridges. Record a second start at the western margin of the [release disk](../world.md) for the full 30 km run. |

The search windows are smaller than the release boundaries. Full visual reference captures, precise start offsets, controller phases and turn permissions remain for M2–M3. Test each approach using the [validation plan](../validation.md).

## Offline reproduction in this workspace

The ignored directory `.deps/geo` holds both downloaded extracts, sample XML, raw EPQS responses and the Census archive. Omit `--fetch` for the frozen snapshot. A later live download can differ.

```sh
export PATH="$PWD/.deps/usr/bin:$PATH"
export LD_LIBRARY_PATH="$PWD/.deps/usr/lib64"
export PYTHONPATH="$PWD/.deps/usr/lib/python3.15/site-packages"
python3 tools/geo/probe.py --cache .deps/geo | diff -u docs/geo/inventory.json -
python3 tools/geo/coverage.py --cache .deps/geo | diff -u docs/geo/coverage.json -
python3 tests/review/m0_geo.py
```
