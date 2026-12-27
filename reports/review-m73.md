# M7.3 independent weather review

```sh
XDG_DATA_HOME="$(mktemp -d)" timeout 125s .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/m73.gd" -- --menu --offline-cache
```

I flagged three issues during code inspection. Starting the weather timer at 16 s would shorten the first interval, very large finite steps could prevent the transition loop from progressing, and shifts of the physics origin would change the rain phase. I tested the revised code on either side of the first 90-second boundary, with nonfinite and huge steps, and with a synthetic shift of −8192 m east and 16384 m south.

Five seeds including zero and 999999 produced five distinct sequences over 14 changes each. I interrupted one transition, saved halfway through the next and compared a single 622 s step with 2488 quarter-second steps after restoration. Targets, sequence position, rain fraction and wind phase agreed. Fixed clear stayed clear for a simulated hour. Malformed fields were rejected.

I applied changing rain from the launcher with a frozen clock. On the mapped drive I checked the shader phase offset during a synthetic rebase, paused, changed to fixed clear and verified that pause froze weather. Restoring a checkpoint halfway through the fade continued the transition, reduced fog and hid the rain geometry. The final command passed. These headless probes verify phase inputs and scene state. I did not evaluate the rendered drops, wind sound or road legibility.
