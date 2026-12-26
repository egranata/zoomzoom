"""Trace compiled loose ramp ends back to way membership in the pinned PBFs."""
from collections import defaultdict
from hashlib import sha256
from pathlib import Path
import argparse
import os
import shutil
import subprocess
import xml.etree.ElementTree as ET

from coverage_audit import candidate
from streets import regions

ROOT = Path(__file__).resolve().parents[1]
SOURCES = {
    'Seattle': ('washington-latest.osm.pbf', 'b578869a9d18aac49f3984b465448646c7b9dfe684714839585cb2ab59590fed'),
    'Montana': ('montana-latest.osm.pbf', 'e4867f9b25f8f7b06c96ec97b9070e25313ca46498a3c57160aa81034ea6caf1'),
}
# Mercer ramps already existed in the M4.5 baseline.
MERCER = {'22768206', '22768212'}


def loose(ways):
    graph = defaultdict(set)
    ramps = []
    for road in ways.values():
        if not candidate(road):
            continue
        nodes = road['nodes']
        for a, b in zip(nodes, nodes[1:]):
            if a != b:
                graph[a].add(b)
                graph[b].add(a)
        if road['tags']['highway'].endswith('_link'):
            ramps.extend((road['id'], n) for n in (nodes[0], nodes[-1]))
    return {(way, node) for way, node in ramps if len(graph[node]) == 1}


def parents(region, nodes, cache):
    filename, expected = SOURCES[region]
    path = cache / filename
    if sha256(path.read_bytes()).hexdigest() != expected:
        raise ValueError(f'Review changed source {path}')
    exe = shutil.which('osmium') or ROOT/'.deps/usr/bin/osmium'
    env = os.environ.copy()
    if isinstance(exe, Path):
        env['LD_LIBRARY_PATH'] = str(ROOT/'.deps/usr/lib64')
    data = subprocess.check_output([exe, 'getparents', path, *sorted('n'+n for n in nodes),
                                    '-f', 'osm'], env=env)
    found = defaultdict(dict)
    for way in ET.fromstring(data).findall('way'):
        tags = {t.get('k'): t.get('v') for t in way.findall('tag')}
        if 'highway' not in tags:
            continue
        for ref in way.findall('nd'):
            if ref.get('ref') in nodes:
                found[ref.get('ref')][way.get('id')] = tags
    return found


def trace(region, cells, roads, cache):
    # Reproduce the old importer policy, then compare actual current node degrees.
    before = {k: r for k, r in roads.items() if not r.get('edge_fill') and
              (k in MERCER or r['tags'].get('tunnel','no')=='no')}
    starts, remaining = loose(before), loose(roads)
    if remaining - starts:
        raise ValueError(f'Review new loose ends {remaining - starts}')
    raw = parents(region, {n for _, n in starts}, cache)
    for way, node in sorted(starts):
        if way not in raw[node]:
            raise ValueError(f'Unmatched source {way} {node}')
        other = {k: t for k, t in raw[node].items() if k != way}
        if len(other) > 1:
            # One highway ramp also meets a service road at the coverage edge.
            other = {k: t for k, t in other.items() if t['highway'].endswith('_link')}
        if len(other) != 1:
            raise ValueError(f'Review branch at {node}: {other}')
        peer, tags = next(iter(other.items()))
        r = roads[way]
        x, z = r['points'][r['nodes'].index(node)]
        if not candidate({'tags':tags}):
            kind = 'restricted'
        elif roads.get(peer,{}).get('edge_fill') or (x//250,z//250) not in cells:
            kind = 'outside original cells'
        elif tags.get('tunnel') == 'yes':
            kind = 'tunnel'
        elif tags.get('tunnel') == 'building_passage':
            kind = 'building passage'
        else:
            raise ValueError(f'Unclassified {peer} at {node}')
        state = 'unjoined' if (way, node) in remaining else 'joined'
        if state=='joined' and (peer not in roads or node not in roads[peer]['nodes']):
            raise ValueError(f'Unexpected join at {node}')
        yield region, way, node, peer, kind, state


def table(cache):
    groups = defaultdict(dict)
    cells = defaultdict(set)
    for name, _, area, roads in regions():
        region = 'Seattle' if name.startswith('Seattle') else ('Elko' if name.startswith('Elko') else 'Montana')
        groups[region].update((r['id'], r) for r in roads)
        cells[region].update(map(tuple, area))
    if loose(groups['Elko']):
        raise ValueError('Review new Elko ends')
    rows = [r for name in SOURCES for r in trace(name, cells[name], groups[name], cache)]
    if len(rows) != 42 or len({r[1] for r in rows}) != 41:
        raise ValueError('M4.5 ramp baseline changed')
    return '\n'.join('| ' + ' | '.join(row) + ' |' for row in rows)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--cache', type=Path, default=ROOT/'.deps/geo')
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    output = table(args.cache)
    if args.check and output not in (ROOT/'reports/ramp-review.md').read_text():
        raise ValueError('Refresh ramp review table')
    print(output)
