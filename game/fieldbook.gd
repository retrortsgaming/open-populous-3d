extends RefCounted

# A single focus owner for the title and pause submenus. The
# window shortcuts remain with their original handlers in the application.
var h
var g
var page=""
var from_state=""
var section=0
var focus=-1
var keyboard_at=Vector2.ZERO
var menu_state=""
var menu_focus=""
var menu_pointer=Vector2.ZERO
const PARTS=["Gates","Tides","Controls","Travel","Orders","Magic","World","Defence","Stones"]
# A tab describes the controls of its own mode, even when opened
# from another match. Give each short instruction a deliberate break.
const SCOPE=["THE TWIN GATES","THE LONG TIDE","BOTH MODES","THE LONG TIDE","BOTH MODES","BOTH MODES","BOTH MODES","THE LONG TIDE","THE OLD STONES"]
const PAGES=[
	[
		["B","Press B to find a channel, then choose Upwell.","Click the gold ripple to raise a crossing."],
		["Select","Drag a box around people or click Army.","Right-click a gate on the minimap."],
		["Powers","Skyfire strikes defenders. Heal gives health back."],
		["Split up","Leave guards at the first gate. Drag a box","around a second group and take the other."],
		["65 seconds","Keep both gates blue for 65 seconds.","Losing a gate resets the countdown."],
		["Space","Return to the hearth. If it falls, you lose.","Gate towers shoot on their own. No crew needed."],
		["Village","Shift + 1 places a lodge for four extra beds.","Shift + 2 trains a guardian with a bow."]],
	[
		["Shift + 1","Place a lodge for four beds. Use Shift + 4","on a finished lodge to add four more."],
		["Alt + 2   /   K","In Train, Alt + 2 trains a builder. Press K or","click the timber count to select your builders."],
		["Y","Capture the marked gate. Keep two on guard.","Your navigator counts as two."],
		["Last 26 s","Keep enemies outside the ring for the final 26s.","At the tide, 12 timber buys one point."],
		["12 points","Reach 12 first or destroy the enemy hearth.","After 24 tides, the higher score wins."],
		["Ties","More time holding marked gates wins a tie.","If both times match, the next point wins."],
		["Alt + 6","Right-click a tree or a project to assign work.","In Train, Alt + 6 restores automatic work."]],
	[
		["Drag   /   Shift","A frame picks fighters. K picks builders.","Hold Shift to add everybody in the frame."],
		["Right-click","Move and fight. Hold Ctrl to move only.","Backspace stops the selected group."],
		["WASD   /   Q E","Pan with WASD. Turn with Q or E. T follows.","Use the wheel to zoom. Tab shows the globe."],
		["Ctrl + 1 to 9","Saves a group. Its number calls it, twice goes there.","Shift + Ctrl + number adds to it."],
		["Alt + number","Uses that number on the open page. F2 changes","the page. Shift + number always builds."],
		["Guardian","In Twin Gates, train one with Shift + 2.","Long Tide: open Train, then Alt + 1."],
		["Ctrl + A","Select everyone on land, including builders."],
		["F10   /   F11"]],
	[
		["Shift + 5","Build a skiff in open water near home.","A skiff carries five people."],
		["Shift + 6","Build a hall with Shift + 2. Launch a two-seat","balloon. Its archers shoot twice as far, 50% harder."],
		["Board","Select people, then right-click your craft. Drag","a box over several craft to send them together."],
		["O   /   T","Press O for the next craft. T follows it.","Right-click a destination to sail or fly."],
		["U","A skiff lets its crew off at the beach you click.","Balloon crews stay aboard until you press U."],
		["H","Locate your navigator at sea.","They cast from boats and balloons too."],
		["Guard home","Keep defenders at the hearth. Enemies can raid","your village while you fight for Reach."]],
	[
		["Right-click","Move and attack. Right-click an enemy lookout","to focus your attack on it."],
		["Shift + right-click","Adds a point to the route, up to 12. The last can","be an attack, a craft to board or work."],
		["Alt + right-click","Patrol to this point and back along the route."],
		["Ctrl + right-click","Go there without stopping to fight."],
		["Guard","Set a campfire. A new order ends the watch."],
		["Backspace","Stop your group or halt the selected craft."],
		["Refund","Right-click a training icon to cancel the last","recruit of that type. Light is capped at 150."],
		["Delete","Select a project in Long Tide. Delete returns","up to 80% of its unused cost."],
		["Rally point","Select your hearth or a finished hall. Right-click","where you want new recruits to gather."]],
	[
		["Pages","Under Magic, pick Powers, Rites or Omens.","Hover over a spell to see its shortcut."],
		["Light","The number below a spell is its cost.","Hover over the light bar to see your income."],
		["Target","The gold ring shows the range. Beyond it your","navigator walks there first. Esc cancels."],
		["Crossings","Upwell raises land. Undertow floods it. Keep clear","of beacons, stones and camps: the ring shows how far."],
		["Tsunami","A rite. Aim it near the shore. It hits both sides.","Move skiffs clear and retreat uphill."],
		["Settlers","Walk up to settlers in white to recruit for free.","Call Settlers recruits from far away. No free beds."],
		["Homeward","Homeward brings a group back to your hearth."]],
	[
		["B   /   Space","B cycles the crossings. Space returns home.","Drag the middle mouse button to turn the view."],
		["Views","The feather opens the gate and scout views.","I visits the shrine. V visits the volcano."],
		["Basin   /   G","Click Basin under the map to visit the statue.","Click again or press Space to go home."],
		["J","Battle scout: a balloon with one archer. It shoots","by itself. Right-click to fly or attack."],
		["?   /   P","Open the guide or pause. In Settings, adjust","sound, shake, speed and autosave."],
		["Saves","Ctrl + S saves. Ctrl + L loads the manual save.","Games load paused. Autosave has its own slot."],
		["Alt + P","Test mode gives free aim and quick builds.","Unlock all protects the hearth. F4 to F9 add props."]],
	[
		["Shift + 2","Build a hall to unlock archers, priests, the","Mage and balloons."],
		["Alt + 3   /   4","In Train, Alt + 3 is an archer and Alt + 4 a priest.","Priests heal allies and convert enemies."],
		["Alt + 5","In Train, Alt + 5 is your one Mage. His fireballs","throw people away and burn buildings."],
		["Shift + 3","Each camp can have four home lookouts","and one small outpost per gate it holds."],
		["Post archers","Select up to four archers. Right-click your","lookout. They climb up one after the other."],
		["Find an archer","Click a lookout, then Select archer or Add one.","A gold chevron marks a staffed lookout."],
		["U  /  Shift + U","Click the lookout. U: all archers come down.","Shift + U: one comes down. The tower shoots on."]],
	[
		["Tide Stone","Send 4 people to kneel here for 20 seconds.","You get free spells, like 2 Firestorms."],
		["Weather Stone","Send 2 people for 12 seconds. It hits enemies with","lightning, heals you or makes a land bridge."],
		["Song House","Send your Navigator here for a new spell. The","Raven Stone sends 3 birds that attack both sides."],
		["Save a spell","Right-click a spell to save one for later.","Gold dots show how many you saved."],
		["Prison","Beat the guards. Keep 3 people at the gate","for 8 seconds. The prisoners join you."],
		["Rest at home","Right-click a finished lodge. People heal there.","With 2 or more, a new builder comes for free."],
		["Final Battle","A spell for tide 9 and later. Both armies fight in","one place. The last side standing wins the match."]]]
# Replacement actions use the same guard for mouse, keyboard and window close.
# A canceled request returns to the exact picker or pause card it came from.
var replacing=""
var return_page=""
var waiting=false
var failed_write=false

func is_load(id):
	return id in ["manual","auto","continue_mission"]

func protect(id):
	if g.shared or g.state not in ["play","pause"] or !g.archive:return false
	if page=="confirm":return true
	if !g.archive.writer and !g.archive.dirty():return false
	if g.state=="play":g.pause_game()
	return_page=page
	replacing=id
	failed_write=false
	open("confirm")
	# Preserve the campaign's automatic exit checkpoint. Never overwrite
	# the very checkpoint the player is trying to load.
	if g.archive.writer:waiting=true
	elif id!="continue_mission" and h.campaign.active() and g.settings.autosave and g.archive.can_save():
		save_first()
	return true

func save_first():
	if g.archive.writer:return
	waiting=g.archive.save()
	failed_write=!waiting
	focus=-1
	h.buttons.clear()
	h.queue_redraw()

func finish_save():
	if page!="confirm" or !waiting or g.archive.writer:return
	if g.archive.dirty():
		# The pending writer may have captured an earlier tick while
		# play continued. Its success is real, but newer orders need saving.
		waiting=false
		failed_write=!g.archive.last_write_ok
		if !failed_write and replacing!="continue_mission" and h.campaign.active() and g.settings.autosave and g.archive.can_save():
			save_first()
			return
		focus=-1
		h.buttons.clear()
		h.queue_redraw()
		return
	# Never replace a board inside its CanvasItem draw callback.
	call_deferred("after_write",replacing)

func after_write(id):
	if page=="confirm" and replacing==id and waiting and !g.archive.writer and !g.archive.dirty():
		complete()

# Closes the page and opens the one it was reached from.
func go_back():
	var old=return_page
	leave()
	if old=="":return
	open(old)
	if old=="settings":h.stone.prefs.choose_tab(h.stone.prefs.CONTROLS)

func complete():
	var id=replacing
	g.archive.discard_confirmed=!waiting
	go_back()
	depart(id)
	g.archive.discard_confirmed=false

func depart(id):
	match id:
		"menu":g.return_to_title()
		"exit":g.close_game()
		"play":g.begin()
		"replay":
			if g.mission:g.atlas.launch(g.stage_index)
			else:
				g.repeat_seed=true
				g.begin()
		"begin_mission":h.campaign.accept(id)
		"manual","auto","continue_mission":
			var slot="campaign" if id=="continue_mission" else id
			if g.archive.restore(slot,true):leave()
			elif page=="campaign":h.campaign.feedback=g.archive.message

func load_key():
	var slot=g.archive.active_slot()
	var id="continue_mission" if slot=="campaign" else slot
	if !g.archive.available(slot):
		if g.archive.writer:g.archive.notice("Please wait for the save to finish.")
		else:g.archive.notice("No campaign checkpoint yet." if slot=="campaign" else "No manual save yet.")
	elif !protect(id):depart(id)

func slot_caption(slot):
	var a=g.archive
	if !a:return "Empty"
	var line=a.label(slot)
	if slot=="campaign" and a.available(slot) and g.get("atlas"):
		var stage=a.recent.get(slot,{}).get("stage",-1)
		if stage>=0 and stage<g.atlas.count():return line+"    •    "+g.atlas.entry(stage).name
	if line.begins_with("Gates "):return "Twin "+line
	if line.begins_with("Tide "):return "Long "+line
	return line

func prompt(x,y):
	var a=g.archive
	var load0=is_load(replacing)
	var can=!load0 and !waiting and a.can_save()
	# Saving has its own row. Keep Back in place while a write settles,
	# and leave no blank row on load-only and practice confirmations.
	var compact=load0 or a.locked()
	var half=136 if compact else 164
	var box=Rect2(x-300,y-half,600,half*2)
	var last=box.end.y-83
	var top=box.position.y
	var menu=h.stone.glass
	menu.shell(box)
	var next={"exit":"Exit game","menu":"Main menu","play":"New world","replay":"Restart",
		"begin_mission":"Start mission","manual":"Load game","auto":"Load game","continue_mission":"Load game"}[replacing]
	var heading={"exit":"Exit the game?","menu":"Return to the main menu?","play":"Start a new world?",
		"replay":"Restart this mission?" if h.campaign.active() else "Restart this world?",
		"begin_mission":"Start this mission?","manual":"Load the manual save?",
		"auto":"Load the autosave?","continue_mission":"Load the checkpoint?"}[replacing]
	var overline="UNSAVED PROGRESS"
	var info="This match has not been saved." if a.receipt.is_empty() else "Changes since your last save will be lost."
	var detail="Choose Back to return to the pause menu."
	if load0:
		var slot="campaign" if replacing=="continue_mission" else replacing
		detail="Load    •    "+a.location(slot)+"    •    "+slot_caption(slot)
	elif can:detail="Saving replaces your "+("campaign checkpoint." if h.campaign.active() else "manual save.")
	if a.locked():
		overline="PRACTICE RUN"
		info="Practice runs cannot be saved."
	elif failed_write:
		info="Could not save your game. Your match is still paused."
		detail=a.message
	if waiting:
		overline="PLEASE WAIT"
		heading="Saving your game"
		info="Next    •    "+next
		detail="Choose Back to stay here. Saving will continue."
	menu.heading(overline,x,top+38)
	menu.carve(h.face,heading,x,top+97,33,h.PALE,1,534)
	h.label(h.font,info,x,top+136,18,h.PALE,1,540)
	h.label(h.font,detail,x,top+162,16,h.SOFT,1,530)
	h.stone.glass.button("back",Rect2(x-255,last,510 if waiting else 214,47),"Back",!can)
	if can:
		var action={"exit":"Save and exit","menu":"Save and return","play":"Save and start",
			"replay":"Save and restart","begin_mission":"Save and start"}[replacing]
		h.stone.glass.button("save_first",Rect2(x-255,top+188,510,46),action,true)
	if !waiting:
		var label0=next if load0 or a.locked() else "Leave without saving"
		h.stone.glass.button("discard",Rect2(x-30,last,285,47),label0)
	if focus>=0 and focus<h.buttons.size():h.stone.glass.focus(h.buttons[focus][1],.0 if page=="guide" else 1.)

func _init(hud):
	h=hud
	g=h.game
func leave():
	if h.stone and h.stone.prefs.visible:h.stone.prefs.dismiss()
	reset_menu()
	page=""
	replacing=""
	return_page=""
	waiting=false
	failed_write=false
	focus=-1
	h.buttons.clear()
	h.queue_redraw()
func showing():
	if page!="" and from_state!=g.state:leave()
	return page!=""
func open(id):
	reset_menu()
	page=id
	from_state=g.state
	section=1 if g.expedition and !g.shared and !h.campaign.active() else 0
	focus=-1
	h.buttons.clear()
	h.queue_redraw()
	if id=="settings":h.stone.prefs.enter()
# The list of keys lies in the field guide. Its Back returns to the settings.
func look_up_keys():
	open("guide")
	section=PARTS.find("Controls")
	return_page="settings"
func go(delta):
	section=posmod(section+delta,PARTS.size())
	h.queue_redraw()
# A keyboard target only exists after a navigation key. A new menu, a
# pointer gesture or a page switch always clears it. Unfocused Enter
# remains the title shortcut and does nothing on a pause or result card.
func reset_menu():
	menu_focus=""
	menu_state=""
func base_frame():
	if page=="confirm" and waiting:finish_save()
	if page!="" and focus>=0 and keyboard_at.distance_squared_to(h.cursor)>16.:
		for i in h.buttons.size():
			if i!=focus and h.buttons[i][1].has_point(h.cursor):
				focus=-1
				break
	if page!="" or g.state not in ["menu","pause","lost","won"] or g.booting:
		reset_menu()
		return
	if menu_state!=g.state:
		menu_focus=""
	elif g.state=="menu":
		h.stone.check_pointer(h.cursor)
	elif menu_focus!="" and menu_pointer.distance_squared_to(h.cursor)>16.:
		# Pointer jitter over the island must not change the Enter target.
		# Test actual controls from the last frame before rebuilding them.
		for pair in h.buttons:
			if pair[0]!=menu_focus and pair[1].has_point(h.cursor):
				menu_focus=""
				break
	menu_state=g.state
func hot(id,bounds):
	if page=="" and g.state=="menu":return h.stone.hot(id,bounds)
	if page!="" and focus>=0:return false
	if menu_state==g.state and menu_focus!="":return menu_focus==id
	return bounds.has_point(h.cursor)
func menu_mark():
	if menu_state!=g.state or menu_focus=="":return
	var r=h.button_at(menu_focus)
	if !r.has_area():reset_menu();return
	h.stone.glass.focus(r)
func menu_neighbor(key):
	var current=h.button_at(menu_focus)
	var horizontal=key in [KEY_LEFT,KEY_RIGHT]
	var advance=1. if key in [KEY_DOWN,KEY_RIGHT] else -1.
	var best=INF
	var found=menu_focus
	for pair in h.buttons:
		var delta=pair[1].get_center()-current.get_center()
		var along=(delta.x if horizontal else delta.y)*advance
		var across=absf(delta.y if horizontal else delta.x)
		if along<.5 or (horizontal and across>4.):continue
		var score=along+across*.42
		if score>=best:continue
		best=score
		found=pair[0]
	return found
func base_key(e):
	if g.state not in ["menu","pause","lost","won"] or g.booting:return false
	if e.ctrl_pressed and e.keycode==KEY_L:reset_menu()
	if e.ctrl_pressed or e.alt_pressed or e.meta_pressed:return false
	if menu_state!=g.state or h.buttons.is_empty():return false
	var key=e.keycode
	if key in [KEY_ESCAPE,KEY_P,KEY_L,KEY_R]:
		reset_menu()
		return false
	if key in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
		if menu_focus=="":return false
		var target=h.button_at(menu_focus)
		reset_menu()
		if target.has_area():h.press(target.get_center(),MOUSE_BUTTON_LEFT)
		return true
	if key not in [KEY_TAB,KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT]:return false
	var at=-1
	for j in h.buttons.size():
		if h.buttons[j][0]==menu_focus:at=j;break
	var before=menu_focus
	if at<0:menu_focus=h.buttons[-1 if key==KEY_TAB and e.shift_pressed else 0][0]
	elif key==KEY_TAB:menu_focus=h.buttons[posmod(at+(-1 if e.shift_pressed else 1),h.buttons.size())][0]
	else:menu_focus=menu_neighbor(key)
	menu_pointer=g.cursor
	if before!=menu_focus:g.mixbus.fx("click",.17)
	h.queue_redraw()
	return true
func command(e):
	if !showing():
		if e.ctrl_pressed and e.keycode==KEY_L and g.state in ["play","pause"] and g.archive:
			load_key()
			return true
		if e.keycode==KEY_Y and g.state=="pause" and !e.ctrl_pressed and !e.alt_pressed and !e.meta_pressed:
			h.pause.locate()
			return true
		if e.keycode==KEY_R and g.state=="pause":
			if !protect("replay"):depart("replay")
			return true
		return base_key(e)
	if page=="settings":return h.stone.prefs.key(e)
	if e.keycode==KEY_M:
		if g.get("settings"):g.settings.toggle("sound")
		return true
	if page=="archive" and e.ctrl_pressed and g.get("archive"):
		if e.keycode==KEY_S and g.state=="pause":
			g.archive.save()
			focus=-1
			return true
		if e.keycode==KEY_L:
			if g.state=="pause":load_key()
			elif g.archive.restore():leave()
			return true
	if e.keycode==KEY_ESCAPE:
		g.mixbus.fx("click",.36)
		go_back()
		return true
	if page=="campaign":return h.campaign.select_key(e)
	if page=="guide" and e.keycode in [KEY_LEFT,KEY_RIGHT]:
		go(1 if e.keycode==KEY_RIGHT else -1)
		focus=section
		keyboard_at=g.cursor
		g.mixbus.s45.page(g.mixbus,.3)
		return true
	if !h.buttons.is_empty():
		var count=h.buttons.size()
		if e.keycode in [KEY_DOWN,KEY_UP,KEY_TAB,KEY_LEFT,KEY_RIGHT]:
			var reverse=e.keycode in [KEY_UP,KEY_LEFT] or (e.keycode==KEY_TAB and e.shift_pressed)
			focus=(count-1 if reverse else 0) if focus<0 else posmod(focus+(-1 if reverse else 1),count)
			keyboard_at=g.cursor
			h.queue_redraw()
		if e.keycode in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE] and focus>=0 and focus<count:
			accept(h.buttons[focus][0])
	return true
func accept(id):
	if page!="campaign" or id!="begin_mission" or !g.atlas.unlocked(h.campaign.selected):g.mixbus.fx("click",.33)
	if page=="confirm":
		if id=="back":go_back()
		elif !waiting and id=="save_first":save_first()
		elif !waiting and id=="discard":complete()
		return
	if id=="back":
		go_back()
	elif id=="begin_mission" and page=="campaign" and g.atlas.unlocked(h.campaign.selected):
		if !protect(id):depart(id)
	elif id=="continue_mission" and page in ["campaign","archive"] and h.campaign.resumable():
		if !protect(id):depart(id)
	elif page=="campaign":h.campaign.accept(id)
	elif id=="lesson_restart" and page=="guide" and g.state=="pause" and g.get("lesson"):
		leave()
		g.pause_game()
		g.lesson.restart()
	elif id.begins_with("part"):
		section=int(id.trim_prefix("part"))
	elif id in ["manual","auto"] and g.get("archive") and g.archive.available(id) and g.store_id[0]!="":
		if !protect(id):depart(id)
	h.queue_redraw()
func respond(p,b):
	if b==MOUSE_BUTTON_RIGHT:
		accept("back")
		return
	if b==MOUSE_BUTTON_LEFT:
		for item in h.buttons:
			if item[1].has_point(p):
				focus=-1
				accept(item[0])
				return
func page_frame():
	h.buttons.clear()
	h.hint=""
	var menu=h.stone.glass
	menu.begin(g.state+"/"+(h.stone.prefs.tag() if page=="settings" else page))
	var x=roundf(h.size.x*.5)
	var y=roundf(h.size.y*.5)
	menu.dim()
	if page=="confirm":
		prompt(x,y)
		return
	if page=="campaign":
		h.campaign.page(x,y)
		return
	if page=="settings":
		h.stone.prefs.page(x,y)
		return
	var card=Rect2(x-332,y-325,664,650)
	menu.shell(card)
	var top=card.position.y
	var name0={"archive":"Saved games","guide":"Field guide"}[page]
	if page=="archive" and g.state=="pause":name0="Load game"
	var title0=("THE LONG TIDE" if g.expedition else "THE TWIN GATES") if g.state=="pause" else "OPENPOPULOUS3D"
	if page=="guide":title0="MULTIPLAYER" if g.shared and section==0 else SCOPE[section]
	if h.campaign.active():title0=h.campaign.title()
	menu.heading(title0,x,top+38)
	menu.carve(h.face,name0,x,top+100,42,h.PALE,1)
	match page:
		"guide":guide(x,top)
		"archive":archive(x,top)
	var restart=page=="guide" and g.state=="pause" and g.get("lesson")!=null
	# One gold action on a page. Where a save can be loaded, that is it.
	var gold=!menu.stone or page!="archive" or !h.buttons.any(func(pair):return is_load(pair[0]))
	# The same Back as in Settings: arrow and word on the left, its key on the right.
	var way=Rect2(x-281,top+574,271 if restart else 562,45)
	var plain=!h.stone.glass.has_method("command")
	if plain:h.stone.glass.button("back",way,"Back",gold)
	else:h.stone.glass.command("back",way,"back","Back","Esc",gold)
	if restart:h.stone.glass.button("lesson_restart",Rect2(x+2,top+574,279,45),"Restart tutorial")
	if plain:h.label(h.strong,"Esc",x-233,top+602,14,h.UMBER if gold else h.HONEY,1)
	if focus>=0 and focus<h.buttons.size():
		h.stone.glass.focus(h.buttons[focus][1],.0 if page=="guide" else 1.)
func archive(x,top):
	var a=g.archive
	var campaign=h.campaign.active()
	var rows=["manual","auto"]
	if campaign:rows.push_front("campaign")
	elif h.campaign.resumable():rows.append("campaign")
	var any_save=rows.any(func(slot):return a and a.available(slot))
	var text0="Choose a save to load. Games open paused." if any_save else "No saved games yet."
	if a and a.writer:text0="Saving your game..."
	elif campaign and a.locked():text0="Practice runs cannot be saved. You can load a previous game."
	h.label(h.font,text0,x,top+146,17,h.SOFT,1,558)
	var menu=h.stone.glass
	var count=rows.size()
	var height=98 if count==3 else 122
	var first=top+(172 if count==3 else 202)
	for j in count:
		var slot=rows[j]
		var id="continue_mission" if slot=="campaign" else slot
		var ok=a and a.available(slot) and g.store_id[0]!=""
		var b=Rect2(x-281,first+j*(height+10),562,height)
		var lit=menu.light(id,ok and menu.hot_at(id,b))
		menu.plate(b,lit,false,ok)
		if ok:h.buttons.append([id,b])
		var line=a.location(slot) if a else "Saved game"
		var note=slot_caption(slot)
		var mid=b.get_center().y
		var mark=Vector2(b.position.x+43,mid)
		if !(slot=="campaign" and menu.stone):h.brush.draw_arc(mark,24.5,.22,TAU-.22,36,Color(h.BRASS,.71 if ok else .3),1.6,true)
		if slot=="campaign" and menu.stone:h.campaign.pages.checkpoint(mark,ok)
		elif slot=="campaign":h.campaign.necklace(mark)
		else:menu.insignia("auto" if slot=="auto" else "save",mark,h.HONEY if ok else h.SOFT)
		h.label(h.strong,line,b.position.x+85,mid-5,20,h.SHELL if ok else h.SOFT,0,308)
		h.label(h.font,note,b.position.x+85,mid+23,17,h.PALE if ok else h.SOFT,0,308)
		if ok:
			var r=Rect2(b.end.x-149,mid-22,125,44)
			menu.plate(r,lit,true)
			h.label(h.strong,"Load",r.get_center().x,mid+6,18,h.INK,1)
	var note="Pause a match and select Save game to create a save."
	if any_save:note="Manual saves and autosaves have separate slots."
	if campaign:note="Campaign saves and autosaves share one checkpoint."
	if a and a.remaining>0:note=a.message
	elif a and !a.storage(a.active_slot()).write_enabled:note="Cannot find the save folder."
	h.label(h.font,note,x,top+531,16,h.JADE if a and a.remaining>0 else h.SOFT,1,556)
func guide(x,top):
	var spans=[]
	var spare=564.
	var names=PARTS
	if h.campaign.active():
		names=PARTS.duplicate()
		names[0]="Mission"
		names[1]="Village"
	elif g.shared:
		names=PARTS.duplicate()
		names[0]="Match"
	for title in names:
		var span=ceilf(h.width(h.strong,title,16))
		spans.append(span)
		spare-=span
	var edge=.0
	for j in PARTS.size():
		var left=roundf(edge)
		edge+=spans[j]+spare/PARTS.size()
		var r=Rect2(x-281+left,top+126,roundf(edge)-left-2,39)
		var menu=h.stone.glass
		var lit=menu.light("part"+str(j),menu.hot_at("part"+str(j),r))
		if menu.stone:
			menu.tab("part"+str(j),r,names[j],j==section)
			continue
		menu.plate(r,lit)
		if j==section:h.rect(r.position.x+5,r.end.y-3,r.size.x-10,3,h.JADE)
		h.buttons.append(["part"+str(j),r])
		h.label(h.strong,names[j],r.get_center().x,r.get_center().y+6,16,h.JADE if section==j else h.PALE,1,r.size.x-8)
	var lines=PAGES[section]
	if h.campaign.active():lines=h.campaign.help_rows(section,lines)
	elif g.shared and section==0:lines=preload("res://net/gate_edge.gd").guide()
	var y=top+188
	var rows=[]
	var count=0
	for entry in lines:
		var body=entry.slice(1) if entry.size()>1 else ["F10 toggles the HUD. F11 switches full screen."]
		for line in body:
			if h.width(h.font,line,16)>400.:
				body=h.wrap_words(h.font," ".join(body),16,400.)
				break
		rows.append(body)
		count+=body.size()
	var gap=clampf(floorf((340.-count*22.)/maxf(1.,lines.size()-1.)),3.,18.)
	var kit=h.stone.glass
	if kit.stone:kit.sheet(Rect2(x-287,top+172,574,364))
	for i in lines.size():
		var entry=lines[i]
		var body=rows[i]
		if kit.stone:
			kit.key_words(entry[0],x-270,y+16,16,129)
			if i>0:h.brush.draw_line(Vector2(x-270,y-gap*.5+1.),Vector2(x+270,y-gap*.5+1.),Color("7a563040"),1.,true)
		else:
			h.label(h.strong,entry[0],x-270,y+16,16,h.HONEY,0,129)
			h.rect(x-138,y+2,1,body.size()*22-3,Color(h.BRASS,.45))
		for line in body:
			h.label(h.font,line,x-126,y+16,16,kit.INKED if kit.stone else h.PALE,0,400)
			y+=22
		y+=gap
	h.label(h.font,"Use the left and right arrows to turn pages.",x,top+(557 if kit.stone else 550),15,h.SOFT,1,556)
