extends SceneTree

const Roadside = preload("res://roadside.gd")
const Car = preload("res://car.gd")
var failed := false

func verify(ok:bool,reason:String):
	if not ok:
		failed = true
		push_error(reason)

func _initialize():
	run.call_deferred()

func block(p:Vector3,size:Vector3,surface:String):
	var body := StaticBody3D.new()
	body.position = p
	body.set_meta("surface",surface)
	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	body.add_child(shape)
	root.add_child(body)
	return body

func run():
	if "--menu" not in OS.get_cmdline_user_args() or FileAccess.file_exists("user://places.json") or OS.get_environment("XDG_DATA_HOME").is_empty():
		quit(2)
		return
	block(Vector3(100,-.5,0),Vector3(40,1,900),"asphalt")
	block(Vector3(150,-.5,0),Vector3(40,1,900),"dirt")
	block(Vector3(100,1.5,-20),Vector3(16,3,1),"wall")
	var cars := []
	for i in 6:
		var c = Car.new()
		c.configure(2)
		c.damage_enabled = i!=1
		c.position = Vector3([97,103,112,140,150,160][i],4. if i==2 else .55,0.)
		cars.append(c)
		root.add_child(c)
	for i in 100: await physics_frame
	for i in 6:
		cars[i].linear_velocity = Vector3.FORWARD*[22.,22.,0.,6.,23.,23.][i]
	cars[5].damage_enabled = false
	for i in 280: await physics_frame
	for c in cars: print(c.position," damage ",c.damage)
	verify(cars[0].damage==1. and not cars[0].has_power,"wall did not disable")
	verify(cars[1].damage==0. and cars[1].position.z> -20 and cars[1].has_power,"damage off wall")
	verify(cars[2].damage>0.,"hard landing")
	verify(cars[3].damage==0 and cars[4].damage>0. and cars[5].damage==0,"rough wear")
	var pose := Transform3D(Basis.IDENTITY,Vector3(112,.66,-30))
	verify(Roadside.clear_pose(cars[2],pose,null),"empty paved point")
	verify(not Roadside.clear_pose(cars[2],pose,{"cars":[{"at":pose.origin}]}),"nonphysical AI overlap")
	var low = block(Vector3(112,.15,-30),Vector3(.6,.30,.6),"barrier")
	for i in 4: await physics_frame
	verify(not Roadside.clear_pose(cars[2],pose,null),"low obstacle intersects coupe")
	low.free()
	for c in cars: c.free()
	var traffic = preload("res://traffic/traffic.gd").new()
	var camera = Camera3D.new()
	root.add_child(camera)
	root.add_child(traffic)
	traffic.game = {"camera":camera}
	var ai = preload("res://traffic/vehicle.gd").new()
	ai.setup(4)
	ai.at = Vector3(1.,0.,-35.)
	ai.wait = 28.
	ai.take_damage(1.)
	verify(ai.last_road==ai.at,"missing recovery position after disabling hit")
	ai.at.z = 35.
	traffic.recover(ai,.1)
	verify(not ai.retirement,"prior queue counted as disabled time")
	ai.retirement = false
	ai.wait = 11.95
	ai.at.z = -35.
	traffic.recover(ai,.1)
	verify(not ai.retirement and ai.state=="disabled","visible car retired")
	ai.at.z = 35.
	traffic.recover(ai,.1)
	verify(ai.retirement,"offscreen retirement")
	ai.free()
	var target = preload("res://traffic/vehicle.gd").new()
	target.setup(5)
	target.at = Vector3(112.,.55,-60.)
	target.wait = 28.
	target.place()
	target.collision_layer = 2
	traffic.add_child(target)
	var striker = Car.new()
	striker.position = Vector3(112.,.55,-40.)
	root.add_child(striker)
	for i in 10: await physics_frame
	striker.linear_velocity = Vector3.FORWARD*42.
	for i in 60: await physics_frame
	print("impact ",target.damage," wait ",target.wait," recovery ",target.last_road)
	verify(striker.damage==1. and target.damage==1.,"both disabled")
	verify(target.wait<1 and target.last_road.distance_to(target.at)<4,"physical contact recovery")
	striker.free()
	traffic.free()
	camera.free()
	var game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.options.merge({"unlimited":false,"tank":0,"model":2},true)
	game.menu.launch(-1)
	var player = game.car
	player.recover_at(Transform3D(Basis.IDENTITY,Vector3(2.5,.55,23.)))
	var obstacle = block(Vector3(2.5,.5,0),Vector3(11,1.,11),"barrier")
	for i in 60: await physics_frame
	player.wear(1.)
	game.pressed = "T"
	for i in 10: await physics_frame
	print("fallback ",player.position," L ",player.fuel_l)
	verify(player.has_power and player.position.z>20. and player.fuel_l>=3.7,"blocked station fallback")
	obstacle.free()
	player.linear_velocity = Vector3.FORWARD*9.
	player.wear(1.)
	game.pressed = "HT"
	for i in 8: await physics_frame
	verify(player.damage==1. and player.position.z>19.,"moving repair or tow")
	player.linear_velocity = Vector3.ZERO
	for i in 10: await physics_frame
	game.pressed = "H"
	for i in 5: await physics_frame
	verify(player.damage==0. and player.position.z>19.,"stationary repair")
	player.wear(1.)
	game.pressed = "T"
	for i in 65: await physics_frame
	print("tow ",player.position)
	verify(game.at_pump() and player.damage==0. and player.has_power,"station tow")
	print("Damage review failures ",failed)
	quit(int(failed))
