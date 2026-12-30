extends RefCounted

# A pending cast is a movement order. Spend nothing until the target is
# still valid and the navigator is in range on an authoritative tick.
var g
var w
var side:int=0
var id=""
var target=Vector2.ZERO
var caster=0
var goal=Vector2.ZERO
var revision=-1
var recoveries=0
var expires=0
const MAX_WALK=43.
const HILL=.17
func _init(game,team_side:int=0):
	g=game
	w=g.world
	side=team_side
# The range of a power for somebody who stands at p, the same for both sides.
# High ground adds up to a sixth, shown by the actual targeting ring.
func reach(p,name):
	return g.A.ACTIONS[name].range*(1.+minf(HILL,maxf(.0,w.altitude(p)-1.2)*.0373))
func distant(name,p):
	var lead=g.get_leader(side)
	if !p is Vector2 or name=="" or g.testing or lead==null or lead.hp<=.0:return false
	if !g.A.ACTIONS.has(name) or g.A.ACTIONS[name].kind!="spell" or g.basin.close(p):return false
	return lead.p.distance_squared_to(p)>pow(reach(lead.p,name),2)
func clear(halt=true):
	if id=="":return
	var u=g.by_id(caster)
	if halt and u and u.order and u.goal.is_equal_approx(goal):
		u.route=PackedVector2Array()
		u.index=0
		u.order=false
		u.goal=u.p
		u.speed=.0
	id=""
	caster=0
	target=Vector2.ZERO
	goal=Vector2.ZERO
	recoveries=0
	revision=-1
	expires=0
func abort(message="Cast cancelled."):
	if id=="" or !g.get_leader(side):return
	clear()
	if message!="" and side==g.local_team:g.inform(message,1.68)
func route_to(name,p):
	# No terrain query per mouse move. Follow an actual path, stopping
	# before the shore if the target is on water or an isolated island.
	var lead=g.get_leader(side)
	if !lead:return null
	var origin=lead.p
	var span=g.A.ACTIONS[name].range
	if origin.distance_to(p)>MAX_WALK+span:return null
	var source=w.nearest(origin,4)
	if source==null:return null
	var from_cell=Vector2i((source*2.).round())
	var target_cell=Vector2i((p*2.).round())
	if !w.nav.is_in_boundsv(target_cell):return null
	var journey=w.nav.get_id_path(from_cell,target_cell,true)
	var travelled=.0
	var prev=origin
	var best=null
	for j in range(1,journey.size()):
		var point=Vector2(journey[j])*.5
		travelled+=prev.distance_to(point)
		prev=point
		if travelled>MAX_WALK:break
		if point.distance_squared_to(p)>pow(span*(1.+HILL),2):continue
		if point.distance_to(p)<=reach(point,name)-.02:
			best=point
			if point.distance_to(p)<=reach(point,name)-.39:return point
	return best
func move_to_mark(name,p):
	var dest=route_to(name,p)
	if dest==null:return false
	var u=g.get_leader(side)
	var path=w.path(u.p,dest)
	if path.is_empty():return false
	g.waypoints.cancel(u)
	if g.fleet:g.fleet.release(u)
	g.combat.stop_attack(u)
	g.combat.unpin(u)
	u.index=0
	u.rev=w.revision
	u.order=true
	u.route=path
	u.goal=dest
	goal=dest
	revision=w.revision
	return true
func begin(name,p):
	if !move_to_mark(name,p):
		if side==g.local_team:g.reject("No path into casting range. Try a crossing or a boat.")
		return
	if side==g.local_team:g.armed=""
	id=name
	caster=g.get_leader(side).id
	target=p
	recoveries=0
	expires=g.tick_count+2200
	if side==g.local_team:
		g.mixbus.fx("click",.23)
		g.inform(g.A.ACTIONS[name].title+"    /    Too far away. Your navigator walks there first    /    Esc to cancel",3.2)
func step():
	if id=="":return
	var u=g.by_id(caster)
	if !u or u!=g.get_leader(side) or u.hp<=.0 or u.ship or u.transport or u.drown>.0 or u.ragdoll:
		clear()
		return
	if !u.goal.is_equal_approx(goal):
		clear(false)
		return
	if g.tick_count>=expires:
		abort("Spell cancelled. No safe approach.")
		return
	if u.stun>.0 or u.air>.0 or u.debark>.0:return
	if !distant(id,target):
		var action=id
		var point=target
		clear()
		var reason=g.reason(point,action,side)
		if reason!="":
			if side==g.local_team:g.reject(reason)
			return
		g.apply_cast(action,point,side)
		return
	if revision!=w.revision or u.index>=u.route.size():
		if !w.edits.is_empty():return
		recoveries+=1
		if recoveries>3 or !move_to_mark(id,target):abort("Terrain changed. No path into range.")
func pack():
	if id=="":return {}
	return {"id":id,"p":target,"goal":goal,"caster":caster,"tries":recoveries,"expires":expires,"replan":revision!=w.revision}
func restore(data):
	clear(false)
	if data.is_empty() or !g.A.ACTIONS.has(data.id) or !g.by_id(data.caster):return
	id=data.id
	target=data.p
	caster=data.caster
	goal=data.goal
	expires=data.expires
	recoveries=data.tries
	revision=-1 if data.replan else w.revision
