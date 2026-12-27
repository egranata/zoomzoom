extends SceneTree
const Fleet = preload("res://traffic/traffic.gd")
const Auto = preload("res://traffic/vehicle.gd")
var failed := false

class Road:
	var loaded := {"test":true}
	var elapsed := 0.
	func deck_height(_at,_way): return 0.
	func signal_state(_now,_group): return "red"

class Walk:
	var active := false
	func yield_distance(at,_forward,range_m):
		var d = at.z+116.
		return d if active and d<range_m else INF

func verify(ok:bool,reason:String):
	if not ok:
		failed = true
		push_error(reason)

func scenario(test:String,wet:float,rain:float,dark:float) -> Dictionary:
	var fleet = Fleet.new()
	var road = Road.new()
	var walker = Walk.new()
	walker.active = test=="walk"
	fleet.walkers = walker
	var player = {"map_position":Vector3(0 if test=="follow" else 45,.55,-120),"basis":Basis.IDENTITY,"linear_velocity":Vector3.ZERO}
	fleet.game = {"car":player,"district":{"roads":road}}
	fleet.center = Vector2(player.map_position.x,-120)
	fleet.dirty = false
	fleet.spawn_timer = 100.
	fleet.adapt(wet,rain,dark)
	var c = Auto.new()
	c.setup(9)
	c.forward = Vector2.UP
	c.at = Vector3(0,.55,0)
	c.speed = 20.
	var path := Curve2D.new()
	path.add_point(Vector2.ZERO)
	path.add_point(Vector2(0,-500))
	var edge := {"signal":test=="red","group":1,"stop":false,"limit":31.,"kind":"residential","way":"test"}
	var plan := {"length":500.,"join":500.,"line":path,"bar":120.,"edge":edge,"turn":"through","merge":false,"governed":test=="red","admitted":false,"arrived":INF,"link":{"edge":edge}}
	c.plans = [plan]
	fleet.cars.append(c)
	var braking := INF
	var speed := 0.
	var peak_decel := 0.
	var floor_speed := INF
	for tick in (375 if test=="free" else 780):
		var prior = c.speed
		fleet.tick(1./60.)
		if c.speed<prior and braking==INF: braking = c.s
		speed = maxf(speed,c.speed)
		floor_speed = minf(floor_speed,c.speed)
		peak_decel = maxf(peak_decel,(prior-c.speed)*60.)
	var result := {"speed":speed,"stop":c.s,"decel":peak_decel,"braking":braking,"min":floor_speed}
	print(test," ",wet,"/",rain,"/",dark," ",result)
	c.free()
	fleet.free()
	return result

func _initialize():
	for scenario_name in ["free","follow","red","walk"]:
		var dry = scenario(scenario_name,0.,0.,0.)
		var wet = scenario(scenario_name,1.,1.,1.)
		if scenario_name=="free":
			var night = scenario("free",0.,0.,1.)
			var residual = scenario("free",1.,0.,0.)
			verify(wet.speed<residual.speed and residual.speed<night.speed and night.speed<dry.speed,"pace ordering")
		else:
			verify(wet.braking<dry.braking,"earlier slowdown "+scenario_name)
			verify(wet.decel<dry.decel,"wet deceleration "+scenario_name)
			for run in [dry,wet]:
				verify(run.min<.1 and run.stop<=120. and run.stop>105.,"clearance "+scenario_name)
	print("Adaptive traffic failures ",failed)
	quit(int(failed))
