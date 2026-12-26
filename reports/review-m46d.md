# M4.6d independent review

I tested the installed Seattle snapshot against `4f647e6` with Godot 4.5.1 headless. I used disposable game copies and profiles for iteration. The reviewed catalog was `c1ff362403586aa89fce1720d71479ed0cafc42096ee3880734d6d951f827e35`.

## Reproduce

Run from the repository root with the imported project, local Godot, osmium and the Washington state PBF in `.deps`.

```bash
set -e
work=$(mktemp -d)
git archive 4f647e6 game | tar -x -C "$work"
cp -a game/bin game/.godot "$work/game/"
python3 -B tests/review/m46d_sources.py
for area in existing edges city island north south; do
    python3 -B tests/review/m46d_scan.py "$area" "$work/game" "$work/base-$area.json"
    python3 -B tests/review/m46d_scan.py "$area" game "$work/now-$area.json" \
        --compare "$work/base-$area.json"
done
export XDG_DATA_HOME=$(mktemp -d)
.deps/godot --headless --path game --fixed-fps 60 --script "$PWD/tests/review/m46c_routes.gd"
probe_portals() {
    local project="$1"
    shift
    .deps/godot --headless --path "$project" --fixed-fps 60 \
        --script "$PWD/tests/review/m46_portals.gd" -- --menu "$@"
}
export XDG_DATA_HOME=$(mktemp -d)
touch "$XDG_DATA_HOME/review46"
probe_portals "$work/game" --pin
probe_portals "$work/game" --prepared-only --before-cuts --after-lake
probe_portals game --prepared-only --expect-incompatible
probe_portals game --ordinary
export XDG_DATA_HOME=$(mktemp -d)
touch "$XDG_DATA_HOME/review46"
probe_portals game --pin
probe_portals game --prepared-only
```

## Road identity and direction

I queried 22 tunnels, eight building passages and four edge links in the Washington extract. All 34 appeared with the original node sequence, direction and tunnel classification. I checked all 42 copies and 172 unique source nodes. The worst horizontal projection difference was 0.687 mm. At intervals of 5 m or less the links always remained in installed cells.

The router probes cover 18 chains, reverse travel, isolated decks, forbidden turns on legal chains, missing coverage, explicit access changes and road ID reuse. Humdinger Lane and 11th Avenue Southwest have private access. The two one-way approaches and the short Seattle driveway passage also reject routing and spawn selection. The game accepts unrelated roads reusing the approach IDs with different endpoints.

A separate height comparison at the 45 shared endpoints found three discontinuities over 2 cm. These included a 58.8 cm drop from 428227916 to 171121268 at node 1822049816, an 8 cm step at 1726882961 and a 3.5 cm step at 30233884. After the fixes, the largest difference was 0.122 mm. All 394 checks passed. The prior interchange suite also passed 257 checks.

## Portal behavior

I invoked the running game’s terrain guard at seven locations, first facing away from the tunnel and then facing forward at 8 m/s. The corrected game passed all fourteen cases in ordinary and prepared-only modes. On the first build, the unavailable I-5 tunnel stopped the neighboring Union exit at (405.249, 1104.059). The first correction still stopped the car 4 m into the ramp tunnel at (402.52, 1110.85). After extending the exemption to the mounted exit, both points remained open and the adjacent I-5 mainline still stopped forward travel. The untreated opposite-direction Mount Baker portal also stopped only forward travel.

The prior build pinned 588 bands and retained its original portal behavior. **Seattle requires a fresh pin.** The new cell map and terrain cuts change the base manifest. A prepared-only start using the old pin was unavailable. I checked that the new game rejected that pin with an empty allowed set. A new 590-band pin worked without network requests.

## Collision probes

I reused the previous wheel-station and obstacle rays, with 310 m radii for the two original interchanges and 235 m radii for 26 additional focuses. Sampling both sides of every lane at 1.5 m or finer checks pavement, overhead obstructions, tunnel roofs, abrupt grades and horizontal collisions at two body heights. Overlapping focuses count independently. I required zero flags at the original two sites, no new flags elsewhere, no lost roads and no substantial change in retained low-clearance or grade flags.

I returned the following regressions to implementation and reran the checks.

- The first junction changes cleared 344 old flags and created 31 grade flags on East Roanoke Street, including a 26% slope on 8071889. The first edge trial introduced 44 flags across six ways, including a building wall on 1441736231 and intersecting pavement on 159941962.
- The first terrain cut trial introduced 316 downtown, 824 island, 136 north and 234 south probe flags. Later iterations uncovered guardrail collisions on 1151369888 and 337742188, a grade over 25% near the Mount Baker eastern end, and conflicts on the upper streets at Convention Place. The final comparisons follow.

| Focus group | Baseline samples | Final samples | Baseline flags | Final flags | New flags |
| --- | ---: | ---: | ---: | ---: | ---: |
| Roanoke and Bellevue | 57,680 | 57,680 | 363 | 0 | 0 |
| Interstate and highway boundaries | 31,647 | 51,043 | 2 | 2 | 0 |
| Downtown and private Seattle driveway | 68,653 | 73,596 | 876 | 741 | 0 |
| Mount Baker and Mercer Island | 79,284 | 94,056 | 1,123 | 1,082 | 0 |
| North SR 99 | 68,276 | 73,312 | 388 | 288 | 0 |
| South SR 99 | 93,193 | 100,908 | 351 | 304 | 0 |
| Total | 398,733 | 450,595 | 3,103 | 2,417 | 0 |

All 363 original flags cleared. The expanded area retains 2,417 earlier flags. These include a pavement probe on 621396756 at (680.016, 15096.27) counted from both nearby edge focuses. The scan does not establish that every retained flag blocks a car. I did not manually drive every lane, inspect visual fidelity, test high-speed handling or verify physical enforcement of the private access signs.
