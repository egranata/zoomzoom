extends RefCounted

# Nearest-rank percentiles, in milliseconds. Ignore invalid timestamps.
static func summary(samples:PackedFloat64Array) -> Dictionary:
	var sorted := PackedFloat64Array()
	var hitches := 0
	for sample in samples:
		if not is_finite(sample) or sample<0: continue
		sorted.append(sample)
		if sample>50.: hitches += 1
	sorted.sort()
	var n := sorted.size()
	if not n: return {}
	return {"count":n,"median":sorted[ceili(.5*n)-1],"p95":sorted[ceili(.95*n)-1],
		"p99":sorted[ceili(.99*n)-1],"worst":sorted[n-1],"hitches":hitches}
