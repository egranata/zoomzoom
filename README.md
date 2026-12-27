# ZoomZoom

ZoomZoom is an **AI-generated, single-player 3D driving game for Linux**. Choose a starting point on a real road and explore at your own pace. Follow the speed limit through Missoula, turn onto a side road in the Bitterroot Valley, or take I‑80 through the hills east of Elko. There are no races, scores or police chases.

![An eastbound drive through the Nevada hills](reports/scenery/i80.png)

## Play

The current build targets **Linux x86-64** with a Vulkan-capable graphics driver. It was tested on Fedora. You need Git, curl, unzip, CMake 3.22 or newer, Ninja, a C++20 compiler, and Python 3. On Fedora, install the build tools with `sudo dnf install git curl unzip cmake ninja-build gcc-c++ python3`.

```sh
git clone https://github.com/egranata/zoomzoom.git
cd zoomzoom
./drive.sh
```

The first run downloads Godot 4.5.1, its export templates (about 1.36 GB), and the pinned C++ bindings into `.deps/`. It builds the native extension and launches the game. Allow several minutes and several GB of free space. The repository includes the prepared scenery, so subsequent drives work offline.

To rebuild after pulling changes, run `tools/bootstrap.sh`, then `tools/export.sh` and `./drive.sh`. The launcher reuses an existing export. Keep the files in `dist/` together.

## Choose a car

Open **Garage** to compare the compact, rally sedan and sports coupe. Set ABS, traction control, damage, gas and the three sound levels, then click **Choose** or **Selected** to apply. **Blind test on track** gives the cars a common appearance and shuffles the order. Press Esc and choose **Reveal car** after making your guess. The test uses unlimited gas and disables damage. It leaves your saved preferences unchanged.

![Garage and driving options](reports/scenery/m6-garage.png)

## Choose a drive

Choose **Address or place** or **Coordinates**. Type a location and select **Drive there**. Search checks local names, recent places and previous results. Enable online lookup for other addresses. Choose among matching results before driving. The game selects nearby pavement and prefers installed coverage.

The launcher and GPS can [find streets offline](reports/street-starts.md). Try **5th Ave, Seattle**, **Brooks St, Missoula** or **East Idaho St, Elko**. A street search picks one spot along the road in the named region, which can include nearby towns. For a specific block, use coordinates or look up a full address.

Use **Your places** to browse suggestions, recent locations and saved places. Select once to preview, double-click to drive, or use **Save** to bookmark a location. **Settings** controls the offline cache, transfer allowance, detail and online preference.

![Location search and suggested drives](reports/scenery/start-menu.png)

| Scenery | Try this drive |
| --- | --- |
| Missoula | Start at Brooks & Reserve, visit the [North Higgins Xs](reports/scenery/crossings.png), or look inside [Hunter Bay Coffee](reports/scenery/coffee.png). |
| [US 93](reports/M3-drive.md) | Head south from Lolo toward Hamilton or take the US 93 exit at Wye toward Polson. |
| [Elko, NV](reports/M3-elko.md) | Follow I‑80 east to [Elburz at exit 317](reports/M34.md), cross under the freeway to head west, or start downtown on East Idaho Street. |
| [Seattle](reports/M35.md) | Start at the [Space Needle or Great Wheel](reports/seattle-views.md), take [Mercer Street to I-5](reports/mercer.md), cross Denny Way from South Lake Union, explore Fairview Avenue and downtown, or drive west on the Lake Washington floating bridge to the tunnel limit. |
| Test track | Practice handling, braking and reversing on a closed course. |

For a drive outside the prepared maps, try coordinates **43.615, −116.2023** in Boise. Enable online downloads and select **Drive there**. The first tile can take several seconds. The providers receive the approximate area. **F2** cycles automatic, low and high detail. Repeat with the same coordinates and aerial setting and downloads off to drive from the cache.

[Generated scenery](reports/generated-scenery.md) includes regional trees and scrub, waterways, parking and fuel stations where map data permits. Parking bays and pump positions are estimates. Drive onto the pavement using mapped service lanes. For gas stops, open Garage, turn off Unlimited gas and choose a starting tank percentage. Stop by an F marker on the map and hold F to fill. The test track starts at a filling point. With downloads enabled, the game can upgrade older tiles from cached vectors without fetching them again. Saved trips retain their pinned data.

When driving out of installed coverage, nearby scenery loads automatically with the same download setting. If the next stretch is unavailable, the game pauses. Use an arrow to retry, B to return to the last safe position when available, or Esc for the menu.

New areas require Python 3.9 or later and Pillow installed for the system Python. On Fedora use `sudo dnf install python3-pillow`. Keep `source.py` beside the exported executable. Prepared drives work without this optional reader. See [runtime scenery](reports/M37.md) for coverage, costs, screenshots and known gaps.

The [SR 520 crossing](reports/regional-links.md) connects Seattle to the Eastside. GPS can take this route even for some trips south of the bridge. Several other tunnels remain closed. Refresh older pinned Seattle maps to get the new crossing.

For a pinned drive, open **Offline maps**, select a region, choose a route or area and check the storage and transfer estimates. Select **Prepare and pin**. After restarting, open **Offline maps** in the same region and choose **Drive offline**. It uses the pinned start even if you preview another trip. Missoula and US 93 share a pin. See [offline trips and measured coverage](reports/M36.md) for limits and rollback.

Open **Offline maps → Storage** to see current packs, rollback copies and saved trips together. **Verify files** checks their contents offline. **Clear unused scenery** removes unprotected cache files after confirmation. Unpinned drives may need new downloads. See the [storage guide](reports/pack-manager.md) for shared files and recovery.

Garage and the pause panel both offer **Damage** and **Unlimited gas**. With damage enabled, severe impacts can disable either car. Slow down on dirt to avoid wear. Hold Space to stop before requesting help.

If the car rolls over or stays on its side, it automatically returns upright near its last stable position. The trip meter is preserved. Hold **R** to restart from the original starting point instead.

On mapped drives, the gold line traces your recent route. The trip meter counts forward and reverse travel even with the map closed. Returning with **B** starts a new line and keeps your mileage. Holding **R** or choosing a new drive clears both.

The game builds nearby scenery as you drive. Roads and terrain use real geographic data. Buildings, vegetation and road details include estimates. Outside mapped areas, you can keep exploring the surrounding terrain or return with **B**. This is a simulation, unsuitable for navigation.

## Share the road

Open **Settings** before starting or press **Esc** while driving to choose **Off**, **Light**, **Normal** or **Busy** traffic. The choice is saved for future drives. Normal is the default. Signals continue cycling with traffic off. The test track and input recordings and replays stay traffic-free. Use `--no-traffic` for automated drives that need clear roads.

Try Brooks and Reserve in Missoula for signal cycles or I-80 in Elko for merging. Traffic follows the local road network. Lane counts, speeds and controls are simulated when map data is incomplete. Nearby cars brake for obstructions. After contact, cars exchange momentum, flash their hazards and wait for clearance before rejoining if still drivable. There are no penalties or collision rewards.

Use **Pedestrians** beside the traffic selector to switch walkers on or off. Traffic **Off** temporarily clears both cars and walkers. Try Downtown Elko or Westlake Avenue in Seattle and watch a marked crossing through a signal cycle. Pedestrians walk along clear sidewalk stretches and wait for a safe crossing. If a car encroaches they move out of its path. No injuries are depicted.

## Navigate while driving

Press **G** or click **Set GPS**. Click a road on the preview map to set a destination, or enter an address, place or coordinates and choose **Preview route**. The green dot marks your car and the red dot marks the destination. Review the distance to nearby pavement, then choose **Start navigation**. Use **M** to toggle the map. The blue line shows the planned drive. GPS updates the next turn and remaining distance, recalculates after a missed turn and clears the route on arrival.

Drag the preview to pan, scroll to zoom at the pointer or use **+** and **−**. **Fit** returns to the whole route or your starting position. The coordinates above the map follow the pointer. Opening GPS during navigation shows the remaining route.

For a checkpoint on a mapped drive, press **Esc → Save current drive**. You can save with or without a destination. Reopen it through **Saved trips → Drive offline**. The car starts stationary with its saved fuel, condition, mileage, camera and driving options. Save on clear, level ground. The practice track has no checkpoints.

Choose **Save trip** from a finished GPS preview to keep the current car location, destination, route and scenery for offline use. On the start screen, open **Saved trips**, select a drive to inspect its route, then choose **Drive offline**. Panning and zooming here leave the saved route unchanged. Guidance starts automatically at the saved origin. **Remove** asks for confirmation and releases only that trip’s storage reservation. See [saved trips](reports/saved-trips.md) for storage and offline limits.

To change destinations, open GPS again. **Esc** keeps the current route and **End navigation** cancels it. The GPS estimate uses the computer’s local clock. It combines mapped speeds or route provider timings, estimated turning delays, the traffic setting and slower vehicles ahead. It updates during the drive and does not use a real-world traffic feed.

Try **Downtown Elko** to **Jackpot, NV**. In GPS, enable **Allow online lookup and scenery downloads**, then choose **Preview route**. For a new long trip that leaves installed coverage, **Find road route** sends the start and destination coordinates to OSRM. GPS shows the route and the number of scenery tiles before any route preparation begins. Leave **Use vector scenery for this trip** checked for a smaller download. This changes scenery for the current driving session and preserves your saved imagery preference.

Choose **Prepare full drive** and then **Start navigation**. Initial preparation can take several minutes. **Esc** cancels preparation and keeps completed downloads. For a short trip near a tile boundary, choose **Check nearby roads** if the first preview cannot connect the streets. GPS checks the closest tiles for a detour before offering **Try wider route** for the surrounding area.

In Glasgow, Montana, the drive from Eugene’s Pizza to Red Barn Gifts goes under the rail yard on 6th Street. Enable online scenery once to prepare the crossing or update older cached tiles from their stored map data. Saved offline trips retain their original roads. GPS favors through streets over tracks and service roads while keeping those roads available for access.

To reuse the route offline, keep the same aerial setting, leave online access off and choose **Check cached drive** if prompted. The active route is protected from cache eviction until navigation ends. For more space adjust **Settings** before starting. Road connectivity, provider availability and your storage and transfer limits still apply. See [long drives and test results](reports/long-drives.md).

![GPS preview from South Lake Union to the Space Needle](reports/scenery/map-preview.png)

## Time, weather and controls

Open **Drive settings** to set local solar time, freeze the clock or accelerate it up to 600×. Select Clear, Overcast or Rain. For changing conditions, enable **Changing** and choose a seed. Use **Esc** during a drive to change the hour or weather. Wet roads take time to dry. Allow extra braking distance even after the rain stops.

![South Lake Union at midnight in rain](reports/scenery/m7-seattle.png)

Select a place to preview coverage and departure conditions. **Drive settings** can reverse the starting direction on two-way roads for address and coordinate starts. Suggested starts have fixed approaches. Saved trips restore their own heading and conditions.

Click an action in **Drive settings** and press a letter, digit, Space or F1–F12. Press Esc to cancel capture. **Apply** saves the layout. Arrows and Esc always work. Increase steering response for faster turn-in or camera damping for slower tracking. **Large HUD** enlarges instruments and key driving labels. **Reduced motion** softens vertical movement, removes speed and slip effects from the camera and keeps the turn arrow steady. When a speed is mapped, the instrument panel shows it in mph.

## Default controls

| Key | Action |
| --- | --- |
| ↑ / W | Accelerate |
| ↓ / S | Brake, then keep holding to reverse |
| ← → / A D | Steer |
| Space | Hold the handbrake |
| Q / E | Toggle left or right turn signal |
| F | Set cruise control at the current speed or cancel it |
| C | Switch between chase and overhead cameras |
| Right mouse drag | Look around in chase view. Release to recenter. |
| L | Cycle automatic headlights, on and off |
| F2 | Cycle generated scenery detail |
| G | Open GPS to set, change or cancel a destination |
| M | Toggle the local map, recent trail and trip mileage |
| F1 | Hide or show driving reminders and map credits |
| B | Return to a recent mapped position when beyond coverage or when a missing tile blocks travel |
| H / T while stopped | Repair in place / tow to a station and repair. If none is clear, receive roadside assistance. |
| Hold F while stopped near a pump | Fill the tank with Unlimited gas off |
| Hold R | Restart at the selected starting point |
| Esc | Pause. Press an arrow to resume or Esc again to return to the menu. Esc in the menu exits. |

## Vision and roadmap

The [game vision](docs/vision.md) describes a road trip simulator with different vehicles, weather, traffic, fuel stops and optional damage. The **current prototype** has three cars and prepared regions in Montana, Nevada and Washington. The game can generate nearby areas from public data. See the [milestone roadmap](docs/milestones.md) for remaining coverage and quality goals.

For development, see the [architecture](docs/architecture.md), [world generation pipeline](docs/world.md), [scenery authoring guide](docs/scenery-agent.md) and [validation drives](docs/validation.md).

## License and credits

Original project code and documentation are available under the [Apache License 2.0](LICENSE). Map data © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright). The derived map databases are available under [ODbL 1.0](licenses/ODbL-1.0.txt). See [third-party notices and data access](THIRD_PARTY.md) for the engine, geographic data, imagery, sky and other assets.
