extends Control

signal back
signal drive(start: int)
const MIB := 1048576
const MUTED := Color("a8c1cc")
var ui
var store
var choices: Array
var pick := OptionButton.new()
var disk: LineEdit
var transfer: LineEdit
var coverage: Label
var estimate: Label
var space: Label
var saved: Label
var prior: Label
var notice: Label
var actions := {}
var job: Thread
var start := -1

func setup(menu, area: int):
	ui = menu
	name = "TripPanel"
	size = Vector2(640,720)
	var stream = preload("res://highway_stream.gd").new(area==2,area==1)
	store = preload("res://trip_store.gd").new(stream)
	choices = store.plans()
	ui.label(self,"Offline trips",Vector2(54,65),35,ui.WHITE)
	_action("Back","‹   Back",411,70,167,back.emit)
	_action("Storage","Storage",-246,411,205,ui.show_storage)
	if choices.is_empty():
		ui.label(self,"Regional catalog unavailable.",Vector2(56,155),17,MUTED)
		return
	pick.name = "Plans"
	pick.position = Vector2(56,136)
	pick.size = Vector2(522,48)
	pick.add_theme_font_size_override("font_size",17)
	pick.fit_to_longest_item = false
	var bg: StyleBoxFlat = ui.style(Color("204454"))
	bg.content_margin_left = 14
	bg.content_margin_right = 12
	for style in ["normal","hover","pressed","disabled"]: pick.add_theme_stylebox_override(style,bg)
	var state: Dictionary = store.state()
	var pinned: String = state.get("current",{}).get(store.region,{}).get("title","")
	for i in choices.size():
		var plan: Dictionary = choices[i]
		pick.add_item(plan.type+"   /   "+plan.title)
		if pinned==plan.title or (not pinned and area==0 and plan.start==1): pick.select(i)
	add_child(pick)
	pick.item_selected.connect(func(_i): _preview())
	coverage = ui.label(self,"",Vector2(57,197),16,ui.MINT)
	estimate = ui.label(self,"",Vector2(57,224),16,ui.WHITE)
	space = ui.label(self,"",Vector2(57,250),15,MUTED)
	disk = _field("Disk","Disk limit · MiB",56,str(ceili(float(state.get("disk",64*MIB))/MIB)))
	transfer = _field("Transfer","Transfer · MiB",236,"32")
	_action("ApplyBudget","Set disk limit",416,314,162,_budget)
	_action("Prepare","Prepare and pin",56,378,250,_prepare.bind(false))
	_action("Refresh","Refresh from source",320,378,258,_prepare.bind(true))
	ui.label(self,"PINNED IN THIS REGION",Vector2(57,450),13,ui.MINT)
	saved = ui.label(self,"",Vector2(57,474),18,ui.WHITE)
	prior = ui.label(self,"",Vector2(57,503),15,MUTED)
	_action("DriveOffline","Drive offline",56,541,180,_drive)
	_action("Rollback","Roll back",247,541,148,_rollback)
	_action("Unpin","Release pins",406,541,172,_unpin)
	notice = ui.label(self,"",Vector2(57,610),15,MUTED)
	notice.size = Vector2(520,85)
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview()

func _action(id: String, text: String, x: float, y: float, width: float, callback: Callable):
	var b: Button = ui.button(self,id,text,Vector2(x,y),Vector2(width,44))
	b.pressed.connect(func():
		if is_inside_tree() and ui.planner==self and not ui.busy and not b.disabled:
			callback.call())
	b.add_theme_color_override("font_disabled_color",Color("79919c"))
	if id in ["Prepare","DriveOffline"]:
		b.add_theme_stylebox_override("normal",ui.style(Color("166556")))
	actions[id] = b

func _field(id: String, caption: String, x: float, value: String) -> LineEdit:
	ui.label(self,caption,Vector2(x,286),15,MUTED)
	var field := LineEdit.new()
	field.name = id
	field.position = Vector2(x,314)
	field.size = Vector2(161,44)
	field.text = value
	field.max_length = 6
	field.select_all_on_focus = true
	add_child(field)
	return field

func _preview():
	var info: Dictionary = store.preview(choices[pick.selected])
	var state: Dictionary = store.state()
	coverage.text = "%d covered tiles   ·   %d chunks   ·   %.2f MiB"%[info.cells,info.count,info.total/float(MIB)]
	estimate.text = "To prepare   %d bytes     /     Refresh   %d bytes"%[info.missing,info.total]
	space.text = "Cache   %.2f MiB used   /   %.2f MiB limit"%[info.used/float(MIB),state.get("disk",0)/float(MIB)]
	var current: Dictionary = state.get("current",{}).get(store.region,{})
	var previous: Dictionary = state.get("previous",{}).get(store.region,{})
	saved.text = current.get("title","No trip pinned")
	prior.text = "Previous   /   "+previous.get("title","None")
	if current:
		saved.text += "   ·   "+current.catalog.left(8)
	if previous:
		prior.text += "   ·   "+previous.catalog.left(8)
	start = store.ready_start(current)
	actions.DriveOffline.disabled = start<0
	actions.Rollback.disabled = previous.is_empty()
	actions.Unpin.disabled = current.is_empty()
	actions.Refresh.disabled = store.stream.offline
	notice.text = "Routes include nearby exits. Areas include catalog coverage only. Pinning another trip keeps one prior trip for rollback."
	if not current.is_empty() and start<0: notice.text = "Pinned coverage is incomplete or outdated. Prepare it again."
	if state.is_empty(): notice.text = "Cannot read trip index. Existing files are protected."

func _limits() -> bool:
	for field in [disk,transfer]:
		if not field.text.is_valid_int() or int(field.text)<0 or int(field.text)>65536 or (field==disk and int(field.text)==0):
			notice.text = "Use whole MiB up to 65536. Disk must be positive. Zero transfer allows cached data only."
			return false
	return true

func _budget():
	if _limits(): _result(store.set_budget(int(disk.text)*MIB))

func _rollback():
	_result(store.rollback())

func _unpin():
	_result(store.unpin())

func _result(result: Dictionary):
	_preview()
	notice.text = result.message

func _drive():
	if start>=0 and not job: drive.emit(start)

func _prepare(refresh: bool):
	if job or not _limits(): return
	store.cancelled = false
	job = Thread.new()
	var task: Callable = store.apply.bind(choices[pick.selected],int(disk.text)*MIB,int(transfer.text)*MIB,refresh)
	if job.start(task)!=OK:
		job = null
		notice.text = "Could not start preparation."
		return
	_busy(true)

func _busy(active: bool):
	for id in actions: actions[id].disabled = active and id!="Back"
	actions.Back.text = "Cancel" if active else "‹   Back"
	for tab in ui.tabs: tab.disabled = active or not ui.available[ui.tabs.find(tab)]
	pick.disabled = active
	disk.editable = not active
	transfer.editable = not active

func _process(_delta):
	if not job: return
	if job.is_alive():
		notice.text = "Verifying %d of %d chunks…"%[store.progress(),choices[pick.selected].ids.size()]
		return
	var result = job.wait_to_finish()
	job = null
	_busy(false)
	_result(result)

func leave():
	if job: store.cancel()
	else: ui.back()

func _exit_tree():
	if job:
		store.cancel()
		job.wait_to_finish()
		job = null
