# M6.4 independent fuel review

```sh
XDG_DATA_HOME="$(mktemp -d)" timeout 125s .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/m64.gd" -- --menu --offline-cache
```

I launched the coupe at 22%, compact at 0% and rally at 11%. I checked wrong-deck and 6.1 m exclusions, forced a tiny remaining amount, held power through depletion, toggled unlimited while paused and drove at zero. The first fixture waited 40 frames and expected the rally below 0.15 m/s despite a few ticks of initial power. It was still coasting at 0.19 m/s with zero RPM. At 240 ticks all three were below 0.001 m/s. Unlimited at empty restored propulsion. The moving car could not fill. A long hold at rest capped fuel at tank capacity. A moving F press near the pump enabled cruise. Depletion cancelled cruise while the cars coasted at 5.22, 2.53 and 3.87 m/s respectively. A synthetic generated tile placed four pumps correctly in chart coordinates at 43.07 m elevation.

I drove short approaches offline with the rally car at 1%, braked, and held F for one second. My initial Montana and Elko targets were outside the six-metre radius, and fuel decreased by the idle rate as expected there. The final fixture aims closer to the actual islands.

The rerun after the propulsion-work correction passed. Each asphalt stop gained 7.5706 L. Stop coordinates in chart metres were (-4422.41, -76523.41), (461.14, -549.51) and (-755.87, -346.47). These are nearby approach segments with traffic off. I did not test every driveway, long-distance route, generated site or tow.
