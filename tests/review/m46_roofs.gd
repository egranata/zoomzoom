extends SceneTree

const District = preload("res://missoula.gd")
const SITES := [
	{"707080612":Vector2(-4433.40,-76527.51),"881765685":Vector2(-4353.39,-76090.30),
	"707080606":Vector2(-4338.41,-75744.03),"707072837":Vector2(-3603.99,-36361.48),
	"449496091":Vector2(-2340.26,-9574.33),"698413645":Vector2(-8806.88,65962.90),
	"698413644":Vector2(-8794.19,65977.36)},
	{"1290671211":Vector2(-278.57,-1632.93),"824681058":Vector2(-2277.82,-602.39),
	"1087634409":Vector2(458.28,-552.66)}
]
const STORES := ["707072837","449496091","824681058"]
var failures := 0

func _initialize(): run.call_deferred()

func check(ok:bool,why:String):
	if not ok:
		failures += 1
		printerr("FAIL ",why)

func run():
	if not OS.get_environment("XDG_DATA_HOME"): quit(2); return
	for region in 2:
		var d = District.new(region==1)
		root.add_child(d)
		for key in SITES[region]:
			var p:Vector2 = SITES[region][key]
			d.focus(p,true)
			# Mirror long-drive physics rebasing rather than casting at 76 km.
			d.position = -Vector3(p.x,0.,p.y)
			for i in 4: await physics_frame
			check(d.available(p),"missing region "+key)
			var home := Vector3(0,d.elevation(p.x,p.y),0)
			var space:PhysicsDirectSpaceState3D = d.get_world_3d().direct_space_state
			var roof_point := home+Vector3(0,0,3) if key=="707080612" else home
			var roof := space.intersect_ray(PhysicsRayQueryParameters3D.create(roof_point+Vector3.UP*15.,roof_point+Vector3.UP*2.8))
			check(not roof.is_empty(),"lost roof "+key)
			var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(home+Vector3.UP,home-Vector3.UP))
			check(not floor_hit.is_empty(),"no ground "+key)
			if not floor_hit: continue
			var surface:String = floor_hit.collider.get_meta("surface","asphalt")
			var blocked := 0
			# Sample 32 rays from within the roof at passenger-car height.
			var start := home+Vector3.UP*1.25
			for i in 32:
				var to := start+Vector3.RIGHT.rotated(Vector3.UP,i*TAU/32.)*25.
				if space.intersect_ray(PhysicsRayQueryParameters3D.create(start,to)): blocked+=1
			print(key," surface ",surface," blocked rays ",blocked)
			if key in STORES:
				check(blocked>=28,"shop walls removed "+key)
			else:
				check(blocked<=16,"blocked canopy "+key)
				check(surface=="asphalt","unsealed canopy "+key)
		check(d.stream.attempts==0,"network")
		d.free()
		await process_frame
	print("Forecourt review failures ",failures)
	quit(int(failures>0))
