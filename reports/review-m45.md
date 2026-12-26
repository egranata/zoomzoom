# M4.5 independent review

I tested street selection, installed launch behavior and the inventory on Linux with Godot 4.5.1. All commands below run from the repository root. The tests use temporary user profiles. Inventory damage tests write only to temporary copies.

```bash
python3 -B tests/review/m45_sources.py
python3 -B tests/review/m45_inventory.py
python3 -B tools/coverage_audit.py
export XDG_DATA_HOME=$(mktemp -d)
touch "$XDG_DATA_HOME/review45"
.deps/godot --headless --path game --fixed-fps 60 --script "$PWD/tests/review/m45_picker.gd" -- --menu --offline-cache
export XDG_DATA_HOME=$(mktemp -d)
touch "$XDG_DATA_HOME/review45"
for mode in "" --offline-cache; do
    .deps/godot --headless --path game --fixed-fps 60 --script "$PWD/tests/review/m45_drive.gd" -- --menu $mode
done
```

## Source and search checks

I independently decoded all 698 bands and the city data. Each index coordinate had to be inside coverage and within 5 cm of the interior of a segment with its advertised name, an allowed direction, no tunnel and no private, prohibited or customer-only access tag. The coordinate and label uniqueness checks also passed.

| Region | Anchors | In cells next to uncovered cells | Largest deviation |
| --- | ---: | ---: | ---: |
| Montana | 1,826 | 348 | 6.69 mm |
| Elko | 534 | 8 | 6.90 mm |
| Seattle | 3,374 | 119 | 6.66 mm |

All 5,734 full names resolved with the expected installed region, including the deliberate Mercer Street curated override. All 21 suggested labels kept their starts. Multiple spellings can normalize to the same words. Those results must include the requested entry. Town Pump still offered multiple locations. Pine St showed three alternatives across Montana, Elko and Seattle. Selecting Elko, saving it, submitting again, then switching to invalid coordinates preserved the alternatives on repeat lookup and cleared the stale selection on edit. Mixed case, punctuation, region suffixes, missing streets and unrecognized house numbers behaved as expected.

I found a silent wrong-road launch. Searching for 5th Avenue, Missoula initially returned no result as expected. After saving 35th Avenue, Missoula, MT as a recent location, the same query selected 35th through substring matching. I sent the reproduction to the implementer. The corrected picker passed the full rerun with zero failures.

## Physical launches

I chose three edge cells and three more central streets. Each test searched from the launcher, checked the selected way, permitted direction, available coverage and a spawn within 20 cm of the anchor. It settled the car and held W from tick 56 through tick 179 with default vehicle settings. Distances use map coordinates to account for a physics origin change on Loose Moose Trail. The two processes produced identical results with no network attempts, unexpected pauses, airborne samples or non-asphalt surfaces after settling.

| Street | Movement on first launch and offline replay |
| --- | ---: |
| South 121st Street, Seattle | 5.80 m |
| Coal Mine Canyon Road, Elko | 7.04 m |
| Loose Moose Trail, Montana | 7.46 m |
| Brooks Street, Missoula | 7.11 m |
| 5th Avenue, Seattle | 7.37 m |
| East Idaho Street, Elko | 6.96 m |

## Inventory

The synthetic boundary check included negative coordinates, edge-only contact, corners and a hole. Projection onto a service segment and distance to its endpoint matched analytic distances. Private and prohibited access on each of four tag keys excluded the way.

The inventory rejected a truncated Elko band, a missing required cell and a missing band. It initially accepted a regenerated 0_0 band with a dropped physical tile after the file size and digests were updated. I reported this to the implementers. After the ownership fix I repeated the tests, adding a duplicate tile and a tile moved into another band. All six altered copies were rejected. The unmodified inventory passed with the same installed cell and unique way totals as the independent reader.

## Limits

These headless tests cover short straight departures. They do not establish longer route continuity, verify aerial or real-world geometry, test arbitrary provider responses, or resolve the connectivity and fuel access findings in the [inventory](coverage-inventory.md). Installed address starts can read bundled packs during offline replay. No claim is made that every road has been driven or that the M4 coverage gate is complete.

## Follow-up on broad searches

I repeated the picker and inventory commands after the broad query change. Seattle and Seattle, WA each gave seven suggestions. Elko gave five and Missoula gave twelve. Seven queries including Ave, Ave., Seattle and Avenue, Seattle, WA requested a street name without selecting a result. All full name and regression checks passed again. Ave NE, Seattle still produced 179 alternatives because it includes a direction. All six damaged inventory copies were rejected again.
