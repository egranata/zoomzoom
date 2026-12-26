# Downtown Elko independent review

Godot 4.5.1 source run, using a disposable cache. The test opens the downtown map pin, switches cameras while accelerating, recovers, visits East of Elko and Brooks, then repeats downtown via the list. It inspects mesh and collision data in the fully built tiles within 405 m of each spawn.

```sh
XDG_DATA_HOME=$(mktemp -d) .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/downtown.gd" -- --menu
```

Expected extra finite visual geometry confined to downtown, unchanged building collision counts, repeatable rebuilds and at least 60 m on asphalt. The test exited 0. In a disposable copy of eee5ceb I measured the same tiles before adding the new assertions.

| Start | Shell and collision vertices each | Detail vertices before → after | Labels before → after |
| --- | ---: | ---: | ---: |
| Downtown | 7,023 | 18,750 → 83,934 | 26 → 107 |
| East of Elko | 90 | 0 → 0 | 0 → 0 |
| Brooks | 7,326 | 9,453 → 9,453 | 40 → 40 |

Only downtown used material code 5. Both downtown runs returned the same counts and drove 75.68 m with zero off-pavement samples, matching baseline. Recovery and menu returns passed.

I reported a central post intersecting the door on even bay counts, with coplanar trim. The fix moves posts below the beam, offsets capitals and skips the doorway. A ray at handle height cleared the glass on 4, 6.4, 9.6, 12.8 and 32 m test fronts. Removing the doorway exclusion in a disposable copy reproduced the obstruction on every width except 9.6 m.

```sh
tmp=$(mktemp -d)
cp -a game "$tmp/"
sed -i '/if along.length()<1.: continue/d' "$tmp/game/missoula.gd"
XDG_DATA_HOME=$(mktemp -d) .deps/godot --headless --fixed-fps 60 --path "$tmp/game" --script "$PWD/tests/review/downtown.gd" -- --menu
```

This review did not measure GPU frame cost, compare storefronts against photographs, verify the exported build or inspect final shader pixels. The geometry counts do not demonstrate photorealism.
