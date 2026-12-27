extends RefCounted

const NAMES = ["Clear","Overcast","Rain"]
const BLEND := 16.
var seed_value := 731
var changing := false
var target := 0
var age := 0.
var step := 0
var rain := 0.
var cloud := 0.
var start_rain := 0.
var start_cloud := 0.
var wetness := 0.
var wind_time := 0.

func setup(options:Dictionary):
	seed_value = options.get("weather_seed",731)
	changing = options.get("changing",false)
	set_target(options.get("weather",0))
	age = BLEND
	blend()
	set_target(target)
	wetness = rain
	step = 0
	wind_time = 0.

func set_target(index:int):
	if index<0 or index>=NAMES.size(): return
	start_rain = rain
	start_cloud = cloud
	target = index
	age = 0.

func blend():
	var f := smoothstep(0.,BLEND,age)
	rain = lerpf(start_rain,1. if target==2 else 0.,f)
	cloud = lerpf(start_cloud,[0.,.77,1.][target],f)

func advance(dt:float):
	if not is_finite(dt) or dt<=0 or dt>86400.: return
	# The weather progresses with driving time, independently of the sun.
	wind_time = fposmod(wind_time+dt,600.)
	# A thin surface film accumulates faster than it dries. Split exactly
	# at target changes so replay and resume agree across long steps.
	while dt>0.:
		var span := minf(dt,90.-age) if changing else dt
		if age<BLEND: span = minf(span,minf(.25,BLEND-age))
		var before := rain
		age += span
		blend()
		wetness = clampf(wetness+span*((before+rain)*.035-.01),0.,1.)
		dt -= span
		if changing and age>=90.:
			step += 1
			set_target((target+1+int(hash(Vector2i(seed_value,step))&1))%3)
		elif not changing: age = minf(age,BLEND)

func snapshot() -> Dictionary:
	return {"seed":seed_value,"changing":changing,"target":target,"age":age,"step":step,
		"from_rain":start_rain,"from_cloud":start_cloud,"wind_time":wind_time,"wetness":wetness}

static func valid(data:Variant) -> bool:
	if not data is Dictionary or not data.get("changing") is bool: return false
	for key in ["target","step","seed"]:
		if not data.get(key) is int or data[key]<0: return false
	if data.target>2 or data.seed>999999 or data.step>2147483647: return false
	for key in ["from_rain","from_cloud","age","wind_time"]:
		if not data.get(key) is float or not is_finite(data[key]) or data[key]<0.: return false
	var film = data.get("wetness",0.)
	if not film is float or not is_finite(film) or film<0. or film>1.: return false
	return data.from_rain<=1. and data.from_cloud<=1. and data.age<90. and data.wind_time<600.

func restore(data:Dictionary):
	seed_value = data.seed
	changing = data.changing
	target = data.target
	age = data.age
	step = data.step
	start_rain = data.from_rain
	start_cloud = data.from_cloud
	wind_time = data.wind_time
	blend()
	wetness = data.get("wetness",rain)

func controls(row:Container,save:Callable):
	var choice := OptionButton.new()
	choice.name = "Weather"
	for text in NAMES: choice.add_item(text)
	choice.select(target)
	choice.item_selected.connect(func(i): set_target(i); save.call("weather",i))
	row.add_child(choice)
	row.visibility_changed.connect(func():
		if row.is_visible_in_tree(): choice.select(target))
	var cycle := CheckButton.new()
	cycle.name = "Changing"
	cycle.text = "Changing"
	cycle.button_pressed = changing
	cycle.toggled.connect(func(value): changing = value; save.call("changing",value))
	row.add_child(cycle)
	var seed_box := SpinBox.new()
	seed_box.name = "Seed"
	seed_box.prefix = "Seed"
	seed_box.max_value = 999999
	seed_box.value = seed_value
	seed_box.custom_minimum_size.x = 164
	seed_box.value_changed.connect(func(value): seed_value = int(value); save.call("weather_seed",seed_value))
	row.add_child(seed_box)
