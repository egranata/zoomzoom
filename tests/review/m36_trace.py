"""Adversarial Elko comparison checks with synthetic, disposable telemetry."""
from copy import deepcopy
import hashlib
import json
import math
from pathlib import Path
import sys
import tempfile
from types import SimpleNamespace
from unittest.mock import patch
from urllib.request import urlopen

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'elko'))
import roundtrip as trip


def expect_failure(operation, message):
    try:
        operation()
    except AssertionError as exc:
        assert exc.args == (message,), (exc.args, message)
    else:
        raise AssertionError(('incorrectly accepted', message))


samples = [[1., 2., 3., 4.], [5., 6., 7., 8.], [9., 10., 11., 12.]]
signs = {'Stop_1': '(1, 2, 3)'}
reference = samples, signs
trip.compare_trace(reference, deepcopy(reference), 'warm')
for rows in [samples[:-1], samples + [samples[-1]]]:
    expect_failure(lambda: trip.compare_trace(reference, (rows, signs), 'offline'),
                   ('offline', 'sample count', 3, len(rows)))
for altered in [{}, {'Stop_1': '(1, 2, 4)'}]:
    expect_failure(lambda: trip.compare_trace(reference, (samples, altered), 'warm'),
                   ('warm', 'landmarks changed'))


def check_run(mode, index):
    changed = deepcopy(samples)
    changed[index][3] = math.nextafter(samples[index][3], math.inf)
    if index < 2:
        changed[2][0] = -999.
    order = []

    def simulate(command, **kwargs):
        current = ['cold', 'warm', 'offline'][len(order)]
        order.append(current)
        cold = current == 'cold'
        if cold:
            port = command[command.index('--origin-port') + 1]
            with urlopen(f'http://127.0.0.1:{port}/elko/catalog.json', timeout=5) as response:
                payload = response.read()
            (home / (hashlib.sha256(payload).hexdigest() + '.bin')).write_bytes(payload)
        summary = dict(attempts=int(cold), stream=dict(retired=1, bytes=len(payload) if cold else 0),
                       landmarks=signs, samples=changed if current == mode else samples)
        return SimpleNamespace(stdout='RESULT ' + json.dumps(summary), returncode=0)

    with tempfile.TemporaryDirectory() as folder, patch.object(trip, 'itinerary', return_value={}), \
         patch.object(trip, 'crossings', return_value=[]), patch.object(trip, 'pin'), \
         patch.object(trip.subprocess, 'run', side_effect=simulate):
        home = Path(folder)
        expect_failure(lambda: trip.run(home, [], home),
                       (mode, 'first mismatch at tick', index * 60, samples[index], changed[index]))
        assert order == ['cold', 'warm', 'offline']
        for name in order:
            data = json.loads((home / (name + '.log')).read_text()[7:])
            assert data['samples'] == (changed if name == mode else samples)


for mode, index in [('warm', 0), ('warm', 1), ('offline', 2)]:
    check_run(mode, index)
print('Trace diagnostics and deferred comparison passed')
