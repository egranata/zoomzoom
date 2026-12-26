# Isolated Elko road checks

Run from the repository root after generating the local Elko extract and terrain. The fixture instantiates the road renderer directly in an empty physics world. It never drives the player car, loads the menu, or mounts the city scene.

```sh
XDG_DATA_HOME=$(mktemp -d) .deps/godot --headless --fixed-fps 60 --path game \
  --script "$PWD/tests/elko/roads.gd" -- "$PWD/.deps/geo/elko/elko.json" \
  --streamed --ramps --dem
```

By default the fixture builds a resident graph on flat ground. Use `--streamed` to mount and retire the same graph as one source chunk while physics blocks move with focus. Use `--dem` to sample the packaged height grid. The fixture reads that grid's digest for the terrain loader, so it does not independently verify source integrity.

Every run probes each starting point and inspects the chart origin for the Montana pedestrian bridge. The fixture checks tagged grade separations against a 4.5 m deck elevation difference and checks incident approach endpoints for steps larger than 8 cm. It expects eastbound and westbound signs for exits 292, 298, 301, 303, 310, 314 and 317. Sign positions and road grades are inferred from map and terrain data.

The default traversal follows both interstate routes. Add `--ramps` for all mapped motorway links, use `--ramps-only` for the links alone, or `--spawns-only` to omit traversal. Traversal probes both wheel tracks per lane at intervals of at most three metres. A 1.85 m wide box checks overhead and roadside obstructions in the compact car's path.

The fixture covers the road renderer and its own collision objects. Full-scene tests remain necessary for buildings, vegetation, terrain collision, network and cache failures, and transitions between independently mounted chunks.
