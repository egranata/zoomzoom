# Independent F1 review

## Operations

I sent physical key and mouse events through the Godot viewport. Tests use the visible labels, instrument controls and measured text widths to determine what a driver sees. They do not rely on the implementation's preference variable.

```bash
export XDG_DATA_HOME="$(mktemp -d)"
test_file="$PWD/tests/review/f1.gd"
timeout 90 .deps/godot --headless --fixed-fps 60 --path game \
  --script "$test_file" -- --menu
timeout 90 dist/Drive --headless --fixed-fps 60 \
  --script "$test_file" -- --menu
```

Both runs exited successfully with `F1 failures 0`. The sequence covered the circuit, Hunter Bay preview, Brooks and Reserve, and the circuit again.

| Expected behavior | Observed in both runs |
| --- | --- |
| F1 hides reminders once, ignores keyboard repeats, and toggles back | Five repeat events in each direction and key release had no effect. Two same-frame presses canceled each other. |
| Drive remains usable | Speed increased on the track while hidden. Speed, units, status, cluster and the city road label remained visible. |
| Map and preview operate independently | M opened the map in hidden preview mode. F1 preserved the map and preview. W drove away. The map avoided the road panel in both layouts. |
| Data notices return on pause | Escape and loss of application focus restored the city credits. Toggling twice while paused kept credits and pause instructions visible. An arrow resumed driving with the hidden setting. |
| The setting persists across drives | Hidden reminders stayed hidden on leaving the track and loading both city starts. Re-enabling on Brooks carried through to the next track drive. F1 did not alter the Missoula selector or its attribution. |

## Layout and sign-off

At 1280 × 720 the driving reminder measured 878 of 915 available pixels. The data notices used 571 of 914 pixels. The Hunter Bay introduction and M map reminder used 262 and 54 pixels respectively in the 387-pixel side label. All measured rectangles fit the viewport.

Signed off for evaluation with `dist/Drive.pck` SHA-256 `b3e67dcf4c7c4617d5213909ec4efdac39bb8ff8cc35ed5c6763e6245775c1f3`. The checks used headless rendering. Physical function-key mappings, GPU output and other display sizes were outside the test.

## Desktop follow-up

Targeted X11 F1 presses on the packaged game produced [hidden](scenery/hints-off.png) and [visible](scenery/hints-on.png) driving overlays. The selector returned after the pause sequence and the process exited successfully.
