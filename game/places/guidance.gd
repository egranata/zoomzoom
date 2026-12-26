extends Control

# Keep a plain-text version for trip diagnostics and accessibility.
var text := ""
var maneuver := ""
var _distance := Label.new()
var _title := Label.new()
var _detail := Label.new()
var _face := GradientTexture2D.new()
var _rim := StyleBoxFlat.new()
var _trim := StyleBoxFlat.new()

func _init():
	name = "Directions"
	mouse_filter = MOUSE_FILTER_IGNORE
	size = Vector2(488,82)
	_rim.bg_color = Color("063f2c")
	_rim.set_corner_radius_all(13)
	_rim.shadow_color = Color("07191299")
	_rim.shadow_size = 5
	_rim.shadow_offset = Vector2(0,3)
	_trim.draw_center = false
	_trim.set_corner_radius_all(10)
	_trim.set_border_width_all(2)
	_trim.border_color = Color("ecfff2")
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.,.06,.47,.49,.92,1.])
	ramp.colors = PackedColorArray([Color("6ab586"),Color("288454"),Color("137246"),
		Color("08643c"),Color("065636"),Color("043c28")])
	_face.gradient = ramp
	_face.fill_to = Vector2.DOWN
	_face.width = 2
	_face.height = 128
	_setup_label(_distance,Rect2(6,46,96,28),true)
	_distance.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_setup_label(_title,Rect2(119,9,350,37),true)
	_setup_label(_detail,Rect2(120,44,349,27),false)
	_detail.add_theme_color_override("font_color",Color("e0f8e6"))

func _setup_label(item:Label,rect:Rect2,bold:bool):
	item.position = rect.position
	item.size = rect.size
	item.mouse_filter = MOUSE_FILTER_IGNORE
	item.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	item.clip_text = true
	item.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	item.add_theme_color_override("font_shadow_color",Color("002719dd"))
	item.add_theme_constant_override("shadow_offset_x",0)
	item.add_theme_constant_override("shadow_offset_y",1)
	if bold:
		var font := FontVariation.new()
		font.base_font = ThemeDB.fallback_font
		font.variation_embolden = .65
		item.add_theme_font_override("font",font)
	add_child(item)

func _fit(item:Label,words:String,pixels:int,minimum:int):
	var font := item.get_theme_font("font")
	while pixels>minimum and font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x>item.size.x:
		pixels-=1
	item.add_theme_font_size_override("font_size",pixels)
	item.text = words

func navigate(instruction:String,distance:String,remaining:String,arrival:=""):
	var summary := "%s   %s\n%s remaining"%[distance,instruction,remaining]
	if text==summary and _detail.text.ends_with(arrival): return
	# Only interpret the maneuver. Street names can contain "Left" or "Right".
	var separator := " onto " if " onto " in instruction.get_slice(" · ",0) else " · "
	var parts := instruction.split(separator,true,1)
	var action := parts[0]
	var road := parts[1].replace("\n"," ").replace("\r"," ") if parts.size()>1 else ""
	var detail := remaining+" remaining"
	if road and road!="the road":
		detail = action+"   •   "+detail
	else:
		road = action
	if arrival: detail = detail.replace(" remaining","")+"   •   "+arrival
	_present(summary,action.to_lower(),distance,road,detail)
	if arrival: accessibility_name += "   "+arrival

func status(message:String):
	var parts := message.split("\n" if "\n" in message else " · ",true,1)
	var icon := "arrived" if message.begins_with("Arrived") else "recalculate" if message.begins_with("Recalculating") else "warning"
	_present(message,icon,"",parts[0],parts[1] if parts.size()>1 else "")

func _present(summary:String,icon:String,distance:String,heading:String,detail:String):
	text = summary
	accessibility_name = summary
	maneuver = icon
	_title.position.y = 9. if detail else 22.
	_fit(_distance,distance,20,14)
	_fit(_title,heading,26,18)
	_fit(_detail,detail,17,14)
	queue_redraw()

func _draw():
	draw_style_box(_rim,Rect2(Vector2.ZERO,size))
	var points := PackedVector2Array()
	var uv := PackedVector2Array()
	for i in 4:
		var center := [Vector2(13,13),Vector2(size.x-13,13),size-Vector2(13,13),Vector2(13,size.y-13)][i] as Vector2
		for j in 9:
			var p := center+Vector2.from_angle(PI+(i+j/8.)*PI*.5)*11.
			points.append(p)
			uv.append(p/size)
	draw_polygon(points,PackedColorArray([Color.WHITE]),uv,_face)
	draw_style_box(_trim,Rect2(Vector2(4,4),size-Vector2(8,8)))
	draw_line(Vector2(103,11),Vector2(103,71),Color("002613a0"))
	draw_line(Vector2(104,11),Vector2(104,71),Color("bcffce75"))
	var anchor := Vector2(54,30 if _distance.text else 41)
	var scale_factor := .86 if _distance.text else 1.
	for shadow in [true,false]:
		var mirror := -1. if "left" in maneuver else 1.
		draw_set_transform(anchor+Vector2.DOWN*int(shadow),0.,Vector2(mirror,1)*scale_factor)
		_icon(Color("002b1bc0") if shadow else Color.WHITE)
	draw_set_transform(Vector2.ZERO)

func _head(tip:Vector2,direction:Vector2,color:Color):
	var base := tip-direction*15
	var wing := direction.orthogonal()*12
	var arrow := PackedVector2Array([base+wing,tip,base-wing])
	draw_colored_polygon(arrow,color)
	draw_polyline(arrow,color,1.,true)

func _icon(color:Color):
	if maneuver=="arrived":
		draw_polyline(PackedVector2Array([Vector2(-18,0),Vector2(-6,12),Vector2(18,-14)]),color,7,true)
	elif maneuver=="warning":
		draw_arc(Vector2.ZERO,19,0,TAU,48,color,3,true)
		draw_line(Vector2(0,-12),Vector2(0,4),color,5,true)
		draw_circle(Vector2(0,10),2.7,color,true,-1,true)
	elif "roundabout" in maneuver:
		draw_arc(Vector2(0,-2),13,-PI*.85,PI*.53,36,color,6,true)
		draw_colored_polygon(PackedVector2Array([Vector2(-21,-12),Vector2(-12,2),Vector2(-3,-12)]),color)
		draw_line(Vector2(0,10),Vector2(0,21),color,6,true)
	elif maneuver=="recalculate":
		draw_arc(Vector2.ZERO,14,.42,TAU-.42,40,color,6,true)
		_head(Vector2(19,4),Vector2(.4,.9165),color)
	elif "u-turn" in maneuver or "turn around" in maneuver:
		draw_arc(Vector2(0,-4),12,PI,TAU,28,color,7,true)
		draw_line(Vector2(12,-5),Vector2(12,19),color,7,true)
		draw_line(Vector2(-12,-5),Vector2(-12,6),color,7,true)
		_head(Vector2(-12,19),Vector2.DOWN,color)
	elif "left" in maneuver or "right" in maneuver:
		if "slight" in maneuver or maneuver.begins_with("keep") or maneuver.begins_with("exit") or "ramp" in maneuver or "merge" in maneuver:
			draw_polyline(PackedVector2Array([Vector2(-11,19),Vector2(-11,6),Vector2(7,-12)]),color,8,true)
			_head(Vector2(16,-21),Vector2(1,-1).normalized(),color)
		else:
			draw_line(Vector2(-12,19),Vector2(-12,1),color,8,true)
			draw_arc(Vector2(-3,2),9,PI,PI*1.5,16,color,8,true)
			draw_line(Vector2(-4,-7),Vector2(10,-7),color,8,true)
			_head(Vector2(23,-7),Vector2.RIGHT,color)
	else:
		draw_line(Vector2(0,19),Vector2(0,-8),color,8,true)
		_head(Vector2(0,-21),Vector2.UP,color)
