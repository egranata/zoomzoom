extends RefCounted

const Store = preload("res://trip_store.gd")
const Job = preload("res://live/job.gd")
var roads := {}
var protected := {}
var photo = null
var current

func release():
	Store.release(get_instance_id())
	photo = null
	protected.clear()
	roads.clear()

func retain(gen,key:Vector2i,spec:Dictionary) -> bool:
	var use_photo:bool = gen.settings.photo if photo==null else photo
	var link := Job.ROOT+"world4_%d_%d_%d.json"%[key.x,key.y,int(use_photo)]
	var fixed:Dictionary = gen.settings.get("saved_tiles",{})
	if not spec: return false
	if use_photo==gen.settings.get("saved_photo") and fixed.get(key)==spec:
		# Already pinned, independent of the current mutable link.
		if gen.cache.verified(Job.ROOT+spec.sha+".bin",spec).is_empty(): return false
	elif not Store.reserve(get_instance_id(),spec,gen.cache,link): return false
	protected[key] = spec
	return true

# Sample the actual polyline plus a safety margin wider than the streamer's
# corner probes. Use the same projection and cell ownership as gameplay.
static func corridor(gen,path:PackedVector2Array,margin:=16.) -> Array:
	var cells := {}
	for i in range(1,path.size()):
		var a := path[i-1]
		var b := path[i]
		var count := maxi(1,ceili(a.distance_to(b)/12.))
		for j in range(count+1):
			var p := a.lerp(b,float(j)/count)
			for offset in [Vector2.ZERO,Vector2.ONE,Vector2(-1,1),Vector2(1,-1),-Vector2.ONE]:
				var q:Vector2 = p+offset*margin
				if gen.chart and gen.chart.installed(q): continue
				cells[gen.cell(q)] = true
	return cells.keys()

func start(gen,key:Vector2i,online:bool) -> Callable:
	current = Job.new()
	current.stream = gen.cache
	var settings:Dictionary = gen.settings.duplicate()
	settings.online = online
	if photo!=null: settings.photo = photo
	return build.bind(key,settings,gen.base(key))

# Use the real builder for validation, but retain only the road graph.
# The ordinary streamer will reconstruct meshes from verified local data.
func build(key:Vector2i,settings:Dictionary,base:Vector2) -> Dictionary:
	var tile:Dictionary = current.run(key,settings,base)
	if tile.has("error"): return tile
	if tile.cost>settings.memory: return {"error":"Increase scenery memory"}
	return {"roads":tile.roads,"version":tile.version}

func account(gen):
	gen.settings.transfer = maxi(0,gen.settings.transfer-current.used)
	gen.attempts += current.attempts
	gen.transferred += current.used

func add(gen,key:Vector2i,tile:Dictionary) -> String:
	if tile.has("error"): return tile.error
	if gen.settings.version and gen.settings.version!=tile.version: return "Tile revision mismatch"
	gen.settings.version = tile.version
	if not retain(gen,key,current.object): return "Cache verification failed"
	gen.failed.erase(key)
	roads[key] = tile.roads
	return ""
