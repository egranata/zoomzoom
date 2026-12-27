extends RefCounted

# Keep command-file symbols independent of the physical keyboard.
const DEFAULTS := {"W":KEY_W,"S":KEY_S,"A":KEY_A,"D":KEY_D,"X":KEY_SPACE,"R":KEY_R,
	"Q":KEY_Q,"E":KEY_E,"F":KEY_F,"C":KEY_C,"L":KEY_L,"M":KEY_M,
	"G":KEY_G,"B":KEY_B,"H":KEY_H,"T":KEY_T,"Hints":KEY_F1,"Quality":KEY_F2,"P":KEY_ESCAPE}
const NAMES := {"W":"Accelerate","S":"Brake / reverse","A":"Left","D":"Right","X":"Handbrake",
	"R":"Reset","Q":"Left signal","E":"Right signal","F":"Cruise / fill","C":"View","L":"Lights",
	"M":"Map","G":"GPS","B":"Return","H":"Repair","T":"Tow","Hints":"Hints","Quality":"Detail","P":"Pause"}

static func allowed(code:int) -> bool:
	return (code>=KEY_A and code<=KEY_Z) or (code>=KEY_0 and code<=KEY_9) or (code>=KEY_F1 and code<=KEY_F12) or code==KEY_SPACE

static func validate(source:Dictionary) -> Dictionary:
	var result := DEFAULTS.duplicate()
	for key in DEFAULTS:
		var code = source.get(key,DEFAULTS[key])
		if typeof(code) not in [TYPE_INT,TYPE_FLOAT] or int(code)!=code: return DEFAULTS.duplicate()
		if not allowed(code) and not (key=="P" and code==KEY_ESCAPE): return DEFAULTS.duplicate()
		result[key] = int(code)
	var used := {}
	for code in result.values():
		if used.has(code): return DEFAULTS.duplicate()
		used[code] = true
	return result

static func title(code:int) -> String:
	return "Esc" if code==KEY_ESCAPE else OS.get_keycode_string(code)
