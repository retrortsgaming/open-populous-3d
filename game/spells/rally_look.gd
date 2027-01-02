extends "res://spells/b_look.gd"
# One drum beat of dust, a banner of light goes up, a warm wind runs
# out through the ranks. Everyone it reached kicks up dust.
const FLAG=preload("res://spells/b_flag.gdshader")
static var cloth
var flag
var pole
var glow
var soil
func tail():return 26.
func build():
	total=30.
	if !cloth:cloth=s.sheet(22,8)
	soil=own(s.ground(z.p,5,z.r*1.08))
	flag=MeshInstance3D.new()
	flag.mesh=cloth
	flag.material_override=s.material(FLAG)
	flag.material_override.set_shader_parameter("foam_map",s.tex.b_foam)
	flag.material_override.set_shader_parameter("red",z.side==1)
	own(s.placed(flag,z.p))
	pole=MeshInstance3D.new()
	var stick=CylinderMesh.new()
	stick.top_radius=.03
	stick.bottom_radius=.045
	stick.height=3.2
	stick.radial_segments=6
	pole.mesh=stick
	var wood=StandardMaterial3D.new()
	wood.albedo_color=Color(.30,.18,.09)
	wood.emission_enabled=true
	wood.emission=Color(.9,.45,.12)
	wood.emission_energy_multiplier=.5
	pole.material_override=preload("res://land_coat.gd").over(wood)
	own(s.placed(pole,z.p),false)
	var dust=[]
	var motes=[]
	for i in 34:
		var d=Vector2.from_angle(i*TAU/34.+r(-.08,.08))
		dust.append(s.puff(s.at(z.p+d*.5,.1),Vector3(d.x*r(6.,9.6),r(.1,.5),d.y*r(6.,9.6)),.3,r(1.,1.6),r(.02,.12),r(1.,1.7),Color(.36,.27,.155,.52),r(.45,.7),1.75,.12))
	for u in g.units:
		if u.ship or u.team!=z.side or u.rally<=.0 or u.p.distance_to(z.p)>z.r:continue
		if dust.size()>74:break
		var reached=.10+u.p.distance_to(z.p)*.10
		dust.append(s.puff(s.at(u.p,.06),Vector3(r(-.6,.6),r(.4,.9),r(-.6,.6)),.18,r(.6,.9),reached,r(.7,1.2),Color(.36,.27,.155,.55),.6,2.,.2))
		for j in 5:motes.append(s.spark(s.at(u.p+Vector2.from_angle(r(.0,TAU))*.2,r(.05,.4)),Vector3(r(-.1,.1),r(.9,1.7),r(-.1,.1)),r(.018,.03),reached+r(.0,.5),r(.8,1.3),Color(1.,.72,.25,.9),2.1,.0,.6,.5,.4))
	for i in 60:
		var d=Vector2.from_angle(r(.0,TAU))*r(.1,1.6)
		motes.append(s.spark(s.at(z.p,r(.4,2.4)),Vector3(d.x,r(.6,3.),d.y),r(.016,.034),r(.1,1.3),r(.7,1.5),Color(1.,.70,.24,.9),2.4,.6,.7,.6,.5))
	var kick=own(s.cards(z.p,dust,s.SMOKE,null,12.))
	kick.material_override.set_shader_parameter("soft",.8)
	own(s.cards(z.p,motes,s.SPARK,null,12.))
	glow=own(s.lamp(z.p,2.2,Color("ffbf5c"),8.),false)
func play(t):
	var stay=smoothstep(.0,.25,t)*(1.-smoothstep(2.1,2.9,t))
	flag.visible=stay>.003
	pole.visible=stay>.003
	if flag.visible:
		var up=w.up(z.p)
		var right=(g.cam.global_basis.x).slide(up).normalized()
		var b=Basis(right,up,right.cross(up))
		flag.global_transform=Transform3D(b,w.spot(z.p))
		flag.material_override.set_shader_parameter("gain",stay)
		pole.global_transform=Transform3D(b.scaled_local(Vector3(1.,maxf(.01,smoothstep(.0,.34,t)*minf(1.,stay*1.6)),1.)),w.spot(z.p,1.58*smoothstep(.0,.34,t)*minf(1.,stay*1.6)))
	glow.light_energy=g.fx.test_gain*stay*(3.2+4.*exp(-t*5.))
	soil.material_override.set_shader_parameter("gain",1.-smoothstep(total-12.,total,t))
