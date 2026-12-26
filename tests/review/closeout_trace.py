"""Read existing I-80 JSON telemetry, without launching or modifying the game."""
import json
import math
import sys
from pathlib import Path


def read(folder, name):
    lines = (folder / f"{name}.log").read_text().splitlines()
    result, = [json.loads(s[7:]) for s in lines if s.startswith("RESULT ")]
    return result


def audit(folder):
    cold, warm, offline = [read(folder, name) for name in ("cold", "warm", "offline")]
    for run in (cold, warm, offline):
        print(run["ticks"], run["distance"], run["step"], run["worst"],
              run["wheel_misses"], run["dirt_ticks"], run["attempts"],
              run["stream"]["failed"], len(run["landmarks"]))
        assert run["landmarks"] == cold["landmarks"]
        assert len(run["samples"]) == len(cold["samples"])
    print("Cold == warm samples", cold["samples"] == warm["samples"])
    base = cold["samples"]
    pairs = list(zip(base, offline["samples"]))
    delta = [i for i, (a, b) in enumerate(pairs) if a != b]
    print("Changed samples", len(delta), "/", len(pairs))
    if not delta:
        return
    print("First sample", 60*delta[0], pairs[delta[0]])
    for idx in [0, 1, 2, 3]:
        first = next((i for i in delta if pairs[i][0][idx] != pairs[i][1][idx]), None)
        print("First change", idx, None if first is None else first * 60)
    # Decompose displacement using the central tangent on either side
    # of each cold sample. Traces have a one-second recording interval.
    offsets = []
    for i, (a, b) in enumerate(pairs):
        v = complex(*base[min(i+1, len(pairs)-1)][:2])-complex(*base[max(i-1, 0)][:2])
        diff = complex(*b[:2])-complex(*a[:2])
        aligned = diff * v.conjugate()/abs(v) if v else diff
        offsets.append((abs(diff), abs(aligned.real), abs(aligned.imag),
                        abs(a[2]-b[2]), abs(a[3]-b[3]), math.dist(a[:3], b[:3])))
    for key, values in zip(("plan", "along", "lateral", "elevation", "speed", "3D"),
                           zip(*offsets)):
        m = max(values)
        t = values.index(m)
        print(key, "peak", round(m, 8), "tick", t*60, "cold", base[t])
    print("Final sample", pairs[-1])
    print("Residency differences", [(a, b) for a, b in zip(cold["residency"], offline["residency"]) if a != b])


if __name__ == "__main__":
    audit(Path(sys.argv[1]))
