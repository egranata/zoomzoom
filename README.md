# Drive · implementation brief

**Run `./drive.sh` to [choose a scenery and starting point](reports/scenery/menu.png).** Click a row, a label or a dot. Missoula includes [North Higgins](reports/scenery/crossings.png), [Hunter Bay Coffee](reports/scenery/coffee.png), Beartracks Bridge, Brooks and Reserve, the [city limits](reports/scenery/limits.png) and Lolo. The two landmark starts open on a close-up. Press ↑ or W to drive. Test track opens the original closed course.

**F1** toggles driving reminders and map credits for the session. Credits remain visible on pause. **Esc** pauses a drive. Press any arrow to resume or press **Esc** again to return to the main menu. **Esc** at the menu exits. Choose a different location from the menu. Hold R to recover at your current starting point. See the [driving guide](reports/M25.md), [scenery authoring instructions](docs/scenery-agent.md), [landmark references](docs/geo/local-landmarks.md) and [independent launch and streaming checks](reports/review-scenery.md).

A single-player, native Linux driving game for exploring real places at real scale. Start near Brooks and Reserve, wait for a gap, turn onto a side street and see the valley open up. Switch to a sports coupe east of Elko, follow I‑80 into the hills, or take an exit and see how far the gravel goes. The player decides what counts as a good drive.

## Decisions from the interview

- Give equal weight to recognizing a familiar junction and sustaining a long, uninterrupted highway drive. Cover all of Missoula, Montana and modern I‑80 within ten miles of Elko, Nevada. Include connected roads and terrain. The two places are selectable independently.
- Preserve real road layouts and relief first. Fill gaps with plausible local buildings, vegetation and details. Automatically stream new areas as the car moves, generate 3D scenery locally, cache it and support deliberate offline preparation.
- Start with a chase or overhead camera and assisted keyboard input. Offer three original gas vehicles inspired by an everyday Civic, a WRX-like rally sedan and a Corvette-like sports car. Make traffic, damage and unlimited gas independent choices.
- Include changing weather, surface grip and day/night driving. Support both obeying the rules and free exploration in the same world. Only ordinary traffic reactions follow a violation. No scoring, warnings for infractions, police, competitive racing or graphic violence. Crashes can disable vehicles.
- Use free open-source software and redistributable data and assets. Prioritize quality on the actual Fedora machine.

## Handoff

1. [Driving experience](docs/driving.md) defines controls, tuning, traffic and environment.
2. [Technical decisions](docs/architecture.md) selects languages, libraries, boundaries and budgets.
3. [World pipeline](docs/world.md) covers data acquisition, streaming, generation and storage.
4. [Implementation milestones](docs/milestones.md) gives an ordered backlog with exit gates.
5. [Validation drives](docs/validation.md) defines evidence required for sign-off.
6. [Additional features](docs/ideas.md) separates optional extensions from release work.

The interview decisions above are the product commitments. Technical choices, numeric budgets, default settings, boundaries beyond the requested roads and test distances below are proposed implementation decisions. Revise them with measured evidence. See the [M0 implementation report](reports/M0.md) for the native toolchain and geographic checks.
