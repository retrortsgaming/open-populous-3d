extends Control

# Presentation only. Skip, replay, hover and the pace of the narration
# never issue a world order or affect the fixed simulation clock.
const VOYAGE=preload("res://voyage_lines.gd")
var COPY={
	"twin":["The Twin Gates","One fire won't guide our boats through the narrows. Raise a road to West with Upwell.","ripple"],
	"west":["The western fire","The water has parted. Lead our people into the western circle.","west"],
	"east":["The eastern road","Our first beacon shines. Raise the eastern road with Upwell.","ripple"],
	"readyroad":["The second gate","The road is open. Take the second gate.","east"],
	"guard":["Safe passage","Both lights are shining. Keep them safe until the boats are through.","both"],
	"tide":["The Long Tide","The turning tide is our signal. Lead our people to the gate with the gold mark.","marked"],
	"point":["Keep watch","Good. Guard the circle until the tide turns.","marked"],
	"wood":["The offering","The offering needs more timber. Send our builders to gather wood.","builders"],
	"mark":["Follow the tide","The tide has turned. Follow the gold mark to the next gate.","marked"]
}
# Keep what the narrator says separate from the optional mouse controls.
var POINTER={
	"twin":"Magic, Powers, Upwell. Click the gold ripple.",
	"west":"Drag over your fighters. Right-click West on the map.",
	"east":"Cast Upwell on the eastern gold ripple.",
	"readyroad":"Send your fighters into the last unlit circle.",
	"guard":"Keep both gates blue. Drive enemies out of the rings.",
	"tide":"Drag over your fighters. Right-click the gold mark.",
	"point":"Leave two in the ring as the tide turns.",
	"wood":"Click the timber count. Right-click a tree.",
	"mark":"Right-click the newly marked gate."
}
const TWINS=["twin","west","east","readyroad","guard"]
const LONG=["tide","point","wood","mark"]
# Each route is a vocabulary, not a playlist. The objective owns the order.
const ROUTES=VOYAGE.ROUTES
const IVORY=Color("fff1cf")
const SUN=Color("ffd475")
const INK=Color("12232a")
const PAPER=Color("ffdc91")
var g
var h
var active=false
var pages=[]
var page=0
var bounds=Rect2()
var actions={}
var id=""
var waiting=false
var spoke=false
var age=.0
var ended=.0
var read_delay=1.
var used={}
var down=""
var fade=.0
var rows=[]
var body_size=18
var cue_rows=[]
var cue_size=16
var strip=Rect2()
var show_target=false
var tag=""
var prompt=""
var live_point=null
var last_width=0.
var showing=false
var ringing=false
var styles={}

func _init(game):
	g=game
	h=game.hud
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for route in ROUTES:
		for key in route:
			COPY[key]=VOYAGE.COPY[key]
			POINTER[key]=VOYAGE.POINTER[key]
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	visible=false

func hide_card():
	showing=false
	visible=false
	bounds=Rect2()
	actions.clear()
	down=""

func retire_card():
	# A held Replay belongs to this task even if the click ends over land.
	if down!="":swallow_release=true
	if id!="" and g.mixbus.lesson_id==id:g.mixbus.end_tutor()
	id=""
	page=-1
	waiting=false
	spoke=false
	ringing=false
	voice_wait=.0
	live_point=null
	fade=.0
	hide_card()

func stop():
	retire_card()
	pending_id=""
	observed=false
	accepted=false
	active=false
	playable=false

var heard={}
var folded=false
var pending_id=""
var accepted=false
var swallow_release=false
var road_rev=-1
var roads=[false,false]
var restart_tide=0
var quiet=.0

# All maps share a single live cue. The world may run at another speed.
# Never count loading, pause, overlays or the first frame back as play.
const OPENING=11.
const HANDOFF=6.
const BREATH=2.25
var until_card=.0
var playable=false
var voice_wait=.0
var observed=false

func restart():
	stop()
	if g.state!="play":return
	pages=ROUTES[g.stage_index] if g.stage_index>=0 else (LONG if g.expedition else TWINS)
	used.clear()
	heard.clear()
	road_rev=-1
	roads=[false,false]
	# The automatic introduction covers two tides. A later manual
	# restart in the Field Guide explains just the current tide.
	restart_tide=0
	if !g.mission and g.expedition and g.tide and g.tide.turns>=2:
		restart_tide=g.tide.turns
	active=true
	until_card=OPENING

# A checkpoint holds only player preference and cues already delivered.
# Never persist text, audio offsets, deadlines or a queue of future orders.
func snapshot():
	return {"enabled":active,"heard":heard.keys() if active else []}

func restore(data):
	stop()
	if !(data is Dictionary) or !(data.get("enabled") is bool) or !data.enabled:return
	var previous=data.get("heard",[])
	if !(previous is Array):return
	restart()
	if !active:return
	for cue in previous:
		if cue is String and cue in pages:heard[cue]=true

func breathing():
	# A long-running order can still need help from the player. Restore
	# passive progress after the break without asking for the order again.
	return active and id=="" and (!accepted or until_card>.00001)

func turn(cue,replay=false):
	if replay and g.mixbus.lesson_id==id:g.mixbus.end_tutor()
	id=cue
	page=pages.find(id)
	# If a point changes hands, the visible hint follows it. Dialogue plays
	# once unless the player deliberately asks to hear this line again.
	waiting=replay or !heard.has(id)
	folded=!waiting
	spoke=false
	age=.0
	ended=.0
	quiet=.0
	down=""
	voice_wait=.0
	read_delay=clampf(float(COPY[id][1].length())*.067,6.,11.)
	last_width=.0

# Mouse guidance follows the current destination or a changed job. The
# spoken story is never assembled from control hints or progress meters.
func read_order(task):
	var tip=task.get("tip",POINTER[id])
	var next_tag=task.get("tag",COPY[id][2])
	if prompt!=tip or next_tag!=tag:last_width=.0
	prompt=tip
	tag=next_tag
	live_point=task.get("p")

func skirmish_id():
	if g.expedition:
		if g.tide.turns>=maxi(2,restart_tide+1):return ""
		if g.tide.force[0]<g.tide.WEIGHT:return "mark" if g.tide.turns>restart_tide else "tide"
		if g.village.wood[0]<g.tide.PRICE:return "wood"
		return "point"
	var west=g.gates[0].own==1
	var east=g.gates[1].own==1
	if west and east:return "guard"
	if road_rev!=g.world.revision and g.world.edits.is_empty():
		road_rev=g.world.revision
		for i in 2:roads[i]=g.world.reachable(g.BASE,g.gates[i].p)
	if !west:return "west" if roads[0] else "twin"
	return "readyroad" if roads[1] else "east"

func live_task():
	if g.mission:
		var task=g.mission.instruction()
		if task is Dictionary and task.get("silent",false):return {}
		return task if task is Dictionary else {}
	var goal=skirmish_id()
	var busy=goal in ["twin","east"] and raising(g.BRIDGES[0 if goal=="twin" else 1])
	return {"id":goal,"quiet":busy}

func desired_id():
	return live_task().get("id","")

func did(order):
	if active:used[order]=true

func skip():
	stop()

func available():
	# The loading artwork can still be fading out after booting clears.
	if g.port and g.port.visible:return false
	if g.basin and g.basin.active_view():return false
	return active and g.state=="play" and !g.photo and !g.booting and !g.constructing and !h.book.showing() and h.visible

func is_open():
	return id!="" and available()

func pass_action(which):
	# Revalidate against the simulation here too. A release can arrive
	# between the objective changing and the next rendered frame.
	if !available():return
	if which!="skip":
		observe(live_task())
		if id=="":return
	g.mixbus.fx("click",.28)
	match which:
		"fold":
			folded=!folded
			quiet=.0
			place()
			queue_redraw()
		"voice":turn(id,true)
		"skip":stop()
		"locate":locate()

func hit(p):
	for key in actions:
		if actions[key].has_point(p):return key
	return ""

func event(e):
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and swallow_release:
		swallow_release=false
		if !e.pressed:return true
	if !is_open():return false
	if e is InputEventKey and e.pressed and !e.echo and !e.alt_pressed and !e.ctrl_pressed and !e.shift_pressed:
		if e.keycode in [KEY_ENTER,KEY_KP_ENTER]:
			pass_action("fold")
			return true
		if e.keycode==KEY_ESCAPE and g.armed=="" and !g.rotating and g.drag==null and g.casting.id=="" and !g.scout.selected and (!g.rally or !g.rally.selected()):
			pass_action("skip")
			return true
	if !(e is InputEventMouseButton):return false
	# Release back to a game drag even if it ended over this panel.
	if !e.pressed and e.button_index==MOUSE_BUTTON_LEFT and down!="":
		var key=down
		down=""
		if hit(e.position)==key and key!="blank":pass_action(key)
		return true
	if !e.pressed or !bounds.has_point(e.position):return false
	if e.button_index==MOUSE_BUTTON_LEFT:
		down=hit(e.position)
		if down=="":down="blank"
	return true

# The objective is the sole source of truth. Dropping a stale card
# cancels a held Replay, a delayed start, and an in-flight voice alike.
func observe(task):
	var goal=task.get("id","")
	if goal!="" and goal not in pages:
		# Fall back to the ordinary objective banner if no story cue exists.
		stop()
		return
	var busy=bool(task.get("quiet",false))
	if goal!="" and task.get("tag",COPY[goal][2])=="ripple" and raising(task.get("p")):busy=true
	if !observed or goal!=pending_id or busy!=accepted:
		if observed:until_card=maxf(until_card,HANDOFF)
		retire_card()
		observed=true
		pending_id=goal
		accepted=busy
	elif id!="":read_order(task)

func next_card(delta,held):
	until_card=maxf(.0,until_card-delta)
	var was_speaking=ringing
	ringing=g.mixbus.is_teaching()
	if was_speaking and !ringing:until_card=maxf(until_card,BREATH)
	# No polling interval. Losing even a single frame here can start a
	# completed task or leave its Replay button active during a handoff.
	var task=live_task()
	observe(task)
	if pending_id=="":
		if !g.mission:stop()
		return false
	if accepted:return false
	if id!="":
		age+=delta
		if !waiting:return true
	elif until_card>.00001 or held or ringing or (g.mission and g.mission.tale.speaking()):
		return false
	var current=pending_id
	var requested=waiting or !heard.has(current)
	var voiced=requested and g.mixbus.tutor(current)
	if requested and !voiced and !g.mixbus.muted and g.mixbus.talk>.001 and g.mixbus.vol>.001:
		# Retry only while the same objective still needs an action. Show
		# text alone if a busy channel cannot release within four seconds.
		voice_wait+=delta
		if voice_wait<4.:return id!=""
	if id=="":
		turn(current)
		read_order(task)
		fade=.5
	spoke=voiced
	ringing=voiced
	waiting=false
	heard[current]=true
	return true

func step(dt):
	if !active:return
	if g.state in ["menu","won","lost"]:
		stop()
		return
	if !available():
		playable=false
		hide_card()
		return
	var delta=maxf(.0,dt) if playable else .0
	playable=true
	var held=down!="" or g.drag!=null
	if !next_card(delta,held):return
	showing=true
	visible=true
	fade=minf(1.,fade+delta*5.2)
	if waiting or ringing:ended=.0
	else:ended+=delta
	if !held and !bounds.has_point(g.cursor) and !folded and !ringing and !waiting:
		quiet+=delta
		if quiet>3.1 and ended>2.2 and age>read_delay:folded=true
	else:quiet=.0
	place()
	modulate.a=smoothstep(.0,1.,fade)
	queue_redraw()

# This moves only the camera. It never advances the crossing shortcut.
func target():
	if g.mission:return live_point if live_point!=null else g.mission.target()
	if tag=="ripple":return g.BRIDGES[0 if id=="twin" else 1]
	if tag in ["west","east"]:return g.gates[0 if tag=="west" else 1].p
	if tag=="builders":return g.BASE
	if tag=="marked" and g.tide:return g.gates[g.tide.mark].p
	return null

func locate():
	var p=target()
	if p==null:return
	g.tracking=false
	g.focus=p
	g.zoom=14. if tag=="ripple" else (16. if tag=="boat" else 22.)
	g.bearing=(-.55 if id=="twin" else -PI*.5) if tag=="ripple" else .0
	if g.mission:h.campaign.locate()

func can_locate():
	return target()!=null

func measure(which,width0,button,tip=""):
	body_size=18
	var inner=width0-(76. if h.skinned else 40.)
	rows=h.wrap_words(h.pen,COPY[which][1],body_size,inner)
	while rows.size()>4 and body_size>16:
		body_size-=1
		rows=h.wrap_words(h.pen,COPY[which][1],body_size,inner)
	cue_size=16
	var span=width0-65.-(62. if button else 0.)
	var mouse=tip if tip!="" else POINTER[which]
	cue_rows=h.wrap_words(h.font,mouse,cue_size,span)
	while cue_rows.size()>1 and cue_size>14:
		cue_size-=1
		cue_rows=h.wrap_words(h.font,mouse,cue_size,span)

func place():
	# The campaign banner already names the active objective. Leave only
	# one small control below it once the player has read the story.
	if folded and g.mission:
		var header=h.campaign.banner_box()
		var left=roundf(header.get_center().x-74.)
		bounds=Rect2(left,header.end.y+(5. if h.skinned else 8.),148.,36.)
		if h.last_note.has_area() and h.last_note.intersects(bounds):
			bounds.position.x=minf(size.x-bounds.size.x-18.,h.last_note.end.x+12.)
		actions.clear()
		actions.fold=bounds
		strip=Rect2()
		return
	var width0=floorf(minf(648.,size.x-h.RAIL_WIDTH-42.))
	if width0<390.:return
	if last_width!=width0 or show_target!=can_locate():
		last_width=width0
		show_target=can_locate()
		measure(id,width0,show_target,prompt)
	var band=16.+20.*cue_rows.size()
	var height0=99.+rows.size()*23.+band
	var x=floorf((size.x+h.RAIL_WIDTH-width0)*.5)
	var y=68.
	if g.testing:x=maxf(x,615.)
	x=minf(size.x-width0-18.,x)
	if h.last_note.has_area() and h.last_note.intersects(Rect2(x,y,width0,height0)):
		x=minf(size.x-width0-18.,h.last_note.end.x+12.)
	bounds=Rect2(x,y,width0,height0)
	actions.clear()
	var bottom=bounds.end.y-43.
	strip=Rect2(x+13,bottom-9.-band,width0-26.,band)
	if show_target:actions.locate=strip
	if folded:
		bounds=Rect2(x+(width0-minf(418.,width0))*.5,y,minf(418.,width0),41.)
		actions.clear()
		actions.fold=bounds.grow(-3.)
		return
	actions.fold=Rect2(bounds.end.x-107,bottom,92,33)
	actions.skip=Rect2(bounds.end.x-222,bottom,107,33)
	actions.voice=Rect2(x+15,bottom,100 if width0>=420 else 91,33)

func text_at(font,t,pt,px,ink):
	draw_string(font,pt.round(),str(t),HORIZONTAL_ALIGNMENT_LEFT,-1,px,ink)

func mid(font,t,r,px,ink):
	var x=r.get_center().x-h.width(font,t,px)*.5
	var y=r.get_center().y+(font.get_ascent(px)-font.get_descent(px))*.5
	text_at(font,t,Vector2(x,y),px,ink)

func frame_box(r,c,border,w=1,radius=5):
	var key=Vector4i(c.to_rgba32(),border.to_rgba32(),w,radius)
	if !styles.has(key):
		var style=StyleBoxFlat.new()
		style.set_corner_radius_all(radius)
		style.set_border_width_all(w)
		style.bg_color=c
		style.border_color=border
		style.anti_aliasing=true
		styles[key]=style
	draw_style_box(styles[key],r)

func paint_button(key,t):
	var r=actions[key]
	var over=r.has_point(g.cursor)
	var press=over and down==key
	var strong=key=="fold"
	if press:r.position.y+=1.
	if strong:frame_box(r,Color("d89b50") if press else (Color("ffebad") if over else SUN),Color("ffecb4"))
	elif over:frame_box(r,Color("354348") if !press else INK,Color("9d885b"))
	var col=INK if strong else (IVORY if over else Color("ebd8b8"))
	if key=="voice":
		var at=r.position+Vector2(12.,17.)
		for i in 4:
			var rise=2.+(3.4+sin(i*1.41+age*7.)*2.9 if ringing else 1.8)*(.45 if i==0 or i==3 else 1.)
			draw_line(at+Vector2(4*i,-rise),at+Vector2(4*i,rise),SUN,2.,true)
		r.position.x+=21
		r.size.x-=21
	mid(h.strong if strong else h.font,t,r,16,col)

func halo(p,r):
	if !Rect2(Vector2(3,3),size-Vector2(6,6)).has_point(p) or bounds.grow(r+8.).has_point(p):return
	var phase=fmod(age,1.66)/1.66
	var radius=r+phase*7.
	draw_arc(p,radius,0.,TAU,48,Color(INK,.84*(1.-phase)),5.,true)
	draw_arc(p,radius,0.,TAU,48,Color(SUN,1.-phase),2.6,true)
	draw_arc(p,r,0.,TAU,48,Color(INK,.8),3.2,true)
	draw_arc(p,r,0.,TAU,48,IVORY,1.4,true)

func pin(p):
	var pos=h.mapbox.get_center()+p*h.mapbox.size/g.world.view
	if h.mapbox.has_point(pos):halo(pos,10.)

# An accepted cast is already acting on this crossing. The visual
# rise of the seabed can continue for several ticks after the cast has ended.
func raising(p):
	if !(p is Vector2):return false
	if g.casting.id=="upwell" and g.casting.target.distance_to(p)<2.:return true
	var spell=g.incantation.pending
	if spell.get("id","")=="upwell" and spell.p.distance_to(p)<2.:return true
	for change in g.world.edits:
		if (Vector2(change[2])*.5).distance_to(p)<2.:return true
	return false

func crossing_busy():
	return tag=="ripple" and raising(target())

func focus_now():
	if tag=="both" and !g.mission:
		for i in 2:pin(g.gates[i].p)
		return
	var p0=target()
	if p0!=null and (g.mission or tag in ["west","east","marked","ripple"]):
		pin(p0)
		if tag=="ripple" and g.visible_at(p0):
			var u=g.position2(p0,.08)
			if u.x>h.RAIL_WIDTH+34 and u.y>60 and u.y<size.y-100:halo(u,22.)
	if tag=="ripple" and (g.armed=="upwell" or crossing_busy()):return
	if g.armed==tag:return
	var key="upwell" if tag=="ripple" else tag
	var r=h.button_at(key)
	if !r.has_area() and g.A.ACTIONS.has(key):
		var place0=g.A.slot(key,g.expedition)
		if place0.x>=0:r=h.tab_cell(place0.x)
	if !r.has_area():return
	var glow=sin(age*4.)*.14+.62
	if h.diamond_cell(key,r):
		var outline=h.command_outline(key,r)
		draw_polyline(outline,Color(INK,.96),4.,true)
		draw_polyline(outline,Color(SUN,glow),2.,true)
	else:
		draw_rect(r.grow(2.),Color(INK,.96),false,4.,true)
		draw_rect(r.grow(2.),Color(SUN,glow),false,2.,true)
	if r.end.x<h.RAIL_WIDTH+17:
		var p=r.get_center()
		p.x=r.end.x+13.-cos(age*4.)*2.
		draw_colored_polygon(PackedVector2Array([p+Vector2(-5,0),p+Vector2(6,-6),p+Vector2(6,6)]),SUN)

func paint_cue():
	var hot=show_target and strip.has_point(g.cursor)
	var lit=hot and down=="locate"
	frame_box(strip,Color("54402a") if lit else (Color("473b2b") if hot else Color("302e26")),Color("f1c673") if hot else Color("83633b"),1,5)
	var cx=strip.position.x+17.
	var cy=strip.get_center().y
	frame_box(Rect2(cx-6,cy-9,13,19),Color.TRANSPARENT,SUN,1,6)
	draw_line(Vector2(cx+.5,cy-8),Vector2(cx+.5,cy-2),SUN,1.)
	draw_line(Vector2(cx-5,cy-2),Vector2(cx+6,cy-2),SUN,1.)
	var first=strip.position.y+8.+(20.+h.font.get_ascent(cue_size)-h.font.get_descent(cue_size))*.5
	if crossing_busy():
		text_at(h.font,"The road is rising.",Vector2(cx+13.,first+(cue_rows.size()-1)*10.),cue_size,PAPER)
	else:
		for i in cue_rows.size():text_at(h.font,cue_rows[i],Vector2(cx+13.,first+i*20.),cue_size,PAPER)
	if show_target:
		var edge=strip.end.x-60.
		draw_line(Vector2(edge,cy-10),Vector2(edge,cy+10),Color("987743"),1.)
		mid(h.strong,"Show",Rect2(edge,cy-16,60,32),15,IVORY if hot else SUN)

# Build 45 card: a page of parchment with the lantern that carries the voice.
# Same box, same buttons, same rules. Lines arrive one after another.
const C=preload("res://carve.gd")
func page_card():
	var o=bounds.position
	if folded and g.mission:
		var hot=actions.fold.has_point(g.cursor)
		C.sheet(self,bounds,"parchment",0,Color(1.06,1.05,1.02) if hot else Color(.94,.92,.88),.8)
		mid(h.carved,"Show story",Rect2(o,Vector2(114,36)),15,C.INK)
		draw_rect(Rect2(o+Vector2(112,10),Vector2(1,16)),Color(C.SOFT_INK,.5))
		draw_rect(Rect2(o+Vector2(123,17),Vector2(12,2)),C.SOFT_INK)
		draw_rect(Rect2(o+Vector2(128,12),Vector2(2,12)),C.SOFT_INK)
		return
	var title=COPY[id][0]
	if folded:
		var hover=actions.fold.has_point(g.cursor)
		C.sheet(self,bounds,"parchment",0,Color(1.06,1.05,1.02) if hover else Color.WHITE)
		var px=18
		while px>15 and h.width(h.carved,title,px)>bounds.size.x-122:px-=1
		text_at(h.carved,title,o+Vector2(19,27),px,C.INK)
		mid(h.carved,"Guide  +" if !hover else "Open  +",Rect2(bounds.end.x-98,o.y,96,41),15,C.SOFT_INK)
		return
	C.sheet(self,bounds,"parchment",2)
	# The lantern breathes with the voice, never with the simulation.
	var lamp=o+Vector2(4.,47.)
	var glow=.34+(.26+.12*sin(age*5.3)*sin(age*2.1) if ringing else .06*sin(age*1.4))
	for k in 3:draw_circle(lamp,56.-9.*k,Color(1.,.70,.30,.055*glow*2.2),true,-1.,true)
	piece("medal",lamp,.92)
	draw_circle(lamp-Vector2(0,2),25.,Color(1.,.66,.24,.30*glow),true,-1.,true)
	draw_circle(lamp-Vector2(0,2),16.,Color(1.,.82,.46,.42*glow),true,-1.,true)
	piece("i_lantern",lamp-Vector2(0,1),1.34)
	var inset=o+Vector2(56.,0.)
	var title_px=21
	while title_px>16 and h.width(h.carved,title,title_px)>bounds.size.x-196:title_px-=1
	text_at(h.carved,title,inset+Vector2(0,32),title_px,C.INK)
	var parts="Mission %d"%(g.stage_index+1) if g.mission else ("Long Tide" if g.expedition else "Twin Gates")
	text_at(h.carved,parts,Vector2(bounds.end.x-22-h.width(h.carved,parts,14),o.y+30),14,Color("7d5630"))
	draw_rect(Rect2(inset+Vector2(0,38),Vector2(bounds.size.x-78,1)),Color(C.SOFT_INK,.34))
	for i in rows.size():
		var a=smoothstep(.0,.38,age-.10-i*.42)
		text_at(h.pen,rows[i],inset+Vector2(0,59+i*23),body_size,Color(C.INK,a))
	cue_card()
	for key in actions:
		if key=="locate":continue
		if key=="fold":gold_button(key,"Hide")
		else:word_button(key,{"voice":"Replay","skip":"Skip guide"}[key])
# The one thing most players do with a read page: put it away.
func gold_button(key,t):
	var r=actions[key]
	var over=r.has_point(g.cursor)
	var press=over and down==key
	if press:r.position.y+=1.4
	C.slices(self,"btn_gold",r.grow_individual(3.,1.,3.,1.),Color(.86,.84,.80) if press else (Color(1.10,1.08,1.02) if over else Color.WHITE))
	mid(h.carved,t,r,16,C.INK)
func piece(name0,at,k):
	var a=C.AT[name0]
	draw_texture_rect_region(C.SHEET,Rect2(at-a[1]*k*.5,a[1]*k),a[0])
# What to do with the mouse. The only part of the page that looks pressable.
func cue_card():
	var hot=show_target and strip.has_point(g.cursor)
	var lit=hot and down=="locate"
	C.fill(self,"m_wood",strip.grow(-1.),Color(.80,.74,.70) if lit else (Color(1.35,1.28,1.16) if hot else Color.WHITE))
	C.slices(self,"rim",strip)
	var cx=strip.position.x+20.
	var cy=strip.get_center().y
	frame_box(Rect2(cx-6,cy-9,13,19),Color.TRANSPARENT,C.HONEY,1,6)
	draw_line(Vector2(cx+.5,cy-8),Vector2(cx+.5,cy-2),C.HONEY,1.)
	draw_line(Vector2(cx-5,cy-2),Vector2(cx+6,cy-2),C.HONEY,1.)
	var first=strip.position.y+8.+(20.+h.font.get_ascent(cue_size)-h.font.get_descent(cue_size))*.5
	var lines=["The road is rising."] if crossing_busy() else cue_rows
	if crossing_busy():first+=(cue_rows.size()-1)*10.
	for i in lines.size():
		text_at(h.font,lines[i],Vector2(cx+15.,first+i*20.+1.),cue_size,Color(C.DEEP,.8))
		text_at(h.font,lines[i],Vector2(cx+15.,first+i*20.),cue_size,C.BONE)
	if show_target:
		var edge=strip.end.x-64.
		draw_line(Vector2(edge,cy-10),Vector2(edge,cy+10),Color(C.HONEY,.4),1.)
		mid(h.carved,"Show",Rect2(edge,cy-16,60,32),15,Color.WHITE if hot else C.HONEY)
func word_button(key,t):
	var r=actions[key]
	var over=r.has_point(g.cursor)
	var press=over and down==key
	if press:r.position.y+=1.
	if over:frame_box(r.grow(-1.),Color(C.SOFT_INK,.22 if press else .12),Color(C.SOFT_INK,.5),1,4)
	var col=C.INK if over else C.SOFT_INK
	if key=="voice":
		var at=r.position+Vector2(12.,17.)
		for i in 4:
			var rise=2.+(3.4+sin(i*1.41+age*7.)*2.9 if ringing else 1.8)*(.45 if i==0 or i==3 else 1.)
			draw_line(at+Vector2(4*i,-rise),at+Vector2(4*i,rise),Color("9a5a22"),2.,true)
		r.position.x+=21
		r.size.x-=21
	mid(h.carved,t,r,15,col)

func _draw():
	if !showing or !active or !bounds.has_area():return
	if h.skinned:
		if !folded:focus_now()
		page_card()
		return
	if !folded:focus_now()
	var o=bounds.position
	if folded and g.mission:
		var hot=actions.fold.has_point(g.cursor)
		var gold=IVORY if hot else SUN
		var face=Color("31444c") if hot and down!="fold" else Color("0d1928ef")
		frame_box(bounds,face,gold if hot else Color("947647"),1,3)
		mid(h.strong,"Show story",Rect2(o,Vector2(111,36)),16,gold)
		draw_rect(Rect2(o+Vector2(111,9),Vector2(1,18)),Color("947647"))
		draw_rect(Rect2(o+Vector2(124,17),Vector2(12,2)),gold)
		draw_rect(Rect2(o+Vector2(129,12),Vector2(2,12)),gold)
		return
	frame_box(Rect2(o+Vector2(0,4),bounds.size),Color("0811187a"),Color.TRANSPARENT,0,9)
	frame_box(bounds,Color("10232aef"),Color("c79656"),1,8)
	var inset=o+Vector2(19.,0.)
	var title=COPY[id][0]
	if folded:
		var hover=actions.fold.has_point(g.cursor)
		var folded_px=19
		while folded_px>16 and h.width(h.face,title,folded_px)>bounds.size.x-122:folded_px-=1
		text_at(h.face,title,inset+Vector2(0,27),folded_px,IVORY if hover else SUN)
		mid(h.strong,"Guide  +" if !hover else "Open  +",Rect2(bounds.end.x-98,o.y,96,41),15,SUN)
		return
	var title_px=23
	while title_px>17 and h.width(h.face,title,title_px)>bounds.size.x-150:title_px-=1
	text_at(h.face,title,inset+Vector2(0,29),title_px,SUN)
	var parts="Mission %d"%(g.stage_index+1) if g.mission else ("Long Tide" if g.expedition else "Twin Gates")
	text_at(h.strong,parts,Vector2(bounds.end.x-20-h.width(h.strong,parts,15),o.y+27),15,Color("eac994"))
	for i in rows.size():text_at(h.font,rows[i],inset+Vector2(0,55+i*23),body_size,IVORY)
	paint_cue()
	for key in actions:
		if key=="locate":continue
		var t={"voice":"Replay","skip":"Skip guide","fold":"Hide"}[key]
		paint_button(key,t)
