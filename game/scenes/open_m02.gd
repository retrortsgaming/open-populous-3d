extends RefCounted
# "Six". A boat too low in the water comes out of the storm to two lamps on a
# beach. She counts her children. There is a seventh in this story, out on a rock
# in the rain, and nobody mentions it. The lens does.
#   1 the storm, one sail      2 she counts, two lamps ahead    3 the rock
#   4 from the bank: they land 5 from the water: six wet people, and home behind them
const S=preload("res://stagecraft.gd")
const B=preload("res://broll.gd")
const E=preload("res://early_shots.gd")
const Home=preload("res://stage_home.gd")
# The sea of this night. In heavy rain the shader of the globe takes 96 percent of the
# moon's glitter away, and its own waves are a few centimetres high: from a low lens the
# water was one flat blue sheet. This skin lies on exactly the same moving surface and
# draws what was missing: swell with a dark and a lit side, crests that break into foam
# across the wind, a road of light under the moon and one under every lamp.
const SEA="""shader_type spatial;
render_mode unshaded,blend_premul_alpha,cull_disabled,depth_draw_never,shadows_disabled;
global uniform float tide_radius;
#include "res://tidefield.gdshaderinc"
uniform sampler2D currents : repeat_enable,filter_linear_mipmap;
uniform vec3 star=vec3(0.,1.,0.);
uniform vec3 star_ink=vec3(.55,.68,.95);
uniform float clock=0.;
uniform vec3 wind=vec3(1.,0.,0.);
uniform vec3 across=vec3(0.,0.,1.);
uniform float gain=1.;
uniform vec4 lamps[4];
varying vec3 at;
varying vec3 tilt;
varying float bed;
void vertex(){
	vec3 u=normalize(VERTEX);
	bed=-UV2.x;
	vec4 f=tide_field(u,UV2.x);
	tilt=f.yzw;
	at=u*(tide_radius+f.x+.012);
	VERTEX=at+normalize(CAMERA_POSITION_WORLD-at)*.02;
}
// One train of waves: height in x, slope along its way in y. Too fine for the pixel: gone.
vec2 train(vec2 q,vec2 dir,float k,float speed,float bend){
	float a=dot(q,dir)*k-clock*speed+bend;
	float seen=1.-smoothstep(.5,1.7,fwidth(dot(q,dir)*k));
	float s=sin(a);
	return vec2(s+.28*cos(2.*a),cos(a)-.56*sin(2.*a))*seen;
}
void fragment(){
	vec3 u=normalize(at);
	vec2 q=vec2(dot(at,wind),dot(at,across));
	vec4 slow=texture(currents,q*.021+vec2(-.004,.0015)*clock);
	vec4 mid0=texture(currents,q*vec2(.085,.047)+vec2(-.021,.006)*clock);
	vec4 fine=texture(currents,q*vec2(.31,.23)+vec2(-.045,.03)*clock+.05*mid0.rg);
	float bend=4.2*(slow.r-.5)+1.3*(mid0.b-.5);
	vec2 a=train(q,vec2(.985,.17),1.75,1.72,bend);
	vec2 b=train(q,vec2(.90,-.43),2.9,2.25,bend*1.4+1.7);
	vec2 d=train(q,vec2(.80,.60),5.3,3.1,mid0.r*5.);
	vec2 e=train(q,vec2(.97,-.22),9.7,4.4,mid0.g*7.);
	vec2 g=train(q,vec2(.55,.83),15.,6.,mid0.a*6.);
	float strong=.72+.75*smoothstep(.35,.65,slow.b);
	vec2 slope=vec2(.985,.17)*a.y*.15+vec2(.90,-.43)*b.y*.10+vec2(.80,.60)*d.y*.085+vec2(.97,-.22)*e.y*.08+vec2(.55,.83)*g.y*.05;
	slope=slope*strong+(vec2(fine.r,fine.g)-.5)*.07;
	vec3 n=normalize(u-tilt*.8-(wind*slope.x+across*slope.y));
	vec3 v=normalize(CAMERA_POSITION_WORLD-at);
	float high=.5+.25*(a.x+.62*b.x)*strong;
	// Dark troughs, a cold sheen on the side that looks at the sky's light.
	float trough=smoothstep(.62,.10,high);
	float lit=clamp(dot(n-u,star)*2.6,0.,1.);
	float edge=pow(1.-clamp(dot(n,v),0.,1.),4.);
	vec3 add=star_ink*(lit*.050+edge*.075);
	// The road under the moon: many small mirrors, and the haze of light between them.
	vec3 half0=normalize(v+star);
	float hit=max(0.,dot(n,half0));
	vec3 ray=reflect(-v,u);
	float road=pow(max(0.,dot(normalize(ray+u*.05),star)),14.);
	add+=star_ink*(pow(hit,420.)*1.5+pow(hit,70.)*.17+road*.10)*smoothstep(-.02,.10,dot(u,star));
	// And one under every lamp, longer the lower the lens is.
	for(int i=0;i<4;i++){
		if(lamps[i].w<=.001)continue;
		vec3 to=lamps[i].xyz-at;
		float far=length(to);
		float hl=max(0.,dot(n,normalize(v+to/far)));
		add+=vec3(1.,.56,.20)*lamps[i].w*(pow(hl,150.)*1.9+pow(hl,30.)*.10)/(1.+.10*far*far*.35);
	}
	// Crests break in short pieces, and the lace stays behind on the back of the wave.
	float piece=smoothstep(.44,.63,.6*mid0.b+.4*slow.g);
	float lace=.35*fine.b+.65*texture(currents,q*vec2(1.9,1.1)+vec2(-.03,.02)*clock+.06*fine.rg).r;
	float lip=smoothstep(.80,.98,high+.10*(lace-.5));
	float back=smoothstep(.45,.85,high)*smoothstep(-.1,.9,-a.y);
	float foam=piece*max(lip*smoothstep(.30,.52,lace+.16*lip),back*.7*smoothstep(.50,.60,lace));
	float wet=smoothstep(.10,.55,bed)*UV2.y*gain;
	foam*=.86*wet;
	vec3 white=vec3(.34,.42,.52)*(.75+.5*lace)+star_ink*.10*lit;
	float dark=trough*.46*wet;
	ALBEDO=add*wet*(1.-foam*.6)+white*foam;
	ALPHA=clamp(foam+dark*(1.-foam),0.,1.);
}"""
const STILLS=[1.2,2.4,4.4,6.,8.4,11.4,13.,15.8,18.,20.6,23.4,25.4,28.,31.]
static func run(c):
	var bay=S.stage_shore(c,c.g.BASE)
	var sea:Vector2=bay.sea
	var side:Vector2=bay.side
	Home.clear(c,bay.p,15.)
	c.clear(bay.berth+sea*8.,12.,false)
	c.light("wet_night",0,{"night":.60,"sunset":.22,"rain":.86,"exposure":1.04})
	c.music("mu_open_cold",.68,1.)
	c.fill(1.)
	var at=func(x:float,y:float)->Vector2:return E.off(c,bay.berth,side,x,sea,y)
	# The rock stands on the side where there is nothing but sea behind it.
	var hand0=-1. if B.skyline(c,at.call(-6.,6.5),1.4,-side,2.,26.)<=B.skyline(c,at.call(6.,6.5),1.4,side,2.,26.) else 1.
	var rock:Vector2=at.call(6.2*hand0,6.4)
	S.skerry(c,rock,.4,1.5,.44,Color(.28,.275,.26))
	var small=c.actor("child",0,rock,{"face":-sea,"pose":"sit","cloth":Color(.80,.76,.66),"size":.186})
	small.lift=.42
	c.glow(rock+sea*.3,.5,Color(.62,.76,1.),1.2,2.4,.1)
	# The boat. Hull and oar lie deep before anybody sits in her.
	var b=c.boat(at.call(-1.2*hand0,20.),-sea,{"size":1.3,"sail":.62})
	for part in b.node.get_children():part.position.y-=.06
	var mother=c.actor("mother",0,b.p)
	c.board(mother,b,2,"kneel_low")
	mother.seat=Vector3(-1.,.222,.0)
	var kids=[]
	for i in 6:
		var k=c.actor("child",0,b.p,{"size":[.215,.2,.176,.205,.165,.185][i]})
		c.board(k,b,i,"bench")
		k.seat=Vector3([-.44,.08,.56][i/2],.10,.14*(1 if i%2 else -1))
		if i/2!=1:k.set_pose("sit",.0);k.snap_pose()
		kids.append(k)
	# Two lamps on the sand, one at each side of where she will land.
	c.poses["low"]={"la":Vector3(.2,-.95,.12),"lf":Vector3(-.3,-.62,.85),"ra":Vector3(.2,-.95,.12),"rf":Vector3(-.3,-.62,.85)}
	var joss=c.actor("brother",0,E.sand(c,bay,-1.3*hand0),{"face":sea,"pose":"low"})
	var bren=c.actor("elder",0,E.sand(c,bay,-2.7*hand0,.12),{"face":sea,"pose":"low"})
	# As wide as a head, no wider: the man behind the lamp has to stay a man.
	c.give(joss,.25).goal=.85
	c.give(bren,.24).goal=.85
	c.look([joss,bren],b)
	S.stars(c)
	waves(c,at.call(.0,15.),27.,[b.lamp,c.lamps[1],c.lamps[2]])
	c.hand(.5)
	# 1. A wall of rain, lightning, and one small sail running before it. The lens
	# comes down out of the sky to the height of the waves.
	var h=B.hands(c)
	E.voyage(c,b,at.call(-1.2*hand0,20.),at.call(-1.2*hand0,14.),8.)
	# Against the moon, as far as the coast allows: that is where the water shines.
	var way=E.clear_side(c,at.call(.0,17.),2.,B.sun_side(c))
	E.squall(c,h,at.call(.0,17.),way,[.9],4,1.1)
	var yaw=c.behind(way)
	c.focus(b,0,.03)
	await c.cam({"p":b,"h":.5,"yaw":yaw-.30,"pitch":30.,"d":27.,"fov":36,"side":.0,"rise":.14},{"yaw":yaw+.26,"pitch":7.,"d":16.5,"side":-.30,"rise":-.08},6.,"inout")
	# 2. Behind her stern. She touches every head; beyond the bow two lights.
	h=B.hands(c)
	E.voyage(c,b,at.call(-1.1*hand0,12.6),at.call(-.8*hand0,8.2),8.)
	yaw=c.behind(B.bear(c,at.call(-.9*hand0,10.),bay.edge))
	c.focus(b,0,.02)
	c.cam({"p":b,"h":.35,"yaw":yaw+.62*hand0,"pitch":12.,"d":8.6,"fov":34,"side":.38*hand0,"rise":-.10},{"yaw":yaw+.10*hand0,"pitch":21.,"d":10.2,"side":.38*hand0,"rise":-.16},5.6,"linear")
	c.say("o2_1")
	for i in 6:
		c.look(mother,kids[i])
		c.pose(mother,"comfort" if i%2 else "point",.35,.8)
		await c.wait(.82)
	c.look(mother,small)
	await c.wait(.4)
	# 3. Nobody says it. The lens lets the boat go and stays with the rock.
	h=B.hands(c)
	# Far out, with clear water between: they never come near enough to see him.
	# He lifts an arm all the same.
	E.voyage(c,b,at.call(-5.6*hand0,12.6),at.call(-7.4*hand0,8.4),7.)
	c.pose(mother,"stand",.0)
	c.look(mother,joss)
	c.look(small,b)
	S.ramp_value(c,2.6,func(k):
		if k>=1. and !c.dead:c.also(small,"wave",.8))
	var past=(-side*hand0).rotated(.0)
	E.squall(c,h,rock,past,[2.2],4,1.2)
	var mid=E.off(c,rock,side*hand0,-3.4,sea,.4)
	c.focus(small,0,.05)
	await c.cam(E.from_to(c,E.off(c,rock,side*hand0,6.4,sea,2.6),2.4,mid,.3,{"fov":33,"side":.05*hand0}),E.from_to(c,E.off(c,rock,side*hand0,7.6,sea,-.6),1.8,rock,.62,{"fov":33,"side":-.44*hand0,"rise":-.1}),5.,"inout")
	# 4. The bank, palms bent by the wind, and out of the dark comes a bow.
	h=B.hands(c)
	E.voyage(c,b,at.call(-.3*hand0,4.8),at.call(-.1*hand0,-.05),6.4,"out")
	var helpers=[]
	for i in 3:
		var a=c.actor(["villager","woman","villager"][i],0,E.off(c,bay.p,side,[-4.2,4.6,2.][i]*hand0,sea,[-1.2,-1.5,-2.2][i]),{"face":sea,"pose":"low"})
		c.give(a,.24).goal=.85
		helpers.append(a)
	S.stars(c,helpers)
	E.squall(c,h,bay.edge,sea,[],3,.8,hand0)
	var aim0=E.off(c,bay.edge,side,2.5*hand0,sea,1.6)
	var stands=[]
	for q in [Vector2(-2.6,-8.4),Vector2(-2.6,-7.6),Vector2(-1.2,-7.6),Vector2(-3.8,-7.6),Vector2(.4,-7.8),Vector2(-4.6,-6.8),Vector2(1.8,-7.4),Vector2(-2.6,-6.4)]:stands.append(E.off(c,bay.edge,side,q.x*hand0,sea,q.y))
	var stand=E.free_of_roofs(c,stands,aim0)
	# A roof at the lens is no foreground: it stays away for this scene.
	S.vacate(c,Vector2(1e4,1e4),stand+(aim0-stand)*.25+side*hand0*1.2,3.8)
	var a0=E.from_to(c,stand,1.35,aim0,.35,{"fov":34})
	var a1=E.from_to(c,E.off(c,stand,side*hand0,.4,sea,-.6),3.6,E.off(c,bay.edge,side,2.7*hand0,sea,1.2),.25,{"fov":34})
	B.foreground(c,"palm",.9*hand0,{"shot":a0,"dist":2.6,"angle":.86,"hands":h})
	c.focus(b,0,.04)
	c.cam(a0,a1,7.8,"inout")
	c.say("o2_2")
	await c.wait(1.2)
	for i in 3:c.walk(helpers[i],E.sand(c,bay,[-3.7,1.9,.9][i]*hand0,[.1,.12,.16][i]),i!=1)
	await c.wait(2.)
	c.walk(bren,E.sand(c,bay,-2.1*hand0,.08))
	await c.wait(4.6)
	# 5. Out on the water, looking home: six of them between the lamps, and behind them
	# roofs with a light in every door and no bed to spare. That is the order.
	h=B.hands(c)
	E.squall(c,h,bay.edge,-sea,[],2,1.,-hand0)
	var home:Vector2=B.bear(c,bay.edge,c.g.BASE)
	c.look(mother)
	# The helpers stand round the boat, not between the lens and the village.
	E.set_at(c,helpers[1],E.off(c,E.sand(c,bay,-4.7*hand0,.14),side,.0,sea,-.7),b,"low")
	E.set_at(c,helpers[2],E.off(c,E.sand(c,bay,-3.*hand0,.12),side,.0,sea,-.9),b,"low")
	c.pose(helpers[1],"raise",1.)
	c.face(bren,c.g.BASE)
	c.pose(bren,"point",1.)
	c.face(joss,b)
	c.pose(kids[4],"wave",1.)
	# Her whole body turns to the houses. In a boat the yaw counts from the bow.
	var out:Vector3=b.node.transform.basis.orthonormalized().transposed()*(c.w.spot(c.g.BASE)-mother.node.position)
	mother.goal_yaw=atan2(out.x,out.z)-PI*.5
	# She lies on the sand: the sail comes down. The boat keeps to one side, the middle
	# of the picture belongs to the village.
	preload("res://sailcloth.gd").show(b.sheet,.0)
	c.focus(b,0,.0)
	# The lens is past the rock: the seventh is not in this picture. Six, says the voice.
	# He sits beside the lens, and it would step back for him until he was in it.
	E.show([small],false)
	c.cam(E.from_to(c,E.off(c,bay.edge,side,3.1*hand0,sea,8.2),1.5,E.off(c,bay.edge,side,3.*hand0,sea,.2),1.,{"fov":34}),E.from_to(c,E.off(c,bay.edge,side,2.6*hand0,sea,9.2),5.,E.off(c,B.go(c,bay.edge,home,3.4),side,2.6*hand0,sea,.0),1.,{"fov":34}),9.2,"inout")
	await c.wait(.3)
	await c.task("v2a")
	await c.wait(1.)

# The skin of the sea, r metres to every side of a place on open water.
static func waves(c,mid:Vector2,r:float,lamps:Array):
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n=108
	var up:Vector3=c.w.up(mid)
	var b:Basis=c.w.frame(mid)
	for j in n+1:
		for i in n+1:
			var k=Vector2(i*2./n-1.,j*2./n-1.)
			var v:Vector3=(up*c.w.R+(b.x*k.x+b.z*k.y)*r).normalized()
			st.set_uv2(Vector2(c.w.altitude(c.w.coords(v)),1.-smoothstep(.72,.98,k.length())))
			st.add_vertex(v*c.w.R)
	for j in n:
		for i in n:
			var a=j*(n+1)+i
			for q in [a,a+1,a+n+2,a,a+n+2,a+n+1]:st.add_index(q)
	var o=MeshInstance3D.new()
	o.mesh=st.commit()
	o.extra_cull_margin=2.
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m=ShaderMaterial.new()
	m.shader=Shader.new()
	m.shader.code=SEA
	m.render_priority=-2
	m.set_shader_parameter("currents",c.w.sea_mat.get_shader_parameter("currents"))
	m.set_shader_parameter("wind",(b.x*.951+b.z*.308).normalized())
	m.set_shader_parameter("across",(b.z*.951-b.x*.308).normalized())
	o.material_override=m
	c.stage.add_child(o)
	S.drive(c,o,func():
		m.set_shader_parameter("clock",c.t)
		for key in ["tide_time","tide_num"]:
			var x=c.w.sea_mat.get_shader_parameter(key)
			if x!=null:m.set_shader_parameter(key,x)
		var star=c.w.sea_mat.get_shader_parameter("sunlight")
		if star is Vector3:m.set_shader_parameter("star",star.normalized())
		var row=[]
		for i in 4:
			var q=lamps[i] if i<lamps.size() else null
			var at0=q.get("now",q.get("at")) if q else null
			row.append(Vector4(at0.x,at0.y,at0.z,q.power) if at0 is Vector3 else Vector4.ZERO)
		m.set_shader_parameter("lamps",row))
	return m
