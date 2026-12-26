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
const NEVADA = [
	["ElkoEast","I-80 eastbound","West approach  /  Toward Elko",100,Vector2(107,558),Vector2(40,458)],
	["ElkoWest","I-80 westbound","East approach  /  Toward Elko",101,Vector2(667,165),Vector2(555,77)],
	["ElkoHills","East of Elko","I-80  /  Into the hills",102,Vector2(450,278),Vector2(497,243)],
	["ElkoCity","Downtown Elko","City streets  /  Northeast",103,Vector2(389,361),Vector2(174,299)]
]
const SEATTLE = [
	["Union","South Lake Union","Westlake Avenue N  /  South toward Denny",200,Vector2(381,376),Vector2(125,294)],
	["Lake","Lakefront","Fairview Avenue N  /  Southwest",201,Vector2(411,326),Vector2(472,212)],
	["Fourth","Downtown","4th Avenue  /  Northwest",202,Vector2(386,429),Vector2(146,488)],
	["Floating","Lake Washington","I-90 floating bridge  /  Westbound",203,Vector2(639,543),Vector2(536,602)]
]
const TRACK = [["Circuit","Test circuit","Closed course  /  Main straight",-1,Vector2(295,360),Vector2(345,337)]]
const MINT := Color("80f1c0")
const WHITE := Color("f4fafb")
var page := Control.new()
var choices := Control.new()
var preview := Control.new()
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
	var divider := ColorRect.new()
	divider.color = Color("264954")
	divider.position = Vector2(639,40)
	divider.size = Vector2(2,640)
	page.add_child(divider)
	label(page,"01    SCENERY",Vector2(56,38),15,MINT)
	label(page,"02    STARTING POINT",Vector2(696,38),15,MINT)
	label(page,"Choose a drive",Vector2(54,66),35,WHITE)
	label(page,"Esc   Exit",Vector2(512,80),15,Color("adc4cc"))
	for i in 5:
		var slot: int = [0,0,1,2,1][i]
		var lower := i==1 or i==2
		var width := 258 if lower else 168
		var tab := button(page,["Missoula","Highway","Track","Elko","Seattle"][i],
			["Missoula","US 93","Test track","Elko, NV","Seattle"][i],
			Vector2(56+(width+12)*slot,190 if lower else 132),Vector2(width,48))
		tab.toggle_mode = true
		tab.pressed.connect(show_area.bind(i))
		tabs.append(tab)
	if preload("res://highway_stream.gd").catalog().spawns.is_empty():
		tabs[1].disabled = true
		tabs[1].tooltip_text = "US 93 scenery catalog unavailable"
	if preload("res://highway_stream.gd").catalog(true).spawns.is_empty():
		tabs[3].disabled = true
		tabs[3].tooltip_text = "Elko scenery catalog unavailable"
	if preload("res://highway_stream.gd").catalog(false,true).spawns.is_empty():
		tabs[4].disabled = true
		tabs[4].tooltip_text = "Seattle scenery catalog unavailable"
	preview.position = Vector2(94,254)
	preview.scale = Vector2.ONE*.58
	page.add_child(preview)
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
	for host in [choices,preview]:
		for child in host.get_children():
			host.remove_child(child)
			child.queue_free()
	label(choices,tabs[index].text,Vector2(694,66),35,WHITE)
	if index!=2:
		label(choices,"© OpenStreetMap contributors   ·   openstreetmap.org/copyright",Vector2(94,681),13,Color("98b9bf"))
	if index!=2:
		var overview := TextureRect.new()
		overview.texture = preload("res://art/overview.svg") if index==0 else preload("res://art/highway.svg")
		if index==3: overview.texture = preload("res://art/elko.svg")
		if index==4: overview.texture = preload("res://art/seattle.png")
		overview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		overview.size = Vector2(780,720)
		overview.position = Vector2.ZERO
		preview.add_child(overview)
		if index==3:
			label(preview,"E L K O",Vector2(416,371),18,WHITE)
			label(preview,"I-80",Vector2(203,513),15,MINT)
			label(preview,"I-80",Vector2(521,151),15,MINT)
			label(preview,"5 mi",Vector2(46,632),14,Color("adc4cc"))
		elif index==4:
			label(preview,"S E A T T L E",Vector2(246,404),18,WHITE)
			label(preview,"I-90",Vector2(503,549),16,MINT)
		elif index==0:
			label(preview,"M I S S O U L A",Vector2(274,166),18,Color("deeeea"))
			label(preview,"US  93",Vector2(162,470),14,Color("b0c8c9"))
		else:
			label(preview,"M I S S O U L A",Vector2(457,397),17,Color("deeeea"))
			label(preview,"US  93",Vector2(411,148),14,MINT)
			label(preview,"US  93",Vector2(403,563),14,MINT)
			label(preview,"10 mi",Vector2(46,632),14,Color("adc4cc"))
		label(preview,"N  ↑",Vector2(715,24),17,WHITE)
	else:
		var line := Line2D.new()
		line.width = 24
		line.default_color = Color("547782")
		for i in 65:
			var a := TAU*i/64.
			line.add_point(Vector2(390+95*cos(a),360+95*sin(a)+(144 if i<=32 else -144)))
		line.closed = true
		preview.add_child(line)
	var entries: Array = [STARTS,HIGHWAY,TRACK,NEVADA,SEATTLE][index]
	for i in entries.size():
		var entry: Array = entries[i]
		var row := button(choices,entry[0],"",Vector2(696,132+92*i),Vector2(528,80))
		label(row,"ABCDEF"[i],Vector2(22,28),16,MINT)
		label(row,entry[1],Vector2(66,12),19,WHITE)
		label(row,entry[2],Vector2(66,43),14,Color("adc4cc"))
		label(row,"›",Vector2(488,20),25,MINT)
		row.pressed.connect(launch.bind(entry))
		var leader := Line2D.new()
		leader.width = 1.8
		leader.default_color = MINT
		leader.points = PackedVector2Array([entry[4],entry[5]+Vector2(24,20)])
		preview.add_child(leader)
		var dot := Polygon2D.new()
		for k in 20: dot.polygon = dot.polygon + PackedVector2Array([Vector2.RIGHT.rotated(k*TAU/20)*6])
		dot.position = entry[4]
		dot.color = MINT
		preview.add_child(dot)
		var hit := button(preview,entry[0]+"Dot","",entry[4]-Vector2(12,12),Vector2(24,24))
		for state in ["normal","hover","pressed"]: hit.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		hit.tooltip_text = entry[1]
		hit.pressed.connect(launch.bind(entry))
		var pin := button(preview,entry[0]+"Pin","%s   %s"%["ABCDEF"[i],entry[1]],entry[5],Vector2(192,44))
		pin.add_theme_font_size_override("font_size",16)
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
