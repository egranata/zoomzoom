extends HBoxContainer

const LEVELS := [0.,.5,1.,1.5]
var choice := OptionButton.new()

func setup(index:int):
	name = "RoadUsers"
	add_theme_constant_override("separation",16)
	var label := Label.new()
	label.text = "Traffic"
	label.add_theme_font_size_override("font_size",17)
	add_child(label)
	choice.name = "TrafficDensity"
	for value in ["Off","Light","Normal","Busy"]: choice.add_item(value)
	choice.custom_minimum_size = Vector2(164,44)
	choice.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	choice.add_theme_font_size_override("font_size",17)
	choice.select(clampi(index,0,LEVELS.size()-1))
	add_child(choice)
