extends CanvasLayer

signal selected(start: int)
# Name, title, direction, spawn index.
const STARTS = [
	["XXX","North Higgins","Crossings  /  The four Xs",10],
	["Coffee","Hunter Bay Coffee","Toole Avenue  /  Westbound",11],
	["Bridge","Beartracks Bridge","Across the Clark Fork  /  Northbound",7],
	["Brooks","Brooks & Reserve","Brooks Street  /  Northeast",0],
	["Limits","Missoula city limits","US 93  /  Entering from the south",9],
	["Lolo","Lolo","US 93  /  North toward Missoula",5]
]
const HIGHWAY = [
	["South","South of Lolo","US 93  /  South to Hamilton",12],
	["Hamilton","Hamilton","US 93  /  Entering from the north",13],
	["North","West of Missoula","I-90  /  West to US 93 and Polson",14],
	["Polson","Polson","US 93  /  Westbound approach",15]
]
const NEVADA = [
	["ElkoEast","I-80 eastbound","West approach  /  Toward Elko",100],
	["ElkoWest","I-80 westbound","East approach  /  Toward Elko",101],
	["ElkoHills","East of Elko","I-80  /  Into the hills",102],
	["ElkoCity","Downtown Elko","City streets  /  Northeast",103]
]
const SEATTLE = [
	["Union","South Lake Union","Westlake Avenue N  /  South toward Denny",200],
	["Lake","Lakefront","Fairview Avenue N  /  Southwest",201],
	["Fourth","Downtown","4th Avenue  /  Northwest",202],
	["Floating","Lake Washington","I-90 floating bridge  /  Westbound",203],
	["Mercer","Mercer Street","Eastbound  /  I-5 north and south ramps",204],
	["Needle","Space Needle","5th Avenue N  /  South toward Seattle Center",205],
	["Wheel","Seattle Great Wheel","Alaskan Way  /  South toward Pier 57",206]
]
const TRACK = [["Circuit","Test circuit","Closed course  /  Main straight",-1]]
const MINT := Color("80f1c0")
const WHITE := Color("f4fafb")
var page := Control.new()
var choices := Control.new()

var busy := false
const AREAS = [
	["Missoula","Missoula","Montana",STARTS,preload("res://art/overview.svg")],
	["Seattle","Seattle","Washington",SEATTLE,preload("res://art/seattle.png")],
	["Elko","Elko","Nevada",NEVADA,preload("res://art/elko.svg")],
	["Highway","US 93","Montana",HIGHWAY,preload("res://art/highway.svg")],
	["Track","Test track","Closed course",TRACK,null]
]
var tabs: Array[Button] = []
var current := -1
var available: Array
var planner
var offline_start := false
static var last_world := {"lat":43.615,"lon":-116.2023,"photo":true,"quality":0}
var world := {}

func _ready():
	layer = 30
	var backdrop := ColorRect.new()
	backdrop.color = Color("0a1921")
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(page)
	page.size = Vector2(1280,720)
	get_viewport().size_changed.connect(fit)
	fit()
	var left := ColorRect.new()
	left.color = Color("0f242e")
	left.size = Vector2(640,720)
	page.add_child(left)
	choices.position = Vector2(640,0)
	choices.size = Vector2(640,720)
	page.add_child(choices)
	label(left,"01    SCENERY",Vector2(56,38),15,MINT)
	label(page,"02    STARTING POINT",Vector2(696,38),15,MINT)
	label(left,"Choose scenery",Vector2(54,66),35,WHITE)
	button(left,"World","Explore coordinates",Vector2(370,66),Vector2(214,48)).pressed.connect(open_world)
	var stream = preload("res://highway_stream.gd")
	available = [true,not stream.catalog(false,true).spawns.is_empty(),
		not stream.catalog(true).spawns.is_empty(),not stream.catalog().spawns.is_empty(),true]
	for i in AREAS.size():
		var area: Array = AREAS[i]
		var tab := button(left,area[0],"",Vector2(56,132+108*i),Vector2(528,96))
		tab.toggle_mode = true
		tab.disabled = not available[i]
		if tab.disabled:
			tab.modulate = Color("81949a")
			tab.tooltip_text = area[1]+" scenery catalog unavailable"
		var active := style(Color("193f43"))
		active.set_border_width_all(2)
		active.border_color = MINT
		tab.add_theme_stylebox_override("pressed",active)
		tab.add_theme_stylebox_override("hover_pressed",active)
		tab.pressed.connect(show_area.bind(i))
		tabs.append(tab)
		if area[4]:
			var map := TextureRect.new()
			map.texture = area[4]
			map.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			map.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			map.position = Vector2(12,10)
			map.size = Vector2(112,76)
			map.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tab.add_child(map)
		else:
			var circuit := Line2D.new()
			circuit.width = 5
			circuit.default_color = MINT
			for k in 64:
				var t := TAU*k/64.
				circuit.add_point(Vector2(68+24*cos(t)+(20 if cos(t)>0 else -20),48+24*sin(t)))
			circuit.closed = true
			tab.add_child(circuit)
		label(tab,area[1],Vector2(146,17),22,WHITE)
		label(tab,area[2],Vector2(146,54),15,Color("adc4cc"))
		var count: int = area[3].size()
		label(tab,"%d start%s"%[count,"s" if count!=1 else ""],Vector2(400,37),15,MINT)
		label(tab,"›",Vector2(488,30),25,MINT)
	label(left,"© OpenStreetMap contributors   ·   openstreetmap.org/copyright",Vector2(56,681),13,Color("98b9bf"))
	label(choices,"Choose a starting point",Vector2(54,66),35,WHITE)
	label(choices,"Select scenery on the left to see its starting points.",Vector2(56,143),18,Color("adc4cc"))

func fit():
	var viewport := get_viewport().get_visible_rect().size
	page.scale = Vector2.ONE*minf(viewport.x/1280.,viewport.y/720.)
	page.position = (viewport-page.size*page.scale)*.5

func label(host: Control, words: String, at: Vector2, pixels: int, tint: Color) -> Label:
	var item := Label.new()
	item.position = at
	item.text = words
	item.add_theme_color_override("font_color",tint)
	item.add_theme_font_size_override("font_size",pixels)
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(item)
	return item

func style(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(9)
	return box

func button(host: Control, id: String, words: String, at: Vector2, extent: Vector2) -> Button:
	var b := Button.new()
	b.name = id
	b.position = at
	b.size = extent
	b.text = words
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size",16)
	for state in ["normal","hover","pressed","hover_pressed","disabled"]:
		b.add_theme_stylebox_override(state,style(Color("193f43" if "pressed" in state else "264954" if state=="hover" else "173441")))
	host.add_child(b)
	return b

func show_area(index: int):
	if busy or planner and planner.job: return
	planner = null
	current = index
	for i in tabs.size(): tabs[i].set_pressed_no_signal(i==index)
	for child in choices.get_children():
		choices.remove_child(child)
		child.queue_free()
	var area: Array = AREAS[index]
	label(choices,area[1],Vector2(54,66),35,WHITE)
	if index!=4:
		var prep := button(choices,"PrepareTrip","Prepare trip",Vector2(411,70),Vector2(167,44))
		prep.pressed.connect(plan_trip.bind(index))
	var entries: Array = area[3]
	var pitch := 80 if entries.size()>6 else 92
	for i in entries.size():
		var entry: Array = entries[i]
		var row := button(choices,entry[0],"",Vector2(56,132+pitch*i),Vector2(528,mini(80,pitch-9)))
		label(row,"%02d"%(i+1),Vector2(22,28),16,MINT)
		label(row,entry[1],Vector2(66,12),19,WHITE)
		label(row,entry[2],Vector2(66,43),14,Color("adc4cc"))
		label(row,"›",Vector2(488,20),25,MINT)
		row.pressed.connect(launch.bind(index,entry))

func open_world():
	if busy or planner and planner.job: return
	for tab in tabs: tab.set_pressed_no_signal(false)
	for child in choices.get_children():
		choices.remove_child(child)
		child.queue_free()
	planner = preload("res://live/panel.gd").new()
	choices.add_child(planner)
	planner.setup(self)

func plan_trip(index: int):
	if busy or current!=index or planner: return
	for child in choices.get_children():
		choices.remove_child(child)
		child.queue_free()
	planner = preload("res://trip_panel.gd").new()
	choices.add_child(planner)
	planner.setup(self,index)
	planner.back.connect(planner.leave)
	planner.drive.connect(func(start):
		if not planner or busy: return
		offline_start = true
		busy = true
		selected.emit(start))

func launch(index: int, entry: Array):
	if busy or current!=index or planner: return
	busy = true
	var veil := ColorRect.new()
	veil.color = Color("081820ec")
	veil.size = page.size
	page.add_child(veil)
	label(veil,"LOADING SCENERY",Vector2(112,292),16,MINT)
	label(veil,entry[1],Vector2(110,330),44,WHITE)
	await get_tree().process_frame
	await get_tree().process_frame
	selected.emit(entry[3])
