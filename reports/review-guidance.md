# GPS guidance independent review

I reviewed the green navigation sign with Godot 4.5.1 on Linux. I ran the GPS controller in the game, exercised the highway parser with synthetic OSRM replies, and rendered the production control using Forward+.

## Reproduce

Use the imported game project from the repository root.

```bash
set -e
for test in review/guidance_flow review/long_parser navigation; do
    XDG_DATA_HOME=$(mktemp -d) timeout 100 .deps/godot --headless --path game \
        --fixed-fps 60 --script "$PWD/tests/$test.gd" -- --menu --elko
done
```

The visual test needs a real renderer. I used temporary Weston compositors. With a running Wayland compositor, use the following commands and inspect the six PNGs saved in the output directory.

```bash
set -e
export GUIDANCE_OUTPUT=$(mktemp -d)
for size in 800x600 1280x720 1920x1080; do
    XDG_DATA_HOME=$(mktemp -d) .deps/godot --path game --display-driver wayland \
        --audio-driver Dummy --disable-vsync --single-window --resolution "$size" \
        --fixed-fps 60 --script "$PWD/tests/review/guidance_views.gd"
done
```

Godot letterboxes the 800×600 window to an 800×450 game canvas. The test reports the captured dimensions. For standalone reproduction on a headless host, start Weston with `weston -B headless --renderer=gl --width=2560 --height=1440 --socket=review-only --idle-time=0 --no-config` in a private runtime directory and set `WAYLAND_DISPLAY=review-only` for the client. My initial compositor without the GL renderer could not create a Vulkan swap chain. I discarded those runs and used separate windows at each resolution.

## Outcomes

- At 1280×720 the first version displayed “Outside GPS coverage · Change destin…” and some arrowheads were very close to the top trim. After feedback, the coverage warning uses two complete lines. I checked all four status messages for text fit and stale distance labels. Each final size passed. The straight, diagonal, left, right and U-turn arrows remain distinguishable. The roundabout symbol differs from the recalculation indicator.
- The visual matrix covers 12 maneuvers and four statuses. The longest road title uses an ellipsis. The full bounded instruction stays available in the text transcript and accessibility name. A 1,000-mile maneuver still showed the unit. Secondary text is small at 800×600.
- The 52 flow checks passed. They cover explicit and inferred maneuvers, street names containing conflicting directions, a line break, mixed separators, 70-character provider title bounds, a missing name, and the 300 m to 301 m unit transition. The sign remained clear of the location, map and banner controls. Missing coverage at the map edge, an injected reroute failure, returning to the route, opening and closing GPS, cancellation, zero-distance arrival and returning to the main menu left the expected sign state.
- The existing route parser passed all 36 checks. The installed Elko destination preview started a 13.2-mile route and displayed the right turn onto East Idaho Street at 4.5 miles. Cancellation cleared navigation.

I used synthetic provider inputs and local routing. I did not test a live provider, screen readers or other operating systems. The visual matrix isolates the sign on a neutral background.

## Driving checks

I ran the following from the repository root with Godot 4.5.1. Each local run used a disposable data directory. The long GPS test uses its own loopback server.

```bash
run_guidance() {
    export XDG_DATA_HOME=$(mktemp -d)
    touch "$XDG_DATA_HOME/long-review"
    local test=$1
    shift
    .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/$test.gd" -- --menu "$@"
}
run_guidance review/m310_ui
run_guidance review/long_gps
run_guidance navigation --missoula
run_guidance navigation --elko
bash tools/export.sh
XDG_DATA_HOME=$(mktemp -d) dist/Drive --headless --fixed-fps 60 --script "$PWD/tests/navigation.gd" -- --menu
```

The menu test recalculated and arrived with zero errors. The long route displayed a merge right in 6.6 mi. The regional tests returned a left onto South Higgins Avenue, a right onto East Idaho Street and a turnaround in Seattle. All passed. The Missoula screenshot in [the GPS guide](M310.md) shows a real planned route to Beartracks Bridge.

The extra cross-boundary test could not start with an empty cache. Repeating `tests/navigation.gd` with `--menu --cross --offline-cache` and then adding `--return` on a disposable copy of the previously prepared handoff fixture succeeded. Both directions reached the destination. This test does not verify a live provider.
