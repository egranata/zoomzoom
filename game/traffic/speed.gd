extends RefCounted

const SPEEDS := {"motorway":60,"motorway_link":30,"trunk":35,"trunk_link":25,"primary":30,
	"primary_link":20,"secondary":25,"secondary_link":20,"tertiary":25,"tertiary_link":20,
	"minor":20,"residential":20,"unclassified":20,"living_street":10}
const MPH := .44704

static func limit(tags:Dictionary,direction:String) -> float:
	var speed := str(tags.get("maxspeed:"+direction,tags.get("maxspeed",""))).strip_edges().to_lower()
	var value := speed.get_slice(" ",0)
	if value.is_valid_float() and value.to_float()>0:
		return clampf(value.to_float()*(MPH if speed.ends_with("mph") else 1./3.6),1.,38.)
	return SPEEDS.get(tags.get("highway"),15)*MPH
