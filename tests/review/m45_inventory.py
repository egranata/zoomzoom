"""Exercise M4.5 inventory on boundaries and damaged, disposable pack copies."""
from hashlib import sha256
import json
from pathlib import Path
import shutil
import sys
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT/'tools'))
import coverage_audit as audit

origin = dict(lon=0, lat=0, east_per_degree=250, north_per_degree=250)
outer = [(-3,-3), (3,-3), (3,3), (-3,3), (-3,-3)]
hole = [(-2,-2), (-2,2), (2,2), (2,-2), (-2,-2)]
cells = set(audit.cells_in_polygon([outer,hole],origin))
assert cells == {(x,y) for x in range(-4,4) for y in range(-4,4)
                 if x not in (-1,0) or y not in (-1,0)}
print('Closed cell corners, negative coordinates and hole passed')
assert audit.service_distance([(3,4)], [[(0,0),(0,4)]]) == 3
assert audit.service_distance([(0,0)], [[(3,4),(6,8)]]) == 5
for key in ('access','motorcar','vehicle','motor_vehicle'):
    assert not audit.candidate({'tags':{key:'private'}})
    assert not audit.candidate({'tags':{key:'no'}})
policy = json.loads((audit.PACK/'regions.json').read_text())['overrides']
for case in ['corrupt', 'missing_cell', 'missing_band', 'empty_tile','duplicate_tile','misplaced_tile']:
    with TemporaryDirectory() as home:
        root = Path(home)/'elko'
        shutil.copytree(ROOT/'game/m3/elko', root)
        audit.PACK = Path(home)
        catalog = json.loads((root/'catalog.json').read_text())
        path = root/'0_0.bin'
        if case == 'corrupt':
            path.write_bytes(path.read_bytes()[:-1])
        elif case == 'missing_cell':
            catalog['cells'].remove([0,0])
        elif case == 'missing_band':
            del catalog['bands']['0_0']
        else:
            pack = json.loads(path.read_bytes())
            if case == 'empty_tile':
                pack['tiles'].pop()
            elif case == 'duplicate_tile':
                pack['tiles'].append(pack['tiles'][-1])
            else:
                pack['tiles'][-1]['x'] = -100
            raw = json.dumps(pack).encode()
            path.write_bytes(raw)
            catalog['bands']['0_0'].update(size=len(raw),sha=sha256(raw).hexdigest())
        data = json.dumps(catalog).encode()
        (root/'catalog.json').write_bytes(data)
        (root/'catalog.sha256').write_text(sha256(data).hexdigest())
        try:
            audit.inventory('elko',policy,False)
        except ValueError as e:
            print(case,'rejected',e)
        else:
            raise AssertionError('silently accepted '+case)
