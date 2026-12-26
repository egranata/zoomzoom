# Independent Seattle street and landmark review

I tested the production scene and collision bodies with Godot 4.5.1. The tests use live lane probes, a three-lane driving controller independent of the implementation's route follower, pointer input, repeated scene changes and Vulkan captures.

## Reproduction

From the repository root after importing the game, use a disposable data directory for each survey and one shared between cache tests. Treat script errors and missing result lines as failed runs even if the engine exits zero.

```sh
for mode in '' '--drive' '--towers'; do
  XDG_DATA_HOME=$(mktemp -d) timeout 150 .deps/godot --path game --headless --fixed-fps 60 \
    --script "$PWD/tests/review/seattle_views.gd" -- --seattle --approach 3 $mode
done
export XDG_DATA_HOME=$(mktemp -d)
for mode in '--offline-cache --missing' '' '--offline-cache'; do
  timeout 100 .deps/godot --path game --headless --fixed-fps 60 \
    --script "$PWD/tests/review/seattle_views_menu.gd" -- --menu $mode
done
for name in mercer m35_seattle_tiles; do
  XDG_DATA_HOME=$(mktemp -d) timeout 160 .deps/godot --path game --headless --fixed-fps 60 \
    --script "$PWD/tests/review/$name.gd" -- --menu
done
export XDG_DATA_HOME=$(mktemp -d)
timeout 120 .deps/godot --path game --disable-vsync --audio-driver Dummy --fixed-fps 60 \
  --script "$PWD/tests/review/seattle_views_menu.gd" -- --menu --picture
python3 tests/review/seattle_views_data.py "$XDG_DATA_HOME/piers.json"
```

Use a working display for the last Godot command. The test writes Wheel.png, Needle.png and the support locations into the disposable directory. The data test compares vegetation with commit `355a38f`. For the negative control use its Linux export in place of `.deps/godot --path game` for the grade and drive cases of the first loop.

## Grade and collision results

- The probe expects asphalt at lane centers, clear space above the car and no change over 12.5 cm per half metre. It tests 74 ways from 5th Avenue North near Mercer to 5th Avenue South at z 2610, including both branches under the monorail. Seven cross-street ways receive extra checks within 12 m of their intersections.
- In the old export I observed 18 unacceptable changes along Fifth alone, including 78.8 cm at Spring and 73.1 cm near Madison. Seven samples encountered terrain near z 2120 and 2240. The three physical drives, targeting 8 m/s, all stopped at Spring after 74–76 m.
- After remediation all 24,434 Fifth samples plus 516 cross-street samples passed. The largest change was 10.3 cm. Each lane advanced 202 m from just below Seneca past Madison, with lateral drift under 23 cm and no loss of asphalt.
- The preliminary fix introduced two new bridge steps outside the main test route. I measured gaps of 37.8 cm on Terrace Street and 2.735 m on Yesler Way over 32 cm of travel. After the southern taper changed, a repeat showed identical joint heights and at most 3.17 cm change over 32 cm in either lane.

## Landmarks and regressions

- I found a scene compilation failure and an out-of-range child index during wheel assembly. Both were fixed. The new menu rows survived Seattle → Track → stale button event → Elko → Seattle, then pointer clicks launched the Great Wheel and Space Needle in sequence. Empty offline cache blocked both launches and retries safely. Fresh starts showed Alaskan Way and 5th Avenue North on the map and drove 42.9 m and 34.4 m respectively on asphalt. Reopening offline used 14 cached bands per launch and transferred zero bytes.
- Independent control points from Seattle OSM ways 12903132 and 1582075567 put the landmark anchors near (−1000, 278) and (−494, 1873). Both landmarks projected inside the 1280 × 720 frame and had clear sightlines to their upper sections. The graphics test measures height on Vulkan because the headless renderer returns empty MultiMesh bounds.
- Initial unshifted monorail supports encroached on Fifth and several cross streets. I reported the stations, then tested the revised renderer transforms. All 50 support centers were at least 89 cm outside mapped road widths. The 283 additional trees cleared pavement by at least 1.61 m and none lay inside sampled building footprints. The 16 checked bands included 18 distinct tower parts with positive heights.
- The Mercer regression passed 13,809 rays across 27 ways. The two Denny Way joints met without a step and reference bridge clearances remained 5.65 m.

- I confirmed all 18 tower roof colliders at their intended heights. A further 8,756 longitudinal rays through public lane centers near the tower bounds hit no building walls at a height of 1 m. The sample excludes service roads, unnamed ways and motorways.
- Three eviction and remount cycles released the old Lake Union tiles and retained stable geometry. The scene returned to 281 nodes each time. All 101 mounts completed with no stream failures.
- A revised Pier 57 deck intersected the lowest cabin by 12.5 cm in the Vulkan test. After the hub was raised I repeated the check. The sampled clearance was 0.88 m. The wheel carried 42 level gondolas, moving 26 cm in 20 frames.
- The final Vulkan smoke run found 5,280 streetcar rail pieces and six detailed parked-car meshes. Both starts passed after the promenade, museum and parked vehicle revisions. The captures showed the pier behind the promenade, the museum below the Space Needle and the parked cars along Fifth.
- Desktop focus loss caused an initial paused capture. The picture test now sends the documented resume input if the application loses focus. The headless cache and gameplay tests do not auto-resume.

## Limits

The survey checks the simulated mesh and vehicle. It does not validate surveyed elevations. Lane samples do not cover every tire position, turn or speed. The landmark test checks geometry, movement and launch framing. It does not establish photographic accuracy, matching facade details or visibility in every aspect ratio. The checks use the source game on Linux, with a prior export as the negative control.
