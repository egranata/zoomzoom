# M6.1 independent review

Ran from repository root with Godot 4.5.1 and fresh profiles.

```sh
for test in m61 m1_drive; do
  XDG_DATA_HOME="$(mktemp -d)" timeout 35s .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/$test.gd" || exit 1
done
```

I ran 18 parallel physical launches. I expected the three cars to reach 60 mph within 10% of the driving targets, with longer stops on wet roads and a further increase with ABS off. I also tested a 7% grade, a drop from 2.8 m, and loose-ground launches. The first torque curves gave 10.82 s compact and 6.23 s rally, both out of bounds. I reported the issue and reran after retuning. Both scripts passed.

| Model | Dry 0–60 s | Stop dry / wet / wet unassisted, m | Dirt speed after 3 s, m/s |
| --- | ---: | ---: | ---: |
| Compact | 8.50 | 39.26 / 49.37 / 62.88 | 7.58 |
| Rally | 5.47 | 39.28 / 45.73 / 58.34 | 14.34 |
| Coupe | 4.10 | 33.45 / 54.57 / 69.63 | 7.71 |

The coupe reached 11.52 m/s on wet pavement after three seconds with traction control and 8.42 without. All three stayed upright through landing and hill starts. The M1 compact regression measured 124.54 mph and 34.01 mpg with zero failures. Jolt intermittently warned about job capacity during concurrent runs. These are simulation results only. I did not independently check rally or coupe top speed or economy, wet cornering feel, or human blind identification.
