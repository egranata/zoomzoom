extends RigidBody3D

# Metres, kilograms, seconds. Body origin sits 55 cm above a level road.
const SPAWN := Vector3(2.5, 0.55, 0)
# Navigation, recovery and recordings use chart metres. Physics and camera
# positions stay near zero as the world moves under a long drive.
var map_origin := Vector3.ZERO
var map_position:Vector3:
	get: return position+map_origin

var start_transform := Transform3D(Basis.IDENTITY,SPAWN)
const TYRE := 0.32
const WHEELS := [Vector3(-0.77, 0, -1.33), Vector3(0.77, 0, -1.33),
	Vector3(-0.77, 0, 1.33), Vector3(0.77, 0, 1.33)]
const Models = preload("res://vehicles.gd").MODELS
var model := 0
var spec: Dictionary = Models[0]
var wetness := 0.
var abs_enabled := true
var traction_control := true

func configure(index:int):
	model = clampi(index,0,Models.size()-1)
	spec = Models[model]
	fuel_l = capacity_l
	economy = spec.mpg

func drive_force(speed:float, ratio:float) -> float:
	var band := clampf((rpm-850.)/3000.,0.,2.)
	var lo := mini(1,int(band))
	var torque := lerpf(spec.torque[lo],spec.torque[lo+1],band-lo)
	var wheel_force := minf(spec.launch,torque*ratio/TYRE)
	return minf(wheel_force,spec.kw*850./maxf(speed,1.))

var wheel_data: Array = []
var gear := 1
var surface := "asphalt"
var response := 1.0
var steer := 0.0
var speed_mps := 0.0
const L_PER_GALLON := 3.78541
var unlimited := false
var capacity_l:float:
	get: return spec.gallons*L_PER_GALLON
var fuel_l := 12*L_PER_GALLON
var economy := 34.
var range_miles:float:
	get: return fuel_l/L_PER_GALLON*economy
var damage := 0.
var damage_enabled := true:
	set(value):
		damage_enabled = value
		if not value: damage = 0.
var has_power:bool:
	get: return damage<1. and (unlimited or fuel_l>0.)
var last_velocity := Vector3.ZERO
var rough_time := 0.

func wear(amount:float):
	if not damage_enabled or amount<=0.: return
	damage = minf(1.,damage+amount)
	if damage>=1.: cancel_cruise()

func impacts(state:PhysicsDirectBodyState3D):
	# Measure the change of velocity along the contact normal. A glancing
	# scrape at speed should cost less than a slower head-on impact.
	var worst := 0.
	var victims := {}
	for i in state.get_contact_count():
		var other := state.get_contact_collider_object(i)
		var normal := state.get_contact_local_normal(i)
		var change := absf((state.linear_velocity-last_velocity).dot(normal))
		var severity := clampf((change-3.)/12.,0.,1.)
		worst = maxf(worst,severity)
		if other and other.has_method("take_damage"):
			victims[other] = maxf(victims.get(other,0.),severity)
	if damage_enabled:
		wear(worst)
		for other in victims: other.take_damage(victims[other])
	last_velocity = state.linear_velocity

func fill(dt:float) -> bool:
	if unlimited or reset_pending or surface=="air" or linear_velocity.length()>.25: return false
	cancel_cruise()
	fuel_l = minf(capacity_l,fuel_l+dt*L_PER_GALLON*2.)
	return true

var fuel_used_l := 0.0
var rpm := 850.0
var throttle := 0.0
var brake := 0.0
var parking := false
var turn := 0.0
var reverse_ready := true
var stopped_ticks := 0
var cruise_active := false
var cruise_speed := 0.0
var cruise_force := 0.0
var manual_power := false
# Keep a little braking room behind the most recent grounded pose.
var safe_poses: Array[Transform3D] = []
var side_time := 0.0
var reset_pending := false
var reset_target: Transform3D
var query := PhysicsRayQueryParameters3D.new()

func _ready() -> void:
	max_contacts_reported = 12
	mass = spec.kg
	center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, spec.clearance-.285, (.5-spec.front)*2.66)
	inertia = Vector3(2100, 2350, 590)*mass/1340.
	can_sleep = false
	continuous_cd = true
	linear_damp_mode = DAMP_MODE_REPLACE
	linear_damp = 0
	angular_damp_mode = DAMP_MODE_REPLACE
	angular_damp = 0.1
	var chassis := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = spec.size
	chassis.shape = shape
	chassis.position.y = spec.clearance + shape.size.y*.5 - .55
	add_child(chassis)
	# Other cars exchange impulses with the chassis. Suspension only
	# samples the road and scenery, never the roof of another vehicle.
	collision_mask = 3
	query.collision_mask = 1
	query.exclude = [get_rid()]

func cancel_cruise() -> void:
	cruise_active = false
	cruise_force = 0.0
	cruise_speed = 0.0

func toggle_cruise() -> void:
	if cruise_active:
		cancel_cruise()
	elif has_power and gear > 0 and speed_mps > 0.5 and not reset_pending:
		cruise_speed = speed_mps
		cruise_active = true

func recover() -> void:
	recover_at(start_transform)

func recover_at(target: Transform3D) -> void:
	safe_poses.clear()
	side_time = 0.
	reset_target = target
	sleeping = false
	cancel_cruise()
	reset_pending = true

func rollover_target(dt: float) -> Variant:
	if reset_pending: return null
	# An inverted car needs immediate help. Allow brief two-wheel bumps.
	side_time = side_time+dt if basis.y.y<.42 else 0.
	if basis.y.y>0 and side_time<.35: return null
	return start_transform if safe_poses.is_empty() else safe_poses.front()

func command(w: bool, s: bool, a: bool, d: bool, handbrake: bool) -> void:
	parking = handbrake
	turn = float(a) - float(d)
	if s or parking or gear < 0:
		cancel_cruise()
	if s and not w and not parking and gear > 0 and absf(speed_mps) < 0.35:
		stopped_ticks += 1
	else:
		stopped_ticks = 0
	if not s and absf(speed_mps) < 0.35:
		reverse_ready = true
	if speed_mps > 0.35:
		reverse_ready = false
	if stopped_ticks > 0 and (reverse_ready or stopped_ticks >= 21):
		gear = -1
	if w and not s and gear < 0 and speed_mps >= -0.25:
		gear = 1
	var accelerate := (s if gear < 0 else w)
	var stopping := (w if gear < 0 else s)
	manual_power = accelerate and not stopping and not parking
	throttle = float(manual_power)
	brake = float(stopping)

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if reset_pending:
		last_velocity = Vector3.ZERO
		rough_time = 0.
		state.transform = reset_target.translated(-map_origin)
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
		gear = 1
		turn = 0.
		parking = false
		manual_power = false
		throttle = 0
		brake = 0
		steer = 0
		speed_mps = 0
		reverse_ready = true
		stopped_ticks = 0
		reset_pending = false
		wheel_data.clear()
		return
	impacts(state)
	var pose := state.transform
	var velocity := state.linear_velocity
	var forward := -pose.basis.z
	speed_mps = velocity.dot(forward)
	var speed := absf(speed_mps)
	var dt := state.step
	# Full keyboard lock is for parking. At speed, limit curvature and slew.
	var weight := mass*9.81
	var limit:float = spec.steering*0.57 / (1.0 + 0.021 * speed * speed)
	var slew := 3.0 if steer * turn <= 0 else 1.8
	steer = move_toward(steer, turn * limit, slew * response * limit * dt)
	if gear > 0:
		if gear < 6 and speed * spec.ratios[gear-1] > 205.:
			gear += 1
		elif gear > 1 and speed * spec.ratios[gear-2] < 182.:
			gear -= 1
	var ratio: float = spec.ratios[maxi(gear - 1, 0)]
	rpm = maxf(850, speed / TYRE * ratio * 60 / TAU)
	var max_speed := 12.0 if gear < 0 else float(spec.mph)*.44704+1.35
	var motor := drive_force(speed,ratio)
	motor *= clampf((max_speed - speed) / 2.0, 0, 1)
	if not has_power:
		motor = 0.
		throttle = 0.
		rpm = 0.
		cancel_cruise()
	if cruise_active and speed_mps < 0.0:
		cancel_cruise()
	if cruise_active and not manual_power:
		# Estimate rolling, aerodynamic and grade forces. Limit changes in
		# acceleration so downhill correction and throttle release are gentle.
		var rolling_mu := 0.048 if surface == "dirt" else 0.012
		var drag := float(spec.drag) * speed * speed
		var grade := forward.y * weight
		var request := (cruise_speed - speed_mps) * mass * 1.5 + drag + weight * rolling_mu + grade
		var target := clampf(request, -2.4 * mass, minf(motor, 2.5 * mass))
		cruise_force = move_toward(cruise_force, target, dt * mass * 5.0)
		throttle = clampf(cruise_force / maxf(1.0, motor), 0, 1)
		brake = clampf(-cruise_force / spec.brakes, 0, 1)
	elif manual_power:
		cruise_force = 0.0
	motor *= 1.-damage*.72
	motor *= throttle * (-0.7 if gear < 0 else 1.0)
	state.apply_central_force(-velocity * velocity.length() * spec.drag)
	wheel_data.clear()
	var bottom := 0.
	var on_dirt := 0
	var touching := 0
	var power := 0.0
	for i in 4:
		var mount: Vector3 = pose * WHEELS[i]
		query.from = mount + pose.basis.y * 0.15
		query.to = mount - pose.basis.y * (.55+spec.travel)
		var hit := state.get_space_state().intersect_ray(query)
		if hit.is_empty():
			wheel_data.append({"y": -0.39, "load": 0.0, "slip": 0.0, "force": 0.0, "surface": "air"})
			continue
		var material: String = hit.collider.get_meta("surface", "asphalt")
		var dirt := material == "dirt"
		on_dirt += int(dirt)
		touching += 1
		var normal: Vector3 = hit.normal
		var contact: Vector3 = hit.position
		var offset := contact - pose.origin
		var local_v := velocity + state.angular_velocity.cross(offset - pose.basis * center_of_mass)
		var dist := (mount - contact).dot(pose.basis.y)
		if dist<.55-minf(spec.travel,spec.clearance) and local_v.dot(normal)<-3.:
			bottom = maxf(bottom,(-local_v.dot(normal)-3.)*.025)
		var preload_n:float = weight * .5 * (spec.front if i < 2 else 1.-spec.front)
		var load := clampf(preload_n + spec.spring * (0.55 - dist) - spec.damping * local_v.dot(normal), 0, 15500)
		var along := forward.slide(normal).normalized()
		if i < 2:
			along = along.rotated(normal, steer)
		var right := along.cross(normal)
		var v := local_v.dot(along)
		var lateral := local_v.dot(right)
		var rolling := (0.048 if dirt else 0.012) * load
		var braking:float = brake * spec.brakes * (.29 if i<2 else .21)
		if parking and i >= 2:
			braking += 5400
		var propulsion:float = motor * .5 * (spec.split if i<2 else 1.-spec.split)
		var resistance := clampf(v * 12000, -braking - rolling, braking + rolling)
		var slip := atan2(lateral, maxf(absf(v), 4.0))
		var grip:float = load * (spec.dirt*(1.-wetness*.32) if dirt else lerpf(spec.dry,spec.wet,wetness))
		if not abs_enabled and brake>0 and braking>grip: grip *= .78
		if absf(propulsion)>grip:
			if traction_control: propulsion = signf(propulsion)*grip
			else: grip *= .74
		# One friction circle per tire. Braking and cornering share available grip.
		var tire := Vector2(propulsion - resistance, -slip * 36000).limit_length(grip)
		state.apply_force(normal * load + along * tire.x + right * tire.y, offset)
		power += minf(maxf(0,propulsion*v),maxf(0,(tire.x+resistance)*v))
		wheel_data.append({"y": clampf(TYRE - dist, -0.39, -0.08), "load": load,
			"slip": slip, "force": tire.length(), "surface": material})
	wear(bottom)
	rough_time = rough_time+dt if on_dirt>=2 and speed>14. and damage_enabled else 0.
	if rough_time>2.: wear(dt*(speed-14.)*.00035/spec.clearance)
	surface = "air" if touching == 0 else ("dirt" if on_dirt * 2 >= touching else "asphalt")
	if touching==4 and pose.basis.y.y>.96 and state.angular_velocity.length()<1.5:
		if safe_poses.is_empty() or safe_poses.back().origin.distance_to(pose.origin+map_origin)>4.0:
			var upright := Basis(Vector3.UP,atan2(-forward.x,-forward.z))
			safe_poses.append(Transform3D(upright,pose.origin+map_origin+Vector3.UP*.14))
			if safe_poses.size()>3: safe_poses.pop_front()
	# Match reference cruise flow at 60 mph with a separate idle term.
	var reference_kw:float = (.012*weight+spec.drag*26.8224**2)*26.8224/1000.
	var flow:float = .75 + power/(reference_kw*1000.)*(60.*3.78541/spec.mpg-.75)
	if not unlimited and has_power:
		var used := minf(fuel_l,dt*flow/3600.)
		fuel_used_l += used
		fuel_l -= used
		if speed>1.:
			var instant := speed/.44704*L_PER_GALLON/flow
			economy = lerpf(economy,minf(instant,1.6*spec.mpg),1.-exp(-dt/35.))
		if fuel_l<=0.: cancel_cruise()
