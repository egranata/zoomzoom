extends Node

# Generate short seamless mono loops once. The mixer handles resampling,
# leaving the game thread responsible only for modulation.
const RATE := 22050
var voices := {}
var levels := {}
var car
var region := "open"
var weather
var traffic
var last_gear := 1
var cut := 0.
var impact := 0.
var previous := Vector3.ZERO

func setup(driver,others,options:Dictionary):
	process_mode = Node.PROCESS_MODE_PAUSABLE
	car = driver
	traffic = others
	for channel in ["engine","road","ambient"]:
		levels[channel] = options.get(channel,70)*.01
	for key in ["motor","intake","asphalt","gravel","skid","wind","traffic","bump","rain","land","city"]:
		var voice := AudioStreamPlayer.new()
		voice.stream = loop(key,car.spec.cylinders)
		voice.volume_db = -80
		add_child(voice)
		if AudioServer.get_driver_name()!="Dummy": voice.play()
		voices[key] = voice

static func loop(key:String,cylinders:int) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.mix_rate = RATE
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = RATE
	var bytes := PackedByteArray()
	bytes.resize(RATE*2)
	var rng := RandomNumberGenerator.new()
	rng.seed = key.hash()
	var low := 0.
	var mid := 0.
	for i in RATE:
		var t := TAU*i/RATE
		var hiss := rng.randf_range(-1.,1.)
		low = lerpf(low,hiss,.036)
		mid = lerpf(mid,hiss,.31)
		var sample := 0.
		var phase := t*10*cylinders + .08*sin(t*10)
		match key:
			"motor": sample = .48*sin(phase)+.23*sin(phase*2)+.13*sin(phase*.5)+.09*sin(phase*3)
			"intake": sample = .28*sin(phase*3)+.16*sin(phase*5)+mid*.38
			"traffic": sample = low*1.4+.23*sin(t*84+.6*sin(t*4))
			"skid": sample = .34*sin(720*t+sin(69*t)+.32*hiss)+mid*.4
			"land": sample = (low*1.2+.23*mid)*(.67+.25*sin(t)+.08*sin(3*t))
			"city": sample = low*1.85+.095*sin(t*56.+sin(t*3.))+.07*sin(t*93.)
			"rain": sample = .34*hiss+.45*mid+.21*low
			"wind": sample = low*1.7+mid*.12
			"asphalt": sample = (mid-low)*.7+low*.64
			"gravel": sample = (hiss-mid)*(.25 if rng.randf()>.01 else .96)+low
			"bump": sample = low*2.+mid*.27
		if key!="motor": sample *= clampf(mini(i,RATE-i)/100.,0,1)
		bytes.encode_s16(i*2,roundi(clampf(sample,-1,1)*32767))
	wav.data = bytes
	return wav

func mix_voice(key:String,volume:float,pitch:float):
	var voice:AudioStreamPlayer = voices[key]
	voice.pitch_scale = clampf(pitch,.4,6.)
	voice.volume_db = linear_to_db(maxf(volume,.0001))

func _physics_process(dt:float):
	var speed := absf(car.speed_mps)
	var pitch:float = car.rpm/1200.
	if last_gear!=car.gear:
		last_gear = car.gear
		cut = .13
	cut = maxf(0.,cut-dt)
	var load_level:float = car.throttle*(1.-cut*6.)
	var engine:float = levels.engine if car.has_power else 0.
	mix_voice("motor",engine*(.16+.13*load_level),pitch)
	mix_voice("intake",engine*load_level*.18,pitch)
	var slip := 0.
	for wheel in car.wheel_data:
		slip = maxf(slip,absf(wheel.slip))
	var road:float = levels.road*minf(1,speed/24.)
	mix_voice("skid",road*.29*smoothstep(.08,.24,slip),.87+speed*.005)
	mix_voice("asphalt",road*(.21+.12*car.wetness) if car.surface=="asphalt" else 0.,.68+speed*.019)
	mix_voice("gravel",road*.49 if car.surface=="dirt" else 0.,.52+speed*.023)
	if not car.reset_pending and car.linear_velocity.distance_to(previous)>2.: impact = .58
	previous = Vector3.ZERO if car.reset_pending else car.linear_velocity
	mix_voice("bump",levels.road*impact,.65)
	impact *= exp(-12.*dt)
	if weather: mix_voice("rain",levels.ambient*.27*weather.rain,1.)
	mix_voice("wind",levels.ambient*.31*smoothstep(4,65,speed),.6+speed*.009)
	var nearby := 0.
	var rate := 1.
	if traffic:
		for other in traffic.cars:
			var volume := 1.-smoothstep(2,39,car.map_position.distance_to(other.at))
			if volume>nearby:
				nearby = volume
				rate = .78+other.speed*.026
	mix_voice("traffic",nearby*levels.ambient*.23,rate)
	var exposure := 1.-smoothstep(3.,26.,speed)
	var landscape:float = {"coast":.76,"desert":1.21,"valley":.95,"open":1.}[region]
	mix_voice("land",levels.ambient*.095*exposure,landscape)
	mix_voice("city",levels.ambient*.12*exposure*maxf(nearby,.3 if region=="coast" else 0.),.82)
