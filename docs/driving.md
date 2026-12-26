# Driving experience

## A trip

Choose a vehicle and compare acceleration, top speed, drivetrain, clearance, wet grip and estimated range. Pick a saved start or click a road on the local map, select the direction, and preview surface, coverage, time and weather. Snap to a clear lane facing the selected direction, outside intersections and occupied space. Offer nearby alternatives on ambiguous stacked roads. Load the immediate collision area before handing over control.

Default to traffic on, damage on and unlimited gas on. Provide independent switches before departure and while paused. The same simulation accommodates a patient commuter and someone taking shortcuts. Display speed in mph, known posted limit, fuel if relevant, gear and vehicle condition. Let the player hide the HUD. Posted limits remain neutral even when exceeded. No route, timer, objectives or mandatory tutorial.

| Default input | Action |
| --- | --- |
| W / S or ↑ / ↓ | Accelerate / brake. Hold brake through the stop for 0.35 s to reverse. Hold accelerate to return to forward. |
| A / D or ← / → | Steer with speed-sensitive ramp, return to center and countersteer priority |
| Space | Hold parking brake. Top-right parking symbol shows ON or OFF. |
| F | Toggle cruise at the current forward speed. Brake or handbrake cancels. The top-right speedometer shows the target. |
| C / mouse | Cycle chase and high overhead views / look around, recenter on release |
| Q / E, L | Indicators with auto-cancel, cycle automatic and manual lights |
| F1 | Toggle reminders and driving-view credits. Keep instruments and current road visible. Show credits on pause. |
| M | Toggle the local map |
| Esc | Pause while driving, return to the menu while paused, exit from the menu |
| Any arrow while paused | Resume and apply that driving input |
| F at a pump / hold R | Refuel when stopped near a pump / recover to last safe road position |

Make all actions remappable, with sensitivity, camera damping, reduced shake, text scale and color-independent indicators. Pause on loss of focus. Chase camera follows velocity gently, looks into turns and shortens against obstacles. Overhead view keeps junctions and lane markings readable and fades obstructing roofs or foliage. Save location, heading, vehicle state, fuel, switches, environment, seed and pack version. Resume stationary at a verified clear position.

## Vehicle targets

Use original unbranded designs and sound. The references describe proportions and driving character. These are initial fictional tuning targets, subject to playtesting.

| Car | Powertrain | Mass | 0–60 mph | Top mph | Tank / reference mpg | Nominal range |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Everyday compact | FWD, 115 kW | 1,340 kg | 8.5 s | 125 | 12 US gal / 34 | 408 mi |
| Rally sedan | AWD, 205 kW | 1,530 kg | 5.5 s | 150 | 16 US gal / 24 | 384 mi |
| Low sports coupe | RWD, 340 kW | 1,570 kg | 4.0 s | 180 | 18 US gal / 21 | 378 mi |

- Compact should be forgiving with gradual front push. Rally car gains traction accelerating on loose ground and has longer suspension travel. Coupe accelerates hardest on dry pavement, can rotate under power in rain and risks scraping on rough shoulders. AWD alone gives no braking advantage.
- Each definition owns dimensions, mass distribution, torque curve, gearing, differential split, drag, suspension, clearance, tires, brakes, tank, efficiency, mesh and sound references. Use automatic shifting, adjustable traction control and ABS. Calibrate on a flat test track before compensating for map errors.
- Gas stops mode integrates idle flow and engine load over time. Calibrate at steady 60 mph to reference mpg. Show estimated range using smoothed consumption. Stop near a mapped station and hold F to fill. Validate reachable stations in each region. At empty, coast to a stop and offer a tow to a station. Unlimited mode freezes consumption and permits driving at zero. Provide a partial-tank start for short trips and tests.
- Damage on accumulates from impact severity, suspension bottoming and sustained hard rough-ground abuse. Slow travel on dirt is safe. Affect alignment, engine output or mobility, with clear condition feedback. Apply to both participants. Disable severely damaged cars and offer recovery or repair. Remove stranded AI after a delay when out of sight. Damage off clears impairments and blocks new damage while keeping collision forces. Recovery checks clearance and never strands the player. No occupants, pedestrian collisions, injuries or gore.

## Traffic and changing conditions

Traffic follows lane connections, speed limits, signal phases and right of way. Use conservative gap acceptance, following distance, queues, stop order and merging. Brake or yield to a player cutting in. Use simulated timings where controller plans are unavailable. Signals continue cycling with traffic off. Spawn beyond view on valid lanes, respect occupied space, and remove traffic cleanly when disabled. Transition nearby cars to physical collision response without duplicate bodies. Never force the player to follow the lane graph.

People walk on verified paths, obey walk phases at signalized crossings and check approaching traffic before stepping off the curb. Cars yield to them. A close call sends the walker to a clear sidewalk. If neither side is safe the walker stays out of view until clear. Pedestrians have no physical collision shape. Vehicle contact uses a brief controlled slide, hazards and a check for space to rejoin. Keep reactions calm and omit injury animation, score and punishment.

Start with clear, overcast and rain, with smooth seeded transitions, selectable initial conditions and a fixed-weather option. Integrate wetness with rain and drying, blend tire friction by material and wetness, and adjust AI stopping distances and visibility. Drive sky, sunlight, shadows, headlights, tail and brake lamps, signals, reflective paint and street lighting from location and simulated local time. Allow real-time, accelerated and frozen clocks. Test dusk in rain. Keep road edges readable without brightening the whole night scene.

Mix engine load and RPM, shifts, tire noise by surface, wind, rain, nearby traffic, impacts and gravel. Prioritize the player engine and warn of tire slip through sound. Provide independent volume controls. No soundtrack required.
