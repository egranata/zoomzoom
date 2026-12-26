extends SceneTree

# Render the production control in a matrix so direction changes, long
# labels and stale arrows are easy to compare at actual pixel densities.
const Guide=preload("res://places/guidance.gd")
const SAMPLES=[
	["Turn left onto Bright Road","80 ft","1.2 mi"],
	["Turn right onto Left Fork Drive","80 ft","1.2 mi"],
	["Keep slight left · I-90 East","0.2 mi","278.2 mi"],
	["Take the ramp slight right · WA 99","0.7 mi","15.1 mi"],
	["Exit right · Left Bank Road","750 ft","6.2 mi"],
	["Merge left · State Road 20","20 ft","1.8 mi"],
	["Make a U-turn onto Broadway","984 ft","2.8 mi"],
	["Turn around when possible","","0.2 mi"],
	["Continue · Right Turn Lane","300 ft","0.2 mi"],
	["Enter roundabout · Westlake Avenue","250 ft","1.3 mi"],
	["Turn left onto WWWWWWWWWWWWWWWWWWWWWWWWW","1000.0 mi","1111.1 mi"],
	["Continue to destination","42 ft","42 ft"]
]
const STATUS=["Recalculating…","Off route · No route from here\nContinue to a mapped road or change GPS",
	"Outside GPS coverage · Change destination","Arrived at destination"]
var failures:=0
func check(ok:bool,what:String):
	if not ok:
		printerr("FAIL ",what)
		failures+=1

func _initialize(): run.call_deferred()

func run():
	var folder:=OS.get_environment("GUIDANCE_OUTPUT")
	if not folder.is_absolute_path() or not DirAccess.dir_exists_absolute(folder):
		quit(2)
		return
	var bg:=ColorRect.new()
	root.add_child(bg)
	bg.size=Vector2(1280,720)
	bg.color=Color("263341")
	var signs:=[]
	for i in SAMPLES.size():
		var g=Guide.new()
		root.add_child(g)
		g.position=Vector2(95+560*(i%2),35+109*floori(i/2.))
		g.size=Vector2(488,82)
		var sample:Array=SAMPLES[i]
		g.status("Recalculating…")
		g.navigate(sample[0],sample[1],sample[2])
		check(g.text.contains(sample[0]) and (not sample[1] or g.text.contains(sample[1])) and g.text.contains(sample[2]),"lost transcript "+str(i))
		check(not g.text.contains("Recalculating"),"old status")
		signs.append(g)
	for i in 5: await process_frame
	var size:=root.size
	# The project keeps the 16:9 canvas and letterboxes 4:3 windows.
	if size==Vector2i(800,600): size=Vector2i(800,450)
	for g in signs:
		check(g.size.x<=488 and g.size.y<=82,"overflow "+g.text)
		check(g.accessibility_name==g.text,"incomplete accessible maneuver")
		check(g.mouse_filter==Control.MOUSE_FILTER_IGNORE,"captures input")
	await capture(folder,"signs",size)
	for i in signs.size():
		var g=signs[i]
		if i>=STATUS.size():
			g.hide()
			continue
		g.status(STATUS[i])
		check(g.text==STATUS[i] and g.text==g.accessibility_name,"status transcript "+g.text)
		check(not g._distance.text,"previous navigation distance persisted")
		for label in [g._title,g._detail]:
			var font:Font=label.get_theme_font("font")
			var width:=font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x
			check(width<=label.size.x,"status clipped "+label.text)
	await capture(folder,"status",size)
	print("Visual checks failed ",failures)
	quit(int(failures>0))

func capture(folder:String,tag:String,size:Vector2i):
	await RenderingServer.frame_post_draw
	var frame:=root.get_texture().get_image()
	check(frame.get_size()==size,"unexpected framebuffer "+str(frame.get_size())+" requested "+str(size))
	var file:=folder.path_join("%s-%s.png"%[tag,size.x])
	check(not FileAccess.file_exists(file) and frame.save_png(file)==OK,file)
	print(file," ",frame.get_size())
