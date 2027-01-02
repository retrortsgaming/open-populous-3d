extends RefCounted

# A mission may be previewed even while locked. Row selection never starts
# a match. Only a deliberate Enter or a press on a footer action can do so.
var h
var g
var selected=-1
var target=null
var gate=-1
var tracked_raider=-1
var mission=null
var focus_id=""
var feedback=""
const STORY="The Third Lantern"
const ScriptBook=preload("res://voyage_lines.gd")
var last_recap=""
var recap_lines=[]
# A locked page can preview the play style, without revealing what
# happens to the brothers. Practice and earned pages show the story.
const PREVIEWS=[
	["",""],
	["A crossing","A strip of sea separates the villages. Upwell can lift the seabed high enough for a column of people to cross."],
	["High ground","An archer in a lookout can see farther and hit harder. The trail below bends out of sight of the village."],
	["Allies","The white camps are scattered across the island. Their families can join you if the village has room."],
	["Sea passage","Five people fit in a skiff. More than one boatload must reach the far shore before the expedition can move inland."],
	["Flight","The wind can carry two people in a balloon over the cliffs. Everyone on the ground will have to hold out without them."],
	["Sanctuary","There is little flat land to spare. Expanding a lodge makes space for another family under the same roof."],
	["A blockade","The fleet needs a beach to land on. A wave can sweep away the coastal defences and any skiffs caught in its path."],
	["The valley","Four armies are converging on the heights. Archers can fire from behind the front rank as the lines close on Crown."],
	["The last stand","The valley will draw fighters from every shore. A small party left behind can keep watch over the hearth."]
]
var last_ending=""
var epilogue_rows=[]
var epilogue_size=20
var locate_run=0
var locate_phase=-1
var locate_time=0.
var locate_order=null

const Pages=preload("res://chronicle_page.gd")
var pages

func _init(hud):
	h=hud
	g=h.game
	pages=Pages.new(h,self)

func active():
	return g.get("stage_index")!=null and g.stage_index>=0 and g.get("atlas")!=null
func available():
	return g.store_id[0]!="" and g.get("atlas")!=null and g.atlas.count()>0
func resumable():
	if h.book.page=="campaign" and g.atlas.practice_picker():return false
	return g.get("atlas_log")!=null and g.atlas_log.resumable() and g.store_id[0]!=""
func practice():
	return active() and g.get("trial_run")==true
func title():
	return "MISSION %02d"%[g.stage_index+1]
func record():
	return g.atlas.entry(g.stage_index)
func next_open():
	return active() and g.state=="won" and !practice() and g.stage_index+1<g.atlas.count() and g.atlas.unlocked(g.stage_index+1)
func action(id):
	if id=="campaign" and available():
		open()
		return true
	if !active():return false
	match id:
		"mission_next":
			if next_open():g.atlas.launch(g.stage_index+1)
		"replay":g.atlas.launch(g.stage_index)
		"objective","objective_top","tide":
			if mission:mission.visit()
		_:return false
	return true

func toggle_practice():
	if g.state!="menu" or !available() or (h.book.showing() and h.book.page!="campaign"):return false
	g.atlas.all_missions=!g.atlas.all_missions
	click_sound()
	if h.book.page=="campaign":
		# Keep the preview in place so a lock is restored on the same row.
		focus_id=""
		feedback=""
		h.book.focus=-1
		h.buttons.clear()
		h.queue_redraw()
	else:open()
	return true

func open():
	if !available():return
	# Default to the next playable chapter. Returning from a specific
	# mission keeps that one selected, including an unsuccessful attempt.
	selected=0
	if active():selected=g.stage_index
	else:
		for i in g.atlas.count():
			if !g.atlas.unlocked(i):break
			selected=i
			if !g.atlas.cleared(i):break
	focus_id=""
	feedback=""
	g.mixbus.s45.book(g.mixbus)
	h.book.open("campaign")

func click_sound(soft=false):
	g.mixbus.fx("click",.17 if soft else .33)

func move_to(i):
	var n=posmod(i,g.atlas.count())
	if n!=selected:g.mixbus.s45.page(g.mixbus,.17)
	selected=n
	focus_id=""
	feedback=""
	# Chapter rows are the first entries in the hit list. Keep the
	# keyboard owner until a pointer actually crosses to a different
	# row, just as on the title screen. Enter still starts the preview.
	h.book.focus=selected
	h.book.keyboard_at=g.cursor
	h.queue_redraw()

func select_key(event):
	var key=event.keycode
	if event.ctrl_pressed and key==KEY_L and !event.alt_pressed and !event.meta_pressed:
		if resumable():h.book.accept("continue_mission")
		else:feedback="No campaign checkpoint available."
		h.queue_redraw()
		return true
	if event.ctrl_pressed or event.meta_pressed or event.alt_pressed:return true
	if key in [KEY_DOWN,KEY_UP,KEY_LEFT,KEY_RIGHT,KEY_HOME,KEY_END]:
		var aim=selected+(1 if key in [KEY_DOWN,KEY_RIGHT] else -1)
		if key==KEY_HOME:aim=0
		if key==KEY_END:aim=g.atlas.count()-1
		move_to(aim)
		return true
	if key==KEY_TAB:
		var options=["back"]
		if resumable():options.append("continue_mission")
		if g.atlas.unlocked(selected):options.append("begin_mission")
		var at=options.find(focus_id)
		var step=-1 if event.shift_pressed else 1
		focus_id=options[posmod(at+step,options.size())] if at>=0 else options[-1 if event.shift_pressed else 0]
		h.book.keyboard_at=g.cursor
		for i in h.buttons.size():
			if h.buttons[i][0]==focus_id:h.book.focus=i;break
		click_sound(true)
		h.queue_redraw()
		return true
	if key in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
		h.book.accept(focus_id if focus_id!="" else "begin_mission")
	return true

func accept(id):
	focus_id=""
	h.book.focus=-1
	if id.begins_with("chapter_"):
		selected=clampi(int(id.trim_prefix("chapter_")),0,g.atlas.count()-1)
		feedback=""
	elif id=="begin_mission" and g.atlas.unlocked(selected):
		if g.atlas.launch(selected):h.book.leave()
		else:
			feedback=g.notice if g.expiry>0 else "The mission could not be opened."
			click_sound(true)
	elif id=="continue_mission" and resumable():
		if g.atlas_log.resume():h.book.leave()
		else:feedback="The checkpoint could not be opened."
	h.queue_redraw()

func latch(p,col):
	var x=round(p.x)
	var y=round(p.y)
	h.rect(x-5,y-1,11,8,col)
	h.rect(x-4,y-5,2,5,col)
	h.rect(x+3,y-5,2,5,col)
	h.rect(x-2,y-7,5,2,col)
	h.rect(x,y+1,1,3,h.INK if col!=h.rail.INK else h.rail.PAPER)

# Folded paper lanterns echo the signal carried from chapter to chapter.
# Draw the brass edge separately so the light reads even on a bright scene.
func lantern(p,scale0=1.,light=1.):
	var amber=Color("f39946").lerp(h.HONEY,light*.55)
	for j in 3:
		h.brush.draw_circle(p,(33.-7.*j)*scale0,Color(amber,(.032+.026*j)*light),true,-1.,true)
	var corners=[Vector2(-8,-15),Vector2(8,-15),Vector2(13,-9),Vector2(10,11),Vector2(6,15),Vector2(-6,15),Vector2(-10,11),Vector2(-13,-9)]
	var rim=PackedVector2Array()
	for corner in corners:rim.append(p+corner*scale0)
	h.brush.draw_colored_polygon(rim,Color("c35d24").lerp(amber,light*.45))
	rim.append(rim[0])
	h.brush.draw_polyline(rim,h.SHELL,1.35*scale0,true)
	for side in [-1,1]:
		h.brush.draw_line(p+Vector2(side*6,-15)*scale0,p+Vector2(side*4,15)*scale0,Color(h.UMBER,.45),scale0,true)
	for offset in [-12,12]:
		h.brush.draw_line(p+Vector2(-10,offset)*scale0,p+Vector2(10,offset)*scale0,h.WOOD,1.5*scale0,true)
	h.brush.draw_line(p+Vector2(-6,16)*scale0,p+Vector2(6,16)*scale0,h.SHELL,2.*scale0,true)
	h.pip(p+Vector2(0,1)*scale0,1.85*scale0,Color(h.SHELL,.66))
	h.pip(p+Vector2(0,2)*scale0,1.12*scale0,h.PALE)

func necklace(origin):
	# A chart of three islands repeats on the book and its menu entry.
	var track=PackedVector2Array([origin+Vector2(-16,4),origin+Vector2(0,-5),origin+Vector2(16,3)])
	h.brush.draw_polyline(track,h.BRASS,1.6,true)
	for j in 3:
		h.pip(track[j],1.45,h.HONEY if j==1 else h.SHELL)
		h.pip(track[j],.64,h.INK)

func entry_button(x,y):
	var r=Rect2(x-234,y,468,58)
	var menu=h.stone.glass
	var lit=menu.choice("campaign",r,menu.stone,true)
	if menu.stone:
		pages.entry(r,lit)
		return
	necklace(Vector2(r.position.x+43,y+29))
	h.label(h.face,"Campaign",r.position.x+87,y+37,25,h.PALE.lerp(h.SHELL,lit),0,146)
	var preview=g.atlas.practice_picker()
	h.label(h.font,"Practice on    Alt + P" if preview else "Alt + P   Practice",r.end.x-65,y+35,16,h.HONEY if preview else menu.FAINT,2,159)
	menu.keycap(Vector2(r.end.x-32,y+29),"C",28.,lit)

func row_hot(bounds):
	return h.book.focus<0 and focus_id=="" and bounds.has_point(h.cursor)

func mission_row(i,r):
	var open0=g.atlas.unlocked(i)
	var won=g.atlas.cleared(i)
	var current=selected==i
	var menu=h.stone.glass
	var id="chapter_"+str(i)
	var lit=menu.light(id,row_hot(r))
	var a=r.position
	var c=r.get_center()
	var text0=h.PALE if open0 else Color("b0c9c7")
	menu.row(r,lit,current)
	if current and h.book.focus==i and focus_id=="":menu.focus(r.grow(-1),.0)
	if i>0:h.rect(a.x+56,a.y-2,r.size.x-77,1,Color(h.BRASS,.18))
	var number=Vector2(a.x+28,c.y)
	var rim=h.JADE if won else (h.HONEY if open0 or current else Color("63848a"))
	h.brush.draw_circle(number,15.,menu.DEEP,true,-1.,true)
	h.brush.draw_arc(number,15.,.0,TAU,32,rim,1.9 if current else 1.15,true)
	h.label(h.strong,"%02d"%(i+1),number.x,c.y+5,15,h.SHELL if current else text0,1,25)
	h.label(h.strong,g.atlas.entry(i).name,a.x+57,c.y+6,18,h.SHELL if current else text0,0,r.size.x-104)
	var p=Vector2(r.end.x-24,c.y)
	if won:
		h.brush.draw_polyline(PackedVector2Array([p+Vector2(-7,0),p+Vector2(-2,5),p+Vector2(7,-6)]),h.JADE,2.4,true)
	elif !open0:latch(p,h.SOFT)
	else:
		menu.diamond(p,1.65,h.HONEY)
		h.pip(p,.68,h.INK)
	h.buttons.append([id,r])

func paragraph(content,x,base,w,font_size,lines,color,area=96):
	var rows=h.wrap_words(h.font,content,font_size,w)
	var pitch=ceili(h.font.get_height(font_size))+1
	while (rows.size()>lines or pitch*rows.size()>area) and font_size>14:
		font_size-=1
		rows=h.wrap_words(h.font,content,font_size,w)
		pitch=ceili(h.font.get_height(font_size))+1
	for row in rows:
		h.label(h.font,row,x,base,font_size,color,0,w)
		base+=pitch

# Under a row of new tools. A chapter with many of them has narrow places,
# so a name of two words takes two rows before it gets too small to read.
func tool_name(id,x,base,room,size0,tone):
	var title=g.A.ACTIONS[id].title
	var words=title.split(" ",false)
	if words.size()<2 or h.width(h.strong,title,14)<=room:
		h.label(h.strong,title,x,base,size0,tone,1,room)
		return
	h.label(h.strong,words[0],x,base-4,14,tone,1,room)
	h.label(h.strong," ".join(words.slice(1)),x,base-4+ceilf(h.strong.get_height(14)),14,tone,1,room)

func chapter_marks(data,left,y,width):
	# A preview uses the same names, glyphs and order as the command bar.
	# Practice opens all missions, but only the chapter's new tools belong here.
	var prior=g.atlas.entry(selected-1).allow if selected>0 else []
	var commands=[]
	for id in data.allow:
		if id not in prior and g.A.ACTIONS.has(id):commands.append(id)
	if commands.is_empty():
		paragraph(data.unlocks,left,y+12,width,17,2,h.PALE)
		return
	var stride=minf(122.,width/float(commands.size()))
	var edge=left+.5*(width-commands.size()*stride)
	for i in commands.size():
		var id=commands[i]
		var point=Vector2(roundf(edge+(i+.5)*stride),y)
		h.brush.draw_circle(point+Vector2(0,2),24.5,h.INK,true,-1.,true)
		h.brush.draw_circle(point,24.,h.BRASS,true,-1.,true)
		h.brush.draw_circle(point,22.,Color("ffe0a2"),true,-1.,true)
		h.rail.mark(id,point,36.)
		tool_name(id,point.x,y+46,stride-4.,16,h.PALE)

func page_note(open0,preview):
	var note="Select a chapter to read its story."
	if g.state=="menu" and resumable():note="Starting a mission keeps your checkpoint until the next campaign save."
	elif g.state=="menu" and g.atlas_log and g.atlas_log.earlier_checkpoint and g.archive and !g.archive.recent.has("campaign"):
		note="Your finished missions carry over. The last checkpoint belongs to an earlier version."
	if g.state=="pause":note="Select a mission to see its objective. Back returns to the paused match."
	if !open0:note="Complete mission %02d to unlock this one."%selected
	if g.atlas_log and g.atlas_log.warning!="" and open0:note=g.atlas_log.warning
	if preview:note="Alt + P returns to your earned missions. Your checkpoint stays safe." if g.state=="menu" else "Turn off practice with Alt + P at the main menu."
	if feedback!="":note=feedback
	if g.archive and g.archive.remaining>0 and feedback!="":note=g.archive.message
	return note

func page(x,y):
	if Pages.modern("ui_book"):
		pages.campaign(x,y)
		return
	var box=Rect2(x-472,y-352,944,704)
	var top=box.position.y
	var left=box.position.x+43
	var right=x-9
	var width=428
	var menu=h.stone.glass
	menu.shell(box)
	var edge=ceilf(h.width(h.face,STORY,38)*.5)+41.
	lantern(Vector2(x-edge,top+56),.88)
	lantern(Vector2(x+edge,top+56),.88)
	h.label(h.face,STORY,x,top+69,38,h.PALE,1)
	var complete=0
	for i in g.atlas.count():
		if g.atlas.cleared(i):complete+=1
	var preview=g.atlas.practice_picker()
	if preview:h.label(h.strong,"PRACTICE    •    All %d missions open    •    No saves or unlocks"%g.atlas.count(),x,top+100,16,h.HONEY,1,842)
	else:h.label(h.font,"%d of %d missions complete"%[complete,g.atlas.count()],x,top+100,17,menu.FAINT,1)
	if focus_id!="" and h.book.keyboard_at.distance_squared_to(h.cursor)>16.:
		focus_id=""
		h.book.focus=-1
	menu.rule(x,top+116,862.,Color(h.BRASS,.68))
	h.rect(x-36,top+130,1,432,Color(h.BRASS,.46))
	h.rect(left+28,top+149,1,44.*(g.atlas.count()-1),Color(h.BRASS,.6))
	for i in g.atlas.count():
		mission_row(i,Rect2(left,top+128+i*44,364,42))
	var data=g.atlas.entry(selected)
	var open0=g.atlas.unlocked(selected)
	var done=g.atlas.cleared(selected)
	var status="Practice" if preview else ("Complete" if done else ("Available" if open0 else "Locked"))
	var tone=h.JADE if done else (h.HONEY if open0 else h.SOFT)
	var mode=data.mode if open0 else PREVIEWS[selected][0]
	var brief=data.brief if open0 else PREVIEWS[selected][1]
	h.label(h.strong,"MISSION %02d    /    %s    /    %s"%[selected+1,mode,status],right,top+151,16,tone,0,width)
	h.label(h.face,data.name,right,top+194,34,h.PALE,0,width)
	paragraph(brief,right,top+226,width,18,4,menu.FAINT,98)
	h.brush.draw_rect(Rect2(right-2,top+319,width+8,104),Color("03172373"))
	h.rect(right-2,top+319,3,104,Color(h.HONEY,.78))
	h.label(h.strong,"Objective",right+16,top+345,17,h.HONEY)
	paragraph(data.goal,right+16,top+371,width-24,18,3,h.PALE,66)
	h.label(h.strong,"New this mission",right,top+451,17,h.HONEY)
	menu.rule(right+290,top+445,252.,Color(h.BRASS,.7))
	chapter_marks(data,right,top+503,width)
	var foot=top+624
	var note=page_note(open0,preview)
	h.label(h.font,note,x,top+600,16,h.SOFT if open0 else h.SHELL,1,846)
	var again=resumable()
	menu.button("back",Rect2(left,foot,168 if again else 316,45),"Back")
	if again:
		menu.button("continue_mission",Rect2(left+180,foot,328,45),"Resume    "+g.atlas_log.resume_label())
	var start=Rect2(left+(520 if again else 328),foot,338 if again else 530,45)
	if open0:
		menu.button("begin_mission",start,"Start practice" if preview else ("Replay mission" if done else "Start mission"),true)
	else:
		menu.plate(start,.0,false,false)
		latch(start.get_center()-Vector2(52,0),h.SOFT)
		h.label(h.strong,"Locked",start.get_center().x+10,foot+29,18,h.SOFT,1)
	if focus_id!="":
		var r=h.button_at(focus_id)
		if r.has_area():menu.focus(r)
		else:
			focus_id=""
			h.book.focus=-1

# Only the previous completed event belongs here, even if its spoken cue
# was skipped. The opening and older saves without that event use the brief.
func recap_row(brief,route,phase):
	var line=brief
	if phase>0 and phase<route.size():line=ScriptBook.AFTER.get(route[phase-1],brief)
	if last_recap!=line:
		last_recap=line
		recap_lines=h.wrap_words(h.font,line,16,400.)
		if recap_lines.size()>1:
			for span in range(384,287,-16):
				var candidate=h.wrap_words(h.font,line,16,span)
				if candidate.size()!=recap_lines.size():break
				if h.width(h.font,candidate[-1],16)>h.width(h.font,recap_lines[-1],16):
					recap_lines=candidate
	return ["Story so far"]+recap_lines

func help():
	var data=record()
	var goal=mission.hint() if mission else data.goal
	var rows=[["Mission %02d"%(g.stage_index+1),data.name]]
	if mission and g.state=="pause":
		rows.append(recap_row(data.brief,mission.route,mission.phase_index()))
	return rows+[
		["Objective",mission.headline() if mission else data.goal],
		["How to play",goal],
		["Gold marker","Click the top strip to see your destination.","The diamonds on the left trace the journey."],
		["Locked actions","Hover a lock to see when it opens.","Winning a mission opens the next."],
		["Saved games","Pause to save or resume your checkpoint.","Test mode turns off saving and progress."]]

# Read the target once per draw. Moving raiders, camps and threatened
# buildings can change before the player reaches them.
func prepare():
	gate=-1
	tracked_raider=-1
	mission=g.get("mission") if active() else null
	target=null
	if !mission or g.state!="play":return
	target=mission.target()
	if target==null:return
	for i in g.gates.size():
		if g.gates[i].p.distance_squared_to(target)<.01:
			gate=i
			return
	if mission.has_method("raider"):
		var unit=mission.raider()
		if unit and !unit.veil and unit.p.distance_squared_to(target)<.01:tracked_raider=unit.id
func on_gate(candidate):
	if mission:return gate>=0 and g.gates[gate]==candidate
	return g.tide!=null and !g.shared and candidate==g.gates[g.tide.mark]
func chart(center,scale0):
	if !mission or target==null:return
	var pos=(center+target*scale0).round()
	if !h.mapbox.has_point(pos):return
	h.marked(pos,10.,h.HONEY)
	h.pip(pos+Vector2.UP*10.,1.02,h.SHADE)
	h.pip(pos+Vector2.UP*10.,.68,h.PALE)
# Follow the live target briefly after the player asks to see it. A fresh
# order or objective cancels this pin even if its old position is visible.
func locate():
	if !g.mission or g.state!="play":return
	locate_run=g.mission.get_instance_id()
	locate_phase=g.mission.phase_index()
	locate_time=g.elapsed
	locate_order=g.clickmark if g.marking>0. else null

func draw_locator():
	if !locate_run:return
	var age=g.elapsed-locate_time
	if !mission or age<.0 or age>3.35 or locate_run!=mission.get_instance_id() or locate_phase!=mission.phase_index() or (g.marking>0. and g.clickmark!=locate_order):
		locate_run=0
		return
	if target==null or gate>=0 or tracked_raider>=0 or !g.visible_at(target) or g.armed!="" or g.drag!=null:return
	if g.lesson and g.lesson.showing and !g.lesson.folded and g.lesson.tag=="ripple":return
	var p=g.position2(target,.16-minf(.0,g.world.altitude(target)))
	if !Rect2(Vector2(h.RAIL_WIDTH+24,123),h.size-Vector2(h.RAIL_WIDTH+48,240)).has_point(p):return
	var anchor=p-Vector2(0,37.+2.5*sin(age*3.1))
	if g.lesson and g.lesson.showing and g.lesson.bounds.grow(18).has_point(anchor):return
	var fade=smoothstep(.03,.25,age)*(1.-smoothstep(2.68,3.35,age))
	var shade=Color(h.SHADE,.91*fade)
	var light=Color(h.HONEY,fade)
	var mark=PackedVector2Array([anchor+Vector2(-7,8),anchor+Vector2(0,15),anchor+Vector2(7,8)])
	h.brush.draw_polyline(mark,shade,5.,true)
	h.brush.draw_polyline(mark,light,2.,true)
	h.pip(anchor,2.4,shade)
	h.pip(anchor,1.9,light)
	h.pip(anchor,1.,Color(h.PALE,fade))

func breathing():
	return mission and g.lesson and g.lesson.breathing()
func banner_box():
	return h.goal_area(552.)
func practice_box():
	return Rect2(243,15,266,34)
func banner():
	if !mission or g.basin.active_view():return
	if practice():
		var note=practice_box()
		h.field_strip(note,false)
		h.label(h.bold,"Practice    /    No saves or unlocks",note.get_center().x,37,15,h.SHELL,1,note.size.x-22)
	if h.skinned:
		tracker()
		return
	var box=banner_box()
	var x=box.position.x
	var over=box.has_point(h.cursor)
	h.buttons.append(["objective_top",box])
	h.field_strip(box,over)
	var center=Vector2(x+22,34)
	h.marked(center,9.,h.HONEY)
	h.pip(center,1.14,h.PALE if over else h.HONEY)
	h.rect(x+42,23,1,22,Color(h.BRASS,.8))
	# Keep the guide's breathing space even if a player clears several
	# tasks early. Deliberately hovering either control can reveal the goal.
	var quiet=breathing() and !over and !h.button_at("objective").has_point(h.cursor)
	var heading=record().name if quiet else mission.headline()
	if mission.silent():heading="Wait."
	var status="Mission %02d"%(g.stage_index+1) if quiet else mission.progress()
	var span=clampf(ceilf(h.width(h.strong,status,15)),92.,174.)
	h.label(h.strong,heading,x+57,40,17,h.PALE,0,box.size.x-span-88.)
	h.label(h.strong,status,box.end.x-15,40,15,h.HONEY,2,span)
	if quiet:h.rect(x+13,50,box.size.x-26,1,Color(h.BRASS,.48))
	elif !mission.silent():h.meter(x+13,50,box.size.x-26,2,mission.ratio(),h.JADE)
# The tracker keeps its place, click and words. A finished step is struck out
# and slides away while a line of light runs along the frame.
var track_now=""
var track_old=""
var track_ms=-9999
func tracker():
	var C=h.Carve
	var box=banner_box()
	var x=box.position.x
	var over=box.has_point(h.cursor)
	h.buttons.append(["objective_top",box])
	C.sheet(h.brush,box,"slate",0,Color(1.2,1.18,1.14) if over else Color.WHITE)
	var quiet=breathing() and !over and !h.button_at("objective").has_point(h.cursor)
	var heading=record().name if quiet else mission.headline()
	if mission.silent():heading="Wait."
	var status="Mission %02d"%(g.stage_index+1) if quiet else mission.progress()
	var now=Time.get_ticks_msec()
	if track_now!=heading:
		track_old=track_now if track_now!="" and !over and !quiet else ""
		track_now=heading
		track_ms=now if track_old!="" else -9999
	var t=(now-track_ms)*.001
	h.carve.icon("find",Vector2(x+23,34),23)
	h.rect(x+42,22,1,22,Color(C.DEEP,.8))
	h.rect(x+43,22,1,22,Color(C.HONEY,.24))
	var span=clampf(ceilf(h.width(h.carved,status,15)),92.,174.)
	var enter=smoothstep(.24,.52,t)
	if t<.42:
		var fade0=1.-smoothstep(.18,.42,t)
		var w=minf(h.width(h.carved,track_old,17),box.size.x-span-88.)
		var up=8.*smoothstep(.14,.42,t)
		h.brush.draw_string(h.carved,Vector2(x+57,40-up),track_old,HORIZONTAL_ALIGNMENT_LEFT,box.size.x-span-88.,17,Color(C.QUIET,fade0))
		h.rect(x+56,34-up,(w+3)*smoothstep(.0,.16,t),2,Color(C.HONEY,fade0))
	h.label(h.carved,heading,x+57,40+roundf(7.*(1.-enter)),17,Color(C.BONE,enter),0,box.size.x-span-88.)
	h.label(h.carved,status,box.end.x-16,39,15,C.HONEY,2,span)
	if quiet:h.rect(x+12,48,box.size.x-24,1,Color(C.HONEY,.30))
	elif !mission.silent():h.marks.gauge(Rect2(x+12,48,box.size.x-24,3),h.carve.ease_to("track",mission.ratio(),8.),C.HONEY)
	if t<.62:
		var head=x+8+(box.size.x-16)*smoothstep(.0,.40,t)
		var a=1.-smoothstep(.36,.62,t)
		h.rect(x+8,15,head-x-8,2,Color(1.,.90,.62,.9*a))
		h.brush.draw_circle(Vector2(head,16),3.,Color(1.,.95,.78,a),true,-1.,true)
func hint():
	if !mission:return ""
	var protected_note=selected_hint()
	if protected_note!="":return protected_note
	var callout=mission.banner()
	if callout=="Enemy hearth shielded":callout=""
	# The story card folds itself away. When nothing has moved for a while, the
	# exact next thing to do is on this line. A whole sentence already says it.
	if mission.has_method("stalled") and mission.stalled() and !(g.lesson and g.lesson.visible and !g.lesson.folded):
		var way=mission.hint().replace(" / "," of ")
		if callout=="":return way
		if way!="" and !callout.ends_with("."):return callout+". "+way
	return callout

# Fit a short page of the story once. Campaign recordings and the page
# share exact wording. Balance lines without dropping the final words.
func typeset_ending(line,finale):
	if last_ending==line:return
	last_ending=line
	var area=130 if finale else 82
	epilogue_size=23 if finale else 20
	while true:
		epilogue_rows=h.wrap_words(h.font,line,epilogue_size,492.)
		if epilogue_rows.size()*(ceili(h.font.get_height(epilogue_size))+2)<=area or epilogue_size<=15:break
		epilogue_size-=1
	if epilogue_rows.size()<2:return
	for span in range(476,347,-16):
		var candidate=h.wrap_words(h.font,line,epilogue_size,span)
		if candidate.size()!=epilogue_rows.size():break
		if h.width(h.font,candidate[-1],epilogue_size)>h.width(h.font,epilogue_rows[-1],epilogue_size):
			epilogue_rows=candidate

func epilogue(x,top,finale):
	typeset_ending(record().ending,finale)
	if finale:
		# Two shore lights and the answering lantern in the middle.
		var age=maxf(.0,g.final_t-g.result_wait)
		for side in [-1,1]:
			var p=Vector2(x+side*64,top+204.+sin(age*.83+side)*2.)
			lantern(p,.83)
			h.brush.draw_line(p+Vector2(side*26,0),p+Vector2(side*94,0),Color(h.BRASS,.76),1.,true)
			h.pip(p+Vector2(side*97,0),.9,h.HONEY)
		lantern(Vector2(x,top+190.+sin(age*.7)*3.),1.26,.78+smoothstep(.0,1.3,age)*.22)
	else:h.stone.glass.rule(x,top+162,328.,Color(h.BRASS,.58))
	var pitch=ceili(h.font.get_height(epilogue_size))+2
	var base=top+(301. if finale else 213.)-(epilogue_rows.size()-1)*pitch*.5
	base+=(h.font.get_ascent(epilogue_size)-h.font.get_descent(epilogue_size))*.5
	for row in epilogue_rows:
		h.label(h.font,row,x,base,epilogue_size,h.PALE,1,492)
		base+=pitch

func result_line():
	if practice():return "Test run. Saving and unlocks are off."
	if g.state!="won":return "Your hearth fell." if g.hp<=0. else "The objective slipped away."
	if g.atlas_log and g.atlas_log.warning!="":return "Progress is in memory only."
	if g.stage_index+1==g.atlas.count():return "All ten missions complete."
	if next_open():return "Next    /    "+g.atlas.entry(g.stage_index+1).name
	return "Mission complete."

func restriction(id):
	if g.worship and g.worship.gifted(id):return ""
	return mission.why(id) if mission else ""

func help_rows(section,regular):
	if section==0:return help()
	var lines=regular.duplicate()
	match section:
		1:
			lines=[
				["Home","Click Home to see your hearth. Keep it safe."],
				["Builders","Click the timber count to select builders.","Right-click a tree or a project to assign work."],
				["Work crews","Click Work crews in Train to resume work."],
				["Lodge","From mission 2, choose Lodge in Build.","Each finished lodge adds four beds."],
				["Expand","From mission 4, expand a finished lodge","for four more beds."],
				["Repairs","Right-click a damaged home with builders.","Repairs use timber."],
				["Cancel","Click a project to see what you can recover.","Choose Cancel to stop the work."]]
		2:
			lines[5]=["Train","Click Guardian for a close fighter.","Choose Builder to add a worker."]
		3:
			lines[0]=["Skiff","From mission 5, choose Skiff in Build.","A skiff carries five people."]
			lines[1]=["Balloon","From mission 6, a hall launches a two-seat","balloon. Its archers shoot twice as far, half again as hard."]
			lines[6]=["Guard home","Keep defenders near the hearth while","your party is away."]
			if g.stage_index in [4,7]:
				lines[0]=["Home cove","Choose Skiff in Build and click the cove.","A skiff carries five people."]
				lines[2]=["Board","Drag over the party and right-click the sail.","Right-click the far shore to land."]
				lines[6]=["Ferry","The skiff returns for anyone still waiting.","Your count includes each arrival only once."]
		4:lines[7]=["Cancel","Select an unfinished project. Cancel returns","up to 80% of its unused cost."]
		5:
			lines[1]=["Light","The number is the cost in light. Hover a lock","to see when a spell becomes available."]
			lines[4]=["Tsunami","From mission 8, choose Tsunami in Rites.","It hits both sides. Retreat uphill."]
		6:
			lines[2]=["Basin   /   G","Click Basin under the map to visit the statue.","Click again or press Space to go home."]
			lines[5]=["Saves","Ctrl + S saves a campaign checkpoint.","Ctrl + L resumes it. Autosave shares this slot."]
			lines[6]=["Alt + P","Test mode disables saving and progress for","this attempt, even if you leave test mode."]
		7:
			lines[1]=["Hall","In mission 3, build a hall to train archers.","Priests and balloons open later."]
	return lines

# The indicator points at the same exposed raider as the map and Y.
# Keep the token apart from status marks, the health bar and the main rail.
func raider_mark(u,pos):
	var lift=28. if u.hero or u.role=="echo" else (20. if u.ward or u.rally>.0 or u.clean>.0 or u.stun>.0 else 11.)
	var middle=pos.round()-Vector2(0,lift+sin(g.elapsed*3.1)*1.3)
	if middle.x<h.RAIL_WIDTH+10 or middle.x>h.size.x-10. or middle.y<8. or middle.y>h.size.y-8.:return
	var line=PackedVector2Array([middle+Vector2(-6,-3),middle+Vector2(0,2),middle+Vector2(6,-3)])
	h.brush.draw_polyline(line,h.SHADE,5.,true)
	h.brush.draw_polyline(line,h.HONEY,3.,true)
	h.brush.draw_polyline(line,h.PALE,1.,true)

func protected_hearth(site):
	return mission and site.kind=="hearth" and site.team and mission.shields_rival()

func shield(p):
	# A crest to the left of the health bar. It leaves the health and
	# selected name readable at the same time and fades with the roof.
	if p.x<h.RAIL_WIDTH+12. or p.y<12. or p.y>h.size.y-12.:return
	var rim=PackedVector2Array([p+Vector2(-7,-6),p+Vector2(0,-8),p+Vector2(7,-6),p+Vector2(6,2),p+Vector2(3,6),p+Vector2(0,8),p+Vector2(-3,6),p+Vector2(-6,2),p+Vector2(-7,-6)])
	h.brush.draw_polyline(rim,h.SHADE,4.,true)
	h.brush.draw_colored_polygon(rim.slice(0,8),h.INK)
	h.brush.draw_polyline(rim,h.SHELL,1.65,true)
	h.pip(p-Vector2(0,1),.87,h.HONEY)

func selected_hint():
	if !mission or !g.village.selected or !g.chosen.is_empty():return ""
	var site=g.village.registry.get(g.village.selected)
	if !site or !protected_hearth(site):return ""
	if g.stage_index+1<g.atlas.count():return "The enemy hearth is protected. Click the objective above to find your target."
	return mission.hint()
