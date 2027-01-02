extends "res://kinds/base.gd"

# The mountain has opened. Two villages, two roads north, and a stream of
# lava down each. One brother walks in front of each household. They walk
# while two of ours are near. If the lava is quicker, soldiers of all coats
# pick them up and carry them: nobody burns, whatever we do. Undertow,
# Terrace and Earthquake at the tip of a stream hold it for 30 s, Homeward
# over a household moves them on for 25 s.
# TASKS: site, n (walkers with the brothers), roads [a,b], secs.
# marks: heads "a","b" (at = met, done = carried until), points "a0".. "b0"..
# (at = when the lava came). aux: ga gb metres*100 of lava, ha hb held until.
const PACE=.66
const CARRY=.78
const REACH=5.4
const HOLD=30
const FETCH=11
const POINTS=9
const SIDES=["a","b"]
var line={"a":PackedVector2Array(),"b":PackedVector2Array()}
var drawn=-1

func enter():
	v.valley.make_peace()
	var from=w.CROWN+Vector2(-7.,2.)
	v.valley.brothers(from)
	v.valley.send_on()
	for i in 2:
		var k=SIDES[i]
		var start=w.nearest(v.locate(task().roads[i]),10)
		s().marks.append({"id":k,"p":start,"at":0,"done":0})
		s().aux["g"+k]=0
		s().aux["h"+k]=0
		var b=v.valley.who(i)
		if b:_bring(b,start)
	for i in 2:_course(SIDES[i])
	for i in range(2,int(task().n)):
		var side=0 if i<5 else 1
		if i==int(task().n)-1:continue # his mother is still inside
		_step_out(side,i)

func _step_out(side,i):
	var p=head(SIDES[side]).p
	var q=w.nearest(p+Vector2.from_angle(i*2.4)*1.1,5)
	# In both houses a woman, a child in the first one. The last to come out is
	# the red soldier's mother.
	return v.valley.fresh(q if q!=null else p,-1,"child" if i==3 else ("woman" if i in [2,6,int(task().n)-1] else ""))

# The brothers are up at the stone when it starts. The fade into this beat is
# the scene before it, so they may already stand where they are needed.
func _bring(u,p):
	g.omens.stop(u)
	var q=w.nearest(p,5)
	if q==null:return
	u.p=q
	u.stun=0.
	u.hp=u.max
	v.valley.stand(u)
	g.place_unit(u)

# Down from the crater to the houses, then along the road behind the people.
func _course(k):
	var start=head(k).p
	var vent=w.nearest(w.VENT.move_toward(start,4.6),8)
	var road=w.path(vent,start) if vent!=null else PackedVector2Array()
	var north=w.path(start,w.nearest(site(),8))
	var whole=PackedVector2Array()
	if vent!=null:whole.append(w.VENT.move_toward(vent,2.6))
	whole.append_array(road)
	whole.append_array(north)
	var all0=_length(whole)
	var stop=all0-_length(north)*.24
	for i in POINTS:s().marks.append({"id":k+str(i),"p":_at(whole,stop*i/(POINTS-1.)),"at":0,"done":0})

static func _length(path):
	var n=0.
	for i in range(1,path.size()):n+=path[i-1].distance_to(path[i])
	return n

static func _at(path,d):
	for i in range(1,path.size()):
		var n=path[i-1].distance_to(path[i])
		if d<=n:return path[i-1].move_toward(path[i],d)
		d-=n
	return path[-1]

func head(k):
	for m in s().marks:
		if m.id==k:return m
	return {"id":k,"p":site(),"at":0,"done":0}

# The marks lie on the road, but a straight line between two of them would
# climb over the hills beside it. So the bed follows the road, one point
# about every metre, and stays where it is when the ground changes later.
var beds={}
func points(k):
	if beds.has(k):return beds[k]
	var list=PackedVector2Array()
	for m in s().marks:
		if m.id.length()==2 and m.id[0]==k:list.append(m.p)
	if list.size()<POINTS:return list
	var bed=PackedVector2Array([list[0]])
	for i in range(1,list.size()):
		var part=w.path(list[i-1],list[i]) if i>1 else PackedVector2Array()
		if !part.is_empty() and _length(part)<list[i-1].distance_to(list[i])*2.2+2.:
			for q in part:
				if q.distance_to(bed[-1])>.2:bed.append(q)
		if list[i].distance_to(bed[-1])>.05:bed.append(list[i])
	var all0=_length(bed)
	var even=PackedVector2Array()
	var n=maxi(POINTS-1,ceili(all0))
	for i in n+1:even.append(_at(bed,all0*i/n))
	beds[k]=even
	return even

# Where the stream runs into water it ends: metres along the bed, or INF. The
# lava itself keeps its pace, but what nobody can see hurts nobody.
var wet={}
var wet_at=-1
func cut(k):
	if wet_at!=w.revision:
		wet_at=w.revision
		wet.clear()
	if !wet.has(k):
		wet[k]=INF
		var list=points(k)
		var all0=_length(list)
		var d=3.
		while d<all0:
			if w.altitude(_at(list,d))<.05:
				wet[k]=d
				break
			d+=.5
	return wet[k]

func tip(k):
	var list=points(k)
	return _at(list,aux("g"+k)*.01) if list.size() else w.VENT
func full(k):return _length(points(k))
func held(k):return s().clock<aux("h"+k)
# When the streams have run out, whoever is still on the road is carried in.
func carried(k):return s().clock<head(k).done or s().clock-s().phase_at>(int(task().get("secs",200))+25)*HZ

func band(side):
	var c=s().caravan
	var list=[]
	var pick=[0,2,3,4] if side==0 else [1,5,6,7]
	for i in pick:
		if i<c.size():
			var u=v.valley.who(i)
			if u:list.append(u)
	return list

func waiting():return aux("door")>0 and s().caravan.size()<int(task().n)
func home0(k):return head(k).p.distance_to(site())<4.6

func step():
	for k in SIDES:_flow(k)
	if s().clock%8:return
	v.valley.gather(site()+Vector2(0,3.),3.,9.,func(_u):return true)
	for i in 2:_walk(i)
	if s().clock%16==0:_heat()

func _flow(k):
	if held(k) or s().clock-s().phase_at<4*HZ:return
	var secs=float(task().get("secs",200))
	if s().clock%10:return
	var before=aux("g"+k)
	var after=mini(roundi(full(k)*100.),before+maxi(1,roundi(full(k)*100./secs*.25)))
	s().aux["g"+k]=after
	var step0=full(k)/(POINTS-1.)
	for m in s().marks:
		if m.id.length()==2 and m.id[0]==k and m.at==0 and int(m.id[1])*step0<=after*.01:
			m.at=s().clock
			if int(m.id[1])>0:
				v.tale.event("lava%s%s"%[k,m.id[1]])
				g.mixbus.spot("quakeb",m.p,.3,1.2,880+int(m.id[1]))

func _walk(side):
	var k=SIDES[side]
	var m=head(k)
	# Somebody drowned at the edge of a cast: another of the household comes
	# out of the door, so the eight can still be eight.
	for i in ([2,3,4] if side==0 else [5,6,7]):
		if i<s().caravan.size() and v.valley.who(i)==null:v.valley.fresh(m.p,i,"child" if i==3 else ("woman" if i in [2,6,int(task().n)-1] else ""))
	var people=band(side)
	if people.is_empty():return
	var escort=near(m.p,9.).size()>=2
	if escort and m.at==0:
		m.at=s().clock
		v.tale.event("door%d"%(side+1))
		if side==1 and s().caravan.size()<int(task().n) and aux("door")==0:s().aux.door=s().clock
	# The soldier has gone in for his mother. We hold this until they're out.
	var late=s().caravan.size()<int(task().n)
	if side==1 and late and ((aux("door")>0 and s().clock-aux("door")>FETCH*HZ) or carried(k)):
		_step_out(1,int(task().n)-1)
		late=false
	var hot=tip(k).distance_to(m.p)<3.4 and !home0(k)
	if hot and !carried(k):
		m.done=s().clock+9*HZ
		v.tale.event("carried")
		g.inform("Soldiers of every coat have picked them up. They're moving.",4.)
	if side==1 and late:return
	if (escort or carried(k)) and !home0(k):
		if line[k].is_empty() or s().clock%(4*HZ)==0 or line[k][-1].distance_to(site())>6.:line[k]=w.path(m.p,w.nearest(site(),8))
		var go0=(CARRY if carried(k) else PACE)*8./HZ
		if line[k].is_empty():_dry(m)
		else:m.p=_at(_join(m.p,line[k]),go0)
	for j in people.size():
		var u=people[j]
		var aim=m.p
		if j:aim=m.p+Vector2.from_angle(j*2.1+side)*1.15
		if home0(k):aim=site()+Vector2(-3.+6.*side,1.6)+Vector2.from_angle(j*1.6)*1.3
		if u.p.distance_to(aim)>9.5 and carried(k):_bring(u,m.p)
		v.valley.go(u,aim,.75)

# What is left of a path once somebody stands somewhere along it.
func _join(p,path):
	var best=0
	for i in path.size():
		if path[i].distance_squared_to(p)<path[best].distance_squared_to(p):best=i
	var rest=PackedVector2Array([p])
	if best+1<path.size() and p.distance_to(path[best+1])<path[best].distance_to(path[best+1])+.05:best+=1
	for i in range(best,path.size()):
		if path[i].distance_to(p)>.05:rest.append(path[i])
	if rest.size()<2:rest.append(path[-1])
	return rest

# Undertow took the road as well as the lava. The sea bed comes back by itself.
func _dry(m):
	if !w.edits.is_empty() or s().clock<aux("dry")+6*HZ:return
	s().aux.dry=s().clock
	w.reshape(m.p.move_toward(site(),4.),true,m.p)

# Nobody burns. Whoever stands in it jumps out of it.
func _heat():
	for k in SIDES:
		var list=points(k)
		var far=minf(aux("g"+k)*.01,cut(k))
		if far<1.:continue
		for u in g.units:
			if ((u.id+(s().clock>>4))&1) or u.team or u.hp<=.0 or u.ship or u.garrison or u.ragdoll:continue
			for i in range(1,list.size()):
				var from=list[i-1]
				var to=list[i]
				var step0=from.distance_to(to)
				if (i-1)*step0>far:break
				var q=Geometry2D.get_closest_point_to_segment(u.p,from,to)
				if from.distance_to(q)+(i-1)*step0>far or q.distance_squared_to(u.p)>1.7:continue
				if u.hp>14.:g.hurt(u,5.,true,(u.p-q).normalized(),"lava")
				if u.index>=u.route.size() or u.route[-1].distance_to(q)<1.8:
					var out=w.nearest(q+(u.p-q).normalized()*3.,4)
					if out!=null:g.order(u,out)
				break

# The tip of a stream that still runs, or a step ahead of it.
func _meets(k,p):
	var d=aux("g"+k)*.01
	if d>=full(k)-.1:return false
	return [-1.5,0.,2.,4.].any(func(ahead):return _at(points(k),clampf(d+ahead,0.,full(k))).distance_to(p)<=REACH)

func wants(id,p):
	var here=id in ["undertow","terrace","earthquake"] and SIDES.any(func(k):return _meets(k,p))
	return Keepout.NEAR if here else 0
func keeps():return []

func power(id,p):
	if id=="recall":
		# Homeward over a household that is cut off: they are out of there.
		for k in SIDES:
			if head(k).p.distance_to(p)<6. and !home0(k):
				head(k).done=s().clock+25*HZ
				s().count+=1
				g.inform("Homeward has them. They're clear of the lava.",3.5)
		return
	if id not in ["undertow","terrace","earthquake"]:return
	for k in SIDES:
		if !_meets(k,p):continue
		s().aux["h"+k]=s().clock+HOLD*HZ
		s().count+=1
		v.tale.event("held")
		g.fx.ritual(tip(k),1,2.6)
		g.inform("The lava is standing still. Half a minute.",3.5)
		v.trace(["lava held",k,id,p])

func done():
	if s().clock%8:return false
	if s().caravan.size()<int(task().n):return false
	for i in int(task().n):
		var u=v.valley.who(i)
		if !u or u.p.distance_squared_to(site())>64.:return false
	return true

# They go on as what they are: people of two villages on one beach.
func leave():
	for i in range(2,s().caravan.size()):
		var u=v.valley.who(i)
		if u:
			u.front=1 if i<5 else 2
			v.valley.stand(u)
	v.valley.send_on()
	s().small.clear()

func behind():
	for i in 2:
		if !home0(SIDES[i]):return i
	return 0

# The household nobody is with, or else the one with the lava closest.
func target():
	var best=null
	for k in SIDES:
		if home0(k):continue
		var m=head(k)
		var cost=tip(k).distance_to(m.p)+(60. if near(m.p,9.).size()>=2 else 0.)
		if best==null or cost<best[0]:best=[cost,m.p]
	return best[1] if best else site()

func working():
	for k in SIDES:
		if !home0(k) and (near(head(k).p,9.).size()>=2 or carried(k)):return true
	return false
func progress():
	if waiting():return "Hold the lava at the door"
	var there=0
	for i in int(task().n):
		var u=v.valley.who(i)
		if u and u.p.distance_squared_to(site())<64.:there+=1
	return "%d / %d on the north shore"%[there,int(task().n)]
func ratio():
	var sum=0.
	for k in SIDES:
		var all0=maxf(1.,points(k)[-1].distance_to(site())*4.) if points(k).size() else 1.
		sum+=1.-clampf(head(k).p.distance_to(site())/all0,0.,1.) if !home0(k) else 1.
	return clampf(sum*.5,0.,1.)
func hint():
	for k in SIDES:
		if !home0(k) and head(k).at==0 and tip(k).distance_to(head(k).p)<11.:return "The lava is close to the other houses. Undertow, Flatten Land or Earthquake at its tip stops it."
	return ""
func banner():
	for k in SIDES:
		if !home0(k) and !held(k) and tip(k).distance_to(head(k).p)<7.:return "The lava is close"
	return ""
func calls():
	var list=[]
	for k in SIDES:
		if !home0(k) and near(head(k).p,9.).size()<2 and !carried(k):list.append({"p":head(k).p,"h":1.5})
	return list

# --- pictures -------------------------------------------------------------------

var shade=[]
var glow=[]
var shown=[0.,0.]
var vapour=[]
func wake():
	if !v.valley.paints():return
	for i in 2:
		var node=MeshInstance3D.new()
		node.name="LavaStream"
		var mat=ShaderMaterial.new()
		mat.shader=preload("res://lava_stream.gdshader")
		var tex=NoiseTexture2D.new()
		tex.seamless=true
		tex.width=256
		tex.height=256
		tex.noise=FastNoiseLite.new()
		tex.noise.frequency=.02
		mat.set_shader_parameter("noise",tex)
		node.material_override=mat
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.board.add_child(node)
		nodes.append(node)
		shade.append(mat)
		for j in 3:
			var lamp=OmniLight3D.new()
			lamp.light_color=Color("ff6a24")
			lamp.omni_range=6.5
			lamp.omni_attenuation=1.2
			lamp.shadow_enabled=false
			g.board.add_child(lamp)
			nodes.append(lamp)
			glow.append(lamp)
	for i in 2:
		var node=Node3D.new()
		node.name="LavaSteam"
		node.visible=false
		g.board.add_child(node)
		nodes.append(node)
		vapour.append([node,g.climate.cloud(4,3,node,1.25),.0])

func _ribbon(k):
	var path=points(k)
	var fine=PackedVector2Array()
	var all0=minf(_length(path),cut(k)+.4)
	var n=ceili(all0/.45)
	for i in n+1:fine.append(_at(path,all0*i/n))
	# Round the corners between the nine points.
	for pass0 in 5:
		var soft=fine.duplicate()
		for i in range(1,fine.size()-1):soft[i]=(fine[i-1]+fine[i]*2.+fine[i+1])*.25
		fine=soft
	var verts=PackedVector3Array()
	var uvs=PackedVector2Array()
	var idx=PackedInt32Array()
	for i in fine.size():
		var dir=(fine[mini(i+1,fine.size()-1)]-fine[maxi(i-1,0)]).normalized()
		var across=dir.orthogonal()*(1.45+.35*sin(i*.37)+.2*sin(i*.91))
		# A tongue narrows where it meets the water.
		if cut(k)<INF:across*=lerpf(.45,1.,smoothstep(0.,1.6,all0-all0*i/n))
		for j in 7:
			var side=j/6.
			var p=fine[i]+across*(side*2.-1.)
			var rise=.07+.12*(1.-pow(absf(side*2.-1.),2.))
			verts.append(w.up(p)*(w.R+maxf(.0,w.altitude(p))+rise))
			uvs.append(Vector2(all0*i/n,side))
			if i and j:
				var a=i*7+j
				idx.append_array(PackedInt32Array([a-8,a-7,a-1,a-1,a-7,a]))
	var arr=[]
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=verts
	arr[Mesh.ARRAY_TEX_UV]=uvs
	arr[Mesh.ARRAY_INDEX]=idx
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	return mesh

func render(dt):
	if nodes.is_empty():return
	if drawn!=w.revision:
		drawn=w.revision
		for i in 2:nodes[i*4].mesh=_ribbon(SIDES[i])
	for i in 2:
		var k=SIDES[i]
		var far=aux("g"+k)*.01
		shown[i]=far if absf(shown[i]-far)>4. else lerpf(shown[i],far,1.-exp(-dt*3.))
		shade[i].set_shader_parameter("front",shown[i])
		shade[i].set_shader_parameter("now",g.elapsed)
		shade[i].set_shader_parameter("night",g.climate.state.x)
		shade[i].set_shader_parameter("cool",smoothstep(0.,1.,clampf((aux("h"+k)-s().clock)/80.,0.,1.)) if held(k) else 0.)
		for j in 3:
			var lamp=glow[i*3+j]
			var at=minf(shown[i],cut(k))-.4-j*5.5
			lamp.visible=at>.2
			if !lamp.visible:continue
			var p=_at(points(k),at)
			lamp.position=w.up(p)*(w.R+maxf(0.,w.altitude(p))+1.1)
			lamp.light_energy=(1.7-.4*j)*(.9+.1*sin(g.elapsed*(5.+j)+i*2.))*(.45 if held(k) else 1.)
		# Steam where it meets the water, and it thins out when the gap closes.
		var row=vapour[i]
		var meets=cut(k)<INF and shown[i]>=cut(k)-.3
		row[2]=move_toward(row[2],1. if meets else 0.,dt*.7)
		row[0].visible=row[2]>.004
		if meets:
			var q=_at(points(k),cut(k))
			row[0].transform=Transform3D(w.frame(q),w.up(q)*(w.R+.06))
		row[1].set_instance_shader_parameter("density",.95*row[2])
		row[1].set_instance_shader_parameter("steam",.85)
