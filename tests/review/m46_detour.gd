extends SceneTree

const Index = preload("res://places/streets.gd")
const Geo = preload("res://places/geo.gd")
var failures := 0

func _initialize(): run.call_deferred()

func check(ok:bool,msg:String):
	if not ok:
		failures+=1
		printerr("FAIL ",msg)

func run():
	if not OS.get_environment("XDG_DATA_HOME"): quit(2); return
	for pair in [["Seward Park Avenue South","Bellevue Way Northeast"],["Island Crest Way","East Marginal Way South"]]:
		var game = preload("res://main.tscn").instantiate()
		root.add_child(game)
		await process_frame
		var start:Dictionary = Index.lookup(pair[0]+", Seattle")[0]
		var goal:Dictionary = Index.lookup(pair[1]+", Seattle")[0]
		game.menu.picker.online.button_pressed=false
		game.menu.start_place(start)
		for i in 12: await physics_frame
		var gps = game.gps
		gps.open()
		gps.picker.online.button_pressed=false
		gps.plan(goal)
		var limit:=Time.get_ticks_msec()+60000
		while gps.worker and Time.get_ticks_msec()<limit: await process_frame
		print(pair," ",game.car.map_position," to ",Geo.project(game.district.data.origin,goal)," ",gps.note.text)
		check(not gps.pending.is_empty(),"no installed cross-lake plan")
		if gps.pending:
			var crossing := false
			for p in gps.pending.points:
				if p.y < -1400 and p.x>4800 and p.x<6200: crossing = true
			check(crossing,"missing SR 520 detour")
			gps.accept()
			check(not paused and gps.remaining>9000.,"short or missing guidance")
		check(game.district.stream.attempts==0,"unexpected network")
		game.free()
		paused=false
		await process_frame
	print("Detour failures ",failures)
	quit(int(failures>0))
