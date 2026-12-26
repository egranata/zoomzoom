extends Control

const Store = preload("res://places/pack_store.gd")
const Stream = preload("res://highway_stream.gd")
const REGIONS := {"pack":0,"seattle":1,"elko":2}
const NAMES := {"pack":"Montana","seattle":"Seattle","elko":"Elko"}
const GOLD := Color("ffce73")

var ui
var store = Store.new(Stream.new(),false)
var job:Thread
var leaving := false
var entries := []
var selected := {}
var confirmation := ""
var verified := false
var totals := {}
var list := ItemList.new()
var empty:Label
var usage:Label
var protected:Label
var unused:Label
var heading:Label
var detail:Label
var notice:Label
var bar := Control.new()
var actions := {}

func setup(menu):
	ui = menu
	name = "StoragePanel"
	position = Vector2(-315,0)
	size = Vector2(1280,720)
	ui.label(self,"Scenery storage",Vector2(64,39),34,ui.WHITE)
	action("Back","‹   Offline maps",1022,40,194,leave)
	usage = ui.label(self,"",Vector2(65,107),20,ui.WHITE)
	bar.position = Vector2(65,149)
	bar.size = Vector2(1150,12)
	add_child(bar)
	bar.draw.connect(draw_usage)
	protected = ui.label(self,"",Vector2(65,175),16,ui.MINT)
	unused = ui.label(self,"",Vector2(451,175),16,GOLD)
	ui.label(self,"Shared files count once.",Vector2(998,175),16,ui.MUTED)
	ui.label(self,"OFFLINE MAPS AND SAVED TRIPS",Vector2(65,235),14,ui.MINT)
	empty = ui.label(self,"No maps or trips are pinned yet.",Vector2(65,280),19,ui.MUTED)
	list.name = "Packs"
	list.position = Vector2(64,270)
	list.size = Vector2(638,287)
	list.fixed_column_width = 590
	list.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	list.add_theme_font_size_override("font_size",17)
	list.add_theme_constant_override("v_separation",18)
	var panel = ui.style(Color("102833"))
	panel.set_content_margin_all(12)
	list.add_theme_stylebox_override("panel",panel)
	for state in ["selected","selected_focus"]:
		list.add_theme_stylebox_override(state,ui.style(Color("205356")))
	add_child(list)
	list.item_selected.connect(select)
	heading = ui.label(self,"",Vector2(744,274),21,ui.WHITE)
	heading.size = Vector2(468,64)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.max_lines_visible = 2
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	detail = ui.label(self,"",Vector2(744,348),17,ui.MUTED)
	detail.size = Vector2(466,142)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	action("ManageRegion","Manage region",744,507,218,manage)
	action("ReleaseEntry","Remove",976,507,240,release_entry)
	action("Verify","Verify files",64,603,235,verify)
	action("ClearUnused","Clear unused scenery",315,603,284,clear_unused)
	notice = ui.label(self,"",Vector2(637,592),16,ui.MUTED)
	notice.size = Vector2(579,103)
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	refresh(store.inventory())

func active() -> bool:
	return is_inside_tree() and ui.planner==self and not ui.busy

func action(id:String,title:String,x:int,y:int,width:int,callback:Callable):
	var b:Button = ui.button(self,id,title,Vector2(x,y),Vector2(width,50))
	b.add_theme_color_override("font_disabled_color",Color("79919c"))
	b.pressed.connect(func():
		if active() and not b.disabled: callback.call())
	actions[id] = b

func amount(bytes:int) -> String:
	if bytes<1024: return "%d B"%bytes
	if bytes<1048576: return "%.1f KiB"%(bytes/1024.)
	return "%.2f MiB"%(bytes/1048576.)

func draw_usage():
	bar.draw_rect(Rect2(Vector2.ZERO,bar.size),Color("204454"))
	if not totals.get("ok",false): return
	var unit := bar.size.x/maxf(1.,maxf(totals.used,totals.disk))
	var pinned:float = totals.protected_bytes*unit
	bar.draw_rect(Rect2(0,0,pinned,bar.size.y),ui.MINT)
	bar.draw_rect(Rect2(pinned,0,totals.reclaimable*unit,bar.size.y),GOLD)

func category(entry:Dictionary) -> String:
	if entry.slot=="saved": return "Saved trip"
	return NAMES.get(entry.key,"Region")+(" · Rollback" if entry.slot=="previous" else " · Current")

func refresh(data:Dictionary,hashed:=false):
	totals = data
	verified = hashed
	entries = data.get("entries",[])
	list.clear()
	list.allow_reselect = true
	var ok:bool = data.ok
	usage.text = "%s used of %s"%[amount(data.used),amount(data.disk)] if ok else "Storage unavailable"
	protected.text = "Protected   "+amount(data.protected_bytes) if ok else ""
	unused.text = "Unused   "+amount(data.reclaimable) if ok else ""
	bar.queue_redraw()
	for entry in entries:
		var row := category(entry)+"   /   "+str(entry.title)
		list.add_item(("!   " if entry.missing else "")+row)
		var i := list.item_count-1
		list.set_item_tooltip(i,row+"   ·   "+amount(entry.size))
		if entry.missing: list.set_item_custom_fg_color(i,GOLD)
	list.visible = not entries.is_empty()
	empty.visible = not list.visible
	empty.text = "No maps or trips are pinned yet." if ok else "Pack list unavailable"
	actions.Verify.disabled = not ok or not entries
	actions.ClearUnused.disabled = not ok or data.reclaimable<=0
	select(0 if entries else -1)
	if entries: list.select(0)
	if not ok or hashed: notice.text = data.message

func reset_confirmation():
	confirmation = ""
	actions.ReleaseEntry.text = "Remove trip" if selected.get("slot")=="saved" else "Discard rollback"
	actions.ClearUnused.text = "Clear unused scenery"
	notice.text = "Check protected maps and trips for damage without downloading anything."
	if verified or not totals.get("ok",false): notice.text = totals.message

func select(index:int):
	if job or not active(): return
	selected = entries[index] if index>=0 and index<entries.size() else {}
	reset_confirmation()
	actions.ManageRegion.visible = selected.get("key","") in REGIONS
	actions.ReleaseEntry.visible = selected.get("slot","") in ["previous","saved"]
	if not selected:
		heading.text = "No offline packs" if totals.ok else "Cannot read the storage index"
		detail.text = "Prepare an offline map or save a GPS trip to protect its scenery here." if totals.ok else "Cleanup is disabled to protect your files."
		return
	heading.text = selected.title
	var status := "Verified" if verified else "Size checked"
	if selected.missing:
		status = "1 missing or damaged file" if selected.missing==1 else "%d missing or damaged files"%selected.missing
	detail.text = "%s   ·   %s\n%s including shared files\n%s used only by this entry"%[category(selected),status,amount(selected.size),amount(selected.exclusive)]
	if selected.slot=="current": detail.text += "\nManage the region to prepare, refresh or roll back."

func manage():
	if job or not selected or not REGIONS.has(selected.key): return
	ui.show_area(REGIONS[selected.key])

func release_entry():
	if job or selected.get("slot","") not in ["previous","saved"]: return
	if confirmation!="release":
		reset_confirmation()
		confirmation = "release"
		actions.ReleaseEntry.text = "Confirm removal"
		notice.text = "Remove this saved trip?" if selected.slot=="saved" else "Discard this region’s rollback copy?"
		notice.text += " Shared files stay protected. Clear unused scenery separately to free space."
		return
	var result:Dictionary = store.release_entry(selected.slot,selected.key,selected)
	refresh(store.inventory())
	notice.text = result.message

func clear_unused():
	if job: return
	if confirmation!="clear":
		reset_confirmation()
		confirmation = "clear"
		actions.ClearUnused.text = "Confirm cleanup"
		notice.text = "Delete %s of unused scenery? Unpinned drives may need new downloads. Protected files will stay."%amount(totals.reclaimable)
		return
	var result:Dictionary = store.clear_unused(totals.cleanup_revision)
	refresh(store.inventory())
	notice.text = result.message

func verify():
	if job: return
	reset_confirmation()
	job = Thread.new()
	if job.start(store.verify)!=OK:
		job = null
		notice.text = "Unable to start verification."
		return
	list.mouse_filter = MOUSE_FILTER_IGNORE
	list.release_focus()
	list.focus_mode = FOCUS_NONE
	for id in actions: actions[id].disabled = id!="Back"
	notice.text = "Checking file contents…"

func _process(_delta):
	if not job or job.is_alive(): return
	var data:Dictionary = job.wait_to_finish()
	job = null
	if leaving:
		ui.show_area(ui.current)
		return
	list.mouse_filter = MOUSE_FILTER_STOP
	list.focus_mode = FOCUS_ALL
	for button in actions.values(): button.disabled = false
	refresh(data,true)

func leave():
	if not active(): return
	if job:
		leaving = true
		notice.text = "Finishing verification before returning…"
	elif confirmation: reset_confirmation()
	else: ui.show_area(ui.current)

func _exit_tree():
	if job:
		job.wait_to_finish()
		job = null
