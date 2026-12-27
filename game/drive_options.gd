extends VBoxContainer
var menu
var job
var options:Dictionary
var conditions := preload("res://conditions.gd").new()

func setup(host):
	menu = host
	options = menu.options.duplicate(true)
	position = Vector2(-165,40)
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
	add_controls()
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

const Bindings = preload("res://bindings.gd")
var capture := ""
var keys := {}
var tip := Label.new()

func add_controls():
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(row)
	for key in ["response","damping"]:
		var choice := OptionButton.new()
		choice.name = key
		for i in [70,100,130]:
			choice.add_item(("Steering response" if key=="response" else "Camera damping")+"   %d%%"%i)
		choice.select([70,100,130].find(options[key]))
		choice.item_selected.connect(func(i): options[key] = [70,100,130][i])
		row.add_child(choice)
	for key in ["large","reduced"]:
		var check := CheckBox.new()
		check.name = key
		check.text = "Large HUD" if key=="large" else "Reduced motion"
		check.button_pressed = options[key]
		check.toggled.connect(func(on): options[key] = on)
		row.add_child(check)
	var reverse := CheckBox.new()
	reverse.name = "ReverseStart"
	reverse.text = "Face the opposite direction at two-way address and coordinate starts"
	reverse.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	reverse.button_pressed = options.reverse_start
	reverse.toggled.connect(func(on): options.reverse_start = on)
	add_child(reverse)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("v_separation",8)
	add_child(grid)
	for key in Bindings.DEFAULTS:
		var button := Button.new()
		button.name = "Bind"+key
		button.custom_minimum_size = Vector2(225,40)
		button.pressed.connect(func():
			capture = key
			tip.text = "Press A–Z, 0–9, Space or F1–F12 for "+Bindings.NAMES[key]+". Esc cancels.")
		keys[key] = button
		grid.add_child(button)
	var reset := Button.new()
	reset.name = "ResetKeys"
	reset.text = "Restore keys"
	reset.pressed.connect(func():
		options.bindings = Bindings.DEFAULTS.duplicate()
		refresh_keys())
	grid.add_child(reset)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(tip)
	refresh_keys()

func refresh_keys():
	capture = ""
	tip.text = "Select a control to rebind it. Arrows and Esc always work. Right-drag to look around in chase view."
	for key in keys: keys[key].text = Bindings.NAMES[key]+"    "+Bindings.title(options.bindings[key])

func _input(event):
	if not capture or not event is InputEventKey or not event.pressed: return
	get_viewport().set_input_as_handled()
	if event.echo: return
	var code:Key = event.physical_keycode if event.physical_keycode else event.keycode
	if code==KEY_ESCAPE:
		refresh_keys()
		return
	if not Bindings.allowed(code): return
	var conflict = options.bindings.find_key(code)
	if conflict!=null and conflict!=capture:
		tip.text = "Already assigned to "+Bindings.NAMES[conflict]+". Choose another key or press Esc."
		return
	options.bindings[capture] = code
	refresh_keys()
