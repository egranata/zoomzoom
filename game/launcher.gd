extends CanvasLayer

signal selected(start:int)
const Geo = preload("res://places/geo.gd")
const MINT := Color("80f1c0")
const WHITE := Color("f4fafb")
const MUTED := Color("adc4cc")
var page := Control.new()
var choices := Control.new()
var tabs:Array[Button] = []
var available := [true,true,true]
var current := -1
var planner
var busy := false
var offline_start := false
var world := {}
var location := {}
var options := {}
var picker
var list:ItemList
var category:OptionButton
var items := []
var home := Control.new()
var menu_error := ""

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
	page.add_child(home)
	home.size = page.size
	var side := ColorRect.new()
	side.color = Color("102833")
	side.position = Vector2(676,0)
	side.size = Vector2(604,720)
	home.add_child(side)
	label(home,"ZOOMZOOM     /     FREE DRIVE",Vector2(64,45),15,MINT)
	label(home,"Where would you like to start?",Vector2(62,85),34,WHITE)
	options = Geo.prefs().options
	picker = preload("res://places/picker.gd").new()
	picker.position = Vector2(64,160)
	home.add_child(picker)
	picker.setup(self,"Drive there",options.online)
	picker.chosen.connect(start_place)
	if menu_error: picker.notice.text = menu_error
	button(home,"Settings","Settings",Vector2(64,605),Vector2(150,45)).pressed.connect(settings)
	button(home,"Offline","Offline maps",Vector2(228,605),Vector2(185,45)).pressed.connect(func():show_area(1))
	button(home,"Track","Test track",Vector2(427,605),Vector2(174,45)).pressed.connect(func():launch(-1))
	label(home,"© OpenStreetMap contributors    ·    openstreetmap.org/copyright",Vector2(64,677),13,MUTED)
	label(home,"YOUR PLACES",Vector2(730,47),15,MINT)
	category = OptionButton.new()
	category.name = "PlaceList"
	category.position = Vector2(730,92)
	category.size = Vector2(488,50)
	for title in ["Suggested drives","Recent locations","Saved places"]: category.add_item(title)
	category.add_theme_font_size_override("font_size",20)
	home.add_child(category)
	category.item_selected.connect(func(_i): refresh_places())
	list = ItemList.new()
	list.name = "Places"
	list.position = Vector2(730,169)
	list.size = Vector2(488,469)
	list.add_theme_stylebox_override("panel",style(Color("102833")))
	list.add_theme_font_size_override("font_size",17)
	list.add_theme_constant_override("v_separation",19)
	list.allow_reselect = true
	home.add_child(list)
	list.item_selected.connect(func(i):
		if i<items.size(): picker.fill(items[i]))
	list.item_activated.connect(func(i):
		if i<items.size(): start_place(items[i]))
	label(home,"Select a place to preview it or double-click to drive.",Vector2(730,658),15,MUTED)
	refresh_places()
	choices.position = Vector2(315,0)
	page.add_child(choices)

func refresh_places():
	var state := Geo.prefs()
	items = [Geo.places().slice(0,21),state.recent,state.saved][category.selected]
	list.clear()
	for p in items:
		list.add_item(p.label)
		list.set_item_tooltip(list.item_count-1,p.label)
	if not items:
		list.add_item("No recent drives yet." if category.selected==1 else "Use Save to add a place.")
		list.set_item_disabled(0,true)

func launch(id:int):
	if busy: return
	busy = true
	selected.emit(id)

func start_place(p:Dictionary):
	if busy or not home.visible or not Geo.valid(p): return
	location = p
	options.online = picker.online.button_pressed and not Geo.offline()
	Geo.remember(p,"recent")
	var id := Geo.match_region(p)
	if id==300:
		world = options.duplicate()
		world.merge(p)
	if p.has("start") and id==int(p.start/100)*100: id = int(p.start)
	launch(id)

func clear_panel():
	planner = null
	tabs.clear()
	for child in choices.get_children():
		choices.remove_child(child)
		child.queue_free()

func back():
	if planner and planner.job:
		planner.leave()
		return
	clear_panel()
	home.show()

func settings():
	home.hide()
	clear_panel()
	planner = preload("res://live/panel.gd").new()
	choices.add_child(planner)
	planner.setup(self)

func show_area(index:int):
	if busy or planner and planner.job: return
	clear_panel()
	home.hide()
	current = index
	for i in 3:
		var tab := button(choices,"Region"+str(i),["Montana","Seattle","Elko"][i],Vector2(-246,183+i*68),Vector2(205,52))
		tab.pressed.connect(show_area.bind(i))
		tab.toggle_mode = true
		tab.button_pressed = i==index
		tabs.append(tab)
	planner = preload("res://trip_panel.gd").new()
	choices.add_child(planner)
	planner.setup(self,index)
	planner.back.connect(planner.leave)
	planner.drive.connect(func(start):
		if not planner or busy: return
		offline_start = true
		launch(start))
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
