extends VBoxContainer
var menu
var job
var options:Dictionary
var conditions := preload("res://conditions.gd").new()

func setup(host):
	menu = host
	options = menu.options.duplicate(true)
	position = Vector2(-165,85)
	size.x = 980
	add_theme_constant_override("separation",20)
	var heading := Label.new()
	heading.text = "Drive settings"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size",32)
	add_child(heading)
	conditions.weather.setup(options)
	conditions.rate = options.rate
	conditions.set_hour(options.hour)
	conditions.controls(self,func(key,value): options[key] = value)
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(bar)
	var apply:Button = menu.button(bar,"Apply","Apply",Vector2.ZERO,Vector2.ZERO)
	apply.custom_minimum_size = Vector2(220,48)
	apply.pressed.connect(func():
		if menu.planner!=self: return
		var prefs:Dictionary = menu.Geo.prefs()
		prefs.options = options
		if menu.Geo.save(prefs):
			menu.options = options
			leave()
		else: heading.text = "Could not save settings")
	var cancel:Button = menu.button(bar,"Cancel","Cancel",Vector2.ZERO,Vector2.ZERO)
	cancel.custom_minimum_size = Vector2(220,48)
	cancel.pressed.connect(leave)

func leave():
	if menu.planner==self: menu.back()
