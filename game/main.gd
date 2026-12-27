extends Node3D

var practice
var spray
var showers
var lighting
var conditions
var car
var trial_order := []
var resume_check := false
var motor_audio
var compact
var camera: Camera3D
const Bindings = preload("res://bindings.gd")
var bindings := Bindings.DEFAULTS.duplicate()
var looking := false
var orbit := 0.
var tilt := 0.
var camera_height := INF
var heading := Vector3.FORWARD
var overhead := false
var recovery := 0
var ticks := 0
var previous := ""
var playback: FileAccess
var record: FileAccess
var capture := ""
var speed: Label
var service:Label
const Roadside = preload("res://roadside.gd")
var damage_choice:CheckButton
var service_note := ""
var note_until := 0
var gas_choice:CheckButton
var status: Label
var banner: Label
var core: RefCounted
var running := false
var brake := false
var pressed := ""
var cluster
var turn_signal := 0
var flash := false
var signal_ticks := 0
var turn_started := false
const ARROWS := {"W":KEY_UP,"S":KEY_DOWN,"A":KEY_LEFT,"D":KEY_RIGHT}
const UserOptions = preload("res://traffic/options.gd")
var traffic
var pedestrians
var walk_choice:CheckButton
var traffic_choice:OptionButton
var traffic_panel:PanelContainer
var menu
var recording_args := PackedStringArray()
var district
var live := false
var travel := {}
var gps
var street_map
var location: Label
var location_help: Label
var location_panel: ColorRect
var limit_sign: Label
var hints: Label
var credit: Label
var show_hints := true
var last_lookup := Vector2(INF,INF)
var approach := 0
var preview := false
var blocked_at := Vector2.INF
var blocked_spawn := false
var tunnel_end := false
var mapped_stop: Transform3D
var paved_stop: Transform3D
var has_pavement := false
var has_stop := false
var edge_notice_until := 0
const RETRY_BANNER := "SCENERY UNAVAILABLE     /     Arrow key to retry     /     Esc for main menu"
const KEYS := "THLBMQEFWSADXRPC"

func fail(message: String) -> void:
	push_error(message)
	running = false
	get_tree().quit(1)

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--smoke"):
		get_tree().change_scene_to_file.call_deferred("res://smoke.tscn")
		return
	if not ClassDB.class_exists("DriveCore"):
		fail("Missing drive extension")
		return
	core = ClassDB.instantiate("DriveCore")
	# Every interactive trip starts at the launcher. Automated runs may
	# specify an initial fixture, never a mid-drive relocation.
	var automated := DisplayServer.get_name()=="headless" or args.has("--replay") or OS.get_cmdline_args().has("--script")
	if args.has("--menu") or not automated:
		var output := args.find("--record")
		if output>=0: recording_args = args.slice(output,output+2)
		show_menu()
		return
	launch(args)

func show_menu() -> void:
	RenderingServer.global_shader_parameter_set("overlook",Vector4.ZERO)
	running = false
	get_tree().paused = false
	if record:
		record.close()
		record = null
	for node in get_children():
		remove_child(node)
		node.queue_free()
	car = null
	traffic = null
	pedestrians = null
	walk_choice = null
	traffic_choice = null
	traffic_panel = null
	district = null
	live = false
	has_stop = false
	has_pavement = false
	edge_notice_until = 0
	blocked_at = Vector2.INF
	tunnel_end = false
	blocked_spawn = false
	gps = null
	street_map = null
	camera = null
	compact = null
	cluster = null
	overhead = false
	preview = false
	pressed = ""
	previous = ""
	recovery = 0
	ticks = 0
	brake = false
	turn_signal = 0
	signal_ticks = 0
	turn_started = false
	flash = false
	last_lookup = Vector2(INF,INF)
	menu = preload("res://launcher.gd").new()
	menu.selected.connect(choose,CONNECT_ONE_SHOT)
	add_child(menu)

func choose(start: int):
	travel = menu.options.duplicate()
	if travel.get("blind",false):
		if trial_order.is_empty():
			trial_order = [0,1,2]
			trial_order.shuffle()
		travel.merge({"model":trial_order.pop_back(),"damage":false,"unlimited":true},true)
	if menu.saved_trip.has("drive"): travel.merge(menu.saved_trip.drive.options,true)
	if menu.offline_start: travel.online = false
	approach = start%100 if start>=100 else maxi(0,start)
	var trip := PackedStringArray(["--track" if start<0 else ("--seattle" if start>=200 else ("--elko" if start>=100 else "--missoula"))])
	trip.append_array(recording_args)
	recording_args.clear()
	launch(trip)
	menu.queue_free()
	menu = null

func launch(args: PackedStringArray):
	bindings = Bindings.validate(travel.get("bindings",{}))
	orbit = 0.
	tilt = 0.
	looking = false
	var paths := {}
	for flag in ["--replay","--capture","--record"]:
		var index := args.find(flag)
		if index < 0: continue
		if index+1>=args.size() or args[index+1].begins_with("--"):
			fail("Expected a path for "+flag)
			return
		var path := args[index+1].simplify_path()
		if path in paths.values():
			fail("Use different input and output files")
			return
		paths[flag] = path
	if paths.has("--replay"):
		playback = FileAccess.open(paths["--replay"],FileAccess.READ)
		if not playback or playback.get_length()==0:
			fail("Cannot read replay")
			return
	if paths.has("--capture"):
		capture = paths["--capture"]
		if not playback or DisplayServer.get_name()=="headless":
			fail("Capture requires replay and graphical display")
			return
	if paths.has("--record"):
		record = FileAccess.open(paths["--record"],FileAccess.WRITE)
		if not record:
			fail("Cannot write recording")
			return
		record.store_csv_line(["tick","keys","x","y","z","mph","gear","surface","camera","paused","wheels","handbrake","cruise_mph","turn","flash"])
	process_mode = Node.PROCESS_MODE_ALWAYS
	var world := Node3D.new()
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	if menu and menu.world:
		live = true
		district = preload("res://live/district.gd").new(menu.world)
		world.add_child(district)
	elif args.has("--elko") or args.has("--seattle"):
		var seattle := args.has("--seattle")
		var slot := args.find("--approach")
		if slot>=0:
			if slot+1>=args.size() or (args[slot+1] not in ["1","2","3","4"] and not (seattle and args[slot+1] in ["5","6","7"])):
				fail("Select Seattle approach 1–7" if seattle else "Select Elko approach 1–4")
				return
			approach = int(args[slot+1])-1
		district = load("res://missoula.gd").new(not seattle,seattle)
		if approach>=district.stream.manifest.spawns.size():
			district.free()
			push_warning("Seattle catalog or terrain unavailable" if seattle else "Elko catalog or terrain unavailable")
			show_menu()
			return
		configure_region()
		world.add_child(district)
	elif args.has("--missoula"):
		var start := args.find("--approach")
		if start >= 0:
			if start+1 >= args.size() or args[start+1] not in ["1","2","3","4","5","6","7","8","9"]:
				fail("Select approach 1–9")
				return
			approach = int(args[start+1])-1
		var named := args.find("--start")
		if named>=0:
			var names := ["limits","crossings","coffee","south","hamilton","north","polson"]
			if start>=0 or named+1>=args.size() or args[named+1] not in names:
				fail("Choose one named start or one approach")
				return
			approach = 9+names.find(args[named+1])
		district = load("res://missoula.gd").new()
		configure_region()
		world.add_child(district)
	else:
		practice = load("res://track.gd").new()
		world.add_child(practice)
	var saved:Dictionary = menu.saved_trip if menu else {}
	if saved:
		if not live:
			if saved.generated: district.extend(saved.origin,travel,true)
			else: district.saved_start = saved.start
		if generator():
			generator().settings.version = saved.version
			generator().start = saved.start
			generator().ready_to_drive = true
	elif district and not live and menu and menu.location and not menu.offline_start:
		var place:Dictionary = menu.location
		var exterior := preload("res://places/geo.gd").match_region(place)==300
		if not exterior and not place.has("start") and not district.locate(place,travel.get("reverse_start",false)):
			# Sparse coverage with no nearby installed road. Try the raw tile.
			world.remove_child(district)
			district.queue_free()
			var opts := travel.duplicate()
			opts.merge(place)
			live = true
			district = preload("res://live/district.gd").new(opts)
			world.add_child(district)
		else:
			if "--prepared-only" not in OS.get_cmdline_user_args(): district.extend(place,travel,exterior)
	car = load("res://car.gd").new()
	car.response = travel.get("response",100)*.01
	car.configure(travel.get("model",0))
	car.damage_enabled = travel.get("damage",true)
	note_until = 0
	car.unlimited = travel.get("unlimited",true)
	car.fuel_l = car.capacity_l*travel.get("tank",100)/100.
	car.abs_enabled = travel.get("abs_enabled",true)
	car.traction_control = travel.get("traction_control",true)
	if district:
		if approach>=district.start_points.size():
			push_warning("US 93 catalog unavailable. Using Brooks and Reserve.")
			approach = 0
		district.driver = car
		if not live and district.extension: district.extension.driver = car
		car.start_transform = district.spawn(approach)
	preview = approach in [10,11]
	car.transform = car.start_transform
	heading = -car.basis.z
	world.add_child(car)
	compact = preload("res://compact.gd").new()
	compact.model = 0 if travel.get("blind",false) else car.model
	car.add_child(compact)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-37,-46,0)
	light.light_color = Color("ffeed4")
	light.light_energy = 1.08
	light.shadow_enabled = true
	light.directional_shadow_max_distance = 130
	light.directional_shadow_blend_splits = true
	light.shadow_normal_bias = 1.1
	light.shadow_blur = 1.15
	add_child(light)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c9dcff")
	env.ambient_light_energy = .55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_density = .00065
	env.fog_light_color = Color("bdd3df")
	camera_height = INF
	camera = Camera3D.new()
	camera.environment = env
	if district:
		env.fog_density = .00009
		env.fog_sky_affect = .14
	conditions = preload("res://conditions.gd").new()
	conditions.setup(self,light,env)
	if saved.has("drive"):
		var weather = saved.drive.environment
		conditions.restore(weather if weather is Dictionary else {"hour":14.,"rate":0})
	camera.far = 21000 if district else 2500
	camera.near = .1
	add_child(camera)
	hud()
	if district:
		traffic = preload("res://traffic/traffic.gd").new()
		district.add_child(traffic)
		traffic.density = UserOptions.LEVELS[traffic_choice.selected]
		if saved.has("drive"): traffic.seed_value = saved.drive.seed
		traffic.setup(self)
		pedestrians = preload("res://traffic/pedestrians.gd").new()
		district.add_child(pedestrians)
		pedestrians.enabled = walk_choice.button_pressed
		pedestrians.setup(self)
		traffic.walkers = pedestrians
	motor_audio = preload("res://motor_audio.gd").new()
	car.add_child(motor_audio)
	motor_audio.setup(car,traffic,travel)
	motor_audio.weather = conditions.weather
	motor_audio.region = "open"
	if district and not live:
		motor_audio.region = "coast" if district.seattle else ("desert" if district.elko else "valley")
	lighting = preload("res://lighting.gd").new()
	add_child(lighting)
	lighting.setup(self)
	showers = preload("res://rain.gd").new()
	add_child(showers)
	spray = preload("res://spray.gd").new()
	add_child(spray)
	car.wetness = conditions.weather.wetness
	running = true
	resume_check = saved.has("drive")
	if saved: gps.restore(saved)
	if resume_check: preload("res://places/drive_state.gd").restore(self,saved.drive)
	view(1.0)
	if district: guard_scenery(Vector2(car.map_position.x,car.map_position.z),true)

func configure_region():
	if not menu: return
	if menu.saved_trip:
		district.stream.offline = true
		district.stream.pinned_only = true
		district.stream.allowed = menu.saved_trip.bands
		for id in district.stream.allowed: district.stream.manifest.bands[id] = district.stream.allowed[id]
	elif menu.offline_start:
		district.stream.use_pinned()
	elif menu.location and not district.stream.pinned_only and not district.stream.origin_port:
		# Address/coordinate drives can always read the installed game pack.
		# The live tile cache retains its own network restriction.
		district.stream.offline = false

func generator():
	if not district: return null
	return district if live else district.extension

# Stay in the current session on a cache miss. The paused world retains its
# velocity and camera until collision and terrain can be loaded together.
func guard_scenery(at: Vector2, at_spawn := false) -> bool:
	if district.available(at): return true
	blocked_at = at
	blocked_spawn = at_spawn
	get_tree().paused = true
	recovery = 0
	pressed = ""
	banner.text = blocked_message()
	update_hints()
	return false

func blocked_message() -> String:
	if has_stop and not blocked_spawn:
		return "SCENERY UNAVAILABLE     /     Arrow to retry     /     " + key_title("B") + " to go back     /     Esc for menu"
	return RETRY_BANNER

func local_stop(target: Transform3D) -> bool:
	var point := Vector2(target.origin.x,target.origin.z)
	district.focus(point,true)
	if not district.available(point): return false
	car.recover_at(target)
	street_map.reset_trail(false)
	heading = -target.basis.z
	turn_signal = 0
	preview = false
	recovery = 0
	last_lookup = Vector2.INF
	return true

func driving_bounds() -> Rect2:
	if generator():
		return preload("res://places/geo.gd").bounds(district.data.origin)
	return Rect2(district.terrain_grid.bounds).grow(-40)

func rebase():
	if not generator() or car.reset_pending: return
	var local := Vector2(car.position.x,car.position.z)
	if maxf(absf(local.x),absf(local.y))<16384.: return
	var shift := Vector3(snappedf(local.x,8192.),0,snappedf(local.y,8192.))
	car.map_origin += shift
	district.position = -car.map_origin
	car.position -= shift
	camera.position -= shift
	car.reset_physics_interpolation()
	district.reset_physics_interpolation()

func check_terrain(at: Vector2, back: bool) -> void:
	if car.reset_pending: return
	var bounds := driving_bounds()
	if not bounds.has_point(at):
		# Only the actual end of the collision raster requires a turnaround.
		var inner := bounds.grow(-18)
		var p := at.clamp(inner.position,inner.end)
		var inward := at.direction_to(p)
		var y: float = district.elevation(p.x,p.y)
		local_stop(Transform3D(Basis(Vector3.UP,atan2(-inward.x,-inward.y)),Vector3(p.x,y+.55,p.y)))
		edge_notice_until = ticks+240
		return
	if not street_map.inside(at) and not generator():
		if back and has_stop: local_stop(mapped_stop)
		return
	if not guard_scenery(at): return
	if district.seattle:
		# Old pinned bands and unsurveyed tunnels still need the approach stop.
		var forward := -Vector2(car.basis.z.x,car.basis.z.z)
		for pair in district.stream.manifest.get("portals",[]):
			var end := Vector2(pair[1][0],pair[1][1])
			if district.roads.open_portals.has(end): continue
			# The Union exit diverges within the I-5 portal's stop envelope.
			# Exempt only the mounted exit lane, never the mainline.
			if end.distance_squared_to(Vector2(406.092,1124.193))<.01 and district.roads.by_id.has("96260963"):
				var foot := Geometry2D.get_closest_point_to_segment(at,Vector2(416.796,1084.168),Vector2(403.559,1106.971))
				var exit_lane:Dictionary = district.roads.by_id["96260963"]
				var first:Array = exit_lane.points[0]
				var second:Array = exit_lane.points[1]
				var next := Geometry2D.get_closest_point_to_segment(at,Vector2(first[0],first[1]),Vector2(second[0],second[1]))
				if minf(foot.distance_to(at),next.distance_to(at))<2.9: continue
			var axis := Vector2(pair[0][0],pair[0][1]).direction_to(end)
			var ahead := (end-at).dot(axis)
			if ahead>0 and ahead<20 and absf((end-at).cross(axis))<9 and forward.dot(axis)>.8 and car.speed_mps>0:
				tunnel_end = true
				get_tree().paused = true
				pressed = ""
				update_hints()
				return
	if car.surface=="air" or car.basis.y.y<.85: return
	if not has_stop or mapped_stop.origin.distance_to(car.map_position)>12:
		mapped_stop = car.transform.translated(car.map_origin)
		mapped_stop.origin.y += .08
		has_stop = true
		if car.surface=="asphalt":
			paved_stop = mapped_stop
			has_pavement = true

func retry_scenery() -> bool:
	if generator() and not live: generator().focus(blocked_at,true)
	district.focus(blocked_at,true)
	if not district.available(blocked_at): return false
	if blocked_spawn:
		car.start_transform = district.spawn(approach)
		if not district.available(blocked_at): return false
		car.recover()
		street_map.reset_trail(not resume_check)
		heading = -car.start_transform.basis.z
		turn_signal = 0
		preview = approach in [10,11]
	blocked_at = Vector2.INF
	blocked_spawn = false
	last_lookup = Vector2.INF
	return true

func label(layer: CanvasLayer, pos: Vector2, extent: Vector2, size: int, color: String, value: String) -> Label:
	var l := Label.new()
	layer.add_child(l)
	l.position = pos
	l.size = extent
	l.text = value
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color",Color(color))
	l.add_theme_font_size_override("font_size",size)
	return l

func set_traffic(index:int):
	if not traffic or index<0 or index>=UserOptions.LEVELS.size(): return
	traffic_choice.select(index)
	traffic.density = UserOptions.LEVELS[index]
	travel.traffic = index
	walk_choice.disabled = index==0
	if index==0: pedestrians.clear()
	if gps: gps.next_eta = 0
	save_road_options()

func set_pedestrians(enabled:bool):
	if not pedestrians: return
	walk_choice.set_pressed_no_signal(enabled)
	pedestrians.enabled = enabled
	if not enabled: pedestrians.clear()
	save_road_options()

func save_road_options():
	var geo = preload("res://places/geo.gd")
	var state := geo.prefs()
	state.options.damage = car.damage_enabled
	state.options.unlimited = car.unlimited
	if district and not traffic_choice.disabled: state.options.traffic = traffic_choice.selected
	state.options.pedestrians = walk_choice.button_pressed
	if not geo.save(state):
		banner.text = "Traffic settings apply to this drive only"

func condition_option(key:String,value):
	travel[key] = value
	var geo = preload("res://places/geo.gd")
	var prefs := geo.prefs()
	prefs.options[key] = value
	if not geo.save(prefs): push_warning("Drive settings only apply to this session")
	conditions.update()

func road_options(layer:CanvasLayer):
	var users := UserOptions.new()
	var index:int = travel.get("traffic",2)
	if playback or record or "--no-traffic" in OS.get_cmdline_user_args(): index = 0
	users.setup(index,travel.get("pedestrians",true))
	walk_choice = users.pedestrians
	walk_choice.toggled.connect(set_pedestrians)
	traffic_choice = users.choice
	traffic_choice.disabled = record!=null or "--no-traffic" in OS.get_cmdline_user_args()
	traffic_choice.item_selected.connect(set_traffic)
	traffic_panel = PanelContainer.new()
	var background := StyleBoxFlat.new()
	background.bg_color = Color("0d192cf7")
	background.set_corner_radius_all(12)
	background.set_content_margin_all(14)
	traffic_panel.add_theme_stylebox_override("panel",background)
	var row := HBoxContainer.new()
	row.add_child(users)
	users.visible = district!=null
	gas_choice = CheckButton.new()
	gas_choice.text = "Unlimited gas"
	gas_choice.button_pressed = car.unlimited
	gas_choice.toggled.connect(func(enabled):
		car.unlimited = enabled
		travel.unlimited = enabled
		save_road_options())
	row.add_child(gas_choice)
	damage_choice = CheckButton.new()
	damage_choice.text = "Damage"
	damage_choice.button_pressed = car.damage_enabled
	damage_choice.toggled.connect(func(enabled):
		car.damage_enabled = enabled
		travel.damage = enabled
		if traffic and not enabled:
			for other in traffic.cars: other.damage = 0.
		save_road_options())
	row.add_child(damage_choice)
	var controls := VBoxContainer.new()
	controls.add_child(row)
	conditions.controls(controls,condition_option)
	if travel.get("blind",false):
		row.hide()
		var reveal := Button.new()
		reveal.name = "Reveal"
		reveal.text = "Blind test    /    Reveal car"
		reveal.pressed.connect(func():
			reveal.text = car.spec.title+"    /    Esc for menu"
			reveal.disabled = true)
		controls.add_child(reveal)
	if district and not playback:
		var save := Button.new()
		save.name = "Checkpoint"
		save.text = "Save current drive"
		save.pressed.connect(func():
			if not get_tree().paused or not traffic_panel.visible: return
			var source = generator().cache if live else district.stream
			var store = preload("res://places/saved_trips.gd").new(source,not live)
			var result:Dictionary = store.capture(gps,true)
			save.text = result.message
			save.disabled = result.ok)
		controls.add_child(save)
		traffic_panel.visibility_changed.connect(func():
			save.text = "Save current drive"
			save.disabled = false)
	traffic_panel.add_child(controls)
	layer.add_child(traffic_panel)
	traffic_panel.position = Vector2(640-traffic_panel.get_combined_minimum_size().x*.5,184)
	traffic_panel.hide()

func hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	cluster = preload("res://cluster.gd").new()
	cluster.position = Vector2(956,26)
	layer.add_child(cluster)
	if district:
		location_panel = ColorRect.new()
		location_panel.name = "LocationPanel"
		location_panel.position = Vector2(26,26)
		location_panel.size = Vector2(407,67)
		location_panel.color = Color("0d192cee")
		layer.add_child(location_panel)
		location = label(layer,Vector2(42,32),Vector2(387,26),17,"ffffff","")
		location.clip_text = true
		location.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		location_help = label(layer,Vector2(42,59),Vector2(387,26),14,"93e2eb","")
		credit = label(layer,Vector2(336,632),Vector2(914,26),13,"ffffff","© OpenStreetMap contributors  ·  openstreetmap.org/copyright  ·  USGS 3DEP  ·  USDA NAIP")
		if district.stream.grid: credit.text = "© OpenStreetMap contributors  ·  openstreetmap.org/copyright  ·  USGS 3DEP"
		if generator(): credit.text = "OpenFreeMap  ·  © OpenMapTiles  ·  © OpenStreetMap contributors  ·  Mapzen elevation  ·  USDA NAIP"
		if district.seattle: credit.text += "  ·  US Census Bureau"
		credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		credit.add_theme_constant_override("outline_size",4)
		street_map = preload("res://street_map.gd").new()
		street_map.district = district
		street_map.car = car
		street_map.size = Vector2(262,188)
		street_map.position = Vector2(26,103)
		street_map.clip_contents = true
		street_map.visible = false
		layer.add_child(street_map)
	var panel := Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("0d192cee")
	style.set_corner_radius_all(12)
	panel.add_theme_stylebox_override("panel",style)
	panel.position = Vector2(26,586)
	panel.size = Vector2(292,108)
	layer.add_child(panel)
	speed = label(layer,Vector2(39,591),Vector2(104,66),51,"ffffff","0")
	speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label(layer,Vector2(152,613),Vector2(60,30),17,"93e2eb","MPH")
	limit_sign = label(layer,Vector2(221,595),Vector2(84,46),16,"ffffff","")
	limit_sign.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status = label(layer,Vector2(51,652),Vector2(252,26),15,"d9e8fc","")
	var driving := "WASD / Arrows" if bindings.W==KEY_W and bindings.A==KEY_A and bindings.S==KEY_S and bindings.D==KEY_D else "Arrows"
	hints = label(layer,Vector2(335,655),Vector2(915,35),16,"ffffff",driving+"  Drive   %s  Handbrake   %s %s  Signals    %s  Cruise    %s  View    Hold %s  Reset    %s  Pause    %s  Hints"%[key_title("X"),key_title("Q"),key_title("E"),key_title("F"),key_title("C"),key_title("R"),key_title("P"),key_title("Hints")])
	hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hints.add_theme_constant_override("outline_size",5)
	banner = label(layer,Vector2(0,77),Vector2(1280,60),28,"ffffff","")
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_constant_override("outline_size",7)
	service = label(layer,Vector2(31,542),Vector2(1000,35),18,"ffffff","")
	service.add_theme_constant_override("outline_size",6)
	conditions.clock = label(layer,Vector2(875,108),Vector2(375,32),17,"ffffff","")
	conditions.clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	conditions.clock.add_theme_constant_override("outline_size",5)
	conditions.update()
	if travel.get("large",false):
		for item in [status,limit_sign,service,conditions.clock,hints,location,location_help]:
			if is_instance_valid(item): item.add_theme_font_size_override("font_size",roundi(item.get_theme_font_size("font_size")*1.22))
		status.position.x = 39
		status.size.x = 276
		cluster.scale = Vector2.ONE*1.2
		cluster.position.x -= 60
		hints.text = "Arrows  Drive    %s  Handbrake    %s  View    Hold %s  Reset    %s  Pause    %s  Hints"%[key_title("X"),key_title("C"),key_title("R"),key_title("P"),key_title("Hints")]
	if hints.get_minimum_size().x>915:
		hints.text = "Arrows  Drive    %s  Handbrake    %s  Cruise    %s  View    Esc  Pause    %s  Hints"%[key_title("X"),key_title("F"),key_title("C"),key_title("Hints")]
	road_options(layer)
	if district and not playback:
		gps = preload("res://places/gps.gd").new()
		add_child(gps)
		gps.setup(self)
		if travel.get("large",false): gps.guidance.scale.x = .91
		gps.guidance.visibility_changed.connect(func(): banner.position.y = 106 if gps.guidance.visible else 77)
	update_hints()

func update_hints() -> void:
	if get_tree().paused:
		looking = false
		orbit = 0.
		tilt = 0.
	hints.visible = show_hints
	traffic_panel.visible = get_tree().paused and not blocked_at.is_finite() and not tunnel_end and not playback and not (gps and gps.panel.visible)
	if not district: return
	credit.visible = show_hints or get_tree().paused
	location_help.visible = show_hints
	location_panel.size.y = 67 if show_hints else 40
	street_map.position.y = 103 if show_hints else 76

func key_title(action:String) -> String:
	return Bindings.title(bindings[action])

func _input(event: InputEvent) -> void:
	if playback: return
	if running and not get_tree().paused and not overhead and not preview:
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_RIGHT:
			looking = event.pressed
		if event is InputEventMouseMotion and looking:
			orbit = clampf(orbit-event.relative.x*.006,-PI,PI)
			tilt = clampf(tilt+event.relative.y*.012,-1.5,4.)
	if not event is InputEventKey or not event.pressed or event.echo: return
	var code: Key = event.physical_keycode if event.physical_keycode else event.keycode
	if gps and gps.panel.visible:
		if code==KEY_ESCAPE:
			gps.close()
			get_viewport().set_input_as_handled()
		return
	if gps and code==bindings.G:
		gps.open()
		get_viewport().set_input_as_handled()
		return
	if code == bindings.Quality and running and generator():
		generator().set_quality((generator().quality+1)%3)
		return
	if code == bindings.Hints and running:
		show_hints = not show_hints
		update_hints()
		get_viewport().set_input_as_handled()
		return
	if code == KEY_ESCAPE or (running and code==bindings.P):
		get_viewport().set_input_as_handled()
		if menu and menu.planner:
			menu.planner.leave()
		elif menu:
			get_tree().quit()
		elif running and get_tree().paused:
			show_menu()
		elif running:
			get_tree().paused = true
			update_hints()
			recovery = 0
			pressed = "P"
		return
	if not running: return
	if get_tree().paused:
		if tunnel_end: return
		if code==bindings.B and blocked_at.is_finite() and has_stop and not blocked_spawn:
			# A missing strip can truncate pavement before its first owned cell.
			var target := mapped_stop
			if has_pavement and paved_stop.origin.distance_to(car.map_position)<250:
				target = paved_stop
			if local_stop(target):
				blocked_at = Vector2.INF
				get_tree().paused = false
				pressed = ""
				update_hints()
			return
		if not ARROWS.values().has(code): return
		if blocked_at.is_finite() and not retry_scenery(): return
		get_tree().paused = false
		update_hints()
		pressed = "P"
	for k in KEYS:
		if code == bindings[k] or code == ARROWS.get(k,-1): pressed += k

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and running and not playback:
		get_tree().paused = true
		update_hints()
		pressed = "P"
		recovery = 0

func station_points() -> Dictionary:
	if not district: return {Vector2(2.5,0):0.}
	var points:Dictionary = {} if live else district.pumps.duplicate()
	var source = generator()
	if source:
		for tile in source.tiles.values(): points.merge(tile.get("pumps",{}))
	return points

func at_pump() -> bool:
	if car.unlimited or car.surface=="air" or car.reset_pending: return false
	var here:Vector3 = car.map_position
	var pumps := station_points()
	for p in pumps:
		if Vector2(here.x,here.z).distance_squared_to(p)<=36. and absf(here.y-pumps[p])<2.: return true
	return false

func fuel_input(keys:String,dt:float):
	if street_map and ticks%30==0:
		street_map.pumps = station_points()
		if street_map.visible: street_map.ink.queue_redraw()
	service.text = ""
	var near := at_pump()
	if "F" in keys:
		if near and car.linear_velocity.length()<=.25: car.fill(dt)
		elif not "F" in previous: car.toggle_cruise()
	if not car.unlimited:
		service.text = "%.2f gal   /   ~%d mi"%[car.fuel_l/car.L_PER_GALLON,roundi(car.range_miles)]
		if near: service.text += "     Stop and hold " + key_title("F") + " to fill"
		elif car.fuel_l<=0.: service.text += "     Empty    /    " + key_title("T") + " to tow"
	if car.damage_enabled:
		service.text += "    Condition %d%%"%ceili((1.-car.damage)*100)
		if car.damage>0.: service.text += "    Stop   /   " + key_title("H") + " repair   " + key_title("T") + " tow"
	if car.linear_velocity.length()<=1. and not car.reset_pending:
		if "H" in keys and not "H" in previous:
			car.damage = 0.
		if "T" in keys and not "T" in previous:
			if Roadside.tow(self): service_note = "Towed and repaired    /    Hold " + key_title("F") + " at the pump"
			else:
				car.damage = 0.
				if not car.unlimited: car.fuel_l = maxf(car.fuel_l,car.L_PER_GALLON)
				service_note = "No clear station    /    Roadside repair and emergency fuel"
			note_until = ticks+150
	if ticks<note_until: service.text = service_note

func _physics_process(_delta: float) -> void:
	if not running or (gps and gps.panel.visible): return
	var keys := ""
	if playback:
		if playback.get_position() >= playback.get_length():
			finish()
			return
		keys = playback.get_line().strip_edges().to_upper()
		for k in keys:
			if not k in KEYS:
				fail("Unknown replay key at tick %s" % ticks)
				return
	else:
		for k in KEYS:
			if (k!="P" and Input.is_physical_key_pressed(bindings[k])) or k in pressed or (k in ARROWS and Input.is_physical_key_pressed(ARROWS[k])):
				keys += k
		pressed = ""
	# Command files use P as a pause toggle. Live Escape is a menu action.
	if playback and not blocked_at.is_finite() and "P" in keys and not "P" in previous:
		get_tree().paused = not get_tree().paused
	if not get_tree().paused:
		if resume_check:
			if car.reset_pending: return
			if not Roadside.clear_pose(car,car.start_transform,traffic,false):
				show_menu()
				menu.picker.notice.text = "Saved position obstructed. Choose another drive."
				return
			resume_check = false
		var target = car.rollover_target(_delta)
		if target!=null:
			if district:
				if not local_stop(target): guard_scenery(Vector2(target.origin.x,target.origin.z))
			else:
				car.recover_at(target)
				heading = -target.basis.z
				turn_signal = 0
				recovery = 0
	if district and not get_tree().paused:
		rebase()
		var at := Vector2(car.map_position.x,car.map_position.z)
		if not car.reset_pending: street_map.record_point(at)
		check_terrain(at,"B" in keys and not "B" in previous)
	if not get_tree().paused:
		conditions.advance(_delta)
		car.wetness = conditions.weather.wetness
		RenderingServer.global_shader_parameter_set("road_wetness",car.wetness)
		spray.sync(self)
		if not district:
			practice.road_material.roughness = lerpf(.96,.21,car.wetness)
			practice.road_material.metallic = car.wetness*.29
		if "L" in keys and not "L" in previous:
			lighting.mode = (lighting.mode+1)%3
			if not playback: condition_option("lights",lighting.mode)
		lighting.update(self,_delta)
		if "C" in keys and not "C" in previous: overhead = not overhead
		fuel_input(keys,_delta)
		for k in ["Q","E"]:
			if k in keys and not k in previous:
				var direction := -1 if k=="Q" else 1
				turn_signal = 0 if turn_signal == direction else direction
				signal_ticks = 0
				turn_started = false
		if turn_signal:
			var angle: float = -car.steer * turn_signal
			if angle > .075 and absf(car.speed_mps) > 1: turn_started = true
			if turn_started and angle < .015: turn_signal = 0
		recovery = recovery+1 if "R" in keys else 0
		var reset := recovery==60
		if preview and ("W" in keys or "S" in keys or "C" in keys or "A" in keys or "D" in keys):
			preview = false
			last_lookup = Vector2(INF,INF)
		if district:
			if "M" in keys and not "M" in previous:
				street_map.visible = not street_map.visible
			var p := Vector2(car.map_position.x,car.map_position.z)
			if ticks%8 == 0 or last_lookup.distance_squared_to(p)>100:
				location.text = street_map.road_label(p,-Vector2(car.basis.z.x,car.basis.z.z).normalized())
				limit_sign.text = "LIMIT\n%d"%street_map.posted_mph if street_map.posted_mph else ""
				location_help.text = "Mapped roads end nearby" if street_map.near_edge(p) else key_title("M") + "   Map"
				if generator() and (live or not generator().chart.installed(p)):
					var detail:String = ["Auto","Low","High"][generator().quality]
					location_help.text = key_title("M")+"  Map    /    "+key_title("Quality")+"  %s    /    %s    /    %.1f MiB"%[detail,generator().picture,generator().transferred/1048576.]
				if not street_map.inside(p) and not generator():
					location_help.text = "Beyond map   /   " + key_title("B") + " to return to mapped area" if has_stop else "Beyond mapped roads"
				if not generator() and not Rect2(district.terrain_grid.bounds).grow(-180).has_point(p):
					location_help.text = "Terrain ends ahead   /   Turn back"
				if ticks<edge_notice_until: location_help.text = "Terrain limit   /   Turned back nearby"
				if preview: location_help.text = ("Crossings" if approach==10 else "Hunter Bay Coffee")+"    /    ↑ or " + key_title("W") + " to drive"
				elif approach==9 and p.distance_to(Vector2(-836,424))<165:
					location_help.text = "Missoula city limits    /    Northbound US 93"
				last_lookup = p
			if reset:
				car.start_transform = district.spawn(approach)
				var origin: Vector3 = car.start_transform.origin
				if not guard_scenery(Vector2(origin.x,origin.z),true): return
		if reset:
			has_stop = false
			has_pavement = false
			preview = approach in [10,11]
			car.recover()
			if street_map: street_map.reset_trail(true)
			turn_signal = 0
			heading = -car.start_transform.basis.z
		car.command("W" in keys,"S" in keys,"A" in keys,"D" in keys,"X" in keys)
		brake = car.brake > 0 or car.parking
		flash = turn_signal != 0 and signal_ticks % 40 < 20
		signal_ticks += 1
		var target := roundi(core.call("mph",car.cruise_speed)) if car.cruise_active else 0
		cluster.update_state(car.parking,target,turn_signal if flash or travel.get("reduced",false) else 0)
		compact.signal_lights(turn_signal if flash else 0)
		if traffic:
			if car.reset_pending:
				traffic.clear()
				pedestrians.clear()
			else:
				pedestrians.tick(_delta)
				traffic.adapt(car.wetness,conditions.weather.rain,1.-conditions.daylight)
				traffic.tick(_delta)
	previous = keys
	ticks += 1
	var mph: float = core.call("mph",absf(car.speed_mps))
	speed.text = str(roundi(mph))
	status.text = "%s   /   %s   /   %d RPM" % ["R" if car.gear<0 else "D"+str(car.gear),car.surface.to_upper(),car.rpm]
	banner.text = "PAUSED     /     Arrow key to resume     /     Esc for main menu" if get_tree().paused else ("RESETTING   %d%%" % mini(100,recovery*100/60) if recovery>0 else "")
	if tunnel_end: banner.text = "TUNNEL NOT AVAILABLE     /     Esc for main menu"
	if blocked_at.is_finite(): banner.text = blocked_message()
	if record:
		var p: Vector3 = car.map_position
		record.store_csv_line([str(ticks),keys,str(p.x),str(p.y),str(p.z),str(mph),str(car.gear),car.surface,"overhead" if overhead else "chase",str(get_tree().paused),JSON.stringify(car.wheel_data),str(cluster.parking),str(cluster.target),str(turn_signal),str(flash)])
		if ticks%60==0: record.flush()

func _process(delta: float) -> void:
	if running and generator() and blocked_at.is_finite():
		var gen = generator()
		if blocked_spawn and gen.ready_to_drive and (live or gen.external_start):
			blocked_at = Vector2(gen.start.origin.x,gen.start.origin.z)
			if retry_scenery():
				get_tree().paused = false
				update_hints()
		elif gen.failure:
			banner.text = str(gen.failure).left(56)+"   /   Arrow to retry   /   Esc for menu"
		elif not blocked_spawn and district.available(blocked_at):
			banner.text = "Ready   /   Arrow to continue   /   Esc for menu"
		else:
			banner.text = "Preparing scenery…   /   Esc for menu"
	if running and not get_tree().paused:
		view(delta)
		showers.sync(camera,conditions.weather,car.map_origin)

func view(delta: float) -> void:
	RenderingServer.global_shader_parameter_set("overlook",Vector4(car.position.x,car.position.y,car.position.z,float(overhead and not preview)))
	compact.sync(car,delta,brake)
	var f: Vector3 = -car.basis.z
	f.y = 0
	var travel_axis:Vector3 = car.linear_velocity.slide(Vector3.UP)
	var reduced:bool = travel.get("reduced",false)
	var damping:float = travel.get("damping",100)*.01
	if not reduced and car.speed_mps>4. and f.dot(travel_axis)>0.:
		f = f.lerp(travel_axis.normalized(),.28*smoothstep(4.,20.,car.speed_mps))
	if f.length_squared()>.01:
		heading = heading.rotated(Vector3.UP,heading.signed_angle_to(f.normalized(),Vector3.UP)*(1-exp(-9*delta/damping))).normalized()
	var pos: Vector3 = car.position
	if absf(pos.y-camera_height)>1.5 or car.reset_pending: camera_height = pos.y
	camera_height = lerpf(camera_height,pos.y,1.-exp((-6. if reduced else -15.)*delta/damping))
	pos.y = camera_height
	if preview:
		var coffee := approach==11
		var spot := Vector2(2816.6,-4618.8) if coffee else Vector2(3613.401,-4271.828)
		var target:Vector3 = Vector3(spot.x,district.elevation(spot.x,spot.y)+(2.65 if coffee else 1.65),spot.y)-car.map_origin
		camera.fov = 43 if coffee else 39
		camera.look_at_from_position(target+(Vector3(4.9,.34,12.8) if coffee else Vector3(4.8,.32,6.6)),target)
		return
	camera.fov = 58 if overhead else 65
	var gaze := heading
	var pitch := 0.
	var back := 6.9 if reduced else 6.9+.7*smoothstep(12.,44.,absf(car.speed_mps))
	if not reduced and not overhead and district and district.seattle and district.enhanced and approach in [5,6]:
		# Brief establishing angle. Blend back into the normal chase view
		# as the car leaves the landmark start, without changing steering.
		var weight := 1.-smoothstep(0.,35.,car.map_position.distance_to(car.start_transform.origin))
		gaze = heading.rotated(Vector3.UP,weight*(-.31 if approach==5 else -.76))
		pitch = weight*(3.10 if approach==5 else 1.8)
		back += weight*3.1
		if approach==5: camera.fov += weight*8.
	if overhead:
		looking = false
		orbit = 0.
		tilt = 0.
	elif not looking:
		orbit = lerpf(orbit,0.,1.-exp(-8.*delta/damping))
		tilt = lerpf(tilt,0.,1.-exp(-8.*delta/damping))
	gaze = gaze.rotated(Vector3.UP,orbit)
	var eye := pos - gaze*back + Vector3.UP*(2.85+tilt)
	if overhead:
		eye = pos + Vector3.UP*23 - heading*5
	else:
		var query := PhysicsRayQueryParameters3D.create(pos+Vector3.UP,eye,1,[car.get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit: eye = hit.position + hit.normal*.25
	camera.look_at_from_position(eye,pos+gaze*(4 if overhead else 3)+Vector3.UP*(.36+pitch))

func finish() -> void:
	running = false
	if record: record.close()
	if capture:
		await RenderingServer.frame_post_draw
		if get_viewport().get_texture().get_image().save_png(capture)!=OK:
			fail("Capture failed")
			return
	print("Replay ticks=",ticks," position=",car.map_position," fps=",Engine.get_frames_per_second())
	get_tree().quit()
