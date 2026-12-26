# M3.5 Montana independent review

I used the Linux Godot 4.5.1 headless build and the default compact at 60 fixed frames per second. The starting reference was the installed M3.4 export from `d95c164`. The city and strip catalog SHA-256 prefixes were `1e1a0915dcb8` and `2442b2be2c8a`. The fixtures use fixed source coordinates with no random steering. The scripts under `tests/review/` contain the input rules.

## Two-way driving

I drove all four legs separately using physical key events. Each starts with a fixture reset to a paved approach. The car then has to stay on asphalt without pausing, exceeding 1.5 m of lane error, leaving coverage or moving a meter in a tick. These tests include both the ownership node and the 250 m cell edge. Northern route geometry follows I-90 where it carries US 93.

| Leg | Last position in local x, z meters on cold run | Distance | Junction crossed |
| --- | --- | --- | --- |
| West from Missoula | −7089, −12853 | 3,233 m | Exit at −6772, −12584 |
| East toward Missoula | −4362, −11169 | 3,416 m | Merge at −6482, −12316 |
| South past Lolo | −2837, 13460 | 1,674 m | Side road at −2938, 12689 |
| North toward Lolo | −3048, 11840 | 1,673 m | Same side road in reverse direction |

I also ran the earlier `m3_drive.gd` offline. It crossed south, reached z 12924.31, then backed up to z 11999.83. The HUD and map still showed US 93. All four extension starts in `m3_starts.gd` rolled on asphalt, recovered and returned to the launcher.

## Eviction and model regression

I interrupted the Crossings tile mid-build, sent OS memory warnings, jumped to Hamilton and Polson and came back. At each jump I recomputed expected road reference counts from the mounted packs. Some roads have two owners. Repeated mounts had to preserve exactly one indexed road. I sampled collision every 25 cm in eight lanes from 15 m before to 160 m after each source join, allowing less than 10 cm between heights. Each three-cycle run checks 16,824 rays.

I compared all mesh surface arrays via Godot hashes in eleven tiles with those in the M3.4 export. These cover Brooks, the limits sign, the Wilma and Florence block, courthouse, depot, Crossings, Toole and three Lolo blocks. Their geometry hashes matched and required labels and bespoke colliders appeared once per tile. With `--no-enhancements`, all eleven hashes changed, custom labels and colliders disappeared and the checks for ordinary structures still passed.

## Failures and retests

- On the initial empty-cache run the old Lolo pavement stopped at z 12115.62 while the availability check waited until z 12250.33. The older `m3_drive.gd` pause assertion passed despite 382 unpaved ticks and 17 missed map samples. I reported this and the corresponding gaps at the I-90 shared nodes. After adding the earlier guard, an independently driven car stopped on asphalt at z 12105.14 and x −4620.23 respectively. The fixture permits one unavailable sample because the frame signal precedes the game guard. A failed retry stayed paused and B returned locally on pavement at z 12093.73. In a separate run, repairing band 3 while paused allowed continued driving.
- A candidate packer also included twelve city halo tiles with no generated features outside the required strip cells. This risked rebuilding existing models on delayed activation and dropping base entries on retirement. The implementer reverted that change. I withheld bands −3 and 3, built the base first, supplied the correct bytes and retired the bands after activation. Child counts at (−19, −45) and (−13, 48) stayed at 16 and 8. Both base catalog entries survived.
- I discarded an initial loopback run that straddled a pack regeneration. Three changed bands failed verification while the server was supplying new bytes against the earlier catalog. The measurements below use a fresh cache and a single catalog.
- Jolt warned of waiting for jobs during a cold drive while several headless processes were running. The car still completed the leg. Fixed simulation ticks do not measure the resulting wall-clock stall.

## Repeated runs

All four rolling legs passed on cold, warm and offline starts. Across the twelve runs the largest observed lane error was 1.033 m rounded up and the largest tick displacement was under 0.5 m. There were no unexpected pauses, unpaved ticks or coverage misses.

The strip origin served six files totaling 288,377 bytes for the first rolling test and five additional files totaling 1,017,298 bytes when the stress test reached the distant endpoints. The server recorded eleven GETs. Warm and offline restarts reported zero requests and zero downloaded bytes. The city, terrain and other packaged assets were already local.

All three stress runs passed with 42 mounts and 41 retirements each. They ended every cycle with 1,682 nodes. In the offline debug process Godot static memory went from 844,887,802 to 844,887,850 bytes between cycles one and three. This short sample gives no long-session bound on resident memory.

## Reproduction

Run from the repository root. The origin serves only the generated Montana strips.

```bash
export XDG_DATA_HOME=$(mktemp -d)
python3 -m http.server 41627 --bind 127.0.0.1 --directory game/m3/pack &
origin=$!
run_review() {
    local test=$1
    shift
    .deps/godot --headless --fixed-fps 60 --path game \
        --script "$PWD/tests/review/$test.gd" -- "$@"
}
for pass in cold warm offline; do
    extra=()
    if [ "$pass" = offline ]; then extra+=(--offline-cache); fi
    for test in m35_crossings m35_montana; do
        run_review "$test" --missoula --origin-port 41627 "${extra[@]}"
    done
done
kill "$origin"
run_review m3_drive --missoula --offline-cache
run_review m3_starts --menu --offline-cache
run_review m35_montana --no-enhancements
export XDG_DATA_HOME=$(mktemp -d)
run_review m35_crossings --missoula --offline-cache --missing south
run_review m35_crossings --missoula --offline-cache --missing west
run_review m3_drive --missoula --offline-cache --blocked --blocked-return
run_review m35_ownership --offline-cache
export XDG_DATA_HOME=$(mktemp -d)
run_review m3_drive --missoula --offline-cache --blocked --repair-fixture
```

For the reference hashes I ran the same `m35_montana.gd` script with the earlier `dist/Drive --headless --fixed-fps 60 --script "$PWD/tests/review/m35_montana.gd"` in an empty cache. Compare its lines beginning with `Tile` to the current run.

I also compared source ownership before any runtime suppression of trees near pavement. All 49,926 tree coordinates, 42,411 building IDs and 2,591 parking IDs appeared exactly once after combining the base with the streamed patches.

```bash
python3 - <<'PYTHON'
from pathlib import Path
from collections import Counter
import json
def read(path):
    return json.loads(Path("game", path).read_bytes())
catalog = read("m3/pack/catalog.json")
cells = set(map(tuple, catalog["cells"]))
city = read("city.json")
sources = [city, read("m3/mission.json"), read("m3/bitterroot.json")]
for field in ("trees", "buildings", "parking"):
    def feature(f):
        return str(f["id"]) if isinstance(f, dict) else tuple(f)
    expected = Counter(feature(f) for source in sources for f in source[field])
    actual = Counter(feature(city[field][i]) for t in city["tiles"]
                     if (t["x"], t["z"]) not in cells for i in t[field])
    actual.update(feature(f) for b in catalog["bands"]
                  for t in read("m3/pack/"+b+".bin")["tiles"] for f in t[field])
    assert actual == expected and max(actual.values()) == 1
    print(field, len(actual))
PYTHON
```

## Scope

The steering legs and forced relocations exercise different failure modes. The four legs alone do not establish a continuous interchange turnaround or a full trip to Hamilton or Polson. This review does not cover manual appearance, GPU memory, real-time stalls, preparation and pinning, export packaging of M3.5, or interstate travel.

## Follow-up on Wye and the continuous drives

I scanned every shared endpoint between motorway, primary and trunk segments and their links within 260 m of (−7005, −12766). I checked the independent heights that the two ways assign the shared point, then sampled actual collision at 12.5 cm intervals along each branch. I repeated this after forcing a trip to Hamilton and back via the focus API.

On the earlier M3.4 export the branch from 41855908 to 5768735 had a 2.836 m mismatch. The alternate ramp 1285044951 differed from 41855908 by 4.058 m. The first radial correction resolved both, but left 10.2 cm at the 101422089 / 41855912 abutment. Pairing the bridge heights resolved the latter. A trial cloverleaf adjustment reintroduced a 51.9 cm mismatch on 1285044951. I reported each problem and reran after the final change to require a ramp to leave and re-enter the approach radius.

Both passes now showed exact endpoint agreement for all 37 pairs. The largest height change across 925 samples per pass was 2.18 cm. The loop of 5768538 returns beneath decks 96209520 and 41855912. Separate rays above and below each deck at the center and ±1 m found asphalt with minimum surface separations of 6.74 m and 6.90 m respectively. These are pavement-to-pavement measurements.

I checked the continuous driving fixtures in `tests/m35_drive.gd` and `tests/m35_drives.py`. All twelve joins between thirteen one-way segments connect in the forward direction. After review the Python fixture now checks the node IDs and requires reaching the generated junction, and the threaded request counter uses a lock. The controller monitors position jumps, stalls, pauses, coverage, resets and loss of asphalt. The target path uses the mainline right lane on the highway approaches, then centerline targets in the interchange. Its 5 m tolerance tests completion and surface continuity. It does not certify lane discipline.

With the same offline cache as the earlier tests, the pre-smoothing driving fixtures completed 7,107.3 m via Wye and 2,227.4 m via the Lolo turnaround. I counted exactly two boundary changes per run in the returned samples. Extremes were x −7267.73 and z 12904.80. Neither run had an unpaved tick, failed mount or connection attempt. Maximum lateral errors were 4.049 m and 1.599 m. These additional drives include the continuous turnarounds omitted from the separate approach tests.

Reproduce after the earlier three-pass loop and before changing `XDG_DATA_HOME`.

```bash
run_review m35_wye --offline-cache
python3 - <<'PYTHON'
import json, runpy, subprocess, tempfile
from pathlib import Path
route = runpy.run_path("tests/m35_drives.py")["path"]
for region in ("mission", "bitterroot"):
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp)/"route.json"
        path.write_text(json.dumps(route(region)))
        result = subprocess.run([".deps/godot", "--headless", "--fixed-fps", "60",
            "--path", "game", "--script", Path("tests/m35_drive.gd").resolve(),
            "--", "--missoula", "--offline-cache", path],
            text=True, capture_output=True, check=True, timeout=150)
        data = json.loads(next(line[7:] for line in result.stdout.splitlines()
                               if line.startswith("RESULT ")))
        samples = data.pop("samples")
        inside = [x >= -4750 if region == "mission" else z <= 12250 for x,z in samples]
        assert sum(a != b for a,b in zip(inside, inside[1:])) == 2
        print(region, min(x for x,z in samples), max(z for x,z in samples), data)
PYTHON
```

Earlier controller variants got stuck at (−7016, −12857), left the loop for 51 dirt ticks or reported air at (−5991, −11903) on the eastbound return. I reported these to the implementer. The successful fixture uses a 24 m/s target outbound, 11 m/s cap around the loop and 18 m/s target on the return. Starting an isolated short route at (−6452, −12287) paused immediately in my fixture, so that check was inconclusive.

I separately traced the entire pre-smoothing route with a 24 m/s return by changing the return speed condition in a temporary copy from `s>4100` to `s>10000`. This run completed with zero rough ticks but logged chassis contact with the asphalt at (−7016.31, −12860.49) and (−5999.62, −11911.94). At the second contact speed was 24.28 m/s. The earlier loss of wheel contact did not recur in this trace. I reported the remaining chassis contacts to the implementer.

## Final terrain and steering retest

I extended `m35_wye.gd` to compare every core grid sample with the original valley data. Of 311,331 samples, 109 changed, all within 240 m of (−6000, −11920). The largest edit was 3.625 m. Using two-meter intervals on either side of x −6000, the inferred change of grade fell from 9.21 to 6.00 percentage points in both westbound lanes and from 10.87 to 5.88 eastbound. A first two-meter probe above ground missed the elevated approach, so I increased the ray origin to twelve meters above ground. All 4,004 rays at 50 cm spacing along the four lanes then hit asphalt with no vertical step exceeding 12 cm. The 37 joint checks and both underpasses still passed before and after eviction.

After smoothing, the old saved route overshot the sharp Wye turn and got stuck at (−7016.18, −12856.71) on both speed settings. I regenerated the route with the revised inside target at (−7010.1, −12864.1). I reran the offline mission command above and the same temporary 24 m/s return variant. The default 18 m/s return completed 7,102.38 m and the 24 m/s return completed 7,102.30 m. Both recorded two boundary transitions, zero unpaved ticks, zero network attempts and **zero chassis contacts**. The maximum lateral error dropped to 3.20 m. These results cover the revised target line. They do not establish that a wider approach will avoid catching the shoulder.
