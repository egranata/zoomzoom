extends Node3D

# One player pair and a bounded pool of lamps at the actual streamed poles.
var beams:Array[SpotLight3D] = []
var pools:Array[OmniLight3D] = []
var enabled := false
var next_refresh := 0.
var last := Vector3.INF
var origin := Vector3.INF
var mode := 0

func setup(game):
	mode = game.travel.get("lights",0)
	for side in [-1,1]:
		var beam := SpotLight3D.new()
		beam.position = Vector3(side*.57,.12,-2.21)
		beam.rotation_degrees = Vector3(-6,-side*4,0)
		beam.spot_range = 82.
		beam.spot_angle = 25.
		beam.spot_attenuation = 1.45
		beam.spot_angle_attenuation = 2.
		beam.light_energy = 24.
		beam.light_color = Color("fff1d8")
		game.car.add_child(beam)
		beams.append(beam)
	if game.district and not game.live:
		for i in 12:
			var light := OmniLight3D.new()
			light.visible = false
			light.light_color = Color("ffcf94")
			light.omni_range = 24.
			light.omni_attenuation = 1.15
			light.light_energy = 9.
			var glow := MeshInstance3D.new()
			var mesh := SphereMesh.new()
			mesh.radius = .23
			mesh.height = .26
			var mat := StandardMaterial3D.new()
			mat.emission_enabled = true
			mat.emission = light.light_color
			mat.emission_energy_multiplier = 5.
			mesh.material = mat
			glow.mesh = mesh
			light.add_child(glow)
			add_child(light)
			pools.append(light)
	update(game,0.)

func update(game,dt:float):
	var darkness:float = 1.-game.conditions.daylight
	var automatic:bool = darkness>.38 or game.conditions.weather.rain>.18
	enabled = mode==1 or (mode==0 and automatic)
	for beam in beams: beam.visible = enabled
	game.compact.lit = enabled
	RenderingServer.global_shader_parameter_set("night",darkness)
	RenderingServer.global_shader_parameter_set("auto_lamps",float(automatic))
	game.conditions.clock.text = game.conditions.clock.text.get_slice("   /   ",0)+ "   /   "+["Auto","On","Off"][mode]+(" • Lights" if enabled else "")
	visible = darkness>.03
	if not visible or not pools: return
	for light in pools: light.light_energy = 9.*darkness
	next_refresh -= dt
	var at:Vector3 = game.car.map_position
	if next_refresh>0 and origin==game.car.map_origin and last.distance_squared_to(at)<144: return
	next_refresh = .4
	origin = game.car.map_origin
	last = at
	var near := []
	for p:Vector3 in game.district.roads.lamp_heads.values():
		if at.distance_squared_to(p)<150.*150.: near.append(p)
	near.sort_custom(func(a,b):return at.distance_squared_to(a)<at.distance_squared_to(b))
	for i in pools.size():
		pools[i].visible = i<near.size()
		if i<near.size(): pools[i].position = near[i]-game.car.map_origin

func _exit_tree():
	RenderingServer.global_shader_parameter_set("night",0.)
	RenderingServer.global_shader_parameter_set("auto_lamps",0.)
