# Sweeney Creek Loop boundary review

I used one initial placement on OSM way 5794915 and physical W and S key events to cross the former x=-4250 coverage edge twice. I also tested a separate off-road crossing, both east and west terrain limits and recovery from missing scenery. Each run used a fresh user-data tree so previous downloads could not mask cache misses.

```sh
check_edge() {
  local scenario="$1"
  shift
  XDG_DATA_HOME="$(mktemp -d)" timeout 120 dist/Drive --headless --fixed-fps 60 \
    --script "$PWD/tests/review/m3_$scenario.gd" -- --missoula "$@"
}
check_edge sweeney --approach 1
check_edge sweeney --start south
check_edge boundary --start south
check_edge drive --approach 6 --offline-cache --blocked --blocked-return
```

## Reproduction and findings

- Before the fix, release `5340ec83ce91` crossed x=-4250.057 after 437 ticks, then jumped 25,420.84 m to the Brooks start. A normal crossing should have no discontinuity.
- With release `9d326b5249f5` the same westbound drive reached x=-4460.54 and reversed to x=-4199.87. No jump exceeded 0.235 m, no dirt ticks occurred and the map stayed open with the road name available. R had no effect after 52 ticks and recovered to the selected start after a full hold.
- Leaving mapped cells at x=-3250 still allowed uninterrupted off-road driving to x=-3124.62. B returned to x=-3253.93. Both DEM boundaries produced a nearby inward turn, at x=25542 and x=-28742. R from beyond coverage restored the original start.
- Without any offline cache, reaching the missing strip at z=12250.33 paused the car. An arrow retry stayed paused. B resumed at z=12239.89 on dirt because the previous pavement ends before the coverage edge. I reported this to the implementer and requested verification against the last good pavement.

## Final retest

Release `08a1d939dd92` passed all four commands. The missing-strip retry remained paused until B restored the car on asphalt at z=12105.91 and cleared the blocked state. Startup location, mapped-edge travel, free terrain, inward turnarounds, map and manual R checks all passed. In a completely empty offline cache the last roughly 135 m before this Lolo pause can still have terrain without pavement. The tests cover the reported crossing and selected boundaries. They do not establish uninterrupted coverage for every local road.
