extends Control
var job = null
var menu
var fields := {}
var online := CheckButton.new()
var aerial := CheckButton.new()
var quality := OptionButton.new()
var message:Label
var store

func field(id:String,title:String,value:String,x:int,y:int,width:int):
	menu.label(self,title,Vector2(x,y),15,Color("adc4cc"))
	var input := LineEdit.new()
	input.name = id
	input.position = Vector2(x,y+24)
	input.size = Vector2(width,44)
	input.text = value
	input.max_length = 18
	input.select_all_on_focus = true
	fields[id] = input
	add_child(input)

func setup(owner_menu):
	menu = owner_menu
	name = "WorldPanel"
	size = Vector2(640,720)
	store = preload("res://trip_store.gd").new(preload("res://highway_stream.gd").new())
	menu.label(self,"Explore coordinates",Vector2(54,65),35,menu.WHITE)
	menu.label(self,"Start on a nearby road   /   Boise, Idaho example",Vector2(56,125),17,menu.MINT)
	var last:Dictionary = menu.last_world
	field("Latitude","Latitude",str(last.lat),56,166,250)
	field("Longitude","Longitude",str(last.lon),326,166,250)
	field("Disk","Shared disk · MiB",str(ceili(store.state().get("disk",67108864)/1048576.)),56,255,160)
	field("Transfer","Trip transfer · MiB","32",236,255,160)
	field("Memory","Scenery · MiB","384",416,255,160)
	online.name = "Online"
	online.text = "Allow public downloads"
	online.position = Vector2(56,348)
	online.disabled = "--offline-cache" in OS.get_cmdline_user_args() or "--prepared-only" in OS.get_cmdline_user_args()
	add_child(online)
	aerial.name = "Imagery"
	aerial.text = "Use aerial evidence"
	aerial.position = Vector2(56,392)
	aerial.button_pressed = last.photo
	add_child(aerial)
	quality.name = "Quality"
	for option in ["Automatic","Low","High"]: quality.add_item(option)
	quality.select(last.quality)
	quality.position = Vector2(373,365)
	quality.size = Vector2(203,46)
	add_child(quality)
	message = menu.label(self,"",Vector2(56,459),17,menu.WHITE)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.size = Vector2(520,102)
	message.text = "Allow 1–6 MiB per tile. Public providers receive the area you visit. Leave downloads off for cached drives. Online generation requires Python 3 and Pillow."
	var drive:Button = menu.button(self,"StartWorld","Start drive",Vector2(56,577),Vector2(250,51))
	drive.add_theme_stylebox_override("normal",menu.style(Color("166556")))
	drive.pressed.connect(launch)
	menu.button(self,"Back","Cancel",Vector2(326,577),Vector2(250,51)).pressed.connect(leave)
	menu.label(self,"OpenFreeMap  ·  OpenMapTiles  ·  OSM  ·  Mapzen  ·  USDA NAIP",Vector2(56,658),14,Color("adc4cc"))

func leave():
	if menu.planner==self and not menu.busy: menu.show_area(maxi(0,menu.current))

func launch():
	if menu.planner!=self or menu.busy: return
	var lat:String = fields.Latitude.text.strip_edges()
	var lon:String = fields.Longitude.text.strip_edges()
	if not lat.is_valid_float() or not lon.is_valid_float() or not is_finite(float(lat)) or not is_finite(float(lon)) or absf(float(lat))>84 or absf(float(lon))>=180:
		message.text = "Enter latitude within ±84° and longitude between −180° and 180°."
		return
	for id in ["Disk","Transfer","Memory"]:
		var value:String = fields[id].text
		if not value.is_valid_int() or int(value)<0 or int(value)>65536 or (id=="Memory" and int(value)<128):
			message.text = "Use whole MiB up to 65536 and at least 128 MiB of scenery memory."
			return
	var budget:Dictionary = store.set_budget(int(fields.Disk.text)*1048576)
	if not budget.ok:
		message.text = budget.message
		return
	menu.last_world = {"lat":float(lat),"lon":float(lon),"photo":aerial.button_pressed,"quality":quality.selected}
	menu.world = menu.last_world.duplicate()
	menu.world.merge({"memory":int(fields.Memory.text)*1048576,"transfer":int(fields.Transfer.text)*1048576,"online":online.button_pressed and not online.disabled})
	menu.busy = true
	menu.selected.emit(300)
