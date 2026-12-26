# M4.4 · Generated scenery and station access

The runtime importer now reads waterways, polygon holes, public parking aisles and fuel locations from the vector tiles it already uses. With downloads enabled, older tiles can be enriched locally from their verified inputs. A failed conversion leaves the legacy scene available. Offline playback and saved trip references keep their original objects.

![Boise station with an open forecourt and pump islands](scenery/boise-access.png)

A service lane near a mapped fuel location can receive a paved apron. A qualifying low rectangular building over a driveway becomes a canopy with open sides. The generator tries corner pumps, inset locations and a central pair between parallel lanes. It leaves the roof unsupported if every placement conflicts with traffic. Fuel consumption and refueling belong to M6.

![Boise waterway and parking bays beside a mapped service aisle](scenery/boise-bank.png)

Water, banks, land cover and parking follow terrain triangles and respect prepared map boundaries. Water is decorative. Pavement provides collision without adding routes. Where lots lack outlines the game estimates rows of bays along public parking aisles. It limits the number per area, so rows can stop partway down a drive. Tree and scrub placement depends on mapped cover, regional estimates and a per-tile budget. Positions, widths, colors, canopy identities and individual bays are approximations.

## Verification

I exported with Godot 4.5.1 on Linux and used disposable copies of two Boise aerial tiles and ten Boise–Meridian vector tiles. The [independent review](review-m44.md) includes the failed cases, fixes and regression commands.

```bash
bash tools/export.sh
python3 -B tests/fuel_source.py
python3 -B tests/review/m37_source.py
export XDG_DATA_HOME=$(mktemp -d)
for test in fuel vegetation m3_pavement review/m37_mesh review/m44_mesh; do
    dist/Drive --headless --script "$PWD/tests/$test.gd" -- --offline-cache
done

# Use pre-M4.4 XDG data directories for the two profile variables.
for profile in "$MERIDIAN_PROFILE" "$BOISE_PROFILE"; do
    export XDG_DATA_HOME=$(mktemp -d)
    cp -a "$profile/." "$XDG_DATA_HOME/"
    touch "$XDG_DATA_HOME/upgrade-test"
    dist/Drive --headless --script "$PWD/tests/land_upgrade.gd" -- --menu --offline-cache
    if [[ "$profile" == "$MERIDIAN_PROFILE" ]]; then
        dist/Drive --headless --fixed-fps 60 --script "$PWD/tests/drive_cache.gd" -- --menu --offline-cache --meridian
    fi
done
dist/Drive --headless --fixed-fps 60 --script "$PWD/tests/live_drive.gd" -- --menu --offline-cache --gps boise
dist/Drive --headless --fixed-fps 60 --script "$PWD/tests/forecourt.gd" -- --menu --offline-cache
PICTURES=$(mktemp -d) dist/Drive --disable-vsync --audio-driver Dummy --fixed-fps 60 --script "$PWD/tests/land_views.gd" -- --menu --offline-cache
```

- All 15 Python tests and five geometry suites passed. All 12 tiles upgraded with zero transfers. Pinned objects, heights, roads and input records matched. Running the independent legacy test on an already upgraded directory failed its legacy preconditions. I repeated it on fresh copies with `REVIEW_UPGRADE=1`. All 24 builds passed the determinism, pin and transfer checks.
- GPS and offline route focus covered ten vector tiles with four resident at the end. This exercises streaming without driving the whole route.
- The car drove 14.14 m along the mapped lane through a canopy and reached 9.79 m/s on asphalt. The separate Boise GPS run drove 587.65 m at up to 32.05 m/s with no dirt or airborne samples. One loading hold lasted 246 ms on the final run, with a maximum reported frame of 139 ms. Smooth streaming remains open.
- I inspected six Vulkan views. The first captures showed shadows without visible decorations near tile edges. The game now groups nearby details in 160 m cells and uses distance hysteresis with fading disabled. The final views show station supports, trees, parking stripes and waterways. Objects can pop into view at the distance threshold.
- The checks used cached inputs. Live provider availability, global coverage and the M4 regional coverage audits remain unverified.
