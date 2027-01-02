extends Node3D
# Ships and their crews use separate ID spaces. A reservation is a promise
# to board a specific craft, not yet a passenger and never a second unit.
const Coast=preload("res://waters.gd")
const Crossing=preload("res://ferry_crossing.gd")
const FerryArt=preload("res://sail.gd")
const Shipwright=preload("res://shipwright.gd")
const Basket=preload("res://basket.gd")
const Raising=preload("res://raising.gd")
const TYPE={"skiff":{"cap":5,"hp":177.,"speed":2.22},"airship":{"cap":2,"hp":116.,"speed":1.59}}
var g
var w
var deep
var passage
var art
var basket     # archers who shoot from a balloon
var slips      # boats being built or on their way into the water, null when that is off
var raising    # what every craft goes through before it is ready, null when that is off
var items=[]
var registry={}
var next_id=1
# What this player has selected. "current" is the first of them, for all that
# speaks of one craft. Setting it means: this one alone.
var squad=[]
var current=0:
	set(id):
		current=id
		squad=[id] if id else []
var teams={}        # number key -> the craft of that group
var refusal=""      # why the last course was refused
var revision=-1
var home
var event=""
var rides=[]
var landings=[]
var wrecks=[]
var diverted=0
var preview=null
var preview_tick=0
var preview_key=[]
var preview_msg=""
var port_timer=.0
func _init(game):
	g=game
	w=g.world
	home=w.homes
	for key in ["rides","landings","wrecks"]:set(key,g.tribes.row_of(0))
	deep=Coast.new(w)
	art=FerryArt.new(self)
	basket=Basket.new(g)
	passage=Crossing.new(self)
	if Shipwright.wanted():
		slips=Shipwright.new(self)
		raising=Raising.new(self)
	revision=w.revision

static func valid_voyagers(d):
	return Crossing.valid(d)

static func valid_manifest(d,items_in_save):
	return Crossing.valid_manifest(d,items_in_save)

func expedition_port():
	return w.profile.get("harbour",w.BASE)

func expedition_shore():
	return w.profile.get("landing",w.REACH)

func expedition_crew():
	var d=passage.ledger()
	return d.landed.duplicate() if d and !d.is_empty() else []

func expedition_count():
	var d=passage.ledger()
	return d.landed.size() if d and !d.is_empty() else 0

func expedition_built():
	var d=passage.ledger()
	return d.built if d and !d.is_empty() else 0

func expedition_waiting():
	return passage.waiting()

func expedition_status():
	if passage.ledger()==null:return ""
	return "%d / %d ashore"%[expedition_count(),12 if g.mission.index==7 else 8]

func expedition_pickup():
	return passage.fetch()

func expedition_returned():
	return passage.returned()

func homeward_target():
	return passage.home_order().point

func homeward_hint():
	return passage.home_order().hint

func homeward_status():
	return passage.home_order().status

func homeward_committed():
	return passage.committed()

func keep_passage(u,p):
	return passage.keep_passage(u,p)

func get_craft(id):
	return registry.get(id)
func selected():
	return get_craft(current)
func deselect():
	current=0

# --- several craft at once --------------------------------------------------------
func picked()->Array:
	var out=[]
	for id in squad:
		var c=get_craft(id)
		if c:out.append(c)
	return out

func is_picked(c)->bool:
	return c!=null and c.id in squad

# These and no others. The people stay selected as they are.
func gather(ids):
	var list=[]
	for id in ids:
		if registry.has(int(id)) and !(int(id) in list):list.append(int(id))
	current=list[0] if !list.is_empty() else 0
	squad=list

func unpick(c):
	if is_picked(c):gather(squad.filter(func(id):return id!=c.id))

# Shift + click: into the group or out of it.
func toggle(c):
	if is_picked(c):unpick(c)
	else:gather(squad+[c.id])
	_take_note(c)

func _take_note(c):
	if g.combat:g.combat.watch.focused=0
	g.village.selected=0
	g.cancel_target()
	g.mixbus.pick("balloon" if c.air else "boat")

# Double click: every craft of ours of this kind that is on the screen.
func select_kind(c):
	var view=Rect2(Vector2(g.hud.RAIL_WIDTH if g.hud else 0,0),g.get_viewport().get_visible_rect().size)
	view.size.x-=view.position.x
	var ids=[c.id]
	for o in items:
		if o!=c and o.air==c.air and o.team==g.me and afloat(o) and in_frame(o,view):ids.append(o.id)
	select(c,false)
	gather(ids)
	_take_note(c)

# --- a frame drawn with the mouse -------------------------------------------------
# What can be seen of her, as circles: how high over her keel, how far along it, how wide.
const HIDE={"airship":[[.22,.0,.3],[.75,.0,.16],[1.75,.0,.8]],
	"skiff":[[.2,-1.1,.3],[.2,-.5,.4],[.2,.1,.4],[.2,.7,.4],[.2,1.2,.3],[.8,.0,.3],[1.35,.0,.45]]}
func in_frame(c,rect:Rect2)->bool:
	if c.hp<=.0 or !g.visible_at(c.p):return false
	var v=art.frames.get(c.id)
	var berth:Vector3=w.up(c.p)*(w.R+c.alt)
	var seen:Vector3=v.node.position if v and is_instance_valid(v.node) else berth
	if _touches(c,seen,rect):return true
	# A new boat is still seen sailing in when her place is already taken: both count.
	return seen.distance_to(berth)>1. and _touches(c,berth,rect)

func _touches(c,base:Vector3,rect:Rect2)->bool:
	var up:Vector3=base.normalized()
	var ahead:Vector3=w.frame(c.p).rotated(w.up(c.p),c.heading)*Vector3(1.,.0,.0)
	for row in HIDE[c.kind]:
		var at:Vector3=base+up*row[0]+ahead*row[1]
		if g.cam.is_position_behind(at):continue
		var s:Vector2=g.cam.unproject_position(at)
		var wide=maxf(3.,g.cam.unproject_position(at+g.cam.global_basis.x*row[2]).distance_to(s))
		if s.distance_squared_to(s.clamp(rect.position,rect.end))<=wide*wide:return true
	return false

# All craft of ours that the frame touches. One that is still being built only when
# there is nothing else in it.
func framed(rect:Rect2)->Array:
	var ids=[]
	var stocks=[]
	for c in items:
		if c.team==g.me and in_frame(c,rect):(ids if afloat(c) else stocks).append(c.id)
	return ids if !ids.is_empty() else stocks.slice(0,1)
func count_side(side):
	var n=0
	for c in items:
		if c.team==side and !c.has("raid"):n+=1
	return n
# Not there yet: nobody boards or sails a craft that is still being built. While
# c.raise is there it stands on the shore and can be hit like any building site.
func afloat(c):
	return !c.has("raise") and (!slips or !slips.live.has(c.id))
func nearby_ports(ignore=0,ways=true):
	var avoid=[]
	# Never over the way of a boatyard, and not in front of it either if there is
	# another place.
	for lane in w.lanes.values():avoid.append_array(lane[1] if ways else lane[1].slice(0,4))
	for c in items:
		if c.id==ignore or c.air:continue
		if c.dst!=null:avoid.append(c.dst)
		avoid.append(c.aside.home if c.has("aside") else c.p)
	return avoid
func near_enemy(p,side,r,melee):
	var best=null
	for c in items:
		if g.tribes.is_ally(c.team,side) or c.hp<=0 or (!afloat(c) and !c.has("raise")) or (melee and c.alt>w.altitude(p)+1.4):continue
		var d=p.distance_to(c.p)
		if d<r:r=d;best=c
	return best
func place_free(q,ignore=0,clearance=1.86):
	for c in items:
		if c.id!=ignore and c.p.distance_squared_to(q)<clearance*clearance:return false
	return true
# Avoid testing the entire forest for each of the 14 spokes per ring.
# Rebuild per hover request, so cleared trees and new buildings count.
func nearby_obstacles(p:Vector2,r:float):
	var radius=ceili(4.*r)*.25
	var tree_range=(radius+1.38)*(radius+1.38)
	var trees=PackedVector2Array()
	var plots=[]
	for tree in g.climate.woods:
		if !tree.get("cleared",false) and tree.p.distance_squared_to(p)<=tree_range:trees.append(tree.p)
	for pair in w.occupied:
		if pair[0].distance_to(p)<=radius+pair[1]+1.021:plots.append(pair)
	return [trees,plots]

func dry(p,ignore=0,local=null):
	if g.omens and g.omens.reserved(p,1.1):return false
	if !w.passable(p) or !place_free(p,ignore):return false
	if local!=null:
		for tree_pos in local[0]:
			if tree_pos.distance_squared_to(p)<1.9:return false
		for plot in local[1]:
			if plot[0].distance_to(p)<plot[1]+1.02:return false
	var h=w.altitude(p)
	if h<.33:return false
	for i in 8:
		var q=p+Vector2.from_angle(i*PI*.25)*.66
		if !w.passable(q) or absf(w.altitude(q)-h)>.38:return false
	if local!=null:return true
	for o in g.climate.woods:
		if !o.get("cleared",false) and o.p.distance_squared_to(p)<1.9:return false
	for pair in w.occupied:
		if pair[0].distance_to(p)<pair[1]+1.02:return false
	return true
func landing(p,ignore=0,r=4.6,hover_only=false):
	if dry(p,ignore) and !spoken_for(p,ignore,1.9):return p
	var zone=deep.walk_zone(p) if hover_only else null
	if hover_only and zone==null:return null
	var local=nearby_obstacles(p,r) if hover_only else null
	for j in range(1,ceili(4.*r)+1):
		for n in 14:
			var q=p+Vector2.from_angle(.45*n+j*.34)*j*.25
			if !dry(q,ignore,local) or spoken_for(q,ignore,1.9):continue
			var connected=deep.joins_land(q,zone) if hover_only else !w.path(q,p).is_empty()
			if connected:return q
	return null
func can_supply(p,side):
	if g.testing and !side:return p
	if p.distance_to(home[side])<=21.:return home[side]
	for gate in g.gates:
		if g.tribes.holds(side,gate) and gate.p.distance_to(p)<12.:return gate.p
	return null
func plan(p,kind,side=g.row):
	if !w.edits.is_empty():return [null,"Let the shoreline settle."]
	if !side and kind=="skiff":p=passage.launch_point(p)
	var supply=can_supply(p,side)
	if supply==null:return [null,"Launch by your village or a beacon you control."]
	if kind=="airship":
		if (p.distance_to(home[side])>12. and !(g.testing and !side)):return [null,"Launch within 12 steps of the hearth."]
		if !dry(p):return [null,"Choose clear, level ground for the basket."]
		for u in g.units:
			if !u.ship and u.p.distance_squared_to(p)<1.32:return [null,"Find a clearing away from people."]
		return [{"sea":p,"land":p},""]
	if w.altitude(p)>.42:return [null,"Aim at the water beside a friendly beach."]
	var port=deep.shore(p,3.8,null,true,supply if !g.testing or side else null,nearby_ports())
	if port==null and !w.lanes.is_empty():port=deep.shore(p,3.8,null,true,supply if !g.testing or side else null,nearby_ports(0,false))
	# Boats lie at every berth of this beach: the next free one along the shore.
	if port==null and slips and deep.shore(p,3.8,null,true)!=null:port=deep.shore(p,9.,null,true,supply if !g.testing or side else null,nearby_ports())
	if port==null:return [null,"No usable berth here. Aim closer to an open beach."]
	if slips:port=slips.berth(p,port,side,supply if !g.testing or side else null)
	if port==null:return [null,"No free berth here. Aim further along the beach."]
	return [port,""]
func reason(p,kind):
	if preview_key!=[kind,p,w.revision,g.testing] or Time.get_ticks_msec()>preview_tick:
		var a=plan(p,kind)
		preview_key=[kind,p,w.revision,g.testing]
		preview_tick=Time.get_ticks_msec()+91
		preview=a[0]
		preview_msg=a[1]
	return preview_msg
func insert(kind,p,side):
	var air=kind=="airship"
	var c={"id":next_id,"kind":kind,"team":side,"p":p,"hp":TYPE[kind].hp,"max":TYPE[kind].hp,
		"cap":TYPE[kind].cap,"air":air,"alt":w.altitude(p)+.1 if air else .0,"heading":.0,"velocity":.0,"bank":.0,
		"passengers":[],"waiting":[],"route":PackedVector2Array(),"index":0,"target":null,"dst":null,"dock":null,"loading":null,
		"drop":null,"queued":null,"touched":.0,"delay":.0,"phase":"idle","jam":.0,"rest":.0,"moored":.0,"roll":.0,
		"boarding":.0,"hatch":.0,"reef":.0,"action":"","plan":"","trips":0,"patrol":0,"group":[],"recall":null,"wait_until":.0}
	next_id+=1
	items.append(c)
	registry[c.id]=c
	return c
func launch(p,kind,side=g.row):
	var request=plan(p,kind,side)
	if request[0]==null:
		if g.tribes.led(side):g.reject(request[1])
		return false
	var berth=request[0]
	var c=insert(kind,berth.sea,side)
	moor_at(c,berth)
	c.recall=p
	if raising:raising.order(c)
	if c.air and raising:raising.begin(c)
	elif c.air or !slips:art.create(c,true)
	else:
		for attempt in 3:
			if slips.begin(c):break
			# Boats that lie there close the way: the next berth then.
			slips.shun(c.p)
			items.erase(c)
			berth=plan(p,kind,side)[0] if attempt<2 and slips.near_boats(c) else null
			items.append(c)
			if berth==null:
				c.erase("raise")
				c.hp=c.max
				art.create(c,true)
				break
			moor_at(c,berth)
	if g.tribes.led(side):
		passage.launch(c)
		select(c,false)
		if passage.boat(c) and passage.homeward():g.inform(homeward_hint(),4.)
		elif passage.boat(c):g.inform("Drag over your party, then right-click the sail.",4.)
		else:g.inform(("The balloon is being raised. " if c.air else "The skiff is being built. ") +("Archers in it shoot twice as far and half again as hard." if c.air else "Its crew can board when it is ready."),4.)
	g.mixbus.spot("ropes" if c.air else "launchboat",p,.59,.56,c.id)
	return c
func moor_at(c,berth):
	c.p=berth.sea
	c.dock=slips.clear_dock(berth.sea,berth.land) if slips and !c.air else berth.land
	c.heading=dock_angle(c)
func dock_angle(c):
	if c.air or c.dock==null:return c.heading
	return PI*.5-(c.dock-c.p).angle()
func select(c,manual=true):
	if c==null or c.team not in [g.row,g.me]:return
	g.chosen.clear()
	if g.combat:g.combat.watch.focused=0
	if current!=c.id:g.marking=.0
	current=c.id
	g.village.selected=0
	g.cancel_target()
	if manual:g.mixbus.pick("balloon" if c.air else "boat")
func cycle():
	var all=items.filter(func(c):return c.team==g.me)
	if all.is_empty():
		g.reject("Launch a skiff or a balloon on the Build tab.")
		return
	var c=all[(all.find(selected())+1)%all.size()]
	select(c)
	g.tracking=false
	g.focus=c.p
	g.zoom=19.
func at_screen(s,allied=true):
	var chosen=null
	var best=100.
	for c in items:
		if (allied and c.team!=g.me) or !g.visible_at(c.p):continue
		# A foreground rig under the lens must not take a click aimed
		# through its cutaway. A new craft's launch fade is independent.
		var v=art.frames.get(c.id)
		if v and v.lens.amount>.80:continue
		var half=1.55 if c.air else .94
		var a=g.cam.unproject_position(w.up(c.p)*(w.R+c.alt+.12))
		var b=g.cam.unproject_position(w.up(c.p)*(w.R+c.alt+2.*half))
		if v and !afloat(c):
			a=g.cam.unproject_position(v.node.position)
			b=g.cam.unproject_position(v.node.position+w.up(c.p)*half)
		var width=clampf(35.*19./g.distance,17.,82.)
		var d=Geometry2D.get_closest_point_to_segment(s,a,b).distance_to(s)
		if d<width and d<best:
			best=d
			chosen=c
	return chosen
func select_at(s,p):
	var c=at_screen(s)
	if !c:return false
	select(c)
	return true
func intent(p):
	if current:
		var c=selected()
		if c==null:
			deselect()
			return false
		sail_out(p)
		return true
	if g.chosen.is_empty():return false
	for c in items:
		if c.team==g.row and c.p.distance_to(p)<1.18:
			request(c,g.chosen.duplicate())
			return true
	return false
# The order of a right-click for every selected craft. One alone goes where it is
# told. Several spread out around the place, each to the spot that is on its side.
# lone: people walk there as well, so an empty boat has nothing to do on land.
func sail_out(p,lone=true,strike=true):
	var crew=picked()
	for c in crew:c.erase("legs")
	if crew.size()==1 and lone:
		var c=crew[0]
		if strike and (c.air or w.altitude(p)<.13) and assault(c,p):return
		c.mark=null
		navigate(c,p)
		return
	var land=w.altitude(p)>=.13
	var spots=spread(crew,p)
	var sent=[0,0]
	var shooting=0
	var trouble=""
	crew.sort_custom(func(a,b):
		var da=a.p.distance_squared_to(spots[a.id])
		var db=b.p.distance_squared_to(spots[b.id])
		return da<db or da==db and a.id<b.id)
	for c in crew:
		if !lone and !c.air and land and c.passengers.is_empty() and c.waiting.is_empty():continue
		if strike and (c.air or !land) and assault(c,p,false):
			shooting+=1
			continue
		c.mark=null
		var b=passage.boat(c)
		if b and b.returning:passage.stop(c)
		if navigate(c,spots[c.id],false,"land" if c.air and story_ground(p) else ""):sent[int(c.air)]+=1
		elif spots[c.id]!=p and navigate(c,p,false):sent[int(c.air)]+=1
		else:trouble=refusal
	if sent[0]+sent[1]+shooting==0:
		if trouble!="" and lone:g.reject(trouble)
		return
	g.clickmark=p
	g.marking=1.48 if shooting else 1.25
	if !crew.is_empty():g.mixbus.spot("ropes" if sent[1] or shooting else "launchboat",crew[0].p,.37,.73,crew[0].id)
	if sent[0]:g.tribes.say(crew[0].team,"sail")
	if shooting and g.mixbus.has_method("order_attack"):g.mixbus.order_attack(shooting)
	if !lone:return
	var words=[]
	if shooting:words.append("%d %s the enemy"%[shooting,"craft attacks" if shooting==1 else "craft attack"])
	if sent[1]:words.append("%d %s"%[sent[1],"balloon on the way" if sent[1]==1 else "balloons on the way"])
	if sent[0]:words.append("%d %s"%[sent[0],"boat on the way" if sent[0]==1 else "boats on the way"])
	g.inform("   /   ".join(words),2.6)

# A place for each: the first at the point itself, the others around it, wide enough
# apart. Who comes from the left gets one on the left, so that the ways do not cross.
const AIR_ROOM=2.4
const SEA_ROOM=4.5
func spread(crew,p:Vector2)->Dictionary:
	var out={}
	for air in [true,false]:
		var group=crew.filter(func(c):return c.air==air)
		if group.is_empty():continue
		var flat=Vector2(1./maxf(.2,cos(p.y/w.R)),1.)
		var room=AIR_ROOM if air else SEA_ROOM
		var places=[p]
		# Boats sent over the sea all stay on the sea: none of them runs ashore beside it.
		var afloat0=!air and w.altitude(p)<-.1
		var ring=1
		while places.size()<group.size():
			for i in ring*6:
				if places.size()>=group.size():break
				var q=p+Vector2.from_angle(i*TAU/(ring*6))*ring*room*flat
				# Over land and sea alike, but a boat keeps to what she can reach herself.
				if deep.DOMAIN.has_point(Vector2i((q*2).round())) and (!afloat0 or w.altitude(q)<-.2):places.append(q)
			ring+=1
			if ring>9:
				while places.size()<group.size():places.append(p)
		var middle=Vector2.ZERO
		for c in group:middle+=c.p/group.size()
		for q in places:
			var best=null
			var d=INF
			for c in group:
				if out.has(c.id):continue
				var far=(c.p-middle).distance_squared_to(q-p)
				if far<d or far==d and best!=null and c.id<best.id:
					d=far
					best=c
			if best!=null:out[best.id]=q
	return out

# --- a balloon is one thing: the basket, with whoever stands in it -------------
# What a balloon says about itself: "1 archer aboard".
const RIDER={"navigator":["navigator","navigators"],"guardian":["guardian","guardians"],"slinger":["archer","archers"],"mender":["priest","priests"],"hand":["builder","builders"],"turncoat":["spy","spies"],"mage":["mage","mages"]}
func manifest(c):
	var count={}
	for id in c.passengers:
		var u=g.by_id(id)
		if u:count[u.role]=count.get(u.role,0)+1
	if count.is_empty():return "Empty"
	var parts=[]
	for role in RIDER:
		if count.has(role):parts.append("%d %s"%[count[role],RIDER[role][int(count[role]>1)]] )
	return ", ".join(parts)+" aboard"

# Who has a seat and who still walks to it: "0 of 2 seats, 1 archer on the way".
func coming(c)->String:
	return "%d of %d seats, %s on the way"%[c.passengers.size(),c.cap,manifest({"passengers":c.waiting}).trim_suffix(" aboard")]

# The way back to the ground is an order of its own. Only an empty balloon
# comes down where it is sent, so that people can board it there. So do the
# rivals, and a crew that the story is waiting for on the ground at that place.
func sets_down(c,p):
	if !c.air or !g.tribes.led(c.team):return true
	if c.passengers.is_empty() and c.waiting.is_empty() and c.phase!="boarding":return true
	return story_ground(p)

func story_ground(p):
	var m=g.mission
	if !(m is Object) or !m.has_method("landing_ring"):return false
	var ring=m.landing_ring()
	return !ring.is_empty() and ring.p.distance_squared_to(p)<ring.r*ring.r

# A click on a balloon that is really on it: the envelope or the basket.
func on_balloon(c,s):
	var v=art.frames.get(c.id)
	if !v or !is_instance_valid(v.node) or v.lens.amount>.80 or !g.visible_at(c.p):return false
	var base=v.node.position
	var up=v.node.basis.y.normalized()
	var a=g.cam.unproject_position(base+up*.3)
	var b=g.cam.unproject_position(base+up*2.3)
	var wide=g.cam.unproject_position(base+up*2.3+g.cam.global_basis.x*.8).distance_to(b)
	return Geometry2D.get_closest_point_to_segment(s,a,b).distance_to(s)<maxf(9.,wide*.8)

# Right-click on the selected balloon itself. True when the click was for it.
func right_on_self(s):
	var c=null
	for o in picked():
		if c==null and o.air and on_balloon(o,s):c=o
	if c==null:return false
	if c.phase=="boarding" and (!c.waiting.is_empty() or c.boarding>.0):notify(c,"Still boarding. Right-click the place to fly to.")
	elif c.passengers.is_empty():notify(c,"The basket is empty. Select people, then right-click it.")
	elif c.phase!="unloading":unload()
	return true

func noun(id)->String:
	var c=get_craft(id)
	return "balloon" if c and c.air else "boat"

# People aboard and their craft are one thing: whoever is selected and sits in a boat
# or a balloon means the craft. Before every order, on every PC, and in every frame.
func fold():
	if !g.chosen.any(func(u):return u.ship!=0):return
	var ids=[]
	for u in g.chosen:
		var c=get_craft(u.ship) if u.ship else null
		if c and c.team==g.row and !(c.id in ids):ids.append(c.id)
	g.chosen=g.chosen.filter(func(u):return !u.ship)
	if !ids.is_empty():gather(squad+ids)

# An order to leave while people still walk up: those close by get a moment, the
# others stay. Asked a second time it leaves at once with whoever is aboard.
const NEAR_LINE=9.
func _hurry(c):
	if c.passengers.is_empty() or c.phase=="unloading":return
	for id in c.waiting.duplicate():
		var u=g.by_id(id)
		if u==null or u.p.distance_squared_to(c.p)>NEAR_LINE*NEAR_LINE:
			c.waiting.erase(id)
			if u:release(u)
	c.wait_until=minf(c.wait_until,g.elapsed+6.+1.2*c.waiting.size())

# Whoever belongs to a group and is aboard now is that craft from here on.
func carriers(group)->Array:
	var ids=[]
	for u in group:
		var c=get_craft(u.ship) if u.hp>.0 and u.ship else null
		if c and c.team==g.me and !(c.id in ids):ids.append(c.id)
	return ids

# --- archers aboard and a rival under the pointer -------------------------------
func assault(c,p,report=true):
	if basket.crew(c).is_empty():return false
	var pair=g.foe_at(p)
	if pair.is_empty() or pair[1]==null:return false
	return engage(c,pair[0],pair[1],report)

# The balloons and boats with archers or a Mage among the selected craft shoot at it.
func strike(kind,o)->bool:
	var n=0
	for c in picked():
		if basket.crew(c).is_empty():continue
		c.erase("legs")
		if engage(c,kind,o,squad.size()==1):n+=1
	return n>0

func engage(c,kind,o,report)->bool:
	if kind=="site" and g.combat.protected_hearth(o):return false
	if c.phase=="unloading":return false
	if g.mission and c.phase!="moving" and g.mission.becalmed(c):
		if report:notify(c,"There's no wind. The balloon stays on the summit for now.",true)
		return true
	c.mark=[kind,o.id]
	c.queued=null
	if !pursue(c,true) or !report:return true
	g.clickmark=o.p
	g.marking=1.48
	if g.mixbus.has_method("order_attack"):g.mixbus.order_attack(basket.crew(c).size())
	notify(c,manifest(c)+"   /   "+("Attacking from the air" if c.air else "Attacking from the water"))
	return true

# A boat keeps to the water: to the nearest place from which everybody aboard can
# shoot. If there is none she stays where she is and keeps the target in mind.
func close_in(c,o,far,now)->bool:
	var d=c.p.distance_to(o.p)
	if d<=far*.95:
		if now and c.phase=="moving":navigate(c,c.p.move_toward(c.dst if c.dst!=null else c.p,minf(.8,c.velocity)),false)
		return true
	if c.phase=="moving" and c.dst!=null and c.dst.distance_to(o.p)<=far*.92:return true
	if !now and (g.tick_count+c.id)%48:return true
	var side=(c.p-o.p).angle()
	for ring in [.8,.55]:
		for turn in [.0,.5,-.5,1.,-1.,1.6,-1.6,2.3,-2.3,3.1]:
			var q=o.p+Vector2.from_angle(side+turn)*far*ring
			if !deep.DOMAIN.has_point(Vector2i((q*2).round())) or w.altitude(q)>-.2:continue
			if navigate(c,q,false):return true
	if now:
		if c.phase=="moving":
			var aim=c.mark
			_halt(c,false)
			c.mark=aim
		notify(c,"No water close enough to that enemy. Bring the boat nearer.",true)
	return false

# Into range, and there it stays. The course is laid again only when the
# target has walked out of it.
func pursue(c,now=false)->bool:
	if !(c.get("mark") is Array):return true
	if !now and (g.tick_count+c.id)%12:return true
	if c.phase not in ["idle","moving"] or !c.waiting.is_empty() or c.boarding>.0:return true
	var o=basket.mark(c)
	if o==null or basket.crew(c).is_empty():
		c.mark=null
		return true
	var kind=c.mark[0]
	var far=basket.span(c)+g.combat.gap(o,kind)
	if !c.air:
		return close_in(c,o,far,now)
	var d=c.p.distance_to(o.p)
	var stop=null
	if d>far*.95:
		if c.phase!="moving" or c.dst==null or c.dst.distance_to(o.p)>far*.92:stop=o.p.move_toward(c.p,far*.8)
	elif now and c.phase=="moving":stop=c.p.move_toward(o.p,minf(d*.5,c.velocity*c.velocity/3.2))
	if stop!=null:
		if !navigate(c,stop,false,"hover"):c.mark=null
	elif c.phase=="idle" and c.dock!=null:c.dock=null
	return true

func notify(c,message,bad=false):
	event=message
	if !g.tribes.here(c.team):return
	var was=g.row
	g.tribes.act(c.team)
	if bad:g.reject(message)
	else:g.inform(message,2.95)
	g.tribes.act(was)
func available(c):
	return c.cap-c.passengers.size()-c.waiting.size()
func release(u):
	passage.cancel(u.id)
	if !u.transport:return
	var c=get_craft(u.transport)
	if c:c.waiting.erase(u.id)
	u.transport=0
	u.ferry_slot=-1
	u.route=PackedVector2Array()
	u.index=0
	u.order=false
func free_slot(c):
	var used={}
	for id in c.passengers+c.waiting:
		var u=g.by_id(id)
		if u:used[u.ferry_slot]=true
	for j in c.cap:
		if !used.has(j):return j
	return -1
func accepts_reserve(c,u):
	var b=passage.boat(c)
	return b!=null and !b.queue.has(u.id) and passage.home(c.dock)

func request(c,group,automatic=false):
	var b=passage.boat(c)
	var ferry=b!=null and passage.home(c.dock)
	if available(c)<=0 and !ferry:
		notify(c,"The balloon is full. Select it and press U to let them out." if c.air else "The craft is full. Land its passengers first.",true)
		return 0
	# A balloon on its way comes down for them where it is, if the ground is clear.
	if c.air and c.phase=="moving" and !automatic and g.orders.busy and dry(c.p,c.id):_halt(c,false)
	if c.phase in ["moving","unloading","beached"]:
		notify(c,"Let the balloon stop before anyone boards." if c.air else "Bring the craft to a safe shore before boarding.",true)
		return 0
	var crew=[]
	for u in group:
		# On his way up a lookout he is told otherwise.
		if !automatic and u.get("reserved_watch",0) and u.team==c.team:g.combat.watch.crew.cancel(u)
		if u.hp<=0 or u.ship or u.transport==c.id or u.team!=c.team or u.role=="echo" or u.get("garrison",0) or u.get("reserved_watch",0) or u.get("trance",.0)>.0 or u.home_phase or u.panic or u.debark>0.:continue
		crew.append(u)
	if crew.is_empty():return 0
	# It hangs over open ground: down it comes, with everybody still aboard.
	if c.air and c.dock==null and c.phase=="idle" and dry(c.p,c.id):
		c.dock=c.p
		c.mark=null
	if c.dock==null:
		notify(c,"No clear ground below. Fly the balloon over a clearing first." if c.air else "Right-click the coast to dock first.",true)
		return 0
	if !w.passable(c.dock):
		notify(c,"The shore is blocked. Dock at a new beach.",true)
		return 0
	var count=0
	var extra_waiting=0
	if b and !ferry:passage.reserve_mast(c,crew)
	for u in crew:
		if available(c)==0 and !ferry:break
		if w.path(u.p,c.dock).is_empty():continue
		if available(c)==0:
			if passage.reserve(c,u):extra_waiting+=1
			continue
		if u.transport:release(u)
		passage.cancel(u.id)
		if b:g.waypoints.cancel(u)
		if u.role=="hand":g.village.clear_job(u)
		g.combat.unpin(u)
		if !g.order(u,c.dock,true):continue
		u.transport=c.id
		u.ferry_slot=free_slot(c)
		c.waiting.append(u.id)
		count+=1
	if count==0 and extra_waiting==0:
		if ferry and crew.any(func(u):return b.queue.has(u.id)):
			notify(c,"Already waiting for the next crossing.")
		elif !automatic:notify(c,"No land route to the craft. Try the other bank.",true)
		return 0
	if count:
		c.phase="boarding"
		c.wait_until=g.elapsed+(139. if c.queued==null or c.passengers.is_empty() else 9.)
	if g.tribes.led(c.team) and !automatic:
		select(c,false)
		g.mixbus.say("aboard")
	if ferry:
		var message="%d aboard"%c.passengers.size() if c.waiting.is_empty() else "%d boarding"%[c.passengers.size()+c.waiting.size()]
		if !b.queue.is_empty():message+=", %d waiting"%b.queue.size()
		if !automatic and c.queued==null:message+=". Right-click the far shore."
		notify(c,message)
	elif b and passage.homeward():
		notify(c,homeward_hint())
	else:
		var extra=crew.size()-count
		if c.air:notify(c,"Boarding %d of %d   /   Then right-click where to fly"%[c.passengers.size()+c.waiting.size(),c.cap]+("   /   %d stay behind"%extra if extra else ""))
		else:notify(c,"Boarding %d of %d   /   "%[count,c.cap]+(str(extra)+" left ashore" if extra else "Right-click a destination"))
	g.mixbus.spot("board",c.p,.43,.35,c.id)
	return count
func clear_line(c):
	for id in c.waiting.duplicate():
		var u=g.by_id(id)
		if u:release(u)
	c.waiting.clear()
func halt():
	var crew=picked()
	if crew.is_empty():return false
	for c in crew:_halt(c,crew.size()==1)
	if crew.size()>1:g.inform("%d craft hold their place"%crew.size(),2.)
	return true
func _halt(c,report):
	if g.casting and g.casting.craft==c.id:g.casting.clear(false)
	c.erase("legs")
	passage.stop(c,true)
	clear_line(c)
	c.phase="boarding" if c.boarding>.0 or (c.phase=="unloading" and c.delay>.0) else "idle"
	if c.phase=="boarding":c.boarding=maxf(c.boarding,c.delay)
	c.erase("aside")
	c.route=PackedVector2Array()
	c.index=0
	c.target=null
	c.dst=null
	c.queued=null
	c.drop=null
	c.velocity=0.
	if c.dock!=null and c.dock.distance_to(c.p)>2.6:c.dock=null
	c.mark=null
	if c.air and c.passengers.is_empty() and dry(c.p,c.id):c.dock=c.p
	if !report:return
	if c.air:notify(c,"Holding here." if c.passengers.is_empty() else "Holding here   /   U: land and get out")
	else:notify(c,"Waiting here. Right-click a beach to land.")
# Both the regular command and the HUD consult the same berth rules.
# The cheap probe never changes a reservation, the selected boat, the
# landing marker, the simulation's route cache or any actor's order.
func _answer(error="",destination=null,beach=null,route=PackedVector2Array(),is_land=false,queued=false,pending=false):
	var result={"error":error,"destination":destination,"beach":beach,"route":route,
		"is_land":is_land,"queued":queued,"pending":pending}
	result.make_read_only()
	return result

# mode "land" brings a balloon down and lets its people out, "hover" keeps it
# in the air. Left open, sets_down() decides.
func route_preview(c,p,hover_only=false,mode=""):
	if !c or !(p is Vector2) or !p.is_finite() or !deep.DOMAIN.has_point(Vector2i((p*2).round())):
		return _answer("Outside the shipping chart.")
	p=passage.shore_point(c,p)
	# From where she will float, while she is still on the stocks.
	var from:Vector2=c.dst if c.has("raise") and c.dst!=null else c.p
	var is_land=w.altitude(p)>=.13
	if c.phase in ["boarding","unloading"] and (c.waiting.size() or c.boarding>0. or c.phase=="unloading"):
		return _answer("",p,null,PackedVector2Array(),is_land,true)
	if hover_only and (w.probing or !w.edits.is_empty() or deep.altered.has_area()):
		return _answer("",p,null,PackedVector2Array(),is_land,false,true)
	var route=PackedVector2Array()
	var beach=null
	var destination=p
	if c.air:
		if is_land and mode!="land" and (mode=="hover" or !sets_down(c,p)):
			is_land=false
			destination=airspace(p,c.id)
		if is_land:
			destination=landing(p,c.id,4.6,hover_only)
			if destination==null:return _answer("No safe place to land near that spot.")
			beach=destination
		if !hover_only:route.append(destination)
	else:
		if !deep.open(from):
			return _answer("Skiff aground. Lower the seabed or press U to land.")
		if is_land:
			# Some generated homes have a broad inland shelf. Expand only
			# for a home order, keeping the requested final walking point.
			var reach=21. if p.distance_squared_to(home[c.team])<=9. else 12.5
			var origin=passage.berth_target(c,p)
			var port=shore_for(c,origin,reach,from,false,p,hover_only)
			if port==null:return _answer("No safe landing in reach. Choose a closer beach.")
			destination=port.sea
			beach=port.land
		else:
			destination=deep.nearby(p)
			if destination!=null:
				var port=deep.shore(p,1.24,from,true,null,nearby_ports(c.id),hover_only,berth_free(c)) if g.porter else null
				if port!=null:
					destination=port.sea
					beach=port.land
				elif g.porter:destination=clear_water(destination,c,from)
			if destination==null or !place_free(destination,c.id):
				return _answer("Shallow or occupied water. Try another point.")
		if !hover_only:
			# Round the boats that lie on the way.
			route=way_round(from,destination,g.porter.moored(c.id)+g.porter.guests_at_sea()) if g.porter else deep.route(from,destination)
		var clear=deep.connected(from,destination) if hover_only else !route.is_empty()
		if !clear:
			return _answer("Water route cut off. Open the channel or choose a new shore.")
		# Mission 8 keeps the channel free while the fishing boats leave (kinds/bell.gd).
		if !c.team:
			var job=channel()
			if job and job.bars(from,route if !hover_only else PackedVector2Array([destination]) if job._in_lane(destination) else PackedVector2Array()):return _answer(job.CLOSED)
	return _answer("",destination,beach,route,is_land)

# Two baskets never hang in the same place, and none inside a tower.
# From the middle of a lookout to the middle of a balloon. At 2.5 the two still
# looked like one thing from the usual camera.
const TOWER_ROOM=3.3
func hangs_free(p,ignore):
	if !place_free(p,ignore,1.6) or spoken_for(p,ignore,2.):return false
	for t in g.climate.towers:
		if t.hp>.0 and t.p.distance_squared_to(p)<TOWER_ROOM*TOWER_ROOM:return false
	return true

# Another balloon of ours is on its way to this very place.
func spoken_for(p,ignore,room)->bool:
	var me=get_craft(ignore)
	if me==null or !g.tribes.led(me.team):return false
	for c in items:
		if c.id!=ignore and c.air and c.team==me.team and c.phase=="moving" and c.dst!=null and g.porter and g.porter.metres(c.dst,p)<room:return true
	return false

func airspace(p,ignore=0):
	if hangs_free(p,ignore):return p
	for j in range(1,30):
		var q=p+Vector2.from_angle(2.4*j)*(1.1+.14*j)
		if hangs_free(q,ignore) and deep.DOMAIN.has_point(Vector2i((q*2).round())):return q
	return p

func navigate(c,p,report=true,mode=""):
	if c and c.air and g.tribes.led(c.team) and c.phase!="moving" and g.mission and g.mission.becalmed(c):
		refusal="There's no wind. The balloon stays on the summit for now."
		if report:notify(c,refusal,true)
		return false
	# A hover answer is advisory. Recompute the route against the current
	# grid at command time, even if the pointer has not moved.
	if c and p is Vector2 and p.is_finite():p=passage.shore_point(c,p)
	var answer=route_preview(c,p,false,mode)
	refusal=answer.error
	if answer.error!="":
		if report:notify(c,answer.error,true)
		return false
	if c and !afloat(c):
		# Kept in the record of the craft, so a save in between keeps it too.
		c.queued=p
		if report:notify(c,"Destination set. She sails as soon as she floats.")
		return true
	var b=passage.boat(c)
	if b and b.returning and report:passage.stop(c)
	if answer.queued:
		if g.orders.busy and g.tribes.led(c.team):
			if c.phase=="unloading" and !c.passengers.is_empty():
				# Whoever is still aboard stays there.
				c.phase="boarding"
				c.boarding=maxf(c.boarding,c.delay)
				c.drop=null
				c.wait_until=g.elapsed+6.
			elif c.queued!=null and !c.passengers.is_empty():clear_line(c)
			else:_hurry(c)
		c.queued=p
		if report:notify(c,"Leaving in a moment." if c.waiting.is_empty() else "Leaving when those close by are aboard   /   Right-click again: leave now")
		return true
	var is_land=answer.is_land
	var route=answer.route
	var beach=answer.beach
	var destination=answer.destination
	c.erase("aside")
	c.target=p
	c.phase="moving"
	c.dst=destination
	c.route=route
	c.index=0
	c.dock=null
	c.loading=beach
	c.drop=p if is_land else null
	c.queued=null
	c.jam=0.
	if report:
		g.mixbus.spot("ropes" if c.air else "launchboat",c.p,.37,.73,c.id)
		if g.tribes.here(c.team):
			if !c.air:g.tribes.say(c.team,"sail")
			g.clickmark=p
			g.marking=1.25
		var word="Landing party on the way" if is_land and !c.passengers.is_empty() else ("Flying" if c.air else "Under sail")
		if c.air and !is_land and !c.passengers.is_empty():word="Flying, everyone stays aboard   /   U: land and get out"
		notify(c,word)
	return true
func unload():
	if g.orders.hold("unload"):return
	if g.get("journal_hook"):g.trace_intent("unload")
	for c in picked():_unload(c)

func _unload(c):
	c.erase("legs")
	c.mark=null
	passage.stop(c,true)
	if c.phase=="boarding":
		clear_line(c)
		c.queued=null
		c.phase="idle"
	if c.dock!=null and w.passable(c.dock):
		arrive(c,c.dock,c.dock)
		return
	if c.air:
		var q=w.nearest(c.p,15)
		if q!=null and navigate(c,q,false,"land"):
			g.mixbus.spot("ropes",c.p,.37,.73,c.id)
			notify(c,"Coming down. Everyone gets out." if !c.passengers.is_empty() else "Coming down.")
			return
	else:
		var p=deep.shore(c.p,15.,c.p,false,null,nearby_ports(c.id))
		if p and navigate(c,p.land):return
	notify(c,"Choose a reachable shore to land.",true)
func arrive(c,beach,destination):
	c.erase("shun")
	c.dock=beach
	c.loading=null
	c.target=null
	c.dst=null
	c.velocity=.0
	c.route=PackedVector2Array()
	c.index=0
	c.drop=destination
	c.phase="idle"
	c.moored=.0
	if beach!=null and !c.passengers.is_empty() and destination!=null:
		if !w.passable(beach):
			c.dock=null
			c.drop=null
			notify(c,"Landing blocked. Try another shore.",true)
			return
		c.phase="unloading"
		c.delay=.27
		c.group=[]
		c.trips+=1
	elif passage.pick_up(c):return
	elif beach!=null:notify(c,"Docked. Select people and right-click the craft.")
	elif c.air and !c.passengers.is_empty():
		if !(c.get("mark") is Array):notify(c,"Holding here with %s   /   U: land and get out"%manifest(c))
	else:notify(c,"Holding position.")
func embark(c,u):
	art.display(c)
	c.waiting.erase(u.id)
	c.passengers.append(u.id)
	passage.embark(c,u)
	u.transport=0
	u.ship=c.id
	art.costume(u,true)
	art.start_crossing(c,u)
	u.index=0
	u.route=PackedVector2Array()
	u.order=false
	u.delay=.0
	u.cast=.0
	u.target=-1
	u.speed=.0
	u.halo.visible=false
	u.p=c.p
	var held=g.chosen.has(u)
	g.chosen.erase(u)
	if held and g.tribes.here(c.team):
		if g.chosen.is_empty() and !current:select(c,false)
		elif !is_picked(c):gather(squad+[c.id])
	c.delay=.675 if !c.air else .77
	c.boarding=u.ride_span+.37
	g.mixbus.spot("board",c.p,.38,.37,c.id)
	rides[c.team]+=1
	if c.queued!=null and g.tribes.led(c.team) and !passage.boat(c):_hurry(c)
func depart(c):
	if !c.waiting.is_empty() or c.boarding>0.:return
	c.phase="idle"
	if c.passengers.is_empty() and passage.pick_up(c,true):return
	if c.queued!=null:
		var q=c.queued
		c.queued=null
		if !c.passengers.is_empty():navigate(c,q)
		else:
			passage.stop(c)
			notify(c,"No one made it aboard.",true)
	elif c.get("mark") is Array:pursue(c,true)
	elif !c.passengers.is_empty():
		if c.air:notify(c,manifest(c)+"   /   Right-click: fly there   /   U: get out",false)
		else:notify(c,"Aboard %d / %d   /   Right-click a beach to land the crew"%[c.passengers.size(),c.cap])
func boarding(c):
	if c.dock==null or !w.passable(c.dock) or g.elapsed>c.wait_until:
		var late=c.waiting.size()
		clear_line(c)
		if c.queued==null or c.passengers.is_empty():notify(c,"Boarding interrupted. Check the shore.",true)
		elif late:notify(c,"Leaving. %d stayed behind."%late)
	for id in c.waiting.duplicate():
		var u=g.by_id(id)
		if u==null:
			c.waiting.erase(id)
			continue
		if u.air>0 or u.stun>0:continue
		# Keep the reserved berth while the navigator completes her gesture.
		if u==g.leader and u.cast>.0:continue
		var dist=u.p.distance_squared_to(c.dock)
		var ready=dist<.11 or (dist<.61 and u.index>=u.route.size())
		var aligned=c.air or (c.hatch>=.995 and c.reef>=.954 and absf(angle_difference(c.heading,dock_angle(c)))<.081)
		if ready and aligned and c.delay<=.0 and (!c.air or c.alt-w.altitude(c.p)<.18):
			embark(c,u)
			break
		if u.index>=u.route.size() and u.p.distance_squared_to(c.dock)>=.61:
			if !g.order(u,c.dock,true):release(u)
	depart(c)
func ashore(c,u,p,goal=null,escape=false):
	art.display(c)
	c.passengers.erase(u.id)
	basket.leave(c,u)
	u.ship=0
	art.costume(u,false)
	u.transport=0
	u.p=p
	u.goal=p
	u.index=0
	u.order=false
	u.route=PackedVector2Array()
	art.start_landing(c,u,escape)
	u.ferry_slot=-1
	u.anchor=p
	u.rev=w.revision
	g.combat.unpin(u)
	var arrival=passage.land(c,u,p,escape)
	if goal!=null:
		var i=arrival%20 if arrival>=0 else c.group.size()
		var radial=Vector2.from_angle(2.4*i)*((1.83+.072*i) if g.gates.any(func(s):return goal.distance_to(s.p)<3.2) else .63*sqrt(i+.1))
		var to=passage.gathering_place(goal,arrival)+radial
		if w.altitude(to)<.13 or !g.order(u,to,u.role=="hand"):g.order(u,goal,u.role=="hand")
		if u.role=="hand":
			u.auto_work=arrival>=0 and (goal.distance_to(w.profile.landing)<3. or goal.distance_to(w.REACH)<1.2)
			if u.auto_work:u.next_job=.5+u.p.distance_to(u.goal)
	c.group.append(u.id)
func unloading(c):
	if c.dock==null or !w.passable(c.dock):
		c.phase="idle"
		c.dock=null
		notify(c,"Beach lost. The remaining crew stayed aboard.",true)
		return
	if c.boarding>0. or c.delay>0. or (c.air and c.alt>w.altitude(c.p)+.17):return
	if !c.air and c.passengers.size() and (c.hatch<.995 or c.reef<.954 or absf(angle_difference(c.heading,dock_angle(c)))>=.081):return
	if c.passengers.is_empty():
		landings[c.team]+=1
		c.phase="idle"
		var destination=c.drop
		c.drop=null
		if g.tribes.here(c.team) and is_picked(c):
			# From here on the people are selected, beside whatever else was.
			var party=g.chosen.duplicate()
			for id in c.group:
				var u=g.by_id(id)
				if u!=null and !u.ship and !party.has(u):party.append(u)
			g.chosen=party
			unpick(c)
		if g.tribes.here(c.team):g.tribes.say(c.team,"touchdown" if c.air else "landed")
		notify(c,("Landed   /   %d on foot" if c.air else "Disembarked   /   %d ashore")%c.group.size())
		g.mixbus.spot("land",c.p,.48,.61,c.id)
		if c.queued!=null:
			passage.stop(c)
			navigate(c,c.queued)
		else:passage.return_for_more(c,destination)
		return
	var u=g.by_id(c.passengers[-1])
	if u==null:c.passengers.pop_back();return
	var p=c.dock
	if c.air:p=w.nearest(c.p+Vector2.from_angle(u.ferry_slot*PI*.5+PI*.25)*.85,3)
	if p==null:p=c.dock
	ashore(c,u,p,c.drop)
	c.delay=.73 if c.passengers.size() else u.ride_span+.36
	g.mixbus.spot("board",p,.38,.52,c.id)
func reroute(c):
	if c.air:
		if c.phase=="moving" and c.loading!=null and !dry(c.loading,c.id):
			if !navigate(c,c.target,false,"land"):
				c.loading=null
				c.drop=null
				notify(c,"Landing zone lost. The balloon will hover.",true)
		if c.dock!=null and !w.passable(c.dock):c.dock=null
		return
	if !deep.open(c.p):
		var q=deep.nearby(c.p,2.52)
		if q==null:
			clear_line(c)
			passage.stop(c)
			c.erase("aside")
			c.phase="beached"
			c.velocity=.0
			c.dock=w.nearest(c.p,5)
			c.queued=null
			notify(c,"Skiff aground. U lands the crew. Sink the shoal to refloat.",true)
			return
		c.p=q
		diverted+=1
	if c.has("aside"):
		if c.phase=="moving":c.erase("aside")
		elif !c.aside.there:go_back(c)
	if c.phase=="beached":
		c.phase="idle"
		c.dock=null
		c.target=null
		notify(c,"Skiff afloat again.")
		return
	if c.phase=="moving":
		if c.target==null or !navigate(c,c.target,false):
			passage.stop(c)
			c.phase="idle"
			c.velocity=.0
			c.target=null
			c.dst=null
			notify(c,"Channel closed. Crew safe. Choose a new route.",true)
		else:diverted+=1
	elif c.dock!=null and (!w.passable(c.dock) or c.p.distance_to(c.dock)>2.66):
		c.dock=null
		clear_line(c)
		c.phase="idle"
		passage.stop(c)
		notify(c,"Shore changed. Find a new berth.",true)
func travel(c,dt):
	if c.route.size()<=c.index or run_on(c,dt):arrive(c,c.loading,c.drop)

# One step along her way. True when she is at the end of it.
func run_on(c,dt)->bool:
	var was=[c.p,c.heading]
	if c.index==0:
		# Her way begins where she is.
		c.route=PackedVector2Array([c.p])+c.route
		c.index=1
	var q=carrot(c)
	var distance=c.p.distance_to(c.route[c.index])
	var aim=-(q-c.p).angle() if c.p.distance_to(q)>.01 else c.heading
	# On the last lengths she comes round to the way she will lie, clear of her neighbours.
	if !c.air and c.loading!=null and c.index==c.route.size()-1 and distance<4.6:
		aim=lerp_angle(aim,PI*.5-(c.loading-c.route[c.index]).angle(),1.-smoothstep(1.4,4.6,distance))
	var error=angle_difference(c.heading,aim)
	# Close beside another hull she pushes off first and turns when there is room.
	var tight:float=c.get("tight",.0)
	helm(c,aim,dt,HELM[c.kind][0]*(1.-.8*tight))
	c.bank=move_toward(c.bank,clampf(error,-.27,.27),dt*.6)
	var speed=TYPE[c.kind].speed*c.get("swift",1.)*c.get("ease",1.)*clampf(1.48-absf(error),.4*tight,1.)
	if c.air and c.alt<maxf(w.altitude(c.p)+.91,1.89):speed=.0
	if !c.air and !w.edits.is_empty() and w.altitude(c.p.move_toward(q,.71))>-.14:speed=.0
	# Course on a bank: slower until she has come round.
	if !c.air and distance>1. and !deep.open(c.p+Vector2.from_angle(c.get("course",-c.heading))*.8):speed*=.45
	if c.index==c.route.size()-1:speed*=clampf(distance*1.6,.23,1.)
	c.velocity=move_toward(c.velocity,speed,dt*(1.59 if c.air else 6. if c.get("halt",false) else 2.37))
	go(c,q,distance,dt)
	if c.index==c.route.size()-1 and c.p.distance_squared_to(q)<.00025:c.p=q
	if !c.air and into(c,c.p,c.heading,was[0],was[1]):
		c.p=was[0]
		c.velocity=move_toward(c.velocity,.0,dt*8.)
		c.drift=float(c.get("drift",.0))*.6
	# A hand's breadth from her berth and no way nearer: there she lies.
	if c.index==c.route.size()-1 and (c.p==c.route[c.index] or c.get("held",0)>=PATIENCE and c.p.distance_to(c.route[c.index])<.6):
		c.index+=1
		return true
	return false

# --- how a craft turns, and how hulls keep apart --------------------------------
# Under way she cannot leap sideways: a new order bends her way. On the last metre,
# and from a standstill, she goes straight there.
func go(c,q:Vector2,distance:float,dt:float):
	var way=(q-c.p).angle()
	var course:float=c.get("course",way)
	var turn:float
	if c.velocity<.25 or distance<1. and c.index==c.route.size()-1:turn=9.
	else:turn=3. if c.air or deep.open(c.p+Vector2.from_angle(course)*1.5) else 5. if deep.open(c.p+Vector2.from_angle(course)*.9) else 7.
	# A metre is more of the chart far north: the bend is measured as it is seen.
	var k:float=1. if c.air else maxf(cos(c.p.y/w.R),.2)
	course=_bend(course,way,dt*turn,k)
	c.course=course
	# With her way behind her she slows down for the bend, not all at once.
	var grip:float=move_toward(float(c.get("grip",1.)),maxf(.25,cos(angle_difference(course,way))),dt*4.)
	c.grip=grip
	if absf(angle_difference(course,way))>.001:
		for hard in [0.,5.,8.]:
			course=_bend(course,way,dt*hard,k)
			c.course=course
			var p=c.p+Vector2.from_angle(course)*c.velocity*grip*dt
			if (c.air or deep.open(p)) and c.p.distance_to(q)>.12:
				c.p=p
				return
		# A bank on the bow and her way behind her: she loses her way first, then turns.
		if !c.air and c.velocity>.7 and absf(angle_difference(course,way))>.05:
			c.velocity=move_toward(c.velocity,.0,dt*10.)
			c.drift=float(c.get("drift",.0))*.6
			return
	c.p=c.p.move_toward(q,c.velocity*dt)

func _bend(from:float,to:float,most:float,k:float)->float:
	if k==1.:return rotate_toward(from,to,most)
	var a=rotate_toward((Vector2.from_angle(from)*Vector2(k,1.)).angle(),(Vector2.from_angle(to)*Vector2(k,1.)).angle(),most)
	return (Vector2.from_angle(a)*Vector2(1./k,1.)).angle()

const HELM={"skiff":[1.74,3.2],"airship":[1.31,2.2]}   # most radians a second, and how fast that comes and goes
const CARROT=.8       # she steers for a point this far along her way: corners become bends
const ROOM=1.3        # metres between the middle lines of two hulls, as at a berth
const LOOK=2.2        # and she looks this many seconds ahead for it
const AWAY=9.         # metres of her way that have to be clear of lying boats
const PATIENCE=40     # ticks she lies still for another before one of the two makes way
const CLEAR=.82       # no step and no turn brings two middle lines nearer than this: a hull is .8 wide
const LAST=1000       # ticks without any way out: then she goes through. No drill needs it.
var forced=0          # how often that was
var near_by={}        # craft id -> the hulls about her in this tick

# A turn begins and ends softly and never swings past the mark.
func helm(c,aim:float,dt:float,most:float):
	var error:float=angle_difference(c.heading,aim)
	var pace:float=HELM[c.kind][1]
	var spin:float=move_toward(float(c.get("spin",.0)),signf(error)*minf(most,sqrt(1.5*pace*absf(error))),pace*dt)
	if absf(spin)<.1 and spin*error>=.0 and absf(spin*dt)>=absf(error):
		if into(c,c.p,c.heading+error,c.p,c.heading):return
		c.heading+=error
		c.spin=.0
		return
	# She stops turning before she comes into another hull.
	if !c.air and into(c,c.p,c.heading+spin*dt+spin*absf(spin)/pace*.5,c.p,c.heading,CLEAR+minf(absf(spin),.45)):
		spin=move_toward(float(c.get("spin",.0)),.0,pace*dt*1.8)
		if into(c,c.p,c.heading+spin*dt,c.p,c.heading):spin=.0
	c.heading+=spin*dt
	c.spin=spin

# The point she steers for: CARROT ahead of where she is on her way, farther when she
# had to leave it, so that she comes back to it slowly.
func carrot(c)->Vector2:
	var last:int=c.route.size()-1
	var on=_on_leg(c)
	while c.index<last and (on.distance_squared_to(c.route[c.index])<.0025 or c.p.distance_squared_to(c.route[last])<.36):
		c.index+=1
		on=_on_leg(c)
	var near:float=CARROT
	# Not over the corner of a bank.
	if !c.air:
		var to=on.move_toward(c.route[c.index],CARROT)
		if !deep.open(c.p.lerp(to,.5)) or !deep.open(c.p.lerp(to,.8)):near=.45
	var left=maxf(near,c.p.distance_to(on)*(4. if absf(c.get("drift",.0))<.1 else 12.))
	for i in range(c.index,last+1):
		var leg:float=on.distance_to(c.route[i])
		if left<leg:return on.move_toward(c.route[i],left)
		left-=leg
		on=c.route[i]
	return on

func _on_leg(c)->Vector2:
	return Geometry2D.get_closest_point_to_segment(c.p,c.route[c.index-1],c.route[c.index])

# Balloons of one tribe that come too close in the air drift gently apart. One that
# stands on the ground, or is about to, stays where it is.
func baskets_apart(dt):
	var up=items.filter(func(c):return c.air and c.hp>.0 and g.tribes.led(c.team) and c.dock==null and c.phase in ["idle","moving"])
	if up.size()<2 or !g.porter:return
	for i in up.size():
		for j in range(i+1,up.size()):
			var a=up[i]
			var b=up[j]
			if a.team!=b.team or a.phase=="idle" and b.phase=="idle" and g.porter.metres(a.p,b.p)>1.5:continue
			var gap:float=g.porter.metres(a.p,b.p)
			if gap>=2.1:continue
			# Firm enough that two courses that cross pass beside each other.
			var push=minf((2.1-gap)*2.5,1.7)*dt
			_sidestep(a,b,push if a.phase!=b.phase else push*.5)
			_sidestep(b,a,push if a.phase!=b.phase else push*.5)

# One balloon out of the way of another. Under way she goes round, never back: a push
# against her course could hold her there for ever. At her goal she is left alone.
func _sidestep(c,o,push):
	if c.phase=="idle" and o.phase!="idle":return
	var off:Vector2=c.p-o.p
	if off.length_squared()<.0004:off=Vector2.from_angle((c.id if c.id<o.id else c.id+1)*2.4)
	if c.phase=="moving" and c.velocity>.3:
		if c.dst!=null and c.p.distance_to(c.dst)<1.2:return
		var side=Vector2.from_angle(c.get("course",-c.heading)).orthogonal()
		off=side*(1. if side.dot(off)>=.0 else -1.)
	c.p+=off.normalized()*push

# Every tick: a moving hull slides aside for one that is in her way or lets it go
# first. A lying boat moves only when there is no way past her. Same steps at every
# picture rate.
func keep_apart(dt):
	baskets_apart(dt)
	var rows=[]
	var sailing=false
	for c in items:
		if c.air or c.hp<=.0:continue
		var going:bool=(c.phase=="moving" or c.has("aside")) and afloat(c) and !(c.has("aside") and c.aside.there)
		# One that cannot come round to her berth needs room as well.
		var askew:bool=!going and c.phase!="moving" and !c.has("aside") and c.dock!=null and afloat(c) and absf(angle_difference(c.heading,dock_angle(c)))>.02
		if going or askew:sailing=true
		if askew:c.held=c.get("held",0)+1 if absf(c.get("spin",.0))<.05 else 0
		rows.append([c.p,c.heading if going or c.dock==null else dock_angle(c),c,going])
	if !sailing:return
	if g.porter:
		for o in g.porter.guests_at_sea():rows.append([o[0],o[1],null,false])
	for row in rows:
		if !row[3]:
			var c=row[2]
			if c and c.phase!="moving" and !c.has("aside") and c.get("held",0)>=PATIENCE:
				if c.dock==null or absf(angle_difference(c.heading,dock_angle(c)))<=.02:c.held=0
				elif c.held%20==0 and !pole_on(c):_settle_way(c,rows)
				if c.held>LAST:_go_through(c)
			continue
		var c=row[2]
		var bow=Vector2.from_angle(-c.heading)
		var side=Vector2(-bow.y,bow.x)
		var flat=Vector2(cos(c.p.y/w.R),1.)
		var shift=.0
		var ease0=1.
		var tight=.0
		var closed=[false,false]
		var wait:int=c.get("held",0)
		# Somebody is in her way and stays there: one of the two makes way.
		if c.velocity>(.1 if c.has("aside") else .35) or c.has("aside") and c.aside.there:wait=maxi(0,wait-3)
		else:wait+=1
		c.held=wait
		# Round and round in front of her berth: she is poled in.
		c.close=c.get("close",0)+1 if c.dst!=null and !c.has("aside") and c.p.distance_to(c.dst)<5. else 0
		if c.close==240:
			c.close=0
			pole_on(c)
		if c.has("aside"):
			# Nor there: from here she looks again.
			if wait>=PATIENCE and wait%20==0:
				if c.phase=="moving":resume(c)
				else:
					go_back(c)
					if wait>300 and c.has("aside"):c.aside.there=true
		elif wait>=PATIENCE and wait%20==0:_settle_way(c,rows)
		if wait>LAST:_go_through(c)
		if c.has("aside"):
			c.halt=false
			c.drift=move_toward(float(c.get("drift",.0)),.0,dt*5.)
			_slide(c,side/flat*c.drift*dt)
			continue
		var stop=false
		# Her own berth or mark was free when it was given to her: there nothing keeps her off.
		var goal=c.aside.spot if c.has("aside") else c.dst
		var home:bool=goal!=null and c.p.distance_to(goal)<2.4
		for o in rows:
			if is_same(o,row):continue
			var off:Vector2=(o[0]-c.p)*flat
			if off.length_squared()>196.:continue
			var ahead=off.dot(bow)
			var hers=Vector2.from_angle(-o[1])
			var gap:float=g.porter.abreast(c.p,c.heading,o[0],o[1])
			# When they are nearest, if both go on like this.
			var mine:Vector2=Vector2.from_angle(c.get("course",-c.heading))*maxf(c.velocity,1.1)
			var other:Vector2=Vector2.from_angle(o[2].get("course",-o[1]))*o[2].velocity if o[3] else Vector2.ZERO
			var pace=mine-other
			pace*=flat
			var when=clampf(off.dot(pace)/maxf(pace.length_squared(),.01),.0,LOOK)
			if gap>ROOM and (off-pace*when).length()>ROOM+3.4:continue
			var soon:float=INF
			for part in [.5,1.]:soon=minf(soon,g.porter.abreast(c.p+mine*when*part,c.heading,o[0]+other*when*part,o[1]))
			var near=1.-minf(gap,soon)/ROOM
			var next:float=g.porter.abreast(c.p+mine*.55,c.heading,o[0]+other*.55,o[1])
			if next<(1. if wait<PATIENCE else .7) and next<gap-.01 and off.dot(mine)>.0 and (o[3] or !home):stop=true
			# Never pushed onto one by another.
			var beside=off.dot(side)
			if gap<(ROOM-.2 if o[3] else ROOM+.6) and absf(beside)>.2 and (!o[3] or absf(ahead)<2.2):closed[0 if beside<.0 else 1]=true
			if !o[3] and near>.3 and ahead>.0 and !home:ease0=minf(ease0,.4)
			if ahead<3. and gap<2.2:tight=maxf(tight,clampf(2.2-gap,.0,1.))
			if near<=.0:continue
			# Of two that sail, the one that sees the other before her gives way.
			var back=-off.dot(hers)
			var yields:bool=!o[3] or ahead>back+.3 or absf(ahead-back)<=.3 and c.id>o[2].id
			var lat=off.dot(side)
			var head_on:bool=o[3] and bow.dot(hers)<-.5
			if head_on:
				# Both measure it on the same line, so both come to the same answer.
				var line=(bow-hers).normalized()
				lat=off.dot(Vector2(-line.y,line.x))
			# Head on, both keep to the same own side.
			# One that has stopped does not get out of the way any more.
			if o[3] and o[2].velocity<.6:yields=true
			shift+=(-signf(lat) if absf(lat)>.3 or !head_on else 1.)*minf(near*1.7,1.)*(1. if yields or head_on else .45)
			if yields and o[3] and ahead>-.8 and o[2].velocity>.3:ease0=minf(ease0,.08 if minf(gap,soon)<ROOM*.75 and !head_on or gap<ROOM*.5 else .5)
		if (g.tick_count+c.id*7)%20==0 and !c.has("aside"):around(c)
		c.tight=move_toward(float(c.get("tight",.0)),tight,dt*2.)
		# Past a hull at arm's length she goes slowly.
		if wait>=PATIENCE:c.care=g.tick_count+100
		if g.tick_count<c.get("care",0):ease0=minf(ease0,.35)
		if stop:ease0=.0
		c.halt=stop
		c.ease=move_toward(float(c.get("ease",1.)),ease0,dt*(8. if stop else 2.4))
		var room=clampf(c.p.distance_to(goal)*.8-.9,.0,1.) if goal!=null else 1.
		if closed[0 if shift<.0 else 1]:shift=.0
		# Not onto a bank: there she only slows down.
		if shift!=.0 and !deep.open(c.p+side*signf(shift)*.6):shift=.0
		c.drift=move_toward(float(c.get("drift",.0)),clampf(shift,-1.,1.)*1.3*maxf(1.,c.velocity/2.2)*room,dt*3.)
		if c.drift==.0:continue
		# She slows down sideways before a bank or a hull, not at it.
		var brake=c.p+side/flat*signf(c.drift)*(c.drift*c.drift/10.+absf(c.drift)*.1)
		if !deep.open(brake) or into(c,brake,c.heading,c.p,c.heading):c.drift=move_toward(c.drift,.0,dt*8.)
		_slide(c,side/flat*c.drift*dt)

func _slide(c,by:Vector2):
	var q=c.p+by
	if deep.open(q) and !into(c,q,c.heading,c.p,c.heading):c.p=q
	else:c.drift=.0

# Round the boats that lie there, but not round the whole island for one of them.
func way_round(a,b,hulls)->PackedVector2Array:
	var straight:PackedVector2Array=deep.route(a,b)
	if straight.is_empty() or hulls.is_empty():return straight
	for room in [1.5,1.1]:
		var way:PackedVector2Array=g.porter.passage(a,b,hulls,room)
		if metres_of(way)<metres_of(straight)*1.3+7.:return way
	return straight

static func metres_of(way:PackedVector2Array)->float:
	var sum0=.0
	for i in range(1,way.size()):sum0+=way[i-1].distance_to(way[i])
	return sum0

# A boat that came to lie on her way after she left: she takes another way round it.
func around(c):
	if !g.porter or c.dst==null or g.tick_count<c.get("again",0) or c.index>=c.route.size():return
	var hulls=lying(c)
	var p=c.p
	var left=AWAY
	for i in range(c.index,c.route.size()):
		while left>.0 and p!=c.route[i]:
			var step0=minf(.5,left)
			var q=p.move_toward(c.route[i],step0)
			var h=-(c.route[i]-p).angle()
			left-=step0
			p=q
			if p.distance_to(c.dst)<1.2 or p.distance_to(c.p)<.6:continue
			if g.porter.clear_of(hulls,p,h,1.):continue
			c.again=g.tick_count+80
			var way=way_round(c.p,c.dst,hulls)
			if way.is_empty():return
			if through(way,hulls)!=null:
				# No way past them: the one in her way makes room, or she goes the long way.
				var o=through(PackedVector2Array([c.p])+c.route.slice(c.index),hulls)
				if o!=null and o.size()>2 and make_room(o[2],c):return
				var far:PackedVector2Array=g.porter.passage(c.p,c.dst,hulls,1.1)
				if through(far,hulls)!=null:return
				way=far
			c.route=way
			c.index=0
			return
		if left<=.0:return

# Hulls that lie still now, with their craft.
func lying(c)->Array:
	var hulls=g.porter.guests_at_sea()
	for o in items:
		if o==c or o.air or o.hp<=.0:continue
		if o.has("aside"):
			if o.aside.there:hulls.append([o.p,o.heading,o])
		elif o.dst==null or o.p.distance_squared_to(o.dst)<4.:hulls.append([o.p,dock_angle(o),o])
	return hulls

# The first hull this way goes through, or null.
func through(way,hulls)->Variant:
	for i in range(1,way.size()):
		var n=maxi(1,ceili(way[i-1].distance_to(way[i])*2.))
		var h=-(way[i]-way[i-1]).angle()
		for k in range(1,n+1):
			var p=way[i-1].lerp(way[i],float(k)/n)
			if p.distance_to(way[0])<1. or p.distance_to(way[-1])<1.:continue
			for o in hulls:
				if o[0].distance_squared_to(p)<64. and g.porter.abreast(p,h,o[0],o[1])<CLEAR:return o
	return null

# Would she come into another hull there, or farther into one she is in already?
func into(c,p,h,p0,h0,room=CLEAR)->bool:
	if !g.porter or g.tick_count<c.get("ghost",0):return false
	for o in near_by.get(c.id,[]):
		var at:Vector2=o[2].p if o[2] else o[0]
		var way:float=o[2].heading if o[2] else o[1]
		var gap:float=g.porter.abreast(p,h,at,way)
		# One that is turning gets room to end her turn.
		var need:float=room+minf(absf(o[2].get("spin",.0))*.7,.45) if o[2] and p!=p0 else room
		if o[2]==null:need+=o[3]
		if gap<need and gap<g.porter.abreast(p0,h0,at,way)-.00001:return true
	return false

func channel():
	var job=g.mission.scene_job() if g.mission and g.mission.get("index")==7 else null
	return job if job and job.has_method("bars") else null

func look_about():
	near_by.clear()
	if !g.porter:return
	# More water than usual to some boats of the story, in the order of guests_at_sea.
	var job=channel()
	var wide=job.room() if job else []
	var guests=g.porter.guests_at_sea()
	for c in items:
		if c.air:continue
		var rows=[]
		for o in items:
			if o!=c and !o.air and o.hp>.0 and afloat(o) and g.porter.metres(c.p,o.p)<6.:rows.append([o.p,o.heading,o])
		for i in guests.size():
			var o=guests[i]
			if g.porter.metres(c.p,o[0])<7.:rows.append([o[0],o[1],null,wide[i] if i<wide.size() else .0])
		if !rows.is_empty():near_by[c.id]=rows

# --- making way -------------------------------------------------------------------
# Who lies in a strait, or meets another in one, goes into open water beside it, lets
# the other pass and then goes on, or back to its berth. c.aside:
#   by     who has to pass        home   where she lay
#   route, index, spot            her way there and the place
#   there  she waits              back   she is on her way back to her berth
func _go_through(c):
	c.ghost=g.tick_count+160
	c.held=0
	forced+=1

func _settle_way(c,rows):
	# In front of her berth: turned in open water she comes in between the others.
	if c.dst!=null and c.p.distance_to(c.dst)<5. and !c.has("aside") and pole_on(c):return
	var near=[]
	for o in rows:
		if o[2]==c:continue
		var gap:float=g.porter.abreast(c.p,c.heading,o[0],o[1])
		if gap<2.4:near.append([gap,o])
	near.sort_custom(func(a,b):return a[0]<b[0])
	for row in near:
		var o=row[1][2]
		if o==null:continue
		if row[1][3]:
			# Whoever has the shorter way out of it.
			var a=side_water(c,o) if _can_shift(c) else PackedVector2Array()
			var b=side_water(o,c) if _can_shift(o) else PackedVector2Array()
			if a.is_empty() and b.is_empty():continue
			if b.is_empty() or !a.is_empty() and metres_of(a)<=metres_of(b):_step_aside(c,o,a)
			else:_step_aside(o,c,b)
			c.held=0
			return
		elif make_room(o,c):
			c.held=0
			return
	if near.is_empty() or pole_on(c) or c.dst==null:return
	var hulls=lying(c)
	var far:PackedVector2Array=g.porter.passage(c.p,c.dst,hulls,1.1)
	if !far.is_empty() and through(far,hulls)==null:
		c.route=far
		c.index=0

func _can_shift(c)->bool:
	if c.air or c.hp<=.0 or !afloat(c) or c.phase not in ["idle","moving"] or !c.waiting.is_empty() or c.boarding>.0:return false
	# One that waits already, but still not out of the way, may go once more.
	if c.has("aside") and (!c.aside.there and !c.aside.back or !c.aside.by):return false
	return g.tick_count>=c.get("rest",0)

func _step_aside(c,by,way):
	var now={"by":by.id,"route":way,"index":0,"spot":way[-1],"there":false,"back":false}
	if c.has("aside"):c.aside.merge(now,true)
	else:
		now.merge({"home":c.p,"until":g.tick_count+1200})
		c.aside=now

func make_room(c,by)->bool:
	if !_can_shift(c):return false
	var way=side_water(c,by)
	if way.is_empty():return false
	_step_aside(c,by,way)
	return true

# Nobody can make room: she is poled on past them, or to where she has room to turn.
func pole_on(c)->bool:
	if g.tick_count<c.get("poled",0):return false
	var hulls=g.porter.guests_at_sea()
	for b in items:
		if b!=c and !b.air and b.hp>.0 and afloat(b):hulls.append([b.p,b.heading])
	var marks=[]
	var berth:bool=c.phase!="moving" or c.dst!=null and c.p.distance_to(c.dst)<5.
	if !berth:
		var on:Vector2=c.p
		var gone=.0
		for i in range(maxi(1,c.index),c.route.size()):
			while gone<14. and on!=c.route[i]:
				on=on.move_toward(c.route[i],.5)
				gone+=.5
				if gone>2.5:marks.append(on)
		if marks.is_empty():return false
	var room:float=g.porter.KEEL+CLEAR
	# Best a place on her way with room to turn, else on along it, else back to open water,
	# to come again with her bow the right way round.
	var past:Array=marks.slice(5)
	var way=feel_way(c,func(p):
		var wide=INF
		for o in hulls:wide=minf(wide,_to_line(p,o[0],o[1])-room)
		if wide>.0 and (berth or marks.any(func(m):return m.distance_squared_to(p)<.5)):return 0 if wide>.3 else 1
		if past.any(func(m):return m.distance_squared_to(p)<.3):return 2
		return 3 if wide>.3 else -1,1000)
	if way.is_empty():return false
	c.poled=g.tick_count+250
	c.aside={"by":0,"home":c.dst if berth and c.phase=="moving" else c.p,"route":way,"index":0,"spot":way[-1],"there":false,"back":false,"until":0,"berth":berth}
	c.held=0
	return true

# How she lies at her berth.
func _berthed(c)->float:
	if c.phase=="moving" and c.loading!=null:return PI*.5-(c.loading-c.dst).angle()
	return dock_angle(c)

# Her next twenty metres.
func _ahead(b)->PackedVector2Array:
	var way=PackedVector2Array([b.p])
	var all:PackedVector2Array=b.aside.route if b.has("aside") else b.route if b.phase=="moving" else way
	var left=20.
	for i in range(b.aside.index if b.has("aside") else b.index if b.phase=="moving" else 1,all.size()):
		way.append(all[i])
		left-=way[-2].distance_to(all[i])
		if left<.0:break
	return way

# The nearest water where she is in nobody's way. She keeps her bow as it is and is
# poled there sideways: turning takes room that a strait does not have.
func side_water(c,by)->PackedVector2Array:
	var ways=[]
	var berths=g.porter.guests_at_sea()
	for b in items:
		if b==c or b.air or b.hp<=.0:continue
		if b.has("aside"):berths.append([b.aside.home,dock_angle(b)])
		if b.phase=="moving" or b.has("aside"):
			ways.append(_ahead(b))
			if b.dst!=null and b.loading!=null:berths.append([b.dst,PI*.5-(b.loading-b.dst).angle()])
	var only=[_ahead(by)]
	var h:float=c.heading
	# Best out of everybody's way with room for the other to turn, else at least out of his.
	var good=func(p):
		var room=_to_line(by.p,p,h)
		if room<1.5 or !g.porter.clear_of(berths,p,h,1.) or !_off_ways(p,h,only):return -1
		return 2 if room<2.5 else 0 if room>2.75 and _off_ways(p,h,ways) else 1
	# She is not in his way as it is: moving her helps him only when nothing else did.
	if by.get("held",0)<PATIENCE*3 and good.call(c.p) in [0,1]:return PackedVector2Array()
	return feel_way(c,good,900)

# Cell by cell through open water, with her bow as it is, to the nearest that will do.
# good: 0 the best there is, 1 and more only when there is no better, -1 not there.
func feel_way(c,good:Callable,most:int)->PackedVector2Array:
	var hulls=g.porter.guests_at_sea()
	var job=channel()
	var wide=job.room() if job else []
	for b in items:
		if b!=c and !b.air and b.hp>.0 and afloat(b) and g.porter.metres(b.p,c.p)<24.:hulls.append([b.p,b.heading])
	var from=Vector2i((c.p*2).round())
	var gap0=hulls.map(func(o):return g.porter.abreast(c.p,c.heading,o[0],o[1])-.02)
	for i in mini(wide.size(),hulls.size()):gap0[i]-=wide[i]
	var came={from:from}
	var edge=[from]
	var next=0
	var second=null
	var rank=9
	while next<edge.size() and next<most:
		var k:Vector2i=edge[next]
		next+=1
		if k!=from:
			var fits:int=good.call(Vector2(k)*.5)
			if fits>=0 and fits<rank:
				rank=fits
				second=k
				if rank==0:break
		for d in [Vector2i(1,0),Vector2i(0,1),Vector2i(-1,0),Vector2i(0,-1),Vector2i(1,1),Vector2i(-1,1),Vector2i(-1,-1),Vector2i(1,-1)]:
			var n:Vector2i=k+d
			if came.has(n) or !deep.DOMAIN.has_point(n) or deep.wet.is_point_solid(n):continue
			if d.x and d.y and (deep.wet.is_point_solid(k+Vector2i(d.x,0)) or deep.wet.is_point_solid(k+Vector2i(0,d.y))):continue
			came[n]=k
			var q=Vector2(n)*.5
			var free=true
			for i in hulls.size():
				var gap:float=g.porter.abreast(q,c.heading,hulls[i][0],hulls[i][1])
				var more:float=wide[i] if i<wide.size() else .0
				gap-=more
				if gap<CLEAR+.3:gap=minf(gap,g.porter.abreast((q+Vector2(k)*.5)*.5,c.heading,hulls[i][0],hulls[i][1])-more)
				if gap<CLEAR+.03 and gap<gap0[i]:
					free=false
					break
			if free:edge.append(n)
	var way=PackedVector2Array()
	if second==null:return way
	while second!=from:
		way.append(Vector2(second)*.5)
		second=came[second]
	way.reverse()
	return way

func _to_line(p,at,h)->float:
	var o:Vector2=(p-at)*Vector2(cos(at.y/w.R),1.)
	var axis=Vector2.from_angle(-h)*g.porter.KEEL
	return Geometry2D.get_closest_point_to_segment(o,-axis,axis).distance_to(o)

func _off_ways(p,h,ways)->bool:
	var flat=Vector2(cos(p.y/w.R),1.)
	var axis=Vector2.from_angle(-h)*g.porter.KEEL
	for way in ways:
		for i in range(1,way.size()):
			var a:Vector2=(way[i-1]-p)*flat
			var b:Vector2=(way[i]-p)*flat
			var near=Geometry2D.get_closest_points_between_segments(-axis,axis,a,b)
			if near[0].distance_to(near[1])<1.5:return false
	return true

func make_way(c,dt):
	var a=c.aside
	c.bank=move_toward(c.bank,.0,.68*dt)
	var turns:bool=a.there and !a.back and a.get("berth",c.phase!="moving") and absf(angle_difference(c.heading,_berthed(c)))>.005 and !_tight(c)
	if turns and a.get("turn",0)<240:
		a.turn=a.get("turn",0)+1
		helm(c,_berthed(c),dt,1.2)
		return
	c.spin=move_toward(float(c.get("spin",.0)),.0,HELM.skiff[1]*dt)
	if !into(c,c.p,c.heading+c.spin*dt,c.p,c.heading):c.heading+=c.spin*dt
	if !a.there:
		a.there=_pole(c,a,dt)
		return
	if a.back:
		c.erase("aside")
		c.rest=g.tick_count+80
		if c.phase=="moving":
			c.route=PackedVector2Array([c.dst])
			c.index=0
	elif c.phase not in ["boarding","unloading"] and g.tick_count<a.until and _needs(get_craft(a.by),c):return
	elif c.phase=="moving" and !a.get("berth",false):resume(c)
	elif (g.tick_count+c.id)%10==0:go_back(c)

# No room to turn all the way round where she is.
func _tight(c)->bool:
	return near_by.get(c.id,[]).any(func(o):return _to_line(c.p,o[2].p if o[2] else o[0],o[2].heading if o[2] else o[1])<g.porter.KEEL+CLEAR)

func _pole(c,a,dt)->bool:
	var was:Vector2=c.p
	var kept=[c.route,c.index]
	c.route=a.route
	c.index=a.index
	if c.index==0:
		c.route=PackedVector2Array([c.p])+c.route
		c.index=1
	var q=carrot(c)
	if c.get("held",0)>15:q=c.route[c.index]
	var left:float=c.p.distance_to(c.route[-1])
	c.velocity=move_toward(c.velocity,clampf(left*1.2,.2,1.8),dt*1.8)
	go(c,q,left if c.index==c.route.size()-1 else 9.,dt)
	if into(c,c.p,c.heading,was,c.heading):
		c.p=was
		c.velocity=move_toward(c.velocity,.0,dt*8.)
	var there:bool=c.p.distance_squared_to(c.route[-1])<.0004
	if there:
		c.p=c.route[-1]
		c.velocity=.0
	a.route=c.route
	a.index=c.index
	c.route=kept[0]
	c.index=kept[1]
	return there

func _needs(o,c)->bool:
	if o==null or o.has("aside"):return false
	if o.phase!="moving":return o.dock!=null and absf(angle_difference(o.heading,dock_angle(o)))>.02
	if g.porter.metres(o.p,c.aside.home)<4.2 or g.porter.abreast(o.p,o.heading,c.p,c.heading)<1.5:return true
	return !_off_ways(c.aside.home,c.heading,[_ahead(o)])

func resume(c):
	c.erase("aside")
	c.rest=g.tick_count+80
	var way=way_round(c.p,c.dst,lying(c)) if c.dst!=null else PackedVector2Array()
	if way.is_empty() or c.p==c.dst:way=PackedVector2Array([c.dst if c.dst!=null else c.p])
	c.route=way
	c.index=0

# Back to where she lay, when there is a way. Until then she waits.
func go_back(c):
	var a=c.aside
	var home0:Vector2=a.home
	var hulls=items.filter(func(b):return b!=c and !b.air and b.hp>.0 and afloat(b)).map(func(b):return [b.p,b.heading])
	var way=PackedVector2Array()
	if g.porter.clear_of(hulls+g.porter.guests_at_sea(),home0,c.heading,CLEAR+.03):
		way=feel_way(c,func(p):return 0 if p.distance_squared_to(home0)<.13 else -1,1500)
	if way.is_empty():
		# Somebody lies there for good: another berth on the same beach.
		a.late=a.get("late",0)+1
		if a.late<12:return
		if c.phase=="moving":
			# In open water it need not be to the metre.
			if c.loading==null and c.p.distance_to(c.dst)<3.:c.dst=c.p
			elif c.loading!=null and a.get("berth",false):
				c.shun=c.dst
				var kept=[c.target,c.drop]
				if navigate(c,c.loading if c.drop==null else c.target,false):
					c.target=kept[0]
					c.drop=kept[1]
					return
			return resume(c)
		c.erase("aside")
		if c.dock==null:return
		c.shun=home0
		var port=shore_for(c,c.dock,12.5,c.p,false,c.dock,false)
		var load0=c.passengers.size()
		if port==null or !g.porter._steer(c,port.sea,port.land):c.dock=null
		elif load0:c.drop=null
		return
	way[-1]=home0
	a.route=way
	a.index=0
	a.spot=home0
	a.back=true
	a.there=false

# A berth where she will not lie in anybody.
func berth_free(c)->Callable:
	if !g.porter:return Callable()
	var hulls=g.porter.moored(c.id)+g.porter.guests_at_sea()
	# One bound for open water may come to lie any way round.
	var swing=items.filter(func(o):return o!=c and !o.air and o.dst!=null and o.loading==null).map(func(o):return o.dst)
	# Nor again where there was no way in.
	var shun:Vector2=c.get("shun",Vector2.INF)
	return func(port):return port.sea.distance_squared_to(shun)>1. and swing.all(func(p):return g.porter.metres(port.sea,p)>=3.6) and g.porter.clear_of(hulls,port.sea,PI*.5-(port.land-port.sea).angle())

func shore_for(c,origin,reach,from,waterside,walk,hover_only):
	var want=berth_free(c)
	# Rather a little farther along the beach than in another boat.
	if want.is_valid():for r in [reach,reach+5.]:
		var port=deep.shore(origin,r,from,waterside,walk,nearby_ports(c.id),hover_only,want)
		if port!=null:return port
	return deep.shore(origin,reach,from,waterside,walk,nearby_ports(c.id),hover_only)

# Open water with room for a whole hull whichever way it lies.
func clear_water(p,c,from):
	var hulls=g.porter.moored(c.id)+g.porter.guests_at_sea()
	var free=func(q):return hulls.all(func(o):return g.porter.metres(q,o[0])>=HULL)
	if free.call(p):return p
	for wide in [true,false]:for j in range(1,29):
		for n in 16:
			var q=deep.nearby(p+Vector2.from_angle(n*TAU/16.+j*.2)*j*.5,.5)
			if q!=null and free.call(q) and (!wide or roomy(q)) and deep.connected(from,q):return q
	return p
const HULL=4.3
# Not in a strait: others have to get past her.
func roomy(q)->bool:
	for n in 8:
		if !deep.open(q+Vector2.from_angle(n*TAU/8.)*3.2):return false
	return true
# --- a route of several points -----------------------------------------------------
# c.legs holds what comes after the present trip, each [place, kind, number]: kind
# and number name an enemy to shoot at, or are "" and 0.
func at_leisure(c)->bool:
	return c.phase=="idle" and c.queued==null and c.waiting.is_empty() and c.boarding<=.0 and !c.has("aside") and !(c.get("mark") is Array)

func next_leg(c):
	if !at_leisure(c):return
	while c.has("legs"):
		var leg=c.legs.pop_front()
		if c.legs.is_empty():c.erase("legs")
		if leg[1]!="":
			var o=g.combat.resolve(leg[1],leg[2])
			if o==null or g.tribes.is_ally(o.team,c.team) or basket.crew(c).is_empty():continue
			c.mark=[leg[1],leg[2]]
			pursue(c,true)
			return
		if navigate(c,leg[0],false):return
		notify(c,refusal,true)

# Shift + right-click for the selected craft. How many took the point.
func extend(p:Vector2,kind="",target=0)->int:
	if kind=="board":return 0
	var crew=picked()
	var spots=spread(crew,p)
	var n=0
	full=false
	for c in crew:
		var legs=c.get("legs",[])
		if legs.size()>=MOST_LEGS:
			full=true
			continue
		var b=passage.boat(c)
		if b and b.returning:passage.stop(c)
		var armed0=kind in basket.KINDS and !basket.crew(c).is_empty()
		c.legs=legs+[[p if armed0 else spots[c.id],kind if armed0 else "",target if armed0 else 0]]
		n+=1
	return n
const MOST_LEGS=12
var full=false

# Where she still goes, for the line on the ground and on the map.
func points(c)->Array:
	var out=[]
	if c.get("mark") is Array:
		var o=basket.mark(c)
		if o!=null:out.append(o.p)
	elif c.queued!=null:out.append(c.queued)
	elif c.phase=="moving" and c.dst!=null:out.append(c.dst if c.drop==null else c.drop)
	for leg in c.get("legs",[]):
		var o=g.combat.resolve(leg[1],leg[2]) if leg[1]!="" else null
		out.append(o.p if o!=null else leg[0])
	return out

func altitude(c,dt):
	if !c.air:
		c.alt=move_toward(c.alt,maxf(.0,w.altitude(c.p)),dt*1.4)
		return
	var ground=w.altitude(c.p)
	var high=c.phase=="moving" or c.dock==null
	var desired=maxf(3.43,ground+2.01) if high else ground+.074
	if high and c.index<c.route.size():
		var ahead=c.route[c.index]
		for d in [1.32,2.4,3.8]:desired=maxf(desired,w.altitude(c.p.move_toward(ahead,d))+1.68)
	c.alt=move_toward(c.alt,desired,dt*(2.54 if desired>c.alt else 1.41))
	c.alt=maxf(c.alt,ground+.061)
func step(dt):
	passage.arrived()
	var changed=deep.sync()
	if revision!=w.revision:revision=w.revision;changed=true
	if slips:slips.step(dt)
	if raising:raising.step(dt)
	look_about()
	for c in items:
		if !afloat(c):continue
		if changed:reroute(c)
		if c.queued!=null and c.phase=="idle" and c.waiting.is_empty() and c.boarding<=.0:
			var course=c.queued
			c.queued=null
			navigate(c,course,false)
		elif c.has("legs"):next_leg(c)
		c.delay=maxf(0.,c.delay-dt)
		c.boarding=maxf(0.,c.boarding-dt)
		c.touched=maxf(0.,c.touched-dt)
		altitude(c,dt)
		if g.tribes.led(c.team):pursue(c)
		if c.has("aside"):make_way(c,dt)
		elif c.phase=="moving":travel(c,dt)
		else:
			c.bank=move_toward(c.bank,.0,.68*dt)
			helm(c,dock_angle(c),dt,2.08)
			c.moored+=dt
			if c.phase=="boarding":boarding(c)
			elif c.phase=="unloading":unloading(c)
		var busy=(c.phase=="boarding" and (!c.waiting.is_empty() or c.boarding>.34)) or (c.phase=="unloading" and (!c.passengers.is_empty() or c.delay>.34))
		c.hatch=move_toward(c.hatch,1. if c.dock!=null and busy else .0,dt*3.2)
		if !c.air:c.reef=move_toward(c.reef,1. if busy else (.29 if c.passengers.size() else .0),dt*1.52)
		if c.velocity>.071 and g.mixbus.has_method("follow"):
			g.mixbus.follow("canvas" if c.air else "oars",c.p,clampf(c.velocity/TYPE[c.kind].speed,.0,1.),c.id)
		for id in c.passengers:
			var u=g.by_id(id)
			if !u:continue
			u.p=c.p
			u.ride=minf(1.,u.ride+dt/u.ride_span)
			if u.hero:
				# The Navigator turns to what she casts at, then back to her place.
				var home=Basket.outlook(c,u.ferry_slot)
				if u.ride<1.:u.yaw=home
				elif u.get("spell_left",.0)>.0:u.yaw=rotate_toward(u.yaw,u.spell_facing,dt*12.5)
				else:u.yaw=rotate_toward(u.yaw,home,dt*4.)
			if u.ride>=1.-.295/u.ride_span:
				# She stands up for a spell. The chant owns her pose until it is over.
				if u.hero and u.cast>.0:pass
				elif !c.air and !basket.busy(c,u):
					if u.anim.current_animation!="aboard":art.sit(u)
				elif u.anim.current_animation!="idle" and !basket.busy(c,u):u.anim.play("idle",.18,.74)
		if g.tribes.led(c.team) and !c.passengers.is_empty():basket.step(c,dt)
	keep_apart(dt)
func _spill_on_shore(c,u,shore):
	# A fatal release keeps the natural throw from its own side. For the
	# surviving crew the same hit has a known patch of dry land nearby.
	# Aim them at separate points on that bank with the same gravity and
	# per-tick drag as Bodies. The interrupted boarding pose stays intact.
	var start:Vector2=w.coords(u.ride_from)
	var axis:Vector2=(start-c.p).normalized()
	var goal:Vector2=shore
	for d in [1.12,.78,.45]:
		var place:Vector2=shore+axis*d
		if w.passable(place) and w.altitude(place)>.19 and w.altitude(place)<u.ride_from.length()-w.R+.08:
			goal=place
			break
	var loft=.235
	var duration=.438
	var vertical=4.*loft/duration
	var gravity=8.*loft/(duration*duration)
	var height=maxf(.0,u.ride_from.length()-w.R-w.altitude(goal))
	var fly=(vertical+sqrt(vertical*vertical+2.*gravity*height))/gravity
	var travel=.025*(1.-exp(-.65*fly))/(1.-exp(-.65*.025))
	if g.bodies.launch(u,(goal-start)/travel,loft,duration,"wreck") and g.bodies.active.has(u.id):
		var rig=g.bodies.active[u.id]
		rig.hint_gain=.0
		rig.masked_exit=!rig.entry.is_empty()
		u.body.set_instance_shader_parameter("fall_visibility",.0)

# Undertow drags every boat whose hull reaches into its ring down, ours and theirs, with the rule of
# the Tsunami for the people aboard. A stranded skiff of ours lies on dry ground:
# the water lifts that one instead. What flies is out of reach.
const GRASP=1.4         # half a hull
func engulf(p,r)->int:
	var n=0
	for c in items.duplicate():
		if c.air or c.hp<=.0 or c.p.distance_squared_to(p)>(r+GRASP)*(r+GRASP) or (c.phase=="beached" and g.tribes.led(c.team)) or (g.shared and g.tribes.spares(g.row,c.team,true)):continue
		var spot=c.p
		damage(c,c.max+1.)
		if c.hp>.0:continue
		n+=1
		# The whirlpool throws its own water. This old burst stood over it like broken glass.
		if !g.fx.hushed:g.rites.contacts.hit(spot,"wave",(p-spot).normalized(),1.98,.14)
		g.shake.hit("hull",spot,1.)
	return n

func damage(c,amount):
	if c.has("raise") and c.hp>0:
		raising.hurt(c,amount)
		return
	if c.hp<=0 or !afloat(c):return
	c.touched=1.
	c.hp=maxf(.0,c.hp-amount)
	g.mixbus.spot("hit",c.p,.45,.2,c.id)
	if c.hp>0.:return
	art.display(c)
	wrecks[c.team]+=1
	passage.sink(c)
	clear_line(c)
	var saved=0
	var lost=0
	var shore=w.nearest(c.p,7)
	c.group=[]
	for id in c.passengers.duplicate():
		var u=g.by_id(id)
		if !u:continue
		var can_escape=shore!=null and c.p.distance_to(shore)<(2.63 if c.air else 2.98)
		ashore(c,u,shore if can_escape else c.p,null,true)
		if can_escape:
			if c.air:_spill_on_shore(c,u,shore)
			g.hurt(u,26. if c.air else 18.,true)
			if u.hp>0:saved+=1
			else:lost+=1
		else:
			# Retain the passenger's measured world pose for the launch.
			g.bodies.cast_off(u,c)
			g.hurt(u,1000.,true)
			lost+=1
	if !c.air:g.mixbus.spot("sink",c.p,.81,.4,c.id)
	unpick(c)
	items.erase(c)
	registry.erase(c.id)
	art.wreck(c)
	notify(c,("Balloon down" if c.air else "Skiff lost")+"   /   %d ashore   /   %d lost"%[saved,lost],true)
