extends RefCounted

# Ordinary dwellings, stockades and coastal huts. Village worksites and
# firing towers are owned by Village and Watch, respectively. Fixed posts
# keep identity across save/load even after a new lodge uses the same spot.
var g
var w
var records=[]
var debris_at={}
var count=0
var broken=0
var next=1
var fixed_end=1
# Crossing locations keep their original persistent key, including any
# damage or loss already recorded by earlier players. The neutral scenery
# never enters either roster or the dwelling and training lists.
const POST_KEY={"mooring":"house","tidestone":"beacon"}
var hits=[]
func _init(game):
	g=game
	w=g.world

func register(node,p,kind,scale,angle,side,solid=true,lab=false):
	var core=(kind=="house" and (p==g.BASE or p==g.RED))
	var key="hearth" if core else kind
	var hit_points={"hearth":480.,"house":125.,"hall":174.,"beacon":95.,"stockade":31.,"shrine":215.,"statue":160.}.get(POST_KEY.get(key,key),135.)
	var tag={"id":next,"node":node,"p":p,"kind":key,"scale":scale,"side":side,"angle":angle,"solid":solid,"max":hit_points,"hp":hit_points,"lab":lab,"touched":.0,"tone":0.,"alive":true}
	records.append(tag)
	next+=1
	count+=1
	return tag
func uid(r):
	return ("lab:" if r.lab else "ground:")+POST_KEY.get(r.kind,r.kind)+":"+str(r.p.x)+":"+str(r.p.y)
func post(p,team=-1):
	for r in records:
		if r.alive and (team<0 or team==r.side) and r.p.is_equal_approx(p):return r
	return null

func damage_area(p,radius,amount,velocity=Vector2.ZERO,side=-1,touched=null,cause="impact"):
	if amount<=0.:return 0
	var n=0
	for r in records:
		if !r.alive or (side!=-1 and r.side!=-1 and side!=r.side):continue
		var distance=p.distance_to(r.p)
		if distance>radius+minf(.63,r.scale*.29):continue
		var seen="post/"+str(r.id)
		if touched!=null:
			if touched.has(seen):continue
			touched[seen]=true
		damage(r,amount,velocity if velocity!=Vector2.ZERO else (r.p-p).normalized(),cause)
		n+=1
	return n
func damage(r,amount,velocity=Vector2.ZERO,cause="impact"):
	if !r.alive:return
	var home=r.kind=="hearth" and (g.mp_active or r.side==0)
	if home:
		if g.testing:return
		r.hp=g.get_hp(r.side)
	r.hp=maxf(.0,r.hp-amount)
	if cause=="smoulder" and r.hp>.0:
		if home:g.set_hp(r.side,r.hp)
		return
	if r.hp>.0 and amount>.0:g.rites.fires.strike("post",r,cause)
	r.touched=2.7
	r.tone=clampf(amount/66.,.26,1.)
	if r not in hits:hits.append(r)
	if home:
		g.set_hp(r.side,r.hp)
		if r.side==(g.local_team if g.mp_active else 0):
			g.home_flash=.72
			if g.elapsed-g.hit_time>12.:
				g.hit_time=g.elapsed
				g.mixbus.say("danger",true)
				g.inform("Your hearth is under attack.   Space   Return home",4.)
	if r.hp<=0.:
		break_up(r,velocity,false,cause)
		return
	g.bodies.jolt(r.node,r.p,amount,velocity,cause)
	if cause!="punch":g.mixbus.spot("hit",r.p,.41,.38,19900+r.id)
	if g.visible_at(r.p) and !g.contact(r.p,cause,velocity,1.56,.14):
		g.fx.burst(r.p,Color("#d49e63"),.68,6,.37)

func sync():
	if g.expedition:return
	var sides_list=[0,1] if g.mp_active else [0]
	for s_i in sides_list:
		var home=post(g.get_home(s_i),s_i)
		if home:
			home.hp=g.get_hp(s_i)
			if home.hp<=0. and !g.testing:break_up(home)

func break_up(r,velocity=Vector2.ZERO,silent=false,cause="collapse"):
	if !r.alive:return
	g.rites.fires.detach("post",r.id)
	hits.erase(r)
	r.alive=false
	r.hp=.0
	count-=1
	broken+=1
	var node=r.node
	var was_lodge=false
	var occupied_rooms=0
	var unfinished=false
	if r.kind=="house" and !g.expedition and (g.mp_active or !r.side):
		var l_list=g.team_lodges[r.side] if g.mp_active else g.lodges
		var cons=g.constructions[r.side] if (g.mp_active and g.constructions.size()>r.side) else g.get("construction")
		for l in l_list.duplicate():
			if l.node==node:
				was_lodge=true
				unfinished=l.time>0.
				if cons:cons.demolish(l,silent)
				if l.time<=0.:occupied_rooms=4
				l_list.erase(l)
	elif r.kind=="house" and r.side==1 and !g.mp_active and g.get("twin"):unfinished=g.twin.house_lost(node,silent)
	elif r.kind=="hearth" and (g.mp_active or !r.side):
		g.set_hp(r.side,.0)
	if r.solid:w.unblock(r.p)
	if is_instance_valid(g.climate):
		for tree in g.climate.woods.duplicate():
			if tree.node==node:g.climate.woods.erase(tree)
	if r.lab:
		for item in g.lab_sites.duplicate():
			if item.p.is_equal_approx(r.p):g.lab_sites.erase(item)
	if !silent and was_lodge:
		if g.mp_active:g.team_limit[r.side]=maxi(4,g.team_limit[r.side]-occupied_rooms)
		else:g.limit=maxi(4,g.limit-occupied_rooms)
		if r.side==(g.local_team if g.mp_active else 0):
			g.inform("A lodge was lost. Rebuild to restore beds." if occupied_rooms else "The unfinished lodge collapsed.",3.1)
	if !silent:
		if r.kind=="hearth" and cause not in ["wave","tsunami","surf"] and w.altitude(r.p)>=.13:
			g.climate.blaze(r.p,.03,.87,3.8)
		if g.get("bodies")!=null:
			var size=r.scale
			if is_instance_valid(node):size=minf(r.scale,node.scale.x)
			var body_kind={"hearth":"hall","beacon":"beacon","shrine":"shrine","statue":"spire"}.get(r.kind,r.kind)
			if unfinished:body_kind="frame"
			g.bodies.destroy(r.p,body_kind,maxf(.04,size),r.angle,velocity,r.side,cause)
			g.bodies.retire(node)
		else:
			# The normal body breakup owns the onset and landing sounds.
			g.mixbus.spot("shatter",r.p,.71,.46,19900+r.id)
			if is_instance_valid(node):node.queue_free()
	else:
		if is_instance_valid(node):node.queue_free()
	r.node=null
	refresh()
func refresh():
	var positions=PackedVector2Array()
	for o in w.occupied:
		if o[0] not in g.GATES and positions.size()<20:positions.append(o[0])
	var n=positions.size()
	positions.resize(20)
	w.sea_mat.set_shader_parameter("sites",positions)
	w.sea_mat.set_shader_parameter("site_count",n)

func step(dt):
	if hits.is_empty():return
	for r in hits.duplicate():
		r.touched=maxf(.0,r.touched-dt)
		if !r.alive or !is_instance_valid(r.node) or r.touched<=0.:
			hits.erase(r)
			continue

func pack():
	var gone=[]
	var hurt=[]
	for r in records:
		# A broken lab item is removed from the lab manifest. Initial homes
		# and fortifications are regenerated by new_match before this diff.
		if !r.alive:
			if r.id<fixed_end:gone.append([uid(r),r.p,r.id])
		elif r.hp!=r.max:hurt.append([uid(r),r.hp])
	var ids={}
	for r in records:
		if r.alive:ids[uid(r)]=r.id
	return {"lost":gone,"hurt":hurt,"ids":ids,"next":next,"broken":broken}
func restore(data):
	var ids=data.get("ids",{})
	for a in data.get("lost",[]):
		for r in records:
			if r.alive and r.id<fixed_end and uid(r)==a[0] and (a.size()<3 or r.id==int(a[2])):
				break_up(r,Vector2.ZERO,true)
				break
	for a in data.get("hurt",[]):
		for r in records:
			if r.alive and uid(r)==a[0]:
				r.hp=clampf(a[1],.001,r.max)
				break
	for r in records:
		if r.alive:r.id=ids.get(uid(r),r.id)
	records.sort_custom(func(a,b):return a.id<b.id)
	next=data.get("next",next)
	broken=data.get("broken",broken)
	sync()
