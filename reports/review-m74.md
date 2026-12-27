# M7.4 independent wet-road review

```sh
for test in m74 m73; do
  XDG_DATA_HOME="$(mktemp -d)" timeout 125s .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/$test.gd" -- --menu --offline-cache || exit 1
done
```

I launched 18 cars on parallel slabs at 60 mph and applied the service brake after one physics frame. My initial attempt applied the brake before the velocity change reached the controller, selecting reverse. I corrected the fixture to wait that frame. The distances below include the first coasting frame. I expected a strictly increasing stop distance for each surface and car.

| Model | Asphalt dry / half / wet (m) | Dirt dry / half / wet (m) |
| --- | --- | --- |
| Compact | 39.54 / 42.33 / 49.54 | 60.72 / 71.93 / 88.28 |
| Rally | 39.40 / 41.02 / 45.92 | 50.17 / 59.44 / 72.98 |
| Coupe | 33.33 / 41.27 / 54.74 | 68.78 / 81.51 / 100.10 |

I checked a transition from clear to saturation and then overcast. The rain had stopped while the film remained at 0.515 after 62 seconds. A restored snapshot continued drying at the same rate. An older snapshot without wetness used the rain fraction. The M7.3 transition and checkpoint regression passed.

I checked forward, reverse, threshold speed, airborne suppression, seven nearby AI, a chart shift and removal of all AI. The emitter pool stayed within ten plumes and shifted correctly. On the rainy track I found that the spray particles could still process while paused. I reported the inherited process mode.

After the fix, the paused emitter could no longer process. The real track surface went from smooth and spraying to rough and dry. The final rerun passed. I did not test GPU rendering, puddle appearance, tire sound or subjective wet cornering.
