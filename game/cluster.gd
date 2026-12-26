extends Node2D

const OFF := Color("91a3b9")
const GREEN := Color("62e3b0")
var parking := false
var target := 0
var arrow := 0

func update_state(engaged: bool, mph: int, direction: int) -> void:
	if parking != engaged or target != mph or arrow != direction:
		parking = engaged
		target = mph
		arrow = direction
		queue_redraw()

func _draw() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("0d192cee")
	style.set_corner_radius_all(12)
	draw_style_box(style, Rect2(0,0,298,62))
	var font := ThemeDB.fallback_font
	var p := Vector2(35,31)
	var color := Color("ff6469") if parking else OFF
	draw_arc(p,14,0,TAU,48,color,2.5,true)
	for angle in [0.0, PI]:
		draw_arc(p,20,angle-.79,angle+.79,24,color,2.5,true)
	draw_string(font,p+Vector2(-6,7),"P",HORIZONTAL_ALIGNMENT_LEFT,-1,18,color)
	draw_string(font,Vector2(66,37),"ON" if parking else "OFF",HORIZONTAL_ALIGNMENT_LEFT,-1,16,color)
	draw_line(Vector2(117,13),Vector2(117,49),Color("39485c"),1)
	p = Vector2(154,32)
	color = GREEN if target else OFF
	draw_arc(p,16,PI*.78,PI*2.22,48,color,2.5,true)
	for i in 5:
		var axis := Vector2.RIGHT.rotated(PI*(1.0+i*.25))
		draw_line(p+axis*11,p+axis*15,color,2,true)
	draw_circle(p,3,color)
	draw_line(p,p+Vector2(13,-18),color,2.5,true)
	draw_polyline(PackedVector2Array([p+Vector2(6,-17),p+Vector2(13,-18),p+Vector2(14,-11)]),color,2.5,true)
	draw_string(font,Vector2(180,37),"%d MPH" % target if target else "OFF",HORIZONTAL_ALIGNMENT_LEFT,-1,16,color)
	if arrow:
		var points := PackedVector2Array()
		for point in [Vector2(-12,-4),Vector2(0,-4),Vector2(0,-10),Vector2(13,0),Vector2(0,10),Vector2(0,4),Vector2(-12,4)]:
			points.append(Vector2(276+point.x*arrow,31+point.y))
		draw_colored_polygon(points,GREEN)
