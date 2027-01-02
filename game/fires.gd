extends RefCounted

# Fire and water share the same fixed game clock. A wet strip stays on the
# ground when the breaker moves on. Flames and their light never drift apart.
var g
var w
var spots=[]
var serial=1
var wet={}
var fire_views={}
var lamp_clock=.0
var afterglow=false
# How the next ground fire is drawn: "" as in build 44, "soft" without the big
# flare, "none" when the spell look shows the heat itself. Never saved.
var manner=""
const HEARTH_HOLD=2.15
const HEARTH_END=2.56
const SOAK=8.6
const RELIGHT=19.
const CAP=60

# A damaged building is identified by its own controller, stable ID and
# original point. A replacement on the same plot cannot inherit a fire.
const Fields=preload("res://save_omens.gd")
const ROOF_LIFE=5.8
const ROOF_DAMAGE=1.5
const KINDLING=["meteor","skyfire","fireball","firestorm","fire","lava","caldera","torch"]
const SITE_ROOFS=["lodge","hall","lookout","hearth","dyehouse","boatyard"]
const POST_ROOFS=["house","hall","hearth"]
# Below a fifth of its health a building burns by itself, whoever hit it. The
# flames come up over some seconds, stand higher the closer it is to falling,
# and do no harm of their own. Whoever mends it beats them down: nearly gone at
# three tenths, and a last hiss of steam. b.heat 0..1.3 is what is drawn,
# b.want where it is going. Rain keeps them low.
const WOUNDED=.20
const MENDED=.28
const HEAT_MAX=1.3
const HELD=ROOF_LIFE-.001

static func valid_point(p)->bool:
	return Fields.point(p) and absf(p.x)<=256. and absf(p.y)<=128.

static func between(v,low,high)->bool:
	return Fields.real_number(v) and v>=low and v<=high

static func valid_owner(b,data)->bool:
	if b.roof=="post":
		if !(data.get("outposts") is Dictionary):return false
		var ids=data.outposts.get("ids")
		if !(ids is Dictionary):return false
		var tail=":"+str(b.p.x)+":"+str(b.p.y)
		for kind in POST_ROOFS:
			for prefix in ["lab:","ground:"]:
				if ids.get(prefix+kind+tail)==b.owner:return true
		return false
	var site=b.roof=="site"
	var table=data.get("village" if site else "climate")
	if !(table is Dictionary):return false
	var list=table.get("sites" if site else "towers")
	if !(list is Array) or list.size()>4096:return false
	for row in list:
		if !(row is Dictionary) or row.get("id")!=b.owner:continue
		if row.get("p")!=b.p or !between(row.get("hp"),.000000001,999999.):return false
		if site:return row.get("kind") in SITE_ROOFS and row.get("state") in ["ready","upgrading"]
		return !row.get("site",0)
	return false

# Old ground-only snapshots have no roof or owner fields. Validate before
# instantiating the lamp or indexing a wet lane, even for direct restores.
static func valid_snapshot(saved,data=null)->bool:
	if !(saved is Dictionary):return false
	if saved.is_empty():return true
	if !Fields.integer(saved.get("next"),1,2147483647):return false
	var list=saved.get("spots")
	if !(list is Array) or list.size()>CAP:return false
	var ids={}
	var roofs={}
	for b in list:
		if !(b is Dictionary) or !Fields.integer(b.get("token"),1,saved.next-1) or ids.has(b.token):return false
		ids[b.token]=true
		if !valid_point(b.get("p")) or !between(b.get("height"),-2.,32.) or !between(b.get("size0"),.0001,12.):return false
		if !between(b.get("life"),.0001,86400.) or !between(b.get("age"),.0,b.life) or b.age>=b.life:return false
		if !between(b.get("out"),.0,.66) or b.out>=.66:return false
		if !b.has("roof") and !b.has("owner"):continue
		if b.get("roof") not in ["site","tower","post"] or !Fields.integer(b.get("owner"),1,2147483647):return false
		if b.has("heat") and (!between(b.heat,.0,HEAT_MAX+.0001) or !between(b.get("want"),.0,HEAT_MAX+.0001)):return false
		if b.life!=ROOF_LIFE or b.height<.3 or b.height>5. or b.size0>1.5:return false
		var key=b.roof+str(b.owner)
		if roofs.has(key) or (data!=null and !valid_owner(b,data)):return false
		roofs[key]=true
	var lanes=saved.get("wet")
	if !(lanes is Dictionary) or lanes.size()>4096:return false
	for id in lanes:
		var s=lanes[id]
		if !Fields.integer(id,1,2147483647) or !(s is Dictionary):return false
		if !valid_point(s.get("origin")) or !Fields.point(s.get("dir")) or !s.dir.is_normalized():return false
		if !between(s.get("width"),.001,32.) or !between(s.get("length"),.0,128.) or !between(s.get("life"),.0,SOAK):return false
		var limits=s.get("limits",{})
		if !(limits is Dictionary) or limits.size()>11:return false
		for lane in limits:
			if !Fields.integer(lane,0,10) or !between(limits[lane],-.38,s.length+.001):return false
	for field in ["lamps","timed"]:
		var lamps=saved.get(field,[])
		if !(lamps is Array) or lamps.size()>4096:return false
		var wet_lamp=field=="lamps"
		for lamp in lamps:
			if !(lamp is Array) or lamp.size()!=(3 if wet_lamp else 2) or !valid_point(lamp[0]):return false
			if !between(lamp[1],.0,RELIGHT if wet_lamp else 86400.):return false
			if wet_lamp and !between(lamp[2],.0,1.00001):return false
	return true

# A tower commissioned by a village has only one source of health. It
# burns as a site, never again as a lookout. Spells still own the first
# hit, and normal demolition owns debris and the ground-level aftermath.
var roofs={"site":{},"tower":{},"post":{}}

func owner(domain,id):
	match domain:
		"site":return g.village.registry.get(id) if g.village else null
		"tower":return g.combat.watch.get_id(id) if g.combat else null
		"post":
			for post in g.outposts.records:
				if post.id==id and post.alive:return post
	return null

func valid_target(domain,record):
	if !record or record.hp<=.0:return false
	if domain=="tower":return !record.get("site",0)
	if record.kind=="hearth":
		var side=record.team if domain=="site" else record.side
		if !side and (g.testing or g.hp<=.0):return false
		if side and g.get("mission") and g.mission.shields_rival():return false
	if domain=="site":
		return record.kind in SITE_ROOFS and record.state in ["ready","upgrading"] and g.village.health(record)>.0
	if !record.alive or record.kind not in POST_ROOFS:return false
	if !g.expedition and record.kind=="house" and !record.side:
		for lodge in g.lodges:
			if lodge.p==record.p and lodge.time>.0:return false
	if record.side==1 and g.get("twin") and g.twin.unfinished(record.p):return false
	return true

func rainy():
	# Smoothed weather and camera visibility are presentation only.
	return g.climate.law(g.elapsed,!g.shared)[3]>=.53

func roof_shape(domain,record):
	# Heights measured from the mesh's embedded foot, just below the peak.
	# Commissioned watchtowers have a smaller version at forward posts.
	if domain=="tower":return Vector2(3.83,.81)
	var site=domain=="site"
	match record.kind:
		"lookout":return Vector2(3.83,.81)*(g.village.OUTPOST_SCALE if record.has("outpost") else 1.)
		"hearth":return Vector2(1.32*(record.r/.91 if site else record.scale),1.02)
		"hall":return Vector2(.994*(1.44 if site else record.scale),.95)
		"boatyard":return Vector2(1.52,.7)
		"lodge","dyehouse":return Vector2(1.50*(record.r/.91 if record.get("original",false) else 1.045),.78)
	return Vector2(1.50*record.scale,.78)

func anchor(b):
	var r=owner(b.roof,b.owner)
	if !r or r.p!=b.p:return null
	if b.roof=="site":return g.village.visuals.get(r.id,{}).get("node")
	return r.tower if b.roof=="tower" else r.node

func burning(domain,id):
	var b=roofs[domain].get(id)
	return b!=null and b.out==.0

# Only the first eruption touches foundations. The central bed in the
# terrain shader fades from .52 to 1.04 metres. The surrounding dark crust
# and six scattered embers do not ignite intact houses or add impact damage.
func lava(p,side):
	if rainy():return
	const BED=.89
	if g.village:
		for s in g.village.sites:
			if !g.tribes.is_ally(s.team,side) and s.p.distance_to(p)<=BED+s.r:strike("site",s,"lava")
	for t in g.climate.towers:
		if !t.get("site",0) and !g.tribes.is_ally(t.team,side) and t.p.distance_to(p)<=BED+.47:strike("tower",t,"lava")
	for r in g.outposts.records:
		if r.alive and !g.tribes.is_ally(r.side,side) and r.p.distance_to(p)<=BED+r.scale*.91:strike("post",r,"lava")

func cool_lamp(domain,id):
	if domain=="post":return
	for t in g.climate.towers:
		if (domain=="tower" and t.id==id) or (domain=="site" and t.get("site",0)==id):
			t.timer=.0
			return

func strike(domain,r,cause):
	if cause in ["wave","tsunami","surf"]:
		quench(domain,r.id)
		return
	if cause not in KINDLING or !valid_target(domain,r):return
	if roofs[domain].has(r.id):
		var on=roofs[domain][r.id]
		# A new fire on a roof that burns for its wounds bites like any other.
		if on.has("heat") and on.out<=.0 and on.age>=HELD and !rainy():on.age=.0
		# Lightning can recharge the old lamp while this roof is still
		# steaming. Never let it flash back on as the steam clears.
		if roofs[domain][r.id].out>.0:cool_lamp(domain,r.id)
		return
	if w.altitude(r.p)<.015 or soaked(r.p) or rainy():
		cool_lamp(domain,r.id)
		return
	# A meteor may have just left a ground ember inside this footprint.
	# Reuse it instead of drawing two coincident lights or charging twice.
	var b=null
	for old in spots:
		if old.has("roof") or old.out>.0:continue
		if old.p.distance_squared_to(r.p)<.29:
			b=old
			break
	if !b:
		if !room():return
		b={"token":serial,"out":.0}
		serial+=1
		spots.append(b)
	var shape=roof_shape(domain,r)
	b.merge({"p":r.p,"age":.0,"life":ROOF_LIFE,"size0":shape.y,"height":shape.x,"roof":domain,"owner":r.id},true)
	roofs[domain][r.id]=b
	var v=fire_views.get(b.token)
	if v:
		thatch(b,v)
		draw(b,v)
	else:view(b)

var warned=-99.
func share(domain,r)->float:
	if domain=="site":return g.village.health(r)/maxf(1.,r.max)
	if domain=="post" and r.kind=="hearth" and !r.side:return g.hp/maxf(1.,r.max)
	return r.hp/maxf(1.,r.max)

func watch():
	if g.village:
		for s in g.village.sites:_watch("site",s)
	if g.combat and g.combat.watch:
		for t in g.climate.towers:
			if !t.get("site",0) and t.has("id") and t.has("max"):_watch("tower",t)
	for r in g.outposts.records:
		if r.alive:_watch("post",r)

func _watch(domain,r):
	var b=roofs[domain].get(r.id)
	if b==null and share(domain,r)>=WOUNDED:return
	if b!=null and (b.out>.0 or (!b.has("heat") and share(domain,r)>=WOUNDED)):return
	if !valid_target(domain,r):return
	var left=share(domain,r)
	if b!=null and b.has("heat"):
		if left>=MENDED:
			quench(domain,r.id)
			return
	elif left>=WOUNDED or left<=.0 or w.altitude(r.p)<.015 or soaked(r.p):return
	elif b==null:
		if !room():return
		var shape=roof_shape(domain,r)
		b={"token":serial,"out":.0,"p":r.p,"age":HELD,"life":ROOF_LIFE,"size0":shape.y,"height":shape.x,"roof":domain,"owner":r.id,"heat":.0,"want":.0}
		serial+=1
		spots.append(b)
		roofs[domain][r.id]=b
		view(b)
		_tell(domain,r)
	else:
		b.heat=.0
	var want=clampf((.32-left)/(.32-WOUNDED),.0,1.)*(1.+.3*(1.-minf(left/WOUNDED,1.)))
	b.want=minf(want,.42) if rainy() else want

func _tell(domain,r):
	if domain!="site" or r.team!=g.me or g.elapsed-warned<20. or r.kind=="hearth":return
	warned=g.elapsed
	g.tribes.tell(r.team,"Your "+g.A.ACTIONS[r.kind].title.to_lower()+" is burning. Workers put the fire out when they repair it.",4.)

# A hammer on the roof. A small fire is out at once, a building that burns for
# its wounds has to be mended first (see watch).
func mend(domain,id):
	var b=roofs[domain].get(id)
	if b and !b.has("heat"):quench(domain,id)

func quench(domain,id):
	var b=roofs[domain].get(id)
	if !b or b.out>.0:return
	b.out=.001
	cool_lamp(domain,id)
	extinguish_at(b.p,b.token)

func detach(domain,id):
	var b=roofs[domain].get(id)
	if !b:return
	roofs[domain].erase(id)
	clear_view(b)
	spots.erase(b)

func pulse(b):
	if b.out>.0 or !burning(b.roof,b.owner):return
	var target=owner(b.roof,b.owner)
	if !valid_target(b.roof,target) or target.p!=b.p:
		detach(b.roof,b.owner)
		return
	var life=g.village.health(target) if b.roof=="site" else target.hp
	if b.roof=="post" and target.kind=="hearth" and !target.side:life=g.hp
	var cause="fire" if life<=ROOF_DAMAGE else "smoulder"
	match b.roof:
		"site":g.village.damage(target,ROOF_DAMAGE,Vector2.ZERO,cause,true)
		"tower":g.combat.watch.damage(target,ROOF_DAMAGE,Vector2.ZERO,cause,true)
		"post":g.outposts.damage(target,ROOF_DAMAGE,Vector2.ZERO,cause)

# Suppress duplicate night torches during a visible roof fire. The two
# starter chimney fixtures belong to those original houses, not a later
# replacement on the same plot. Keep their saved timer and position keys.
func lamp_blocked(a):
	if a.has("eave"):
		var domain="site" if g.expedition else "post"
		var r=owner(domain,a.eave)
		return !r or (g.expedition and r.state=="ruin") or roofs[domain].has(a.eave)
	if a.has("tower"):
		if a.get("site",0):return roofs.site.has(a.site)
		return roofs.tower.has(a.get("id",0))
	return false

var trees
func _init(game):
	g=game
	w=g.world
	trees=preload("res://treefire.gd").new(game)

func soaked(p):
	for s in wet.values():
		var d=p-s.origin
		var x=d.dot(s.dir)
		var y=s.dir.cross(d)
		if x<-.73 or x>s.length+.34 or absf(y)>s.width:continue
		var lane=clampi(roundi(y/s.width*5.)+5,0,10)
		if x>s.get("limits",{}).get(lane,INF):continue
		return true
	return false

# Contact points sampled on the original thatch triangles in model space.
# The heights are above the mesh foot, before the building is sunk.
const TURRET=[Vector3(.255,1.568,.117),Vector3(.085,1.627,-.209),Vector3(-.303,1.543,-.042),Vector3(-.130,1.635,.178),Vector3(.119,1.675,.122)]
const COTTAGE=[Vector3(.322,1.326,.135),Vector3(.141,1.298,-.308),Vector3(-.293,1.367,-.057),Vector3(-.263,1.301,.248),Vector3(.074,1.437,.247)]
const HALL=[Vector3(.236,.883,.172),Vector3(.134,.890,-.238),Vector3(-.236,.901,-.127),Vector3(-.182,.887,.215),Vector3(.081,.962,.182)]

func thatch(b,v):
	# Reuse this fire's one light and flame draw. Eleven particles at
	# the crown, then seven per uneven lick around the shoulder. The
	# patch contracts up the pitch of the roof as the flame dies down.
	var shell=anchor(b)
	v.anchor=shell
	if !is_instance_valid(shell):return
	var r=owner(b.roof,b.owner)
	var kind="lookout" if b.roof=="tower" else r.kind
	var profile=COTTAGE
	var sink=.13
	var scale0=shell.basis.get_scale()
	if kind=="lookout":
		profile=TURRET
		sink=.062
	elif kind in ["hall","hearth"]:
		profile=HALL
		sink=.073
		if kind=="hearth":
			scale0=scale0*Vector3(1.13,1.31,1.13)
			sink=.093/1.31
	var mm=v.flame.multimesh
	var tongues=g.climate.Looks.on("living_fire")
	if tongues:
		# Five at the crown and three smaller ones on each lick.
		mm.instance_count=20
		for i in 5:mm.set_instance_transform(i,Transform3D.IDENTITY)
	else:mm.instance_count=46
	if !tongues:
		for i in 11:mm.set_instance_transform(i,Transform3D.IDENTITY)
	for j in 5:
		var p=(profile[j]-Vector3.UP*sink)*scale0
		p.y-=b.height+.012
		p/=1.10*b.size0
		var size=.94+.112*((j*3+2)%5)
		var shape=Basis.IDENTITY.scaled(Vector3(size,size*1.23,size))
		if tongues:
			for k in 3:mm.set_instance_transform(5+3*j+k,Transform3D(shape.scaled(Vector3.ONE*.78),p))
			continue
		for k in 7:mm.set_instance_transform(11+7*j+k,Transform3D(shape,p))
	v.flame.custom_aabb=AABB(Vector3(-1.6,-1.6,-1.6),Vector3.ONE*3.2)
	# Slightly heavier, soot-dark smoke distinguishes a burning roof
	# from a beacon. The shared plume shader cools to steam when wet.
	v.smoke.scale=Vector3.ONE*1.72/maxf(.55,b.size0)
	v.glint.position.y=.11
	if tongues:
		v.smoke.set_instance_shader_parameter("column",1.)
		v.smoke.custom_aabb=AABB(Vector3(-3.,-.05,-3.),Vector3(8.,8.6,6.))

func view(b):
	var c=g.climate
	var o=Node3D.new()
	c.add_child(o)
	var flame=c.cloud(3,19,o,1.1)
	var sparks=c.cloud(5,19,o,1.24)
	var smoke=c.cloud(4,11,o,1.01)
	var lamp=OmniLight3D.new()
	o.add_child(lamp)
	lamp.light_color=Color("#ff7319")
	lamp.omni_range=3.86
	lamp.omni_attenuation=1.49
	lamp.light_specular=.29
	lamp.position.y=.74
	var shine=g.fx.flame(o,Color("ff7321"),2.16,2.38,.24 if c.Looks.on("living_fire") else .55)
	shine.position.y=.31
	var v={"node":o,"flame":flame,"sparks":sparks,"smoke":smoke,"lamp":lamp,"glint":shine}
	if b.has("roof"):thatch(b,v)
	elif manner!="":
		v.soft=true
		shine.visible=false
		if manner=="none":o.visible=false
	fire_views[b.token]=v
	draw(b,v)

func draw(b,v,fade=1.,tail=.0):
	var age=b.age+tail
	var steam=b.out+tail if b.out>.0 else .0
	var phase=clampf(age/b.life,.0,1.)
	var fresh=smoothstep(.0,.11,age+.015)*fade
	var gone=1.-smoothstep(.0,.14,steam)
	var strength=fresh*(1.-phase*phase)
	var lamp_level=fresh*(1.-smoothstep(.24,1.,phase))*gone
	var beat=phase*53.
	if b.has("heat"):
		var level=smoothstep(.0,1.,minf(b.heat,1.))*maxf(1.,b.heat)*fade
		strength=maxf(strength,level)
		lamp_level=maxf(lamp_level,level*gone*.8)
		beat=g.elapsed*9.+b.token
	# Plume streamlines need a stable scale. Flame, sparks and glint
	# shrink together while the final steam fades at its full height.
	var at=w.spot(b.p,b.height)
	var frame=w.frame(b.p)
	var lean=Basis.IDENTITY
	var attached=b.has("roof")
	if attached:
		var shell=v.get("anchor")
		if is_instance_valid(shell):
			# Keep the flame on a recoiling roof while the smoke rises
			# along local gravity. Neither transform feeds the hit clock.
			at=shell.position+shell.basis.y.normalized()*b.height
			lean=frame.transposed()*shell.basis.orthonormalized()
	v.node.transform=Transform3D(frame.scaled(Vector3.ONE*maxf(.001,b.size0)),at)
	var fire=maxf(.001,strength*gone)
	v.flame.basis=lean.scaled(Vector3.ONE*(1.1*fire))
	v.sparks.scale=Vector3.ONE*(1.24*fire)
	v.glint.scale=Vector3(2.16,2.38,1.)*fire
	var opacity=strength*(1.-smoothstep(.14,.66,steam))
	v.smoke.visible=opacity>.003
	v.smoke.set_instance_shader_parameter("density",opacity*(1.42 if attached else 1.))
	v.smoke.set_instance_shader_parameter("steam",smoothstep(.0,.104,steam))
	v.lamp.position.y=(.32 if attached else .74)*strength
	v.lamp.light_energy=g.fx.test_gain*(2.18+.36*sin(beat))*lamp_level*(lerpf(.45,1.,g.climate.ember_level()) if g.climate else 1.)*(.4 if v.has("soft") else 1.)

func clear_view(b):
	var v=fire_views.get(b.token)
	if v!=null:
		if is_instance_valid(v.node):
			v.node.hide()
			v.node.queue_free()
		fire_views.erase(b.token)

# A burning roof takes the place of the oldest flame on the ground when there are too many.
func room()->bool:
	if spots.size()<CAP:return true
	for i in spots.size():
		if !spots[i].has("roof"):
			clear_view(spots[i])
			spots.remove_at(i)
			return true
	return false

func blaze(p,height,size0,life):
	if life<=.0 or size0<=.0 or w.altitude(p)<-.012 or soaked(p):return false
	# Merge overlapping embers instead of stacking identical lights.
	for b in spots:
		if b.out<=0. and b.p.distance_squared_to(p)<.29:
			if b.has("roof"):return true
			b.life=maxf(b.life,b.age+life)
			b.size0=maxf(b.size0,size0)
			if g.get("aftermath"):g.aftermath.mark(b.p,"fire",b.size0*1.24)
			return true
	if spots.size()>=CAP:return false
	var b={"token":serial,"p":p,"height":height,"size0":size0,"life":life,"age":.0,"out":.0}
	serial+=1
	spots.append(b)
	if g.get("aftermath"):g.aftermath.mark(p,"fire",size0*1.24)
	view(b)
	return true

func extinguish_at(p,token):
	if g.mixbus.pools.has("douse"):g.mixbus.spot("douse",p,.52,.52,token)
	else:g.mixbus.spot("splash",p,.3,.49,token)

func sheltered(z,p):
	var d=p-z.p
	var x=d.dot(z.dir)
	var y=z.dir.cross(d)
	if absf(x)>1.17 or absf(y)>z.r:return true
	var lane=clampi(roundi(y/z.r*5.)+5,0,10)
	return (z.blocked&(1<<lane))!=0 or w.altitude(p)>=g.rites.breaker.CUTOFF

func wash(z):
	if !wet.has(z.token):
		wet[z.token]={"origin":z.start,"dir":z.dir,"width":z.r,"length":.0,"life":SOAK}
	var track=wet[z.token]
	track.length=z.travelled
	track.life=SOAK
	if z.blocked:
		if !track.has("limits"):track.limits={}
		for i in 11:
			if z.blocked&(1<<i) and !track.limits.has(i):
				track.limits[i]=z.travelled-.37
	var found=0
	for b in spots:
		if b.out>.0:continue
		if sheltered(z,b.p):continue
		b.out=.001
		found+=1
	# Count light sources from the same clock that drives the wave.
	# Camera proximity and the visual fade cannot affect simulation.
	var weather=null
	var audible=found>0
	for a in g.climate.lamps:
		if sheltered(z,a.p):continue
		if a.get("wet",.0)<=.0:
			if weather==null:weather=g.climate.law(g.elapsed,false)
			var live=a.burn or a.timer>.15 or weather[0]>.16 or weather[4]>.53
			if a.has("tower") and a.clock>8. and a.timer<=.0:live=false
			if live:found+=1
			if a.burn or a.timer>.15 or a.fade>.04:audible=true
		a.wet=RELIGHT
		a.timer=.0
	if audible:extinguish_at(z.p,z.token)
	return found

func step(dt):
	trees.step()
	if g.tick_count%6==0:watch()
	if !wet.is_empty():
		for key in wet.keys():
			var s=wet[key]
			s.life-=dt
			if s.life<=0.:wet.erase(key)
	if !spots.is_empty():
		var rain=null
		var due=null
		for i in range(spots.size()-1,-1,-1):
			var b=spots[i]
			var before=b.age
			b.age+=dt
			if b.has("heat"):
				b.age=minf(b.age,HELD)
				b.heat=move_toward(b.heat,b.want,dt*(.2 if b.want>b.heat else .3))
			if b.out>.0:b.out+=dt
			elif b.has("roof"):
				# Use the fixed simulation clock already saved with every
				# flame. The first pulse is a full second after impact.
				var target=owner(b.roof,b.owner)
				if !valid_target(b.roof,target) or target.p!=b.p:
					detach(b.roof,b.owner)
					continue
				if rain==null:rain=rainy()
				if rain and b.has("heat") and !(w.altitude(b.p)<.015 or (!wet.is_empty() and soaked(b.p))):
					# Rain beats it down, watch() keeps it low.
					b.age=HELD
				elif rain or w.altitude(b.p)<.015 or (!wet.is_empty() and soaked(b.p)):
					quench(b.roof,b.owner)
				elif floori(b.age+.000001)>floori(before+.000001) and b.age<ROOF_LIFE:
					if due==null:due=[]
					due.append(b)
			elif !w.edits.is_empty() and w.altitude(b.p)<-.02:
				b.out=.001
				extinguish_at(b.p,b.token)
			if b.age>=b.life or b.out>=.66:
				if b.has("roof"):
					cool_lamp(b.roof,b.owner)
					roofs[b.roof].erase(b.owner)
				clear_view(b)
				spots.remove_at(i)
		# A final pulse can destroy a building and start a different
		# ground fire. Do not iterate a list that demolition may edit.
		if due:
			for b in due:pulse(b)
	# Limit fire audio updates to 10 Hz. The mixer follows nearby sources.
	lamp_clock-=dt
	var voices=lamp_clock<=.0 and g.mixbus.has_method("follow")
	if lamp_clock<=.0:lamp_clock=.1
	for a in g.climate.lamps:
		a.timer=maxf(.0,a.timer-dt)
		if a.get("wet",.0)>.0:
			a.wet=maxf(.0,a.wet-dt)
			a.timer=.0
		if voices and a.fade>.03 and a.node.visible and !lamp_blocked(a):
			var id=absi(hash(a.p))%100000+100000
			g.mixbus.follow("bonfire",a.p,a.fade*.74,id)
	if voices:
		for b in spots:
			if b.out<=.0:g.mixbus.follow("bonfire",b.p,maxf(1.-b.age/b.life,minf(1.,b.get("heat",.0))),b.token+200000)

func render():
	for b in spots:draw(b,fire_views[b.token])

# Spot fires are climate children, independent of the spell overlays.
# Advance their appearance from the frozen tick. No damage, new blazes,
# wetness timers, saves or sound events advance with the result camera.
func settle(tail,fade):
	afterglow=false
	for b in spots:
		var v=fire_views[b.token]
		if !v.node.visible:continue
		if !v.has("hearth"):
			var home=g.hp<=.0 and b.p.distance_squared_to(g.BASE)<.36
			var rival=g.expedition and g.village!=null and g.village.red_health<=.0 and b.p.distance_squared_to(g.RED)<.36
			v.hearth=b.out<=.0 and (g.tribes.fallen_hearth(b.p) if g.shared else home or rival)
		var intensity=1.-smoothstep(HEARTH_HOLD,HEARTH_END,tail) if v.hearth else fade
		draw(b,v,intensity,tail)
		v.smoke.position.y=.23*(1.-intensity)
		v.node.visible=intensity>.0 and b.age+tail<b.life and (b.out<=.0 or b.out+tail<.66)
		if v.node.visible:afterglow=true

func snapshot():
	var lamps=[]
	var timed=[]
	for a in g.climate.lamps:
		if a.get("wet",.0)>.0:lamps.append([a.p,a.wet,a.fade])
		elif !a.has("tower") and a.timer>.0:timed.append([a.p,a.timer])
	var record={"spots":spots.duplicate(true),"next":serial,"wet":wet.duplicate(true),"lamps":lamps}
	# Towers own their saved clock. Only independently timed fires go here.
	if !timed.is_empty():record.timed=timed
	if !trees.rows.is_empty():record.trees=trees.snapshot()
	return record

func restore(saved):
	if !valid_snapshot(saved):return false
	afterglow=false
	for b in spots:clear_view(b)
	for table in roofs.values():table.clear()
	spots=saved.get("spots",[]).duplicate(true)
	wet=saved.get("wet",{}).duplicate(true)
	serial=saved.get("next",1)
	trees.restore(saved.get("trees",[]))
	for b in spots:
		if b.has("roof"):roofs[b.roof][b.owner]=b
		view(b)
		serial=maxi(serial,b.token+1)
	for a in g.climate.lamps:
		a.wet=.0
		if !a.has("tower"):
			a.timer=.0
			for info in saved.get("timed",[]):
				if info[0].distance_squared_to(a.p)<.001 or info[0]==a.get("old_chimney"):
					a.timer=info[1]
					break
		for info in saved.get("lamps",[]):
			if info[0].distance_squared_to(a.p)<.001 or info[0]==a.get("old_chimney"):
				a.wet=info[1]
				a.timer=.0
				a.fade=info[2]
				break
	return true
