# M4.6b · Independent review of covered ramps

I checked Seattle catalog `42a6938f51594b92baf5ed9cd5c511f0d48d62384fb9e11dec88f6247503d245` with Godot 4.5.1 on Linux. I used `0ebc776` as the previous map for comparison and a separate copy of the first proposed bands for regression isolation.

## Checks

The source test needs the pinned Seattle XML extract in `.deps/geo/seattle.osm`. From the repository root with the local engine installed, run the following.

```bash
python3 -B tests/review/m46b_sources.py
for test in m46b_lanes m46b_parallel m46_corridor; do
    export XDG_DATA_HOME=$(mktemp -d)
    timeout 150 .deps/godot --path game --headless --fixed-fps 60 --script "$PWD/tests/review/$test.gd" -- --menu
done
```

I compared seven ways to the XML. All are one-way motorway links tagged as tunnels on layer −1. The bicycle prohibition does not restrict cars. No access or vehicle prohibition appeared on the seven links. Nine installed copies agreed with the source node order and geometry, with 40 distinct nodes and less than 0.58 mm maximum positional error. That figure describes projected centerline data only. Bellevue's rendered bore has a deliberate lateral shift to clear 114th Avenue.

The lane test checks the roof clearance and pavement along all lanes of each new way. It also traces the surrounding through lanes, including parallel roads. Rays at 0.65 and 1.4 m above the expected deck detect barriers across a moving car. I tested forward and reverse routing in six isolated approach chains. Removing the cover flag or marking a link private must break the chain.

| Chain | Forward length |
| --- | ---: |
| SR 522 via 4722412 | 131.55 m |
| SR 522 via 4722415 | 169.28 m |
| Bellevue via 30617899 and 966771537 | 419.92 m |
| Beacon Hill via 4810356 | 171.39 m |
| Mercer Island via 621898610 | 68.50 m |
| Mercer Island via 160634187 | 187.49 m |

## Failures and repairs

The initial bands, catalog `6d9520b6017cc768c4134bb0406cb05cdbbaac88f14a7d1957e0fa1a51b1a7b1`, produced 32 longitudinal obstruction hits. I returned these findings to the implementer.

- Six hits on the northbound side of 114th Avenue Northeast involved the wall of the adjacent Bellevue bore. The compact stalled near chart position (11027.98, 1044.25) on the proposed map. On the previous map it passed. After the bore width and position adjustment, the same car covered 124.03 m, reached 9.10 m/s and stayed within 0.16 m of its target lane on asphalt.
- Two new hits at the Beacon Hill merge occurred where a service road's height diverged from the freeway near (1891, 3539). Sharing a plateau cleared those hits.
- 24 other hits came from guardrails across elevated Bellevue and Mercer Island streets. The earlier map also had obstructing guardrails there. The updated railing logic cleared the affected paths.

A negative fixture initially reported a turn onto service way 1507620853. This was a test error. Its access tag excludes the road, allowing the target to snap back to the origin ramp. I now check the restricted road in isolation and repeat the false-turn check on an explicitly accessible copy in memory.

## Final results and limits

All 12,176 lane samples passed with zero obstruction hits. Forward routes succeeded, reversed chains failed, and the isolated crossing fixtures produced no false turns. The previous SR 520 and Island Crest checks also passed all 9,859 lower and approach samples plus 37 upper-road probes. These are local headless checks. They do not establish statewide routing, every possible guardrail location, or visual accuracy. The independent car drive exercises 114th Avenue. The implementation drive suite covers the ramps themselves.
