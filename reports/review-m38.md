# M3.8 independent review

I exercised the Linux game under Godot 4.5.1 headless in fresh user directories. I aimed at ambiguous data, malformed saved records, editing during an asynchronous search, switching inputs, offline replay and compatibility with existing launches. The simulated clicks use the viewport pointer path. Text editing and some list selections are scripted through the controls.

## Run

Run from a bootstrapped source checkout. The ambiguous case starts and cancels a Photon search. Its saved-record corruption requires a disposable test marker. Live mode submits a public Boise address and replay uses the same temporary user data after restarting the engine. Require exit zero, `M38 failures 0` and no Godot errors.

```bash
set -eu
probe_places() {
  timeout 120 .deps/godot --headless --fixed-fps 60 --path game \
    --script "$PWD/tests/review/m38_menu.gd" -- --menu "$@"
}
for mode in controls ambiguous regional; do
  export XDG_DATA_HOME=$(mktemp -d)
  touch "$XDG_DATA_HOME/review-m38-fixture"
  probe_places "$mode"
done
export XDG_DATA_HOME=$(mktemp -d)
probe_places live
probe_places --offline-cache replay
```

## Results

| Operation | Expected | Observed after fixes |
| --- | --- | --- |
| Empty input, nonfinite latitude, out-of-range pairs, extra characters | Stay on launcher | Passed all cases. The valid boundary pair 84, −179.99999 was saved and removed after rebuilding the menu. |
| Settings, offline maps and test track | Reject 127 MiB memory. Retain 256 MiB, zero transfer and high quality. Allow switching offline areas, leaving and starting the track | Passed. The old scenery selectors were absent from the start page. |
| Local search and suggested starts | Space Needle emits Seattle start 205, remembers it and keeps all 21 geographic IDs | Passed. Selection emitted 200–206, 100–103, 12–15, 10, 11, 7, 0, 9 and 5. |
| Ambiguous exact name and damaged preference | Require disambiguation and reject corrupt launch IDs | Eight distinct Town Pump matches, no launch. An invalid start was discarded. Editing an in-flight search cancelled it and ignored its stale response. |
| Direct and cached Boise search | Offer user confirmation, then select a live start in Boise. Do not create an HTTP request offline | Both searches returned four results. The first selected location routed to the runtime generator. Offline mode disabled online lookup. |
| Arbitrary coordinates | Spawn on mapped roads within 80 m in Seattle, Elko and Missoula and drive at least 4 m. Do not attempt network for Boise outside cached coverage | All three settled on asphalt and moved. Cold Boise held at spawn with zero requests. |

## Reproduced defects

Before correction, typing Town Pump emitted start 0 immediately despite multiple distinct local matches. A saved place with valid coordinates and a string start field raised a String/int script error inside start_place. After deduplication of exact matches and checking suggestion IDs against their coordinates, the same tests passed. Control and regional tests were rerun.

This review checks the start IDs of all suggested drives, with movement tested at three arbitrary coordinates. It does not establish every address's positional accuracy, road conditions at every suggested spawn, provider availability, GPU rendering, controller navigation or transitions during travel.
