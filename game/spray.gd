extends Node3D

# World-space droplets inherit part of the tire velocity. Reuse a small
# set of emitters across nearby cars and clear old drops on origin shifts.
var plumes := []
var origin := Vector3.INF
var mist := StandardMaterial3D.new()

func _exit_tree():
	RenderingServer.global_shader_parameter_set("road_wetness",0.)

func _ready():
	process_mode = Node.PROCESS_MODE_PAUSABLE
	mist.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mist.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mist.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mist.billboard_keep_scale = true
	mist.vertex_color_use_as_albedo = true
	var texture := GradientTexture2D.new()
	texture.width = 32
	texture.height = 32
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(.5,.5)
	texture.fill_to = Vector2(1.,.5)
	texture.gradient = Gradient.new()
	texture.gradient.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0)])
	mist.albedo_texture = texture
	var quad := QuadMesh.new()
	quad.size = Vector2(.85,.48)
	quad.material = mist
	for i in 10:
		var emitter := CPUParticles3D.new()
		emitter.emitting = false
		emitter.local_coords = false
		emitter.amount = 40
		emitter.lifetime = .36
		emitter.mesh = quad
		emitter.gravity = Vector3.DOWN*9.
		emitter.spread = 26.
		emitter.color_ramp = Gradient.new()
		emitter.color_ramp.colors = PackedColorArray([Color("ccddff80"),Color("ccddff00")])
		add_child(emitter)
		plumes.append(emitter)

func sync(game):
	if origin!=game.car.map_origin:
		origin = game.car.map_origin
		for emitter in plumes:
			if emitter.emitting:
				emitter.restart()
				emitter.emitting = false
	var wet:float = game.car.wetness
	mist.albedo_color = Color(1,1,1,wet*.34)
	var used := 0
	if wet>.08:
		var car = game.car
		if car.surface!="air" and absf(car.speed_mps)>5.:
			emit_pair(used,car.position,-car.basis.z*signf(car.speed_mps),absf(car.speed_mps))
			used += 2
		if game.traffic:
			for other in game.traffic.cars:
				if used>=10: break
				if other.speed>5. and other.at.distance_to(car.map_position)<48.:
					emit_pair(used,other.at-origin,other.axis(),other.speed)
					used += 2
	for i in range(used,plumes.size()): plumes[i].emitting = false

func emit_pair(index:int,at:Vector3,forward:Vector3,speed:float):
	for i in 2:
		var emitter:CPUParticles3D = plumes[index+i]
		var side := forward.cross(Vector3.UP)*(-1 if i==0 else 1)
		emitter.position = at-forward*1.68+side*.79-Vector3.UP*.41
		var velocity := forward*speed*.54+side*.7+Vector3.UP*2.
		emitter.direction = velocity.normalized()
		emitter.initial_velocity_min = velocity.length()*.65
		emitter.initial_velocity_max = velocity.length()
		emitter.emitting = true
