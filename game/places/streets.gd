extends RefCounted

# Keep the street index separate from the fixed list of suggested drives.
# Match whole tokens so "5th Ave" never selects "125th Avenue".
const ABBREVIATIONS := {
	"ave":"avenue","st":"street","rd":"road","blvd":"boulevard","dr":"drive",
	"ln":"lane","pl":"place","ct":"court","hwy":"highway","pkwy":"parkway",
	"n":"north","s":"south","e":"east","w":"west",
	"ne":"northeast","nw":"northwest","se":"southeast","sw":"southwest"
}
const REGIONS := ["seattle","elko","missoula","montana","seattle wa","elko nv","missoula mt"]
static func too_broad(query:String) -> bool:
	var key := normalize(query)
	for suffix in REGIONS+["wa","nv","mt"]:
		if key.ends_with(" "+suffix):
			key = key.trim_suffix(" "+suffix)
			break
	return key in ABBREVIATIONS.values() or key=="way"

static var entries := []
static var by_token := {}

static func normalize(text:String) -> String:
	var words := text.to_lower().replace(","," ").replace(".","").split(" ",false)
	for i in words.size(): words[i] = ABBREVIATIONS.get(words[i],words[i])
	return " ".join(words)

static func load_index():
	if entries: return
	var rows:Array = JSON.parse_string(FileAccess.get_file_as_string("res://places/streets.json"))
	var curated := {}
	for place in preload("res://places/geo.gd").places():
		if place.has("start"): curated[place.label] = place
	for place in rows:
		var name := normalize(place.label.get_slice(",",0))
		var area := normalize(place.label.substr(place.label.find(",")+1))
		var i := entries.size()
		entries.append([name,area,curated.get(place.label,place)])
		for word in name.split(" "):
			if not by_token.has(word): by_token[word] = []
			if not by_token[word] or by_token[word][-1]!=i: by_token[word].append(i)

# A road can have a directional prefix or suffix. A city and state are
# optional, but never discard a supplied locality or a house number.
static func lookup(query:String,allow_partial:=true) -> Array:
	var key := normalize(query)
	if key.length()<3 or key in REGIONS: return []
	# A road type alone can otherwise produce thousands of menu rows.
	if too_broad(key): return []
	load_index()
	var exact := []
	var partial := []
	for i in by_token.get(key.get_slice(" ",0),[]):
		var record:Array = entries[i]
		var road:String = record[0]
		var area:String = record[1]
		var street := key
		for suffix in [area,area.get_slice(" ",0),area.get_slice(" ",1)]:
			if suffix and key.ends_with(" "+suffix):
				street = key.trim_suffix(" "+suffix)
				break
		if street==road: exact.append(record[2])
		elif allow_partial and " "+street+" " in " "+road+" ":
			partial.append(record[2])
	return exact if exact else partial
