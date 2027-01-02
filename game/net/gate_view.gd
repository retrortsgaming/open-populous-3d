extends RefCounted

# How the player of a shared match sees what gates give (net/gate_edge.gd): a card
# under the name of a gate while the pointer is on it, and the numbers in the left
# panel. Both panels, plain and carved, draw through here with their own letters.
const Edge=preload("res://net/gate_edge.gd")

static func together(g)->bool:return g.tribes.list.any(func(t):return g.tribes.friend(t.row))

# --- over the island ---------------------------------------------------------------

static func hovered(h,gate,pos:Vector2)->bool:
	var g=h.game
	if h.cursor.x<=h.RAIL_WIDTH or g.photo or g.armed!="" or g.drag!=null or g.rotating or h.hint!="" or h.mapbox.has_point(h.cursor) or h.orders.context.has_point(h.cursor):return false
	return absf(h.cursor.x-pos.x)<56. and h.cursor.y>pos.y-26. and h.cursor.y<pos.y+10. or g.position2(gate.p,1.45).distance_to(h.cursor)<clampf(1100./g.distance,18.,60.) or g.pointed!=null and gate.p.distance_squared_to(g.pointed)<7.3

static func state(g,gate)->String:
	if !g.tribes.alive(g.me):return "Held by "+g.tribes.NAMES[gate.row] if gate.row>=0 else "Nobody holds it"
	if gate.row==g.me or g.tribes.friend(gate.row):return "%s. You have %s"%["Yours" if gate.row==g.me else "Your ally "+g.tribes.NAMES[gate.row]+" holds it",Edge.now(g.tribes.list[g.me].edge)]
	if gate.row<0:return "Nobody holds it. Stand inside the ring"
	return "%s holds it. Drive them off and stand inside the ring"%g.tribes.NAMES[gate.row]

# It comes when the pointer stays for a moment, not when it only passes.
const IN=120
static var over=""
static var since=0
static func look(h,told):
	var name0:String=told[0].name if told!=null else ""
	if name0!=over:
		over=name0
		since=Time.get_ticks_msec()
	if told==null:return
	var shown=clampf((Time.get_ticks_msec()-since-IN)/110.,.0,1.)
	if shown>.0:card(h,told[0],told[1],shown)

# at: the middle of the name plate. The card stands over it, so the gate stays in sight, or below where the screen ends.
static func card(h,gate,at:Vector2,shown=1.):
	var g=h.game
	var rows=[["Each gate gives your side",h.bold,15,h.HONEY],["+%d people"%Edge.people,h.bold,16,h.PALE],["Training and building %d%% faster"%Edge.percent(1),h.bold,16,h.PALE],["More Light for the tribe that holds it",h.pen,14,h.SOFT],[state(g,gate),h.pen,14,h.PALE if gate.row<0 else g.tribes.color(gate.row)]]
	var wide=.0
	for row in rows:wide=maxf(wide,h.width(row[1],row[0],row[2]))
	var box=Vector2(ceilf(wide)+28.,rows.size()*20.+14.)
	var r=Rect2(at.x-box.x*.5,at.y-27.-box.y,box.x,box.y)
	if r.position.y<66.:r.position.y=at.y+12.
	r.position.x=clampf(r.position.x,h.RAIL_WIDTH+8.,h.size.x-box.x-8.)
	r=Rect2(r.position.round(),r.size)
	if h.skinned:h.marks.tag(r,1.09*shown)
	else:h.slab(r,Color(h.SHADE,.94*shown))
	h.chip_taken.append(r)
	var y=r.position.y+21.
	for row in rows:
		h.label(row[1],row[0],r.get_center().x,y,row[2],Color(row[3],shown),1)
		y+=20.

# --- the left panel ------------------------------------------------------------------

# Two lines: how many gates count for me and what they give. over: the gate under the pointer.
# text: the letters of this panel, text(font,words,x,y,size,ink,align,room).
static func heading(h,over:int,text:Callable,face,title,gift):
	var g=h.game
	var n=g.tribes.list[g.me].edge
	var who="Your side holds " if together(g) else "You hold "
	var line=who+(Edge.gates(n) if n else "no gate")
	var gain=Edge.gain(n) if n else "Each: "+Edge.gain(1)
	if over>=0:
		line=g.gates[over].name+"  /  "+g.tribes.holder(g.gates[over])
		gain="Each gate: "+Edge.gain(1)
	elif !g.tribes.alive(g.me):
		line="Gates"
		gain="Your tribe is out"
	text.call(face,line,115,698,18,title,1,194)
	text.call(face,gain,115,716,15,gift,1,194)

# People and gates of every tribe of the match, in its colour.
static func table(h,text:Callable,face,ink,quiet,rim):
	var g=h.game
	var n=g.tribes.n
	text.call(face,"People",20,737,14,quiet,0,48)
	text.call(face,"Gates",20,754,14,quiet,0,48)
	for t in g.tribes.list:
		var x=86.+(t.row+.5*(4-n))*36.
		var tone=ink if t.out<.0 else quiet
		h.pip(Vector2(x-13,731),1.4,rim)
		h.pip(Vector2(x-13,731),1.05,g.tribes.color(t.row))
		text.call(face,str(t.player_count) if t.out<.0 else "out",x+5,737,16,tone,1,24)
		text.call(face,str(t.ranked),x+5,754,16,tone,1,24)

# For the line at the foot of the screen.
static func help(g)->String:
	var said=[]
	if g.tribes.alive(g.me):said.append(Edge.now(g.tribes.list[g.me].edge))
	said.append(Edge.rule())
	said.append("Y  Next gate")
	return "   /   ".join(said)
