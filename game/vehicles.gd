extends RefCounted

# SI except where marked. Ratios include final drive. Torque is the effective
# crankshaft curve after driveline losses and launch clutch multiplication.
const MODELS = [
	{title="Everyday compact", drive="FWD", kw=115, kg=1340, front=.56, split=1.,
		size=Vector3(1.72,.77,4.14), clearance=.205, spring=33000, damping=3600, travel=.16,
		drag=.39, dry=1., wet=.74, dirt=.60, brakes=14800, steering=1.,
		ratios=[13.,8.,5.3,4.,3.1,2.6], torque=[122.,193.,172.], launch=4700.,
		seconds=8.5, mph=125, gallons=12, mpg=34, color="106aaa", cylinders=4},
	{title="Rally sedan", drive="AWD", kw=205, kg=1530, front=.54, split=.45,
		size=Vector3(1.82,.82,4.42), clearance=.245, spring=34200, damping=4200, travel=.24,
		drag=.45, dry=1., wet=.80, dirt=.73, brakes=16900, steering=1.1,
		ratios=[12.,7.5,5.,3.7,2.9,2.35], torque=[230.,335.,300.], launch=8100.,
		seconds=5.5, mph=150, gallons=16, mpg=24, color="ebad27", cylinders=5},
	{title="Low sports coupe", drive="RWD", kw=340, kg=1570, front=.45, split=0.,
		size=Vector3(1.86,.68,4.38), clearance=.115, spring=47000, damping=4900, travel=.115,
		drag=.365, dry=1.12, wet=.67, dirt=.53, brakes=18400, steering=1.18,
		ratios=[11.,7.,4.6,3.3,2.65,2.12], torque=[350.,441.,410.], launch=11300.,
		seconds=4., mph=180, gallons=18, mpg=21, color="bc2441", cylinders=8}
]
