# Independent split-menu review

I tested the production main scene using pointer events injected into its viewport. The fixture checks the visible controls, selected state, screen halves and actual car without calling the menu's selection or launch methods.

```sh
XDG_DATA_HOME=$(mktemp -d) .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/split_menu.gd" -- --menu
XDG_DATA_HOME=$(mktemp -d) dist/Drive --headless --fixed-fps 60 --script "$PWD/tests/review/split_menu.gd" -- --menu
git diff --check
```

I first ran the pointer test against the previous export at `00de922`. It detected 12 extra launch buttons on the left, consisting of Missoula markers and labels. The revised source and rebuilt export both returned zero errors. The whitespace check passed.

| Exercise | Expected | Observed |
| --- | --- | --- |
| Launch and return to menu | Five scenery actions only, all in the left half. No running world. | Passed at startup and after two pause and return cycles. |
| 72 rapid scenery clicks, including thumbnails and repeated Seattle clicks | Keep the current area highlighted, replace unavailable starts, retain all five scenery choices and stay in the menu. | Correct visible controls after every click, covering all 19 start names. |
| Resize repeatedly between 1280×720, 820×1024, 1600×450 and 640×360 | Buttons stay inside their halves and viewport without overlap. | All four sizes passed twice. |
| Empty right panel click, drag from a start to scenery and back in the opposite direction, right-click a start | No selection change or launch. | Passed on source and export. |
| Click near the right edge of a start, then click Elko and repeat the start click before the next frame | Exactly one selection, one vehicle and the original destination. | Seattle Downtown emitted 202 at (−84.56, 1374.09). Test circuit emitted −1 at (2.50, 0.00). |

## Unavailable scenery

I omitted the Seattle catalog digest from a disposable project copy. Only Seattle should be disabled. Clicking it after each of the four other areas should preserve the selected area and all its starts. The fixture reported zero failures.

```sh
python3 - <<'PY'
from pathlib import Path
import os, tempfile, shutil, subprocess
with tempfile.TemporaryDirectory() as tmp:
    game = Path(tmp)/"game"
    shutil.copytree("game", game, ignore=lambda d,n: ["catalog.sha256"] if Path(d).name=="seattle" else [])
    subprocess.run([".deps/godot", "--headless", "--fixed-fps", "60", "--path", game,
                    "--script", Path("tests/review/split_menu.gd").resolve(), "--", "--menu", "--without-seattle"],
                   env=dict(os.environ, XDG_DATA_HOME=tmp), check=True, timeout=90)
PY
```

My checks covered headless UI events and two live spawns. Physical mouse delivery, visual legibility, keyboard-only navigation and driving all 19 starts were outside this independent fixture.

## Desktop fixture follow-up

I checked `git diff -- tests/desktop_input.py` and parsed its event coordinates with Python's `ast` module. The three-second startup delay affects only the test driver. I used a disposable variant of the pointer fixture with `dist/Drive --headless --fixed-fps 60 --script "$tmp/desktop.gd" -- --menu` at 1280×720. The actual Track rectangle began at (56, 564) and measured 528×96. Clicking (455, 612) showed only the Circuit start. Its rectangle began at (696, 132) and measured 528×80. Clicking (960, 172) launched the track once with ID −1 and a live car. This confirms the fixture geometry. Window startup time remains host dependent.

## Implementation checks

After `tools/export.sh`, the implementer ran `tests/review/selector.gd` with the headless export at 1280×720, 800×600 and 1920×1080. All 19 starting point selections passed at each size. The exported `tests/m3_highway_menu.gd` offline retry and `tests/review/downtown.gd` switching regressions also passed.

The first two desktop runs failed to create the recording when clicking 1.5 seconds after window creation. With a three-second startup wait, `PYTHONPATH=.deps/usr/lib/python3.15/site-packages python3 tests/desktop_input.py` passed on the exported game. It recorded 408 rows, reached 12.13 mph and switched to overhead view. This fixed wait may need adjustment on slower machines.
