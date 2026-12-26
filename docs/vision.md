# Vision for ZoomZoom

The goal is a single-player, native Linux driving game for exploring real places at real scale. Imagine a future trip. Start near Brooks and Reserve, wait for a gap, turn onto a side street and see the valley open up. Switch to a sports coupe east of Elko, follow I‑80 into the hills, or take an exit and see how far the gravel goes. The player decides what counts as a good drive.

## Decisions from the interview

- Give equal weight to recognizing a familiar junction and sustaining a long, uninterrupted highway drive. Cover Missoula and Lolo, a ten-mile disk around Elko on modern I‑80, and South Lake Union in Seattle. Include connected roads and terrain. The [M3 plan](milestones.md) adds curated Elko and South Lake Union to Missoula and Lolo, with automatically generated surroundings. The current build covers the Montana sample, Elko and the test track.
- Preserve real road layouts and relief first. Fill gaps with plausible local buildings, vegetation and details. Automatically stream new areas as the car moves, generate 3D scenery locally, cache it and support deliberate offline preparation.
- Start with a chase or overhead camera and assisted keyboard input. Offer three original gas vehicles inspired by an everyday Civic, a WRX-like rally sedan and a Corvette-like sports car. Make traffic, damage and unlimited gas independent choices.
- Include changing weather, surface grip and day/night driving. Support both obeying the rules and free exploration in the same world. Only ordinary traffic reactions follow a violation. No scoring, warnings for infractions, police, competitive racing or graphic violence. Crashes can disable vehicles.
- Use free open-source software and redistributable data and assets. Prioritize quality on the actual Fedora machine.

## Design documents

1. [Driving experience](driving.md) defines controls, tuning, traffic and environment.
2. [Technical decisions](architecture.md) selects languages, libraries, boundaries and budgets.
3. [World pipeline](world.md) covers data acquisition, streaming, generation and storage.
4. [Implementation milestones](milestones.md) gives an ordered backlog with exit gates.
5. [Validation drives](validation.md) defines evidence required for sign-off.
6. [Additional features](ideas.md) separates optional extensions from release work.

The interview decisions above are the product commitments. Technical choices, numeric budgets, default settings, boundaries beyond the requested roads and test distances below are proposed implementation decisions. Revise them with measured evidence. See the [M0 implementation report](../reports/M0.md) for the native toolchain and geographic checks.
