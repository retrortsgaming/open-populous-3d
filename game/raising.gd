extends RefCounted
# Every boat and balloon that is ordered is built before it can be used. This keeps
# the rules all of them share: how long it takes, what was paid, what a blow does to
# it, what comes back when it is given up. A skiff is put together by shipwright.gd.
# The balloon is raised here: basket, pegs, ropes, the cloth rolled out over the grass,
# filled, stood up, tied down.
#
# All that is saved is c.raise in the record of the craft, and it is there only while
# she is being built: t (0..1), what was paid, and where she is built. Craft without it
# are finished, so matches of older versions load as they are.
const Paint=preload("res://launch_paint.gd")
const TAKES={"skiff":[7.4,2.9],"airship":[12.,5.6]}   # seconds; the second one in test mode
const START=.28       # health of a frame, as for every building
const BACK=.8         # share of what is not built in yet that comes back
const SIZE=Vector3(2.08,1.91,2.08)
const RIM=.67         # upper edge of the basket, metres over the ground
const SPREAD=1.1
const PART=.26        # one link of the line the cloth hangs on
const LINKS=14
const WIDE=[.37,.33,.28,.24,.28,.42,.60,.75,.85,.89,.84,.71,.45,.02]  # half width of the balloon at each
const TOP=3.36
const PEGS=[.95,-.95,2.2,-2.2]
const PEG_OUT=1.3
const PEG_HIGH=.26
const TIED=1.36       # the ropes are tied this far up from the rim
const BITS=7
const EDGE=Vector3(-.146603,.303536,.328261)          # the mallet as it lands
var fleet
var g
var w
var views={}      # craft id -> what is drawn of a balloon that is being raised
var undoing=[]    # craft that were given up and come apart
var loosened=[]   # ropes and pegs of a balloon that is ready
static var program

func _init(system):
	fleet=system
	g=fleet.g
	w=g.world
	boot()

# ---- rules for every craft -------------------------------------------------------

func seconds(c)->float:
	var t:float=TAKES[c.kind][1 if g.testing and !c.team else 0]/g.tribes.pace(c.team)
	# The ribs stand ready in a yard, and the way from there to the berth is longer.
	return t*(.7 if c.has("raise") and c.raise.get("way")=="yard" else 1.)

func order(c,free=false):
	var item=g.A.ACTIONS[c.kind]
	free=free or g.testing and !c.team
	c.raise={"t":.0,"wood":0 if free else int(item.wood),"light":0 if free else int(g.light_cost(c.kind,c.team))}
	c.hp=START*c.max

func grow(c,dt)->float:
	var k=minf(dt/seconds(c),1.-c.raise.t)
	c.raise.t+=k
	c.hp=minf(c.max,c.hp+(1.-START)*c.max*k)
	c.touched=maxf(.0,c.touched-dt)
	return c.raise.t

static func valid(c)->bool:
	var r=c.get("raise")
	if r==null:return !c.has("raise")
	if !(r is Dictionary) or !(r.get("t") is float) or !is_finite(r.t) or r.t<.0 or r.t>1.:return false
	for key in ["wood","light"]:
		if !(r.get(key) is int) or r[key]<0 or r[key]>1000:return false
	if !c.passengers.is_empty():return false
	for key in ["foot","dir"]:
		if r.has(key) and !(r[key] is Vector2 and r[key].is_finite()):return false
	if r.has("site") and !(r.site is int):return false
	if r.has("turn") and !(r.turn is float and is_finite(r.turn)):return false
	if !c.air and (r.get("way") not in ["yard","sand","berth"] or !(c.get("dst") is Vector2)):return false
	return true

func refund(c)->Vector2i:
	if !g.tribes.led(c.team) or !c.has("raise"):return Vector2i.ZERO
	var left=BACK*(1.-c.raise.t)
	return Vector2i(floori(c.raise.wood*left),floori(c.raise.light*left))

func ready(c):
	if !g.tribes.here(c.team) or g.expiry>.0:return
	g.tribes.tell(c.team,("Balloon ready. Right-click the basket to board." if c.air else "Skiff ready. Right-click the sail to board."),3.2)

func hurt(c,amount):
	c.touched=1.
	c.hp=maxf(.0,c.hp-amount)
	g.mixbus.spot("hit",c.p,.45,.2,c.id)
	if g.visible_at(c.p):g.contact(c.p,"timber",Vector2.from_angle(c.touched+c.hp),.5,.3)
	if c.hp<=.0:give_up(c,true)

func can_cancel()->bool:
	var c=fleet.selected()
	return c!=null and c.team==g.row and c.has("raise") and g.state=="play" and g.armed==""

func cancel()->bool:
	if !can_cancel():return false
	if g.orders.hold("cancel_craft"):return true
	give_up(fleet.selected(),false)
	return true

# Broken or called off: she comes apart in the order she was put together, only faster.
func give_up(c,broken):
	var back=refund(c)
	if broken:fleet.wrecks[c.team]+=1
	fleet.passage.sink(c)
	fleet.clear_line(c)
	fleet.unpick(c)
	fleet.items.erase(c)
	fleet.registry.erase(c.id)
	var row={"c":c,"v":fleet.art.frames[c.id],"L":null}
	if !c.air and fleet.slips:row.L=fleet.slips.take_apart(c.id)
	elif views.has(c.id):
		for m in views[c.id].crew.duplicate():dismiss(views[c.id],m)
	undoing.append(row)
	if broken and g.visible_at(c.p):
		for i in 6:g.contact(c.p+Vector2.from_angle(i*1.05)*(.25+.15*(i%3)),"timber",Vector2.from_angle(i*1.05),.9,.35)
	g.mixbus.spot("hit" if broken else "carry",c.p,.6,.3,c.id)
	if !g.tribes.led(c.team):return
	var tribe=g.tribes.tribe(c.team)
	var before=tribe.mana
	g.village.wood[c.team]+=back.x
	tribe.mana=minf(150.,tribe.mana+back.y)
	g.village.update_pile(c.team)
	var name0="Balloon" if c.air else "Skiff"
	var text=name0+(" lost before it was ready" if broken else " cancelled")
	if back!=Vector2i.ZERO:text+="   /   %d timber and %s light salvaged"%[back.x,g.village.refund_label(tribe.mana-before)]
	if !g.tribes.here(c.team):return
	var was=g.row
	g.tribes.act(c.team)
	if broken:g.reject(text)
	else:g.inform(text)
	g.tribes.act(was)

# The strip under the map while such a craft is selected, like that of a building.
func strip(h,x,top,c):
	h.label(h.bold,"Balloon" if c.air else "Skiff",x-202,top+23,16,h.SHELL,0,120)
	h.label(h.pen,"Being built",x-73,top+23,15,h.PALE,0,85)
	h.label(h.bold,"%d%%"%floori(100.*c.raise.t),x+49,top+23,15,h.JADE,2,36)
	h.meter(x-202,top+30,251,3,c.raise.t,h.HONEY)
	h.side_button("cancel_craft",Rect2(x+65,top+4,147,33),"Cancel","Del")

func tip()->String:
	var c=fleet.selected()
	if c==null or !c.has("raise"):return ""
	var back=refund(c)
	return "Cancel now to recover %d timber and %d light. The refund falls as work progresses."%[back.x,back.y]

# Trials only: as if the time had passed.
func hurry(c):
	if !(c is Dictionary):return
	for i in 4000:
		if fleet.afloat(c) or !fleet.registry.has(c.id):return
		fleet.step(.025)

func step(dt):
	for c in fleet.items:
		if !c.air or !c.has("raise"):continue
		var V=views.get(c.id)
		if !V:V=dress(c)
		var was=c.raise.t
		var t=grow(c,dt)
		c.velocity=.0
		cues(c,was,t,dt)
		for m in V.crew.duplicate():work(c,V,m,dt)
		if t>=1.:finish(c)
	for row in undoing.duplicate():
		row.c.raise.t-=dt*maxf(.5,row.c.raise.t)*1.5
		if row.c.raise.t<=.0:bury(row)
	for row in loosened.duplicate():
		row.left-=dt/.9
		if row.left<=.0:
			row.V.root.queue_free()
			loosened.erase(row)

func draw():
	for row in undoing:
		if row.L:
			row.L.t=row.c.raise.t*row.L.plan.go
			row.L.rate=.0
			fleet.slips.paint(row.L,.0)
		else:show(row.c,row.v,.0)
	for row in loosened:lines(row.V,1.,maxf(.0,row.left-clampf(g.step_bank,.0,.025)/.9))
	for id in views:
		for m in views[id].crew:pose_hand(views[id],m)

func bury(row):
	undoing.erase(row)
	var id=row.c.id
	if row.L:fleet.slips.clear_sand(row.L)
	if views.has(id):
		free_ground(views[id])
		views[id].root.queue_free()
		views.erase(id)
	row.v.lens.detach()
	row.v.node.queue_free()
	if row.v.ramp:row.v.ramp.queue_free()
	if fleet.art.frames.get(id)==row.v:fleet.art.frames.erase(id)

# Before another match is put in the place of this one.
func forget():
	for id in views:
		free_ground(views[id])
		if is_instance_valid(views[id].root):views[id].root.queue_free()
	for row in loosened:
		if is_instance_valid(row.V.root):row.V.root.queue_free()
	views.clear()
	undoing.clear()
	loosened.clear()

# ---- the balloon -------------------------------------------------------------------

const HEAD="""uniform vec4 spine[14];
uniform vec3 land[14];   // the ground along the cloth: in the middle, and SPREAD to each side
uniform vec2 way=vec2(1.,0.);
uniform float woven=9.;
uniform float roped=9.;
uniform float laid=9.;
uniform float bale=1.;
varying float hidden_away;
"""
# spine: place (along, up), lean and roundness of the cloth for every link from the rim up.
const BEND="""	vec3 size=vec3(2.08,1.91,2.08);
	vec3 m=(VERTEX+vec3(0.,.95,0.))*size;
	float a=m.y-.67;
	hidden_away=0.;
	if(a<=0.){if(m.y>woven)hidden_away=1.;}
	else{
		vec2 across=vec2(-way.y,way.x);
		float over=max(a-laid,0.);
		float k=clamp(min(a,laid)/.26,0.,12.999);
		int i=int(k);
		vec4 q=mix(spine[i],spine[i+1],k-float(i));
		vec2 r=vec2(dot(m.xz,way),dot(m.xz,across));
		float sn=sin(q.z);float cs=cos(q.z);
		float f=q.w;
		float flat0=(1.-f)*smoothstep(.8,1.1,a);
		float wide=1.+.42*flat0;
		vec2 p=q.xy+vec2(cs,-sn)*r.x*f;
		float side=r.y*wide;
		vec2 dent=vec2(0.);
		if(flat0>0.){
			// Folds of cloth that lies, or is only half full.
			float u=a*8.+r.y*5.;float v=r.y*12.-a*3.;
			p.y+=flat0*.026*(sin(u)+sin(v)+1.);
			dent=flat0*.026*vec2(8.*cos(u)-3.*cos(v),5.*cos(u)+12.*cos(v));
		}
		if(over>0.){
			// What is not rolled out yet lies in a bale at the end of the rest.
			vec2 c0=q.xy;
			float b=over*2.6;
			p.x=c0.x+.10*over+.09*sin(b*3.1+r.y*3.);
			p.y=c0.y+.05+.10*abs(sin(b*1.7+r.x*2.))+.03*over;
			side*=.62;
			p=mix(c0,p,bale);
			side*=bale;
			if(bale<=0.)hidden_away=1.;
		}
		float g0=clamp(p.x/.3,0.,12.999);
		int j=int(g0);
		vec3 l3=mix(land[j],land[j+1],g0-float(j));
		float ground=mix(l3.x,side<0.?l3.y:l3.z,min(abs(side)/1.1,1.2))+.03*(1.-f);
		// Lying cloth follows a slope to the side as well.
		p.y+=(ground-l3.x)*(1.-f)*(1.-smoothstep(.15,.6,p.y-l3.x));
		p.y=max(p.y,ground+.016+(r.x<0.?.012:0.));
		if(a<.9&&a>roped)hidden_away=1.;
		VERTEX=vec3(way.x*p.x+across.x*side,p.y,way.y*p.x+across.y*side)/size-vec3(0.,.95,0.);
		vec3 n=NORMAL/size;
		vec2 nr=vec2(dot(n.xz,way),dot(n.xz,across));
		vec2 np=vec2(cs,-sn)*nr.x/max(f,.05)+vec2(sn,cs)*n.y;
		float ns=nr.y/wide;
		float long0=length(vec3(np,ns));
		np.x-=dent.x*long0;
		ns-=dent.y*long0;
		NORMAL=normalize(vec3(way.x*np.x+across.x*ns,np.y,way.y*np.x+across.y*ns)*size);
	}
	top=dot(normalize((MODEL_MATRIX*vec4(VERTEX,1.)).xyz),normalize(MODEL_NORMAL_MATRIX*NORMAL));
"""

static func boot():
	if !program:program=Paint.patched("res://landscape.gdshader",HEAD,BEND,"	if(hidden_away>.02)discard;\n")

# Behind the first loading picture, with the paints of the skiff.
static func prime(game,stack):
	boot()
	var o=game.asset("air")
	var m=o.get_child(0)
	var one=MeshInstance3D.new()
	one.mesh=m.mesh
	one.material_override=ShaderMaterial.new()
	one.material_override.shader=program
	stack.add_child(one)
	one.position=Vector3(.3,-.6,-2.)
	one.scale=Vector3.ONE*.02
	o.free()

static func span(t,a,b)->float:
	return clampf((t-a)/(b-a),.0,1.)
static func soft(t,a,b)->float:
	return smoothstep(.0,1.,span(t,a,b))

func begin(c):
	c.alt=w.altitude(c.p)+.074
	c.raise.turn=roomiest(c)
	fleet.art.create(c)
	dress(c)
	fleet.art.display(c)

func level(p)->float:
	return w.altitude(p)

# Which way the cloth is rolled out: level, dry, free of trees, houses and people.
func roomiest(c)->float:
	var frame=w.frame(c.p).rotated(w.up(c.p),c.heading)
	var home=w.spot(c.p)
	var things=[]
	for o in w.props:
		if o.kind!=w.fern and !o.small and !o.get("cleared",false) and o.p.distance_squared_to(c.p)<30.:things.append([o.p,.5])
	for o in g.climate.woods:
		if !o.get("cleared",false) and o.p.distance_squared_to(c.p)<30.:things.append([o.p,.6])
	for pair in w.occupied:
		if pair[0].distance_squared_to(c.p)<49.:things.append([pair[0],pair[1]+.2])
	for o in fleet.items:
		if o.id!=c.id and o.p.distance_squared_to(c.p)<30.:things.append([o.p,1.])
	for u in g.units:
		if !u.ship and u.hp>0 and u.p.distance_squared_to(c.p)<20.:things.append([u.p,.05])
	var best=.0
	var least=INF
	for i in 24:
		var a=i*TAU/24.
		var way=Vector3(cos(a),.0,sin(a))
		var cost=.0
		for k in range(1,12):
			var p=w.coords(home+frame*way*(k*.3))
			var h=w.altitude(p)
			cost+=absf(h-w.altitude(c.p))*1.4+(9. if h<.16 or !w.passable(p) else .0)
			for row in things:
				if row[0].distance_to(p)<row[1]+.55:cost+=3. if row[1]>.1 else .7
		if cost<least:
			least=cost
			best=a
	return best

func dress(c)->Dictionary:
	if views.has(c.id):return views[c.id]
	var v=fleet.art.frames[c.id]
	var a:float=c.raise.get("turn",.0)
	var V={"id":c.id,"way":Vector2(cos(a),sin(a)),"sheet":v.sheet,"whole":v.sheet.material_override,"crew":[],"beat":.4}
	var paint:ShaderMaterial=v.sheet.material_override.duplicate()
	paint.shader=program
	paint.set_shader_parameter("way",V.way)
	V.paint=paint
	v.sheet.material_override=paint
	V.pose=Transform3D(w.frame(c.p).rotated(w.up(c.p),c.heading),w.spot(c.p,.012))
	var back=V.pose.affine_inverse()
	V.land=PackedFloat32Array()
	var sides=PackedVector3Array()
	for i in LINKS:
		var row=[]
		for x in [.0,-SPREAD,SPREAD]:
			# The highest of three points, so no hump comes through between them.
			var high=-INF
			for k in ([-.12,.0,.12] if i>1 else [.0]):
				var q=V.way*(i*.3+k)+V.way.orthogonal()*-(x+k)
				high=maxf(high,(back*w.spot(w.coords(V.pose*Vector3(q.x,.0,q.y)))).y)
			row.append(high)
		V.land.append(row[0])
		sides.append(Vector3(row[0],row[1],row[2]))
	paint.set_shader_parameter("land",sides)
	V.root=Node3D.new()
	fleet.add_child(V.root)
	V.root.transform=V.pose
	var gear=g.craft
	if !gear.meshes.has("raise_rope"):
		gear.start("raise_rope")
		gear.stick(Vector3.ZERO,Vector3.UP,.016,gear.LINEN.darkened(.38),.016,5)
		gear.done("raise_rope")
		gear.start("raise_peg")
		gear.stick(Vector3(.0,-.16,.0),Vector3(.0,PEG_HIGH,.0),.034,gear.WOOD,.03,7)
		gear.stick(Vector3(.0,PEG_HIGH*.62,.0),Vector3(.0,PEG_HIGH*.8,.0),.044,gear.BIND,.044,7)
		gear.done("raise_peg")
	V.pegs=[]
	for turn in PEGS:
		var to=V.way.rotated(turn)*PEG_OUT
		V.pegs.append(back*w.spot(w.coords(V.pose*Vector3(to.x,.0,to.y))))
	V.stakes=many(V.root,gear.meshes.raise_peg,PEGS.size())
	V.ropes=many(V.root,gear.meshes.raise_rope,PEGS.size()*BITS)
	views[c.id]=V
	hold_ground(c,V)
	helpers(c,V)
	return V

func many(parent,mesh,n)->MultiMesh:
	var o=MultiMeshInstance3D.new()
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=mesh
	mm.instance_count=n
	mm.custom_aabb=AABB(Vector3(-4.,-1.,-4.),Vector3(8.,6.,8.))
	o.multimesh=mm
	parent.add_child(o)
	return mm

# Nobody is sent across the cloth while it lies there.
func hold_ground(c,V):
	if !fleet.slips:return
	fleet.slips.sand_id-=1
	V.lane=fleet.slips.sand_id
	var cells={}
	var here=Vector2i((c.p*2.).round())
	for i in range(3,14):
		for x in [-.8,-.4,.0,.4,.8]:
			var q=V.way*(i*.25)+V.way.orthogonal()*x
			var cell=Vector2i((w.coords(V.pose*Vector3(q.x,.0,q.y))*2.).round())
			if (cell-here).length_squared()>2:cells[cell]=true
	w.reserve_lane(V.lane,cells.keys())
	# Who stands there with nothing to do takes a few steps to the side.
	for u in g.units:
		if u.team!=c.team or u.ship or u.hp<=0 or u.index<u.route.size() or u.p.distance_squared_to(c.p)>20.:continue
		var q=V.pose.affine_inverse()*w.spot(u.p)
		var along=Vector2(q.x,q.z).dot(V.way)
		var off=Vector2(q.x,q.z).dot(V.way.orthogonal())
		if along<.5 or along>3.5 or absf(off)>.95:continue
		var to=V.way*along+V.way.orthogonal()*(1.5 if off>=.0 else -1.5)
		var spot=w.nearest(w.coords(V.pose*Vector3(to.x,.0,to.y)),2)
		if spot!=null and g.order(u,spot):u.order=false

func free_ground(V):
	if V.has("lane"):
		w.release_lane(V.lane)
		V.erase("lane")

# The line the cloth hangs on. Lying, it goes over the rim, down to the grass and along
# it, as high as the cloth is full. Standing, it is straight. In between every link has
# a share of its lean, so nothing is ever stretched.
func line(V,t:float)->PackedVector4Array:
	var full=span(t,.43,.80)
	var up=span(t,.60,.90)
	var out=PackedVector4Array()
	var round=[]
	for i in LINKS:
		var share=float(i)/(LINKS-1)
		var f=maxf(.035,smoothstep(.0,1.,clampf(full*1.55-.55*share,.0,1.)))
		round.append(f if i>3 else lerpf(1.,f,maxf(.0,i-1)/3.))
	var x=.0
	var y=RIM
	var leans=[]
	for i in LINKS-1:
		var ground=V.land[clampi(roundi((x+.2)/.3),0,LINKS-1)]
		var goal=ground+maxf(.03,WIDE[i+1]*round[i+1]*.93)
		var dy=clampf(goal-y,-.235,.17)
		if i==0:dy=.09
		elif i==1:dy=maxf(dy,-.05)
		var dx=sqrt(PART*PART-dy*dy)
		leans.append(atan2(dx,dy))
		x+=dx
		y+=dy
	x=.0
	y=RIM
	var last=.0
	for i in LINKS:
		var share=float(i)/(LINKS-1)
		# The crown lifts first and pulls the rest up after it.
		var k=smoothstep(.0,1.,clampf(up*1.25-.25*(1.-share),.0,1.))
		var lean=leans[mini(i,LINKS-2)]*(1.-k)
		if i:
			x+=sin(last)*PART
			y+=cos(last)*PART
		out.append(Vector4(x,y,.0 if i==0 else (last+lean)*.5,round[i]))
		last=lean
	return out

func show(c,v,riding):
	var V=views.get(c.id)
	if !V:V=dress(c)
	var rate=.0 if !fleet.registry.has(c.id) else 1./seconds(c)
	var t=minf(1.,c.raise.t+clampf(g.step_bank,.0,.025)*rate)
	# She begins to ride her ropes as they are tied, just as she will hover afterwards.
	var k=soft(t,.88,1.)
	var normal=w.up(c.p)
	var basis=w.frame(c.p).rotated(normal,c.heading)
	basis=basis.rotated(basis.x,sin(riding*.73)*.033*k)
	basis=basis.rotated(basis.z,.025*cos(riding*.6)*k)
	v.node.transform=Transform3D(basis,normal*(w.R+w.altitude(c.p)+lerpf(.012,.074,k)+sin(riding*.87)*.024*k))
	var mat:ShaderMaterial=V.paint
	mat.set_shader_parameter("climate",V.whole.get_shader_parameter("climate"))
	mat.set_shader_parameter("time",V.whole.get_shader_parameter("time"))
	mat.set_shader_parameter("woven",.74*soft(t,.01,.17))
	mat.set_shader_parameter("bale",soft(t,.12,.24))
	mat.set_shader_parameter("roped",.92*soft(t,.21,.31) if t<.31 else 9.)
	mat.set_shader_parameter("laid",lerpf(.9,1.45,soft(t,.12,.24)) if t<.29 else lerpf(1.45,TOP+.04,soft(t,.29,.46)))
	V.spine=line(V,t)
	# The cloth shivers as the hot air goes in.
	var shiver=soft(t,.45,.6)*(1.-soft(t,.82,.95))
	if shiver>.0:
		for i in range(4,LINKS):V.spine[i].w*=1.+.035*shiver*sin(g.elapsed*5.3+i*1.1)
	mat.set_shader_parameter("spine",V.spine)
	var flag=soft(t,.14,.22)
	v.flag.visible=flag>.01
	v.flag.scale=Vector3(1.,maxf(flag,.01),1.)
	v.flag.rotation.y=.118*sin(riding*1.68)
	lines(V,t,1.)

# Four pegs, and a rope from each to the shoulder of the balloon: slack on the grass
# first, taut when she stands. left: how much of them is still there afterwards.
func lines(V,t:float,left:float):
	var spine=V.get("spine",line(V,t))
	var k=TIED/PART
	var i=int(k)
	var q:Vector4=spine[i].lerp(spine[i+1],k-i)
	var across=V.way.orthogonal()
	var reach=soft(t,.33,.47)*smoothstep(.0,1.,left)
	var slack=.34*(1.-soft(t,.74,.97))+.45*(1.-left)
	for n in PEGS.size():
		var foot:Vector3=V.pegs[n]
		var down=soft(t,.03+.025*n,.10+.025*n)*smoothstep(.0,.5,left)
		var size=maxf(.001,down)
		V.stakes.set_instance_transform(n,Transform3D(Basis.from_scale(Vector3(size,1.,size)),foot-Vector3.UP*(1.-down)*.24))
		var side=Vector2.from_angle(PEGS[n])
		var r=.46
		var p=Vector2(q.x+cos(q.z)*side.x*r*q.w,q.y-sin(q.z)*side.x*r*q.w)
		var wide=-side.y*r*(1.+.4*(1.-q.w))
		var tie=Vector3(V.way.x*p.x+across.x*wide,p.y,V.way.y*p.x+across.y*wide)
		tie.y=maxf(tie.y,V.land[clampi(roundi(p.x/.3),0,LINKS-1)]+.05)
		var head=foot+Vector3.UP*PEG_HIGH*.72
		var from=head
		for b in BITS:
			var s=float(b+1)/BITS
			var to=head.lerp(tie,s*reach)-Vector3.UP*slack*4.*s*(1.-s)*reach
			to.y=maxf(to.y,lerpf(foot.y,tie.y-.05,s) if foot.y>tie.y else foot.y+.02)
			var d=to-from
			var at=n*BITS+b
			if reach<.01 or d.length()<.002:V.ropes.set_instance_transform(at,Transform3D(Basis.from_scale(Vector3.ONE*.0001),foot-Vector3.UP*.3))
			else:
				var y=d.normalized()
				var x=y.cross(Vector3.RIGHT if absf(y.x)<.8 else Vector3.BACK).normalized()
				V.ropes.set_instance_transform(at,Transform3D(Basis(x,d,x.cross(y)),from))
			from=to

func cues(c,was:float,t:float,dt):
	for row in [[.02,"beam"],[.17,"finish"],[.92,"beam"]]:
		if was<row[0] and t>=row[0]:g.mixbus.work_hit(c.p,c.id,row[1],.7)
	if was<.30 and t>=.30:g.mixbus.spot("ropes",c.p,.45,.4,c.id)
	if t>.45 and t<.9 and g.mixbus.has_method("follow"):g.mixbus.follow("canvas",c.p,.55,c.id)
	if t>.16:return
	var V=views[c.id]
	V.beat-=dt
	if V.beat<=.0:
		V.beat=.46
		g.mixbus.work_hit(c.p,c.id,"hammer")

func finish(c):
	var V=views[c.id]
	var v=fleet.art.frames[c.id]
	v.sheet.material_override=V.whole
	v.flag.visible=true
	v.flag.scale=Vector3.ONE
	for m in V.crew.duplicate():dismiss(V,m)
	free_ground(V)
	views.erase(c.id)
	loosened.append({"V":V,"left":1.})
	c.erase("raise")
	c.alt=w.altitude(c.p)+.074
	g.mixbus.spot("ropes",c.p,.5,.5,c.id)
	fleet.art.display(c)
	fleet.reroute(c)
	ready(c)

# ---- people --------------------------------------------------------------------------

# Up to two hands with nothing to do come over, drive the pegs and then hold the ropes
# while she stands up. Any order takes them away. She is finished without them too.
func helpers(c,V):
	if c.raise.t>.7:return
	var near=[]
	for u in g.units:
		if u.team!=c.team or u.role!="hand" or u.p.distance_squared_to(c.p)>46.:continue
		if !g.village.accepts_work(u) or u.task!="" or u.order or u.cargo or u.index<u.route.size() or u.garrison or u.stun>.0:continue
		if !u.get("after_delivery",{}).is_empty() or !u.auto_work or g.orders.waiting(u.id):continue
		near.append(u)
	near.sort_custom(func(a,b):return a.p.distance_squared_to(c.p)<b.p.distance_squared_to(c.p))
	var free=[0,1,2,3]
	for u in near.slice(0,4):
		if V.crew.size()==2:break
		for n in free:
			var foot:Vector3=V.pegs[n]
			var out=Vector3(foot.x,.0,foot.z).normalized()
			var spot=w.coords(V.pose*(foot+out*.36))
			if !w.passable(spot):continue
			var route=w.path(u.p,spot)
			if route.is_empty() and u.p.distance_to(spot)>.3:continue
			if u.p.distance_to(spot)>.12 and !g.order(u,spot):continue
			if u.p.distance_to(spot)<=.12:u.goal=spot
			u.order=false
			u.next_job=2.
			V.crew.append({"u":u,"n":n,"spot":spot,"state":"walk","lean":.0,"was":.0})
			# The second one takes the other side.
			free=free.filter(func(k):return k%2!=n%2)
			break

func work(c,V,m,dt):
	var u=m.u
	if u.hp<=0 or !g.village.accepts_work(u) or u.task!="" or u.order or u.transport or u.stun>.0 or u.goal!=m.spot:
		dismiss(V,m)
		return
	u.next_job=2.
	m.was=m.lean
	if m.state=="walk":
		if u.index<u.route.size():return
		if u.p.distance_squared_to(m.spot)>.2:
			dismiss(V,m)
			return
		if is_instance_valid(u.get("grip")):u.grip.mesh=g.craft.meshes.mallet
		m.state="work"
		u.swing=.1
	u.cast=maxf(u.cast,.1)
	var aim=V.pose*(V.pegs[m.n]+Vector3.UP*PEG_HIGH)
	var d=w.frame(u.p).transposed()*(aim-w.spot(u.p))
	var hammering=c.raise.t<.40
	var heading=atan2(d.x,d.z)-(atan2(EDGE.x,EDGE.z) if hammering else .0)
	u.yaw=rotate_toward(u.yaw,heading,dt*8.)
	u.swing-=dt
	if hammering and u.swing<=.0:
		u.swing=.92+.061*(u.id%5)
		u.cast=.7
		u.anim.play("hew",.116,g.village.HEW_RATE)
		u.contact=g.village.HEW_STROKE
	elif u.contact<=.0 and u.cast<=.11 and u.anim.current_animation!="idle":u.anim.play("idle",.2,.74)
	if u.contact>.0:
		u.contact-=dt
		if u.contact<=.0:
			g.mixbus.work_hit(u.p,u.id,"hammer")
			var p=w.coords(aim)
			if g.visible_at(p):g.contact(p,"timber",(u.p-p).normalized(),.3,PEG_HIGH)
	# Leaning back into the rope, a pull at a time.
	var pull=.0 if hammering or c.raise.t>.94 else -.20-.09*maxf(.0,sin(g.elapsed*3.1+m.n))*soft(c.raise.t,.55,.7)
	m.lean=move_toward(m.lean,pull,dt*.9)

func pose_hand(_V,m):
	if m.state=="walk" or m.u.hp<=0:return
	var u=m.u
	var basis=w.frame(u.p).rotated(w.up(u.p),u.yaw)
	basis=basis.rotated(basis.x.normalized(),lerpf(m.was,m.lean,clampf(g.step_bank/.025,.0,1.)))
	u.node.transform=Transform3D(basis,w.spot(u.p,.012))

func dismiss(V,m):
	V.crew.erase(m)
	var u=m.u
	if u.hp<=0:return
	u.contact=.0
	u.cast=minf(u.cast,.05)
	g.village.fit_tool(u)
	if u.task=="":u.next_job=.4
