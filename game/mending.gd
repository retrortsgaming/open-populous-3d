extends RefCounted

# A repair hand works on a replacement billet. A normal house, a narrow
# watch shaft and the end of a long hall can all be well inside their
# walk-grid footprint. The axe needs a piece of timber within arm's reach.
const SPAN=12
const CONTACT=.302
var v
var w
var gear
var live={}
var hands={}
var version=-1

func _init(village):
	v=village
	w=v.w
	gear=v.gear

func key(side):
	return "repair"+str(side)

func timber(side):
	var name=key(side)
	if gear.meshes.has(name):return
	if !gear.scaffold_paint:
		gear.scaffold_paint=ShaderMaterial.new()
		gear.scaffold_paint.shader=preload("res://scaffold.gdshader")
	gear.start(name)
	gear.builder.set_material(gear.scaffold_paint)
	var band=gear.DYED[maxi(0,side)]
	for side_x in [-1,1]:
		var x=.174*side_x
		for side_z in [-1,1]:
			var foot=Vector3(x*1.22,-.147,.234*side_z)
			var peg=Vector3(x,.269,-.027*side_z)
			gear.frame_post(foot+(foot-peg)*.69,peg,.029,gear.WOOD,.024,7)
		gear.frame_post(Vector3(x,.166,-.055),Vector3(x,.166,.055),.019,gear.BIND,.021,7,true)
		var cord=Vector3(.026,.0,.0)
		gear.frame_post(Vector3(x,CONTACT,.0)-cord,Vector3(x,CONTACT,.0)+cord,.051,band,.052,9,true)
	gear.frame_post(Vector3(-.212,.145,.0),Vector3(.212,.145,.0),.021,gear.WOOD,.02,6)
	gear.frame_post(Vector3(-.264,CONTACT,.0),Vector3(.263,CONTACT,.0),.046,gear.LIGHT,.047,10)
	gear.done(name)

func frame(point,s):
	var base=w.spot(point)
	var normal=w.up(point)
	var toward=(w.spot(s.p)-base).slide(normal).normalized()
	if toward.length_squared()<.9:toward=w.frame(point).z
	return Transform3D(Basis(normal.cross(toward),normal,toward),base+toward*v.STAND)

# Test against the rest position of each fixture. The simulation cannot
# depend on a swaying mesh or an optional camera visibility effect.
func obstructions(s):
	var obstacles=[]
	for item in v.g.climate.woods:
		if item.get("cleared",false) or item.p.distance_squared_to(s.p)>21.:continue
		var b=w.frame(item.p).rotated(w.up(item.p),item.angle)
		if item.kind=="stockade":
			# The supplied stockade is 1.908 x .172m. The village uses
			# a 1.36 width multiplier, unlike standalone sandbox fencing.
			var half_length=.955*item.scale*(1.36 if is_equal_approx(item.scale,.37) else 1.)
			obstacles.append([w.spot(item.p),b.x,b.z,half_length,item.scale*.09])
		elif item.kind=="oak":
			obstacles.append([w.spot(item.p),b.x,b.z,.18*item.scale,.18*item.scale])
	for p in v.piles:
		if p.distance_squared_to(s.p)>21.:continue
		var b=w.frame(p).rotated(w.up(p),-.38)
		obstacles.append([w.spot(p),b.x,b.z,.65,.355])
	for lamp in v.g.climate.lamps:
		if lamp.get("height",2.)>.18 or lamp.p.distance_squared_to(s.p)>21.:continue
		var b=w.frame(lamp.p)
		obstacles.append([w.spot(lamp.p),b.x,b.z,.18,.18])
	return obstacles

func clearance(obstacles,p):
	var gap=INF
	for wall in obstacles:
		var offset=p-wall[0]
		var along=maxf(.0,absf(offset.dot(wall[1]))-wall[3])
		var across=maxf(.0,absf(offset.dot(wall[2]))-wall[4])
		gap=minf(gap,along*along+across*across)
	return gap

func position(u,s):
	# Keep the approach closest to a worker's current side. Two repair
	# stands and the lookout ladder need different landing spaces.
	var beside=null
	for other in v.g.units:
		if other.id!=u.id and other.role=="hand" and other.task=="repair" and other.job==s.id:
			beside=frame(other.work_p,s).origin
			break
	var ladder=null
	if s.kind=="lookout":
		for tower in v.g.climate.towers:
			if tower.get("site",0)==s.id:
				ladder=tower.hatch_p
				break
	var origin=w.spot(s.p)
	var start=(u.p-s.p).angle()+((u.id%3)-1)*.34
	# Work outside both the longer wall of the hearth and any annex.
	var dist=s.r+v.STAND
	if s.kind=="hearth":dist*=1.17
	elif s.level>1:dist=maxf(dist,1.52)
	var choice=null
	var least=INF
	var fences=obstructions(s)
	var tangent=w.frame(s.p)
	# Try the usual radius first. The longer reach is only needed for
	# crowded plots, such as a fenced cottage or a damaged guard post.
	for ring in 3:
		if choice!=null:break
		for i in 18:
			var offset=((i+1)>>1)*TAU/18.*(1. if i%2 else -1.)
			var a=start+offset
			var forward=tangent*Vector3(cos(a),0,sin(a))
			var p=w.coords(origin+forward*(dist+.215*ring))
			if !w.passable(p) or p.distance_to(s.p)>s.r+1.14:continue
			if ladder!=null and p.distance_squared_to(ladder)<.44:continue
			var score=u.p.distance_squared_to(p)+absf(offset)*.35
			if score>=least:continue
			var bench=frame(p,s)
			if beside!=null and bench.origin.distance_squared_to(beside)<.36:continue
			if clearance(fences,bench.origin)<.112 or clearance(fences,w.spot(p))<.052:continue
			var centre=w.coords(bench.origin)
			if absf(w.altitude(centre)-w.altitude(p))>.186:continue
			for other in v.g.units:
				if other.id!=u.id and !other.ship and other.p.distance_squared_to(p)<.44:
					score+=60.
					break
			if score>=least or !w.reachable(u.p,p):continue
			least=score
			choice=p
	if choice==null or !v.g.order(u,choice,true):return false
	if u.task!="repair" or u.job!=s.id:v.release_claim(u)
	u.work_p=choice
	return true

func touch(s,u):
	if !live.has(s.id):
		s.repair_jigs={}
		live[s.id]={}
	var entries=s.repair_jigs
	if !entries.has(u.id):entries[u.id]={"foot":u.work_p,"age":0}
	# A recent cancellation may still leave a bench folding away.
	# Establish the next one after its predecessor has gone.
	if entries[u.id].foot.distance_squared_to(u.work_p)>.000025:return false
	hands[u.id]=s.id
	return true

func piece(id,worker):
	return live.get(id,{}).get(worker)

func restore(s):
	if !s.has("repair_jigs") or s.repair_jigs.is_empty():return
	live[s.id]={}
	for id in s.repair_jigs:place(s,id)

func place(s,id):
	var shell=v.visuals[s.id].node
	var mesh=piece(s.id,id)
	if !mesh:
		timber(s.team)
		mesh=gear.spawn(shell,key(s.team))
		mesh.set_meta("repair_bench",true)
		live[s.id][id]=mesh
	var entry=s.repair_jigs[id]
	var amount=smoothstep(.0,SPAN,entry.age)
	var pose=frame(entry.foot,s)
	pose.origin+=pose.basis.z*.083*(1.-amount)-pose.basis.y*.117*(1.-amount)
	# Assemble in the structure's rest space. An impact can sway the
	# whole assembly, but never changes the next tick's position.
	var basis=w.frame(s.p).rotated(w.up(s.p),s.angle).scaled_local(shell.scale)
	mesh.transform=Transform3D(basis,w.spot(s.p)).affine_inverse()*pose
	v.panel(shell,mesh,amount)

func step():
	var shift=version!=w.revision
	version=w.revision
	for site in live.keys():
		var s=v.registry[site]
		for id in s.repair_jigs.keys():
			var entry=s.repair_jigs[id]
			var held=hands.get(id,0)==site
			if held and entry.age==SPAN and !shift:continue
			entry.age=mini(SPAN,entry.age+(1 if held else -1))
			if entry.age>0:
				place(s,id)
				continue
			var mesh=piece(site,id)
			if is_instance_valid(mesh):
				v.panel(v.visuals[site].node,mesh,.0)
				if v.g.sight:v.g.sight.release_coat(mesh)
				mesh.queue_free()
			live[site].erase(id)
			s.repair_jigs.erase(id)
		if s.repair_jigs.is_empty():retire(s)
	hands.clear()

func retire(s):
	# At demolition the parent is handed to physical collapse along
	# with the existing timber at its current opacity.
	live.erase(s.id)
	s.erase("repair_jigs")
