extends SceneTree

# Operation channel for the independent Python harness. Each process sees
# only its own disposable user:// and the real packaged game resources.
const Source = preload("res://highway_stream.gd")
const Store = preload("res://trip_store.gd")

func _initialize():
	run.call_deferred()

func run():
	var args := OS.get_cmdline_user_args()
	var spec: Dictionary = JSON.parse_string(args[-1])
	var stream = Source.new(spec.region=="elko",spec.region=="seattle")
	var store = Store.new(stream)
	var plans = store.plans()
	var plan: Dictionary = plans[int(spec.index)]
	var before = store.preview(plan)
	var result := {}
	match spec.op:
		"inventory":
			result.plans = plans
		"prepare", "refresh":
			result = store.apply(plan,int(spec.disk),int(spec.transfer),spec.op=="refresh")
		"rollback":
			result = store.rollback()
		"unpin":
			result = store.unpin()
		"budget":
			result = store.set_budget(int(spec.disk))
		"probe":
			stream.use_pinned()
			for key in spec.keys_to_visit:
				var record = stream.prepare(key,stream.manifest.bands[key])
				if not record.is_empty(): result[key] = record.pack.get("revision", "shipped")
		"stream":
			for key in spec.keys_to_visit:
				var record = stream.prepare(key,stream.manifest.bands[key])
				if not record.is_empty():
					result[key]=[record.hit,record.saved]
	var snapshot = store.state()
	stream.close()
	print("STATE ",JSON.stringify({"before":before, "state":snapshot, "attempts":stream.attempts,"op":result}))
	print("REVIEW OK")
	quit()
