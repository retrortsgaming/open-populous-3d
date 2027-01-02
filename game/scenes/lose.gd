extends RefCounted
# Nobody is told that they lost. The lens comes down the smoke to one ember that is
# still warm. In a mission somebody runs back for the lamp, elsewhere the sea carries off a
# last light. They get up, and walk along the beach into the first light, because one of them
# is glowing, and she says so.
# Four shots, eighteen seconds, no more: whoever lost wants to try again.
# down the smoke / the run or the light on the water / they get up / the beach.
const S=preload("res://stagecraft.gd")
const H=preload("res://stage_home.gd")
const B=preload("res://stagecraft_b.gd")
const World=preload("res://broll.gd")
const STILLS=[1.,2.6,4.6,5.6,7.2,8.7,9.8,12.,13.,15.,17.]
static func run(c):
	var g=c.g
	var story=g.stage_index>=0
	var p=c.meadow(g.BASE+Vector2(1.6,1.6),2.,11.)
	H.clear(c,p,9.)
	c.light("wet_night",0,{"night":.84,"rain":.0,"sunset":.16,"exposure":1.02})
	c.music("mu_lose",.8,.3)
	S.place(c,"amb_fire_small",.26)
	c.fill(.5)
	c.hand(.18)
	# The moon stands behind the smoke.
	var yaw=S.open_side(c,p,.6,c.behind(World.sun_side(c)),7.)
	var to=-S.into(yaw)
	var right=S.right_of(yaw)
	var away=-to
	var hearth=c.fire(p,1.)
	c.poses["ember"]={"la":Vector3(.13,-.66,.76),"lf":Vector3(-.26,.12,1.),"ra":Vector3(.13,-.66,.76),"rf":Vector3(-.26,.12,1.),"head":.14}
	c.poses["hold"]={"la":Vector3(.2,-.98,.08),"lf":Vector3(-.3,-.4,.9),"ra":Vector3(.2,-.98,.08),"rf":Vector3(-.3,-.4,.9),"head":.06}
	var ruins=[]
	for q in [[-2.7,3.9],[2.5,4.9]]:
		var at:Vector2=p+right*q[0]+away*q[1]
		for i in 12:
			if c.w.passable(at) and c.w.altitude(at)>.15:break
			at=at.lerp(p,.08)
		ruins.append(at)
	S.Ground.green(c,[[p-right*3.4+away*1.8,p+right*2.,1.2],[p+to*3.2,p+away*2.9,1.7]]+ruins.map(func(q):return [q,q,1.5]))
	for q in ruins:H.clear(c,q,2.6)
	homes(c,p,15.)
	H.tread(c,p,p,.5)
	# The lookouts too: one left its fire hanging in the sky without a tower.
	# On the long board one more burned behind the cliff.
	B.snuff(c,p,32. if g.expedition else 24.)
	# They only smoulder: the hearth is the warm point.
	wreck(c,ruins[0],yaw+.4,.3)
	wreck(c,ruins[1],yaw-.7,.18)
	for i in 2:S.smoke(c,ruins[i],[8.5,6.][i],[1.5,1.2][i],.34).set_shader_parameter("tint",Vector3(.33,.35,.44))
	var thread=S.smoke(c,p+away*.1,2.6,.3,.3)
	thread.set_shader_parameter("tint",Vector3(.33,.35,.44))
	c.glow(p+to*.12,.7,Color("ff7a30"),.16,2.4,.1)
	H.cold(c,hearth)
	var her=c.actor("navigator",0,p+right*.6+to*.12,{"face":p+to*.1,"pose":"kneel_low"})
	# They sit where they stopped, each turned a different way.
	var rest=[]
	for q in [[-1.5,1.3,"woman","sit"],[-2.05,1.7,"child","sit"],[1.95,1.5,"villager","sit"],[.95,2.5,"elder","sit"],[-.75,2.7,"villager","sit"]]:
		var one=c.actor(q[2],0,p+right*q[0]+away*q[1],{"face":(right*sin(q[0]*3.)+to*cos(q[1]*2.)).normalized(),"pose":"sit"})
		one.add_pose("look_down",.0)
		one.snap_pose()
		rest.append(one)
	# The third hook stood here all along, with nobody left to look at it. Its arm points to
	# where he comes from: with the post between them the lamp slid straight through the wood.
	var third=S.hook(c,p-right*1.7+to*.5,c.dir_yaw((-right+to*.25).normalized()),.82) if story else null
	var old=H.hang(c,third.tip,.36,false,third.get("grain",Vector3.ZERO)) if third else null
	H.easy(c)
	S.stars(c)
	c.look(her,p+to*.1)
	# The beach where they will walk, laid out before the first picture: the land and the
	# sea over it need about a second to arrive on the screen, and the sea jumped on camera.
	var bay=World.strand(c,{"near":g.BASE,"seed":0,"sign":-1.})
	S.Ground.beach(c,[[World.go(c,bay.p,bay.side,-4.),World.go(c,bay.p,bay.side,7.),2.6]])
	c.clear(bay.p,5.)
	# 1. From the moon in the smoke down to the one warm point.
	c.focus(null,0,.03)
	for q in [p+to*15.+right*3.6,p+to*10.+right*1.6]:World.open_way(c,q,q,away,7.,2.2)
	await c.cam(S.shot(c,p+to*15.+right*3.6,6.4,p+away*1.,2.9,{"fov":38}),S.shot(c,p+to*6.6-right*.9,2.,p,.35,{"fov":34}),4.1,"inout")
	var him=null
	if story:
		# 2. Somebody runs back for the lamp. The lens runs with him.
		var hung:Vector2=c.w.coords(third.tip)
		him=c.actor("brother",0,hung-right*4.1+away*.9,{"face":right,"cloth":Color(.34,.17,.035)})
		him.star=true
		# In full run at the cut, and right up under the hook: an arm's length away the
		# lamp had to fly over to him.
		him.going=1.7
		him.going_at=c.t
		c.walk(him,hung-right*.14,true,1.8)
		c.say("x_1")
		# No crown between him and a lens that runs along.
		for q in [hung-right*4.+to*7.4,hung-right*1.5+to*7.8,hung+right*1.1+to*8.]:World.open_way(c,q,q,away,5.6,2.4)
		c.cam(S.shot(c,hung-right*4.+to*7.4,1.5,hung-right*1.,.6,{"fov":34,"side":-.36}),S.shot(c,hung+right*1.1+to*8.,2.3,hung+right*.7,.5,{"fov":32,"side":-.36}),4.,"linear")
		c.focus(him,0,.04)
		await c.until(func():return !him.moving,3.)
		c.face(him,hung+right*.2)
		take_down(c,old,him)
		await c.wait(maxf(1.5,c.move.t0+4.-c.t))
	else:
		# 2. The sea has the boats. One lantern is still out there, and then it is not.
		# Still warm on the cut: a dark lantern on bright water looks like a barrel.
		drown(c,bay,2.1)
		S.place(c,"amb_shore_night",.7)
		c.sound("tide1",null,.8)
		c.light("wet_night",0,{"night":1.,"rain":.0,"sunset":.05,"exposure":.8})
		World.surf(c,{"place":bay,"light":"","wreck":true,"birds":0,"secs":3.9,"fov":36.,"flip":true,"bed":false})
		grey_hull(c)
		await c.wait(3.9)
		c.light("wet_night",0,{"night":.84,"rain":.0,"sunset":.16,"exposure":1.02})
	# 3. She stands up with it, and one after another so do they. The lens rises too.
	if him:
		# On his way to her with it, clear of the post.
		old.taken=true
		him.grasp.clear()
		old.who=him
		him.token+=1
		him.moving=false
		him.p=p-right*1.2+to*1.1
		c.pose(him,"hold",.0)
		him.snap_pose()
		c.face(him,p,true)
		c.walk(him,p-right*.82+to*1.0)
	else:S.place(c,"amb_fire_small",.26)
	coal(c,her)
	var halo=c.glow(her,.34,Color("ff7a30"),.35,2.4,.8)
	c.pose(her,"stand",1.3)
	her.add_pose("ember",1.1)
	lift(c,halo,.8)
	c.look(her)
	c.focus(her,0,.03)
	for i in rest.size():rise(c,rest[i],her,p+(rest[i].p-p).normalized()*1.5,p,-.3+.3*((i*3)%5))
	# From the other side now, and from above: the dark place and what is awake in it.
	await c.cam({"p":p+away*.4,"h":.3,"yaw":yaw+1.75,"pitch":26.,"d":12.4,"fov":34,"side":-.36},{"yaw":yaw+1.1,"pitch":43.,"d":19.5,"fov":36,"side":-.38},3.4,"linear")
	# 4. The beach, hours later: somebody walks here.
	c.light("first",0,{"night":.5,"sunset":.95,"exposure":1.})
	c.light("dawn",14.,{"night":.2,"sunset":1.,"exposure":.96})
	var look:Vector2=World.bear(c,World.go(c,bay.p,bay.side,-3.),World.go(c,bay.p,bay.side,5.))
	# With him they are six at most: the seventh walked half outside the picture.
	if him and rest.size()>4:c.dismiss(rest.pop_back())
	var file=[her]+([him] if him else [])+rest
	var side=World.left(look)
	if side.dot(bay.sea)<.0:side=-side
	var q0=World.go(c,World.go(c,bay.p,look,-7.2),side,.7)
	var q1=World.go(c,World.go(c,bay.p,look,-6.4),side,1.5)
	var ways=in_file(c,bay,file.size(),q0,q1)
	S.place(c,"amb_shore_night",.6)
	for i in file.size():
		var who=file[i]
		var row=ways[i]
		who.token+=1
		who.moving=false
		who.p=row[0]
		c.look(who)
		c.pose(who,"ember" if who==her else ("hold" if who==him else "easy"),.0,1. if who in [her,him] else .86)
		who.snap_pose()
		who.star=true
		c.face(who,row[1],true)
		along(c,who,row,PACE)
	# The light comes from the coal in her hands, not from inside her: her head
	# ornament burned like the halo of a saint.
	halo.energy=.45
	var held={"at":her.hand_point()}
	halo.target=held
	S.drive(c,her.node,func():held.at=her.hand_point())
	# An acacia or a palm no taller than they are, alone on the sand near the lens, looks
	# like a toy. Nothing grows between the lens and those who walk.
	for d in [.0,1.6,3.2,4.8]:
		for q in [q0,q1]:c.clear(World.go(c,q,look,d),2.3)
	c.focus(her,0,.03)
	var sea=signf(look.angle_to(side))
	c.cam(World.horizon(c,q0,1.05,beside(c,ways,q0,.3,36.,sea),{"sun":7.,"lift":-.5,"fov":36.}),World.horizon(c,q1,3.3,beside(c,ways,q1,7.5,38.,sea),{"sun":5.,"lift":-5.5,"fov":38.}),7.,"linear")
	await c.wait(.7)
	c.say("x_2")
	c.card("The ember is still warm.",[])
	await c.wait(4.9)

# A way along the sand, above the line of the waves: [first point, corner, corner ..]
static func beach_way(c,bay:Dictionary,x0:float,up:float)->Array:
	var out=[]
	for i in 7:
		var q=World.edge_of(c,World.go(c,bay.p,bay.side,x0+i*1.),bay.sea,.1)
		out.append(World.go(c,q,-bay.sea,up))
	# Every bend of the foam sent them through each other's way.
	for k in 3:
		var last=out.duplicate()
		for i in range(1,6):out[i]=(last[i-1]+last[i]*2.+last[i+1])*.25
	return out

const PACE=.40
# Where somebody on such a way is after so many seconds.
static func after(way:Array,secs:float)->Vector2:
	var left=PACE*secs
	for i in range(1,way.size()):
		var d:float=way[i-1].distance_to(way[i])
		if left<=d:return way[i-1].lerp(way[i],left/maxf(.001,d))
		left-=d
	return way.back()

# She goes ahead with the ember, the others behind her with a gap. Which of them walks
# nearer to the water is tried out for this bay: nobody may cover her from the lens.
static func in_file(c,bay:Dictionary,n:int,q0:Vector2,q1:Vector2)->Array:
	var best=-INF
	var out=[]
	for ups in [[.4,.95,1.35],[.4,1.2,1.7],[.7,1.3,1.75],[.85,.5,.85],[1.3,.5,.85],[1.6,.4,.8]]:
		var ways=[]
		for i in n:ways.append(beach_way(c,bay,2.-(.95 if i==1 else .0)-(.95+.66*(i-1) if i>1 else .0),ups[0] if i==0 else ups[1+i%2]))
		var least=INF
		var loose=INF
		for k in 13:
			var secs=k*.5
			var eye=q0.lerp(q1,secs/7.)
			var rows=ways.map(func(w):
				var at=after(w,secs)
				return [World.bear(c,eye,at),.11/maxf(.5,World.gap(c,eye,at))])
			for i in n:
				for j in i:
					var free=absf(rows[i][0].angle_to(rows[j][0]))-rows[i][1]-rows[j][1]
					if j==0:least=minf(least,free)
					else:loose=minf(loose,free)
		# On the side of the water she walks before the open sky, inland before the trees.
		var score=minf(least,.06)+.25*minf(loose,.02)+(.05 if ups[0]<ups[1] else .0)
		if score>best:
			best=score
			out=ways
	print("SCENE file free ",snappedf(best,.001))
	return out

# The lens looks past them at the water: the first of them from the left stands well right of
# the middle, and nobody leaves the picture, not even behind the result page.
static func beside(c,ways:Array,eye:Vector2,secs:float,fov:float,sea:float)->Vector2:
	var wide=tan(deg_to_rad(fov)*.5)*16./9.
	var first=World.bear(c,eye,after(ways[0],secs))
	var left=INF
	var right=-INF
	for w in ways:
		var a=-sea*first.angle_to(World.bear(c,eye,after(w,secs)))
		left=minf(left,a)
		right=maxf(right,a)
	var turn=minf(atan(.60*wide)-left,atan(.94*wide)-right)
	print("SCENE file at ",snappedf(secs,.1)," from ",snappedf(tan(left+turn)/wide,.01)," to ",snappedf(tan(right+turn)/wide,.01)," she at ",snappedf(tan(turn)/wide,.01))
	return first.rotated(sea*turn)

static func along(c,who,way:Array,pace:float):
	for i in range(1,way.size()):
		await c.walk(who,way[i],false,pace,i<way.size()-1)
		if c.dead or !is_instance_valid(who.node):return

# The stranded hull without its paint, and without the tall stem at the buried end:
# that stuck out of the sand behind a tree like the head of a monster.
static func grey_hull(c):
	if c.dead:return
	for o in c.stage.get_children():
		if !String(o.name).begins_with("wreck_hull"):continue
		var m=o.find_children("*","MeshInstance3D",true,false)[0]
		var bare=Shader.new()
		bare.code="""shader_type spatial;
render_mode cull_disabled,diffuse_burley;
#include "res://land_air.gdshaderinc"
uniform sampler2D map:source_color,filter_linear_mipmap_anisotropic;
varying float along;
void vertex(){along=VERTEX.x;}
void fragment(){
	if(along<-.70)discard;
	float light=dot(texture(map,UV).rgb,vec3(.3,.6,.1));
	ALBEDO=mix(vec3(.045,.036,.030),vec3(.21,.165,.125),clamp(light*1.7,0.,1.));
	ROUGHNESS=.92;
	SPECULAR=.2;
	if(!FRONT_FACING)NORMAL=-NORMAL;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}"""
		var wood=ShaderMaterial.new()
		wood.shader=bare
		var old=m.mesh.surface_get_material(0)
		if old is BaseMaterial3D:wood.set_shader_parameter("map",old.albedo_texture)
		m.material_override=wood

# A lantern of theirs on the water, going out.
static func drown(c,bay:Dictionary,late:float):
	var h=World.hands(c)
	var from=World.go(c,World.edge_of(c,World.go(c,bay.p,bay.side,4.4),bay.sea,.0),bay.sea,1.5)
	var row=h.own(c.lamp(from,.0,.4))
	row.power=1.
	row.first=true
	var t0=c.t
	# It lies in the swell that is really under it, its lowest part always in the water. When
	# the flame is out the sea takes it: a dark lantern on bright water looked like a barrel.
	h.tick(func(_dt):
		var q=World.go(c,from,bay.sea,.16*(c.t-t0))
		var up:float=c.g.water.level(q,c.g.elapsed+c.t)+.11*row.size-.34*smoothstep(late+.5,late+1.7,c.t-t0)
		row.at=c.w.up(q)*(c.w.R+up))
	await c.wait(late)
	if !c.dead and row in c.lamps:c.douse(row,1.1)

# Off the hook in both his hands. They take hold of it where it hangs, and from then on
# it goes only where they go: up off the hook, down before his chest.
static func take_down(c,row:Dictionary,who):
	await c.wait(.12)
	if c.dead:return
	var hold=func(x:float):
		var b:Basis=who.node.basis.orthonormalized()
		var at:Vector3=row.get("now",row.at)
		return at+b.x*x*.17*row.size-b.y*.06*row.size
	who.reach(hold.bind(1.),hold.bind(-1.),.38)
	await c.wait(.42)
	if c.dead:return
	c.sound("tv_board1",who.p,.5)
	var from:Vector3=row.at
	var t0=c.t
	while c.running() and !row.has("taken") and is_instance_valid(who.node):
		var k=(c.t-t0)/.95
		var b:Basis=who.node.basis.orthonormalized()
		var goal:Vector3=who.node.position+b.y*.36+b.z*.17
		row.at=(from-b.y*.05*smoothstep(.0,.3,k)).lerp(goal,smoothstep(.15,1.,k))
		await c.beat
	if !row.has("taken"):row.who=who

static func lift(c,halo,late:float):
	await c.wait(late)
	if c.dead or !halo:return
	halo.h=.30
	halo.energy=.4
	halo.rate=.4

# The ember itself, on top of the hands where any lens can see it. It belongs
# to her, so a cut moves both of them in the same frame.
static func coal(c,who):
	var o=Node3D.new()
	who.node.add_child(o)
	o.scale=Vector3.ONE*.001
	var hot=S.shade("res://stage_coal.gdshader")
	var stone=S.M.find(c,"crag")
	if stone.is_empty():
		S.part(o,S.ball(.03),hot,Vector3.ZERO,Vector3(.3,.5,.2),Vector3(1.25,.8,1.))
		S.part(o,S.ball(.017),hot,Vector3(.035,-.008,.012))
	else:
		# Two broken pieces of a burnt log, no balls.
		for q in [[Vector3.ZERO,.034,Vector3(1.3,.5,.2)],[Vector3(.030,-.010,.012),.019,Vector3(.4,2.,1.1)]]:
			var piece=Node3D.new()
			o.add_child(piece)
			piece.transform=Transform3D(Basis.from_euler(q[2]),q[0])
			S.M.put(piece,stone,q[1],hot).position-=Vector3(0,stone.box.end.y*.5*q[1],0)
	var t0=c.t
	S.drive(c,o,func():
		hot.set_shader_parameter("heat",1.05+.16*sin(c.t*2.3)+.08*sin(c.t*6.1))
		o.transform=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*maxf(.001,smoothstep(.1,.9,c.t-t0))),who.node.transform.affine_inverse()*who.hand_point()+Vector3(.0,.05,.055)))

# What still stands of the village is not in this picture.
static func homes(c,p:Vector2,r:float):
	var kept=c.fires.filter(func(q):return q.view!=null).map(func(q):return q.view.node)
	for m in c.g.board.find_children("*","MeshInstance3D",true,false):
		if c.stage.is_ancestor_of(m) or !m.is_visible_in_tree():continue
		var at:Vector3=m.global_transform*m.get_aabb().get_center()
		var big:float=(m.get_aabb().size*m.global_basis.get_scale()).length()
		if big<.9 or big>14. or at.length()<c.w.R*.8 or c.w.coords(at).distance_to(p)>r:continue
		if m==c.w or kept.any(func(q):return q==m or q.is_ancestor_of(m)):continue
		c.hidden_units.append([m,true])
		m.visible=false
	# Their own people too: robes stood behind the hill like three blue posts.
	for m in c.g.board.find_children("*","Skeleton3D",true,false):
		if c.stage.is_ancestor_of(m) or !m.is_visible_in_tree() or c.w.coords(m.global_position).distance_to(p)>r+9.:continue
		var body=m.get_parent()
		if !(body is Node3D):continue
		c.hidden_units.append([body,true])
		body.visible=false

static func rise(c,who,her,to:Vector2,ring:Vector2,late:float=.0):
	await c.wait(.4+late)
	if c.dead:return
	c.look(who,her)
	if c.dead:return
	c.pose(who,"easy",1.2,.86)
	await c.wait(1.1)
	if c.dead:return
	H.round(c,who,to,ring,.78,.44)

# Fallen roof poles, black, still burning inside.
static func wreck(c,q:Vector2,yaw:float,power:float=1.):
	var o=S.node(c,S.at(c,q,yaw))
	var art=S.M.find(c,"burnt_ruin")
	if !art.is_empty():
		S.M.put(o,art)
		S.flatten(c,q,yaw,Vector2(3.6,3.6))
		var burnt=S.patch(c,q,yaw,Vector2(5.,5.),S.shade("res://stage_scorch.gdshader"),34,.014)
		burnt.set_meta("probe","SCORCH")
		B.blaze(c,o,[[Vector3(.02,.10,-.12),.62*power,.8],[Vector3(-.45,.10,-.05),.46*power,.7],[Vector3(.42,.10,-.30),.40*power,.7]])
		S.sparks(c,q,int(46*power),2.6,.5)
		c.glow(q,.9*power,Color("ff7a30"),.55,2.6,.1)
		return
	var coal=S.paint(Color(.035,.03,.028),.9)
	for k in 9:
		var a=k*TAU/9.+.2*sin(k*3.)
		var long=.75+.35*absf(sin(k*2.1))
		S.part(o,S.rod(.035,.022,long,7),coal,Vector3(sin(a)*.42,long*.3,cos(a)*.42),Vector3(-.75+.3*sin(k*5.),a,.0))
	for k in 5:S.part(o,S.ball(.16),S.paint(Color(.09,.07,.06),1.),Vector3(sin(k*2.4)*.75,.02,cos(k*2.4)*.7),Vector3(k,.0,k),Vector3(1.4,.6,1.))
	S.part(o,S.rod(.62,.5,.06,26),S.paint(Color(.045,.036,.032),1.),Vector3(0,.01,0))
