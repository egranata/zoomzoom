# M7.0 independent profile review

```sh
XDG_DATA_HOME="$(mktemp -d)" timeout 120s .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/m70.gd" -- --menu --offline-cache --profile-stream
```

I checked nearest ranks on a permutation of 0–100 without input mutation, invalid and empty sets, zero duration, and repeated samples at 50 ms with one 50.001 ms outlier. All matched expected results. My initial probe used an unsupported array maximum method. I corrected the probe before measuring.

I chose Fourth Avenue, Seattle, with a rally sedan, Busy traffic and pedestrians. I interrupted the building queue by pausing, simulated memory pressure and forced two opposing 70 m focus changes. I accelerated for 85 frames, held the parking brake and switched cameras twice. The backlog held through pause, memory trim limited pending centers to 750 m, and coverage stayed available without network requests. No orphaned partial builds remained.

The 480-frame Busy sample peaked at 29 AI and 18 walkers with 60 pending tiles draining to zero and 69 resident. Median, p95, p99 and worst were 3.90, 12.44, 16.15 and 70.45 ms. The sole >50 ms hitch occurred at tick 1 with all 60 tiles still pending. An earlier run also had one hitch at 54.56 ms. Repeating the command with `--quiet-streets` appended disabled traffic and walkers, produced the same queue and resident counts and measured 2.24, 6.84, 9.16 and 29.02 ms. This suggests startup of road users deserves investigation. The difference does not isolate a single subsystem.

These are wall intervals in an unpaced headless process. They do not verify rendering, VRAM, the GPU frame budget, a hard two-millisecond bound on every chunk or one-hour stability.
