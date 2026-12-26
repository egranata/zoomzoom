"""Compare independent collision scans keyed by way, lane, wheel, segment and sample."""
from collections import Counter
from pathlib import Path
import json
import sys

old, new = (json.loads(Path(file).read_text()) for file in sys.argv[1:3])
prior, revised = old['flags'], new['flags']
extra = revised.keys()-prior.keys()
lost = prior.keys()-revised.keys()
print('Samples', old['samples'], new['samples'], 'flags', len(prior), len(revised),
      'new flags', len(extra), 'resolved flags', len(lost))
print('Added roads', sorted(set(new['ways'])-set(old['ways'])))
print('Unchanged flags screened out', Counter(k.split('/')[-1] for k in prior.keys()&revised.keys()))
for road, count in Counter(k.split('/')[0] for k in extra).most_common():
    hits = sorted(k for k in extra if k.split('/')[0] == road)
    print(road, count, Counter(k.split('/')[-1] for k in hits), hits[0], revised[hits[0]])
assert set(new["ways"])-set(old["ways"]) == {"4637363","1067912205","4744435","31884787"}
assert not set(old['ways'])-set(new['ways'])
assert new['samples'] > old['samples'] > 0
assert not extra
for kind, tolerance in [('grade', .001), ('low', .01)]:
    change = max((abs(prior[k][-1]-revised[k][-1]) for k in revised if k.endswith('/'+kind)), default=0.)
    print(kind, 'largest absolute change among prior flags', change)
    assert change < tolerance
