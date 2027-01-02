extends RefCounted
# Presentation of inhabited houses: cooking smoke, soot, wear, lit windows.
# Reads the village, never writes to it. The list refreshes twice a second;
# between refreshes only values that still move are sent to the renderer.
const Looks=preload("res://looks.gd")
const Footing=preload("res://footing.gd")
const POOL=preload("res://hearth_pool.gdshader")
const REACH=34.
var c
var g
var w
var homes={}
var wait=.0
var pool_paint=ShaderMaterial.new()
var ready=false

func _init(climate):
	c=climate
	g=c.g
	w=c.w
	ready=Looks.on("lived_in") and (DisplayServer.get_name()!="headless" or OS.get_cmdline_user_args().has("homes_live"))
	pool_paint.shader=POOL
	pool_paint.set_shader_parameter("field",w.tex)
	pool_paint.render_priority=-1

func roster():
	var found=[]
	if g.village:
		for s in g.village.sites:
			if s.kind not in ["lodge","hall","hearth"] or s.state not in ["ready","upgrading"]:continue
			var v=g.village.visuals.get(s.id)
			if v and is_instance_valid(v.node):found.append(["site",s.id,s.team,s.p,s.kind,v.node,g.village.health(s)/maxf(1.,s.max)])
	for r in g.outposts.records:
		if !r.alive or r.side<0 or r.kind not in ["house","hall","hearth"] or !is_instance_valid(r.node):continue
		found.append(["post",r.id,r.side,r.p,r.kind,r.node,r.hp/maxf(1.,r.max)])
	return found

func refresh(focus):
	var people=g.tribes.row_of(0)
	for u in g.units:
		if u.team>=0 and u.hp>.0 and u.role!="echo":people[u.team]+=1
	var seen={}
	var order=g.tribes.row_of(0)
	for row in roster():
		var key=row[0]+str(row[1])
		var side=row[2]
		seen[key]=true
		var place=order[side]
		order[side]+=1
		var h=homes.get(key)
		if h and h.node!=row[5]:
			drop(h)
			h=null
		if !h:
			h=make(row)
			if !h:continue
			homes[key]=h
		# Four people to a roof. The last house fills last.
		var full=clampf((people[side]-4.*place)*.25,.0,1.)
		if row[4]!="house" and row[4]!="lodge":full=maxf(.45,full)
		h.full=full
		h.hurt=clampf(1.-row[6],.0,1.)
		h.fire=g.rites.fires.roofs[row[0]].get(row[1]) if g.rites and g.rites.fires else null
		h.near=focus.distance_to(row[3])<REACH
	for key in homes.keys():
		if !seen.has(key):
			drop(homes[key])
			homes.erase(key)

func make(row):
	var node=row[5]
	if node.get_child_count()==0 or !(node.get_child(0) is MeshInstance3D):return null
	var body=node.get_child(0)
	var long_hall=row[4] in ["hall","hearth"]
	var hole=c.CHIMNEY if long_hall else c.SMOKE_HOLE
	var h={"node":node,"body":body,"hole":hole,"p":row[3],"plot":.02+.96*fposmod(sin(row[3].x*12.9898+row[3].y*78.233)*43758.5453,1.),
		"full":.0,"hurt":.0,"harm":clampf(1.-row[6],.0,1.),"fire":null,"near":false,"smoke":.0,"lamp":.0,"heat":.0,"sent":Vector4(-1,0,0,0)}
	var plume=c.cloud(4,3,c,.62 if long_hall else .54)
	plume.set_instance_shader_parameter("hearth",1.)
	plume.visible=false
	h.plume=plume
	var pool=MeshInstance3D.new()
	pool.mesh=Footing.prepare(w)
	pool.material_override=pool_paint
	pool.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pool.extra_cull_margin=2.
	pool.visible=false
	c.add_child(pool)
	pool.transform=Transform3D(w.frame(row[3]).scaled(Vector3.ONE*(2.7 if long_hall else 2.1)),w.spot(row[3]))
	h.pool=pool
	# The two braziers already furnish the hearth.
	if row[4]!="hearth":yard(h,row,1.32 if long_hall else 1.0)
	return h

# Two small still lifes against the wall of each house: split logs, clay
# pots, a drying line, baskets. Nothing blocks a path, all share one draw
# per kind and they fall with the house that owns them.
# Lamplight on the ground around a home. Switched off for now.
const POOLS=false
const YARD=["yard_logs","yard_pots","yard_line0","yard_basket"]
func craft_yard():
	var k=g.craft
	if k.meshes.has("yard_logs"):return
	k.start("yard_logs")
	for row in 4:
		for i in 5-row:
			var x=(i-(4-row)*.5)*.105
			var y=.05+row*.088
			k.stick(Vector3(x,y,-.21),Vector3(x,y,.21),.050,k.WOOD if (i+row)%3 else k.LIGHT,.047,7)
			k.stick(Vector3(x,y,.209),Vector3(x,y,.215),.044,Color("d9a970"),.040,7)
			k.stick(Vector3(x,y,-.215),Vector3(x,y,-.209),.040,Color("d9a970"),.044,7)
	for side in [-1,1]:k.stick(Vector3(side*.30,.0,.0),Vector3(side*.285,.42,.0),.020,k.DARK,.016,5)
	k.done("yard_logs")
	k.start("yard_pots")
	var clay=[Color("a8835a"),Color("5f4a3a"),Color("d2bd94")]
	for i in 3:
		var at=[Vector3(-.13,.0,.02),Vector3(.12,.0,-.05),Vector3(.03,.0,.17)][i]
		var size=[1.,.78,.56][i]
		var tone=clay[i]
		for ring in [[.0,.055,.115],[.085,.115,.118],[.17,.118,.062],[.235,.062,.056],[.262,.056,.080]]:
			var low=ring[0]
			var high={.0:.085,.085:.17,.17:.235,.235:.262,.262:.282}[ring[0]]
			k.stick(at+Vector3.UP*low*size,at+Vector3.UP*high*size,ring[1]*size,tone.darkened(.30) if low==.17 else tone,ring[2]*size,16)
		k.stick(at+Vector3.UP*.281*size,at+Vector3.UP*.284*size,.066*size,Color("2a1a12"),.066*size,10)
	k.done("yard_pots")
	for team in 4:
		k.start("yard_line"+str(team))
		for side in [-1,1]:
			k.stick(Vector3(side*.42,.0,.0),Vector3(side*.40,.56,.0),.018,k.WOOD,.014,6)
			k.stick(Vector3(side*.40,.50,-.07),Vector3(side*.40,.54,.07),.012,k.WOOD,.012,5)
		k.stick(Vector3(-.41,.545,.0),Vector3(.0,.515,.0),.006,k.LINEN,.006,4)
		k.stick(Vector3(.0,.515,.0),Vector3(.41,.545,.0),.006,k.LINEN,.006,4)
		k.done("yard_line"+str(team))
		# Three pieces over the rope: undyed, dyed, undyed.
		var points=PackedVector3Array()
		var uv=PackedVector2Array()
		var kind=PackedVector2Array()
		var idx=PackedInt32Array()
		for i in 3:
			var from=points.size()
			for a in 13:
				for b in 9:
					var x=-.27+i*.26-.095+a*.19/12.
					points.append(Vector3(x,.520+.030*absf(x)/.41,.0))
					uv.append(Vector2(a/12.,b/8.))
					kind.append(Vector2([4,8+team,5][i],[.27,.33,.22][i]))
					if a<12 and b<8:
						var c0=from+a*9+b
						idx.append_array([c0,c0+9,c0+1,c0+1,c0+9,c0+10])
		k.meshes["yard_wash"+str(team)]=k.sheet(points,uv,kind,idx,AABB(Vector3(-.42,.1,-.2),Vector3(.84,.5,.4)))
	k.start("yard_basket")
	for i in 2:
		var at=Vector3(-.10+.21*i,.0,.05-.09*i)
		k.stick(at,at+Vector3.UP*.13,.085,k.BIND,.115,10)
		k.stick(at+Vector3.UP*.13,at+Vector3.UP*.15,.121,k.WOOD,.121,10)
		for j in 6:
			var turn=j*TAU/6.
			var seed0=at+Vector3(cos(turn)*.055,.15,sin(turn)*.055)
			k.stick(seed0,seed0+Vector3.UP*.045,.034,[Color("c9903a"),Color("e6c069"),Color("7f9340")][(i+j)%3],.018,6)
	k.done("yard_basket")

func yard(h,row,reach):
	craft_yard()
	var k=g.craft
	var node=h.node
	var size=node.transform.basis.get_scale().x
	var pick=int(h.plot*997.)
	for i in 2:
		var key=YARD[(pick+i*(1+pick%2))%4]
		if key=="yard_line0":key="yard_line"+str(row[2])
		for attempt in 7:
			var angle=h.plot*TAU+i*2.35+attempt*.83
			# The washing swings. An expanded lodge has a wall there.
			var out=Vector2.from_angle(angle)*(size*reach*(1.14 if key.begins_with("yard_line") else .98))
			var q=h.p+out
			var level=w.altitude(q)
			if level<.25 or absf(level-w.altitude(h.p))>.24:continue
			var piece=k.spawn(node,key)
			piece.set_meta("yard",true)
			piece.set_meta("repair_bench",true)
			if key.begins_with("yard_line"):k.spawn(piece,"yard_wash"+str(row[2])).set_meta("repair_bench",true)
			var frame=w.frame(q).rotated(w.up(q),-angle+PI*.5)
			piece.transform=node.transform.affine_inverse()*Transform3D(frame.scaled(Vector3.ONE*(1.05+.2*fposmod(h.plot*7.+i*.37,1.))),w.spot(q,-.012))
			if g.elapsed>1.5 and !c.settling:
				# A new home moves in: its things are set down, not switched on.
				var full=piece.scale
				piece.create_tween().tween_property(piece,"scale",full,.7).from(full*.02).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(.25*i)
				piece.scale=full*.02
			break

func drop(h):
	for part in [h.plume,h.pool]:
		if is_instance_valid(part):part.queue_free()

func step(dt,focus,near,night,frost):
	if !ready:return
	wait-=dt
	if wait<=.0:
		wait=.5
		refresh(focus)
	for key in homes:
		var h=homes[key]
		if !is_instance_valid(h.body) or !is_instance_valid(h.node):continue
		var burn=.0
		if h.fire and h.fire.out<=.0:
			var phase=h.fire.age/h.fire.life
			burn=smoothstep(.0,.12,phase)*(1.-smoothstep(.72,1.,phase))
		h.heat=move_toward(h.heat,burn,dt*1.6)
		var harm=clampf(h.hurt*.86+.30*h.heat,.0,.92)
		h.harm=move_toward(h.harm,harm,dt*(.42 if harm>h.harm else .16))
		h.lamp=move_toward(h.lamp,h.full,dt*.4)
		var now=Vector4(h.plot,h.harm,h.heat,h.lamp)
		if now.distance_squared_to(h.sent)>.000009:
			h.sent=now
			h.body.set_instance_shader_parameter("home",now)
		# No cooking while the roof is alight: that fire has its own column.
		var goal=h.full*(.50+.34*night+.40*frost)*(1.-h.heat)*(1.-.75*h.hurt) if h.near else .0
		h.smoke=move_toward(h.smoke,goal,dt*.30)
		var density=h.smoke*near
		h.plume.visible=density>.006 and h.node.is_visible_in_tree()
		if h.plume.visible:
			var top=h.node.global_transform*h.body.transform*h.hole
			h.plume.transform=Transform3D(w.frame(h.p).scaled(h.plume.scale),top)
			h.plume.set_instance_shader_parameter("density",density)
		var glow=.50*h.lamp*smoothstep(.12,.8,night)*near*(1.-h.harm)
		h.pool.visible=POOLS and (glow>.004 and h.near)
		if h.pool.visible:h.pool.set_instance_shader_parameter("level",glow)
