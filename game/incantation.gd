extends RefCounted

# Orders, words, the palm stroke and the impact live on the same 40 Hz
# clock. AnimationPlayer, speaker state and FPS cannot authorize damage.
const Chants=preload("res://chants.gd")
const A=preload("res://catalogue.gd")
const BOLTS=["shove","kinship","trance","hornets","miasma","echo","ward","veil","purify","rally"]
const ORDER=A.POWERS+A.BOONS+A.OMENS
const LIFT=8
const FOLLOW=24
const STEP=.025
var g
var side:int=0
var pending={}
var history={}
var audit=false
var records=[]

func _init(game,team_side:int=0):
	g=game
	side=team_side
	audit=OS.get_cmdline_user_args().has("chant_clock")

func active():
	return !pending.is_empty()

func winding():
	return !pending.is_empty() and !pending.launched

static func travel_ticks(id,distance):
	if id not in BOLTS or distance<1.25:return 0
	return clampi(ceili(3.+distance*.36),5,11)

static func valid_history(bag):
	if !(bag is Dictionary) or bag.size()>ORDER.size():return false
	for key in bag:
		if typeof(key)!=TYPE_STRING or key not in ORDER or typeof(bag[key])!=TYPE_INT or bag[key]<1 or bag[key]>10000000:return false
	return true

static func valid(d):
	if !(d is Dictionary):return false
	if d.is_empty():return true
	if d.size()!=(11 if d.has("stored") else 10) or !d.has_all(["id","p","origin","caster","start","release","impact","voice","paid","launched"]):return false
	if typeof(d.id)!=TYPE_STRING or d.id not in ORDER:return false
	if !(d.p is Vector2) or !d.p.is_finite() or !(d.origin is Vector2) or !d.origin.is_finite():return false
	for k in ["start","release","impact","voice","caster"]:
		if typeof(d[k])!=TYPE_INT:return false
	if d.start<0 or d.release<d.start+LIFT or d.voice<0 or d.voice>2 or d.caster<=0:return false
	if d.release-d.start!=Chants.ticks(d.id,d.voice):return false
	if typeof(d.launched)!=TYPE_BOOL or typeof(d.paid)!=TYPE_BOOL:return false
	if d.has("stored") and (d.stored not in ["gifts","stored"] or !d.paid):return false
	var flight=d.impact-d.release
	if flight<0 or flight>11 or (d.launched and !flight):return false
	return flight==travel_ticks(d.id,d.p.distance_to(d.origin)) or (d.id=="miasma" and flight==0)

static func take_for(seed0,id,used):
	# A triple contains every line. Successive triples rotate one slot
	# in the same direction, so the join cannot repeat its last word.
	var key=ORDER.find(id)
	var salt=posmod(seed0+key*137,1000003)
	var dir=1 if (salt&1)==0 else -1
	return posmod(salt+dir*(used%3+floori(used/3.)),3)

func note(verb):
	if !audit:return
	var x=[verb,pending.id,pending.voice,g.tick_count,pending.start,pending.release,pending.impact,g.mana]
	if records.size()<4096:records.append(x)
	print("CHANT ",x)

func begin(id,p):
	if active():
		if side==g.local_team:g.reject("Finish the current chant first.")
		return
	var u=g.get_leader(side)
	var used=history.get(id,0)
	var voice=take_for(g.map_seed,id,used)
	var span0=Chants.ticks(id,voice)
	if !u or u.hp<=.0 or span0<=LIFT:
		if side==g.local_team:g.reject("Wait for your navigator to return.")
		return
	var travel=0 if id=="miasma" and g.basin.close(p) else travel_ticks(id,u.p.distance_to(p))
	var tick=g.tick_count
	pending={"id":id,"p":p,"origin":u.p,"caster":u.id,"start":tick,"release":tick+span0,"impact":tick+span0+travel,"voice":voice,"paid":!g.testing,"launched":false}
	history[id]=used+1
	g.charge(id,side)
	if pending.paid and g.worship and g.worship.stores.last!="":pending.stored=g.worship.stores.last
	g.combat.stop_attack(u)
	g.aim_ritual(u,p)
	u.cast=(span0+FOLLOW)*STEP
	u.spell_left=(span0+5)*STEP
	u.speed=.0
	u.moving=false
	g.combat.idle(u,.12)
	# Audio has its own channel. Never wait for narration, notifications,
	# the operating system mixer or a missing output device.
	if side==g.local_team:
		g.mixbus.chant_now(id,voice)
		g.mixbus.s45.windup(g.mixbus,id,p)
	g.fx.casting.windup(g.fx,u,p,id,span0*STEP)
	if g.fx.kit:g.fx.kit.windup(pending)
	if side==g.local_team:g.vignette.cue(pending)
	note("start")

func invalid(u):
	return !u or u!=g.get_leader(side) or u.hp<=.0 or u.ship or u.home_phase or u.garrison or u.ragdoll or u.drown>.0 or u.air>.0 or u.stun>.0 or u.debark>.0

func interrupt(message=""):
	if !winding():return false
	var u=g.by_id(pending.caster)
	var lead=g.get_leader(side)
	if !u and lead and lead.id==pending.caster:u=lead
	var id=pending.id
	if side==g.local_team:
		g.mixbus.hush_chant()
		g.mixbus.s45.interrupted()
	if u:
		g.fx.casting.interrupt(u)
		u.cast=.0
		u.spell_left=.0
		if u.hp>.0 and !u.ship and !u.ragdoll and u.air<=.0:g.combat.idle(u,.12)
	if pending.has("stored"):
		g.worship.stores.put_back(side,id,pending.stored)
	elif pending.paid:
		g.set_mana(side,minf(150.,g.get_mana(side)+g.A.ACTIONS[id].light))
		g.get_ready_time(side)[id]=.0
	if message!="" and side==g.local_team:g.inform(message+(" The stored cast is kept." if pending.has("stored") else (" Light returned." if pending.paid else "")),2.)
	if g.fx.kit:g.fx.kit.cancel()
	if side==g.local_team:g.vignette.cancel(id,g.tick_count)
	note("interrupted")
	pending={}
	return true

func step():
	if !active():return
	var d=pending
	if !d.launched:
		var u=g.by_id(d.caster)
		if invalid(u):
			interrupt("Chant interrupted.")
			return
		var left=d.release-g.tick_count
		if left==LIFT:
			# keepercast, 30 Hz source. Both hands peak at frame 13.
			# Start 8 simulation steps early at 2x, release on frame 12.
			u.anim.play("cast",.098,2.)
			u.anim.seek(.0,true)
			note("lift")
		if left>0:return
		var why=g.spell_site(d.p,d.id,side)
		if why!="":
			interrupt(why)
			return
		pending.launched=true
		var duration=(d.impact-d.release)*STEP
		# The animation player advances per rendered frame. Sample the intended
		# hand pose even at a slow render rate or while simulating off screen.
		if u.anim.current_animation=="cast":u.anim.seek(LIFT*2.*STEP,true)
		g.aim_ritual(u,d.p,d.id,duration)
		note("release")
	if g.tick_count<d.impact:return
	# Clear before impact because a blast can also kill its own caster.
	note("impact")
	pending={}
	g.resolve_spell(d.id,d.p,d.origin,side)

func pack():
	return pending.duplicate()

func restore(data):
	pending={}
	if data.is_empty() or !valid(data):return
	pending=data.duplicate()
	var d=pending
	var u=g.by_id(d.caster)
	var age=g.tick_count-d.start
	var span0=d.release-d.start
	if !d.launched and u:
		g.fx.casting.windup(g.fx,u,d.p,d.id,span0*STEP,age/float(span0))
		if age>=span0-LIFT:
			u.anim.play("cast",.0,2.)
			u.anim.seek((age-span0+LIFT)*2.*STEP,true)
	elif d.launched:
		var flight=d.impact-d.release
		g.fx.casting.resume(g.fx,u,d.p,d.id,flight*STEP,(g.tick_count-d.release)/float(flight),d.origin)
	if u and !d.launched and !g.mixbus.muted:g.mixbus.chant_now(d.id,d.voice,age*STEP)
	g.vignette.cue(d,true)
	note("restore")
