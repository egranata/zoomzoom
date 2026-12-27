extends SceneTree
const Weather = preload("res://weather.gd")
const Geo = preload("res://places/geo.gd")
var failed := false

func verify(ok:bool,reason:String):
	if not ok:
		failed = true
		push_error(reason)

func _initialize(): run.call_deferred()

func model():
	var a = Weather.new()
	a.setup({"weather_seed":999999,"weather":2,"changing":true})
	verify(a.rain==1 and a.cloud==1,"wet start")
	a.advance(89.99)
	verify(a.target==2 and a.step==0,"early change")
	a.advance(.02)
	verify(a.target!=2 and a.step==1 and a.rain>.99,"abrupt transition")
	a.advance(8.)
	var left = a.rain
	a.set_target(2)
	a.advance(.01)
	verify(absf(a.rain-left)<.001,"interrupted transition")
	var b = Weather.new()
	b.restore(a.snapshot())
	verify(is_equal_approx(b.rain,a.rain) and is_equal_approx(b.cloud,a.cloud),"mid-transition restore")
	a.advance(622.)
	for i in 2488: b.advance(.25)
	verify(a.target==b.target and a.step==b.step and absf(a.rain-b.rain)<.00001 and absf(a.wind_time-b.wind_time)<.00001,"partition invariance")
	var original = a.snapshot()
	for dt in [INF,-INF,NAN,-5.,0.,1e20]: a.advance(dt)
	for i in [-1,7]: a.set_target(i)
	verify(a.snapshot()==original,"invalid command")
	var sequences := {}
	for seed_value in [0,1,2,3,999999]:
		var weather = Weather.new()
		weather.setup({"weather_seed":seed_value,"changing":true})
		var signature := ""
		for step in 14:
			weather.advance(90.)
			signature += str(weather.target)
		print("seed ",seed_value," ",signature)
		sequences[signature] = true
	verify(sequences.size()>2,"seed diversity")
	a.changing = false
	a.set_target(0)
	a.advance(3600.)
	verify(a.rain==0 and a.cloud==0 and a.target==0,"fixed clear")
	for pair in [["target",3],["seed",-1],["age",90.],["from_cloud",NAN],["wind_time",600.],["changing",1]]:
		var bad = a.snapshot()
		bad[pair[0]] = pair[1]
		verify(not Weather.valid(bad),"bad "+pair[0])

func controls(panel:Node,index:int,seed_value:int,changing:bool):
	var selector = panel.find_child("Weather",true,false)
	selector.select(index)
	selector.item_selected.emit(index)
	panel.find_child("Seed",true,false).value = seed_value
	panel.find_child("Changing",true,false).button_pressed = changing

func run():
	model()
	if "--menu" not in OS.get_cmdline_user_args() or FileAccess.file_exists(Geo.FILE) or OS.get_environment("XDG_DATA_HOME").is_empty() or not Geo.offline():
		quit(2)
		return
	var game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.conditions_panel()
	var panel = game.menu.planner
	controls(panel,2,0,true)
	panel.find_child("Apply",true,false).pressed.emit()
	var opts = Geo.prefs().options
	verify(opts.weather==2 and opts.changing and opts.weather_seed==0,"weather preferences")
	game.menu.options.merge({"hour":12,"rate":0,"traffic":0},true)
	game.menu.start_place(Geo.places()[18])
	for i in 25: await physics_frame
	var weather = game.conditions.weather
	verify(weather.rain==1. and weather.wind_time>0 and game.conditions.hour==12.,"independent controls")
	var shift := Vector3(-8192,0,16384)
	var before = game.camera.position
	game.camera.position -= shift
	game.showers.sync(game.camera,weather,shift)
	var adjusted = game.showers.shader.get_shader_parameter("chart_shift")
	verify(game.showers.visible and (game.camera.position+adjusted).posmod(40.).distance_to(before.posmod(40.))<.01,"drop phase after rebase")
	game.camera.position = before
	game.showers.sync(game.camera,weather,Vector3.ZERO)
	var haze = game.camera.environment.fog_density
	paused = true
	game.update_hints()
	controls(game.traffic_panel,0,999999,false)
	var snapshot = weather.snapshot()
	for i in 25: await physics_frame
	verify(snapshot==weather.snapshot(),"pause drift")
	paused = false
	game.update_hints()
	weather.advance(8.)
	for i in 5: await physics_frame
	paused = true
	game.update_hints()
	var mid = weather.rain
	var button = game.traffic_panel.find_child("Checkpoint",true,false)
	button.pressed.emit()
	verify(button.disabled and mid>.45 and mid<.55,"halfway checkpoint")
	game.show_menu()
	await process_frame
	game.menu.show_trips()
	panel = game.menu.planner
	panel.select(0)
	panel.start()
	verify(absf(game.conditions.weather.rain-mid)<.000001 and game.conditions.weather.seed_value==999999,"restored blend")
	game.conditions.weather.advance(30.)
	for i in 30: await physics_frame
	verify(not game.showers.visible and game.conditions.weather.rain==0 and game.camera.environment.fog_density<haze,"visibility recovery")
	print("Weather review failures ",failed)
	quit(int(failed))
