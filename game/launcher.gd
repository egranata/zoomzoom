extends CanvasLayer

signal selected(start: int)
# Name, title, direction, spawn index, map location, label anchor.
const STARTS = [
	["XXX","North Higgins","Crossings  /  The four Xs",10,Vector2(534,87),Vector2(593,65)],
	["Coffee","Hunter Bay Coffee","Toole Avenue  /  Westbound",11,Vector2(504,74),Vector2(307,46)],
	["Bridge","Beartracks Bridge","Across the Clark Fork  /  Northbound",7,Vector2(520,120),Vector2(575,169)],
	["Brooks","Brooks & Reserve","Brooks Street  /  Northeast",0,Vector2(383,262),Vector2(460,260)],
	["Limits","Missoula city limits","US 93  /  Entering from the south",9,Vector2(352,278),Vector2(130,326)],
	["Lolo","Lolo","US 93  /  North toward Missoula",5,Vector2(260,662),Vector2(300,598)]
]
const HIGHWAY = [
	["South","South of Lolo","US 93  /  South to Hamilton",12,Vector2(392,458),Vector2(480,485)],
	["Hamilton","Hamilton","US 93  /  Entering from the north",13,Vector2(370,646),Vector2(131,596)],
	["North","West of Missoula","I-90  /  West to US 93 and Polson",14,Vector2(384,368),Vector2(125,310)],
	["Polson","Polson","US 93  /  Westbound approach",15,Vector2(372,64),Vector2(468,75)]
]
const TRACK = [["Circuit","Test circuit","Closed course  /  Main straight",-1,Vector2(295,360),Vector2(345,337)]]
const MINT := Color("80f1c0")
const WHITE := Color("f4fafb")
var page := Control.new()
var choices := Control.new()
var busy := false
var tabs := []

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
	label(page,"D R I V E     /     M O N T A N A",Vector2(40,24),15,MINT)
	label(page,"Choose a drive",Vector2(38,52),37,WHITE)
	label(page,"SCENERY",Vector2(40,122),13,Color("89aab4"))
	for i in 3:
		var tab := button(page,["Missoula","Highway","Track"][i],["Missoula, MT","US 93","Test track"][i],Vector2(40+140*i,151),Vector2(133,44))
		tab.toggle_mode = true
		tab.pressed.connect(show_area.bind(i))
		tabs.append(tab)
	if preload("res://highway_stream.gd").catalog().spawns.is_empty():
		tabs[1].disabled = true
		tabs[1].tooltip_text = "US 93 scenery catalog unavailable"
	label(page,"Esc   Exit",Vector2(368,219),13,Color("89aab4"))
	label(page,"STARTING POINT",Vector2(40,219),13,Color("89aab4"))
	page.add_child(choices)
	show_area(0)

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
	for state in ["normal","hover","pressed","hover_pressed"]:
		var active: bool = "pressed" in state
		b.add_theme_stylebox_override(state,style(MINT if active else Color("264954" if state=="hover" else "142e39")))
		b.add_theme_color_override("font_"+state+"_color",Color("092821") if active else WHITE)
	host.add_child(b)
	return b

func show_area(index: int):
	if busy: return
	for i in tabs.size(): tabs[i].button_pressed = i==index
	for child in choices.get_children():
		choices.remove_child(child)
		child.queue_free()
	var offset := Vector2(500,0)
	if index!=2:
		var overview := TextureRect.new()
		overview.texture = preload("res://art/overview.svg") if index==0 else preload("res://art/highway.svg")
		overview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		overview.size = Vector2(780,720)
		overview.position = offset
		choices.add_child(overview)
		if index==0:
			label(choices,"M I S S O U L A",offset+Vector2(274,166),18,Color("deeeea"))
			label(choices,"US  93",offset+Vector2(162,470),14,Color("b0c8c9"))
		else:
			label(choices,"M I S S O U L A",offset+Vector2(457,397),17,Color("deeeea"))
			label(choices,"US  93",offset+Vector2(411,148),14,MINT)
			label(choices,"US  93",offset+Vector2(403,563),14,MINT)
			label(choices,"10 mi",offset+Vector2(46,632),14,Color("adc4cc"))
			label(choices,"R O U T E   D I S T A N C E S",Vector2(42,579),13,MINT)
			label(choices,"Lolo to Hamilton      34 mi",Vector2(42,608),17,WHITE)
			label(choices,"West of Missoula to Polson      62 mi",Vector2(42,639),17,WHITE)
		label(choices,"N  ↑",offset+Vector2(715,24),17,WHITE)
		label(choices,"© OpenStreetMap contributors   ·   openstreetmap.org/copyright",offset+Vector2(246,684),13,Color("98b9bf"))
	else:
		var line := Line2D.new()
		line.width = 24
		line.default_color = Color("547782")
		for i in 65:
			var a := TAU*i/64.
			line.add_point(offset+Vector2(390+95*cos(a),360+95*sin(a)+(144 if i<=32 else -144)))
		line.closed = true
		choices.add_child(line)
	var entries: Array = [STARTS,HIGHWAY,TRACK][index]
	for i in entries.size():
		var entry: Array = entries[i]
		var row := button(choices,entry[0],"",Vector2(40,250+74*i),Vector2(413,66))
		label(row,"ABCDEF"[i],Vector2(16,21),16,MINT)
		label(row,entry[1],Vector2(60,7),19,WHITE)
		label(row,entry[2],Vector2(60,35),14,Color("adc4cc"))
		label(row,"›",Vector2(375,12),25,MINT)
		row.pressed.connect(launch.bind(entry))
		var leader := Line2D.new()
		leader.width = 1.8
		leader.default_color = MINT
		leader.points = PackedVector2Array([offset+entry[4],offset+entry[5]+Vector2(24,20)])
		choices.add_child(leader)
		var dot := Polygon2D.new()
		for k in 20: dot.polygon = dot.polygon + PackedVector2Array([Vector2.RIGHT.rotated(k*TAU/20)*6])
		dot.position = offset+entry[4]
		dot.color = MINT
		choices.add_child(dot)
		var hit := button(choices,entry[0]+"Dot","",offset+entry[4]-Vector2(12,12),Vector2(24,24))
		for state in ["normal","hover","pressed"]: hit.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		hit.tooltip_text = entry[1]
		hit.pressed.connect(launch.bind(entry))
		var pin := button(choices,entry[0]+"Pin","%s   %s"%["ABCDEF"[i],entry[1]],offset+entry[5],Vector2(164,40))
		pin.add_theme_font_size_override("font_size",14)
		pin.add_theme_stylebox_override("normal",style(Color("071b24")))
		pin.pressed.connect(launch.bind(entry))
		row.mouse_entered.connect(func(): pin.modulate = MINT)
		row.mouse_exited.connect(func(): pin.modulate = Color.WHITE)

func launch(entry: Array):
	if busy: return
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
