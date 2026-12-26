"""Offline index policy and reproducibility checks. Run with python3 tests/streets.py."""
import json
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'tools'))
import streets


def way(start=(25, 50), end=(75, 50), key='a', name='A Street', **tags):
    return dict(id=key, name=name, points=[start, end], width=5., forward=1, backward=1,
                tags={'highway': 'residential', **tags})


class StreetIndex(unittest.TestCase):
    def test_rebuild(self):
        raw = streets.OUTPUT.read_text(encoding='utf-8')
        self.assertEqual(streets.encode(streets.build()), raw)
        places = json.loads(raw)
        labels = {p['label'].casefold() for p in places}
        self.assertEqual(len(places), len(labels))
        self.assertEqual(len(places), len({(p['lat'], p['lon']) for p in places}))
        for example in ['Brooks Street, Missoula, MT', 'Saddle Mountain Road, Montana',
                        'Commercial Street, Elko, NV', '5th Avenue, Seattle, WA']:
            self.assertIn(example.casefold(), labels)

    def test_access(self):
        for tags in [{'access': 'private'}, {'motor_vehicle': 'no'}, {'motorcar': 'customers'},
                     {'vehicle': 'permit'}, {'tunnel': 'yes'}, {'highway': 'service'},
                     {'surface': 'unpaved'}, {'junction': 'roundabout'}]:
            self.assertFalse(streets.eligible(way(**tags)), tags)
        self.assertTrue(streets.eligible(way(access='permissive')))

    def test_crossing(self):
        # The same name occurs twice. A driveway crosses the preferred segment.
        crossing = way((50, 20), (50, 80), 'b', '', highway='service')
        alternative = way((30, 110), (70, 110), 'c', 'A STREET')
        self.assertEqual(streets.select([(0, 0)], [way(), alternative]), [('A Street', 50., 50.)])
        self.assertEqual(streets.select([(0, 0)], [way(), alternative, crossing]),
                         [('A STREET', 50., 110.)])

    def test_edges(self):
        self.assertEqual(streets.select([(0, 0)], [way((9, 20), (9, 80))]), [])
        self.assertEqual(streets.select([(0, 0)], [way((45, 50), (60, 50))]), [])
        self.assertEqual(streets.select([(-1, -1)], [way((-60, -50), (-40, -50))]),
                         [('A Street', -50., -50.)])


if __name__ == '__main__':
    unittest.main()
