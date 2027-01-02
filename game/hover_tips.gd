extends RefCounted

# Tips over things on the island: a landmark, a stone, a prison, a lodge where
# people rest. A tip shows while the pointer is on its thing or on the ring
# around it, and for a moment after an order or a key has led there. Never more
# than one at a time. What is written on it: worship_hud.gd.
#
# A thing is {key, p, r, tall}: a name, the place, how far its ring reaches in
# map units and how high it stands.
const IN=.12        # seconds to come
const OUT=.20       # and to go
const STAY=.14      # it waits this long after the pointer has left
const REMIND=4.     # after an order or a key
const EDGE=10.      # from the rim of the screen
var h
var hot=""          # what the pointer is on
var left_at=-9.     # when it was last there
var alpha={}        # key: how much of its tip is there
var remind={}       # key: until when it shows by itself
var lift={}         # key: how far it has made way for the pointer
var order=null      # the last mark of an order that was looked at
var call=null       # a place the camera was sent to
var clock=.0
var step=.0

func _init(hud):h=hud

func reset():
	hot=""
	left_at=-9.
	alpha.clear()
	remind.clear()
	lift.clear()
	order=null
	call=null

# The camera goes to p. If something stands there, say what it is.
func lead(p):call=p

# Is the pointer free to point at the island?
func pointing()->bool:
	var g=h.game
	var at=h.cursor
	if g.photo or g.armed!="" or g.drag!=null or g.rotating or h.hint!="" or g.basin.active_view():return false
	if at.x<=h.RAIL_WIDTH or h.mapbox.has_point(at) or h.orders.context.has_point(at) or h.toast.box.has_point(at):return false
	if g.lesson and g.lesson.bounds.has_point(at):return false
	# What stands in front and has words of its own comes first.
	if h.discovery.current!="":return false
	for item in h.buttons:
		if item[1].position.x>=h.RAIL_WIDTH and item[1].has_point(at):return false
	return true

# How far the pointer is from the middle of a thing. Up to 1 it is on it.
func reach(thing,at:Vector2)->float:
	var g=h.game
	if !g.visible_at(thing.p):return INF
	# One that is on keeps a wider edge, so nothing flickers on the border.
	var wide=1.12 if thing.key==hot else 1.
	var best=INF
	if g.pointed!=null:
		var gap=(g.pointed-thing.p)/g.worship.vigils.metric(thing.p)
		best=gap.length()/((thing.r+.45)*wide)
		# A hill before it hides it.
		var eye:Vector3=g.cam.global_position
		if g.world.spot(g.pointed).distance_to(eye)<g.world.spot(thing.p).distance_to(eye)-thing.r-2.5:return INF
	var top:Vector3=g.world.spot(thing.p,thing.tall)
	if g.cam.is_position_behind(top):return best
	var a=g.position2(thing.p,.05)
	var b=g.cam.unproject_position(top)
	var mid=g.world.spot(thing.p,thing.tall*.5)
	var girth=maxf(17.,g.cam.unproject_position(mid).distance_to(g.cam.unproject_position(mid+g.cam.global_basis.x*thing.r)))
	# Round at the top, but not far over its head.
	b=b.move_toward(a,minf(girth*.7,a.distance_to(b)*.5))
	return minf(best,Geometry2D.get_closest_point_to_segment(at,a,b).distance_to(at)/(girth*1.1*wide))

func on_ground(thing,p)->bool:
	return p!=null and ((p-thing.p)/h.game.worship.vigils.metric(thing.p)).length()<=thing.r+.45

# Once for every picture, with everything that could have a tip.
func look(things:Array):
	var t=Time.get_ticks_msec()*.001
	step=clampf(t-clock,.0,.1)
	clock=t
	var g=h.game
	var found=""
	if pointing():
		var best=1.
		for thing in things:
			var d=reach(thing,h.cursor)
			if d<=best:
				best=d
				found=thing.key
	if found!="":
		hot=found
		left_at=t
	elif t-left_at>STAY:hot=""
	if g.marking<=.0:order=null
	elif g.clickmark!=null and g.clickmark!=order:
		order=g.clickmark
		call=order
	if call!=null:
		for thing in things:
			# Under the pointer it is read already.
			if thing.key!=hot and on_ground(thing,call):remind[thing.key]=t+REMIND
		call=null
	for key in remind.keys():
		if remind[key]<t or key==hot:remind.erase(key)
	var on=hot
	if on=="" and !g.photo and g.armed=="":
		for key in remind:on=key
	if on!="" and !alpha.has(on):alpha[on]=.0
	for key in alpha.keys():
		alpha[key]=clampf(alpha[key]+(step/IN if key==on else -step/OUT),.0,1.)
		if alpha[key]<=.0 and key!=on:
			alpha.erase(key)
			lift.erase(key)

func seen(key)->float:return smoothstep(.0,1.,alpha.get(key,.0))

# Where the tip stands: over the thing, whole on the screen, clear of the names
# there, and never under the pointer.
func place(key,anchor:Vector2,box:Vector2)->Rect2:
	var safe=Rect2(h.RAIL_WIDTH+EDGE,62.,h.size.x-h.RAIL_WIDTH-EDGE*2.,h.size.y-62.-80.)
	var low=maxf(safe.position.y,safe.end.y-box.y)
	var x=clampf(anchor.x-box.x*.5,safe.position.x,maxf(safe.position.x,safe.end.x-box.x))
	var y=h.chip_y(Vector2(x+box.x*.5,anchor.y),box.x*.5,box.y+4.)-box.y
	var r=Rect2(roundf(x),roundf(clampf(y,safe.position.y,low)),box.x,box.y)
	for turn in 6:
		var hit=h.chip_taken.filter(func(o):return o.intersects(r.grow(3.)))
		if hit.is_empty():break
		var over=hit[0].position.y-box.y-5.
		r.position.y=over if over>=safe.position.y else minf(low,hit[0].end.y+5.)
	# The pointer itself, with room for the arrow.
	var hand=Rect2(h.cursor-Vector2(12.,12.),Vector2(40.,48.))
	var up=.0
	if r.intersects(hand):up=r.end.y-hand.position.y
	if r.position.y-up<safe.position.y:
		# No room above it: beside it.
		r.position.x=hand.end.x if hand.end.x+box.x<=safe.end.x else hand.position.x-box.x
		lift[key]=.0
		return r
	lift[key]=maxf(up,lift.get(key,.0)*exp(-step*12.)) if alpha.get(key,.0)>.05 else up
	r.position.y=roundf(maxf(safe.position.y,r.position.y-lift[key]))
	return r
