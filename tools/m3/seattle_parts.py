"""Extract selected tower outlines and measured heights from OSM building parts."""
import json
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

from .seattle import P, tags

# One principal tower per setback group. The city bake already has podiums.
TOWERS = {
    432313062, 489904628, 490190469, 490586225, 492248767, 497318100,
    515721722, 562078727, 562328270, 607509352, 682299945, 682299949,
    891333602, 891355863, 891355864, 893850965, 1037421677, 1134156634,
}


def extract(path):
    root = ET.parse(path).getroot()
    nodes = {n.get('id'): [round((float(n.get('lon'))-P.lon)*P.x, 2),
                           round((P.lat-float(n.get('lat')))*P.z, 2)]
             for n in root.findall('node')}
    items = []
    for way in root.findall('way'):
        key = way.get('id')
        if int(key) not in TOWERS:
            continue
        points = [nodes[n.get('ref')] for n in way.findall('nd')]
        assert points[0] == points[-1]
        items.append(dict(id=key, version=way.get('version'), points=points[:-1],
                          height=float(tags(way)['height']), evidence='height',
                          tags={'building': 'office'}, tower=True))
    assert len(items) == len(TOWERS)
    return items


if __name__ == '__main__':
    Path(__file__).with_suffix('.json').write_text(json.dumps(extract(sys.argv[1]), indent=1)+'\n')
