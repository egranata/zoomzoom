extends SceneTree

# Independent, concurrent lanes, no reliance on preset-specific limits.
const CAR = preload("res://car.gd")
var runs := []
var tick := 0
var failed := false

func verify(ok:bool,message:String):
	if not ok:
		push_error(message)
		failed = true

func _initialize():
	for kind in ["dry","wet","dirt","unassisted","hill","drop"]:
		for model in 3:
			var road := StaticBody3D.new()
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(32,1,2000)
			shape.shape = box
			shape.position.y = -.5
			road.add_child(shape)
			road.position.x = runs.size()*40
			if kind=="hill": road.rotation.x = .07
			if kind=="dirt": road.set_meta("surface","dirt")
			root.add_child(road)
			var car = CAR.new()
			car.configure(model)
			car.wetness = float(kind in ["wet","unassisted"])
			car.abs_enabled = kind!="unassisted"
			car.traction_control = kind!="unassisted"
			car.start_transform = road.transform.translated_local(Vector3.UP*(2.8 if kind=="drop" else .55))
			car.transform = car.start_transform
			root.add_child(car)
			runs.append({"car":car,"name":kind+str(model),"accel":0.,"start":0.,"stop":0.,"time":0.})

func _physics_process(_delta):
	tick += 1
	for run in runs:
		var car = run.car
		verify(car.position.is_finite() and car.basis.y.y>.8,run.name+" unstable")
		if tick==120:
			verify(car.surface!="air" and absf(car.speed_mps)<2.,run.name+" idle/landing")
			car.command(true,false,false,false,false)
		if tick==300: run.accel = car.speed_mps
		if tick>120 and run.time==0 and car.speed_mps>=26.8224:
			run.time = (tick-120)/60.
			run.start = car.position.z
			car.command(false,true,false,false,false)
		elif run.time>0 and run.stop==0 and car.speed_mps<=.2:
			run.stop = run.start-car.position.z
			car.command(false,false,false,false,true)
	if tick<1600: return false
	for run in runs:
		print("%s v3=%.2f t60=%.2f stop=%.2f"%[run.name,run.accel,run.time,run.stop])
		verify(run.stop>20 and run.stop<140,run.name+" unexpected stop")
	for model in 3:
		verify(runs[model+3].stop>runs[model].stop,"wet braking "+str(model))
		verify(runs[model+9].stop>runs[model+3].stop,"ABS effect "+str(model))
		verify(absf(runs[model].time/[8.5,5.5,4.][model]-1)<.1,"0-60 "+str(model))
	verify(runs[7].accel>maxf(runs[6].accel,runs[8].accel),"AWD dirt launch")
	verify(runs[5].accel>runs[11].accel,"wet RWD traction control")
	quit(int(failed))
	return false
