extends "closeout_path.gd"

const Job=preload("res://live/job.gd")
var samples:={}
var smoothed:={}

func run():
	if not Geo.offline():
		quit(1)
		return
	await launch()
	if not points: return
	var worst:=0.
	var max_err:=0.
	var smooth_err:=0.
	var checks:=0
	var neighbors:=0
	for key in menu.keys:
		var reader:=Job.new()
		reader.stream=gen.cache
		var pack:=reader.acquire(key,gen.settings)
		if not pack.has("heights"):
			check(false,"uncached "+str(key))
			continue
		check(reader.hit and not reader.attempts,"unexpected source")
		var low:Vector2=gen.base(key)
		var high_corner:Vector2=gen.base(key+Vector2i.ONE)
		for point in [low,high_corner,low.lerp(high_corner,.5)]:
			var loc:=Geo.unproject(d.data.origin,point)
			var err:=Geo.project(d.data.origin,loc).distance_to(point)
			max_err=maxf(max_err,err)
		samples[key]=pack.heights
		smoothed[key]=preload("res://live/mesh.gd").new().smooth_grid(pack.heights)
		for p in [Vector2(91309.41,-124225.5),Vector2(86193.85,-106509.9),Vector2(77150,-41887),Vector2(83580,-101245)]:
			if key!=gen.cell(p): continue
			var edge:=minf(minf(p.x-low.x,p.y-low.y),minf(high_corner.x-p.x,high_corner.y-p.y))
			var road=[]
			var nearest:=INF
			for r in pack.roads:
				var a:Vector2=low+Vector2(r[0][0],r[0][1])*(high_corner-low)
				var b:Vector2=low+Vector2(r[1][0],r[1][1])*(high_corner-low)
				var gap:float=p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))
				if gap<nearest:
					road=[r[4],r[2],a,b]
					nearest=gap
			print("Inspect ",p," edge m ",edge," nearest m ",nearest," road ",road)
	for key in samples:
		for axis in [Vector2i.RIGHT,Vector2i.DOWN]:
			var adjacent:Vector2i=key+axis
			if not samples.has(adjacent): continue
			neighbors+=1
			for i in 65:
				var edge:=i*65 if axis.x else i
				var offset:=64 if axis.x else 64*65
				var dy:=absf(samples[key][edge+offset]-samples[adjacent][edge])
				worst=maxf(worst,dy)
				smooth_err=maxf(smooth_err,absf(smoothed[key][edge+offset]-smoothed[adjacent][edge]))
				checks+=1
	check(smooth_err<.01 and worst<.01 and max_err<.05,"continuity limits")
	print("Edges ",neighbors," sample pairs ",checks," dy ",worst, " smoothed ",smooth_err," projection ",max_err," failures ",errors)
	quit(int(errors>0))
