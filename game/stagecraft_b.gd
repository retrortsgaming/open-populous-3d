extends RefCounted
# More stage business for the scenes of missions 6 to 10: a bank of cloud
# below a summit, a valley of windows, painted sails, a drum, a mountain that
# opens. Built on stagecraft.gd; everything leaves with the scene.
const S=preload("res://stagecraft.gd")
const M=preload("res://stage_models.gd")
const TAM={"cloth":Color(.035,.21,.19)}
const HANNE={"cloth":Color(.20,.085,.15),"size":.276,"stoop":.12,"pace":.8}
const PIM={"cloth":Color(.62,.58,.47),"size":.178}
const JORY={"cloth":Color(.19,.20,.05),"size":.226}
const GREEN=Color(.05,.24,.06)
const GOLD=Color(.42,.29,.03)

static func poses(c):
	c.poses.merge({
	"fold":{"la":Vector3(.28,-.9,.3),"lf":Vector3(-1.,.12,.42),"ra":Vector3(.28,-.86,.34),"rf":Vector3(-1.,.2,.5),"spine":-.02},
	"hips":{"la":Vector3(.8,-.7,-.12),"lf":Vector3(-.85,-.5,.3),"ra":Vector3(.8,-.7,-.12),"rf":Vector3(-.85,-.5,.3),"spine":-.05},
	"cheek":{"ra":Vector3(.06,.12,1.),"rf":Vector3(-.08,.42,1.),"head":.06},
	"palm":{"ra":Vector3(.16,-.3,.95),"rf":Vector3(-.08,.16,1.),"head":-.12},
	"belt":{"la":Vector3(.24,-1.,.06),"lf":Vector3(-.36,-.42,.9),"ra":Vector3(.24,-1.,.06),"rf":Vector3(-.36,-.42,.9),"head":.04},
	"sleeve":{"ra":Vector3(.5,-.55,.7),"rf":Vector3(.6,-.1,.8),"head":.08},
	"laugh":{"la":Vector3(.18,-.62,.7),"lf":Vector3(-.75,.1,.6),"ra":Vector3(.18,-.62,.7),"rf":Vector3(-.75,.1,.6),"spine":.42,"head":.4},
	"laugh_up":{"la":Vector3(.3,-.8,.3),"lf":Vector3(-.7,-.2,.7),"ra":Vector3(.3,-.8,.3),"rf":Vector3(-.7,-.2,.7),"spine":-.14,"head":-.4},
	"drum_up":{"ra":Vector3(.3,.25,.9),"rf":Vector3(-.1,.7,.7),"la":Vector3(.25,-.6,.7),"lf":Vector3(-.3,-.25,1.),"spine":.08},
	"drum_down":{"ra":Vector3(.25,-.55,.8),"rf":Vector3(-.2,-.5,.95),"la":Vector3(.25,-.6,.7),"lf":Vector3(-.3,-.25,1.),"spine":.24,"head":.2},
	"spear":{"ra":Vector3(.3,-.35,.85),"rf":Vector3(.0,.0,1.),"la":Vector3(.2,-.5,.8),"lf":Vector3(-.4,.0,1.),"spine":.14}},true)

# S.clear that lasts: people who walk in later and trees the weather puts back
# stay out of the picture too.
static func hold(c,p:Vector2,r:float,fences:bool=true):
	S.clear(c,p,r,fences)
	var last=[c.t]
	S.drive(c,c.stage,func():
		for o in c.g.climate.woods:
			if !is_instance_valid(o.node) or !o.node.visible or o.p.distance_to(p)>r:continue
			if o.kind=="stockade" and !fences:continue
			o.node.visible=false
		# The settlers of the wild camps belong to the weather's side of the game.
		if c.g.omens and c.g.omens.view:
			for a in c.g.omens.view.guests.values():
				if !is_instance_valid(a.node) or a.last.distance_to(p)>r or !a.node.get_child_count():continue
				var body=a.node.get_child(0)
				if body is Node3D and body.visible:
					c.hidden_units.append([body,true])
					body.visible=false
		if c.t>last[0]+.25:
			last[0]=c.t
			c.clear(p,r,false))

# Two people on a height and a lived-in valley under them: the place and the
# direction from which a lens behind them sees the most land.
static func balcony(c,near:Vector2,reach:float=8.)->Dictionary:
	var best=-INF
	var out={"p":near,"dir":Vector2(0,1)}
	for i in 40:
		var p=near+Vector2.from_angle(i*2.4)*reach*sqrt(i/40.)
		var h=c.w.altitude(p)
		if h<.7 or !c.w.passable(p):continue
		var free=.0
		for q in c.w.occupied:free-=3.*(1.-smoothstep(.3,2.,q[0].distance_to(p)-q[1]))
		for k in 14:
			var dir=Vector2.from_angle(k*TAU/14.)
			var score=free+h*.8-1.4*absf(c.w.altitude(p+Vector2(-dir.y,dir.x)*.5)-h)-.5*absf(c.w.altitude(p-dir*2.)-h)
			for d in [4.,6.,9.,12.5,16.]:
				for x in [-.34,.0,.34]:
					var q=p+dir.rotated(x)*d
					var low=h-c.w.altitude(q)
					if low<.6:score-=1.2
					elif low<h-.08 and S.sees(c,p-dir*4.6,2.9,q,.5):score+=1.6
			for q in c.w.occupied:
				for d in [2.,4.6]:score-=4.*(1.-smoothstep(.5,1.6,q[0].distance_to(p-dir*d)-q[1]))
			if score>best:
				best=score
				out={"p":p,"dir":dir}
	print("SCENE balcony ",out," score ",snappedf(best,.1))
	return out

# The flattest few steps along a beach.
static func level(c,p:Vector2,sea:Vector2,side:Vector2,reach:float=4.)->Vector2:
	var best=INF
	var out=p
	for i in 17:
		for j in 4:
			var q=p+side*(i-8)*reach/8.-sea*j*.35
			var h=c.w.altitude(q)
			if h<.06 or !c.w.passable(q):continue
			var cost=absf(i-8)*.012+j*.05
			for d in [-3.6,-1.7,-.6,.5]:cost+=absf(c.w.altitude(q+sea*d)-h)*(1. if d>-2. else .35)
			if cost<best:
				best=cost
				out=q
	return out

# A high place with a long view and nothing built in front of the lens.
static func outlook(c,p:Vector2,back:float=8.)->Vector2:
	var best=-INF
	var out=Vector2(0,-1)
	var h=c.w.altitude(p)
	for k in 40:
		var dir=Vector2.from_angle(k*TAU/40.)
		var score=.0
		for spread in [-.4,.0,.4]:
			for d in [1.5,3.,5.,8.,12.,17.]:
				var e=c.w.altitude(p+dir.rotated(spread)*d)
				score+=clampf(h-e,-1.6,1.2)-(1.2 if e>h+.2 else .0)
		for d in [2.,4.,back]:score-=.8*absf(c.w.altitude(p-dir*d)-h)
		for q in c.w.occupied:
			var v:Vector2=q[0]-p
			var free=v.length()-q[1]
			if free<11. and v.length()>.2:score-=7.*(1.-smoothstep(.35,.85,absf(v.angle_to(dir))))
			for d in [2.5,4.5,6.5,back]:score-=5.*(1.-smoothstep(.6,2.,q[0].distance_to(p-dir*d)-q[1]))
		if score>best:
			best=score
			out=dir
	return out

# The openest side of a house. {"yaw","cost"}; `not_yaw` keeps the second door
# away from the first.
static func yard(c,home:Vector2,r:float,not_yaw=null)->Dictionary:
	var out={"yaw":.0,"cost":INF}
	var h=c.w.altitude(home)
	for k in 48:
		var yaw=k*TAU/48.
		if not_yaw!=null and absf(angle_difference(yaw,not_yaw))<1.35:continue
		var dir=-S.into(yaw)
		var right=S.right_of(yaw)
		var cost=.0
		for d in [.6,1.5,2.5,3.5,4.5,6.,7.5]:
			for x in [-1.8,.0,1.8]:
				var q=home+dir*(r+d)+right*x
				var e=c.w.altitude(q)
				cost+=absf(e-h)*.7+(.8 if e<.1 else .0)
				for b in c.w.occupied:
					if b[0].distance_to(home)>.3:cost+=3.*(1.-smoothstep(.0,1.7,b[0].distance_to(q)-b[1]))
		if cost<out.cost:out={"yaw":yaw,"cost":cost}
	return out

# A mooring nobody has tied up to: a post, a coil and an end of rope. In the sea
# it is dark where the water has been, stands in a ring of foam and throws its
# likeness toward the lens.
static func post(c,p:Vector2,yaw:float,tall:float=.5):
	var o=S.node(c,S.at(c,p,yaw))
	# All of it leans, not only the wood inside its own rope.
	o.transform.basis=o.transform.basis*Basis.from_euler(Vector3(c.rng.randf_range(-.07,.07),.0,c.rng.randf_range(-.07,.07)))
	var rope=S.paint(Color(.5,.38,.22),.9)
	var wet=c.w.altitude(p)<.1
	# [from, to, colour]: dry wood, damp, and dark where the sea has just been.
	for row in ([[.13,tall,Color(.2,.13,.075)],[.075,.13,Color(.125,.08,.05)],[-.6,.075,Color(.06,.04,.03)]] if wet else [[-.2,tall,Color(.2,.13,.075)]]):
		var r=func(y):return lerpf(.045,.036,clampf((y+.2)/(tall+.2),.0,1.))
		S.part(o,S.rod(r.call(row[0]),r.call(row[1]),row[1]-row[0],9),S.paint(row[2],.95 if row[0]>.1 or !wet else .4),Vector3(.0,(row[0]+row[1])*.5,.0))
	for k in 3:
		var ring=TorusMesh.new()
		ring.inner_radius=.038
		ring.outer_radius=.062
		ring.rings=16
		ring.ring_segments=6
		S.part(o,ring,rope,Vector3(.0,tall*.66+.02*k,.0),Vector3(.06*k-.05,.0,.05))
	S.part(o,S.rod(.009,.009,tall*.62,6),rope,Vector3(.055,tall*.36,.02),Vector3(.0,.0,.07))
	if !wet:return
	var sea:Transform3D=S.at(c,p,yaw)
	S.foam(c,sea,func(_a):return .085,.2)
	var glass=QuadMesh.new()
	glass.size=Vector2(.12,1.)
	glass.orientation=PlaneMesh.FACE_Y
	var likeness=MeshInstance3D.new()
	likeness.mesh=glass
	likeness.material_override=S.shade_mat(.7)
	likeness.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.stage.add_child(likeness)
	S.drive(c,likeness,func():
		# Toward whoever looks, and only as far as there is water.
		var up:Vector3=sea.basis.y.normalized()
		var way:Vector3=(c.g.cam.position-sea.origin).slide(up).normalized()
		var long=.6
		while long>.1 and c.w.altitude(c.w.coords(sea.origin+way*long))>-.03:long-=.05
		var b=Basis(up.cross(way),up,way)
		likeness.transform=Transform3D(b.scaled_local(Vector3(1.,1.,long*1.3)),c.g.water.hull(c.w.coords(sea.origin),b,.6,c.g.elapsed+c.t).origin+way*long*.42+up*.03))

static func air0(c,id:String,gain:float=.2):
	if c.clip_of(id):c.sound(id,null,gain)

static func cue(c,id:String,p=null,gain:float=.7):
	if c.clip_of(id):c.sound(id,p,gain)

# Walk into the sea: the feet find the bottom, not the surface.
static func wade(c,a,p:Vector2,run:bool=false):
	keep_depth(c,a)
	await c.walk(a,p,run)

static func keep_depth(c,a):
	c.w.mirrors.below.wader(c.w,a.node)
	S.drive(c,a.node,func():
		if a.boat==null:a.lift=clampf(c.w.altitude(a.p),-.3,.0) if c.w.altitude(a.p)<.0 else .0)

static func shake(c,list:Array,secs:float,amount:float=.011):
	var t0=c.t
	var base=list.map(func(a):return a.lift)
	while c.running() and c.t<t0+secs:
		var k=smoothstep(.0,.6,c.t-t0)*(1.-smoothstep(secs-.7,secs,c.t-t0))
		for i in list.size():list[i].lift=base[i]+amount*k*absf(sin((c.t-t0)*(8.6+i*.7)+i))
		await c.beat
	for i in list.size():list[i].lift=base[i]

# Walk one way while facing another: somebody talking over his shoulder.
static func backwards(c,a,p:Vector2,speed:float=.42):
	a.token+=1
	var mine=a.token
	a.moving=true
	a.go("stroll")
	while c.running() and a.token==mine and a.p.distance_to(p)>.012:
		var d:Vector2=a.p-p
		a.goal_yaw=atan2(d.x,d.y)
		a.anim.speed_scale=-a.tempo(speed,false)
		a.p=a.p.move_toward(p,speed*c.lapse)
		await c.beat
	if a.token==mine:
		if c.fast:a.p=p
		a.moving=false
		a.anim.speed_scale=1.
		a.go("idle")

# Highest place near p where somebody can stand.
static func hilltop(c,near:Vector2,reach:float=9.)->Vector2:
	var best=-INF
	var out=near
	for ring in int(reach/.6):
		for k in 20:
			var p=near+Vector2.from_angle(k*TAU/20.+ring*.3)*ring*.6
			if !c.w.passable(p):continue
			var h=c.w.altitude(p)
			var rough=.0
			for j in 8:rough+=absf(c.w.altitude(p+Vector2.from_angle(j*TAU/8.)*.7)-h)
			var score=h-rough*.55-ring*.03
			for q in c.w.occupied:score-=3.*(1.-smoothstep(.0,1.5,q[0].distance_to(p)-q[1]))
			if score>best:
				best=score
				out=p
	return out

# Mist that lies in the low ground. Heights are above the sea.
# phase: how far it has drifted when the scene spreads it.
static func mist(c,p:Vector2,high:float,tint:Color=Color(.80,.86,.93),thick:float=.34,more:Dictionary={},phase:float=.0)->ShaderMaterial:
	var m=S.Cloud.mist(c.stage,Transform3D(c.w.frame(p),c.w.up(p)*(c.w.R+high)),c.g.settings.video.quality,{"tint":tint,"thick":thick,"globe":c.w.R+high}.merged(more))
	var t0=c.t
	S.drive(c,S.node(c,Transform3D.IDENTITY),func():S.Cloud.put(m,"clock",phase+c.t-t0))
	return m

# Puts a gate out of the picture when the lens has to stand where it stands.
static func lift_gate(c,p:Vector2,r:float)->Array:
	var out=[]
	for gate in c.g.gates:
		if gate.p.distance_to(p)>r:continue
		for o in [gate.node,gate.orb]:
			if is_instance_valid(o) and o.visible:
				c.hidden_units.append([o,true])
				o.visible=false
				out.append(o)
	return out

# The board's own braziers and watchtowers stay out of the picture: inside `r`,
# or everything beyond it. The climate lights them again when the scene is over.
static func snuff(c,p:Vector2,r:float,beyond:bool=false):
	var rows=[]
	for a in c.g.climate.lamps:
		if (a.p.distance_to(p)>r)!=beyond:continue
		rows.append([a.node,a.node.position])
		if a.has("tower"):rows.append([a.tower,a.tower.position])
	print("SCENE snuffed ",rows.size())
	for q in rows:c.hidden_units.append([q[0],true])
	var o=Dark.new()
	o.rows=rows
	c.stage.add_child(o)

# The climate lights its lamps after the scene has had its say, so this one
# speaks last, just before the picture is drawn. They also wait inside the
# planet, where no flame can be seen whatever the weather decides.
class Dark extends Node3D:
	var rows=[]
	func _ready():
		RenderingServer.frame_pre_draw.connect(step)
		step()
	func _exit_tree():
		RenderingServer.frame_pre_draw.disconnect(step)
		for q in rows:
			if is_instance_valid(q[0]):q[0].position=q[1]
	func step():
		for q in rows:
			if !is_instance_valid(q[0]):continue
			q[0].position=Vector3.ZERO
			if q[0].visible:q[0].visible=false

# Far windows. rows: [[Vector2 p,float height,float second,float size]..]
static func lights(c,rows:Array)->ShaderMaterial:
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	var quad=QuadMesh.new()
	quad.size=Vector2.ONE
	mm.mesh=quad
	mm.instance_count=rows.size()
	for i in rows.size():
		var r=rows[i]
		mm.set_instance_transform(i,Transform3D(c.w.frame(r[0]),c.w.up(r[0])*(c.w.R+maxf(.0,c.w.altitude(r[0]))+r[1])))
		mm.set_instance_custom_data(i,Color(r[2],r[3],c.rng.randf(),.0))
	var o=MultiMeshInstance3D.new()
	o.multimesh=mm
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	o.custom_aabb=AABB(-Vector3.ONE*(c.w.R+30.),Vector3.ONE*(c.w.R+30.)*2.)
	var m=S.shade("res://stage_lights.gdshader")
	o.material_override=m
	o.set_meta("rows",rows)
	c.stage.add_child(o)
	var t0=c.t
	S.drive(c,o,func():m.set_shader_parameter("age",c.t-t0))
	return m

# A red seam from the crater down the side that faces `to`.
static func seam(c,top:Vector2,to:Vector2,long:float=9.,wide:float=1.7)->ShaderMaterial:
	var dir=(to-top).normalized()
	var m=S.shade("res://stage_seam.gdshader",{"grown":.0})
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows=60
	for j in rows+1:
		var k=float(j)/rows
		var bend=sin(k*7.+1.)*.5+sin(k*17.)*.22
		var q=top+dir*long*k+Vector2(-dir.y,dir.x)*bend
		for i in 9:
			var x=i/8.
			var at0=q+Vector2(-dir.y,dir.x)*(x-.5)*wide*(.7+.9*k)
			st.set_uv(Vector2(x,k))
			st.add_vertex(c.w.spot(at0,.07))
	for j in rows:
		for i in 8:
			var n=j*9+i
			for v in [n,n+1,n+10,n,n+10,n+9]:st.add_index(v)
	var o=MeshInstance3D.new()
	o.mesh=st.commit()
	o.material_override=m
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.stage.add_child(o)
	return m

# Three lanterns painted on a sail. They are in the cloth itself, so they hang
# and swell with it, and the light behind the canvas brings them out.
const Looks=preload("res://looks.gd")
const Sailcloth=preload("res://sailcloth.gd")
static var lantern_cloth
static func weave(from:ShaderMaterial):
	if lantern_cloth!=null:return
	lantern_cloth=Shader.new()
	# glim: how much light there is behind the paint. Rolled cloth shows no picture.
	var code=from.shader.code.replace("uniform float rich=1.;","uniform float rich=1.;\nuniform float lit=0.;\nuniform float glim=1.;\nuniform float drop=.62;").replace("+.91*crest,","+.91*crest*(1.-lit),").replace("	EMISSION+=sun_wrap(",LANTERNS+"	EMISSION+=sun_wrap(")
	if !Looks.on("furled_sails"):code=code.replace("	vec2 qc=p+","	if(sail>.35&&p.y+.03*sin(p.x*19.)<drop)discard;\n	vec2 qc=p+")
	lantern_cloth.code=code

static func painted(c,b)->Dictionary:
	var from:ShaderMaterial=b.sheet.material_override
	weave(from)
	var m:ShaderMaterial=from.duplicate()
	m.shader=lantern_cloth
	b.sheet.material_override=m
	# The weather keeps talking to the shared cloth. Pass it on.
	S.drive(c,b.node,func():
		for key in ["climate","time"]:m.set_shader_parameter(key,from.get_shader_parameter(key)))
	return {"mat":m,"boat":b}

const LANTERNS="""	{
		float shown=lit*(1.-packed);
		float paper=0.;float flame=0.;float halo=0.;float rib=0.;
		for(int i=0;i<3;i++){
			// Far enough from the mast that it hides none of them from the bow.
			vec2 centre=i==0?vec2(-.25,.185):(i==1?vec2(-.02,.07):vec2(.21,-.045));
			vec2 q=(p-centre)/vec2(.074,.098);
			q.x*=1.+.16*q.y;
			float r=pow(pow(abs(q.x),2.6)+pow(abs(q.y),2.6),.385);
			paper=max(paper,1.-smoothstep(.93-aa*9.,.93+aa*9.,r));
			// A dark frame and a bar at top and bottom make it a lantern, not a hole.
			rib=max(rib,smoothstep(.74,.82,r)*(1.-smoothstep(1.02,1.10,r)));
			rib=max(rib,(1.-smoothstep(.05,.11,abs(abs(q.y)-1.12)))*(1.-smoothstep(.42,.5,abs(q.x))));
			flame+=exp(-dot(q-vec2(0.,-.25),q-vec2(0.,-.25))*3.4);
			halo+=exp(-r*r*.42);
		}
		vec3 warm=vec3(1.,.36,.06)*(.45+.75*flame)+vec3(.55,.34,.10)*flame*flame;
		ALBEDO=mix(ALBEDO,vec3(.62,.26,.05),paper*sail*shown);
		ALBEDO=mix(ALBEDO,vec3(.05,.02,.008),rib*sail*shown);
		EMISSION*=1.-.9*max(rib,paper)*sail*shown;
		EMISSION+=sail*shown*glim*(warm*paper*(1.-rib)*.72+vec3(.55,.2,.05)*halo*.34*(1.-paper)*(1.-rib)+c*vec3(1.,.62,.36)*.26*(1.-max(paper,rib)));
	}
"""

# Let the sail fall open, lit from behind.
static func unfurl(c,b,art:Dictionary,secs:float=1.2):
	var t0=c.t
	var light=c.glow(b,.0,Color("ffb35c"),.75,3.2,.2)
	cue(c,"sail_drop%d"%(1+c.rng.randi()%3),b,.6)
	while c.running() and c.t<t0+secs:
		var k=(c.t-t0)/secs
		open_sail(b,art,k)
		if light:light.energy=.8*k
		await c.beat
	open_sail(b,art,1.)
	if light:light.energy=.8

# k runs evenly from 0 to 1: the ties go, the cloth drops, the wind takes it (canvas.gdshader).
static func open_sail(b,art,k:float):
	if Sailcloth.ready(b.sheet):
		Sailcloth.furl(b.sheet,1.-k)
		b.sheet.set_instance_shader_parameter("reef",.0)
		art.mat.set_shader_parameter("lit",1.)
		art.mat.set_shader_parameter("glim",lerpf(.10,1.,smoothstep(.82,1.,k)))
		return
	k=1.-pow(1.-k,2.)
	b.sheet.set_instance_shader_parameter("reef",1.-k)
	art.mat.set_shader_parameter("drop",lerpf(.62,-.62,smoothstep(.0,.62,k)))
	art.mat.set_shader_parameter("lit",smoothstep(.5,1.,k))

# Somebody on the middle seat with both hands on the line that holds the roll up.
static func at_the_line(c,b,who)->Dictionary:
	if !Sailcloth.ready(b.sheet):return {}
	var grow:float=b.span/1.94
	var tie:Vector2=Sailcloth.HEAD.lerp(Sailcloth.CLEW,Sailcloth.TIES[2])
	var top:Vector3=b.hull.transform*b.sheet.transform*Vector3(tie.x,tie.y-.07,.0)
	# The hands only know how far the line is pulled: were they to know the whole row,
	# it would hold them and they it, and neither ever goes away.
	var haul={"pull":.0,"slip":.0}
	var hold=Vector3(who.seat.x-.05*grow,.45*grow,.085*grow)
	var down=(hold-top).normalized()
	var line=S.part(b.node,S.rod(.0065*grow,.0065*grow,1.,5),S.paint(Color(.46,.33,.19),.9),Vector3.ZERO)
	var node=b.node
	var place=func(up:float):return node.transform*(hold+down*(haul.pull*.11*grow-up*grow))
	who.reach(func():return place.call(.0),func():return place.call(.055),.01)
	var row={"haul":haul,"who":who,"line":line,"top":top,"hold":hold,"down":down,"grow":grow}
	lay_line(row)
	return row

static func lay_line(row:Dictionary):
	var foot:Vector3=row.hold+row.down*(.09+row.haul.pull*.11)*row.grow
	foot=foot.lerp(row.top,row.haul.slip)
	var way:Vector3=foot-row.top
	row.line.visible=way.length()>.02
	if !row.line.visible:return
	var y=-way.normalized()
	var x=y.cross(Vector3.BACK).normalized()
	row.line.transform=Transform3D(Basis(x,y*way.length(),x.cross(y)),(foot+row.top)*.5)

# A pull, and it runs out of the hands and up.
static func slip_line(c,row:Dictionary):
	if row.is_empty():return
	var t0=c.t
	while c.running() and c.t<t0+.75 and is_instance_valid(row.line):
		row.haul.pull=smoothstep(.0,.22,c.t-t0)
		row.haul.slip=smoothstep(.20,.75,c.t-t0)
		if c.t>t0+.3 and !row.has("free"):
			row.free=true
			row.who.let_go(.5)
		lay_line(row)
		await c.beat
	row.who.let_go(.3)
	if is_instance_valid(row.line):row.line.visible=false

# The drum that never stops.
const TOM=.80
static func drum(c,p:Vector2,yaw:float)->Dictionary:
	# Dug in on its lower side, so that no light shows under the rim.
	var o=S.node(c,S.at(c,p,yaw,-minf(S.dip(c,p,.22),.055)))
	# As high as the hips of a grown woman: she has to reach over its rim.
	o.scale*=TOM
	o.set_meta("probe","DRUM")
	var art=M.find(c,"drum")
	if !art.is_empty():
		# Its hide is where her hands come down, whatever its rim does.
		var grow=art.row.hide/art.top
		var halves=M.split_top(art)
		var own=Node3D.new()
		o.add_child(own)
		for i in 2:
			if halves[i]==null:continue
			var m=M.put(own if i else o,art,grow)
			m.mesh=halves[i]
		return {"node":o,"skin":own,"rest":.0}
	var hide=S.paint(Color(.66,.52,.36),.8)
	var wood=S.paint(Color(.26,.09,.045),.85)
	S.part(o,S.rod(.17,.2,.34,28),wood,Vector3(0,.19,0))
	var skin=S.part(o,S.rod(.206,.206,.02,22),hide,Vector3(0,.37,0))
	for k in 11:
		var a=k*TAU/11.
		S.part(o,S.rod(.006,.006,.35,5),hide,Vector3(cos(a)*.192,.2,sin(a)*.192),Vector3(sin(a)*.09,.0,-cos(a)*.09+(.12 if k%2 else -.12)))
	for y in [.07,.31]:S.part(o,S.rod(.196 if y>.2 else .183,.2 if y>.2 else .186,.025,22),S.paint(Color(.4,.3,.18),.8),Vector3(0,y,0))
	return {"node":o,"skin":skin}

# Her left hand lies on the hide. The right one is d.up above it, 0 = on it.
static func hands_on(c,a,d:Dictionary,secs:float=.3):
	d.up=.0
	var spot0=func(x:float,z:float,up:float):return d.node.transform*Vector3(x,.392+up/TOM+d.skin.position.y-d.get("rest",.0),z)
	a.reach(func():return spot0.call(.075,-.125,.0),func():return spot0.call(-.055,-.115+.2*d.up,d.up),secs)

static func swing(c,d:Dictionary,to:float,secs:float):
	var from=d.get("up",.0)
	var t0=c.t
	while c.running() and c.t<t0+secs:
		d.up=lerpf(from,to,smoothstep(.0,1.,(c.t-t0)/secs))
		await c.beat
	d.up=to

# One slow stroke. loud false: the hand goes up and does not come down.
static func stroke(c,a,d:Dictionary,loud:bool=true,gain:float=.7):
	a.set_pose("drum_up",.42)
	swing(c,d,.17,.42)
	await c.wait(.5)
	if !loud:return
	a.set_pose("drum_down",.14)
	swing(c,d,.0,.13)
	await c.wait(.13)
	cue(c,"drum_near1",d.node.position,gain)
	var t0=c.t
	var rest=d.get("rest",.37)
	while c.running() and c.t<t0+.35:
		# Only down: upwards the hide would leave its rim.
		d.skin.position.y=rest-.006*absf(sin((c.t-t0)*34.))*(1.-(c.t-t0)/.35)
		await c.beat
	d.skin.position.y=rest

# A post with a cross-arm and two lamps, as it stood on the shore that night.
static func gallows(c,p:Vector2,facing:Vector2,tall:float=1.15)->Dictionary:
	var o=S.node(c,S.at(c,p,c.dir_yaw(facing)))
	o.set_meta("probe","POST")
	var wood=S.paint(Color(.25,.16,.09),.95)
	# The foot goes on down far below the sand: on a steep shore the ground beside
	# the post lies lower than the ground under it. The lean turns about the sand.
	var deep=1.6
	var mid=(tall-deep)*.5
	var art=M.find(c,"lamp_post_two")
	if art.is_empty():
		S.part(o,S.rod(.046,.03,tall+deep,9),wood,Vector3(-mid*sin(.03),mid*cos(.03),0),Vector3(.0,.0,.03))
		S.part(o,S.rod(.018,.018,.8,8),wood,Vector3(0,tall-.06,0),Vector3(.0,.0,PI*.5))
	else:
		o.transform=S.at(c,p,c.dir_yaw(facing),-S.dip(c,p,.2))
		M.put(o,art,tall/art.row.box.y)
		S.part(o,S.rod(.036,.036,deep,9),wood,Vector3(0,-deep*.5,0))
	# Dug in: heaped wet sand with stones wedged round it. On a bank that faces
	# the lens the bare foot looked as if it ended in the air.
	S.patch(c,p,.0,Vector2(.42,.42),S.paint(Color(.42,.32,.24),1.),36,-.05,func(l):
		return .05*smoothstep(.0,.2,1.-l.length()/.17)+.05*pow(maxf(.0,1.-l.length()/.17),1.3))
	for k in 8 if art.is_empty() else 0:
		var a=k*TAU/8.+.21*sin(k*2.3)
		var q=p+Vector2.from_angle(a)*(.088+.014*sin(k*4.1))
		var stone=S.node(c,S.at(c,q,k*.9))
		S.part(stone,S.ball(.034+.007*sin(k*1.7)),S.paint(Color(.25,.235,.21)*(.75+.05*(k%4)),1.),Vector3(.0,.03,.0),Vector3(.2*sin(k*3.),.0,.2),Vector3(1.25,.8,1.))
	if !art.is_empty():
		# The two hooks: S.tie hangs a lamp on each.
		var ends=[0,1].map(func(i):return o.transform*(M.hook(art,i)*tall/art.row.box.y))
		return {"node":o,"l":ends[0],"r":ends[1],"grain":o.basis.x.normalized()}
	return {"node":o,"l":o.transform*Vector3(-.35,tall-.2,0),"r":o.transform*Vector3(.35,tall-.2,0),"grain":o.basis.x.normalized()}

static func bowl(c,a):
	var o=S.node(c,Transform3D(Basis.IDENTITY,a.hand_point()))
	S.part(o,S.ball(.05,.06),S.paint(Color(.34,.2,.1),.8),Vector3.ZERO)
	S.part(o,S.rod(.043,.043,.004,16),S.paint(Color(.62,.36,.12),.6),Vector3(0,.018,0))
	S.carry(c,o,a,Vector3(.0,.02,.06))
	return o

# The nearest steep wall with open water before it.
static func cliff(c,top:Vector2)->Dictionary:
	var best=-INF
	var out={"dir":Vector2(0,1),"d":5.}
	for k in 36:
		var dir=Vector2.from_angle(k*TAU/36.)
		var d=1.
		while d<14. and c.w.altitude(top+dir*d)>-.05:d+=.25
		var free=.0
		for x in 12:free+=1. if c.w.altitude(top+dir*(d+1.+x*.7))<-.1 else -.5
		var wall=.0
		for x in 6:wall=maxf(wall,c.w.altitude(top+dir*maxf(.0,d-.4-x*.4)))
		var score=free*.6+wall*2.-d*.8
		if score>best:
			best=score
			out={"dir":dir,"d":d}
	return out

# Long level road: {"p","dir"} with the ground ahead lower than the start.
static func rise(c,near:Vector2,reach:float=9.)->Dictionary:
	var best=-INF
	var out={"p":near,"dir":Vector2(0,1)}
	for ring in int(reach/.9):
		for k in 14:
			var p=near+Vector2.from_angle(k*TAU/14.+ring*.5)*ring*.9
			if !c.w.passable(p):continue
			var h=c.w.altitude(p)
			for j in 16:
				var dir=Vector2.from_angle(j*TAU/16.)
				var side=Vector2(-dir.y,dir.x)
				var score=-ring*.06
				for d in [-7.,-5.,-3.,-1.5]:
					for x in [-.7,.7]:score-=absf(c.w.altitude(p+dir*d+side*x)-h)*.8+(.0 if c.w.passable(p+dir*d+side*x) else .7)
				for d in [2.,3.5,5.,7.]:
					for x in [-1.6,.0,1.6]:
						var e=c.w.altitude(p+dir*d+side*x)
						score+=clampf(h-e,-.8,.7)*.8-(.0 if e>.08 and c.w.passable(p+dir*d+side*x) else .5)
				for q in c.w.occupied:
					for d in [-6.,-3.,.0,3.,5.]:score-=2.*(1.-smoothstep(.0,1.4,q[0].distance_to(p+dir*d)-q[1]))
				if score>best:
					best=score
					out={"p":p,"dir":dir}
	out.side=Vector2(-out.dir.y,out.dir.x)
	return out

# The way from a to b with the smallest steps in the ground: over a ledge the
# feet leave the picture and a walker seems to hang in the air.
static func easy(c,a:Vector2,b:Vector2,wide:float=1.8)->Array:
	var side=(b-a).normalized().orthogonal()
	var best=INF
	var out=[b]
	for i in 13:
		for j in [.3,.5]:
			var m=a.lerp(b,j)+side*wide*(i-6)/6.
			var worst=.0
			var was=a
			for k in 30:
				var q=a.lerp(m,(k+1)/15.) if k<15 else m.lerp(b,(k-14)/15.)
				worst=maxf(worst,absf(c.w.altitude(q)-c.w.altitude(was))/maxf(.03,q.distance_to(was)))
				was=q
			var score=worst+absf(i-6)*.02
			if score<best:
				best=score
				out=[m,b]
	return out

# Eyes leave one thing before they find the next: no head ever jumps round.
static func glance(c,a,target):
	c.look(a)
	await c.wait(.75)
	if c.running():c.look(a,target)

# Extras with an evening of their own: a look at a neighbour, a half turn, a
# short step on level ground. Its own dice, so nothing else in the scene moves.
static func linger(c,list:Array,secs:float,seed0:int=7):
	var r=RandomNumberGenerator.new()
	r.seed=seed0
	var end=c.t+secs
	while c.running() and c.t<end:
		await c.wait(r.randf_range(.35,.8))
		if !c.running() or c.t>=end:return
		var a=list[r.randi()%list.size()]
		var other=list[r.randi()%list.size()]
		var kind=r.randi()%3
		var turn=r.randf_range(-.6,.6)
		var step=Vector2.from_angle(r.randf()*TAU)*r.randf_range(.2,.34)
		if !is_instance_valid(a.node) or a.hidden or a.moving:continue
		if kind==0 or a.layers.has("sit"):
			c.look(a,other if a.gaze==null and other!=a else null)
		elif kind==1:c.face(a,Vector2.from_angle(PI*.5-a.yaw-turn))
		else:
			var q:Vector2=a.p+step
			if !c.w.passable(q) or absf(c.w.altitude(q)-c.w.altitude(a.p))>.07:continue
			if c.actors.any(func(o):return o!=a and o.p.distance_to(q)<.46):continue
			_shift(c,a,q,a.yaw)

static func _shift(c,a,q:Vector2,yaw:float):
	await c.walk(a,q,false,.3)
	if c.running() and !a.moving:c.face(a,Vector2(sin(yaw),cos(yaw)))

static func stroll(c,who,points:Array,pace:float):
	for p in points:
		if !c.running():return
		await c.walk(who,p,false,pace)

static func recall(c,key:String,plain):
	return S.memory(c,key,plain)

# Two lamps in one pair of hands. Move them by writing .who on the result.
class Pair:
	var c
	var who
	var a
	var b
	var low=.0
	var low_now=.0
	func step():
		if !is_instance_valid(who.node):return
		low_now=lerpf(low_now,low,1.-exp(-c.lapse*2.6))
		var n=who.node.basis.orthonormalized()
		var hand=who.hand_point()-n.y*low_now
		a.at=hand-n.x*.13+n.y*.02+n.z*.04
		b.at=hand+n.x*.13+n.y*.02+n.z*.04

static func recall_pair(c,who,sizes:Array)->Pair:
	var o=Pair.new()
	o.c=c
	o.who=who
	o.a=c.lamp(who.p,.0,sizes[0])
	o.b=c.lamp(who.p,.0,sizes[1])
	o.a.power=1.
	o.b.power=1.
	S.drive(c,c.stage,func():o.step())
	return o

# A fire two people can sit at. The game's watch fires are made to be seen from
# above; beside a face they need a third of that size and no ball of light.
static func embers(c,p:Vector2,size:float=.4,power:float=.55):
	var f=c.fire(p,power,1.023*size)
	if f==null:return null
	f.view.halo.visible=false
	return f

# Fire that eats what is left of a house: flames without a ring of stones, at
# places in the frame of `o`. rows: [Vector3, size, strength]. Only the first
# throws light, the others would not change the picture.
static func blaze(c,o:Node3D,rows:Array)->Array:
	var out=[]
	for i in rows.size():
		var q=rows[i]
		var at:Vector3=o.transform*q[0]
		var f=c.fire(c.w.coords(at),q[2],.0)
		if f==null:continue
		f.view.pit.visible=false
		f.view.halo.visible=false
		var xf:Transform3D=f.view.node.transform
		var holder=S.node(c,Transform3D(xf.basis.scaled_local(Vector3.ONE*q[1]),at)*xf.affine_inverse())
		f.view.node.reparent(holder,false)
		if i:f.view.light.visible=false
		f.view.plume.scale=Vector3.ONE*.001
		out.append(f)
	return out

# Grey flakes out of a warm sky. m "grown" 0..1 says how many of them.
static func ash(c,p:Vector2,n:int=420,reach:float=6.5,grown:float=1.)->ShaderMaterial:
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	var quad=QuadMesh.new()
	quad.size=Vector2.ONE
	mm.mesh=quad
	mm.instance_count=n
	for i in n:
		var q=p+Vector2.from_angle(c.rng.randf()*TAU)*reach*sqrt(c.rng.randf())
		mm.set_instance_transform(i,Transform3D(c.w.frame(q),c.w.spot(q,.0)))
		mm.set_instance_custom_data(i,Color(c.rng.randf(),c.rng.randf(),c.rng.randf(),c.rng.randf()))
	var o=MultiMeshInstance3D.new()
	o.multimesh=mm
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	o.custom_aabb=AABB(-Vector3.ONE*(c.w.R+30.),Vector3.ONE*(c.w.R+30.)*2.)
	var m=S.shade("res://stage_ash.gdshader",{"grown":grown})
	o.material_override=m
	c.stage.add_child(o)
	S.drive(c,o,func():m.set_shader_parameter("age",c.t+20.))
	return m

# Fog on all sides of a boat. Lamps far away are drawn after it.
static func veil(c,p:Vector2,r:float,to:Vector2,tint:Color,warm:Color)->MeshInstance3D:
	var wall=CylinderMesh.new()
	wall.top_radius=r
	wall.bottom_radius=r
	wall.height=12.
	wall.radial_segments=64
	wall.rings=8
	wall.cap_top=false
	wall.cap_bottom=false
	var o=MeshInstance3D.new()
	o.mesh=wall
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m=S.shade("res://stage_veil.gdshader",{"tint":tint,"warm":warm,"side":(to-p).normalized()})
	m.render_priority=-8
	o.material_override=m
	c.stage.add_child(o)
	o.transform=Transform3D(c.w.frame(p),c.w.up(p)*(c.w.R+3.5))
	return o

# A spear in two hands. When the hands open it falls and stays down.
static func spear(c,a,long:float=1.05):
	var o=S.node(c,Transform3D(Basis.IDENTITY,a.hand_point()))
	S.part(o,S.rod(.011,.009,long,7),S.paint(Color(.24,.15,.08),.9),Vector3(.0,.0,.44),Vector3(PI*.5,.0,.0))
	S.part(o,S.rod(.022,.001,.13,6),S.paint(Color(.48,.5,.53),.45),Vector3(.0,.0,.44+long*.5+.06),Vector3(PI*.5,.0,.0),Vector3(1.,1.,.45))
	# Held near its end: the shaft begins before his chest and never goes through it.
	# Meta "up": he stands it upright, so that nobody in front of him is on its point.
	o.set_meta("held",true)
	a.burden=o
	var up=[.0]
	var turn=c.rng.randf_range(-.5,.5)
	var state={"fell":-1.,"from":Transform3D.IDENTITY}
	S.drive(c,o,func():
		if o.get_meta("held"):
			up[0]=move_toward(up[0],o.get_meta("up",.0),c.lapse*2.6)
			if is_instance_valid(a.node):
				var k0=smoothstep(.0,1.,up[0])
				var b0:Basis=a.node.basis.orthonormalized()*Basis(Vector3.RIGHT,-PI*.5*k0)
				o.transform=Transform3D(b0,a.hand_point()-b0.z*.36*k0)
			return
		if state.fell<.0:
			state.fell=c.t
			state.from=o.transform
			var q=c.w.coords(o.position)
			var way=atan2((o.basis.z).dot(c.w.frame(q).x),(o.basis.z).dot(c.w.frame(q).z))+turn
			# Where a scene has looked for a free place: nobody's boots on it.
			if o.has_meta("lay"):
				q=o.get_meta("lay")[0]
				way=c.dir_yaw(o.get_meta("lay")[1])
			state.to=Transform3D(c.w.frame(q).rotated(c.w.up(q),way),c.w.spot(q,.016))
		var k=clampf((c.t-state.fell)/.3,.0,1.)
		var xf:Transform3D=state.from.interpolate_with(state.to,k)
		xf.origin=state.from.origin.lerp(state.to.origin,k*k)
		o.transform=xf)
	return o

# The cloth is stowed: rolled up and tied, out of the way. For close scenes in a boat.
static var bare_cloth
static func shear(from:ShaderMaterial):
	if bare_cloth!=null:return
	bare_cloth=Shader.new()
	bare_cloth.code=from.shader.code.replace("	vec2 qc=p+","	if(sail>.35)discard;\n	vec2 qc=p+")

# Both cloths are written while the game runs, so nothing can compile them
# before they are first drawn: that was the 2 to 3 second frame at the start of
# end_m08, mid_m07_hanne and mid_m10_boat. A chapter that needs them calls this
# in its opening. Hidden boats wear them, the pipelines are built beside the
# battle, and the later scene does not stand still for them.
static func warm(c):
	if DisplayServer.get_name()=="headless":return
	for i in 2:
		var o=c.g.climate.draw_asset("skiff",c.g.BASE,.01)
		o.visible=false
		var m=o.get_child(0)
		var from:ShaderMaterial=m.material_override
		if i:weave(from)
		else:shear(from)
		var coat:ShaderMaterial=from.duplicate()
		coat.shader=lantern_cloth if i else bare_cloth
		m.material_override=coat

static func strike(c,b):
	if Sailcloth.ready(b.sheet):
		Sailcloth.show(b.sheet,.0)
		return
	var from:ShaderMaterial=b.sheet.material_override
	shear(from)
	var m:ShaderMaterial=from.duplicate()
	m.shader=bare_cloth
	b.sheet.material_override=m
	S.drive(c,b.node,func():
		for key in ["climate","time"]:m.set_shader_parameter(key,from.get_shader_parameter(key)))

# Whoever stands up in a boat stands on the seat, not in it.
static func stand_up(c,a,secs:float=1.1):
	var t0=c.t
	var low=a.seat.y
	var top=.195*a.boat.span/1.94 if a.boat!=null else low
	S.drive(c,a.node,func():if a.boat!=null and c.t<t0+secs+.3:a.seat.y=lerpf(low,top,clampf((c.t-t0)/secs,.0,1.)))

# Shoes that are really on somebody's feet.
static func wear(c,shoes:Node3D,a):
	var feet=[]
	for side in ["Left","Right"]:feet.append([a.rig.find_bone("mixamorig_%sFoot"%side),a.rig.find_bone("mixamorig_%sToeBase"%side)])
	S.drive(c,shoes,func():
		if !is_instance_valid(a.node):return
		shoes.transform=Transform3D(Basis.IDENTITY,a.node.position)
		var b=a.node.basis.orthonormalized()
		for k in 2:
			var heel=a.rig.global_transform*a.rig.get_bone_global_pose(feet[k][0]).origin
			var toe=a.rig.global_transform*a.rig.get_bone_global_pose(feet[k][1]).origin if feet[k][1]>=0 else heel+b.z*.03
			var z=(toe-heel).slide(b.y).normalized() if (toe-heel).slide(b.y).length()>.004 else b.z
			var up=c.w.up(c.w.coords(heel))
			var one:Node3D=shoes.get_child((k+shoes.get_meta("swap",0))%2)
			var own=Basis(up.cross(z).normalized(),up,z).orthonormalized()
			# The leather closes round the ankle and over whatever the foot had on. Pim's
			# foot is .055 long and .035 wide: a shoe of .068 is one that fits.
			one.global_transform=Transform3D(own.scaled_local(Vector3(.60,.52,.485)*a.size/.194),heel.lerp(toe,.08)-up*.021*a.size/.194))

# Leave out whoever would have to stand on a slope.
static func level_only(c,folk:Array,most:float=.2)->Array:
	var out=[]
	for a in folk:
		var h=c.w.altitude(a.p)
		var tilt=.0
		for k in 6:tilt=maxf(tilt,absf(c.w.altitude(a.p+Vector2.from_angle(k*PI/3.)*.35)-h))
		if tilt>most or h<.08:c.dismiss(a)
		else:out.append(a)
	return out

# The lens sits in the same swell as the people it looks at: it takes most of
# the rise and fall, so faces stay in the picture and the sea moves instead.
static func afloat(c,b,row:Dictionary,share:float=.82)->Dictionary:
	var aim:Vector3=row.p
	var mark={"now":aim}
	row.p=mark
	S.drive(c,b.node,func():mark.now=aim+aim.normalized()*clampf(b.node.position.length()-c.w.R,-.6,.6)*share)
	return row

# The washing and the wood by a house step aside for one scene.
static func bare_yard(c,p:Vector2,r:float):
	if !c.g.climate.get("homes"):return
	for h in c.g.climate.homes.homes.values():
		if h.p.distance_to(p)>r or !is_instance_valid(h.node):continue
		for o in h.node.get_children():
			if !o.has_meta("yard") or !o.visible:continue
			c.hidden_units.append([o,true])
			o.visible=false
