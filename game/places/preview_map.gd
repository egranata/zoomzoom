extends Control

# All geometry is in the host chart's east/south metres, independent of the
# vehicle's current physics origin. Geometry is stored relative to the start.
signal picked(point:Vector2)

const LOCAL_ZOOM := .6
const MAX_ZOOM := 6.
const BACK := Color("112a3a")
const INK := Color("e7f7fa")
const START := Color("80f1c0")
const END := Color("ff948a")

var center := Vector2.ZERO
var zoom := LOCAL_ZOOM
var selectable := true:
	set(value):
		selectable = value
		cancel_drag()
		queue_redraw()

var _start := Vector2.ZERO
var _goal := Vector2.INF
var _route := PackedVector2Array()
var _roads := PackedVector2Array()
var _bounds := Rect2()
var _auto := true
var _press := Vector2.INF
var _dragging := false

func _ready():
	clip_contents = true
	mouse_force_pass_scroll_events = false
	resized.connect(_resize)
	visibility_changed.connect(cancel_drag)
	get_window().focus_exited.connect(cancel_drag)
	_button("ZoomIn","+",0,"Zoom in",func(): zoom_at(size*.5,1.5))
	_button("ZoomOut","−",1,"Zoom out",func(): zoom_at(size*.5,1./1.5))
	_button("Fit","Fit",2,"Fit route",fit)
	cancel_drag()
	_resize()

func _button(id:String,words:String,row:int,hint:String,action:Callable):
	var b := Button.new()
	b.name = id
	b.text = words
	b.tooltip_text = hint
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size",15 if row==2 else 22)
	for state in ["normal","pressed","hover"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color("0b1e2c") if state=="normal" else Color("23605e")
		box.border_color = Color("486c79")
		box.set_border_width_all(1)
		box.set_corner_radius_all(7)
		b.add_theme_stylebox_override(state,box)
	add_child(b)
	b.set_anchors_preset(PRESET_TOP_RIGHT)
	b.size = Vector2(42,36)
	b.position = Vector2(size.x-54,12+row*40)
	b.pressed.connect(action)

func set_view(start:Vector2,goal:Vector2,points:PackedVector2Array,roads:PackedVector2Array,reset:bool=true):
	_start = start
	_goal = goal
	var local := Transform2D(0.,-start)
	_route = local*points
	_roads = local*roads
	_bounds = Rect2(start,Vector2.ZERO)
	if goal.is_finite(): _bounds = _bounds.expand(goal)
	for p in points: _bounds = _bounds.expand(p)
	if reset: fit()
	else: queue_redraw()

func _resize():
	if _auto: fit()
	else: queue_redraw()

func _fit_zoom() -> float:
	if _bounds.size==Vector2.ZERO: return LOCAL_ZOOM
	var available := (size-Vector2(136,130)).max(Vector2.ONE)
	var scale_to_fit := available/_bounds.size.max(Vector2.ONE)
	return minf(MAX_ZOOM,minf(scale_to_fit.x,scale_to_fit.y))

func fit():
	cancel_drag()
	_auto = true
	center = _bounds.get_center()
	zoom = _fit_zoom()
	queue_redraw()

func to_map(pixel:Vector2) -> Vector2:
	return center+(pixel-size*.5)/zoom

func to_pixel(point:Vector2) -> Vector2:
	return (point-center)*zoom+size*.5

func zoom_at(pixel:Vector2,factor:float):
	_auto = false
	var anchor := to_map(pixel)
	zoom = clampf(zoom*factor,minf(.002,_fit_zoom()*.25),MAX_ZOOM)
	center += anchor-to_map(pixel)
	queue_redraw()

func cancel_drag():
	_press = Vector2.INF
	_dragging = false
	mouse_default_cursor_shape = CURSOR_CROSS if selectable else CURSOR_DRAG

func _gui_input(event:InputEvent):
	if event is InputEventMouseMotion and _press.is_finite():
		if not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			cancel_drag()
			return
		if not _dragging and event.position.distance_to(_press)<4.: return
		_dragging = true
		_auto = false
		mouse_default_cursor_shape = CURSOR_MOVE
		center -= (event.position-_press)/zoom
		_press = event.position
		queue_redraw()
		accept_event()
	if not event is InputEventMouseButton: return
	var pixel:Vector2 = event.position
	if event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press = pixel
		else:
			var click := selectable and not _dragging and _press.is_finite() and pixel.distance_to(_press)<4.
			cancel_drag()
			if click and Rect2(Vector2.ZERO,size).has_point(pixel): picked.emit(to_map(pixel))
		accept_event()
	elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		if _press.is_finite(): _dragging = true
		zoom_at(pixel,1.3 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1./1.3)
		accept_event()

func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),BACK)
	var start := to_pixel(_start)
	var transform := Transform2D(0.,Vector2.ONE*zoom,0.,start)
	if _roads:
		# Transform packed arrays in native code. Godot tessellates every
		# antialiased segment, so reserve that work for smaller street sets.
		draw_multiline(transform*_roads,Color("476778"),clampf(zoom*6.,1.6,12.),_roads.size()<=5000)
	if _route.size()>1:
		var points := transform*_route
		draw_polyline(points,Color("082031"),8,true)
		draw_polyline(points,Color("46bfff"),4.5,true)
	var side := 1 if _goal.is_finite() and _goal.y<_start.y else -1
	_pin(start,START,"Start",side)
	if _goal.is_finite():
		var end := to_pixel(_goal)
		_pin(end,END,"End",-side)
		if end.distance_to(start)<12: draw_arc(start,11,0,TAU,32,START,2,true)
	_compass()
	_scale()
	draw_rect(Rect2(size.x-217,size.y-34,209,28),Color("0b1e2cdd"))
	draw_string(get_theme_default_font(),size-Vector2(217,15),"Drag to pan  ·  Scroll to zoom",HORIZONTAL_ALIGNMENT_CENTER,209,13,Color("b5cfd9"))

func _pin(p:Vector2,tint:Color,words:String,side:int):
	if not Rect2(Vector2.ZERO,size).grow(44).has_point(p): return
	draw_circle(p,9,Color("081923"),true,-1,true)
	draw_circle(p,6,tint,true,-1,true)
	var box := Rect2(p+Vector2(-24,side*26-11),Vector2(48,22))
	draw_rect(box,Color("091d29ee"))
	draw_string(get_theme_default_font(),box.position+Vector2(0,16),words,HORIZONTAL_ALIGNMENT_CENTER,48,14,tint)

func _compass():
	draw_circle(Vector2(30,30),20,Color("0b1e2c"),true,-1,true)
	draw_colored_polygon(PackedVector2Array([Vector2(30,14),Vector2(36,27),Vector2(30,24),Vector2(24,27)]),START)
	draw_string(get_theme_default_font(),Vector2(10,42),"N",HORIZONTAL_ALIGNMENT_CENTER,40,13,INK)

func _scale():
	var feet := 80./zoom/.3048
	var miles := feet>=5280.
	var limit := feet/5280. if miles else feet
	var step := pow(10.,floorf(log(limit)/log(10.)))
	var length := step*(5. if limit>=5.*step else 2. if limit>=2.*step else 1.)
	var a := Vector2(15,size.y-14)
	var b := a+Vector2.RIGHT*length*(1609.344 if miles else .3048)*zoom
	draw_rect(Rect2(8,size.y-46,96,40),Color("0b1e2cdd"))
	draw_string(get_theme_default_font(),a-Vector2(0,9),"%d %s"%[roundi(length),"mi" if miles else "ft"],HORIZONTAL_ALIGNMENT_LEFT,-1,13,INK)
	draw_polyline(PackedVector2Array([a+Vector2.UP*5,a,b,b+Vector2.UP*5]),INK,2.)
