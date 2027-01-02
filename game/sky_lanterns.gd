extends RefCounted
const Clear=preload("res://clear_sky.gd")

# A night is 144 simulation seconds. Two small flotillas leave the two
# hearths and a few lights follow from the outlying island. Every pose,
# colour and flame is a function of the village, date and seed. No nodes
# are created while playing and no event clock has to be saved.
const CYCLE=144.
# At most one hearth hosts a large gathering per night. Both settlements
# and the smaller island fit in a single two-surface instanced mesh.
const PROCESSION=18
const ORDINARY=10
const ISLAND=5
const LIMIT=PROCESSION+ORDINARY+ISLAND
const PAPER="""
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, blend_mix;
varying vec4 lamp;
varying float facing;
varying float melt;
// Where the near blur of the camera begins, how long its ramp is, how strong
// it is from 0 to 1. Set by render() below.
uniform vec3 lens=vec3(0.,1.,0.);

void vertex(){
	lamp=INSTANCE_CUSTOM;
	float phase=lamp.x;
	if(UV.y>=0.){
		float fold=sin(UV.x*TAU*8.+.09*sin(phase+UV.y*4.));
		float warp=sin(UV.x*TAU*3.+phase*.87+UV.y*3.1);
		float billow=sin(UV.y*PI);
		VERTEX.xz*=1.+billow*(.015*fold+.014*warp);
		VERTEX.y+=.0032*billow*sin(phase*1.72+UV.x*TAU);
	}
	vec3 n=normalize(mat3(VIEW_MATRIX)*MODEL_NORMAL_MATRIX*NORMAL);
	vec3 dir=normalize(-(MODELVIEW_MATRIX*vec4(VERTEX,1.)).xyz);
	facing=abs(dot(n,dir));
	// The lens cannot blur thin paper: that would blur the people seen through
	// it. As it thins out in front of the focus it goes soft by itself.
	melt=lens.z*(1.-smoothstep(lens.x-lens.y,lens.x,-(VIEW_MATRIX*MODEL_MATRIX[3]).z))*(1.-smoothstep(.68,.98,lamp.z));
}

float line_at(float d,float r,float aa){
	return 1.-smoothstep(r-aa,r+aa,abs(d));
}

void fragment(){
	float y=UV.y;
	float u=UV.x;
	float f=lamp.x;
	float heat=lamp.w;
	float aa=clamp(.65*fwidth(y),.003,.16);
	float paper=smoothstep(.0,.046+.12*melt,y)*(1.-smoothstep(.939-.1*melt,.978,y));
	float meridian=abs(fract(u*8.+.5)-.5);
	float frame=line_at(meridian,.013,aa*2.7)*.29*(1.-melt);
	float crease=.031*sin(y*134.+.22*sin(u*TAU*3.))+.024*cos(u*TAU*16.);
	float pulp=sin(u*TAU*19.+f*.16)*sin(y*85.+.83*sin(u*TAU*11.));
	float close0=(1.-smoothstep(.007,.036,aa))*(1.-melt);
	float shade=1.-frame+close0*(crease+.027*pulp);
	float seat=exp2(-9.8*(y-.21)*(y-.21));
	vec3 edge=mix(vec3(.79,.089,.023),vec3(.92,.203,.033),lamp.y);
	vec3 core=mix(vec3(2.18,.44,.038),vec3(2.64,.97,.12),lamp.y);
	vec3 colour=mix(edge,core,.20+.8*seat);
	colour+=vec3(.77,.42,.095)*exp2(-47.*(y-.19)*(y-.19));
	colour*=shade*(.76+.24*facing)*(.37+.63*heat);
	// A sun between two waves, repeated on the cardinal panels. The
	// centre is left unprinted so the light comes through the paper.
	vec2 p=vec2((fract(u*4.)-.5)*.546,y-.553);
	float disc=length(p);
	float sun=line_at(disc-.09,.013,aa);
	float rays=line_at(abs(p.x)+abs(p.y)-.154,.012,aa);
	rays*=smoothstep(.087,.132,disc);
	float waves=line_at(p.y+.142-.024*cos(p.x*30.),.011,aa);
	waves+=line_at(p.y+.191-.023*cos(p.x*30.),.009,aa);
	float ink=max(max(sun,rays),waves*(1.-smoothstep(.152,.208,abs(p.x))));
	ink*=(1.-smoothstep(.036,.103,aa))*(1.-melt);
	vec3 lacquer=vec3(.24,.064,.023)*(.76+.24*heat);
	colour=mix(colour,lacquer,.8*clamp(ink,.0,1.));
	float cuff=max(line_at(y-.078,.008,aa),line_at(y-.906,.009,aa));
	colour=mix(colour,vec3(.79,.24,.046),.62*cuff*(1.-.8*melt));
	colour=mix(lacquer,colour,paper);
	if(y<.0)colour=vec3(.29,.094,.027);
	ALBEDO=colour;
	// cinema.gd swaps this line and ALBEDO=colour for its own: keep their text.
	ALPHA=lamp.z*mix(.98,.864,paper*facing);
	ALPHA*=mix(1.,y<.0 ? .0 : pow(smoothstep(.05,1.,facing),1.5),melt);
}
"""

const FIRE="""
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, fog_disabled, shadows_disabled, depth_test_disabled;
varying vec4 lamp;
varying float zone;
varying float melt;
varying flat vec2 seat;
uniform sampler2D depth_map:hint_depth_texture,filter_nearest,repeat_disable;
uniform vec3 lens=vec3(0.,1.,0.);

void vertex(){
	lamp=INSTANCE_CUSTOM;
	zone=VERTEX.z;
	float size0=length(MODEL_MATRIX[0].xyz);
	float y=zone<.5 ? -.176 : -.062;
	vec3 centre=(MODEL_MATRIX*vec4(0.,y,0.,1.)).xyz;
	vec2 radius=zone<.5 ? vec2(.058,.088) : vec2(.73,.815);
	vec3 v=(VIEW_MATRIX*vec4(centre,1.)).xyz;
	// Like the paper: a wick in thin paper before the lens is a soft spot.
	melt=lens.z*(1.-smoothstep(lens.x-lens.y,lens.x,-v.z))*(1.-smoothstep(.68,.98,lamp.z));
	if(zone<.5)radius*=1.+1.1*melt;
	v.xy+=UV*radius*size0;
	seat=vec2(-v.z,size0);
	POSITION=PROJECTION_MATRIX*vec4(v,1.);
}

void fragment(){
	float t=lamp.x;
	float heat=lamp.w;
	vec2 p=UV;
	vec3 c;
	if(zone<.5){
		float h=.5+.5*p.y;
		p.x+=h*h*(.23*sin(t*4.46)+.107*sin(t*8.15));
		p.x*=1.+2.71*h*h;
		p.y*=1.+.117*sin(t*6.);
		float r=dot(p,p);
		float feather=1.-smoothstep(.15,.83,r);
		c=(vec3(3.21,.94,.13)+vec3(3.32,2.73,1.27)*exp2(-8.1*r))*feather;
		float d=dot(UV,UV);
		c=mix(c,vec3(1.7,.78,.19)*exp2(-4.2*d)*(1.-smoothstep(.4,1.,d)),smoothstep(.0,.7,melt));
	}else{
		float r=dot(p,p);
		// Dies away to nothing: against a night sky an end of any kind is a disc.
		float rim=max(0.,1.-r);
		rim*=rim;
		vec3 amber=vec3(1.,.352,.042);
		c=rim*(amber*(.36*exp2(-5.*r)+.064)
			+vec3(1.,.66,.25)*.41*exp2(-27.*r));
	}
	// A halo is light in the air, not a card. It was cut in a straight line where
	// the card went into the ground, on slopes and from low views most of all.
	// Now what stands well in front of the lantern hides it, and softly.
	{
		float raw=textureLod(depth_map,SCREEN_UV,0.).x;
		vec4 wall=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,raw,1.);
		float gap=(-wall.z/max(.000001,wall.w)-seat.x)/max(.01,seat.y);
		c*=zone<.5 ? smoothstep(-.62,-.32,gap) : smoothstep(-3.6,-1.,gap);
	}
	ALBEDO=c;
	ALPHA=lamp.z*heat;
}
"""

static var shell:ArrayMesh
const PROFILE=[
	Vector2(.0,.089),Vector2(.025,.094),Vector2(.067,.098),
	Vector2(.18,.128),Vector2(.35,.152),Vector2(.57,.166),
	Vector2(.74,.163),Vector2(.857,.148),Vector2(.919,.129),
	Vector2(.964,.092),Vector2(.991,.045),Vector2(1.,.007)
]
const SIDES=32

static func cloth(code,priority):
	var shader=Shader.new()
	shader.code=code
	var mat=ShaderMaterial.new()
	mat.shader=shader
	mat.render_priority=priority
	return mat

static func geometry():
	if shell:return shell
	var p=PackedVector3Array()
	var n=PackedVector3Array()
	var uv=PackedVector2Array()
	var ix=PackedInt32Array()
	for i in PROFILE.size():
		var a=PROFILE[i]
		var slope=PROFILE[mini(i+1,PROFILE.size()-1)]-PROFILE[maxi(i-1,0)]
		for j in SIDES+1:
			var u=float(j)/SIDES
			var out=Vector3(cos(u*TAU),.0,sin(u*TAU))
			var rib=1.-.018*cos(u*TAU*8.)
			var k=p.size()
			p.append(out*a.y*rib+Vector3.UP*(.498*a.x-.233))
			n.append((out*.498*slope.x-Vector3.UP*slope.y).normalized())
			uv.append(Vector2(u,a.x))
			if i and j:
				var prior=k-SIDES-1
				ix.append_array(PackedInt32Array([prior-1,prior,k,prior-1,k,k-1]))
	var cap=p.size()
	p.append(Vector3(.0,.265,.0))
	n.append(Vector3.UP)
	uv.append(Vector2(.5,1.))
	for j in SIDES:
		ix.append_array(PackedInt32Array([cap-2-j,cap-1-j,cap]))
	# Two pieces of bent cane support the wick across the open throat.
	for axis in [Vector3.RIGHT,Vector3.BACK]:
		var across=axis.cross(Vector3.UP)
		for j in 3:
			var m=p.size()
			for k in 6:
				var r=Vector3.UP*cos(TAU*k/6.)+across*sin(TAU*k/6.)
				p.append(axis*((j-1)*.09)+Vector3.UP*(-.224-.012*(j%2))+r*.0038)
				n.append(r)
				uv.append(Vector2(.0,-1.))
			if j:
				for k in 6:
					var v=m+k
					var h=m+(k+1)%6
					ix.append_array(PackedInt32Array([v-6,h-6,h,v-6,h,v]))
	var data=[]
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=p
	data[Mesh.ARRAY_NORMAL]=n
	data[Mesh.ARRAY_TEX_UV]=uv
	data[Mesh.ARRAY_INDEX]=ix
	shell=ArrayMesh.new()
	shell.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	shell.surface_set_material(0,preload("res://lens.gd").stamp(cloth(PAPER,1),"lamp.z>.3","1.-smoothstep(.3,.72,lamp.z)"))
	# The actual small flame is behind the translucent surface. Its broad
	# halo fades into the air, with directional occlusion from real roofs.
	data[Mesh.ARRAY_VERTEX]=PackedVector3Array([Vector3(-1,-1,0),Vector3(1,-1,0),Vector3(1,1,0),Vector3(-1,1,0),
		Vector3(-1,-1,1),Vector3(1,-1,1),Vector3(1,1,1),Vector3(-1,1,1)])
	data[Mesh.ARRAY_NORMAL]=null
	data[Mesh.ARRAY_TEX_UV]=PackedVector2Array([Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1),
		Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)])
	data[Mesh.ARRAY_INDEX]=PackedInt32Array([0,1,2,0,2,3,4,5,6,4,6,7])
	shell.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	shell.surface_set_material(1,cloth(FIRE,0))
	return shell

var g
var w
var zones=[]
var lights=[]
var mm
var visible=0
# Forward depth of the closest one, for the lens in sight.gd.
var nearest=INF
var lens_row=Vector3.INF
var eye
var heading
var range0=.0
var night=.0
var time=.0
var date=0
# A victory has its own clock. Never advance the simulation, festival day,
# or random stream to show the signal at the end of a chapter.
const ANSWER_DELAY=2.60
const SIGNAL_LIFE=10.33
var signal_slots=[]
var signal_age=-10.
var signs

func _init(game):
	g=game
	w=g.world
	mm=pool(g.board,LIMIT+ORDINARY*maxi(0,g.tribes.n-2))
	for i in g.tribes.n:
		var homes=[]
		for house in g.dwellings:
			if house.team==i:homes.append(house)
		if !homes.is_empty():village(homes,i)
	for post in g.outposts.records:
		if post.kind=="hall" and post.p.distance_squared_to(w.ISLET)<30.:
			village([post],2)
			break
	if g.stage_index in [0,1,2,3,4,6,7]:
		signs=ShoreSigns.new(g)
		if signs.lamp:signs.paper=pool(g.board,3)

func pool(parent,count):
	var group=MultiMesh.new()
	group.transform_format=MultiMesh.TRANSFORM_3D
	group.use_custom_data=true
	group.mesh=geometry()
	group.instance_count=count
	group.visible_instance_count=0
	var obj=MultiMeshInstance3D.new()
	obj.name="FestivalLights"
	obj.multimesh=group
	obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var radius=w.R+25.
	obj.custom_aabb=AABB(-Vector3.ONE*radius,Vector3.ONE*radius*2.)
	parent.add_child(obj)
	return group

func prime(stack):
	var model=pool(stack,1)
	model.set_instance_transform(0,Transform3D(Basis.IDENTITY,Vector3(.0,.0,-3.)))
	model.set_instance_custom_data(0,Color(.0,.0,.0,.0))
	model.visible_instance_count=1

func salt(k):
	var n=posmod(g.map_seed*7919+(k+7)*16637,104729)
	return float(posmod(n*n*23+n*461+12121,104729))/104729.

# Pick the open, shore-facing side of each lodge once, with enough space
# between the flame, neighbours, palisades and existing lamp stands.
func courtyard(house,angle,avoid=[]):
	var score=-INF
	var launch=house.p
	var radius=house.scale*.98+.415
	for k in 16:
		var a=angle+k*TAU/16.
		var q=house.p+Vector2(sin(a),cos(a))*radius
		var h=w.altitude(q)
		if h<.18:continue
		var gap=2.
		for block in w.occupied:
			if block[0].distance_squared_to(house.p)<.04:continue
			gap=minf(gap,block[0].distance_to(q)-block[1])
		for other in avoid:
			gap=minf(gap,other.distance_to(q)-.95)
		for lamp in g.climate.lamps:
			gap=minf(gap,lamp.p.distance_to(q)-.23)
		var preference=gap+.53*cos(a-angle)-.64*absf(w.altitude(house.p)-h)
		if preference>score:
			score=preference
			launch=q
	return launch

func village(homes,id):
	var yards=[]
	for j in homes.size():
		var p=courtyard(homes[j],.16+(.88*j if j!=1 else -1.02))
		if p!=homes[j].p:yards.append(p)
	if yards.is_empty():return
	# Larger nights also use the other side of a roof. The lower lamps
	# separate at the start instead of following a single glowing column.
	var extra=[]
	for j in homes.size():
		var room=courtyard(homes[j],PI+.77*j,yards+extra)
		if room!=homes[j].p:extra.append(room)
	if extra.is_empty():extra=yards
	var n=ISLAND if id==2 else PROCESSION
	var slots=[]
	# Where they start. Each yard has its own light: one light in the middle of
	# all of them burned on bare ground between the lanterns.
	var places=[]
	for j in n:
		var k=id*91+j*11
		var spread=.21*(salt(k+1)-.5)
		var courts=extra if j>=6 else yards
		var q=courts[j%courts.size()]+Vector2(spread,-spread*.27)
		if !places.has(courts[j%courts.size()]):places.append(courts[j%courts.size()])
		var first=j<3
		var shift=(.0 if first else 6.09+1.6*salt(k+9))+(j%3)*1.32
		if j>0:shift+=salt(k+5)*.49
		if j>=6:
			var wave=floori((j-6)/3.)
			shift=1.36+wave*3.07+.759*(j%3)+.58*salt(k+5)
		slots.append({"p":q,"height":maxf(.0,w.altitude(q)),"delay":shift,"life":21.18+4.49*salt(k+2),
			"phase":TAU*salt(k+3),"size":.801+.19*salt(k+4),"speed":.594+.216*salt(k+6),
			"drift":.481+.378*salt(k+7),"turn":1.53*(salt(k+8)-.5),
			"colour":salt(k+10),"wind":Vector2.ZERO,"date":-1,"home":q,"rise":.0,"lamp":mini(3,places.find(courts[j%courts.size()]))})
	var own=[]
	for j in mini(4,places.size()):own.append(yard_light())
	zones.append({"id":id,"p":homes[0].p,"slots":slots,"lamps":own,"heard":-1})

func yard_light():
	var lamp=OmniLight3D.new()
	lamp.light_color=Color("ffae50")
	lamp.omni_range=2.86
	lamp.omni_attenuation=1.14
	lamp.light_energy=.0
	lamp.light_specular=.18
	lamp.shadow_enabled=false
	lamp.visible=false
	g.board.add_child(lamp)
	lights.append(lamp)
	return lamp

# Once for each lantern and night, when its turn comes: trees fall and grow.
func open_air(item,signal_lamp=false):
	var blocks=Clear.columns(g,item.home)
	item.p=Clear.start(w,blocks,item.home,item.size,func(q):return w.altitude(q)>.18)
	item.height=maxf(.0,w.altitude(item.p))
	item.rise=Clear.hold(w,blocks,item.p,item.height+.3)
	if !signal_lamp:_beside(item)

# Free air is not enough: seen from the usual side a village lantern must not
# climb across a lit tower or a roof, or it looks as if it flew through them.
# Then its people carry it a few steps into the open first.
func _beside(item):
	var tall=Clear.columns(g,item.home,17.,null,false).filter(func(b):return !Clear.low(b))
	if tall.is_empty():return
	var seen=Clear.views(g,tall,item.home)
	var near=Clear.columns(g,item.home,13.)
	var trees=near.filter(func(b):return b[4]==Clear.CROWN)
	var least=2*Clear.crossed(seen,_climb(item),item.size)+_among(trees,item.p,item.height)
	if least==0:return
	var best=[item.p,item.height,item.rise]
	var narrow=1./maxf(.4,cos(item.home.y/w.R))
	for ring in [1.1,2.,2.9,3.8,4.8,5.8]:
		for k in 12:
			var d=Vector2.from_angle(k*TAU/12.+ring+item.phase)*ring
			var q=item.home+Vector2(d.x*narrow,d.y)
			var ground=w.altitude(q)
			if ground<.18 or !w.passable(q):continue
			# The picture first, it costs least; then the air over the place.
			var up=w.up(q)
			if Clear.crossed(seen,[up*(w.R+ground+.5),up*(w.R+ground+5.)],item.size)*2+_among(trees,q,ground)>=least or Clear.room(w,near,q,ground+.3)<Clear.need(item.size)+.03:continue
			item.p=q
			item.height=ground
			item.rise=Clear.hold(w,near,q,ground+.3)
			var got=2*Clear.crossed(seen,_climb(item),item.size)+_among(trees,q,ground)
			if got<least:
				least=got
				best=[q,ground,item.rise]
				if least==0:return
		if least<4 and ring>3.:break
	item.p=best[0]
	item.height=best[1]
	item.rise=best[2]

# 1 where a tree stands close behind or before the place, as the player looks.
func _among(trees,q,ground)->int:
	for b in trees:
		var d:Vector2=b[0]-q
		if absf(d.x)<b[1]+.45 and d.y>-4.5 and d.y<4.5 and b[3]>ground+.4:return 1
	return 0

func _climb(item)->Array:
	return [.0,3.5,7.,10.5,14.,item.life*.86].map(func(age):return flight(item,age).at)

func opening(id,day):
	return 64.5+salt(323+day*19+id)*5.7+id*3.13

func population(id,day):
	var abundance=salt(2861+id*233+day*19)
	if id==2:return 3+floori(3.*abundance)
	if day==0 and id==0:return PROCESSION
	if day%3==0 and day%6==id*3:return 15+floori(4.*abundance)
	return 6+floori(5.*abundance)

func start_song(zone,age,energy):
	if age<.19 or zone.heard==date:return
	zone.heard=date
	if age>.61 or energy<.27 or g.front or g.state!="play" or g.booting:return
	if (g.archive and g.archive.restoring) or !g.mixbus.has_method("lantern"):return
	g.mixbus.lantern(zone.slots[0].p,zone.id+date*3)

func calm(zone):
	if g.front:return 1.
	var gain=1.
	if zone.id==0 and g.hp<=.0:
		gain=1.-smoothstep(.0,1.34,g.final_t)
	elif zone.id==1 and g.expedition and g.village and g.village.red_health<=.0:
		gain=1.-smoothstep(.0,1.34,g.final_t)
	elif zone.id>0 and (!g.expedition or zone.id==2):
		if !g.outposts.post(zone.p):return .0
	if g.rites:
		for z in g.rites.zones:
			if z.id!="tempest" and z.id!="gale" and z.id!="tsunami":continue
			var storm=smoothstep(.0,.89,z.age)*smoothstep(.0,1.41,z.life-z.age)
			gain*=1.-storm*(1.-smoothstep(4.,12.,z.p.distance_to(zone.p)))
	return gain

# Pick real footholds either side of the victory subject in the final
# camera's tangent frame. Favour open ground with a clear path upwards.
func signal_site(base,axes,x,blocks):
	var score=-INF
	var point=w.coords(base)
	for z in [1.32,2.1,.56,2.85,-.18,3.48]:
		for offset in [.0,.22,-.22]:
			var q=w.coords(base+axes.x*(x+offset)+axes.z*z)
			var floor0=w.spot(q)
			var height=w.altitude(q)
			var quality=-.37*absf(z-1.32)-1.44*absf(offset)-.55*absf(floor0.length()-base.length())
			if height<.15:quality-=6.
			var up=w.up(q)
			for block in blocks:
				var d=block[0]-floor0
				var feet=(d-up*d.dot(up)).length()-block[1]
				quality-=3.9*(1.-smoothstep(-.31,.68,feet))
			if quality>score:
				score=quality
				point=q
	return point

func prepare_signal(target,bearing,blocks):
	signal_slots.clear()
	var base=w.spot(target)
	var axes=w.frame(target).rotated(w.up(target),bearing)
	# The pair on the near hill call together. The solitary lamp on the
	# far side answers them. Sideways drift follows a shared light breeze.
	for i in 3:
		var q=signal_site(base,axes,[-3.14,-1.62,2.81][i],blocks)
		var frame=w.frame(q)
		var wind=Vector2(-frame.x.dot(axes.x),-frame.z.dot(axes.x)).normalized()
		signal_slots.append({"p":q,"height":maxf(.0,w.altitude(q)),"wind":wind,
			"phase":[.44,1.19,3.73][i],"turn":[.07,-.09,.11][i],"colour":[.81,.68,.96][i],
			"speed":[1.19,1.12,1.24][i],"size":[1.6,1.51,1.76][i],"drift":.067,
			"life":SIGNAL_LIFE,"delay":ANSWER_DELAY if i==2 else .0,"home":q,"rise":.0})
		open_air(signal_slots[-1],true)

func wind_for(item,start):
	# The forest and sails have the same prevailing direction. A gradual
	# departure from that vector lets two heights sample different currents.
	var a=.36+.24*sin(.095*start)+.11*sin(.274*start)
	return Vector2.from_angle(a+item.turn*.66)

# Where a lantern is, seconds after its launch. The whole path, for the picture
# and for the test that looks for crowns and roofs in it.
func flight(item,age:float,signal_lamp:bool=false)->Dictionary:
	var spark=item.phase
	# Acceleration as the paper fills, then buoyant ascent with a mild
	# thermal and a pendulum-like lag in the burner below the envelope.
	var fill=smoothstep(.0,1.48,age)
	var idle=.16 if signal_lamp else .58
	var release=maxf(.0,age-idle)
	var climb=item.speed*(release-1.42*(1.-exp(-release/1.42)))
	var lift=(.89 if signal_lamp else .56)+climb+fill*(.113*sin(.94*age+spark)+.051*sin(1.43*age+spark*1.72))
	# Straight up beside crowns and roofs. The wind has it above them.
	var wait=.0 if item.rise<=.0 else idle+Clear.later(item.rise-.3,item.speed,1.42)
	var free=maxf(.0,age-wait)
	var wind:Vector2=item.wind
	var current=item.drift*(free-2.27*(1.-exp(-free/2.27)))
	var across=.76*sin(.394*age+spark)+item.turn*free*.312+.086*cos(1.39*age+spark)
	if signal_lamp:across*=.53
	across*=smoothstep(.0,1.48 if wait<=.0 else 3.4,free)
	if wait>.0:across+=.05*fill*sin(.9*age+spark)
	var slide=wind*current+wind.orthogonal()*across
	var chart=item.p+slide*Vector2(1./maxf(.5,cos(item.p.y/w.R)),1.)
	var basis=w.frame(chart)
	var level=maxf(.0,w.altitude(item.p))
	var h=lerpf(level,item.height,smoothstep(.62,3.8,age))+lift
	var floor0=maxf(.0,w.altitude(chart))+.38
	var gap=floor0-h
	h+=.5*(gap+sqrt(gap*gap+.033))
	return {"at":basis.y*(w.R+h),"basis":basis,"fill":fill,"lift":lift}

func send(zone,item,start,age,energy):
	if age<=.0 or age>=item.life:return .0
	var signal_lamp=zone==null
	if !signal_lamp and item.date!=date:
		item.wind=wind_for(item,start)
		item.date=date
		open_air(item)
	var spark=item.phase
	var f=age/item.life
	var way=flight(item,age,signal_lamp)
	var fill:float=way.fill
	var lift:float=way.lift
	var basis:Basis=way.basis
	var loc:Vector3=way.at
	var wind:Vector2=item.wind
	var d:Vector3=loc-eye
	var depth=d.dot(heading)
	if depth<1.6 or depth>64.:return .0
	var off=maxf(.0,d.length_squared()-depth*depth)
	if off>depth*depth*3.32:return .0
	var fade=smoothstep(.0,.89,age)*(1.-smoothstep(.72,1.,f))
	fade*=energy*smoothstep(1.6,4.03,depth)*(1.-smoothstep(48.,64.,depth))
	# Near the cursor, ordinary village lanterns dim so the player can
	# still give orders. The ending follows the signal itself. Keep both
	# lanterns alight as the camera passes them and the third one answers.
	if !signal_lamp and depth<range0-1.2:fade*=.21+.79*smoothstep(.03,1.19,off)
	if fade<.002:return .0
	var flutter=age*(1.04+item.drift*.32)+spark
	var sway=.046*sin(flutter)+.034*sin(flutter*1.73+.47)
	var pendulum=.037*cos(flutter*1.16)+.051*cos(.83*flutter)
	var axis=basis.x*wind.x+basis.z*wind.y
	var oblique=basis.y.cross(axis)
	var spin=spark+.32*sin(flutter*.45)+.097*sin(flutter*.76)+.095*item.turn*age
	var turn=basis.rotated(basis.y,spin)
	turn=turn.rotated(axis,sway*fill).rotated(oblique,(pendulum+.063)*fill)
	var size0=item.size*(.90+.1*fill)
	var pose=Transform3D(turn.scaled(Vector3.ONE*size0),loc)
	var heat=.899+.069*sin(flutter*3.21)+.051*sin(flutter*5.39+spark)+.027*sin(flutter*9.34)
	heat*=.42+.58*smoothstep(.0,.87,age)
	mm.set_instance_transform(visible,pose)
	mm.set_instance_custom_data(visible,Color(flutter,item.colour,fade,heat))
	visible+=1
	nearest=minf(nearest,depth)
	return fade*heat*(1.-smoothstep(1.25,3.06,lift))

func render_signal():
	eye=g.cam.global_position
	heading=-g.cam.global_basis.z
	# Reuse the normal paper, flame, pooled lights and wind response. Once
	# the lamps clear the roofs, no local light is left on the ground.
	for i in signal_slots.size():
		var item=signal_slots[i]
		var energy=send(null,item,.0,signal_age-item.delay,1.)
		var index=1 if i==2 else 0
		if i==1 or index>=lights.size():continue
		var lamp=lights[index]
		lamp.visible=energy>.004
		lamp.light_energy=energy*1.39
		if lamp.visible:lamp.position=w.spot(item.p,1.08)
	for i in range(2,lights.size()):
		lights[i].visible=false
		lights[i].light_energy=.0

# Tells paper, wick and depth pass what the lens of this picture does.
func focus():
	var a=g.cam.attributes
	var row=Vector3(.0,1.,.0)
	if a is CameraAttributesPractical and a.dof_blur_near_enabled:
		row=Vector3(a.dof_blur_near_distance,maxf(.1,a.dof_blur_near_transition),smoothstep(.0,.1,a.dof_blur_amount))
	if row.is_equal_approx(lens_row):return
	lens_row=row
	tell(row)

func tell(row):
	for i in 2:
		var m=mm.mesh.surface_get_material(i)
		m.set_shader_parameter("lens",row)
		if m.next_pass:m.next_pass.set_shader_parameter("lens",row)

func render():
	focus()
	var clock=g.flytime if g.front else g.tick_count*.025+minf(.025,g.step_bank)
	if g.state=="won" or g.state=="lost":clock=g.tick_count*.025+g.final_t
	if signs and g.mission:signs.paint(clock)
	if g.cinema and g.cinema.on_stage():
		# Nothing of this sails or flies through a story scene.
		if signs and signs.vessel:signs.vessel.visible=false
		if mm.visible_instance_count!=0:mm.visible_instance_count=0
		for lamp in lights:lamp.visible=false
		return
	date=floori(clock/CYCLE)
	time=fposmod(clock,CYCLE)
	visible=0
	nearest=INF
	var sky=g.climate.state
	range0=18. if g.front else g.distance
	night=smoothstep(.20,.84,sky.x)*(1.-smoothstep(.18,.84,sky.w))*(1.-smoothstep(35.,56.,range0))
	var closing=g.state=="won" and !signal_slots.is_empty()
	if closing:night*=1.-smoothstep(-1.78,-.2,signal_age)
	if closing and signal_age>=.0 and signal_age<SIGNAL_LIFE+ANSWER_DELAY:
		render_signal()
		if mm.visible_instance_count!=visible:mm.visible_instance_count=visible
		return
	if time<64.45 or time>117. or night<.002:
		if mm.visible_instance_count!=0:mm.visible_instance_count=0
		for lamp in lights:
			if lamp.visible:
				lamp.visible=false
				lamp.light_energy=.0
		return
	eye=g.cam.global_position
	heading=-g.cam.global_basis.z
	for zone in zones:
		var first=opening(zone.id,date)
		var glow=[.0,.0,.0,.0]
		var origin=[Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO]
		if time>first and time<first+39. and w.up(zone.p).dot(eye)>w.R-11.:
			var energy=night*calm(zone)
			start_song(zone,time-first,energy)
			if energy>.001:
				for i in population(zone.id,date):
					var item=zone.slots[i]
					var start=first+item.delay
					if (g.state=="won" or g.state=="lost") and date*CYCLE+start>g.elapsed:continue
					var power=send(zone,item,start+date*CYCLE,time-start,energy)
					if power>.0:
						glow[item.lamp]+=power
						origin[item.lamp]+=w.spot(item.p,.78)*power
		for i in zone.lamps.size():
			var lamp=zone.lamps[i]
			if glow[i]>.004:
				lamp.position=origin[i]/glow[i]
				lamp.light_energy=minf(1.3,glow[i]*.91)
				if !lamp.visible:lamp.visible=true
			elif lamp.visible:
				lamp.light_energy=.0
				lamp.visible=false
	if mm.visible_instance_count!=visible:mm.visible_instance_count=visible

# Read-only renderer inspection for tests. Normal play never reads
# instance data back, allocates a frame buffer or walks the shader.
func probe():
	var poses=[]
	for j in mm.visible_instance_count:
		poses.append([mm.get_instance_transform(j),mm.get_instance_custom_data(j)])
	var energy=.0
	for lamp in lights:
		if lamp.visible:energy+=lamp.light_energy
	return {"clock":time,"day":date,"n":visible,"poses":poses,"light":energy}

# Small story details live on the same board as the lantern procession.
# They only read the chapter, surviving crew and nearby terrain. No simulation entities, blockers, path requests or save entries.
class ShoreSigns:
	var g
	var w
	var chapter
	var paper
	var lamp
	var lamps=[]
	var hearths=[]
	var rises=[]
	var sheet
	var support
	var mast_at
	var berth
	var shoulder
	var seam=-1
	var carrier=-1
	var load_place=""
	var exposure=.0
	var vessel
	var passenger
	var parts=[]
	var oar
	var rowing
	var coast
	var drift_angle=.0
	var last=-1.
	var phase=""

	func _init(game):
		g=game
		w=g.world
		chapter=g.stage_index+1
		if chapter in [1,4,8]:
			var anchor=g.gates[3 if chapter==4 else 1].p
			# Families place their lamps together where they have settled.
			var number=3 if chapter==4 else 2
			for j in number:
				var a=[.75,2.38,1.56][j] if chapter==4 else [.58,2.56][j]
				var p=footing(anchor,a,hearths,true)
				if p==null:continue
				hearths.append(p)
				# How far each climbs before it drifts, see clear_sky.gd.
				rises.append(Clear.hold(w,Clear.columns(g,p),p,maxf(.0,w.altitude(p))+.3))
			# A light of its own for every lantern. One for all of them stood in
			# the middle and burned a bright spot into empty ground.
			for j in maxi(1,hearths.size()):
				lamp=OmniLight3D.new()
				lamp.name="WatchLight" if j==0 else "WatchLight%d"%j
				lamp.light_color=Color("ffb060")
				lamp.light_specular=.12
				lamp.omni_range=3.55
				lamp.omni_attenuation=1.2
				lamp.shadow_enabled=false
				lamp.visible=false
				g.board.add_child(lamp)
				lamps.append(lamp)
			lamp=lamps[0]
		elif chapter in [3,5]:
			prepare_cloth()
		elif chapter in [2,7]:
			# This is a small local fishing boat, distinct from a navy skiff.
			coast=anchorage(g.gates[0].p if chapter==7 else w.BASE)
			if coast!=null:make_skiff()

	# Short, fixed searches at chart setup. Never reserve a place in the
	# world. The effects give way to a flood or later construction.
	func footing(base,angle,other,open_air=false):
		var best=-INF
		var chosen=null
		var air=Clear.columns(g,base,5.) if open_air else []
		for r in [1.73,2.18,2.63,3.27]+([3.9] if open_air else []):
			for step in [0,1,-1,2,-2,3,-3,4,-4,5,-5]:
				var q=base+Vector2.from_angle(angle+step*.397)*r
				var h=w.altitude(q)
				if h<.20:continue
				var gap=1.18
				for place in w.occupied:gap=minf(gap,place[0].distance_to(q)-place[1])
				for post in g.climate.lamps:gap=minf(gap,post.p.distance_to(q)-.34)
				for point in other:gap=minf(gap,point.distance_to(q)-.62)
				if gap<.26:continue
				var slope=.0
				for side in [Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP]:
					slope=maxf(slope,absf(w.altitude(q+side*.22)-h))
				if slope>.172:continue
				var score=.46*gap-slope*4.3-.25*absf(step)-.51*(r-1.73)
				# Never under a crown or an eave: a lantern goes up from here.
				if open_air:score-=9.*maxf(.0,Clear.need(1.25)-Clear.room(w,air,q,h+.3))
				if score>best:
					chosen=q
					best=score
		return chosen

	func blocked(p):
		for tower in g.climate.towers:
			if tower.p.distance_squared_to(p)<.77:return true
		for house in g.village.sites:
			if house.hp>.0 and house.p.distance_squared_to(p)<1.07:return true
		return false

	func anchorage(base):
		# Allow room to swing broadside on the same swells as the fleet.
		# The refuge spreads across a broad shelf. Allow for the width
		# of its whole beach, plus room for the bow to clear the sand.
		for ring in range(2,22):
			for side in 25:
				var angle=1.49+(.252 if side%2 else -.252)*ceili(side*.5)
				var q=base+Vector2.from_angle(angle)*(3.68+.72*ring)
				if absf(q.y)>w.latitude_cap-2. or w.altitude(q)>-.26:continue
				var free=true
				for k in 10:
					if w.altitude(q+Vector2.from_angle(TAU*k*.1)*1.75)>-.067:
						free=false
						break
				if free:return q
		return null

	func watch(page,t,age):
		var count=0
		var fresh=0
		var lift=false
		match chapter:
			1:
				if page in ["v1d","v1e"]:
					count=2
					if page=="v1d":fresh=2
			4:
				# One warm light for each family that reached safety. The
				# second first stops in the west, before coming to Reach.
				if page in ["v4c","v4d","v4e","v4f","v4g","v4h"]:count=1
				if page in ["v4i","v4j"]:count=3
				if page=="v4c":fresh=1
				if page=="v4i":fresh=2
			8:
				if page in ["v8f","v8g","v8p","v8h"]:count=2
				if page=="v8f":fresh=2
				lift=page=="v8h"
		if lift and age>12.:count=0
		var shown=0
		for one in lamps:one.visible=false
		for j in mini(count,hearths.size()):
			var p=hearths[j]
			var alt=w.altitude(p)
			if alt<.035 or blocked(p):continue
			var a=maxf(.0,age-.83*j)
			var fade=smoothstep(.04,.31,alt)
			if j>=count-fresh:fade*=smoothstep(.0,1.12,a)
			var rise=.0
			if lift:
				fade*=1.-smoothstep(8.4,11.,a)
				rise=1.11*(a-1.7*(1.-exp(-a/1.7)))
				p+=Vector2(-.084,.019)*maxf(.0,rise-rises[j])
			var size0=[1.15,1.25,1.05][j]*(.68 if chapter==8 else 1.)
			var up=w.up(p)
			var at=up*(w.R+alt+.227*size0+rise)
			if fade<.001 or !g.visible_at(p):continue
			fade*=smoothstep(1.02,2.72,g.cam.position.distance_to(at))
			if fade<.001:continue
			var angle=t*(1.15+.04*j)+2.17*j
			var basis=w.frame(p).rotated(up,.51*j+sin(angle*.51)*.065)
			basis=basis.rotated(basis.z,sin(angle)*(.021+.043*smoothstep(.0,1.,rise)))
			var heat=.966+.046*sin(angle*2.7)+.031*sin(angle*3.93)
			paper.set_instance_transform(shown,Transform3D(basis.scaled(Vector3.ONE*size0),at))
			paper.set_instance_custom_data(shown,Color(angle,.51+j*.17,fade,heat))
			var energy=fade*heat*(1.-smoothstep(.43,2.64,rise))
			var power=energy*(.45+.63*g.climate.state.x)*(1.-smoothstep(28.,45.,g.distance))
			if power>.003:
				# Over the paper, so that the grass at its foot does not burn out.
				lamps[j].visible=true
				lamps[j].position=at+up*.4
				lamps[j].light_energy=power
			shown+=1
		if paper.visible_instance_count!=shown:paper.visible_instance_count=shown

	func prepare_cloth():
		# Keep the skiff artist's actual triangular sail, mast, binding and
		# boom. The selection lies between the bow carving and the backstay.
		# Reuse UVs, solved reef weights, sunlight, weave and wind verbatim.
		var reef=g.climate.reef_mesh
		var canvas=g.climate.materials.get("skifffalse")
		if !reef or !canvas or reef.get_surface_count()==0:return
		var arrays=reef.surface_get_arrays(0)
		if arrays.size()!=Mesh.ARRAY_MAX:return
		var points=arrays[Mesh.ARRAY_VERTEX]
		var faces=arrays[Mesh.ARRAY_INDEX]
		if points==null or faces==null or faces.is_empty():return
		var sail=PackedInt32Array()
		for k in range(0,faces.size()-2,3):
			var mid=(points[faces[k]]+points[faces[k+1]]+points[faces[k+2]])/3.
			if mid.y<=-.321 or mid.x>=.85 or mid.x<-.58+.232*(mid.y+.269):continue
			sail.append(faces[k])
			sail.append(faces[k+1])
			sail.append(faces[k+2])
		if sail.is_empty():return
		arrays[Mesh.ARRAY_INDEX]=sail
		var panels=ArrayMesh.new()
		panels.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		sheet=MeshInstance3D.new()
		sheet.name="Sailmaker" if chapter==3 else "RecoveredMast"
		sheet.mesh=panels
		sheet.material_override=canvas
		sheet.visible=false
		g.board.add_child(sheet)
		mast_at=footing(g.gates[2].p if chapter==3 else w.BASE,.24,[])
		if mast_at!=null:
			support=g.climate.draw_asset("lantern",mast_at,.63,-.21,false,.086)
			support.name="SignalPost"
			support.visible=false
		if chapter==5:berth=footing(g.gates[3].p,.68,[])

	func bundle_pose(u):
		# Follow the animated upper back, rather than a static socket at
		# the traveller's feet. The guide still has both hands free.
		if carrier!=u.id or !is_instance_valid(shoulder):
			carrier=u.id
			seam=-1
			var rigs=u.model.find_children("*","Skeleton3D",true,false)
			if !rigs.is_empty():
				shoulder=rigs[0]
				seam=shoulder.find_bone("mixamorig_Spine2")
		var axes=u.node.basis.orthonormalized()
		var at=u.node.position+axes.y*.388
		if seam>=0 and is_instance_valid(shoulder):
			at=shoulder.global_transform*shoulder.get_bone_global_pose(seam).origin
		at-=axes.z*.067
		var angle=-.87 if chapter==3 else -1.286
		return Transform3D(axes.rotated(axes.z,angle),at)

	func load_pose(m,page):
		if page in ["v3f","v3g","v5h"]:
			if m.state.caravan.is_empty():return []
			var u=g.by_id(m.state.caravan[0])
			if !u or u.ship or u.ragdoll or u.hp<=.0 or !u.node.is_visible_in_tree():return []
			return ["shoulder",bundle_pose(u)]
		if page=="v5r":
			# This list records only a passenger who made the outward
			# crossing, then really boarded at Reach for the trip back.
			for id in m.state.riders:
				var u=g.by_id(id)
				if !u or !u.ship:continue
				var view=g.fleet.art.frames.get(u.ship)
				if !view:continue
				return ["boat",rail_pose(view.node),1.-view.lens.amount,view.node]
			if berth!=null and w.altitude(berth)>.12 and !blocked(berth):
				# Set the spar down along the beach's contour.
				var b=w.frame(berth)
				var center=w.spot(berth)
				var a=w.spot(w.coords(center-b.x*.64))
				var z=w.spot(w.coords(center+b.x*.64))
				var spar=(z-a).normalized()
				var across=spar.cross(b.z).normalized()
				var bed=(a+z)*.5
				bed+=b.y*(.045+maxf(.0,center.length()-bed.length()))
				return ["landing",Transform3D(Basis(across,spar,across.cross(spar)),bed)]
		if page in ["v3h","v3i","v5i"] and mast_at!=null and w.altitude(mast_at)>.12 and !blocked(mast_at):
			var ground=w.frame(mast_at)
			var center=g.gates[2].p if chapter==3 else w.BASE
			var yaw=.095+(PI if mast_at.x<center.x else .0)
			var b=ground.rotated(ground.y,yaw)
			if chapter==5:
				# The pilot's furled spar stands on the grass and leans on the
				# eave of the lamp hut.
				# Its end is pressed a little into the soil.
				var foot=w.spot(w.coords(w.spot(mast_at)+b.x*.5),-.065)
				var spar=(w.spot(mast_at,.81)+b.x*.275-foot).normalized()
				var out=spar.cross(b.z).normalized()
				return ["post",Transform3D(Basis(out,spar,out.cross(spar)),foot)]
			return ["post",Transform3D(b,w.spot(mast_at,.875)+b.x*.18)]
		return []

	func rail_pose(node):
		var boat=node.transform
		var b=boat.basis.orthonormalized()
		var rail=boat*Vector3(-.12,.316,.317)
		return Transform3D(b.rotated(b.z,-PI*.5),rail)

	func settle_cargo(node,pose):
		# Fleet artwork moves after the sky pass. Follow this frame's
		# gunwale without ever parenting a prop to a gameplay vehicle.
		if is_instance_valid(node) and is_instance_valid(sheet) and load_place=="boat":
			sheet.transform=rail_pose(node)*pose

	func place_cloth(m,page,age,step):
		if !sheet:return
		var load0=load_pose(m,page)
		var requested=load0[0] if !load0.is_empty() else ""
		if load_place!=requested and exposure>.0:
			# Ease out at the old location, never slide a bundle across
			# water or through terrain while its carrier is changing.
			exposure=move_toward(exposure,.0,step*4.8)
			sheet.transparency=1.-exposure
			if exposure>.0:return
		load_place=requested
		var post=load_place=="post"
		if support:support.visible=post
		if load_place=="":
			sheet.visible=false
			return
		var socket=load0[1]
		var near=smoothstep(.86,2.52,g.cam.position.distance_to(socket.origin))
		if load0.size()>2:near*=load0[2]
		exposure=move_toward(exposure,near,step*2.7)
		sheet.visible=exposure>.001
		sheet.transparency=1.-exposure
		if post:
			support.position=w.spot(mast_at)
			support.get_child(0).transparency=1.-exposure
		# The sailmaker carries a tight roll, then raises the cloth into
		# the wind over Crown. The pilot keeps his long spar furled.
		var open0=.0
		if chapter==3 and post:open0=smoothstep(.25,2.2,age) if page=="v3h" else 1.
		var width=lerpf(.069 if chapter==3 else .054,.92,open0)
		var length0=(1. if chapter==3 else 1.14) if post else (.72 if chapter==3 else 1.33)
		var depth=lerpf(.49,.97,open0)
		var cut=Basis(Vector3(width,.0,.0),Vector3(-.232*width*(1.-open0),length0,.0),Vector3(.0,.0,depth))
		var pivot=Vector3(-.512,-.318,.0) if post else Vector3(.145,.147,.0)
		var pose=Transform3D(cut,-(cut*pivot))
		sheet.transform=socket*pose
		if load_place=="boat":settle_cargo.call_deferred(load0[3],pose)

	func make_skiff():
		# The abandoned family boat lies under the home cliffs. At West
		# a smaller craft describes a slow circle until help arrives.
		vessel=g.climate.draw_asset("skiff",coast,1.,.0,false,.098)
		vessel.name="LastOar" if chapter==7 else "Ferry"
		preload("res://sailcloth.gd").show(vessel.get_child(0),.0 if chapter==7 else .43)
		vessel.visible=false
		if chapter==7:
			g.fleet.art.prepare()
			oar=g.craft.spawn(vessel,"blade_oar",Vector3(-.324,.243,.124))
			oar.scale=Vector3.ONE*.66
			var folk=preload("res://people.gd")
			var rider=folk.figure(g,"woman")
			vessel.add_child(rider)
			rider.position=Vector3(-.392,.119,.055)
			rider.rotation.y=1.53
			# As big as she is on land: skiff() draws the boat 1.35 times, 1.2 times
			# more across, and she sits across it.
			rider.scale=Vector3(rider.scale.x/1.62,rider.scale.y/1.35,rider.scale.z/1.35)
			passenger=rider.find_children("*","MeshInstance3D",true,false)[0]
			folk.plain(g,passenger,"woman")
			# Work on a private copy. The same seated pose as a real
			# passenger leaves the spine free to breathe and look around.
			var anim=rider.get_node("AnimationPlayer")
			var clip=anim.get_animation(anim.get_animation_list()[0]).duplicate()
			clip.loop_mode=Animation.LOOP_PINGPONG
			var library=AnimationLibrary.new()
			library.add_animation("idle",clip)
			anim.remove_animation_library("")
			anim.add_animation_library("",library)
			g.fleet.art.sit({"model":rider,"anim":anim})
			anim.advance(.24)
			rowing=anim
			rowing.active=false
		parts=vessel.find_children("*","GeometryInstance3D",true,false)

	func skiff(page,t,age,step):
		if !vessel:return
		var drifting=chapter==7
		var present=!drifting or page in ["v7d","v7e","v7f"]
		if !present and exposure<=.0:return
		var disembarking=page=="v7f"
		var drift=t
		if disembarking:drift=t-age+1.23*(1.-exp(-age/1.23))
		if present:drift_angle=.48*drift+.063*sin(drift*1.89)
		var a=drift_angle
		var p=coast+Vector2.from_angle(a)*.38 if drifting else coast
		var angle=-a-PI*.5 if drifting else .23+.077*sin(t*.4)
		var strength=1.-smoothstep(.0,1.8,age) if disembarking else (1. if present else .0)
		if drifting:
			oar.rotation.y=.72+.13*cos(t*1.89)*strength
			rowing.active=strength>.0 and present and g.visible_at(coast)
		var depth=-w.altitude(p)
		var limit=smoothstep(.04,.21,depth)*smoothstep(1.72,3.54,g.cam.position.distance_to(w.up(p)*w.R)) if present else .0
		exposure=move_toward(exposure,limit,step*1.36)
		vessel.visible=exposure>.001 and g.visible_at(coast)
		if !vessel.visible:return
		for part in parts:
			part.transparency=1.-(exposure*strength if part==passenger else exposure)
		var b=w.frame(p).rotated(w.up(p),angle)
		var span=1.35 if drifting else 1.22
		var wave=g.water.hull(p,b,span,t)
		var list0=(-.197-.129*strength if drifting else .145)+.064*sin(1.38*t)
		var hull=wave.basis.rotated(wave.basis.x,list0)
		vessel.transform=Transform3D(hull.scaled_local(Vector3(span,span,span*1.2)),wave.origin)

	func paint(t):
		var m=g.mission
		phase=m.page()
		var age=maxf(.0,(m.state.clock-m.state.phase_at)*.025)
		if g.state=="won":age+=g.final_t
		var step=clampf(t-last,.0,.11) if last>=.0 else .025
		last=t
		if paper:watch(phase,t,age)
		elif sheet:place_cloth(m,phase,age,step)
		elif vessel:skiff(phase,t,age,step)
