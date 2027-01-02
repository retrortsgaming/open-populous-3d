extends "res://spells/b_look.gd"
# The light goes, a storm shelf grows out of the sky and walks along
# the line. Rain hangs under it, six strokes fall from inside it.
const RAIN=preload("res://spells/b_rain.gdshader")
const SHAFT=preload("res://spells/b_shaft.gdshader")
const TOP=7.5     # metres from the ground to the cloud
const SLOPE=3.    # a hill on its way may be so much higher before the whole cloud hangs higher
static var tube
var cloud
var rain
var shafts
var soil
var lamp0
var hits=[]
var flash_at=Vector3.ZERO
var base=.0       # the height the cloud is measured from, the same for its whole way

# No hill on its way cuts into the cloud: then all of it, rain and strokes too, starts higher.
func footing()->float:
	var low=maxf(.0,w.altitude(z.start))
	var side=z.dir.orthogonal()
	for i in 9:
		for j in [-4.,-2.,0.,2.,4.]:low=maxf(low,w.altitude(z.start+z.dir*(z.life*1.58*i/8.)+side*j)-SLOPE)
	return low

func tail():return 22.

func build():
	total=36.
	if !tube:tube=s.sheet(40,6,2)
	var start0:Vector2=z.start
	base=footing()
	var parts=[]
	var ink=[Color(.055,.062,.085),Color(.10,.112,.145),Color(.19,.21,.25)]
	# The smoke shader takes the blue out of moonlight. A storm keeps its own.
	var moon=clampf(g.climate.state.x,.0,1.)
	for i in 3:ink[i]=Color(ink[i].r*lerpf(1.,.92,moon),ink[i].g*lerpf(1.,1.02,moon),ink[i].b*lerpf(1.,1.75,moon))
	# A broad anvil above, a darker shelf below, a wall cloud in the middle.
	for i in 38:
		var layer=0 if i<17 else (1 if i<30 else 2)
		var d=sqrt((i%17+.5)/17.)*[5.6,7.2,6.4][layer]
		var a=i*2.39996+r(-.2,.2)
		var h=[TOP+r(-.25,.5),TOP+1.5+r(-.4,.9),TOP+3.2+r(-.3,1.5)][layer]
		if layer==0 and d<2.4:h-=r(.35,1.1)
		h+=d*.02*(-1. if layer==0 else 1.)
		var q=start0+Vector2.from_angle(a)*d
		var tone=ink[layer]
		var birth=-.15+d*.075+r(.0,.35)
		parts.append(s.puff(Vector3(q.x,base+h,q.y),Vector3(r(-.1,.1),.0,r(-.1,.1)),r(2.5,3.1),r(3.7,4.9)*(1. if layer else .86),birth,z.life-birth+1.5+r(.0,.7),Color(tone,.93),r(.06,.30),1.,.03,.0,r(-.035,.035)))
	for i in 8:
		var a=i*TAU/8.+r(-.2,.2)
		var q=start0+Vector2.from_angle(a)*r(3.,6.4)
		parts.append(s.puff(Vector3(q.x,base+TOP-r(.5,1.2),q.y),Vector3.ZERO,r(.5,.8),r(1.5,2.3),.5+r(.0,3.8),r(1.6,2.8),Color(.10,.115,.15,.6),r(.6,.9),1.,-.10))
	# The middle of the shelf stays closed: here the strokes come out.
	for i in 5:
		var q=start0+Vector2.from_angle(i*TAU/5.+.4)*(.25 if i==0 else 1.45)
		parts.append(s.puff(Vector3(q.x,base+TOP+.75+.22*(i%3),q.y),Vector3.ZERO,2.7,4.5,.05+.06*i,z.life+1.8,Color(ink[1 if i%2 else 0],.93),.08+.04*i,1.,.03,.0,.02*(1 if i%2 else -1)))
	cloud=own(s.cards(start0,parts,s.SMOKE,null,32.))
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=s.quad
	mm.instance_count=520
	for i in mm.instance_count:mm.set_instance_transform(i,Transform3D.IDENTITY)
	rain=MultiMeshInstance3D.new()
	rain.multimesh=mm
	rain.material_override=s.material(RAIN)
	own(s.holder(rain,start0,26.))
	shafts=MeshInstance3D.new()
	shafts.mesh=tube
	shafts.material_override=s.material(SHAFT)
	shafts.material_override.set_shader_parameter("foam_map",s.tex.b_foam)
	own(s.holder(shafts,start0,26.))
	for o in [rain,shafts]:
		o.material_override.set_shader_parameter("field",w.tex)
		o.material_override.set_shader_parameter("reach",5.6)
	soil=own(s.ground(start0+z.dir*(z.life*.79),0,9.8))
	lamp0=own(s.lamp(start0,2.,Color("b9ccff"),11.),false)

func pulse(_n,p,h):
	var t=g.elapsed-t0
	var c=z.p+Vector2.from_angle(_n*2.4+1.)*(.6+.5*(_n%3))
	var a=w.up(c)*(w.R+base+TOP+.9)
	var b=w.spot(p,h)
	var o=own(s.bolt(p,a,b,[.17,.12,.21,.14,.18,.25][_n%6],[5,8,3,7,4,9][_n%6]),false)
	hits.append([o,t,p])
	flash_at=a
	lamp0.position=w.spot(p,1.7)
	var burst=[]
	var dust=[]
	for i in 34:
		var d=Vector2.from_angle(r(.0,TAU))*r(.4,4.4)
		burst.append(s.spark(s.at(p,.12+h*.5),Vector3(d.x,r(1.2,6.),d.y),r(.016,.04),t,r(.35,1.),Color(.72,.82,1.,1.),r(2.,4.),9.,.8,1.,.3))
	for i in 9:
		var d=Vector2.from_angle(i*.7+r(-.2,.2))
		dust.append(s.puff(s.at(p+d*.25,.12),Vector3(d.x*r(1.2,2.8),r(.4,2.4),d.y*r(1.2,2.8)),.25,r(.9,1.6),t+.02,r(.8,1.7),Color(.20,.17,.14,.62),.55,2.4,.35))
	own(s.cards(p,burst,s.SPARK,null,8.))
	own(s.cards(p,dust,s.SMOKE,null,8.))

func play(t):
	var power=smoothstep(.0,.9,t)*(1.-smoothstep(z.life-1.1,z.life+.5,t))
	var move=z.dir*1.58*minf(t,z.life)
	var here=z.start+move
	var flash=.0
	for a in hits:
		var k=t-a[1]
		var f=exp(-k*9.)+.75*exp(-absf(k-.11)*30.)+.4*exp(-absf(k-.21)*34.)
		a[0].visible=k<.55
		if a[0].visible:a[0].material_override.set_shader_parameter("flash",minf(1.4,f))
		if k<.9:flash=maxf(flash,f)
	var m=cloud.material_override
	cloud.visible=t<z.life+3.
	m.set_shader_parameter("pivot",z.start)
	m.set_shader_parameter("whirl",.085)
	# Particle paths already run on the clock, so the whole storm slides.
	m.set_shader_parameter("drift",z.dir*1.58)
	m.set_shader_parameter("sunlit",.55)
	m.set_shader_parameter("soft",s.tune("shelf",.45))
	m.set_shader_parameter("lamp_a",Vector4(flash_at.x,flash_at.y,flash_at.z,3.6))
	m.set_shader_parameter("ink_a",Vector3(1.5,1.7,2.3)*flash*1.5)
	var up=w.up(here)
	var glow=up*(w.R+base+TOP+2.2)+w.frame(here).x*2.6*sin(t*1.7)
	m.set_shader_parameter("lamp_b",Vector4(glow.x,glow.y,glow.z,2.6))
	var deep=pow(maxf(.0,sin(t*5.3)*sin(t*8.1+1.)),4.)
	m.set_shader_parameter("ink_b",Vector3(.8,.95,1.5)*deep*2.6*power)
	for o in [rain,shafts]:
		o.visible=power>.004
		o.material_override.set_shader_parameter("anchor",here)
		# The shaders measure from the ground below the cloud, which goes up and down.
		o.material_override.set_shader_parameter("top",base-maxf(.0,w.altitude(here))+TOP-(1.1 if o==rain else .2))
		o.material_override.set_shader_parameter("gain",power*smoothstep(.25,1.1,t))
		o.material_override.set_shader_parameter("flash",flash*.35)
	soil.material_override.set_shader_parameter("mood",power)
	soil.material_override.set_shader_parameter("storm_at",Vector3(here.x,here.y,z.r))
	soil.material_override.set_shader_parameter("gain",1.-smoothstep(total-16.,total-2.,t))
	lamp0.light_energy=g.fx.test_gain*flash*7.5
	dark=.58*power
	cloudy=.92*power
