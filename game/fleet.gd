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
var current=0
var revision=-1
var home
var event=""
var rides=[0,0]
var landings=[0,0]
var wrecks=[0,0]
var diverted=0
var preview=null
var preview_tick=0
var preview_key=[]
var preview_msg=""
var port_timer=.0
func _init(game):
	g=game
	w=g.world
	home=[g.BASE,g.RED]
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
		avoid.append(c.p)
	return avoid
func near_enemy(p,side,r,melee):
	var best=null
	for c in items:
		if c.team==side or c.hp<=0 or (!afloat(c) and !c.has("raise")) or (melee and c.alt>w.altitude(p)+1.4):continue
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
	if dry(p,ignore):return p
	var zone=deep.walk_zone(p) if hover_only else null
	if hover_only and zone==null:return null
	var local=nearby_obstacles(p,r) if hover_only else null
	for j in range(1,ceili(4.*r)+1):
		for n in 14:
			var q=p+Vector2.from_angle(.45*n+j*.34)*j*.25
			if !dry(q,ignore,local):continue
			var connected=deep.joins_land(q,zone) if hover_only else !w.path(q,p).is_empty()
			if connected:return q
	return null
func can_supply(p,side):
	if g.testing and !side:return p
	if p.distance_to(home[side])<=21.:return home[side]
	for gate in g.gates:
		if gate.own==(1 if !side else -1) and gate.p.distance_to(p)<12.:return gate.p
	return null
func plan(p,kind,side=0):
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
func reason(p,kind,side=0):
	if side!=g.local_team:
		var remote=plan(p,kind,side)
		return remote[1]
	if preview_key!=[kind,p,w.revision,g.testing,side] or Time.get_ticks_msec()>preview_tick:
		var a=plan(p,kind,side)
		preview_key=[kind,p,w.revision,g.testing,side]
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
func launch(p,kind,side=0):
	var request=plan(p,kind,side)
	if request[0]==null:
		if side==g.local_team:g.reject(request[1])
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
	if !side:
		passage.launch(c)
		select(c,false)
		if passage.boat(c) and passage.homeward():g.inform(homeward_hint(),4.)
		elif passage.boat(c):g.inform("Drag over your party, then right-click the sail.",4.)
		else:g.inform(("The balloon is being raised. " if c.air else "The skiff is being built. ") +("Archers shoot farther from up there." if c.air else "Its crew can board when it is ready."),4.)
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
	if c==null or c.team:return
	g.chosen.clear()
	if g.combat:g.combat.watch.focused=0
	if current!=c.id:g.marking=.0
	current=c.id
	g.village.selected=0
	g.cancel_target()
	if manual:g.mixbus.pick("balloon" if c.air else "boat")
func cycle():
	var me=g.local_team if g.mp_active else 0
	var all=items.filter(func(c):return c.team==me)
	if all.is_empty():
		g.reject("Launch a skiff or a balloon on the Build tab.")
		return
	var c=all[(all.find(selected())+1)%all.size()]
	select(c)
	g.tracking=false
	g.focus=c.p
	g.zoom=19.
func at_screen(s,allied=true):
	var me=g.local_team if g.mp_active else 0
	var chosen=null
	var best=100.
	for c in items:
		if (allied and c.team!=me) or !g.visible_at(c.p):continue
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
		if c.air and assault(c,p):return true
		c.mark=null
		navigate(c,p)
		return true
	if g.chosen.is_empty():return false
	var me=g.local_team if g.mp_active else 0
	for c in items:
		if c.team==me and c.p.distance_to(p)<1.18:
			request(c,g.chosen.duplicate())
			return true
	return false
# --- a balloon is one thing: the basket, with whoever stands in it -------------
# What a balloon says about itself: "1 archer aboard".
const RIDER={"navigator":["navigator","navigators"],"guardian":["guardian","guardians"],"slinger":["archer","archers"],"mender":["priest","priests"],"hand":["builder","builders"],"turncoat":["spy","spies"]}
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

# The way back to the ground is an order of its own. Only an empty balloon
# comes down where it is sent, so that people can board it there. So do the
# rivals, and a crew that the story is waiting for on the ground at that place.
func sets_down(c,p):
	if !c.air or c.team:return true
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
	var c=selected()
	if c==null or !c.air or !on_balloon(c,s):return false
	if c.phase=="boarding" and (!c.waiting.is_empty() or c.boarding>.0):notify(c,"Still boarding. Right-click the place to fly to.")
	elif c.passengers.is_empty():notify(c,"The basket is empty. Select people, then right-click it.")
	elif c.phase!="unloading":unload()
	return true

# A frame drawn over nothing but a balloon takes the balloon.
func boxed(rect):
	for c in items:
		if c.team or !c.air or !g.visible_at(c.p):continue
		var up=w.up(c.p)
		for h in [.3,1.2,2.1]:
			if rect.has_point(g.cam.unproject_position(up*(w.R+c.alt+h))):return c
	return null

# Whoever was selected and is now up in the basket is the balloon from here on.
func take_over(group):
	for u in group:
		var c=get_craft(u.ship) if u.hp>.0 and u.ship else null
		if c and c.air and !c.team:
			select(c,false)
			return true
	return false

# --- archers aboard and a rival under the pointer -------------------------------
func assault(c,p):
	if basket.crew(c).is_empty():return false
	var pair=g.foe_at(p)
	if pair.is_empty() or pair[1]==null:return false
	var kind=pair[0]
	var o=pair[1]
	if kind=="site" and g.combat.protected_hearth(o):return false
	if c.phase=="unloading":return false
	if g.mission and c.phase!="moving" and g.mission.becalmed(c):
		notify(c,"There's no wind. The balloon stays on the summit for now.",true)
		return true
	c.mark=[kind,o.id]
	c.queued=null
	pursue(c,true)
	g.clickmark=o.p
	g.marking=1.48
	if g.mixbus.has_method("order_attack"):g.mixbus.order_attack(basket.crew(c).size())
	notify(c,"Archers aboard attack from the air")
	return true

# Into range, and there it stays. The course is laid again only when the
# target has walked out of it.
func pursue(c,now=false):
	if !(c.get("mark") is Array):return
	if !now and (g.tick_count+c.id)%12:return
	if c.phase not in ["idle","moving"] or !c.waiting.is_empty() or c.boarding>.0:return
	var o=basket.mark(c)
	if o==null or basket.crew(c).is_empty():
		c.mark=null
		return
	var kind=c.mark[0]
	var far=basket.reach(c,g.combat.REACH.slinger,-9.)+g.combat.gap(o,kind)
	var d=c.p.distance_to(o.p)
	var stop=null
	if d>far*.95:
		if c.phase!="moving" or c.dst==null or c.dst.distance_to(o.p)>far*.92:stop=o.p.move_toward(c.p,far*.8)
	elif now and c.phase=="moving":stop=c.p.move_toward(o.p,minf(d*.5,c.velocity*c.velocity/3.2))
	if stop!=null:
		if !navigate(c,stop,false,"hover"):c.mark=null
	elif c.phase=="idle" and c.dock!=null:c.dock=null

func notify(c,message,bad=false):
	event=message
	if c.team:return
	if bad:g.reject(message)
	else:g.inform(message,2.95)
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
	if c.phase in ["moving","unloading","beached"]:
		notify(c,"Let the balloon stop before anyone boards." if c.air else "Bring the craft to a safe shore before boarding.",true)
		return 0
	var crew=[]
	for u in group:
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
		c.wait_until=g.elapsed+139.
	if !c.team and !automatic:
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
	var c=selected()
	if !c:return false
	passage.stop(c,true)
	clear_line(c)
	c.phase="boarding" if c.boarding>.0 or (c.phase=="unloading" and c.delay>.0) else "idle"
	if c.phase=="boarding":c.boarding=maxf(c.boarding,c.delay)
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
	if c.air:notify(c,"Holding here." if c.passengers.is_empty() else "Holding here   /   U: land and get out")
	else:notify(c,"Waiting here. Right-click a beach to land.")
	return true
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
			var port=deep.shore(origin,reach,from,false,p,nearby_ports(c.id),hover_only)
			if port==null:return _answer("No safe landing in reach. Choose a closer beach.")
			destination=port.sea
			beach=port.land
		else:
			destination=deep.nearby(p)
			if destination!=null:
				var port=deep.shore(p,1.24,from,true,null,nearby_ports(c.id),hover_only)
				if port!=null:
					destination=port.sea
					beach=port.land
			if destination==null or !place_free(destination,c.id):
				return _answer("Shallow or occupied water. Try another point.")
		if !hover_only:route=deep.route(from,destination)
		var clear=deep.connected(from,destination) if hover_only else !route.is_empty()
		if !clear:
			return _answer("Water route cut off. Open the channel or choose a new shore.")
	return _answer("",destination,beach,route,is_land)

# Two baskets never hang in the same place, and none inside a tower.
# From the middle of a lookout to the middle of a balloon. At 2.5 the two still
# looked like one thing from the usual camera.
const TOWER_ROOM=3.3
func hangs_free(p,ignore):
	if !place_free(p,ignore,1.6):return false
	for t in g.climate.towers:
		if t.hp>.0 and t.p.distance_squared_to(p)<TOWER_ROOM*TOWER_ROOM:return false
	return true

func airspace(p,ignore=0):
	if hangs_free(p,ignore):return p
	for j in range(1,30):
		var q=p+Vector2.from_angle(2.4*j)*(1.1+.14*j)
		if hangs_free(q,ignore) and deep.DOMAIN.has_point(Vector2i((q*2).round())):return q
	return p

func navigate(c,p,report=true,mode=""):
	if c and c.air and !c.team and c.phase!="moving" and g.mission and g.mission.becalmed(c):
		if report:notify(c,"There's no wind. The balloon stays on the summit for now.",true)
		return false
	# A hover answer is advisory. Recompute the route against the current
	# grid at command time, even if the pointer has not moved.
	if c and p is Vector2 and p.is_finite():p=passage.shore_point(c,p)
	var answer=route_preview(c,p,false,mode)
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
		c.queued=p
		if report:notify(c,"Destination set. Departing when the crew is aboard.")
		return true
	var is_land=answer.is_land
	var route=answer.route
	var beach=answer.beach
	var destination=answer.destination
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
		if !c.team:
			if !c.air:g.mixbus.say("sail")
			g.clickmark=p
			g.marking=1.25
		var word="Landing party on the way" if is_land and !c.passengers.is_empty() else ("Flying" if c.air else "Under sail")
		if c.air and !is_land and !c.passengers.is_empty():word="Flying, everyone stays aboard   /   U: land and get out"
		notify(c,word)
	return true
func unload():
	if g.get("journal_hook"):g.trace_intent("unload")
	var c=selected()
	if !c:return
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
	if held and g.chosen.is_empty() and !current and c.air and c.team==(g.local_team if g.mp_active else 0):select(c,false)
	c.delay=.675 if !c.air else .77
	c.boarding=u.ride_span+.37
	g.mixbus.spot("board",c.p,.38,.37,c.id)
	rides[c.team]+=1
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
		clear_line(c)
		notify(c,"Boarding interrupted. Check the shore.",true)
	for id in c.waiting.duplicate():
		var u=g.by_id(id)
		if u==null:
			c.waiting.erase(id)
			continue
		if u.air>0 or u.stun>0:continue
		# Keep the reserved berth while the navigator completes her gesture.
		if u.hero and u.cast>.0:continue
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
		var me_land=g.local_team if g.mp_active else 0
		if c.team==me_land and current==c.id:
			var party=[]
			for id in c.group:
				var u=g.by_id(id)
				if u!=null and !u.ship:party.append(u)
			g.chosen=party
			deselect()
		if c.team==me_land:g.mixbus.say("touchdown" if c.air else "landed")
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
			c.phase="beached"
			c.velocity=.0
			c.dock=w.nearest(c.p,5)
			c.queued=null
			notify(c,"Skiff aground. U lands the crew. Sink the shoal to refloat.",true)
			return
		c.p=q
		diverted+=1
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
	if c.route.size()<=c.index:
		arrive(c,c.loading,c.drop)
		return
	var q=c.route[c.index]
	var distance=c.p.distance_to(q)
	var aim=-(q-c.p).angle() if distance>.01 else c.heading
	var error=angle_difference(c.heading,aim)
	c.heading=rotate_toward(c.heading,aim,dt*(1.74 if !c.air else 1.31))
	c.bank=move_toward(c.bank,clampf(error,-.27,.27),dt*.6)
	var speed=TYPE[c.kind].speed*c.get("swift",1.)*c.get("ease",1.)*clampf(1.48-absf(error),.0,1.)
	if c.air and c.alt<maxf(w.altitude(c.p)+.91,1.89):speed=.0
	if !c.air and !w.edits.is_empty() and w.altitude(c.p.move_toward(q,.71))>-.14:speed=.0
	if c.index==c.route.size()-1:speed*=clampf(distance*1.6,.23,1.)
	c.velocity=move_toward(c.velocity,speed,dt*(2.37 if !c.air else 1.59))
	c.p=c.p.move_toward(q,c.velocity*dt)
	if c.p.distance_squared_to(q)<.00025:
		c.index+=1
		if c.index>=c.route.size():
			c.p=q
			arrive(c,c.loading,c.drop)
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
	for c in items:
		if !afloat(c):continue
		if changed:reroute(c)
		if c.queued!=null and c.phase=="idle" and c.waiting.is_empty() and c.boarding<=.0:
			var course=c.queued
			c.queued=null
			navigate(c,course,false)
		c.delay=maxf(0.,c.delay-dt)
		c.boarding=maxf(0.,c.boarding-dt)
		c.touched=maxf(0.,c.touched-dt)
		altitude(c,dt)
		if c.air and (g.mp_active or !c.team):pursue(c)
		if c.phase=="moving":travel(c,dt)
		else:
			c.bank=move_toward(c.bank,.0,.68*dt)
			c.heading=rotate_toward(c.heading,dock_angle(c),dt*2.08)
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
			if u.ride>=1.-.295/u.ride_span:
				if !c.air:
					if u.anim.current_animation!="aboard":art.sit(u)
				elif u.anim.current_animation!="idle" and !basket.busy(c,u):u.anim.play("idle",.18,.74)
		if c.air and (g.mp_active or !c.team) and !c.passengers.is_empty():basket.step(c,dt)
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
	if current==c.id:deselect()
	items.erase(c)
	registry.erase(c.id)
	art.wreck(c)
	notify(c,("Balloon down" if c.air else "Skiff lost")+"   /   %d ashore   /   %d lost"%[saved,lost],true)
