extends Control

const Models = preload("res://vehicles.gd").MODELS
var menu
var job = null
var settings := {}
var notice:Label

func setup(host):
	menu = host
	position.x = -315
	settings = menu.options.duplicate()
	menu.label(self,"GARAGE     /     SELECT A CAR",Vector2(58,35),21,menu.MINT)
	for i in Models.size():
		var car:Dictionary = Models[i]
		var card := Panel.new()
		card.position = Vector2(56+396*i,89)
		card.size = Vector2(376,378)
		card.add_theme_stylebox_override("panel",menu.style(Color("173441")))
		add_child(card)
		preview(card,i)
		menu.label(card,car.title,Vector2(21,14),22,menu.WHITE)
		var detail := "%s   ·   %d kW   ·   %d kg\n0–60 in %.1f s    /    %d mph\n%d mm clearance    /    Wet grip %.2f\n%d gal    /    %d mpg    /    ~%d mi" % [
			car.drive,car.kw,car.kg,car.seconds,car.mph,roundi(car.clearance*1000),car.wet,car.gallons,car.mpg,car.mpg*car.gallons]
		menu.label(card,detail,Vector2(21,193),17,menu.MUTED)
		var pick:Button = menu.button(card,"Select"+str(i),"Selected" if i==settings.model else "Choose",Vector2(20,315),Vector2(336,45))
		pick.add_theme_stylebox_override("normal",menu.style(Color("166556" if i==settings.model else "264954")))
		pick.pressed.connect(select.bind(i))
	toggle("abs_enabled","ABS",56,485)
	toggle("traction_control","Traction control",180,485)
	toggle("damage","Damage",695,485)
	toggle("unlimited","Unlimited gas",435,485)
	menu.label(self,"Start tank",Vector2(895,494),16,menu.MUTED)
	var tank := SpinBox.new()
	tank.name = "Tank"
	tank.position = Vector2(1006,485)
	tank.size = Vector2(174,40)
	tank.suffix = "%"
	tank.value = settings.tank
	tank.value_changed.connect(func(value): settings.tank = int(value))
	add_child(tank)
	for i in 3:
		var channel:String = ["engine","road","ambient"][i]
		var x := 56+i*396
		menu.label(self,channel.capitalize()+" volume",Vector2(x,567),16,menu.MUTED)
		var slider := HSlider.new()
		slider.name = channel
		slider.position = Vector2(x+148,561)
		slider.size = Vector2(212,36)
		slider.value = settings[channel]
		slider.value_changed.connect(func(value): settings[channel] = int(value))
		add_child(slider)
	notice = menu.label(self,"Choose a car to apply these settings.",Vector2(56,646),16,menu.MUTED)
	var trial:Button = menu.button(self,"Blind","Blind test on track",Vector2(720,632),Vector2(288,45))
	trial.tooltip_text = "Drive an unidentified car. Pause to reveal it. Garage changes are temporary."
	trial.pressed.connect(func():
		if menu.planner!=self: return
		menu.options = settings.duplicate()
		menu.options.blind = true
		menu.launch(-1))
	menu.button(self,"Cancel","Cancel",Vector2(1040,632),Vector2(184,45)).pressed.connect(leave)

func toggle(key:String,title:String,x:int,y:int):
	var control := CheckButton.new()
	control.name = key
	control.text = title
	control.position = Vector2(x,y)
	control.button_pressed = settings[key]
	control.toggled.connect(func(value): settings[key] = value)
	add_child(control)

func select(index:int):
	if menu.planner!=self: return
	settings.model = index
	var state:Dictionary = menu.Geo.prefs()
	state.options = settings
	if not menu.Geo.save(state):
		notice.text = "Could not save garage settings."
		return
	menu.options = settings
	menu.garage_button.text = "Garage   /   "+Models[index].title
	leave()

func leave():
	if menu.planner==self: menu.back()

func preview(card:Panel,index:int):
	var viewport := SubViewport.new()
	viewport.size = Vector2i(720,280)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	card.add_child(viewport)
	var mesh := preload("res://compact.gd").new()
	mesh.model = index
	viewport.add_child(mesh)
	var camera := Camera3D.new()
	camera.fov = 30
	viewport.add_child(camera)
	camera.position = Vector3(4,2.3,3.6)
	camera.look_at(Vector3.DOWN*.12)
	for angle in [Vector3(-38,40,0),Vector3(-30,-135,0)]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = angle
		viewport.add_child(sun)
	var image := TextureRect.new()
	image.texture = viewport.get_texture()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.position = Vector2(8,50)
	image.size = Vector2(360,140)
	card.add_child(image)
