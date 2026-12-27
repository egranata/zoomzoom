# M7.2 independent lighting review

```sh
XDG_DATA_HOME="$(mktemp -d)" timeout 110s .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/m72.gd" -- --menu --offline-cache
```

I started at midnight in Montana, checked automatic headlights at night and noon, held L across multiple frames and confirmed that it advanced by one mode per press. I forced On in daylight, Off at night and checked that braking still brightened the tail lamps. Both spotlights pointed ahead and down and remained attached to the vehicle.

Of 30 loaded streetlight heads, five lit locally at night. I simulated an 8192 m chart rebase without changing the chart location of the car. The first implementation left all five lights at their old physics positions until the next scheduled refresh. I reported this and tested the updated placement against the actual pole coordinates.

The rerun with the map origin included in the refresh condition passed. All five lights matched their poles immediately after the simulated shift. Off persisted through a track launch, the track created no streetlight pool, and restoring the mapped checkpoint after cycling to Auto restored Off. I did not check shader output, beam brightness on wet pavement, or visual legibility.
