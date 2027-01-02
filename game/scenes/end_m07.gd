extends RefCounted
# "Two doors". A snow night at one door, tracks that go down to the sea and stop, and
# morning at the other door, where more people come out than one house can hold.
const S=preload("res://stagecraft.gd")
const B=preload("res://stagecraft_b.gd")
const W=preload("res://broll.gd")
const X=preload("res://broll_se.gd")
const STILLS=[1.,5.,8.,11.,14.,18.,20.5,23.,26.,30.,33.,37.,41.,45.]
static func run(c):
	var g=c.g
	var w=c.w
	B.poses(c)
	var homes=int(B.recall(c,"homes7",7))
	# The house with the two openest sides. For this film it turns its real door, with the
	# room behind it, to the morning side: people walk out of that whole.
	var house:Vector2=g.BASE
	var yaw=.0
	var yaw2=PI
	var least=INF
	for q in g.dwellings:
		if q.team!=0:continue
		var day=B.yard(c,q.p,S.radius_of(c,q.p))
		var dark=B.yard(c,q.p,S.radius_of(c,q.p),day.yaw)
		if day.cost+dark.cost<least:
			least=day.cost+dark.cost
			house=q.p
			yaw=dark.yaw
			yaw2=day.yaw
	var r=S.radius_of(c,house)
	# The neighbours show their windows to the night.
	for q in g.dwellings:
		if q.team==0 and q.p.distance_to(house)<20.:turn(c,q,yaw2 if q.p==house else yaw+.35)
	B.hold(c,house,12.)
	var out=-S.into(yaw)
	var side=Vector2(-out.y,out.x)
	# Towers and huts step aside where the lens goes round.
	for k in 4:S.vacate(c,house,house-S.into(yaw+lerpf(.95,.20,k/3.))*lerpf(5.5,8.5,k/3.),2.5)
	for k in 4:S.vacate(c,house,house-S.into(yaw2+lerpf(1.35,.45,k/3.))*lerpf(8.,11.,k/3.),2.6)
	X.towers(c,house,13.)
	# The fires of the yard are out: one lamp and two people are awake.
	B.snuff(c,house,15.)
	# Nor does the flame of a far tower or of the temple stand alone over the edge of the hill.
	B.snuff(c,house,15.,true)
	for o in g.climate.get_children()+[g.climate.relic]:
		if o is Node3D and o.visible and (o==g.climate.relic or o.name.begins_with("sanctum")):
			c.hidden_units.append([o,true])
			o.visible=false
	var night={"night":.88,"rain":.5,"exposure":1.16}
	c.light("snow_night",0,night)
	c.music("m_still_cold",.5,1.)
	B.air0(c,"amb_snow_hush1",.16)
	c.fill(.7)
	c.hand(.2)
	S.Ground.green(c,[[house+out*(r+.4),house+out*(r+3.4),1.9]],4.,w.altitude(house))
	# The step on the sea side is the plank he would not let go of.
	var p=house+out*(r+.42)
	var step=S.step_plank(c,p,yaw,1.5,.2)
	var shade=S.shadow(c,p,yaw,Vector2(2.1,.62),.55)
	S.snowed(c,step,.012,.62)
	var lampside=house+out*(r+.15)+side*.95
	var arm=S.hook(c,lampside,c.dir_yaw((out+side*.9).normalized()),1.)
	var night0=c.lamp(lampside,.0,.36)
	S.tie(c,night0,arm.tip,arm.get("grain",Vector3.ZERO))
	S.snowed(c,arm.node,.014,.5)
	var warm=c.glow(p,1.0,Color("ffad5c"),.9,3.2,.1)
	# The door on the sea side is there from the first picture.
	doorway(c,house,out,r,.21,.47,-.1)
	var hanne=c.actor("mother",0,p+side*.34,B.HANNE.merged({"face":out,"pose":"bench"}))
	var joss=c.actor("brother",0,p-side*.34,{"face":out,"pose":"bench"})
	for who in [hanne,joss]:c.sit(who,step,.12)
	S.stars(c)
	c.look([hanne,joss],p+out*8.)
	# Lamps in the windows of everybody who sleeps.
	var panes=windows(c,house,26.,1.)
	# 1. Down through the snow to the only two who are still awake.
	c.focus(p,0,.03)
	var first=long(c,"e7_1")
	c.cam({"p":p,"h":.4,"yaw":yaw-.62,"pitch":40.,"d":17.,"fov":36,"side":.30},{"yaw":yaw+.12,"pitch":14.,"d":8.2,"h":.5,"side":.40},maxf(5.4,first+1.4),"inout")
	await c.wait(1.)
	c.say("e7_1")
	await c.wait(maxf(4.4,first+.4))
	# 2. Round the sleeping house to the other door. Small tracks go up to it through
	# the snow, and none come out again.
	c.say("e7_2")
	var that=-S.into(yaw2)
	var across=Vector2(-that.y,that.x)
	S.Ground.green(c,[[house+that*(r+.2),house+that*(r+5.4)-across*1.2,1.5]],4.,w.altitude(house))
	B.bare_yard(c,house,r+2.5)
	var trail=[]
	for i in 12:trail.append(house+that*(r+5.4-i*.49)+across*(-1.4*pow(1.-i/11.,1.6)+.07*sin(i*1.9)))
	var tracks=load("res://stage_home.gd").prints(c,trail,.23)
	var round2=maxf(4.6,long(c,"e7_2")+2.2)
	c.focus(house+that*(r+1.2),0,.03)
	c.cam({"p":house+that*1.5,"h":.45,"yaw":yaw2+1.15,"pitch":13.,"d":8.8,"fov":36,"side":.12},{"yaw":yaw2+.30,"pitch":29.,"d":11.4,"h":.3,"side":-.04},round2,"inout")
	# The two of them sit behind the house now. After the cut: it brings people back.
	X.off([hanne,joss])
	await c.wait(round2)
	tracks.queue_free()
	X.off([hanne,joss],false)
	# 3. What he has never told anybody.
	c.look(joss,p+out*.6)
	c.light("snow_night",3.,{"night":.94,"rain":.18,"exposure":1.16})
	c.focus(p,0,.04)
	c.cam({"p":p,"h":.45,"yaw":yaw+.95,"pitch":9.,"d":7.4,"fov":34,"side":.10},{"yaw":yaw+.20,"pitch":19.,"d":9.6,"side":-.04},5.4,"linear")
	await c.wait(.4)
	c.say("e7_3")
	await c.wait(3.4)
	c.douse(night0,.5)
	if warm:warm.energy=.25;warm.rate=1.6
	await c.wait(.7)
	c.look(hanne,joss)
	await c.wait(.9)
	X.off([hanne,joss])
	# 4. The night goes, and the winter with it, over every roof at once.
	step.visible=false
	shade.visible=false
	var tell=maxf(4.4,long(c,"e7_4")+2.)
	c.music("m_end_m07",.7,2.5)
	c.light("thaw",tell-.8,{"night":.05,"sunset":.62,"spring":.5,"exposure":.95})
	c.focus(house,0,.02)
	var h4=W.hands(c)
	X.ring(c,h4,w.up(house)*(w.R+w.altitude(house)+3.6),4.2,4,.45,yaw+2.,.8)
	c.cam({"p":house,"h":.6,"yaw":yaw2+1.35,"pitch":15.,"d":11.,"fov":36},{"yaw":yaw2+.45,"pitch":27.,"d":14.5},tell,"linear")
	await c.wait(.7)
	c.say("e7_4")
	await c.wait(tell-.7)
	# 5. Morning, the other door.
	for a in c.actors.duplicate():c.dismiss(a)
	for o in [step,arm.node]:
		for m in o.find_children("*","MeshInstance3D",true,false):
			if m.has_meta("snow"):m.visible=false
	panes.on=.0
	c.light("thaw",0,{"night":.04,"sunset":.45,"spring":.55,"exposure":.95})
	B.air0(c,"amb_village_day1",.2)
	c.fill(1.)
	var out2=-S.into(yaw2)
	var side2=Vector2(-out2.y,out2.x)
	var door=house+out2*.92
	var yard=house+out2*(r+1.9)
	S.Ground.green(c,[[door,yard,1.3],[yard-side2*1.2,yard+side2*2.2,1.7]],4.,w.altitude(house))
	B.bare_yard(c,house,r+2.5)
	var fire=B.embers(c,yard+side2*1.75,.5,.8)
	var folk=[]
	pour(c,folk,house,door,yard,out2,side2,2+homes)
	c.focus(door,0,.02)
	c.cam(W.lens(c,w.spot(yard+out2*5.2-side2*4.6,.9),w.spot(door,.7),{"fov":36,"side":.36}),W.lens(c,w.spot(yard+out2*6.2-side2*.6,3.4),w.spot(door+out2*.9,.4),{"fov":36,"side":.36}),5.6,"inout")
	await c.wait(1.1)
	c.say("wonv7")
	await c.wait(4.5)
	# 6. The two of them, the way down to the sea that he had not walked with anybody.
	arrive(c,folk,yard+side2*1.75)
	var way=S.overlook(c,yard)
	var right=-W.left(way)
	var road=B.easy(c,yard-side2*1.7,yard-side2*1.7+way*5.)
	joss=c.actor("brother",0,yard-side2*1.7,{"face":way})
	# Beside him and half a step ahead, on the side of the lens: neither hides the other.
	hanne=c.actor("mother",0,joss.p+right*.34+way*.30,B.HANNE.merged({"face":way}))
	S.stars(c)
	var kid=c.actor("child",0,joss.p-right*.75+way*.6,{"face":way})
	# No smoke of the fire between the lens and them.
	if fire:fire.view.plume.visible=false
	c.walk(joss,joss.p+way*4.2,false,.43)
	c.walk(hanne,hanne.p+way*4.2,false,.42)
	c.walk(kid,kid.p+way*7.,true)
	await W.track(c,[joss,hanne],{"way":way,"yaw":c.behind(way)+.75,"d":8.2,"d_to":10.4,"secs":4.1,"pitch":9.,"pitch_to":17.,"turn":.5,"at":.42,"rise":-.10})
	if fire:fire.view.plume.visible=true
	# 7. Every roof that was opened that winter, and where we go now.
	var last=clampf(long(c,"next_7")+2.6,5.2,10.6)
	joss.token+=1
	joss.moving=false
	joss.go("idle")
	hanne.token+=1
	hanne.moving=false
	hanne.go("idle")
	joss.p=yard-side2*.75
	hanne.p=yard-side2*1.2
	c.face(joss,yard+side2*1.75,true)
	c.face(hanne,yard+side2*1.75,true)
	c.dismiss(kid)
	panes.on=1.
	c.light("thaw",0,{"night":.10,"sunset":.8,"exposure":.95})
	c.light("thaw",last,{"night":.42,"sunset":.8,"exposure":1.0})
	c.focus(yard,0,.0)
	c.card("%d families slept indoors."%homes if homes>0 else "The door was open all night.",["Hanne, on her own doorstep"])
	c.cam({"p":yard,"yaw":yaw2+.75,"pitch":13.,"d":8.8,"h":.6,"fov":36,"side":.38},{"yaw":yaw2+.12,"pitch":27.,"d":16.5,"h":.8,"fov":38,"side":.36},last,"inout")
	await c.wait(.4)
	c.next("next_7")
	await c.wait(last-.4)

# The model has a round wall and no opening. A dark doorway with a frame, laid on
# the straw where it really is on this side.
# One and a half times a man, wide enough for two side by side; the annex has lower
# eaves and its wall bulges a little to one side (off).
static func doorway(c,house:Vector2,out:Vector2,r:float,half:float=.26,tall:float=.54,off:float=.0):
	var o=S.node(c,S.at(c,house,c.dir_yaw(out)).translated_local(Vector3(off,0,0)))
	o.set_meta("probe","DOORWAY")
	var z=-INF
	var solids=[]
	for q in c.g.dwellings:
		if q.p.distance_to(house)>.1 or !is_instance_valid(q.node):continue
		for m in [q.node]+q.node.find_children("*","MeshInstance3D",true,false):
			if m is MeshInstance3D and m.mesh:solids.append([m.mesh.generate_triangle_mesh(),m.global_transform.affine_inverse()*o.global_transform])
	for row in solids:
		if row[0]==null:continue
		for i in 5:
			for y in [.1,.3,.5]:
				var from:Vector3=row[1]*Vector3(lerpf(-half,half,i/4.),y,r+2.)
				var hit=row[0].intersect_ray(from,(row[1].basis*Vector3(0,0,-1)).normalized())
				if !hit.is_empty():z=maxf(z,(row[1].affine_inverse()*(hit.position as Vector3)).z)
	print("DOORWAY wall at ",z," of r ",r," meshes ",solids.size())
	if z<.2:z=r*.8
	z=minf(z,r+.2)
	var dark=S.paint(Color(.022,.014,.009),1.)
	dark.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	S.part(o,S.block(Vector3(half*2.,tall+.2,.3)),dark,Vector3(0,tall*.5-.1,z-.14))
	var wood=S.paint(S.WOOD,.95)
	for x in [-1.,1.]:S.part(o,S.rod(.032,.027,tall+.3,10),wood,Vector3(x*(half+.015),tall*.5-.1,z+.01))
	S.part(o,S.rod(.03,.03,half*2.+.2,10),wood,Vector3(0,tall+.02,z+.01),Vector3(0,0,PI*.5))

# The windows of a hut are painted on its model and glow in its own shader. A scene
# only says how bright: change "on" of what comes back.
static func windows(c,near:Vector2,reach:float,on:float)->Dictionary:
	var row={"on":on}
	var o=Node3D.new()
	c.stage.add_child(o)
	S.drive(c,o,func():
		var all=c.g.climate.get("homes")
		if !all:return
		for h in all.homes.values():
			if h.p.distance_to(near)>reach:continue
			h.full=row.on
			h.lamp=row.on)
	return row

# A round house turns its door toward a lens that stands at this yaw, until the scene
# leaves. Only the picture: its ground and its place stay as they are.
static func turn(c,q:Dictionary,yaw:float):
	if !is_instance_valid(q.node):return
	var o=Turned.new()
	o.node=q.node
	o.was=q.node.transform
	var up:Vector3=c.w.up(q.p)
	q.node.transform=Transform3D(c.w.frame(q.p).rotated(up,yaw).scaled(Vector3.ONE*q.node.transform.basis.x.length()),q.node.transform.origin)
	c.stage.add_child(o)
	for k in q.node.get_children():
		if k.has_meta("yard") and k.visible:
			c.hidden_units.append([k,true])
			k.visible=false

class Turned extends Node3D:
	var node
	var was:Transform3D
	func _exit_tree():
		if is_instance_valid(node):node.transform=was

# More people than one house could possibly hold. Three are out already, a child ran
# ahead; the others come one by one through the real door, out of the room behind it.
# Who comes first goes farthest, so nobody has to pass a seated man.
static func pour(c,folk:Array,house:Vector2,door:Vector2,yard:Vector2,out:Vector2,side:Vector2,n:int):
	var roles=["person","child","woman","villager","mother","child","woman","villager","child","person"]
	var mid=yard+side*1.75
	var first=(door-mid).angle()
	for i in n:
		if !c.playing or c.dead:return
		var hand=1. if i%2 else -1.
		var role:String="elder" if i==n-1 and n>3 else roles[i%roles.size()]
		# They wait beside the door, where its own wall hides them from the lens.
		var at:Vector2=door+[out*.95+side*.40,out*1.45-side*.15,out*.25][i] if i<3 else house-side*.30-out*.04
		var a=c.actor(role,0,at,{"face":out})
		a.set_meta("way",[] if i<3 else [house+out*.40,door])
		# Standing up, a child would hide the smaller one who sits next to it.
		if role=="child" and a.serial%3==0:a.set_meta("aside",side*.25)
		a.star=true
		c.pose(a,"hold",.0)
		B.bowl(c,a)
		folk.append(a)
		var left=(n-1-i)/2
		settle(c,a,mid,first,hand*(.36+left*FAR/maxf(1.,(n-1)/2)),1.18+.07*(i%3),1.56+.26*((i/2)%2),i==1)
		if i>=3:await c.wait(.86 if i%2 else .96)

const FAR=2.0
static func settle(c,a,mid:Vector2,first:float,turn:float,r:float,lane:float,run:bool=false):
	# Round the outside of the ring, then in.
	var way=a.get_meta("way").duplicate()
	var k=minf(absf(turn),.36)
	while k<absf(turn)-.2:
		way.append(mid+Vector2.from_angle(first+signf(turn)*k)*lane)
		k+=.66
	way.append(mid+Vector2.from_angle(first+turn)*r+a.get_meta("aside",Vector2.ZERO))
	a.set_meta("seat",way[-1])
	for i in way.size():
		var mine=a.token+1
		await c.walk(a,way[i],run,.0,i<way.size()-1)
		if a.token!=mine:return
	c.face(a,mid)
	if a.serial%3!=0:
		c.pose(a,"sit",1.)

# Between two pictures everybody has arrived.
static func arrive(c,folk:Array,mid:Vector2):
	if c.fast:return
	for a in folk:
		if !a.moving:continue
		a.token+=1
		a.moving=false
		a.anim.speed_scale=1.
		a.go("idle")
		a.p=a.get_meta("seat")
		c.face(a,mid,true)
		if a.serial%3!=0:
			c.pose(a,"sit",.0)
			a.snap_pose()
		a.place()

# How long a line takes, also while its recording is still missing.
static func long(c,id:String)->float:
	var clip=c.clip_of(id,true)
	return clip.get_length() if clip else maxf(1.7,str(c.lines.get(id,{}).get("text","")).length()/15.5+1.)
