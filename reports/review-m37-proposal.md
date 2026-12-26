# Independent review of M3.7

I ran `git diff -- docs/milestones.md` and `git diff --check -- docs/milestones.md`. The insertion sits after the M3.6 GPS proposal and before M3 exit. No whitespace errors appeared. The following regression check passed.

```sh
python3 - <<'PY'
from pathlib import Path
import subprocess
p = Path('docs/milestones.md')
old = subprocess.check_output(['git','show','f99f1e1:'+str(p)]).decode()
s = p.read_text()
assert s.count('### M3.7 ') == 1
a,b = s.index('### M3.7 '),s.index('**M3 exit**')
assert s.index('### M3.6') < s.index('#### Proposal · GPS') < a < b < s.index('## M4')
assert s[:a]+s[b:] == old
PY
```

I compared the plan with the cache and streaming rules in `docs/world.md`. I considered a cold approach at highway speed, a detour away from the requested area, an unavailable source, an offline replay and a quality change during a boundary crossing. The proposal calls for measuring lead distance and resource usage, cancelling obsolete work, preserving safe collision and comparing views with and without curated enhancements. These are acceptance scenarios for future implementation. No runtime check is implied by the roadmap review.

The original budget wording allowed a warning alone before exceeding a cap. After review, the revision requires the driver to change the budget or cancel. I reran the scope and whitespace checks successfully. The realism policy covers uneven source quality in Missoula and Elko through a shared baseline, licensed references when available, deterministic estimates and additional detail close to the vehicle. Exact tuning and visual parity remain to be demonstrated in the eventual implementation.

## Exterior detail follow-up

I ran `git diff -- docs/milestones.md` and `git diff --check -- docs/milestones.md`. A Python comparison with `git show 475841d:docs/milestones.md` confirmed identical text before M3.7 and from M3 exit onward. Fourteen scope checks passed, covering runtime generation in arbitrary areas, no manual preparation, exterior-only generation, aerial road markings and edges, inferred façades, and testing outside the three sets with and without imagery.

I checked the proposal against missing imagery, shadowed lanes and misalignment with verified roads. It specifies fallback materials, rejection of unreliable observations and preservation of connectivity. No new interior generation is required. Runtime aerial interpretation and accuracy are future acceptance tests.
