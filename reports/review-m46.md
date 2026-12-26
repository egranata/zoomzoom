# M4.6 independent review

I tested the headless Linux game with Godot 4.5.1 and disposable user profiles. The Seattle catalog SHA-256 was `59cb55061778dd367d57464ee0d5d92e989498bac58b0e9f85d274fa7f767bb9`. The final checks below passed after the routing fixes.

## Reproduce

Run from the repository root after building the game. For the compatibility probe, set `OLD` to an absolute path to the M4.5 game directory with the native extension and imported assets available. My baseline used the project at `e3486f6` with the same local build dependencies. A disposable copy can be made as follows.

```bash
tmp=$(mktemp -d)
git archive e3486f6 game | tar -x -C "$tmp"
cp -a game/bin game/.godot "$tmp/game/"
OLD="$tmp/game"

probe() {
    local project="$1" test="$2"
    shift 2
    .deps/godot --path "$project" --headless --fixed-fps 60 \
        --script "$PWD/tests/review/m46_$test.gd" -- --menu "$@"
}

export XDG_DATA_HOME=$(mktemp -d)
probe game roofs
export XDG_DATA_HOME=$(mktemp -d)
probe game roofs --no-enhancements
export XDG_DATA_HOME=$(mktemp -d)
probe game corridor
export XDG_DATA_HOME=$(mktemp -d)
probe game detour

export XDG_DATA_HOME=$(mktemp -d)
touch "$XDG_DATA_HOME/review46"
probe "$OLD" portals --pin
probe game portals --prepared-only
probe game portals --ordinary
```

## Forecourt collision

I derived the seven flagged locations from the installed fuel footprints. I used three fuel sites tagged `building=yes` as negative controls. At each site the script recenters the district, checks roof and ground collision and casts 32 horizontal rays of 25 m at 1.25 m above ground. For the concave Ronan Exxon footprint, the vertical roof ray is 3 m south of its mean vertex to avoid a notch in the polygon.

With `probe "$OLD" roofs`, all seven fuel centers were dirt and 25–32 rays per site were blocked, producing 14 failures. The final implementation returned asphalt at all seven centers with only 2–8 blocked rays each. All three enclosed buildings still blocked 30–32 rays. I repeated the tests after the Hamilton apron revision and fascia change, including the disabled-enhancements mode. These probes check physical clearance and pavement at the stations. The separate [forecourt tests](forecourts.md) cover individual driving approaches.

## Seattle collision and routing

The previous Seattle network had a second connected component with 20,485 candidate ways. I identified the two shores, traced covered carriageways in the Seattle source XML and computed intersections with existing road segments. The initial motorway-only routes failed in both directions through SR 520 and on the Island Crest exit.

- The final corridor test mounted the Montlake, Medina, 84th Avenue, 92nd Avenue and Mercer Island segments, then returned to Montlake after eviction. All 20 selected ways were present. Each routed forward in isolation and refused reverse travel. Removing the reviewed cover flag prevented routing on all 20 tunnel records. No retired portal remained marked open.
- I sampled the centerline and both wheel paths at offsets of 0.77 m, at most 1.5 m apart along each source segment. I expected paved contact, no abrupt steps and more than 3 m of headroom inside the covers. The final 9,859 samples passed, including the revised Medina approaches and the eastbound crest at 92nd Avenue. The highest measured local grade across the sample was 14.39%. This remains steep. The 27 upper road intersections plus 10 repeat probes after reloading Montlake had collision above the tunnel roof.
- I flagged a code path that could ignore the 92nd Avenue adjustment because those roads lacked lift metadata. The final test checked the active Seattle road ID fix by comparing collision against the intended profile within 25 cm at that crest.
- The three motorway-only router tests returned 7,089 m eastbound, 7,183 m westbound and 249 m along the repaired island ramp.

## Off-axis GPS and older maps

Both of my menu-to-GPS trials initially failed with no connected driving route. Seward Park Avenue South lies farther east than the original western approach cutoff. Island Crest Way needs a detour via the East Channel Bridge and I-405. I confirmed directed connectivity in the loaded road data, returned the failing examples to the implementer and reran the tests after widening the search corridor.

| Start | Destination | Final preview | Snap |
| --- | --- | ---: | ---: |
| Seward Park Avenue South | Bellevue Way Northeast | 13.4 mi | 0 ft |
| Island Crest Way | East Marginal Way South | 16.6 mi | 0 ft |

Both previews used the northern crossing and entered guidance without a download. The test checks guidance startup and route geometry. It does not drive those two journeys to arrival.

The old game pinned all 588 Seattle bands totaling 29,798,403 bytes. The new game then restarted with that profile in prepared-only mode. The portal test invokes the running game's terrain guard 12 m before a portal with an 8 m/s approach and again facing away. The old snapshot stopped eastbound travel before the Montlake lid. The new bands opened that approach. An untreated I-90 portal stopped approaches under both snapshots. Driving away never triggered a stop. The pin and guard checks recorded zero provider requests.

## Remaining limits

The tests do not establish visual fidelity, full-speed ride quality, access from every possible station approach, or completeness of every disconnected component. The [ramp review](ramp-review.md) lists unresolved approaches. These checks do not close the entire M4 coverage gate.
