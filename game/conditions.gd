extends RefCounted

const RATES = [0,1,10,60,600]
var hour := 14.
var rate := 1
var latitude := 46.
var daylight := 1.
var sun:DirectionalLight3D
var sky:ShaderMaterial
var env:Environment
var mapped := false
var clock:Label

func setup(game,light:DirectionalLight3D,environment:Environment):
	sun = light
	env = environment
	mapped = game.district!=null
	if mapped: latitude = game.district.data.origin.get("lat",46.)
	sky = ShaderMaterial.new()
	sky.shader = preload("res://daylight.gdshader")
	sky.set_shader_parameter("clouds",preload("res://art/clouds.hdr"))
	env.sky.sky_material = sky
	rate = game.travel.get("rate",1)
	set_hour(game.travel.get("hour",14))

func set_hour(value:float):
	if not is_finite(value): return
	hour = fposmod(value,24.)
	if hour>=24.: hour = 0.
	update()

func advance(dt:float):
	if dt<=0. or not is_finite(dt): return
	set_hour(hour+fmod(dt,86400.)*rate/3600.)

func snapshot() -> Dictionary:
	return {"hour":hour,"rate":rate}

static func valid(data:Variant) -> bool:
	return data is Dictionary and data.get("hour") is float and is_finite(data.hour) and data.hour>=0 and data.hour<24 and data.get("rate") is int and data.rate in RATES

func restore(data:Dictionary):
	rate = data.rate
	set_hour(data.hour)

func update():
	# Local solar time at equinox. East is +X and north is -Z.
	var angle := (hour-12.)*TAU/24.
	var lat := deg_to_rad(latitude)
	var direction := Vector3(-sin(angle),cos(angle)*cos(lat),cos(angle)*sin(lat))
	daylight = smoothstep(-.12,.22,direction.y)
	if not sun: return
	var dusk := smoothstep(.0,.35,direction.y)
	sun.basis = Basis.looking_at(-direction,Vector3.BACK if absf(direction.y)>.99 else Vector3.UP)
	sun.light_energy = 1.12*smoothstep(-.015,.18,direction.y)
	sun.light_color = Color("ff9958").lerp(Color("fff1dc"),dusk)
	env.ambient_light_color = Color("708cbd").lerp(Color("c9dcff"),daylight)
	env.ambient_light_energy = lerpf(.18,.46 if mapped else .55,daylight)
	env.fog_light_color = Color("182b49").lerp(Color("ffae79").lerp(Color("bdd3df"),dusk),daylight)
	sky.set_shader_parameter("solar",direction)
	sky.set_shader_parameter("day",daylight)
	if clock:
		clock.text = "%02d:%02d"%[floori(hour),floori(hour*60.)%60]

func controls(host:Container,save:Callable):
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation",12)
	host.add_child(row)
	var title := Label.new()
	title.text = "Local time"
	row.add_child(title)
	var hours := OptionButton.new()
	hours.name = "Hour"
	for i in 24: hours.add_item("%02d:00"%i)
	hours.select(floori(hour))
	hours.item_selected.connect(func(i): set_hour(i); save.call("hour",i))
	row.add_child(hours)
	row.visibility_changed.connect(func():
		if row.is_visible_in_tree(): hours.select(floori(hour)))
	var speed := OptionButton.new()
	speed.name = "Rate"
	for text in ["Frozen","Real time","10×","60×","600×"]: speed.add_item(text)
	speed.select(RATES.find(rate))
	speed.item_selected.connect(func(i): rate = RATES[i]; save.call("rate",rate))
	row.add_child(speed)
