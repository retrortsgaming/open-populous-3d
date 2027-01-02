extends RefCounted
# Team banners on lookouts, hearths and held shrines. Poles ride on the
# building they belong to, so recoil, fading and collapse take them along.
# One mesh and one material: the renderer draws all of them together.
# The flag of an expanded lodge and the washing are in craft.gd and homes.gd.
const Looks=preload("res://looks.gd")
const HUES=[Vector3(.026,.175,1.02),Vector3(1.0,.060,.026),Vector3(.02,.46,.05),Vector3(.95,.50,.02)]
var c
var g
var w
var cloth:ArrayMesh
var paint=ShaderMaterial.new()
var flags={}
var wait=.0
var ready=false

func _init(climate):
	c=climate
	g=c.g
	w=c.w
	ready=Looks.on("cloth_life")
	if !ready:return
	paint.shader=preload("res://pennon.gdshader")
	weave()

func weave():
	var v=PackedVector3Array()
	var n=PackedVector3Array()
	var uv=PackedVector2Array()
	var hue=PackedColorArray()
	var idx=PackedInt32Array()
	for p in spread(.24,idx):
		v.append(Vector3(p.x,p.y*.5-.5,.0))
		n.append(Vector3.BACK)
		uv.append(p)
		hue.append(Color(1,0,0))
	var stem=v.size()
	for ring in [[.0,.021,0.],[1.,.017,0.],[1.,.036,1.],[1.05,.036,1.],[1.11,.004,1.]]:
		for j in 6:
			var a=j*TAU/6.
			v.append(Vector3(cos(a)*ring[1],ring[0],sin(a)*ring[1]))
			n.append(Vector3(cos(a),.1,sin(a)).normalized())
			uv.append(Vector2.ZERO)
			hue.append(Color(0,ring[2],0))
	for r in [0,2,3]:
		for j in 6:
			var a=stem+r*6+j
			var b=stem+r*6+(j+1)%6
			idx.append_array(PackedInt32Array([a,a+6,b,b,a+6,b+6]))
	var arr=[]
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=v
	arr[Mesh.ARRAY_NORMAL]=n
	arr[Mesh.ARRAY_TEX_UV]=uv
	arr[Mesh.ARRAY_COLOR]=hue
	arr[Mesh.ARRAY_INDEX]=idx
	cloth=ArrayMesh.new()
	cloth.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	cloth.custom_aabb=AABB(Vector3(-1.6,-.6,-1.6),Vector3(3.2,4.,3.2))

# A flag in 24 by 8 fine pieces with its swallow tail cut, points as
# (0 at the pole to 1 at the tips, -1 below to 1 above). Fills in the triangles.
static func spread(notch:float,idx:PackedInt32Array)->PackedVector2Array:
	var out=PackedVector2Array()
	for i in 25:
		for j in 9:
			var v=j*.25-1.
			out.append(Vector2(i/24.*(1.-notch*(1.-absf(v))),v))
			if i<24 and j<8:
				var k=i*9+j
				# Mirrored halves, so the notch stays even.
				idx.append_array([k,k+1,k+9,k+1,k+10,k+9] if j<4 else [k,k+1,k+10,k,k+10,k+9])
	return out

func hoist(key,parent,local,pole,length0,side,up=true):
	var o=MeshInstance3D.new()
	o.mesh=cloth
	o.material_override=paint
	o.set_meta("pennon",true)
	parent.add_child(o)
	var size=parent.global_transform.basis.get_scale() if parent.is_inside_tree() else parent.transform.basis.get_scale()
	o.transform=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE/size),local)
	var seed0=fposmod(sin(float(hash(key)%9973))*437.7,1.)
	o.set_instance_shader_parameter("rig",Vector4(pole,length0,seed0,.0))
	var f={"node":o,"side":side,"next":side,"raise":1. if up else .0}
	flags[key]=f
	dress(f)
	return f

func dress(f):
	var hue=HUES[f.side] if f.side>=0 else Vector3(.44,.33,.19)
	f.node.set_instance_shader_parameter("livery",Vector4(hue.x,hue.y,hue.z,smoothstep(.0,1.,f.raise)))

func want(key,parent,local,pole,length0,side):
	var f=flags.get(key)
	if f and is_instance_valid(f.node) and !f.node.is_queued_for_deletion():
		f.next=side
		return
	# Nobody's tower flies nobody's cloth.
	if side<0:return
	hoist(key,parent,local,pole,length0,side)

func refresh():
	for t in c.towers:
		if !is_instance_valid(t.tower) or t.tower.get_child_count()==0:continue
		var m=t.tower.get_child(0)
		want("t"+str(t.p),t.tower,m.transform*Vector3(.0,.925,.0),.55,.80,t.team if t.get("team")!=null else t.get("dye",int(t.red)))
	for entry in g.dwellings:
		if !is_instance_valid(entry.node) or entry.node.get_child_count()==0:continue
		if !entry.p in w.homes:continue
		want("h"+str(entry.p),entry.node,entry.node.get_child(0).transform*Vector3(.0,.54,.0),1.05,.85,entry.team)
	# A dye house keeps a small one on its crown, a hut like any other below it.
	if g.village and g.village.dyes.any(func(n):return n):
		for s in g.village.sites:
			if s.kind!="dyehouse" or s.state!="ready" or s.has("frame_done"):continue
			var v=g.village.visuals.get(s.id)
			if v and is_instance_valid(v.node) and v.node.get_child_count():want("d"+str(s.id),v.node,v.node.get_child(0).transform*Vector3(.0,.72,.0),.52,.52,s.team)
	for i in g.gates.size():
		var gate=g.gates[i]
		if !is_instance_valid(gate.node):continue
		var key="g"+str(i)
		var side=gate.row if g.shared else (0 if gate.own==1 else (1 if gate.own==-1 else -1))
		if !flags.has(key) and side<0:continue
		if !flags.has(key):
			var spot=Node3D.new()
			c.add_child(spot)
			var p=gate.p+Vector2(1.62,-1.28)
			spot.transform=Transform3D(w.frame(p),w.spot(p,-.04))
			hoist(key,spot,Vector3.ZERO,2.5,1.35,side,false)
		else:flags[key].next=side
	for key in flags.keys():
		if !is_instance_valid(flags[key].node):flags.erase(key)

# A shrine that changes hands lowers one banner and raises the next.
func step(dt,instant=false):
	g.craft.house_cloth().set_shader_parameter("climate",c.state)
	if !ready:return
	paint.set_shader_parameter("climate",c.state)
	wait-=dt
	if wait<=.0 or instant:
		wait=.5
		refresh()
	for key in flags:
		var f=flags[key]
		if !is_instance_valid(f.node):continue
		# A lost tower lowers its cloth; a captured one changes it at once.
		var lower=key[0]=="g" or f.next<0
		var goal=1. if f.side==f.next and f.side>=0 else (.0 if lower else 1.)
		if f.side!=f.next and (!lower or f.raise<=.0):
			f.side=f.next
			dress(f)
		if f.raise!=goal:
			f.raise=goal if instant else move_toward(f.raise,goal,dt*.62)
			f.node.visible=f.raise>.004
			dress(f)
