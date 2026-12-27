extends RigidBody3D

# Distant cars have no collision layer. Promote the same body near the
# driver. On contact the physics solver exchanges momentum before yielding
# control to a damped coast and a clearance-checked return to the lane.
var id:int
var model = preload("res://traffic/model.gd").new()
var at := Vector3.ZERO
var forward := Vector2.UP
var speed := 0.
var wait := 0.
var state := "drive"
var plans := []
var edge:Dictionary:
	get: return plans[0].edge
var lane:int:
	get: return plans[0].lane
var s := 0.
var slow := 0.
var change := 0.
var change_end := 0.
var change_start := 0.
var passed := false
var braking := false
var direction := 0
var target := 0.
var crash := 0.
var damage := 0.

func take_damage(amount:float):
	if amount<=0. or damage>=1.: return
	damage = clampf(damage+amount,0.,1.)
	if damage>=1.:
		if crash<=0.: last_road = at
		wait = 0.
		direction = 2
		braking = true
		speed = 0.
		crash = maxf(crash,2.2)
var returning := false
var grade := 0.
var last_road := Vector3.ZERO
var desire := 1.
var retirement := false
var control := {}
var distance := INF
var blocked := 0.

func setup(number:int):
	id = number
	mass = 1380.
	lock_rotation = true
	axis_lock_linear_y = true
	gravity_scale = 0.
	can_sleep = false
	custom_integrator = true
	continuous_cd = true
	max_contacts_reported = 4
	collision_layer = 0
	collision_mask = 0
	var box := BoxShape3D.new()
	box.size = Vector3(1.8,.94,4.32)
	var hit := CollisionShape3D.new()
	hit.shape = box
	hit.position.y = .08
	add_child(hit)
	model.setup(id)
	add_child(model)

func point() -> Vector2:
	return Vector2(at.x,at.z)

func axis() -> Vector3:
	return Vector3(forward.x,0.,forward.y)

func place():
	transform = Transform3D(Basis(Vector3.UP,atan2(-forward.x,-forward.y))*Basis(Vector3.RIGHT,grade),at)

func _integrate_forces(body:PhysicsDirectBodyState3D):
	if body.get_contact_count() and not returning:
		if crash<=0.:
			var player := body.get_contact_collider_object(0)
			if player and player.has_method("cancel_cruise"): player.cancel_cruise()
			last_road = at
			wait = 0.
		crash = 2.2
		state = "contact"
		direction = 2
		braking = true
		speed = 0.
	if crash>0. and not returning:
		var momentum := body.linear_velocity.limit_length(14.)
		momentum.y = 0.
		# Contain the slide in the immediate vicinity of the lane.
		if body.transform.origin.distance_to(global_position+last_road-at)>3.: momentum = Vector3.ZERO
		body.linear_velocity = momentum*exp(-3.5*body.step)
		at = get_parent_node_3d().to_local(body.transform.origin)
		return
	body.transform = get_parent_node_3d().global_transform*Transform3D(Basis(Vector3.UP,atan2(-forward.x,-forward.y))*Basis(Vector3.RIGHT,grade),at)
	body.linear_velocity = axis()*speed

func sample(distance:float) -> Vector2:
	var leg:Dictionary = plans[0]
	var station := s+distance
	for next in plans:
		leg = next
		if station<=leg.length: break
		station -= leg.length
		if leg==plans[-1]: station = leg.length
	var line:Curve2D = leg.line
	var p := line.sample_baked(station)
	if change_end>0. and station<change_end and leg==plans[0]:
		var f := line.sample_baked(station-.5).direction_to(line.sample_baked(station+.5))
		p -= f.orthogonal()*change*(1.-smoothstep(change_start,change_end,station))
	return p
