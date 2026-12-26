# Run with Godot --headless --path game --script "$PWD/tests/review/selector.gd"
extends SceneTree

const EXPECTED = {
	"Missoula": {"XXX":10, "Coffee":11, "Bridge":7, "Brooks":0, "Limits":9, "Lolo":5},
	"Highway": {"South":12, "Hamilton":13, "North":14, "Polson":15},
	"Elko": {"ElkoEast":100, "ElkoWest":101, "ElkoHills":102, "ElkoCity":103},
	"Seattle": {"Union":200,"Lake":201,"Fourth":202,"Floating":203,"Mercer":204,"Needle":205,"Wheel":206},
	"Track": {"Circuit":-1}
}
var failures := 0
var arrivals := []
var menu

func _initialize():
	run.call_deferred()

func check(ok: bool, msg: String):
	if not ok:
		printerr("FAIL ",msg)
		failures += 1

func lookup(id: String):
	var found = menu.find_children(id,"Button",true,false)
	return found[0] if found.size()==1 else null

func target(id: String, side: int) -> Vector2:
	var b = lookup(id)
	if not b or not b.is_visible_in_tree() or b.disabled:
		check(false,"missing enabled button " + id)
		return Vector2.ZERO
	var box: Rect2 = b.get_global_rect()
	var view := root.get_visible_rect()
	check(view.encloses(box) and box.has_area(),"outside viewport "+id)
	if side == -1: check(box.end.x <= view.get_center().x,"scenery outside left half "+id)
	if side == 1: check(box.position.x >= view.get_center().x,"start outside right half "+id)
	return box.get_center()

func pointer(at: Vector2, down: bool, key:=MOUSE_BUTTON_LEFT):
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	root.push_input(motion,true)
	var button := InputEventMouseButton.new()
	button.position = at
	button.global_position = at
	button.button_index = key
	button.pressed = down
	root.push_input(button,true)

func click(at: Vector2, key:=MOUSE_BUTTON_LEFT):
	pointer(at,true,key)
	pointer(at,false,key)

func run():
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var args := OS.get_cmdline_user_args()
	if args.size()==2:
		root.size = Vector2i(int(args[0]),int(args[1]))
	await process_frame
	print("Testing ",root.get_visible_rect())
	var count := 0
	for area in EXPECTED:
		for id in EXPECTED[area]:
			arrivals.clear()
			menu = load("res://launcher.gd").new()
			root.add_child(menu)
			menu.selected.connect(func(n): arrivals.append(n))
			await process_frame
			check(menu.find_children("*","Button",true,false).size()==1+EXPECTED.size(),"initial scenery only")
			for next_area in ["Track","Seattle","Elko","Seattle","Missoula","Highway",area,area]:
				click(target(next_area,-1))
				check(menu.find_children("*","Button",true,false).size()==1+EXPECTED.size()+EXPECTED[next_area].size()+int(next_area!="Track"),"unexpected buttons")
				for a in EXPECTED:
					for k in EXPECTED[a]:
						if a == next_area: target(k,1)
						else: check(lookup(k)==null,"stale choice "+k+" in "+next_area)
			var at := target(id,1)
			click(at,MOUSE_BUTTON_RIGHT)
			pointer(at,true)
			pointer(Vector2.ONE,false)
			click(Vector2.ONE)
			for i in 3: await process_frame
			check(arrivals.is_empty(),"premature launch "+id)
			click(at)
			click(at)
			click(target("Track",-1))
			for i in 4: await process_frame
			check(arrivals==[EXPECTED[area][id]],"selection "+id+" received "+str(arrivals))
			menu.queue_free()
			await process_frame
			count += 1
	print("Selector cases ",count," failures ",failures)
	quit(int(failures>0))
