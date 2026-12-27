# M7.1 independent time review

```sh
XDG_DATA_HOME="$(mktemp -d)" timeout 125s .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/m71.gd" -- --menu --offline-cache
```

I sampled four latitudes from −75 to 80 degrees and checked that noon and midnight differed as expected. Each of the five rates advanced accurately over 600 ticks from 23.975 hours, including rollover. Invalid time steps and snapshots were rejected. A tiny negative hour (−1e−18) initially rounded up to 24.0, producing a value the snapshot reader would reject. I reported it and verified that it now wraps to zero.

I cancelled and applied launcher settings, drove at 600× from 23:00, paused, checked the sun energy at night and noon, saved a frozen 12.375 hour checkpoint, and changed preferences to 04:00 at 60×. The checkpoint restored fractional time. A separate legacy “clear” fixture correctly froze at 14:00 but initially displayed 60× in pause. After reporting this I reran the fixture and verified the control showed Frozen.

The final command passed. I did not assess rendered sky color, sunset appearance or human clock readability.
