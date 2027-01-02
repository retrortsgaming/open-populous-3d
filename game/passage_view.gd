extends Node3D

# The light of a fallen Navigator and the shape she is given back. Pure
# function of the simulation clock, so a loaded match shows the same moment.
const RETURN=14.
const TAIL=15
const HEARTS=[Color("6fbcff"),Color("ff6a3c"),Color("5fe08a"),Color("ffc94f")]
var g
var w
var o
var parts=[{},{},{},{}]
var vows

func _init(game,owner_ref,vigil_view):
	g=game
	o=owner_ref
	w=g.world
	vows=vigil_view
	name="Passage"

func reset():
	for v in parts:
		for key in v:
			if v[key] is Node and is_instance_valid(v[key]):v[key].queue_free()
	parts=[{},{},{},{}]

func _build(side,row):
	var v={}
	var tone=HEARTS[side]
	v.root=Node3D.new()
	add_child(v.root)
	v.heart=g.fx.flame(v.root,Color("ffe2a0"),.8,.8,1.)
	v.glow=g.fx.flame(v.root,tone,2.5,2.5,.8)
	v.lamp=g.fx.radiance(v.root,tone,7.,.0,.0,1.2)
	v.tail=[]
	for i in TAIL:v.tail.append(g.fx.flame(v.root,tone.lerp(Color("fff1cf"),.35),1.,1.,.0))
	v.took=g.fx.flame(v.root,HEARTS[1-side if side<2 else 0],1.3,1.3,.0)
	v.ring=g.marks.create(self,3.4,1)
	v.ring.material_override=vows.ring_mat
	v.ring.position=w.spot(row.home)
	v.ring.visible=true
	v.door=Node3D.new()
	add_child(v.door)
	v.door.transform=Transform3D(w.frame(row.home),w.spot(row.home))
	v.beam=MeshInstance3D.new()
	v.beam.mesh=vows.card
	v.beam.material_override=vows.beam_mat
	v.beam.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	v.beam.custom_aabb=AABB(Vector3(-3,-1,-3),Vector3(6,26,6))
	v.door.add_child(v.beam)
	v.doorlamp=g.fx.radiance(v.door,tone,6.4,1.1,.0,1.2)
	v.shell=g.fx.flame(v.door,tone,3.,3.8,.0)
	v.shell.position.y=.55
	v.at=row.at
	parts[side]=v
	return v

func _drop(side):
	var v=parts[side]
	for key in ["root","ring","door"]:
		if v.has(key) and is_instance_valid(v[key]):v[key].queue_free()
	parts[side]={}

# Seconds since she fell to a point in the world.
func path(row,t):
	var from=w.up(row.p)
	var to=w.up(row.home)
	var base=w.altitude(row.p)
	if t<2.2:
		var k=t/2.2
		var lift=.35+3.1*k*k*(3.-2.*k)
		var f=w.frame(row.p)
		return w.spot(row.p,lift)+f*Vector3(cos(t*3.1),0,sin(t*3.1))*.42*sin(PI*k)
	var span=from.angle_to(to)*w.R
	if t<8.8:
		var k=(t-2.2)/6.6
		k=k*k*(3.-2.*k)
		var dir=from.slerp(to,k) if span>.05 else to
		var peak=minf(8.5,1.4+span*.13)
		var level=lerpf(base+3.45,w.altitude(row.home)+3.1,k)
		var sway=dir.cross(from.cross(to).normalized() if span>.05 else Vector3.RIGHT)
		return dir*(w.R+maxf(level,1.2)+sin(PI*k)*peak)+from.cross(to).normalized()*sin(t*1.7)*.7*sin(PI*k)
	var k=clampf((t-8.8)/5.2,.0,1.)
	var turn=k*k*17.+1.2
	var wide=lerpf(.0,2.5,smoothstep(.0,.16,k))*(1.-smoothstep(.55,1.,k))
	var tall=lerpf(3.1,1.7,smoothstep(.0,.8,k))-1.35*smoothstep(.86,1.,k)
	var f=w.frame(row.home)
	return w.spot(row.home,tall)+f*Vector3(cos(turn),0,sin(turn))*wide

func render(_dt):
	var now=g.tick_count*.025+(minf(.025,g.step_bank) if g.state=="play" else .0)
	for side in o.passage.rows.size():
		var row=o.passage.rows[side]
		if row.is_empty():
			if !parts[side].is_empty():
				_whole(side)
				_drop(side)
			continue
		var v=parts[side]
		if v.is_empty() or v.at!=row.at:
			if !v.is_empty():_drop(side)
			v=_build(side,row)
		var t=now-row.at*.025
		if g.testing:t=maxf(t,RETURN)
		var c=HEARTS[side].srgb_to_linear()
		var back=now-row.back*.025 if row.back>=0 else -1.
		v.root.visible=back<.0
		if back<.0:
			var flight=minf(t,RETURN-.02)
			var pos=path(row,flight)
			v.heart.position=pos
			v.glow.position=pos
			v.lamp.position=pos
			var born=smoothstep(.0,.7,t)
			var pulse=1.+.14*sin(t*8.)
			v.heart.scale=Vector3.ONE*.66*born*pulse
			v.glow.scale=Vector3.ONE*(1.55+1.6*exp(-1.4*t))*born
			v.lamp.light_energy=g.fx.test_gain*3.4*born
			for i in TAIL:
				var node=v.tail[i]
				var back_t=flight-.075*(i+1)*(1.+.045*i)
				if back_t<.05:
					node.visible=false
					continue
				node.visible=true
				node.position=path(row,back_t)
				var part=1.-float(i)/TAIL
				node.scale=Vector3.ONE*(.18+.95*part)
				node.set_instance_shader_parameter("glaze",Vector4(c.r,c.g,c.b,.55*part*part))
			var stolen=row.took>=1. and t>1.2 and t<5.4
			v.took.visible=stolen
			if stolen:
				var k=(t-1.2)/4.2
				k=k*k*(3.-2.*k)
				var a=w.up(row.p)
				var b=w.up((g.RED if !side else g.BASE) if !g.shared else g.world.homes[(side+1)%g.tribes.n])
				v.took.position=a.slerp(b,k)*(w.R+1.6+4.6*sin(PI*k))
				v.took.scale=Vector3.ONE*(1.3+.25*sin(t*11.))
				var r=HEARTS[1-side if side<2 else 0].srgb_to_linear()
				v.took.set_instance_shader_parameter("glaze",Vector4(r.r,r.g,r.b,.9*smoothstep(.0,.12,k)*(1.-smoothstep(.93,1.,k))))
		var near=clampf((t-5.)/9.,.0,1.) if back<.0 else 1.
		var leave=1. if back<.0 else 1.-smoothstep(.7,1.7,back)
		v.ring.visible=near>.0 and leave>.0
		v.ring.set_instance_shader_parameter("paint",Vector4(c.r,c.g,c.b,smoothstep(.0,.12,near)*leave))
		v.ring.set_instance_shader_parameter("state",Vector4(2.5,near,smoothstep(.0,.2,near),now))
		v.doorlamp.light_energy=g.fx.test_gain*(1.6*near*near*(1. if back<.0 else .0)+(4.8*exp(-2.4*back) if back>=.0 else .0))
		v.beam.visible=back>=.0
		v.shell.visible=back>=.0
		if back>=.0:
			v.beam.set_instance_shader_parameter("paint",Vector4(c.r,c.g,c.b,1.-.55*smoothstep(.18,.55,back)))
			v.beam.set_instance_shader_parameter("beam",Vector4(clampf(back/1.3,.0,1.),.35,19.,float(side)))
			v.shell.set_instance_shader_parameter("glaze",Vector4(c.r,c.g,c.b,.62*exp(-3.6*back)))
			var hero=_hero(side)
			if hero:hero.model.scale=Vector3.ONE*.46*(.06+.94*smoothstep(.0,.62,back))

func _hero(side):
	if g.shared:return g.tribes.list[side].leader if g.tribes.list[side].respawn<=.0 else null
	if !side:return g.leader if g.leader and g.leader.hp>.0 else null
	return g.by_id(g.tide.rival.s.hero) if g.tide and g.tide.rival else (g.twin.hero if g.get("twin") else null)

func _whole(side):
	var hero=_hero(side)
	if hero and !hero.home_phase and hero.hp>.0:hero.model.scale=Vector3.ONE*.46
