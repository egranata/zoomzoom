extends Control

var menu
var job
var store
var list := ItemList.new()
var note:Label
var drive:Button
var remove:Button
var ids := []
var selected := ""
var confirming := false

func setup(host):
	menu = host
	name = "SavedTrips"
	store = preload("res://places/saved_trips.gd").new(preload("res://highway_stream.gd").new(),false)
	menu.label(self,"Saved trips",Vector2(-100,62),34,menu.WHITE)
	menu.label(self,"Start at the saved location with GPS and offline scenery.",Vector2(-100,123),18,menu.MUTED)
	list.position = Vector2(-100,178)
	list.size = Vector2(850,305)
	list.add_theme_font_size_override("font_size",17)
	list.add_theme_constant_override("v_separation",15)
	add_child(list)
	list.item_selected.connect(select)
	note = menu.label(self,"",Vector2(-100,505),18,menu.MINT)
	note.size = Vector2(850,75)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	menu.button(self,"Back","Back",Vector2(-100,600),Vector2(160,52)).pressed.connect(leave)
	remove = menu.button(self,"Remove","Remove",Vector2(266,600),Vector2(210,52))
	remove.pressed.connect(ask_remove)
	drive = menu.button(self,"Drive","Drive offline",Vector2(500,600),Vector2(250,52))
	drive.pressed.connect(start)
	refresh()

func refresh():
	list.clear()
	selected = ""
	drive.disabled = true
	remove.disabled = true
	remove.text = "Remove"
	confirming = false
	var data:Dictionary = store.state()
	if not data:
		note.text = "Cannot read the offline map index."
		return
	ids = data.saved.keys()
	for id in ids:
		var entry:Dictionary = data.saved[id]
		list.add_item(entry.title)
		list.set_item_tooltip(list.item_count-1,"%s\n%.1f MiB including shared scenery"%[entry.title,store._size(entry.objects)/1048576.])
	note.text = "Select a trip to check its scenery and drive." if ids else "No saved trips yet. In the car, open GPS, preview a route and choose Save trip."

func select(index:int):
	selected = ids[index]
	remove.disabled = false
	drive.disabled = false
	confirming = false
	remove.text = "Remove"
	note.text = list.get_item_tooltip(index)

func ask_remove():
	if not is_inside_tree() or menu.planner!=self or not selected: return
	if not confirming:
		confirming = true
		remove.text = "Confirm removal"
		note.text = "Remove this trip? Shared scenery remains available to other trips."
		return
	if store.remove(selected): refresh()
	else: note.text = "Could not remove the saved trip."

func start():
	if not is_inside_tree() or menu.planner!=self or not selected or menu.busy: return
	var trip:Dictionary = store.reopen(selected)
	if trip.has("error"):
		note.text = trip.error
		return
	menu.saved_trip = trip
	menu.location = trip.origin
	menu.options.online = false
	menu.options.photo = trip.photo
	menu.options.saved_tiles = trip.tiles
	menu.options.saved_photo = trip.photo
	if trip.host==300:
		menu.world = menu.options.duplicate()
		menu.world.merge(trip.anchor)
	menu.launch(trip.host)

func leave():
	menu.back()
