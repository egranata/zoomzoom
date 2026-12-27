extends RefCounted

# Saved routes predate the garage. Absence of this optional record means
# use the driver's current preferences and start with a fresh trip meter.
static func capture(game) -> Dictionary:
	var car = game.car
	var options := {
		"model":car.model, "traffic":game.traffic_choice.selected,
		"pedestrians":game.walk_choice.button_pressed, "damage":car.damage_enabled,
		"unlimited":car.unlimited, "abs_enabled":car.abs_enabled,
		"traction_control":car.traction_control
	}
	return {"options":options,"fuel":car.fuel_l,"wear":car.damage,"economy":car.economy,
		"distance":game.street_map.trip_metres,"overhead":game.overhead,
		"hints":game.show_hints,"map":game.street_map.visible,"seed":game.traffic.seed_value,
		"lights":game.lighting.mode,"environment":game.conditions.snapshot()}

static func valid(state:Variant) -> bool:
	if not state is Dictionary or not state.get("options") is Dictionary: return false
	var options:Dictionary = state.options
	if options.size()!=7 or not options.get("model") is int or not options.get("traffic") is int: return false
	if options.model not in [0,1,2] or options.traffic not in [0,1,2,3]: return false
	for key in ["pedestrians","damage","unlimited","abs_enabled","traction_control"]:
		if not options.get(key) is bool: return false
	for key in ["overhead","hints","map"]:
		if not state.get(key) is bool: return false
	if not state.get("lights",0) is int or state.get("lights",0) not in [0,1,2]: return false
	if not state.get("seed") is int: return false
	if state.get("environment") is String:
		if state.environment!="clear": return false
	elif not preload("res://conditions.gd").valid(state.get("environment")): return false
	var model:Dictionary = preload("res://vehicles.gd").MODELS[options.model]
	var limits := {"fuel":model.gallons*3.78541,"wear":1.,"economy":100.,"distance":1e12}
	for key in limits:
		if not state.get(key) is float or not is_finite(state[key]) or state[key]<0 or state[key]>limits[key]: return false
	return options.damage or state.wear==0.

static func restore(game,state:Dictionary):
	game.lighting.mode = state.get("lights",0)
	game.car.fuel_l = state.fuel
	game.car.damage = state.wear
	game.car.economy = state.economy
	game.overhead = state.overhead
	game.show_hints = state.hints
	game.street_map.visible = state.map
	game.street_map.trip_metres = state.distance
	game.street_map.trip.text = "TRIP   %.2f mi"%(state.distance/1609.344)
	game.update_hints()
