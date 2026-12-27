# M6.5 independent damage and recovery review

```sh
for test in m65 m5_contact; do
  XDG_DATA_HOME="$(mktemp -d)" timeout 90s .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/$test.gd" -- --menu --offline-cache || exit 1
done
```

I ran two identical 22 m/s wall impacts. Both coupes stopped at z = −17.317 m. Only damage-on disabled the car. Dropping a coupe from 4 m produced 51% damage. On dirt a 6 m/s start produced no wear, a 23 m/s start produced 5.8% wear and disabling damage prevented it.

I found two defects and reran after both fixes.

- A 30 cm high obstruction between the wheel probes passed the recovery clearance test even though it intersected the coupe chassis. The revised sweep rejected it while accepting empty pavement and rejecting an AI at the target.
- Applying disabling damage before a vehicle's own contact callback left its recovery point at zero and reused 28 seconds of prior queue time. It immediately qualified for retirement offscreen. The revised test passed for that order and for a physical 42 m/s collision that disabled both cars. The AI stayed visible after 12 seconds and qualified for retirement when behind the camera. I checked the retirement flag in the recovery logic, not every world streaming or density change. An early fixture leaked the model because it omitted vehicle setup. The final version uses normal setup and ran cleanly.

With the track station blocked by a collision box, tow restored mobility in place with one gallon. Moving H and T at 9 m/s had no effect. Once stationary, H repaired in place. Removing the blocker and towing put the car by the pump at x = 5.2 m.

The previous Elko handoff regression expected an AI to rejoin after a 34.48 m/s velocity change. With the new default it was disabled and did not resume. I set damage off explicitly in that fixture and added zero-damage assertions for both cars. The same contact then produced the same velocity change and successful recovery. Both commands passed. I did not independently exercise cross-region long-distance towing or human assessment of the impacts.
