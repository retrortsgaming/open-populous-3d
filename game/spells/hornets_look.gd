extends "res://spells/b_look.gd"
# A dark living knot leaves the caster's hand, falls on the enemy,
# splits, wraps and thickens, then lifts away.
const SWARM=preload("res://spells/b_swarm.gdshader")
var bees
var haze
func tail():return 2.6
func build():
	total=9.
	var by=g.tribes.tribe(z.get("side",0)).leader if g.shared or !z.get("side",0) else null
	var from0:Vector2=by.p if by and by.hp>.0 and by.p.distance_to(z.p)<22. else z.p
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=s.quad
	mm.instance_count=560
	for i in mm.instance_count:mm.set_instance_transform(i,Transform3D.IDENTITY)
	bees=MultiMeshInstance3D.new()
	bees.multimesh=mm
	var m=s.material(SWARM)
	m.set_shader_parameter("field",w.tex)
	m.set_shader_parameter("source",from0)
	m.set_shader_parameter("anchor",z.p)
	m.set_shader_parameter("reach",3.8)
	bees.material_override=m
	own(s.holder(bees,z.p,24.))
	var parts=[]
	for i in 60:
		var t=.55+i*.075
		var k=i%3
		var f=t*(1.25+.22*k)+k*2.094
		var q=z.p+Vector2(cos(f),sin(f*1.31+k))*3.8*(.30+.26*sin(t*.9+k*1.7))*smoothstep(.5,1.5,t)
		parts.append(s.puff(s.at(q,.7),Vector3(r(-.3,.3),r(-.1,.2),r(-.3,.3)),.55,1.15,t-.12,.95,Color(.035,.026,.018,.30),.62,1.,.05))
	haze=own(s.cards(z.p,parts,s.SMOKE,null,10.))
func play(t):
	var left=5.6-t
	bees.material_override.set_shader_parameter("leave",smoothstep(.0,1.6,.9-left))
	bees.material_override.set_shader_parameter("gain",1.-smoothstep(-.3,1.1,-left))
	bees.visible=left>-1.2
