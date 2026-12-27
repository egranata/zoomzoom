extends RefCounted

static func configure(sim):
	var args := OS.get_cmdline_user_args()
	sim.rate = 0
	sim.set_hour(0 if "--night" in args else 14)
	if "--transition" in args: sim.weather.set_target(2)
	print("Start hour ",sim.hour," target ",sim.weather.target)
