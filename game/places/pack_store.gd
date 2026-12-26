extends "res://trip_store.gd"

# Serialize scans and edits with the same writer as downloads and GPS pins.
# A scan sees one coherent set of files, reservations and index entries.
func inventory() -> Dictionary:
	return _scan(false)

func verify() -> Dictionary:
	return _scan(true)

func _scan(check_hashes:bool) -> Dictionary:
	writer.lock()
	var result := _inspect(check_hashes)
	writer.unlock()
	return result

func _revision(entry:Dictionary) -> String:
	return JSON.stringify(entry,"",true,true).sha256_text()

func _files() -> Dictionary:
	var files := _inventory()
	var dir := DirAccess.open(ROOT)
	if not dir: return {}
	for sha in files.keys():
		if dir.is_link(sha+".bin"):
			files.erase(sha)
	return files

func _inspect(check_hashes:bool) -> Dictionary:
	var result := {"ok":false,"message":"Cannot read the offline map index. No changes made.",
		"cleanup_revision":"","disk":0,"used":0,"protected_bytes":0,"reclaimable":0,"entries":[]}
	var data := state()
	if not data: return result
	var files := _files()
	var owners := {}
	var bad := {}
	for slot in ["current","previous","saved"]:
		for entry in data[slot].values():
			for sha in entry.objects:
				if check_hashes and not owners.has(sha) and files.has(sha):
					if FileAccess.get_sha256(ROOT+sha+".bin")!=sha: bad[sha] = true
				owners[sha] = owners.get(sha,0)+1
	for held in reservations.values():
		for sha in held: owners[sha] = owners.get(sha,0)+1
	var damaged := 0
	for slot in ["current","previous","saved"]:
		for key in data[slot]:
			var entry:Dictionary = data[slot][key]
			var missing := 0
			var exclusive := 0
			for sha in entry.objects:
				if files.get(sha,-1)!=entry.objects[sha] or bad.has(sha): missing += 1
				if owners[sha]==1: exclusive += int(files.get(sha,0))
			if missing: damaged += 1
			result.entries.append({"slot":slot,"key":key,"title":entry.title,"revision":_revision(entry),
				"size":_size(entry.objects),"exclusive":exclusive,"missing":missing})
	result.used = _size(files)
	for sha in owners: files.erase(sha)
	result.reclaimable = _size(files)
	result.protected_bytes = result.used-result.reclaimable
	result.cleanup_revision = _revision(files)
	result.disk = int(data.disk)
	result.ok = true
	result.message = "Verified all pinned files." if check_hashes else "Verify files to check their contents."
	if damaged==1: result.message = "One entry has missing or damaged files."
	elif damaged: result.message = "Missing or damaged files affect %d entries."%damaged
	elif result.entries.is_empty(): result.message = "No offline packs or saved trips."
	return result

func clear_unused(expected_revision:="") -> Dictionary:
	writer.lock()
	var result := _clear_unused(expected_revision)
	writer.unlock()
	return result

func _clear_unused(expected_revision:String) -> Dictionary:
	var data := state()
	if not data: return _result(false,"Cannot read the offline map index. No changes made.")
	var keep := _pins(data)
	for held in reservations.values(): keep.merge(held)
	var files := _files()
	for sha in keep: files.erase(sha)
	# A second click only authorizes removal of the set first displayed.
	if expected_revision and expected_revision!=_revision(files):
		return _result(false,"Unused scenery changed. Review the new total and confirm again.")
	var removed := 0
	var failures := 0
	for sha in files:
		if DirAccess.remove_absolute(ProjectSettings.globalize_path(ROOT+sha+".bin"))==OK:
			removed += int(files[sha])
		else: failures += 1
	var message := "Freed %s. Pinned files are protected."%String.humanize_size(removed)
	if failures: message += " Could not remove %d files."%failures
	return _result(failures==0,message,removed)

func release_entry(slot:String,key:String,expected:Dictionary) -> Dictionary:
	writer.lock()
	var result := _release_entry(slot,key,expected)
	writer.unlock()
	return result

func _release_entry(slot:String,key:String,expected:Dictionary) -> Dictionary:
	if slot not in ["previous","saved"]: return _result(false,"Manage current pins in Offline maps.")
	var data := state()
	if not data: return _result(false,"Cannot read the offline map index. No changes made.")
	var entry:Dictionary = data[slot].get(key,{})
	if not entry or expected.get("slot")!=slot or expected.get("key")!=key or expected.get("revision")!=_revision(entry):
		return _result(false,"The selection changed. Choose an entry again.")
	data[slot].erase(key)
	if not _save(data): return _result(false,"Could not update the offline map index.")
	return _result(true,"Saved trip removed." if slot=="saved" else "Previous pack released.")
