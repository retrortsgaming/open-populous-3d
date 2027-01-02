extends "res://save_world.gd"

const Chapter=preload("res://chapter_save.gd")
const Catalogue=preload("res://catalogue.gd")
const Pose=preload("res://save_pose.gd")
const Lens=preload("res://save_lens.gd")
const Manifest=preload("res://save_manifest.gd")
const Fields=preload("res://save_omens.gd")
const Covenant=preload("res://covenant.gd")
const Covert=preload("res://turncoat.gd")
const Worship=preload("res://worship.gd")
const MAIN=["page_index","next_unit_id","next_shot","tracking","bridge_mark","centre","focus",
	"distance","zoom","yaw","bearing","armed","mana","hp","elapsed","ranked","hold","player_count",
	"next_wave","wave","dead","respawn","ready_time","training","regen","limit","step_bank",
	"ai_timer","intro","hit_time","home_flash","hostile","minimap","report","clickmark","marking","testing"]
const HARBOR=["next_id","current","revision","event","rides","landings","wrecks","diverted","port_timer"]
const ORACLE=["pulse","score","mode","next","age","tick","dominant","made","report"]
# The spring lifting the camera over a ridge is presentation state.
# Preserve its motion, but leave occlusion meshes to the new scene.
const SIGHT=["last","prev","previous_axis","previous_distance","previous_rev","support","wanted"]
const FOLLOW=["follow_id","follow_p"]
const BATTLE=["swings","connects","misses","interrupted","locks","forced"]
const PROJECTILES=["launches","contacts","misses","cast_count"]
const LIMIT_UNITS=1024
const LIMIT_SITES=4096

func _init(game):
	super(game)

# Both actor dictionaries have a small view layer. Strip those handles from
# one native recursive snapshot. All remaining fields, including commands
# introduced later, keep their exact simulation values.
const VIEW=["node","o","model","anim","body","grip","pack","halo","rig","cloth","skin0","skin1","kit"]
# The deep copy of an army is most of the snapshot. Nothing changes while the
# main thread waits here, so four workers may read it side by side.
const SHARES=4
var solo=false # tests compare the plain copy with the shared one
func copies(list)->Array:
	if solo or list.size()<64:return bare(list)
	var parts=[]
	parts.resize(SHARES)
	var many=ceili(list.size()/float(SHARES))
	var job=func(k):parts[k]=bare(list.slice(k*many,(k+1)*many))
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(job,SHARES,SHARES,true))
	var result=[]
	for part in parts:
		if part==null:return bare(list)
		result.append_array(part)
	return result

func bare(list)->Array:
	var result=list.duplicate(true)
	for data in result:
		for key in VIEW:data.erase(key)
	return result

func actors(list,basin=false):
	if !basin and g.get("crowd"):g.crowd.sync_all()
	var result=copies(list)
	for i in list.size():
		var u=list[i]
		var data=result[i]
		data._play=phase(u.anim)
		data._pose=u.o.transform if basin else u.node.transform
		if !basin and Pose.active(u):data._bones=Pose.capture(u.model)
	return result

func phase(clip):
	var anim=clip.current_animation
	var position=clip.current_animation_position if anim!="" else 0.
	var speed=clip.get_playing_speed()/maxf(absf(clip.speed_scale),.00001)
	return [anim,position,speed]

func seek_clip(clip,play):
	var name=play[0]
	if name!="" and clip.has_animation(name):
		# Reverse ladder cycles must start at the far end. Starting a
		# negative-rate clip at zero can immediately finish it before seek.
		clip.play(name,0.,play[2],play[2]<.0)
		clip.seek(play[1],true,true)

func movie(u,data):
	if data._play[0]=="aboard" and g.fleet:g.fleet.art.sit(u)
	seek_clip(u.anim,data._play)
	data.erase("_play")
	data.erase("_pose")

func id_list(group):
	var ids=[]
	for u in group:
		if u and u.hp>0 and g.roster.has(u.id):ids.append(u.id)
	return ids

func by_id(ids):
	var group=[]
	for id in ids:
		var u=g.by_id(id)
		if u:group.append(u)
	return group

# Movement around a camp is governed by Omens. A runner's display clip
# and short blend are local to the camera and never enter its decisions.
func camp_motion():
	var result={}
	for s in g.omens.settlers:
		if s.state!="free":continue
		var guest=g.omens.view.guests.get(s.id)
		if !guest or !guest.node.visible or guest.get("motion",-2.)<g.elapsed-.18:continue
		if guest.anim.current_animation not in ["Running","idle"]:continue
		result[s.id]={"motion":guest.motion,"_play":phase(guest.anim),
			"_pose":guest.node.transform,"_bones":Pose.capture(guest.node)}
	return result

static func valid_guests(data):
	var saved=data.camp_motion
	if !(saved is Dictionary) or saved.size()>9 or !data.has("omens"):return false
	for id in saved:
		var row=saved[id]
		if !Fields.integer(id,1,9) or !pose(row) or !row.has("_bones"):return false
		if !Fields.real_number(row.get("motion")) or row._play[0] not in ["Running","idle"]:return false
		if !data.omens.settlers.any(func(s):return s.id==id and s.state=="free"):return false
	return true

func restore_guests(saved,immersed):
	var guests=g.omens.view.guests
	for id in saved:
		if guests.has(id):guests[id].motion=saved[id].motion
	g.omens.render()
	# A submerged guest has left the camp and transferred to a solver.
	# The old tick-count reconstruction is retained for earlier slots.
	if !immersed.is_empty():g.bodies.restore_neutral(immersed)
	for body in g.bodies.falls:
		if body.neutral and body.wet and is_instance_valid(body.node):
			body.node.visible=g.distance<70. and g.visible_at(body.actor.p)
			if immersed.is_empty():body.render(clampf(g.step_bank/.025,.0,1.))
	for id in saved:
		var guest=guests.get(id)
		if !guest or !guest.node.visible:continue
		var row=saved[id]
		guest.node.transform=row._pose
		seek_clip(guest.anim,row._play)
		Pose.blend(guest.node,guest,row._bones)

func capture():
	# Nothing in the match moves until this function returns.
	var rows={}
	var aside=-1
	if !solo and g.units.size()>=64:aside=WorkerThreadPool.add_task(func():rows.merge(map_rows(g.world,g.climate)),true)
	var crew=actors(g.units)
	if aside>=0:WorkerThreadPool.wait_for_task_completion(aside)
	if !rows.has("woods"):rows=map_rows(g.world,g.climate)
	var data={"seed":g.map_seed,"long":g.expedition,"main":keys(g,MAIN),
		"rng":g.unit_rng.state if g.get("unit_rng") else 0,"tick":g.get("tick_count"),"terrain":image_bytes(g.world,rows),"climate":climate(g.climate,rows),
		"units":crew,"chosen":id_list(g.chosen),"groups":{},"flights":records(g.flights),
		"gates":records(g.gates),"lab":records(g.lab_sites),"lodges":records(g.lodges),
		"oracle":keys(g.basin,ORACLE),"troops":actors(g.basin.troops,true),
		"oracle_rng":g.basin.rng.state,
		"rites":g.rites.snapshot(),"bodies":{},"outposts":{},"campaign":{}}
	# Original dwellings and replacements can occupy the same plot.
	# Keep their identities separate even when every footprint matches.
	var originals={}
	for d in g.dwellings:
		if is_instance_valid(d.node):originals[d.node]=true
	for i in g.lodges.size():
		var node=g.lodges[i].node
		data.lodges[i].original=g.expedition or (is_instance_valid(node) and originals.has(node))
	for key in g.groups:data.groups[key]=id_list(g.groups[key])
	if !g.vips.is_empty():data.vips=g.vips.duplicate(true)
	Chapter.capture(g,data)
	if g.get("lesson"):data.guidance=g.lesson.snapshot().duplicate(true)
	if g.get("incantation"):
		data.incantation=g.incantation.pack().duplicate(true)
		data.chant_history=g.incantation.history.duplicate()
	if g.get("rally"):data.rally=g.rally.snapshot().duplicate(true)
	if g.get("mage"):data.mage=g.mage.snapshot()
	if g.get("covenant"):
		var links=g.covenant.snapshot()
		if !links.is_empty():data.covenant=links
	if g.get("twin"):data.rival=g.twin.snapshot()
	if g.get("covert") and g.expedition:data.covert=g.covert.snapshot()
	Worship.capture(g,data)
	data.lenses=Lens.capture(g)
	if g.get("scout"):data.scout=g.scout.snapshot()
	data.battle=keys(g.combat,BATTLE)
	data.battle.shots=keys(g.combat.arrows,PROJECTILES)
	data.battle.lookout=g.combat.watch.fired
	# A staggered front can owe one simulation step to a reinforcement.
	# A unit killed or converted since its turn has no pending front step.
	data.battle.next_step={}
	if !g.combat.next_step.is_empty():
		for u in data.units:
			if u.has("front") and g.combat.next_step.has(u.id):data.battle.next_step[u.id]=true
	if g.get("sight") and g.sight.last.is_finite():
		data.eye=keys(g.sight,SIGHT)
		if "follow_id" in g.sight:data.eye.merge(keys(g.sight,FOLLOW))
		if "pan_height" in g.sight:data.eye.pan_height=g.sight.pan_height
	if g.get("waypoints"):
		data.queue=g.waypoints.owners.keys()
		data.warning=g.waypoints.warning
	if g.get("bodies") and g.bodies.has_method("snapshot"):data.bodies=g.bodies.snapshot()
	if g.get("outposts") and g.outposts.has_method("pack"):data.outposts=g.outposts.pack()
	for key in ["casting","omens","water"]:
		if g.get(key) and g.get(key).has_method("pack"):data[key]=g.get(key).pack().duplicate(true)
	# Aftermath.snapshot() owns a detached copy, including breaker lanes.
	# Avoid duplicating hundreds of event dictionaries again on this frame.
	if g.get("aftermath"):data.aftermath=g.aftermath.snapshot()
	if g.get("wildlife"):data.wildlife=g.wildlife.snapshot()
	if g.get("flightlife"):
		var birds=g.flightlife.snapshot()
		if !birds.is_empty():data.flightlife=birds
	if g.works and !g.works.rows.is_empty():data.lab_works=g.works.pack()
	if data.has("omens"):
		data.camp_motion=camp_motion()
		var immersed=g.bodies.neutral_snapshot()
		if !immersed.is_empty():data.immersed=immersed
	for key in ["salvos","contacts","dodges"]:
		if g.basin.get(key)!=null:data.oracle[key]=g.basin.get(key)
	if g.expedition:
		data.village=village(g.village)
		data.fleet=keys(g.fleet,HARBOR)
		# More than one craft selected, and the craft in the groups on the number keys.
		if g.fleet.squad.size()>1:data.fleet.squad=g.fleet.squad.duplicate()
		var teams={}
		for key in g.fleet.teams:
			var ids=g.fleet.teams[key].filter(func(id):return g.fleet.registry.has(id))
			if !ids.is_empty():teams[key]=ids
		if !teams.is_empty():data.fleet.teams=teams
		data.fleet.items=records(g.fleet.items)
		for c in data.fleet.items:
			if !c.has("reef"):c.reef=.0
		data.fleet.pressure=g.fleet.deep.pressure
		if g.tide and g.tide.has_method("snapshot"):data.campaign=g.tide.snapshot()
	return data

static func identities(items,key,limit):
	if !(items is Array) or typeof(limit)!=TYPE_INT or limit<1:return false
	var seen={}
	for row in items:
		if !(row is Dictionary):return false
		var id=row.get(key)
		if typeof(id)!=TYPE_INT or id<1 or id>=limit or seen.has(id):return false
		seen[id]=true
	return true

static func pose(row):
	if !(row is Dictionary) or !Pose.Rig.valid_frame(row.get("_pose")):return false
	# Never merge saved primitive fields onto rebuilt scene handles.
	for key in VIEW:
		if row.has(key):return false
	if row.has("_bones") and !Pose.valid(row._bones):return false
	var play=row.get("_play")
	if !(play is Array) or play.size()!=3 or typeof(play[0]) not in [TYPE_STRING,TYPE_STRING_NAME]:return false
	return typeof(play[1])==TYPE_FLOAT and typeof(play[2])==TYPE_FLOAT and is_finite(play[1]) and is_finite(play[2])

# A released spell can finish after the caster falls. A chant that
# has not launched still needs its live caster. Neither restore path
# may charge the player or consume another voice variation.
static func valid_chant(data,ids):
	var chant=data.get("incantation",{})
	var history=data.get("chant_history",{})
	if !(history is Dictionary) or !preload("res://incantation.gd").valid_history(history):return false
	if !(chant is Dictionary) or !preload("res://incantation.gd").valid(chant):return false
	if chant.is_empty():return true
	if !chant.has_all(["id","p","origin","caster","start","release","impact","voice","launched","paid"]):return false
	if !Catalogue.ACTIONS.has(chant.id) or Catalogue.ACTIONS[chant.id].kind!="spell":return false
	if !history.has(chant.id) or history[chant.id]<1:return false
	if !Fields.point(chant.p) or !Fields.point(chant.origin) or !Fields.integer(chant.voice,0,2):return false
	if typeof(chant.paid)!=TYPE_BOOL or typeof(chant.launched)!=TYPE_BOOL:return false
	if !Fields.integer(chant.caster,1,data.main.next_unit_id-1):return false
	if typeof(data.get("tick"))!=TYPE_INT or !Fields.integer(chant.start,0,data.tick):return false
	if typeof(chant.impact)!=TYPE_INT or chant.impact<=data.tick or chant.impact-chant.start>100:return false
	if !Fields.integer(chant.release,chant.start,chant.impact) or chant.launched!=(data.tick>=chant.release):return false
	if !ids.has(chant.caster):return chant.launched
	var caster=ids[chant.caster]
	return caster.hero and !caster.team and (chant.launched or caster.hp>.0)

# A target can disappear on the same tick as a snapshot. Preserve the
# pending command and let combat recheck eligibility on the next step.
static func valid_approach(item):
	if !(item is Dictionary):return false
	if item.is_empty():return true
	if !Catalogue.ACTIONS.has(item.get("id")) or Catalogue.ACTIONS[item.id].kind!="spell":return false
	if !Fields.point(item.get("p")) or !Fields.point(item.get("goal")):return false
	if !Fields.integer(item.get("tries"),0,3) or typeof(item.get("replan"))!=TYPE_BOOL:return false
	return typeof(item.get("caster"))==TYPE_INT and item.caster>0 and typeof(item.get("expires"))==TYPE_INT and item.expires>=0

# Climate creates exactly three coastal skiffs even when no navy exists.
# Other wrecks refer to a fleet hull that's been removed from the roster.
static func valid_wrecks(water,long_map):
	if !(water is Dictionary) or !(water.get("lost") is Dictionary):return false
	if !identities(water.get("wrecks"),"id",water.get("next")):return false
	if typeof(water.get("launches"))!=TYPE_INT or water.launches!=water.next-1:return false
	for index in water.lost:
		if !Fields.integer(index,0,2) or water.lost[index]!=true:return false
	for item in water.wrecks:
		if !Fields.integer(item.get("island"),-1,2) or !Fields.point(item.get("p")):return false
		if item.island==-1 and !long_map:return false
		if item.island>=0 and !water.lost.has(item.island):return false
		if !Fields.integer(item.get("team"),0,1) or !(item.get("pose") is Transform3D) or !item.pose.is_finite():return false
		if !Lens.fraction(item.get("fade",.0)) or typeof(item.get("depth",false))!=TYPE_BOOL:return false
		if !Lens.fraction(item.get("reef",.0)):return false
		for key in ["rudder","flag"]:
			if !Fields.real_number(item.get(key,.0)) or absf(item.get(key,.0))>PI:return false
		if typeof(item.get("air"))!=TYPE_BOOL or typeof(item.get("impact"))!=TYPE_BOOL:return false
		for field in ["age","scale","angle"]:
			if !Fields.real_number(item.get(field)):return false
	return true

# Files that predate a change to the map generator may still have a
# valid checksum and dimensions. Check each variable-length row before
# handing it to terrain editing, collision rebuilding or scene placement.
static func valid_map_rows(data):
	var w=data.terrain
	if !(w.near is Dictionary) or !(w.material is Dictionary):return false
	if !(w.occupied is Array) or !(w.edits is Array) or !(data.climate.woods is Array):return false
	for footprint in w.occupied:
		if !(footprint is Array) or footprint.size()<2 or !Fields.point(footprint[0]):return false
		if !Fields.real_number(footprint[1]) or footprint[1]<.0 or footprint[1]>128.:return false
	for edit in w.edits:
		if !(edit is Array) or edit.size()!=4 or !Fields.real_number(edit[0]) or !Fields.real_number(edit[3]):return false
		if !(edit[1] is Array) or !(edit[2] is Vector2i):return false
		for row in edit[1]:
			if !(row is Array) or row.size()!=5 or typeof(row[0])!=TYPE_INT or typeof(row[1])!=TYPE_INT:return false
			if !Fields.real_number(row[2]) or !Fields.real_number(row[3]) or !Fields.real_number(row[4]):return false
	if !(w.get("clearings",[]) is Array):return false
	for row in w.get("clearings",[]):
		if !(row is Array) or row.size()!=3 or !Fields.point(row[0]) or !Fields.real_number(row[1]) or !Fields.real_number(row[2]):return false
	for tree in data.climate.woods:
		if !(tree is Array) or tree.size()!=3 or !Fields.point(tree[0]) or typeof(tree[1])!=TYPE_BOOL:return false
		if tree[2]!=null and !Fields.real_number(tree[2]):return false
	for tower in data.climate.towers:
		if !Fields.integer(tower.get("gate",-1),-1,data.gates.size()-1):return false
		if !Fields.point(tower.get("p")) or !Fields.real_number(tower.get("hp")) or !Fields.real_number(tower.get("clock")):return false
		if !preload("res://sentry.gd").valid_crew(tower):return false
	for key in ["focus","centre"]:
		if !Fields.point(data.main[key]):return false
	for key in ["distance","zoom","yaw","bearing","step_bank","mana","hp"]:
		if !Fields.real_number(data.main[key]):return false
	for value in data.main.ready_time.values():
		if !Fields.real_number(value):return false
	if !(data.main.training is Array):return false
	for item in data.main.training:
		if !(item is Dictionary) or !Catalogue.ACTIONS.has(item.get("role")):return false
		if Catalogue.ACTIONS[item.role].kind!="train" or !Fields.real_number(item.get("left")):return false
	return true

# A loaded hand with timber resumes its delivery before starting the
# next order. The grove index is zero-based and may now be depleted.
static func valid_deliveries(data):
	var v=data.village
	var trees={}
	var buildings={}
	for lot in v.groves:
		if trees.has(lot.i) or !Fields.point(lot.get("p")):return false
		if !Fields.real_number(lot.get("base")) or !Fields.real_number(lot.get("grow")):return false
		if !Fields.integer(lot.get("stock"),0,16) or typeof(lot.get("reserve"))!=TYPE_INT:return false
		trees[lot.i]=true
	for site in v.sites:buildings[site.id]=true
	for u in data.units:
		if typeof(u.get("haul_blocked",false))!=TYPE_BOOL:return false
		var job=u.get("after_delivery",{})
		if !(job is Dictionary):return false
		if job.is_empty():continue
		if u.role!="hand" or u.ship or u.get("auto_work")!=true or u.get("task") not in ["","return"]:return false
		if !Fields.real_number(u.get("cargo")) or u.cargo<=0 or typeof(job.get("id"))!=TYPE_INT:return false
		match job.get("kind"):
			"wood":
				if !trees.has(job.id):return false
			"site":
				if !buildings.has(job.id):return false
			_:return false
	return true

# A ruined outpost can share the radius or gate of its replacement.
# Gate ownership can also change after the original commission. The
# village, not the current gate occupant, owns the completed lookout.
static func valid_outposts(data):
	var occupied={}
	var commissioned={}
	if data.long:
		for site in data.village.sites:
			if !site.has("outpost"):continue
			if site.get("kind")!="lookout" or !Fields.integer(site.outpost,0,data.gates.size()-1):return false
			if site.get("state")=="ruin":continue
			if site.get("state") not in ["building","ready"] or occupied.has(site.outpost):return false
			var gate=data.gates[site.outpost]
			if !(gate is Dictionary) or !Fields.point(gate.get("p")) or !Fields.point(site.get("p")):return false
			var gap=site.p.distance_to(gate.p)
			if gap<4.499 or gap>8.601:return false
			occupied[site.outpost]=true
			if site.state=="ready":commissioned[site.id]=site
	for tower in data.climate.towers:
		if !tower.has("outpost"):continue
		if !(tower.get("site") is int) or !commissioned.has(tower.site):return false
		var site=commissioned[tower.site]
		if !(tower.outpost is int) or tower.outpost!=site.outpost or tower.get("gate")!=-1:return false
		if tower.get("p")!=site.p or tower.get("team")!=site.get("team"):return false
		commissioned.erase(tower.site)
	return commissioned.is_empty()

# A repair stand can finish folding after its worker has gone.
# Keep the last contact point and the short independent reveal time.
static func valid_jigs(jigs):
	if !(jigs is Dictionary):return false
	for id in jigs:
		if typeof(id)!=TYPE_INT or id<=0:return false
		var jig=jigs[id]
		if !(jig is Dictionary) or !Fields.point(jig.get("foot")) or !Fields.integer(jig.get("age"),1,12):return false
	return true

# A projectile can outlive its target. Check the allocated wolf ID range,
# never a human with the same ID or just the current set of live wolves.
static func valid_wolf_shot(f,last:int)->bool:
	if !Fields.integer(f.get("target"),1,last) or f.get("arm") not in ["arrow","flare","volley"]:return false
	if typeof(f.get("cast"))!=TYPE_BOOL or f.cast!=(f.arm=="flare"):return false
	if typeof(f.get("whistle"))!=TYPE_BOOL or !Fields.integer(f.get("side"),0,1):return false
	if typeof(f.get("caster"))!=TYPE_INT or f.caster<=0:return false
	if !Fields.real_number(f.get("damage")) or f.damage<.0:return false
	if !Fields.real_number(f.get("age")) or !Fields.real_number(f.get("duration")):return false
	if f.age<.0 or f.age>=f.duration or !Fields.point(f.get("q")):return false
	for k in ["from","to","arc"]:
		if !(f.get(k) is Vector3) or !f[k].is_finite():return false
	return f.get("tint") is Color

static func valid_wolf_orders(u,last:int)->bool:
	# A retreat or failed path clears the ID before its targeting mode.
	if u.get("pin_type")=="wolf" and (last<1 or !Fields.integer(u.get("pin"),0,last)):return false
	if u.get("foe_type")=="wolf" and (last<1 or !Fields.integer(u.get("foe"),0,last)):return false
	if u.get("action_type")!="wolf":return true
	if last<1 or !Fields.real_number(u.get("delay")) or u.delay<.0:return false
	# On release target becomes -1, even while the swing is recovering.
	# Aboard the clock of the shot is kept by the craft.
	if u.delay==.0:return Fields.integer(u.get("target"),-1,-1) or u.ship!=0 and Fields.integer(u.get("target"),1,last)
	return Fields.integer(u.get("target"),1,last)

# The origin stays with its producer, including during a temporary trance.
# Negative ticks stagger a raid's arrivals inside a single doorway.
static func valid_departure(actor,sources)->bool:
	var route=actor.egress
	var id=route.get("id")
	if route.size()!=5 or typeof(id)!=TYPE_INT or id<1 or !sources.has(id):return false
	var source=sources[id]
	if source.get("team")!=actor.get("home_team",actor.team) or !Fields.point(source.get("p")):return false
	if !Fields.integer(route.get("total"),1,200) or !Fields.integer(route.get("tick"),-320,route.total-1):return false
	for key in ["from","to"]:
		if !Fields.point(route.get(key)) or route[key].distance_squared_to(source.p)>4.501*4.501:return false
	return true

# A watchfire is one shared anchor attached to ordinary individual routes.
# A mixed plan, a future ignition tick or a nonfinite fire point would
# otherwise survive a successful queue restore.
static func valid_watchfire(plan,tick,span):
	if !(plan is Dictionary):return false
	if !plan.has("fire") and !plan.has("lit"):return true
	if !Fields.point(plan.get("fire")) or !Fields.integer(plan.get("lit"),-1,tick):return false
	if absf(plan.fire.x)>span*.5+.001 or absf(plan.fire.y)>span*.25-7.+.001:return false
	if !(plan.get("marks") is Array) or plan.marks.size()!=1 or !Fields.point(plan.marks[0]):return false
	if typeof(plan.get("loop"))!=TYPE_BOOL or plan.loop:return false
	return Fields.integer(plan.get("index"),0,0) and Fields.integer(plan.get("direction"),1,1)

# A hall destroyed during training loses its flag. Its old recruits still
# carry the original producer ID while they finish their paid training.
static func valid_rallies(data)->bool:
	var row=data.get("rally",{})
	var span=256.
	if data.has("stage_index"):span=float(preload("res://campaign_planets.gd").profile(data.stage_index).span)
	if !(row is Dictionary) or !preload("res://muster_flag.gd").valid_snapshot(row,span,span*.25-7.):return false
	if data.long and row.get("home_selected",false):return false
	var flags=row.get("points",{})
	if !(data.main.training is Array):return false
	var queued={}
	for job in data.main.training:
		if !(job is Dictionary):return false
		# Legacy jobs had no producer and use the original spawn rule.
		var source=job.get("producer",0)
		if typeof(source)!=TYPE_INT or source<0:return false
		if source:queued[source]=true
	var departures=[]
	for actor in data.units:
		if !valid_watchfire(actor.get("chain",{}),data.get("tick",0),span):return false
		if !actor.has("egress"):continue
		if !(actor.egress is Dictionary):return false
		if actor.egress.has("way"):
			# Out of a prison. Such a road belongs to no building.
			if !preload("res://prison.gd").valid_way(actor.egress):return false
		elif !actor.egress.is_empty():departures.append(actor)
	if flags.is_empty() and queued.is_empty() and departures.is_empty():return true
	var sources={}
	if data.long:
		for site in data.village.sites:
			if site.get("kind") in ["hearth","hall","dyehouse"] and site.get("state") in ["ready","ruin"]:
				sources[site.id]=site
	else:
		const Globe=preload("res://globe.gd")
		sources[1]={"team":0,"state":"ready","p":Globe.DEFAULT_BASE}
		sources[2]={"team":1,"state":"ready","p":Globe.DEFAULT_RED}
	for id in flags:
		if !sources.has(id) or sources[id].get("team")!=0 or sources[id].state!="ready":return false
	for id in queued:
		if !sources.has(id) or sources[id].get("team")!=0:return false
	for actor in departures:
		if !valid_departure(actor,sources):return false
	return true

# Store only stable lesson IDs. Which objective to offer next is a
# live gameplay question, so no outstanding dialog or audio is queued.
static func valid_guidance(record):
	if !(record is Dictionary) or record.size()!=2:return false
	if !(record.get("enabled") is bool) or !(record.get("heard") is Array):return false
	if record.heard.size()>256:return false
	var seen={}
	for cue in record.heard:
		if !(cue is String) or cue.length()>64 or seen.has(cue):return false
		seen[cue]=true
	return true

# This validator also runs on the save worker after the temporary
# file is decoded. All dependencies must be data-only static functions.
func check(data,reading=false):
	return schema(data,reading)

static func loadable(data):
	return schema(data,true)

static func schema(data,reading):
	# A broken or partial record must fail before touching a live match.
	if !(data is Dictionary) or !data.has_all(["seed","long","main","rng","terrain","climate","units","chosen",
		"groups","flights","gates","lab","lodges","oracle","troops","oracle_rng","rites",
		"bodies","outposts","campaign"]):return false
	if data.has("omens") and !Fields.valid(data.omens):return false
	if reading and data.has("camp_motion") and !valid_guests(data):return false
	if reading and data.has("immersed"):
		if !data.has("omens") or !preload("res://bodies.gd").valid_neutral(data.immersed,data.omens.settlers):return false
	if typeof(data.get("tick",0))!=TYPE_INT or data.get("tick",0)<0:return false
	if typeof(data.seed)!=TYPE_INT or data.seed<1 or data.seed>999999 or typeof(data.long)!=TYPE_BOOL:return false
	for field in ["main","terrain","climate","groups","oracle","rites","bodies","outposts","campaign"]:
		if !(data[field] is Dictionary):return false
	for field in ["units","chosen","flights","gates","lab","lodges","troops"]:
		if !(data[field] is Array):return false
	if data.has("casting") and !valid_approach(data.casting):return false
	if !Chapter.valid(data):return false
	if data.has("guidance") and !valid_guidance(data.guidance):return false
	if data.has("aftermath") and !preload("res://aftermath.gd").is_valid(data.aftermath):return false
	if data.has("water") and !valid_wrecks(data.water,data.long):return false
	if data.has("flightlife"):
		if !(data.flightlife is Dictionary) or !preload("res://flightlife.gd").is_valid(data.flightlife,data.get("tick",0)):return false
	var pack=data.get("wildlife",{})
	if !(pack is Dictionary) or !preload("res://forest_pack.gd").valid_snapshot(pack,data.get("stage_index",-1)):return false
	var last_wolf=pack.get("next_id",1)-1
	if data.units.size()>LIMIT_UNITS or data.gates.size()!=(4 if data.long else 2):return false
	if !identities(data.flights,"serial",data.main.get("next_shot",0)):return false
	for shot in data.flights:
		if shot.get("kind")=="fireball" and !preload("res://mage.gd").valid_ball(shot):return false
		if shot.get("kind")=="wolf" and !valid_wolf_shot(shot,last_wolf):return false
		if shot.get("kind")!="fissure":continue
		if !Fields.point(shot.get("q")) or !Fields.real_number(shot.get("age")) or shot.age>=.0:return false
		if !Fields.real_number(shot.get("duration")) or shot.duration!=.0:return false
	if !identities(data.climate.get("towers"),"id",data.climate.get("next_tower",0)):return false
	if !identities(data.rites.get("zones"),"token",data.rites.get("next",0)):return false
	if typeof(data.main.get("next_unit_id"))!=TYPE_INT or data.main.next_unit_id<1:return false
	for wolf in pack.get("wolves",[]):
		if wolf.target>=data.main.next_unit_id:return false
	if !data.main.has_all(MAIN) or !data.climate.has_all(WEATHER) or !data.oracle.has_all(ORACLE):return false
	if !data.climate.has_all(["towers","rng","woods","next_tower"]):return false
	if !(data.main.ready_time is Dictionary) or !data.main.ready_time.has_all(Catalogue.BASE44):return false
	if data.main.page_index not in Catalogue.order(data.long):return false
	if data.main.armed!="" and !Catalogue.ACTIONS.has(data.main.armed):return false
	if typeof(data.main.elapsed)!=TYPE_FLOAT or !is_finite(data.main.elapsed) or data.main.elapsed<.0:return false
	var w=data.terrain
	if !w.has_all(ROOTS) or !w.has_all(["rng","heights","chart","trail","sizes","cleared","near","material"]):return false
	if !(w.heights is PackedByteArray) or w.heights.size()!=512*256*4:return false
	if typeof(w.get("sole_records",false))!=TYPE_BOOL:return false
	if !(w.trail is PackedByteArray) or w.trail.size()!=2048*1024:return false
	if !(w.chart is PackedByteArray) or w.chart.size()!=240*176*3:return false
	if !(w.sizes is PackedFloat64Array) or !(w.cleared is PackedByteArray) or w.cleared.size()!=w.sizes.size():return false
	if w.sizes.size()<1 or w.sizes.size()>32768:return false
	if data.troops.size()!=(144 if data.oracle.made else 0):return false
	var ids={}
	var long_charge=0
	for u in data.units:
		if !(u is Dictionary) or !u.has_all(["id","hero","role","team","p","ship","hp","route","index","_pose","_play"]):return false
		if typeof(u.id)!=TYPE_INT or reading and !pose(u):return false
		if typeof(u.hero)!=TYPE_BOOL or typeof(u.ship)!=TYPE_INT or typeof(u.get("transport",0))!=TYPE_INT:return false
		if u.has("front") and !Fields.integer(u.front,0,3):return false
		if typeof(u.get("mustered",false))!=TYPE_BOOL:return false
		# Saves from before workers found work by themselves have none of these.
		if !Fields.integer(u.get("idle",0),0,1000000) or typeof(u.get("own_work",false))!=TYPE_BOOL or !Fields.point(u.get("flagged",Vector2.ZERO)):return false
		if !Fields.real_number(u.hp) or (not data.long and (u.ship or u.get("transport",0))):return false
		if data.has("omens") and !Fields.actor(u):return false
		if !valid_wolf_orders(u,last_wolf) or !Covenant.valid_actor(u,data.get("tick",0)):return false
		var turning=u.get("spell_left",.0)
		var lock=u.get("cast",.0)
		if !Fields.real_number(u.get("spell_facing",.0)) or !Fields.real_number(turning) or turning<.0:return false
		if !Fields.real_number(lock) or lock<.0:return false
		# Ordinary ritual turns end at .31 s and the longest melee lock is .949 s.
		# Only the one validated paid or practice chant may exceed these limits.
		if turning>.3101 or lock>1.0001:
			if long_charge!=0:return false
			long_charge=u.id
		if !(u.p is Vector2) or !u.p.is_finite() or u.team not in [0,1] or ids.has(u.id) or u.id<=0 or u.id>=data.main.next_unit_id:return false
		if !(u.route is PackedVector2Array) or !(u._pose is Transform3D):return false
		if reading and !Manifest.route(u):return false
		if u.role not in ["hand","guardian","slinger","mender","navigator","echo","turncoat","mage"]:return false
		if (u.role=="turncoat" and !data.long) or !Covert.valid_actor(u,data.get("tick",0)):return false
		ids[u.id]=u
	if !(data.get("battle",{}) is Dictionary):return false
	var deferred=data.get("battle",{}).get("next_step",{})
	if !(deferred is Dictionary) or deferred.size()>ids.size():return false
	for id in deferred:
		if typeof(id)!=TYPE_INT or !ids.has(id) or !ids[id].has("front"):return false
		if typeof(deferred[id])!=TYPE_BOOL or !deferred[id]:return false
	if !preload("res://mage.gd").valid(data.get("mage",{}),ids):return false
	if !valid_chant(data,ids):return false
	if !Worship.valid(data,ids):return false
	if !Covenant.valid_snapshot(data.get("covenant",{}),ids,data.get("tick",0)):return false
	if long_charge:
		var waiting=data.get("incantation",{})
		if waiting.is_empty() or waiting.launched or waiting.caster!=long_charge:return false
		var left=waiting.release-data.tick
		var actor=ids[long_charge]
		if actor.get("spell_left",.0)>(left+5)*.025+.0001:return false
		if actor.get("cast",.0)>(left+24)*.025+.0001:return false
	if reading:
		if !Fields.references(data.get("queue",[])) or !Fields.real_number(data.get("warning",.0)):return false
		if !preload("res://bodies.gd").valid_snapshot(data.bodies,ids):return false
		for u in data.troops:
			if !pose(u) or !u.has_all(["p","side","down","hp"]):return false
		var crew_ids={}
		for row in data.lodges:
			if !(row is Dictionary) or !Fields.point(row.get("p")):return false
			if !Fields.real_number(row.get("time")) or row.time<.0:return false
			if row.has("crew"):
				if data.long or !(row.crew is Dictionary):return false
				if !preload("res://construction.gd").valid_crew(row):return false
				var posts=data.outposts.get("ids")
				var uid="ground:house:"+str(row.p.x)+":"+str(row.p.y)
				if !(posts is Dictionary) or posts.get(uid)!=row.crew.site or crew_ids.has(row.crew.site):return false
				crew_ids[row.crew.site]=true
		for gate in data.gates:
			if !(gate is Dictionary) or !(gate.get("p") is Vector2) or !gate.has_all(["own","v","fight","name"]):return false
		for group in data.groups.values()+[data.chosen]:
			if !(group is Array):return false
			for member in group:
				if !ids.has(member):return false
		for key in ["water","omens","casting","eye","battle"]:
			if data.has(key) and !(data[key] is Dictionary):return false
		if data.has("eye") and data.eye.has("pan_height"):
			var lift=data.eye.pan_height
			if !Fields.real_number(lift) or lift< -1. or lift>24.:return false
		if data.has("eye") and (data.eye.has("follow_id") or data.eye.has("follow_p")):
			# The camera samples once per rendered frame. Its last tracked
			# actor may already have left during the next simulation tick.
			if !Fields.integer(data.eye.get("follow_id"),0,data.main.next_unit_id-1):return false
			if !Fields.point(data.eye.get("follow_p")):return false
			if !data.eye.follow_id and data.eye.follow_p!=Vector2.ZERO:return false
		if data.has("battle") and !(data.battle.get("shots") is Dictionary):return false
		if !valid_map_rows(data):return false
	for lab in data.lab:
		if !(lab is Dictionary) or lab.get("id") not in Catalogue.LAB or !Fields.point(lab.get("p")) or !Fields.real_number(lab.get("angle")):return false
	if data.long:
		if !(data.get("village") is Dictionary) or !(data.get("fleet") is Dictionary):return false
		var v=data.village
		if !v.has_all(CAMPS) or !(v.get("groves") is Array) or !(v.get("sites") is Array) or v.sites.size()>LIMIT_SITES:return false
		if !(v.get("needs") is Array) or v.needs.size()!=2 or !(v.needs[0] is Array) or !(v.needs[1] is Array):return false
		for lot in v.groves:
			if !(lot is Dictionary) or typeof(lot.get("i"))!=TYPE_INT or lot.i<0 or lot.i>=w.sizes.size():return false
		var f=data.fleet
		if !f.has_all(HARBOR) or !(f.get("items") is Array):return false
		if !identities(f.items,"id",f.next_id) or !identities(v.sites,"id",v.next_site):return false
		if !(f.get("squad",[]) is Array) or !(f.get("teams",{}) is Dictionary):return false
		for ids_of in f.get("teams",{}).values()+[f.get("squad",[])]:
			if !(ids_of is Array) or ids_of.any(func(id):return typeof(id)!=TYPE_INT):return false
		if reading:
			if !f.has("pressure") or !valid_deliveries(data):return false
			for site in v.sites:
				if !Fields.point(site.get("p")) or !Fields.integer(site.get("team"),0,1):return false
				if site.has("frame_birth") and (!Fields.integer(site.frame_birth,0,13) or site.get("state") not in ["upgrading","building"]):return false
				# An immediate upgrade can begin while the original house
				# is still fading in, including instant test-mode construction.
				if site.has("frame_done") and (!Fields.integer(site.frame_done,0,17) or site.get("state") not in ["ready","upgrading"]):return false
				if site.has("base_done") and (!Fields.integer(site.base_done,0,17) or site.get("state")!="ready"):return false
				if site.has("repair_jigs") and !valid_jigs(site.repair_jigs):return false
				if site.has("prefab") and typeof(site.prefab)!=TYPE_BOOL:return false
				if site.get("kind") not in ["hearth","lodge","hall","lookout","dyehouse","boatyard"] or site.get("state") not in ["ready","building","upgrading","ruin"]:return false
		if reading and !Chapter.village(data):return false
		if !Manifest.valid(f.items,ids,reading):return false
		if data.has("mission") and !preload("res://fleet.gd").valid_manifest(data.mission.voyagers,f.items):return false
	if !preload("res://lab_works.gd").valid(data.get("lab_works",[])):return false
	if !valid_rallies(data) or !valid_outposts(data):return false
	if data.has("rival") and !preload("res://twin_rival.gd").valid(data.rival,data):return false
	if !Covert.valid_snapshot(data.get("covert",{}),data):return false
	if !preload("res://fires.gd").valid_snapshot(data.rites.get("fires",{}),data):return false
	if reading and data.has("lenses") and !Lens.valid(data.lenses,ids,data.fleet.items if data.long else []):return false
	return true

func rebuild_units(data):
	# New art is skinned and equipped through the same path as live recruits.
	# Spawn at a known valid site before flooding the saved terrain, then
	# restore exact position, orientation, current animation time and cargo.
	var spawn=g.leader.p
	# The drawn crowd holds these bodies too.
	if g.get("crowd"):g.crowd.release_all()
	for u in g.units:
		u.node.visible=false
		u.node.queue_free()
	g.roster.clear()
	g.units.clear()
	g.chosen.clear()
	g.groups.clear()
	g.leader=null
	g.player_count=0
	if g.village:g.village.hand_count=[0,0]
	for copy in data.units:
		g.next_unit_id=copy.id
		var u=g.spawn(spawn,copy.team,copy.hero,copy.role)
		if copy.hero and !copy.team:g.leader=u
		u.node.transform=copy._pose
		u.merge(copy,true)
		if u.has("form"):preload("res://people.gd").body(g,u,u.form)
		movie(u,u)
		if u.has("pack") and is_instance_valid(u.pack):u.pack.visible=u.cargo>0
		if g.combat and g.combat.has_method("restore_unit"):g.combat.restore_unit(u)
		if u.role=="hand" and g.village and g.village.has_method("fit_tool"):g.village.fit_tool(u)
	g.chosen=by_id(data.chosen)
	for key in data.groups:g.groups[key]=by_id(data.groups[key])
	g.vips={}
	var vips=data.get("vips",{})
	if vips is Dictionary:
		for key in vips:
			if key is int and vips[key] is Array:g.vips[key]=vips[key].filter(func(role):return role is String and role in g.VIPS)
	if g.get("unit_rng"):g.unit_rng.state=data.rng

func boats(f,data):
	if f.slips:f.slips.forget()
	if f.raising:f.raising.forget()
	put(f,data,HARBOR)
	f.items=data.items
	f.registry.clear()
	f.deep.sync()
	f.deep.pressure=data.pressure
	for c in f.items:
		if !c.has("reef"):c.reef=.0
		f.registry[c.id]=c
	f.teams={}
	for key in data.get("teams",{}):f.teams[key]=data.teams[key].duplicate()
	f.gather(data.get("squad",[f.current]))
	for c in f.items:f.art.create(c,false)
	for c in f.items:
		if !c.has("raise"):continue
		# Built on from where the work stood.
		if !f.raising:c.erase("raise")
		elif !c.air:f.slips.again(c)
		else:f.raising.dress(c)
	if f.art.has_method("resume"):f.art.resume()
	else:
		for c in f.items:
			for id in c.passengers:
				var u=g.by_id(id)
				if u:
					u.halo.visible=false
					f.art.costume(u,true)
		f.art.render()

func basin(b,data):
	if data.oracle.made and !b.made:b.muster()
	put(b,data.oracle,ORACLE+["salvos","contacts","dodges"])
	b.rng.state=data.oracle_rng
	for i in b.troops.size():
		var u=b.troops[i]
		var copy=data.troops[i]
		u.o.transform=copy._pose
		u.merge(copy,true)
		movie(u,u)
		u.o.visible=u.down<=.0
		u.anim.active=false
	b.active=false
	b.visible=false
	if b.has_method("restored"):b.restored()

func hydrate(data):
	if data.seed!=g.map_seed or data.terrain.sizes.size()!=g.world.props.size():return false
	rebuild_units(data)
	put(g,data.main,MAIN)
	for id in Catalogue.fresh():
		if !g.ready_time.has(id):g.ready_time[id]=.0
	if g.get("tick_count")!=null:g.tick_count=data.tick if data.get("tick")!=null else roundi(g.elapsed*40.)
	surface(g.world,data.terrain)
	for j in g.gates.size():
		var gate=g.gates[j]
		gate.merge(data.gates[j],true)
		var tint=g.CYAN if gate.own>0 else (g.FIRE if gate.own<0 else g.GOLD)
		gate.orb.material_override=g.fx.gate_light(tint)
		gate.orb.position=g.gate_heart(gate)
	structures(data)
	if g.expedition:boats(g.fleet,data.fleet)
	basin(g.basin,data)
	# Older saves owe no steps. Never inherit debt from a previous map.
	g.combat.next_step=data.get("battle",{}).get("next_step",{}).duplicate()
	if data.has("battle"):
		put(g.combat,data.battle,BATTLE)
		put(g.combat.arrows,data.battle.shots,PROJECTILES)
		g.combat.watch.fired=data.battle.get("lookout",0)
	g.flights=data.flights
	g.mage.restore(data.get("mage",{}))
	g.rites.restore(data.rites)
	if g.get("bodies") and g.bodies.has_method("restore"):g.bodies.restore(data.bodies)
	if g.tide and g.tide.has_method("restore") and !data.campaign.is_empty():g.tide.restore(data.campaign)
	if !Chapter.restore(g,data):return false
	if g.get("rally") and !g.rally.restore(data.get("rally",{})):return false
	if g.get("covenant"):g.covenant.restore(data.get("covenant",{}))
	if g.get("covert"):g.covert.restore(data.get("covert",{}))
	if g.get("worship"):g.worship.restore(data)
	if g.get("twin"):g.twin.restore(data.get("rival",{}))
	for key in ["casting","omens","water"]:
		if data.has(key) and g.get(key) and g.get(key).has_method("restore"):g.get(key).restore(data[key])
	if g.get("incantation"):
		g.incantation.history=data.get("chant_history",{}).duplicate()
		g.incantation.restore(data.get("incantation",{}).duplicate(true))
	# The original skiff pose may already be riding a moving wave.
	# Sample the restored crests before drawing the paused game.
	if g.fleet:g.fleet.art.render()
	for u in g.units:
		if u.has("_bones"):Pose.resume(u)
		if u.has("egress") and !u.egress.is_empty() and g.get("rally"):
			g.rally.refresh_egress(u)
	if g.get("waypoints") and g.waypoints.has_method("resume"):
		g.waypoints.resume()
		if data.has("queue"):
			var ordered={}
			for id in data.queue:
				if g.waypoints.owners.has(id):ordered[id]=true
			ordered.merge(g.waypoints.owners)
			g.waypoints.owners=ordered
			g.waypoints.active=ordered.size()
			g.waypoints.warning=data.get("warning",.0)
	g.drag=null
	g.rotating=false
	g.pointed=null
	g.photo=false
	g.hud.visible=true
	g.shake.clear()
	if g.get("sight") and "pan_height" in g.sight:
		# Legacy records have no vertical integration to resume.
		g.sight.pan_height=float(data.get("eye",{}).get("pan_height",-1.))
	if g.get("sight") and data.has("eye"):
		put(g.sight,data.eye,SIGHT)
		if "follow_id" in g.sight:put(g.sight,data.eye,FOLLOW)
	# Resolve the pilot before climate places the balloon and the
	# camera reads its location. Older checkpoints orbit by time.
	if g.get("scout") and !g.scout.restore(data.get("scout")):return false
	g.camera_step(.0)
	g.tracking=data.main.tracking
	weather(g.climate,data.climate)
	if g.get("council"):g.council.rebuild()
	# Den protection depends on the restored settlements and camps. Older
	# records start a fresh grace period relative to the restored clock.
	if g.get("wildlife"):
		if !g.wildlife.restore(data.get("wildlife",{})):return false
		if !g.wildlife.art and !g.wildlife.wolves.is_empty():g.wildlife.render(.0)
	if g.get("aftermath"):g.aftermath.restore(data.get("aftermath",{}))
	if g.get("flightlife"):
		if !g.flightlife.restore(data.get("flightlife",{})):return false
		g.flightlife.render()
	if g.get("lanterns"):g.lanterns.render()
	if g.get("sight") and data.has("eye"):g.sight.reveal(.0,g.distance,true,false)
	g.basin.render(g.elapsed)
	g.rites.render()
	if g.get("omens"):restore_guests(data.get("camp_motion",{}),data.get("immersed",[]))
	g.draw_flights()
	g.marks.tick(.0)
	if g.get("covenant"):g.covenant.render()
	if data.has("lenses"):Lens.restore(g,data.lenses)
	g.mixbus.reset_stage()
	g.mixbus.hot=g.hostile>0 or g.home_flash>0
	if g.get("lesson"):g.lesson.restore(data.get("guidance",{}))
	return true
