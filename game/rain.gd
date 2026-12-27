extends MultiMeshInstance3D
var shader := ShaderMaterial.new()

func _ready():
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ignore_occlusion_culling = true
	custom_aabb = AABB(Vector3.ONE*-30,Vector3.ONE*60)
	shader.shader = preload("res://rain.gdshader")
	var quad := QuadMesh.new()
	quad.size = Vector2(.021,.43)
	quad.material = shader
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = quad
	multimesh.instance_count = 12500
	var rng := RandomNumberGenerator.new()
	rng.seed = 740
	for i in multimesh.instance_count:
		var point := Vector3(rng.randf(),rng.randf(),rng.randf())*40.
		multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY,point))
	visible = false

func sync(camera:Camera3D,weather,origin:Vector3):
	visible = weather.rain>.002
	if not visible: return
	position = camera.position
	shader.set_shader_parameter("chart_shift",origin.posmod(40.))
	shader.set_shader_parameter("speed_time",weather.wind_time)
	shader.set_shader_parameter("strength",weather.rain)
