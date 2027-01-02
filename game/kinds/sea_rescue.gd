extends "res://kinds/base.gd"

# One small boat far out in the dark, and a lamp in it that blinks two and
# one. A skiff waits at the shore with Joss in it. Burning stones fall into
# the sea, each with a glow on the water two seconds before: turn away from
# it. Bring the skiff to her, then home to the two lamps. A skiff that sinks
# puts everyone ashore and another is there at once. Hers never sinks. If
# nobody steers, Joss does, in his own time.
# TASKS: site (whose shore), every (s between stones), blow (part of the hull).
# marks: port, berth, out0, out1 (her drift), stone (at = when it lands).
# flag = she is aboard. aux: hull, turn, still.
const NEAR=2.7
const WARN=2
const DRIFT=150
const DWELL=45

func enter():
	s().flag=false
	var beach=v.locate(task().site)
	var fleet=g.fleet
	fleet.deep.sync()
	var port=null
	for r in [9.,14.,20.,28.]:
		port=fleet.deep.shore(beach,r,null,false,beach,fleet.nearby_ports())
		if port!=null and _far(port.sea).size()>1:break
	if port==null:port={"land":w.nearest(beach,8),"sea":beach}
	s().marks.append({"id":"port","p":port.land,"at":0,"done":0})
	s().marks.append({"id":"berth","p":port.sea,"at":0,"done":0})
	var out=_far(port.sea)
	s().marks.append({"id":"out0","p":out[0] if out.size() else port.sea,"at":0,"done":0})
	s().marks.append({"id":"out1","p":out[1] if out.size()>1 else port.sea,"at":0,"done":0})
	v.valley.brothers(port.land)
	v.valley.send_on()
	_launch()

func mark(id):
	for m in s().marks:
		if m.id==id:return m
	return {"id":id,"p":site(),"at":0,"done":0}

# Two places on open water, well out, the second further down the current.
func _far(sea):
	var deep=g.fleet.deep
	var spots=[]
	for i in 40:
		for r in [34.,30.,26.,22.,18.]:
			var q=((sea+Vector2.from_angle(TAU*i/40.)*r)*2.).round()*.5
			if absf(q.x)>w.span*.5-9. or absf(q.y)>w.span*.25-11. or !deep.open(q):continue
			var clear=true
			for a in 8:clear=clear and w.altitude(q+Vector2.from_angle(TAU*a/8.)*4.5)<-.05
			if !clear:continue
			var road=deep.route(sea,q)
			if road.is_empty():continue
			var far=sea.distance_to(road[0])
			for j in range(1,road.size()):far+=road[j-1].distance_to(road[j])
			if far>58.:continue
			spots.append([minf(far,46.)+q.distance_to(site())*.2,q])
	if spots.is_empty():return []
	spots.sort_custom(func(a,b):return a[0]>b[0])
	var first=spots[0][1]
	for row in spots:
		var d=row[1].distance_to(first)
		if d>5. and d<13. and !deep.route(first,row[1]).is_empty():return [row[1],first]
	return [first,first]

func hull():
	var c=g.fleet.get_craft(aux("hull")) if aux("hull")>0 else null
	return c if c and c.hp>0. else null

func _launch():
	var c=g.fleet.insert("skiff",mark("berth").p,0)
	c.dock=mark("port").p
	c.heading=g.fleet.dock_angle(c)
	g.fleet.art.create(c,true)
	s().aux.hull=c.id
	s().aux.still=s().clock
	g.mixbus.spot("launchboat",c.p,.5,.5,c.id)
	v.trace(["the skiff",c.id,c.p,mark("out0").p,mark("out1").p])

func lamps():return mark("port").p
func her(clock=-1.):
	var t=(float(s().clock) if clock<0. else clock)-s().phase_at
	return mark("out0").p.lerp(mark("out1").p,smoothstep(0.,1.,clampf(t/(DRIFT*HZ),0.,1.)))

func seated(u):return u!=null and u.ship>0

func step():
	var c=hull()
	var b=v.valley.joss()
	var a=v.valley.tam()
	if !c:
		if s().clock-aux("lost")>8*HZ:_launch()
		return
	_stones(c)
	if s().clock%8:return
	v.valley.go(a,lamps()+lamps().direction_to(mark("berth").p).orthogonal()*1.2,1.)
	if b and !seated(b) and !s().flag and !b.transport and b.debark<=.0 and c.dock!=null and c.phase in ["idle","boarding"] and g.fleet.available(c)>0:
		if b.p.distance_to(c.dock)>14.:
			b.p=w.nearest(c.dock,4)
			v.valley.stand(b)
			g.place_unit(b)
		g.fleet.request(c,[b],true)
	# She is aboard and he has landed somewhere else, at home perhaps: he walks
	# the rest of the way, and where no road leads he comes round with the tide.
	if s().flag and b and !seated(b) and b.debark<=.0 and !b.transport:_walk_in(b)
	if !s().flag:
		if c.p.distance_to(her())<NEAR and seated(b):_aboard(c)
	# Nobody at the helm: he takes it.
	if c.phase=="moving":s().aux.still=s().clock
	elif s().clock-aux("still")>(12 if s().flag else DWELL)*HZ and seated(b) and c.waiting.is_empty() and w.edits.is_empty():
		s().aux.still=s().clock
		v.trace(["he steers himself",s().flag])
		g.fleet.navigate(c,lamps() if s().flag else her(),false)

func _walk_in(b):
	if b.p.distance_to(lamps())<6.:return
	if w.reachable(b.p,lamps()):
		v.valley.go(b,lamps(),1.)
		return
	var at=w.nearest(lamps(),4)
	if at==null:return
	b.p=at
	v.valley.stand(b)
	g.place_unit(b)

func _aboard(c):
	s().flag=true
	s().aux.found=s().clock
	s().aux.still=s().clock
	c.route=PackedVector2Array()
	c.index=0
	c.phase="idle"
	c.velocity=0.
	c.target=null
	c.queued=null
	c.loading=null
	g.fx.ritual(c.p,4,2.2)
	v.tale.event("aboard")
	if v.tale.live():
		var scene=v.tale.Rows.MID.get("v10s:aboard","")
		if v.page()=="v10s" and scene!="":
			s().scene=scene
			v.checkpoint()

# --- burning stones --------------------------------------------------------------

func every():return int(task().get("every",6))
func _stones(c):
	var t=s().clock-s().phase_at
	var stone=null
	for m in s().marks:
		if m.id=="stone":stone=m
	if stone and stone.done==0 and s().clock>=stone.at:
		stone.done=s().clock
		if c.p.distance_to(stone.p)<1.75:_hit(c)
	# None while she is being lifted over, and none at the beach.
	if t%(every()*HZ)!=HZ or t<8*HZ or c.dock!=null or c.p.distance_to(lamps())<7. or s().clock-aux("found",-9999)<6*HZ:return
	var n=t/(every()*HZ)
	# It falls where the skiff would be if she kept her course.
	var ahead=c.p
	var left0=c.velocity*WARN
	for i in range(c.index,c.route.size()):
		var d=ahead.distance_to(c.route[i])
		if d>=left0:
			ahead=ahead.move_toward(c.route[i],left0)
			break
		left0-=d
		ahead=c.route[i]
	var miss=Vector2.from_angle(n*2.39996+g.map_seed%97)*(.5 if n%3==0 else 2.6)
	if !stone:
		stone={"id":"stone","p":ahead,"at":0,"done":0}
		s().marks.append(stone)
	stone.p=ahead+miss
	stone.at=s().clock+WARN*HZ
	stone.done=0
	g.add_flight({"kind":"rock","q":stone.p,"h":.05,"age":-(WARN-1.18),"duration":1.18})
	v.tale.event("stone1")

func _hit(c):
	var blow=c.max*float(task().get("blow",.3334))
	g.shake.hit("splash",c.p)
	s().lost+=1
	if c.hp-blow>1.:
		g.fleet.damage(c,blow)
		return
	# She goes down slowly enough. Everyone is in the water, then on the sand.
	for id in c.passengers.duplicate():
		var u=g.by_id(id)
		if u:g.fleet.ashore(c,u,w.nearest(lamps()+Vector2.from_angle(id*2.4)*1.6,5),null,true)
	g.fleet.damage(c,99999.)
	s().aux.hull=0
	s().aux.lost=s().clock
	v.trace(["the skiff went down"])
	g.inform("Everyone swam ashore. Another skiff is coming round.",4.5)

func done():
	if !s().flag:return false
	var c=hull()
	var b=v.valley.joss()
	if !b or b.ship or b.debark>.0:return false
	return b.p.distance_to(lamps())<8.

func leave():
	var u=v.valley.fresh(lamps()+Vector2(.8,.4),-1,"child")
	if u:
		u.front=1
		v.valley.stand(u)
	v.valley.send_on()
	var c=hull()
	if c:g.fleet.unpick(c)

func target():
	var c=hull()
	if s().flag:return lamps()
	if c and !c.waiting.is_empty() and c.passengers.is_empty():return lamps()
	return her()
func working():
	var c=hull()
	return c!=null and c.phase in ["moving","unloading"]
func progress():
	var c=hull()
	if !c:return "Another skiff is coming"
	if s().flag:return "Home, by the two lamps"
	if c.phase=="moving":return "%d m to her lamp"%roundi(c.p.distance_to(her())*3.)
	return "Joss is in the skiff" if seated(v.valley.joss()) else "Joss is getting in"
func ratio():
	var all0=maxf(1.,mark("berth").p.distance_to(her()))
	var c=hull()
	var d=c.p.distance_to(her()) if c else all0
	if s().flag:return .5+.5*clampf(1.-(c.p.distance_to(lamps())/all0 if c else 1.),0.,1.)
	return .5*clampf(1.-d/all0,0.,1.)
func hint():
	if s().flag:return "Click the skiff, then right-click the beach between the two lamps."
	var c=hull()
	return "Click the skiff, then right-click the small lamp out at sea." if c and c.phase!="moving" else "A glow on the water means a stone is coming down there. Steer round it."
func banner():
	for m in s().marks:
		if m.id=="stone" and m.done==0:return "Stone!"
	return ""
func calls():
	var c=hull()
	return [{"p":c.p,"h":1.9}] if c and c.phase=="idle" and seated(v.valley.joss()) else []

# --- pictures --------------------------------------------------------------------

var boat
var lamp
var pair=[]
var ring
func wake():
	if !v.valley.paints():return
	boat=Node3D.new()
	boat.name="PimsBoat"
	g.board.add_child(boat)
	var art=g.climate.draw_asset("skiff",Vector2.ZERO,1.,.0,false,.098)
	art.reparent(boat,false)
	art.transform=Transform3D(Basis.IDENTITY.scaled(Vector3(1.3,1.15,1.7)),Vector3.ZERO)
	preload("res://sailcloth.gd").show(art.get_child(0),.0)
	nodes.append(boat)
	lamp=_lamp(6.5,.15,3.4)
	for i in 2:pair.append(_lamp(4.6,.11,1.5))
	ring=MeshInstance3D.new()
	var disc=PlaneMesh.new()
	disc.size=Vector2(4.4,4.4)
	ring.mesh=disc
	var mat=ShaderMaterial.new()
	mat.shader=preload("res://stone_glow.gdshader")
	ring.material_override=mat
	ring.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.board.add_child(ring)
	nodes.append(ring)

func _lamp(reach,size,halo):
	var node=v.valley.lamp(size,reach,halo)
	nodes.append(node)
	return node

# Two, and then one a little late.
static func blink(t):
	var k=fposmod(t,5.2)
	var on=0.
	for at in [0.,.75,2.3]:on=maxf(on,smoothstep(0.,.09,k-at)*(1.-smoothstep(.34,.52,k-at)))
	return on

func render(_dt):
	if !boat:return
	var now=float(s().clock)+minf(1.,g.step_bank/.025)
	var p=her(now)
	var way=mark("out1").p-mark("out0").p
	boat.visible=!s().flag or now-aux("found")<14*HZ
	var basis=w.frame(p)
	basis=basis.rotated(basis.y,-(way.angle() if way.length()>.1 else .3)+.16*sin(g.elapsed*.31))
	var wave=g.water.hull(p,basis,1.3,g.elapsed)
	boat.transform=Transform3D(wave.basis,wave.origin)
	lamp.visible=!s().flag
	var on=.12+.88*blink(g.elapsed)
	# In her bow, clear of the sail from every side.
	lamp.transform=Transform3D(w.frame(p),wave.origin+wave.basis.x.normalized()*1.02+w.up(p)*.8)
	lamp.get_child(0).light_energy=5.2*on
	lamp.get_child(1).scale=Vector3.ONE*(.45+.75*on)
	lamp.get_child(2).material_override.albedo_color=Color(1.,1.,1.)*(.04+1.1*on)
	lamp.get_child(2).scale=Vector3.ONE*(.6+.4*on)
	# The two on the shore are lit from the first moment. He doesn't put them out.
	var side=lamps().direction_to(mark("berth").p).orthogonal()
	for i in 2:
		var q=lamps()+side*(.75*(2*i-1))
		pair[i].transform=Transform3D(w.frame(q),w.up(q)*(w.R+maxf(0.,w.altitude(q))+1.05))
		pair[i].get_child(0).light_energy=(2.6 if s().flag else 1.7)*(.93+.07*sin(g.elapsed*8.3+i*2.))
	var stone=null
	for m in s().marks:
		if m.id=="stone":stone=m
	ring.visible=stone!=null and stone.done==0 and now<stone.at
	if ring.visible:
		var k=clampf(1.-(stone.at-now)/(WARN*HZ),0.,1.)
		ring.transform=Transform3D(w.frame(stone.p),w.up(stone.p)*(w.R+.12))
		ring.material_override.set_shader_parameter("k",k)
