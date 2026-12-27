# M7.7 independent regional spot checks

```sh
XDG_DATA_HOME="$(mktemp -d)" timeout 240s .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/m77.gd" -- --menu --offline-cache
bash tests/conditions7.sh missoula transition
bash tests/conditions7.sh missoula nigth
```

I found that the first shell wrapper treated an unrecognized condition as daylight. I requested explicit mode validation. The typo in the last command now exits 2 with usage guidance as expected. The transition command passed all 16 Brooks and Reserve movements with maximum offset 0.81 m and no unpaved ticks. One weather timeline runs across all movements, so later cars experience sustained wet conditions. The Elko highway harness controls the vehicle directly and advances the wetness model while the main camera and game loop are disabled. Interpret those results as physical driving checks.

To complement those fixtures I ran the assembled scene, including vehicle control, both cameras, traffic and the weather loop. Each test used 1250 physics frames, switching from afternoon to midnight and then back to afternoon with a transition into rain. I applied throttle and handbrake in short cycles and switched views every 50 frames. Both views had the expected headlight and rain states, the camera stayed finite, and the final weather reduced AI grip and pace. There were zero unavailable or unpaved samples after initial contact and no stream requests.

| Start | Car | Distance (m) | Peak AI |
| --- | --- | ---: | ---: |
| Brooks and Reserve | Compact | 9.83 | 19 |
| Eastbound I-80 | Rally | 16.78 | 16 |
| South Lake Union | Coupe | 22.09 | 19 |

These are short headless probes. I did not independently rerun the complete long-distance drive matrix or assess human visibility, camera comfort, sound or GPU frame rate.
