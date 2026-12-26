# M3.10 independent review

I tested from the source tree with Godot 4.5.1. Each run used a new data directory. The UI fixture pushes keyboard and pointer events, drives the picker's text signals, and inspects route and map state.

```bash
XDG_DATA_HOME=$(mktemp -d) timeout 30 .deps/godot --headless --path game --script "$PWD/tests/review/m310_route.gd"
XDG_DATA_HOME=$(mktemp -d) timeout 100 .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/m310_ui.gd" -- --menu
XDG_DATA_HOME=$(mktemp -d) timeout 100 .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/m310_ui.gd" -- --menu edge
for mode in hills city; do
  XDG_DATA_HOME=$(mktemp -d) timeout 100 .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/m310_elko.gd" -- --menu "$mode"
done
```

## Failures returned to implementation and retested

1. Isolating the two Airway Boulevard arms in city.json admitted a 57.47 m U-turn from 342749196 to 173000604 through 44795538 despite restriction 4863849. The corrected solver rejects it and permits the same pairing with the restriction removed.
2. The solver accepted the wrong direction around Missoula roundabout way 912239018, whose junction tag implies one-way travel. Only forward travel passed after the fix.
3. After previewing the Space Needle, entering 91, −122 and submitting produced an error while leaving the old navigation button available. The revised picker dismisses the old preview. Editing a second destination while its route worker runs also left no stale preview when the worker finished.

## Final runs

After the Elko corridor expansion and GPS display changes I reran the router and both Seattle fixtures, then checked the Elko route in both directions. The Elko tests enter the destination by name and verify both snapped endpoints, initial direction, I-80 direction, interchange choice and successful navigation startup.

| Operation | Expected | Observed |
| --- | --- | --- |
| Router | Enforce partial one-way edges, only and prohibited turns, access exclusions and disconnected roads. Respect snap limits at 90 and 240 m and directed joins across a chart edge. | All 33 assertions passed, including the three real road arms above. |
| Destination selection | Pause on G, offer ambiguous Seattle results and reject invalid or distant coordinates. Preview before starting. | Passed. The Space Needle preview had 63 points. The first instruction was a left turn in 180 ft with 0.7 mi remaining. |
| Change and cancel | Escape during a replacement preview preserves the active route. A confirmed replacement updates the destination and ending navigation clears guidance, map and prefetch path. | Passed. The Great Wheel replacement had 102 points over 1.1 mi. |
| Missed turn and arrival | Detect a deviation, recalculate to the same destination, reduce distance along the route and clear at arrival. | I recovered the car near the Space Needle during Great Wheel navigation. One reroute produced a 111-point path. Feeding its locations into guidance reached “Arrived at destination” with zero remaining and both paths cleared. |
| Missing scenery | Offer preparation on 1st Ave NE between z = −12,457 and −12,557. Explain the offline miss and resume safely on close. | The panel reported “Outside cached coverage” with zero network attempts. Closing cleared requested tiles and resumed the session. |
| East Hills to Downtown Elko | Continue eastbound to the interchange before returning on surface streets. | 13.2 mi and 230 points. The route followed I-80 east for 6.84 km and returned via East Idaho Street. The initial direction matched the car and no raw tiles were requested. |
| Downtown Elko to East Hills | Take the nearer eastbound entrance. | 4.4 mi and 116 points via East Jennings Way and 3.67 km of eastbound I-80. Both trips showed guidance and a route on the map with no network attempts. |

These checks cover headless behavior. I did not assess rendered readability, live geocoding, downloaded route preparation, package exports or a full continuous drive to arrival. The reroute case simulates a missed turn through vehicle recovery and subsequent position updates.
