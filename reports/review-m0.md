# Independent review of M0

Reviewer-authored operations in tests/review require Python 3 and Pillow, plus the build prerequisites. Each script constructs a new disposable directory. Run from the project root.

- `python3 tests/review/m0_native.py` passed. A fresh Release build installed into a path containing spaces, then the install was relocated and build path removed from reach. The smoke binary ran twice without a display, producing 1280×720 images. Both showed orange body pixels and two distinct green tile shades, with resting height 0.5 m and zero vertical velocity logged at tick 180. Invalid output directory and malformed frame count exited with errors as expected. The initial run during implementation had failed at configure because platform.cpp had yet to land.
- `python3 tests/review/m0_geo.py` passed after correction. Missing, incomplete, cross-region, invalid numeric and westbound-only synthetic data were rejected. Single and paired valid fixtures produced expected heights. An explicit feet unit initially yielded a false metric reading. The implementer corrected this and the independent rerun passed.
- The Vulkan loader enumerated only llvmpipe. The native test reported OpenGL 4.6 Mesa 26.3.2 llvmpipe. `xdpyinfo` could not open :0 and /dev/dri was absent. No hardware performance conclusion is possible.

This review verifies a C++ SDL/OpenGL fallback and synthetic geographic CLI behavior. It does not establish Godot/Jolt integration, a hardware desktop run, or any actual region's road geometry and elevation from upstream data. Those original M0 checks remain unverified.

## Replacement Godot and real-data review

This section supersedes the fallback results above. `python3 tests/review/m0_geodata.py` calls osmium getid on each original statewide PBF without using the implementation's XML index. All way tags and node coordinates matched, and both raw USGS elevation records matched. Missoula node 7579296340 joined four approaches at 964.2542 m. Elko node 728623421 was on I‑80 at 1562.6567 m. I corrected the review script's initial assumption of exactly two ways to require both street names on any number of ways. `python3 tests/review/m0_geo.py` passed again. Offline probe and coverage runs matched both committed JSON files in docs/geo byte-for-byte.

`XDG_DATA_HOME=$(mktemp -d) .deps/godot --headless --path game --fixed-fps 60 -- --smoke` passed after 180 ticks, body at 0.48859 m. The restricted review environment initially caused Godot to abort opening its log when the default XDG data path was read-only. Set XDG_DATA_HOME to a writable location in similar environments.

`python3 tests/review/m0_godot.py` passed. A temporary relocated Linux Godot export ran outside the project from a path containing spaces, both on fresh and existing cache. Both runs reported Jolt Physics + DriveCore and settled at 0.48859 m after 180 ticks. After removing the native library from the disposable copy, the export rejected the smoke test as expected. Hardware rendering is reported separately by the desktop session.

Reviewed reports/desktop.txt from the main agent running the independent --desktop operation. The Radeon 890M rendered at 57.65 and 60.74 fps using Vulkan Forward+ at 853×481. Both captures had 404 downscaled colors. reports/godot.png visibly shows an orange cube on a checkered lit plane. X11 input method warnings appeared, so verify actual keyboard behavior at M1.
