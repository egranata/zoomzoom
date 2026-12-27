# M7.8 independent controls and departure review

```sh
XDG_DATA_HOME="$(mktemp -d)" timeout 120s .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/m78.gd" -- --menu --offline-cache
XDG_DATA_HOME="$(mktemp -d)" timeout 35s .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/m1_keys.gd" -- --track --offline-cache
```

I sent key and mouse events through the viewport. Duplicate and malformed bindings were rejected, Escape cancelled capture, and remapping acceleration, hints, view, GPS and pause preserved arrows and Escape. I reloaded preferences, cancelled a reset, then applied a reset and verified the default WASD and cruise reminders. Holding the left input for six ticks produced 0.088 and 0.163 radians at 70% and 130% response respectively. I checked large instruments, reduced camera motion, damping, overhead drag suppression, recentering, steady reduced-motion indicators and flashing exterior lights. The M1 regression passed sustained acceleration, focus loss, reset, handbrake, cruise, reverse and signal cancellation.

I checked one-way and two-way segments in both the prepared selector and a synthetic generated district. Only the two-way direction changed when requested, with corresponding right-hand offsets. A real coordinate start on Cloverdale Drive in Missoula faced east on asphalt at (274.97, 366.54) chart metres. I updated my initial preview fixture after the place and conditions text moved to separate labels. The final run checked selected direction, installed coverage, time, preset and model refresh.

I reported two defects and reran both commands after corrections.

- Holding right-drag, opening GPS, releasing the button there and pressing Escape left the camera tracking unpressed mouse movement. Opening GPS now cancels the drag.
- The speed reader skipped unnamed roads with posted limits. Both named and unnamed versions of the same probe now show 40 mph forward and 43 mph from 70 km/h backward. The value clears off-road. Unknown and compound limits returned no reading.

Both final commands exited 0. I did not test physical keyboard layouts, visual HUD spacing on a display, or an external provider's live road download.
