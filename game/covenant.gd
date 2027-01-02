extends RefCounted

# A Priest remains a healer. An uninterrupted invitation can only begin
# between jobs. Nobody is rooted by it, and nobody is ever despawned.
const LENGTH=170 # 4.25 s at 40 Hz
const REST=640
const BROKEN=132
const RESOLVE=1400
const REACH=4.3
const LEAVE=5.2
const SOLDIERS=["guardian","slinger"]
const COLORS=[Color("75e4ff"),Color("ff9766")]

var g
var w
# Stable actor IDs only. Updating an existing pair never advances a
# random stream or consults the renderer, clock, mixer or selection.
var links={}
var taken={}
var views={}
var dyes={}
var silk

func _init(game):
	g=game
	w=g.world

func active(id):
	return links.has(id)

func progress(id):
	if !links.has(id):return .0
	return clampf(float(g.tick_count-links[id].start)/LENGTH,.0,1.)

func snapshot():
	return links.duplicate(true)

static func valid_snapshot(row,ids,tick):
	if !(row is Dictionary) or row.size()*2>ids.size():return false
	var seen={}
	for id in row:
		var pair=row[id]
		if !(id is int) or !ids.has(id) or !(pair is Dictionary):return false
		if !(pair.get("target") is int) or !(pair.get("start") is int) or !(pair.get("side") is int):return false
		if pair.start<0 or pair.start>tick or tick-pair.start>=LENGTH:return false
		if !ids.has(pair.target) or seen.has(pair.target):return false
		var a=ids[id]
		var b=ids[pair.target]
		if a.role!="mender" or b.role not in SOLDIERS or a.hero or b.hero:return false
		if a.team!=pair.side or b.team==a.team or a.hp<=0 or b.hp<=0:return false
		if a.get("prayer_ready",0)>tick or b.get("resolve_until",0)>tick:return false
		seen[pair.target]=true
	return true

static func valid_actor(u,tick):
	if u.has("prayer_ready"):
		if u.role!="mender" or !(u.prayer_ready is int) or u.prayer_ready<0 or u.prayer_ready-tick>REST:return false
	if u.has("resolve_until"):
		if u.role not in SOLDIERS or !(u.resolve_until is int) or u.resolve_until<0 or u.resolve_until-tick>RESOLVE:return false
	return true

func restore(row):
	for v in views.values():v.root.queue_free()
	views.clear()
	dyes.clear()
	for u in g.units:
		if u.get("resolve_until",0)-g.tick_count>RESOLVE-19:blend_dye(u)
	taken.clear()
	links=row.duplicate(true)
	for id in links:taken[links[id].target]=id
	# The normal actor restore owns the original clip, playback position
	# and blend. Do not replay entry sounds, change allegiance or pay twice.

func open_ground(u):
	if !u or u.hero or u.hp<=.0 or u.trance or u.panic or u.stun>.0:return false
	if !g.combat.usable(u) or u.transport or u.veil:return false
	if !u.get("egress",{}).is_empty() or !u.get("chain",{}).is_empty() or u.get("escort",0):return false
	return w.passable(u.p) and w.altitude(u.p)>.013

func available(a):
	if !a or a.role!="mender" or a.get("prayer_ready",0)>g.tick_count:return false
	if a.order or a.moving or a.index<a.route.size() or a.cast>.0 or a.delay>.0 or a.cd>.0:return false
	if a.pin or a.auto_chase or a.retreat>.0 or !open_ground(a):return false
	return !g.combat.find_unit(a)

func receptive(a,b):
	if !b or g.tribes.is_ally(b.team,a.team) or b.role not in SOLDIERS or b.ward:return false
	# A visiting guide may wait between two walks. Both armies' regular
	# fighters and their allied companies can still change allegiance.
	if b.get("mustered",false) and !b.has("front"):return false
	if b.get("resolve_until",0)>g.tick_count or b.get("retreat",.0)>.0:return false
	return open_ground(b)

# Give a moving opponent a little room to step sideways. The chant
# cannot cross water, a wall or an intervening ridge.
func line(a,b):
	var left=w.altitude(a.p)
	var right=w.altitude(b.p)
	var steps=maxi(2,ceili(a.p.distance_to(b.p)*2.5))
	for i in range(1,steps):
		var t=float(i)/steps
		var p=a.p.lerp(b.p,t)
		var h=w.altitude(p)
		if h<=.013 or h>lerpf(left,right,t)+.53 or !w.passable(p):return false
	return true

func room(side):
	# A change of allegiance uses no training slot. Respect the hard cap
	# and leave space reserved for recruits and a returning Navigator.
	if g.tribes.led(side):
		var home=g.tribes.tribe(side)
		return home.player_count+home.training.size()+int(home.respawn>.0)<96
	var count=0
	if g.tide and g.tide.rival:
		var plan=g.tide.rival.s
		count=plan.trains.size()+int(plan.returning>.0)
	for o in g.units:
		if o.role!="echo" and o.get("home_team",o.team):count+=1
	return count<(96 if g.expedition else 32)

func choose(a):
	var best=null
	var rank=REACH*REACH
	for b in g.units:
		if g.tribes.is_ally(a.team,b.team) or taken.has(b.id):continue
		var d=a.p.distance_squared_to(b.p)
		if d>rank or (d==rank and best and best.id<b.id):continue
		if !receptive(a,b) or !line(a,b):continue
		best=b
		rank=d
	return best

func sound(p,event,id):
	if g.mixbus.has_method("prayer"):g.mixbus.prayer(p,event,id)

func begin(a,b):
	var pair={"start":g.tick_count,"target":b.id,"side":a.team}
	links[a.id]=pair
	taken[b.id]=a.id
	a.anim.play("renew",.16,.03)
	a.anim.seek(.0,false)
	sound(a.p,"begin",a.id)

func close_link(id,won):
	var pair=links[id]
	var a=g.by_id(id)
	var b=g.by_id(pair.target)
	links.erase(id)
	taken.erase(pair.target)
	if views.has(id):
		var v=views[id]
		v.ended=g.tick_count
		v.won=won
	if a:
		a.prayer_ready=g.tick_count+(REST if won else BROKEN)
		a.timer=.0
		if a.hp>.0 and !a.ship and !a.garrison and !a.ragdoll and a.delay<=.0 and a.anim.current_animation=="renew":
			g.combat.idle(a,.24)
		sound(b.p if won else a.p,"success" if won else "break",id)

# Only a hit on the Priest breaks concentration. Attacking a candidate
# is not a way to make them immune, but a casualty ends the effect now.
func interrupt(u):
	if u.hp<=.0 and dyes.has(u.id):
		var dye=dyes[u.id]
		if u.body.material_override==dye.mat:u.body.material_override=dye.original
		dyes.erase(u.id)
	if links.has(u.id):close_link(u.id,false)
	if u.hp<=.0 and taken.has(u.id):close_link(taken[u.id],false)

func hold(a,dt):
	if !links.has(a.id):return false
	var b=g.by_id(links[a.id].target)
	if !available(a) or !receptive(a,b) or a.p.distance_squared_to(b.p)>LEAVE*LEAVE:
		close_link(a.id,false)
		return false
	a.yaw=rotate_toward(a.yaw,g.combat.facing(a,b),dt*6.7)
	a.speed=.0
	a.moving=false
	# Sample the existing two-handed gesture. The wrist rises over a
	# second, rests with a gentle rocking motion and lowers on release.
	var phase=progress(a.id)
	var reach=smoothstep(.0,.24,phase)*(1.-smoothstep(.88,1.,phase))
	var sample=.307*reach+.027*reach*sin(phase*TAU*2.)+.856*smoothstep(.88,1.,phase)
	a.anim.seek(sample,false)
	g.place_unit(a)
	return true

func welcome(a,b):
	var side=a.team
	g.omens.stop(b)
	g.chosen.erase(b)
	for group in g.groups.values():group.erase(b)
	b.lit=.0
	b.halo.visible=false
	var left=g.tribes.root(b)
	b.erase("home_team")
	b.team=side
	b.raid=false
	b.escort=0
	b.retreat=.0
	b.rally=.0
	b.leash=b.p
	b.last_locked=b.p
	b.target=-1
	b.activity="idle"
	if g.expedition:
		b.raid_role=""
		for name in ["destination","on_walk","watch_until","recon"]:b.erase(name)
	b.resolve_until=g.tick_count+RESOLVE
	b.stun=maxf(b.stun,.28)
	b.reveal=1.35
	# Auxiliary companies draw their rations at home, so losing one
	# of them must never deduct a bed from the player's village.
	if g.shared:
		g.tribes.tribe(left).player_count-=1
		g.tribes.tribe(side).player_count+=1
	elif !b.get("mustered",false):g.player_count+=1 if !side else -1
	b.erase("mustered")
	b.erase("front")
	# The C++ army keeps the addresses of a unit's fields: read them again.
	if g.combat.army and g.combat.army.has_method("touch"):g.combat.army.touch(b)
	g.skin(b.body,preload("res://people.gd").key(b),side)
	g.craft.recolor(b)
	blend_dye(b)
	if g.shared and dyes.has(b.id):dyes[b.id].from=left
	g.combat.idle(b,.24)
	g.fx.burst(b.p,g.tribes.glow(side,COLORS),.69,8,.46)

# A private copy of the existing team shader carries a short color
# change. The unit keeps its model and pose. Never write into a shared
# team material or overwrite a later Trance, fall or costume change.
func blend_dye(u):
	var cloth=u.body.material_override
	if !(cloth is ShaderMaterial):return
	var mat=cloth.duplicate()
	dyes[u.id]={"original":cloth,"mat":mat,"side":u.team,"began":u.resolve_until-RESOLVE}
	u.body.material_override=mat
	dye_step(.0)

func dye_step(sub):
	for id in dyes.keys():
		var dye=dyes[id]
		var u=g.by_id(id)
		if !u or u.body.material_override!=dye.mat:
			dyes.erase(id)
			continue
		var phase=(g.tick_count-dye.began+sub)/19.
		if phase>=1. or u.team!=dye.side:
			u.body.material_override=dye.original
			dyes.erase(id)
			continue
		var pigments=[Vector3(.016,.19,1.08),Vector3(1.06,.04,.014)] if dye.mat.get_shader_parameter("read") else [Vector3(.018,.079,.68),Vector3(1.04,.073,.028)]
		if g.shared:
			pigments=[pigments[0],pigments[1],g.tribes.BANNER[2],g.tribes.BANNER[3]]
			dye.from=dye.get("from",(dye.side+1)%pigments.size())
		var t=smoothstep(.0,1.,phase)
		var hue=pigments[dye.get("from",1-dye.side)].lerp(pigments[dye.side],t)
		dye.mat.set_shader_parameter("banner",hue+Vector3(.61,.53,.27)*sin(t*PI))

func step():
	if links.is_empty() and g.tick_count%10:return
	if g.mission and g.mission.why("mender")!="":
		for id in links.keys():close_link(id,false)
		return
	# Check both ends again after all movement, spells and strikes this
	# tick, including on the very last tick of a successful invitation.
	for id in links.keys():
		var pair=links[id]
		var a=g.by_id(id)
		var b=g.by_id(pair.target)
		if !available(a) or a.team!=pair.side or !receptive(a,b) or a.p.distance_squared_to(b.p)>LEAVE*LEAVE or !line(a,b):
			close_link(id,false)
			continue
		if g.tick_count-pair.start<LENGTH:continue
		var allowed=room(a.team)
		if allowed:welcome(a,b)
		close_link(id,allowed)
	if g.tick_count%10:return
	for a in g.units:
		if a.role!="mender" or links.has(a.id) or !available(a):continue
		var b=choose(a)
		if b and room(a.team):begin(a,b)

# Only visible links need a ribbon. Its outer vertices fade to zero.
func new_view(pair):
	if !silk:
		silk=StandardMaterial3D.new()
		silk.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		silk.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		silk.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
		silk.cull_mode=BaseMaterial3D.CULL_DISABLED
		silk.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_DISABLED
		silk.vertex_color_use_as_albedo=true
	var root=Node3D.new()
	g.board.add_child(root)
	var strip=MeshInstance3D.new()
	strip.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	strip.mesh=ImmediateMesh.new()
	strip.material_override=silk
	root.add_child(strip)
	var guide=g.marks.create(root,.68,2)
	return {"root":root,"mesh":strip.mesh,"guide":guide,"side":pair.side,"target":pair.target,
		"ended":-1,"won":false,"phase":.0,"level":.0,"hand":Vector3.ZERO,"p":Vector2.ZERO}

func ribbon(mesh,points,edges,strength,tone):
	for sign0 in [-1.,1.]:
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for j in points.size():
			mesh.surface_set_color(Color(tone,0.))
			mesh.surface_add_vertex(points[j]+edges[j]*sign0)
			mesh.surface_set_color(Color(tone,strength[j]))
			mesh.surface_add_vertex(points[j])
		mesh.surface_end()

func stroke(v,end,level,age,tint):
	var points=PackedVector3Array()
	var edges=PackedVector3Array()
	var strength=PackedFloat32Array()
	var up=w.up(v.p)
	var axis=(end-v.hand).normalized()
	var wing=up.cross(axis).normalized()
	var width=lerpf(.015,.032,smoothstep(12.,37.,g.distance))
	var pulse=fposmod(age*.81,1.)
	var before=v.hand
	var previous=Vector3.ZERO
	for j in 23:
		var t=float(j)/22.
		var arch=sin(t*PI)
		var point=v.hand.lerp(end,t)+arch*(up*.215+wing*.046*sin(t*TAU*1.6-age*3.2))
		var tangent=point-before if j else axis
		var edge=tangent.cross(g.cam.position-point).normalized()
		if edge.length_squared()<.01:edge=previous if j else g.cam.basis.x
		if edge.dot(previous)<.0:edge=-edge
		previous=edge
		var glint=1.-smoothstep(.0,.118,absf(t-pulse))
		points.append(point)
		edges.append(edge*width*(1.+.42*glint))
		strength.append(level*(.29+.48*glint+.13*arch))
		before=point
	ribbon(v.mesh,points,edges,strength,tint.lerp(Color.WHITE,.39))

func arc(v,radius,fill,level,tint):
	if fill<.003:return
	var points=PackedVector3Array()
	var edges=PackedVector3Array()
	var strength=PackedFloat32Array()
	var basis=w.frame(v.p)
	var d=clampi(ceili(fill*42.),3,42)
	var width=lerpf(.026,.051,smoothstep(11.,33.,g.distance))
	var lift=.034+.033*g.climate.state.z+.01*smoothstep(12.,35.,g.distance)
	for j in d+1:
		var t=float(j)/d
		var angle=t*TAU*fill-PI*.5
		var axis=basis.x*cos(angle)+basis.z*sin(angle)
		# Match the displaced guide ring with the same map-space radius.
		var point=v.p+Vector2.from_angle(angle)*radius
		points.append(w.spot(point,lift))
		edges.append(axis*width*(1.+.39*smoothstep(.88,1.,t)))
		strength.append(level*(.72+.21*smoothstep(.83,1.,t)))
	ribbon(v.mesh,points,edges,strength,tint)

func paint(v,age,tail,near):
	var level=v.level*near*(1.-smoothstep(.0,1.,tail))
	v.root.visible=level>.003
	if !v.root.visible:return
	var tint=g.tribes.glow(v.side,COLORS).lerp(Color("ffe39d"),.37*(1.-v.phase))
	var radius=.487+.038*(1.-v.phase)+(.142 if v.won else -.059)*smoothstep(.0,1.,tail)
	v.mesh.clear_surfaces()
	stroke(v,w.spot(v.p,.426),level,age,tint)
	v.guide.position=w.spot(v.p)
	g.marks.display(v.guide,radius,.012,0.,tint,.226*level if !g.photo else .0)
	if !g.photo:arc(v,radius,1. if v.won else v.phase,level,tint)

func render():
	if views.is_empty() and links.is_empty() and dyes.is_empty():return
	var sub=clampf(g.step_bank*40.,.0,.999)
	if !dyes.is_empty():dye_step(sub)
	var near=1.-smoothstep(36.,53.,g.distance)
	for id in links:
		var a=g.by_id(id)
		var b=g.by_id(links[id].target)
		if !a or !b or near<=.0 or (!g.visible_at(a.p) and !g.visible_at(b.p)):
			if views.has(id):views[id].root.visible=false
			continue
		if !views.has(id):views[id]=new_view(links[id])
		var v=views[id]
		v.p=b.p
		v.phase=clampf((g.tick_count-links[id].start+sub)/LENGTH,.0,1.)
		v.level=smoothstep(.0,.085,v.phase)
		v.hand=a.grip.to_global(g.craft.solve.PETAL)
		paint(v,v.phase*LENGTH*.025,.0,near)
	for id in views.keys():
		var v=views[id]
		if v.ended<0:continue
		var tail=(g.tick_count-v.ended+sub)/(19. if v.won else 11.)
		if tail>=1.:
			v.root.queue_free()
			views.erase(id)
		elif v.root.visible:
			var b=g.by_id(v.target)
			if b and !b.ship and !b.garrison:v.p=b.p
			paint(v,v.phase*LENGTH*.025+tail*.37,tail,near)

# The simulation has stopped. Dissolve any active thread in real time
# without finishing the persuasion or playing a second victory cue.
func settle(seconds):
	if views.is_empty() and dyes.is_empty():return
	var released=clampf(seconds/.36,.0,1.)
	if !dyes.is_empty():dye_step(19.*released)
	if released>=1.:
		for v in views.values():v.root.queue_free()
		views.clear()
		return
	var near=1.-smoothstep(36.,53.,g.distance)
	for v in views.values():
		if !v.root.visible:continue
		var last=.0 if v.ended<0 else clampf((g.tick_count-v.ended)/(19. if v.won else 11.),.0,1.)
		paint(v,v.phase*LENGTH*.025+seconds,lerpf(last,1.,released),near)
