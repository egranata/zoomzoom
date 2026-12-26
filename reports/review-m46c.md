# M4.6c independent review

Compared Seattle catalog `94bf52b110a4f70de31af151fc3ddac7591f2aa48ab0a9a652f01910f25fc62e` against `e86d995` with Godot 4.5.1 headless. The review targeted the surrounding I-5 and Bellevue interchanges as well as the four restored ways.

## Reproduction

Run from the repository root with the local Godot imports and Seattle source XML available.

```bash
set -e
work=$(mktemp -d)
cp -a game "$work/base"
git archive e86d995 game | tar -x -C "$work/base" --strip-components=1
for version in base final; do
  project="$work/base"
  if [ "$version" = final ]; then project=game; fi
  XDG_DATA_HOME=$(mktemp -d) M46C_OUTPUT="$work/$version.json" \
    timeout 170 .deps/godot --path "$project" --headless --fixed-fps 60 \
    --script "$PWD/tests/review/m46c_compare.gd"
done
python3 -B tests/review/m46c_diff.py "$work/base.json" "$work/final.json"
XDG_DATA_HOME=$(mktemp -d) timeout 120 .deps/godot --headless --path game \
  --fixed-fps 60 --script "$PWD/tests/review/m46c_routes.gd"
sed -e 's/^IDS = .*/IDS = {"4637363","1067912205","4744435","31884787"}/' \
    -e 's/\["layer"\] == "-1"/["layer"] == ("-2" if way.get("id")=="4744435" else "-1")/' \
    -e 's/Path(__file__).resolve().parents\[2\]/Path.cwd()/' \
    tests/review/m46b_sources.py > "$work/sources.py"
python3 -B "$work/sources.py"
```

## Findings and retests

The original 252 m radius trial produced 377 new collision or grade flags. Examples included 455 mm clearance at Seattle local (11893.63, 4783.18) on 31885406 and steep grades on 6444020. The second bake cleared the 608025477 flags but introduced 310 flags relative to baseline, including a 1.4 m high obstruction probe on 428222727 near (949, -2252). I returned those failures to implementation. A subsequent spatial profile trial still showed 46 grade flags on 6444020. The Bellevue portion of that intermediate run was inconclusive because the catalog changed while loading.

After extension of the plateau I expanded the radius to 310 m and rescanned both baseline and candidate. Both c98c07a1 and final 94bf52b1 passed the expanded comparison.

- Expected four added ways, no removals and no newly flagged stations. Both loaded districts matched. The scan compared 57,090 baseline to 57,680 final samples, spaced at most 1.5 m apart along each segment, 77 cm either side of each lane center. It checked pavement, overhead obstructions, bore roofs, grades and forward collision rays at 55 cm and 1.4 m above the modeled pavement.
- Of 380 baseline flags, 17 disappeared and 363 persisted. None occurred on the restored ways or their immediate approaches and exits. The prior flags comprised 218 overhead hits, 51 pavement probes, 62 horizontal hits and 32 grades. Maximum absolute changes among retained overhead and grade flags were 3.5 mm and 0.0000021 respectively.
- Expected less than 2 cm height mismatch at shared nodes, usable forward routing and rejection of reverse travel, missing coverage, private access, motorcar exclusions and invented turns to or from 13 adjacent deck pairs. All 257 checks passed.
- Expected exact source node order, public one-way access, matching copies, connected ends, isolated interiors and submillimeter projection error. Four ways across five copies matched 26 source nodes with maximum error 0.654 mm.

The comparison detects regressions at sampled stations. It does not classify all pre-existing hits as driving failures or certify clearance at every lateral position. I did not manually inspect materials, drive every upper lane or assess other regions in this increment.
