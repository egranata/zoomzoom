# M6.6 independent checkpoint and blind-test review

```sh
XDG_DATA_HOME="$(mktemp -d)" timeout 120s .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/m66.gd" -- --menu --offline-cache
bash tests/review/saved_checks.sh
```

I launched six blind trials. Each three-drive cycle used all three physics models once with the compact visual. Before revealing I checked the visible label and button text for identity leaks. Paused Reveal matched the active model each time. Temporary assist changes left no saved preference. The 52-frame launches measured 2.83, 4.31 and 5.82 m/s for compact, rally and coupe. This validates trial mechanics only. Human identification remains open.

I saved a disabled, empty coupe with ABS off, overhead camera, map open, hints hidden, a different traffic seed and 4756.25 m on the odometer. A box placed at the saved pose prevented resume. Removing the fixture and retrying from Saved trips restored the stationary car, fuel, damage, assists, mileage, seed and display choices without GPS guidance. Repair alone left the tank empty. Switching to unlimited then restored propulsion.

I tested malformed values in memory and wrote malformed snapshots through the normal publisher in a disposable profile to check validation after successful storage. A boolean environment caused a script error. A string free-drive flag and degenerate start orientation passed the first reader. I reported these and reran. The corrected reader rejected the malformed snapshots on preview and reopen, including negative fuel and an out-of-bounds cursor. Checks for NaN, infinity, overfill, negative mileage, invalid switches and inconsistent wear passed without script errors.

Both commands exited 0 after fixes. The Seattle GPS regression exercised two shared routes, insufficient budget, a fresh process resume, corrupted bands, rollback and removal. I did not run its optional long-distance generated-cache scenarios. The eight-combination matrix was run separately by the implementer. These headless checks exclude exported visual quality and human drive assessment.
