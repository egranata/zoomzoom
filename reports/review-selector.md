# Independent review of the split selector

I used Godot 4.5.1 on the source project with a disposable data directory.

```sh
export XDG_DATA_HOME=$(mktemp -d)
for size in '1280 720' '800 600' '2560 1080'; do
  .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/selector.gd" -- $size
done
.deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/elko_starts.gd" -- --menu
```

The new test sends mouse events through the viewport. It expects scenery controls on the left and only the active scenery's rows on the right after six rapid switches, including repeat selection. A right click, cancelled drag and outside click must leave the menu open. A double click followed by another scenery click must emit only the intended spawn ID once. I exercised all 15 starts using rows, map pins and dots. All 45 cases passed at each of the three viewport sizes. Headless `--resolution` alone left the viewport at 1280×720, so the test sets the window size directly with content scaling disabled.

The mixed drive regression expected each of the four Elko starts, South of Lolo and Brooks to load in the correct region, travel at least 15 m on pavement, recover and return to the menu. All six passed with zero off-pavement ticks.

This review did not evaluate rendered text legibility, native desktop input, packaged builds or unavailable catalogs.
