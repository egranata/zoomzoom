# Independent review of the Seattle Mercer interchange

I used the OSM source, the packaged bands and Godot 4.5.1 collision queries. My tests exercise the production menu and game. They do not depend on the implementation's path-following controller.

## Reproduction

From the repository root, using a local Seattle extract matching the bake and imported game assets, run the following. The first two commands create local review inputs. Skip them if merc.osm already exists.

```sh
(cd .deps/geo && LD_LIBRARY_PATH=../usr/lib64 ../usr/bin/osmium extract -s complete_ways -b -122.336,47.615,-122.32,47.634 seattle.osm.pbf -o merc.osm.pbf)
(cd .deps/geo && LD_LIBRARY_PATH=../usr/lib64 ../usr/bin/osmium tags-filter merc.osm.pbf w/highway=motorway,motorway_link,trunk,primary,secondary -o merc.osm)
python3 tests/review/mercer_source.py
export XDG_DATA_HOME=$(mktemp -d)
for flag in '--offline-cache --missing' '--spawn' '--offline-cache'; do
  timeout 90 .deps/godot --headless --path game --fixed-fps 60 --script "$PWD/tests/review/mercer.gd" -- --menu $flag || exit 1
done
XDG_DATA_HOME=$(mktemp -d) timeout 160 .deps/godot --headless --path game --fixed-fps 60 --script "$PWD/tests/review/m35_seattle_tiles.gd"
```

## Results

- Expected source geometry and lane counts, omission of the two conditional-access links and consistent band contents. All 35 way checks passed. Six bands matched the catalog. All 3,932 building IDs had unique owners. In the interchange sample, 191 trees cleared pavement by at least 1.677 m. Three trees inside building polygons were already present in `git show bc479f8:game/m3/seattle/0_0.bin`. No new overlaps appeared.
- Selected Seattle, Missoula, Seattle, then Mercer. Empty offline cache correctly blocked driving and retry. Fresh start loaded 1,255,856 bytes. After 340 throttle ticks the car reached x 14.12, z −174.30 on asphalt at 17.64 m/s. Reopening offline recorded 14 hits and zero source bytes. All four guide nodes appeared once, faced oncoming traffic and showed the correct split order.
- Checked lane centers at one-metre intervals from z −585 to 230 along four route chains. Expected continuous pavement, 2.2 m vehicle clearance, walls and ceilings on both bores, and distinct surfaces at every sampled crossing. The first bake exposed dirt through way 22768208 near (575.84, 135.86) and (575.80, 95.86), with transverse grades reaching 28.4% nearby. I reported these failures. After the terrain taper changed, all 13,327 rays across 27 ways passed. No sampled crossfall exceeded 13%. The eleven pavement separations ranged from 5.65 to 11.30 m.
- Seattle regression checks passed. Denny endpoints met exactly and both reference crossings retained 5.65 m separation. Three cycles of eviction and remount retained stable mesh hashes and 250 nodes per cycle. Zero stream failures.
- Closer inspection of the largest rise revealed a separate collision issue. The left lane of 393047830 at (359.23, −266.26) caught the elevated edge of 22768209, rising 0.346 m in one metre. I tightened the test to flag changes of 0.20 m or more and reproduced the failure before returning it to the implementer.
- Following the revised overpass and merge treatment I reran the source, missing-data, start and offline checks. All passed. I extended the lane checks through z 430, including the southbound merge, for a total of 13,809 successful ray queries on the final bake. The maximum rise or fall over a one-metre sample dropped to 0.122 m and the revised minimum pavement separation was 5.101 m.

## Limits

The checks use local OSM and pavement samples. They do not verify surveyed grades, historic or time-dependent lane access, real sign artwork, photo registration, visual rendering or steering through every ramp at speed. The 20 cm per metre and 15% crossfall thresholds flag large discontinuities and slopes. They do not certify highway design compliance. Three legacy tree overlaps remain.
