# M3.9 independent review

I used 1st Ave NE in Seattle, with the coverage edge at local z = −12,500 m. The drive starts via the menu and checks the selected surface, location and generator. I aligned the car once before applying throttle via the game's W input. No repositioning or forced retry occurred during the crossing. Godot 4.5.1 ran from source with disposable user data.

```bash
export XDG_DATA_HOME=$(mktemp -d)
timeout 30 .deps/godot --headless --path game --script "$PWD/tests/review/m39_chart.gd"
for mode in guard cold replay; do
  timeout 100 .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/m39_drive.gd" -- --menu "$mode"
done
export XDG_DATA_HOME=$(mktemp -d)
folder="$XDG_DATA_HOME/godot/app_userdata/Drive/m3"
mkdir -p "$folder"
echo '{"sha":false,"size":-1}' >"$folder/world4_2624_5713_0.json"
timeout 80 .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/m39_drive.gd" -- --menu bad
```

| Operation | Expected | Observed after fixes |
| --- | --- | --- |
| Chart | Map cell corners and 1 cm offsets consistently across all three regions. Blend heights at the outer edge. Split roads through disjoint coverage in both directions. Avoid duplicate terrain, preserve slope and retain the nearest tile under pressure. | 4,218 assertions passed, including a synthetic 1,250 m segment with 60% outside coverage and a budget allowing one of two tiles. |
| Guard | Offline northbound approach stops while still on installed pavement. Retry keeps the car stationary. | Stopped after 35.81 m at z = −12,493.01, held for 50 ticks with zero requests. |
| Cold | Generate an exterior start at (529, −12,557) and drive south onto installed pavement without interruption. | Four requests, 367,390 bytes, single mount of (2624, 5713). Trip increased by 77.06 m to z = −12,479.96. |
| Replay | Same crossing offline from the shared cache. | Single mount, zero requests, same end position and distance. Both crossings had zero air or dirt samples, maximum displacement 0.202 m and vertical step 0.0202 m per physics tick. |
| Bad | Reject malformed tile metadata without starting on missing geometry. | Paused at spawn with “Outside cached coverage”, zero attempts and no mounted tiles. |

The first cold run failed the 45 s readiness check. Replaying offline reproduced a second mount and a paused game even though the requested location was available. I reported the zero-position eviction during initial vehicle recovery. After the implementer guarded that interval, both runs passed without manual resumption.

These checks use vector scenery with photography disabled and the game's offline switch. They do not assess rendered appearance, physical network isolation, package exports, sustained memory use or other real-world intersections.
