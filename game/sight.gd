extends RefCounted
var close_lens=preload("res://looks.gd").on("lens")

const Passage=preload("res://near_field.gd")

# Screen-only camera policy. This code never writes to movement, target
# positions, terrain samples, prop transforms or collision state.
var g
var w
var cam
var last=Vector2.INF
var prev=Vector2.INF
var previous_axis=Vector3.ZERO
var previous_distance=.0
var previous_rev=-1
var follow_id=0
var follow_p=Vector2.ZERO
var pan_height=-1.
var support=.0
var wanted=.0
var eye_clearance=0.
var total_samples=0
var focus_point=Vector3.ZERO

func begin(game):
	g=game
	w=game.world
	cam=g.cam
	painter=preload("res://sight_coverage.gd").new()
	index_scenery()

func incline(pivot,b,a,distance):
	# A crest between eye and target can hide everyone even with
	# both endpoints clear. Solve the line of sight in a local tangent
	# plane with a slightly wider footprint close to the camera.
	if distance>43. or a<.26:return .0
	var ray=distance*sin(a)
	var n=clampi(ceili(ray/.417),4,31)
	var step0=ray/n
	var max_slope=cos(a)/sin(a)
	for i in range(1,n+1):
		var len0=i*step0
		if len0>16.:break
		var point=pivot+b.z*len0
		if point.length()+max_slope*len0>w.R+8.1:break
		var floor0=maxf(.0,w.altitude(w.coords(point)))
		total_samples+=1
		var clearance=lerpf(.104,.622,smoothstep(.74,1.,float(i)/n))
		var delta=(w.R+floor0+clearance-point.length())/len0
		max_slope=maxf(max_slope,delta)
		if len0>2.6 and i%2==0 and point.length()+max_slope*len0<w.R+6.84:
			var margin=b.x*minf(1.11,.175*len0)
			var left=w.altitude(w.coords(point-margin))
			var right=w.altitude(w.coords(point+margin))
			total_samples+=2
			var flank=(w.R+maxf(left,right)+.213-point.length())/len0
			max_slope=maxf(max_slope,flank)
	return maxf(.0,minf(a-.39,a-atan(1./max_slope)))

# Tracking trails the actor slightly. The centre ray alone can skim a
# crest while the moving torso, just behind the crest, is obscured.
# Solve against the true actor position while preserving the original
# orbit centre, requested radius, yaw and camera easing.
func follow_incline(pivot,b,a,distance,p):
	var goal=w.spot(p,.221)
	var delta=goal-pivot
	var side=delta.dot(b.x)
	var lift=delta.dot(b.y)
	var lead=delta.dot(b.z)
	var span=distance*sin(a)-lead
	if span<2.:return .0
	var line=b.z-b.x*(side/span)
	var slope=.0
	# Existing incline() covers the rest of the ray. Sample tightly at
	# the feet where a single half-metre terrain cell matters most.
	for i in range(1,23):
		var run=i*(.156+.0075*i)
		if run>=span:break
		var point=goal+line*run
		if point.length()+slope*run>w.R+8.1:break
		var edge=maxf(.0,w.altitude(w.coords(point)))
		total_samples+=1
		var gap=lerpf(.048,.139,smoothstep(.15,.83,run))
		slope=maxf(slope,(w.R+edge+gap-point.length())/run)
	# distance*cos(angle)-lift >= slope*(distance*sin(angle)-lead).
	var offset=(lift-slope*lead)/(distance*sqrt(1.+slope*slope))
	var limit=acos(clampf(offset,-1.,1.))-atan(slope)
	return clampf(a-limit,.0,maxf(.0,a-.39))

# A rolling footprint sees the shoulder of an approaching ridge before
# the half-metre centre sample reaches it. Average opposing samples to
# suppress cell edges. Keep the centre above the real ground on ascent.
func glide(pt,distance,base,dt,reset,actor,b=null,a=.0):
	if !reset and dt<=.0 and pan_height>=.0:return pan_height
	if actor or (distance>44. and b==null):
		pan_height=base
		return base
	var desired=base
	if distance<43.:
		var step0=clampf(distance*.086,.693,1.88)
		var walk=Vector2(step0/maxf(.37,cos(pt.y/w.R)),step0)
		var highest=base
		var field=base*4.
		for offset in [Vector2.RIGHT,Vector2.UP,Vector2.LEFT,Vector2.DOWN,Vector2(.746,.746),Vector2(-.746,.746),Vector2(-.746,-.746),Vector2(.746,-.746)]:
			var sample0=maxf(.85,w.altitude(pt+offset*walk)+.246)
			highest=maxf(highest,sample0)
			field+=sample0
		total_samples+=8
		# Allow more headroom at normal strategy zoom. Flat terrain and
		# a stationary level horizon keep their original camera height.
		var crest=maxf(field/12.,highest-step0*.356)
		desired+=clampf(crest-base,.0,minf(1.47,distance*.102))*(1.-smoothstep(31.,43.,distance))
	if reset or pan_height<.0:pan_height=desired
	elif b!=null:pan_height=lead_height(pt,b,a,distance,base,desired,dt)
	else:
		var k=1.-exp(-dt*(9.6 if desired>pan_height else 5.2))
		pan_height=maxf(base,lerpf(pan_height,desired,k))
	return pan_height

# Continue the current pan across the next shoulder. This uses the actual
# filtered orbit, not keyboard state, so saving mid-climb needs no new data.
func lead_height(pt,b,a,distance,base,desired,dt):
	var stretch=1./maxf(.37,cos(pt.y/w.R))
	var spread=Vector2(stretch,1.)
	var velocity=((pt-last)/spread).limit_length(dt*32.)/maxf(.001,dt)
	var speed=velocity.length()
	var influence=smoothstep(.3,distance*.45,speed)
	var check_ray=distance<43. and (wanted>.0001 or support>.0001)
	if influence>.0:
		# A quadratic envelope rounds mountain tops. Samples behind the
		# pivot keep the view supported through a reversal or descent.
		# Keep samples close enough to resolve narrow summits, even
		# at speed. Blend spacing toward cruising speed on a reversal.
		var cruise=clampf(minf(22.,distance*.66)/speed,.75,3.8)
		var step0=velocity*spread*.06*lerpf(1.,cruise,.36)
		var stride0=step0*.72
		var decay=.0123+.0234*smoothstep(3.,14.,speed)
		var peak=base
		var low=base
		var high=base
		for i in range(-2,9):
			if i==0:continue
			var hill=maxf(.85,w.altitude(pt+stride0*i)+.246)
			low=minf(low,hill)
			high=maxf(high,hill)
			peak=maxf(peak,hill-decay*i*i)
		# Carry a little headroom on rough ground only. A level field
		# holds its framing even when the player starts or stops moving.
		var horizon=maxf(desired,peak+.30*smoothstep(.12,.75,high-low))
		total_samples+=10
		# Look across the near sight line as well. Raising both eye and
		# pivot here reduces the tilt needed to see over a crossing ridge.
		if distance<43.:
			var chart=w.frame(pt)
			var walk=Vector2(b.z.dot(chart.x)*stretch,b.z.dot(chart.z))
			var grade=cos(a)/maxf(.1,sin(a))
			var rise=desired
			var advance=step0*1.12
			for i in range(1,11):
				var run=i*.56
				var h=w.altitude(pt+advance+walk*run)-grade*run+.38
				rise=maxf(h,rise)
			total_samples+=10
			check_ray=check_ray or rise>desired
			var share=.87*(1.-smoothstep(31.,43.,distance))
			horizon=maxf(horizon,lerpf(desired,rise,share))
		desired+=minf(horizon-desired,distance*.21)*influence
	# Keep the hard floor for sudden terrain changes. Round the last
	# 12 cm of travel into it instead of snapping onto every sample.
	# As the forecast engages or releases, let a passing shoulder go
	# before climbing the next one. Pan, yaw and zoom remain immediate.
	var handoff=4.*influence*(1.-influence)
	var rate=8.55*(1.-.6*handoff) if desired>pan_height else 3.5*(1.+.52*handoff)
	var next=lerpf(pan_height,desired,1.-exp(-dt*rate))
	var floor_y=base-.126
	if check_ray and speed>.02:
		# The forecast uses a local tangent chart. On a steep face the
		# real spherical sight line can graze a shoulder while tilt catches
		# up. Protect that line at the shallowest angle this step can use,
		# lifting the whole orbit rather than kicking the pitch upwards.
		var shallow=a-clampf(support-.54*dt,.0,maxf(.0,a-.39))
		var direction=b.y*cos(shallow)+b.z*sin(shallow)
		var origin=b.y*(w.R+next)
		var count=ceili(distance/.26)
		var stride=direction*(distance/count)
		var spare_y=-.12
		for i in range(1,count+1):
			var test=origin+stride*i
			var level=test.length()-w.R
			if level>8.1:break
			spare_y=maxf(spare_y,w.altitude(w.coords(test))+.096-level)
			total_samples+=1
		floor_y=maxf(floor_y,next+spare_y+maxf(.0,spare_y)*.17)
	var knee=maxf(.0,.12-absf(next-floor_y))
	return maxf(next,floor_y)+knee*knee/.48

# A raw sight-line maximum can jump from one side of a crest to the other.
# Ease that demand before the orbit follows it. Both stages are part of
# the saved camera state, including the instant a pan changes direction.
func grade_active():
	return absf(wanted-support)>.000015

func filtered_grade(request,dt):
	if dt<=.0:return wanted
	var delta=request-wanted
	if absf(delta)<.0001:return request
	var pull=delta*(1.-exp(-dt*(14. if delta>.0 else 10.)))
	return wanted+clampf(pull,-1.2*dt,1.66*dt)

func place(pt,b,a,distance,dt,flyby=false):
	var first=!last.is_finite()
	var ground=maxf(.0,w.altitude(pt))
	var base=maxf(.85,ground+.246)
	var reset=last.distance_squared_to(pt)>11.56 or previous_axis.dot(b.z)<.47 or absf(previous_distance-distance)>21.
	var actor=null
	if !flyby and g.tracking and distance<32. and !g.chosen.is_empty():
		var u=g.chosen[0]
		if u.hp>.0 and !u.ship and !u.garrison and u.p.distance_squared_to(pt)<.81:actor=u
	var before=pan_height
	var altitude0=glide(pt,distance,base,dt,reset,actor,null if flyby else b,a)
	var pivot=b.y*(w.R+altitude0)
	var lifting=actor==null and absf(altitude0-before)>.002
	var subject=actor.id if actor else 0
	var moved=subject!=follow_id or (actor and follow_p.distance_squared_to(actor.p)>.0025)
	var grading=!flyby and actor==null and dt>.0 and grade_active()
	if reset or moved or lifting or grading or prev.distance_squared_to(pt)>.0036 or previous_axis.distance_squared_to(b.z)>.000361 or absf(previous_distance-distance)>.073 or previous_rev!=w.revision or !w.edits.is_empty():
		prev=pt
		previous_rev=w.revision
		previous_distance=distance
		previous_axis=b.z
		var request=incline(pivot,b,a,distance)
		wanted=request if reset or actor or flyby else filtered_grade(request,dt)
		follow_id=subject
		follow_p=actor.p if actor else Vector2.ZERO
		if actor:
			wanted=maxf(wanted,follow_incline(pivot,b,a,distance,follow_p))
	if reset:support=wanted
	elif actor:support=lerpf(support,wanted,1.-exp(-dt*(13.4 if wanted>support else 4.1)))
	else:
		# An uncovered hill should not change the orbit angle all at once.
		# Ease up and return more slowly. Eye clearance below is absolute.
		var pull=(wanted-support)*(1.-exp(-dt*(6.2 if wanted>support else 3.2)))
		support+=clampf(pull,-.54*dt,.87*dt)
	var angle=a-clampf(support,.0,maxf(.0,a-.39))
	var eye=pivot+(b.y*cos(angle)+b.z*sin(angle))*distance
	var floor0=w.R+maxf(.0,w.altitude(w.coords(eye)))
	# Slide upward on the requested orbit if the near plane is threatened.
	# Shortening that orbit would turn an obstacle into unwanted scroll input.
	eye_clearance=eye.length()-floor0
	if eye_clearance<.654:
		var r=pivot.length()
		for j in 4:
			var target=floor0+.736
			var limited=acos(clampf((target*target-r*r-distance*distance)/(2.*r*distance),.0,1.))
			if limited>=angle:break
			angle=limited
			eye=pivot+(b.y*cos(angle)+b.z*sin(angle))*distance
			floor0=w.R+maxf(.0,w.altitude(w.coords(eye)))
			eye_clearance=eye.length()-floor0
			if eye_clearance>.654:break
		support=maxf(support,a-angle)
	cam.position=eye
	cam.look_at(pivot-b.x*distance*.152 if flyby else pivot,-b.z)
	focus_point=pivot
	last=pt
	# Rebuild the visibility set on a large camera step, but keep the
	# previous opacity and focus of each assembly. Only a fresh scene
	# should start with its foreground already hidden.
	if reset:
		verify=.0
		clock=.0
		guard_scan=.0
	lens(dt,distance,b.y*(w.R+ground),first or dt<=.0,flyby)
	reveal(dt,distance,first,flyby)

# A single near lobe follows terrain under the cursor centre. Protect
# the whole projected troop, including the near edge of a drawn weapon.
# Camera cuts initialise the filter directly, ordinary zoom retains it.
# Distances are forward camera depth in metres. Only the near half of
# the lens is used, so units behind the focal point and the sky stay sharp.
const TACTICAL_END=34.
# Higher up only what flies is close to the lens. There the lens ends with the lanterns.
const AIR_END=54.
const CLOSE_POWER=.286
const NORMAL_POWER=.152
var depth_plane=0.
var lens_width=0.
var lens_gain=0.
var terrain_z=0.
var guard_z=INF
var guard_scan=.0
var pinned=0
var foundation=0

func lens(dt,distance,ground,reset,flyby):
	var attr=cam.attributes
	if !(attr is CameraAttributesPractical) or g.state=="pause":return
	if attr.dof_blur_far_enabled:attr.dof_blur_far_enabled=false
	var direction=cam.basis.z
	var eye=cam.position
	terrain_z=(eye-ground).dot(direction)
	# The old 12.5 m cap sat in empty air on a 26 m play camera. Move
	# the start out with the ground, stopping just before the viewing
	# pivot even if a steep slope puts that pivot well above the turf.
	# From a high camera the ramp starts well above the ground, so the lower
	# edge of the picture is sharp and only things in the air are soft.
	var framing=terrain_z*lerpf(lerpf(.937,.788,smoothstep(8.5,24.5,distance)),.66,smoothstep(26.,TACTICAL_END,distance))
	var subject=maxf(.75,minf(distance*.995,terrain_z*.975))
	var near_edge=minf(framing,subject)
	if flyby:near_edge=terrain_z*lerpf(.851,.683,smoothstep(8.3,18.6,distance))
	var height=direction.dot(focus_point.normalized())
	pinned=0
	foundation=0
	if !flyby and (distance<TACTICAL_END or lens_gain>.0):
		# Off-centre actors at either screen edge still receive protection.
		# Reject off-camera units before projecting to avoid focusing on
		# actors walking by behind the camera.
		guard_scan-=dt
		if reset or guard_scan<=.0:
			guard_scan=.046
			guard_z=INF
			var viewport=cam.get_viewport().get_visible_rect().size
			var limit=clampf(.427*viewport.x/maxf(1.,viewport.y),.46,1.3)
			for u in g.units:
				if u.hp<=.0 or u.ship or u.garrison or !is_instance_valid(u.node):continue
				var offset=eye-u.node.position
				var depth=offset.dot(direction)
				if depth<1.38 or depth>near_edge+2.:continue
				var x=absf(offset.dot(cam.basis.x))
				if x>limit*depth+.22:continue
				var y=offset.dot(cam.basis.y)
				var h=.98 if u.hero else .647
				if y<-.429*depth-.14 or y>.429*depth+h:continue
				var edge0=depth-height*h-.317
				# Ease units across the perimeter, avoiding focus pulls by a
				# weapon tip that shows for one frame.
				var edge=maxf(x-limit*depth,maxf(-y-.426*depth,y-h-.426*depth))
				guard_z=minf(guard_z,lerpf(edge0,near_edge+1.,smoothstep(-.295,.212,edge)))
		near_edge=minf(near_edge,guard_z)
		var tower=g.combat.watch.selected() if g.combat and g.combat.watch else null
		if tower:
			pinned=tower.tower.get_instance_id()
			var front=(eye-tower.tower.position).dot(direction)-height*3.92-.81
			# Keep the blur on a returning silhouette until it is solid
			# enough to become the new subject. Never focus empty air.
			near_edge=lerpf(minf(near_edge,front),near_edge,smoothstep(.027,.42,fraction(tower.tower)))
		elif g.village and g.village.selected:
			var site=g.village.visuals.get(g.village.selected)
			if site and is_instance_valid(site.node):
				pinned=site.node.get_instance_id()
				var front=(eye-site.node.position).dot(direction)-height*2.35-1.11
				near_edge=lerpf(minf(near_edge,front),near_edge,smoothstep(.027,.42,fraction(site.node)))
			if site and is_instance_valid(site.foundation):foundation=site.foundation.get_instance_id()
		var vessel=g.fleet.selected() if g.fleet and g.fleet.current else null
		if vessel:
			var deck=w.up(vessel.p)*(w.R+vessel.alt+.18)
			near_edge=minf(near_edge,(eye-deck).dot(direction)-1.046)
			if vessel.air:
				var upper=w.up(vessel.p)*(w.R+vessel.alt+3.0)
				if cam.is_position_in_frustum(upper):near_edge=minf(near_edge,(eye-upper).dot(direction)-1.05)
		if g.get("scout") and g.scout.selected and g.climate:
			var upper=w.up(g.scout.p)*(w.R+g.scout.lift+2.34)
			if cam.is_position_in_frustum(upper):
				var front=(eye-upper).dot(direction)-.872
				near_edge=lerpf(minf(near_edge,front),near_edge,smoothstep(.026,.43,g.climate.scout_fade))
	else:guard_scan=.0
	# Keep the menu flight unchanged. During play the 3D depth pass
	# reaches maximum softness sooner and rolls off into the globe view.
	var plane=clampf(near_edge,.75,12.5 if flyby else 27.)
	# A ramp that is longer by some factor and stronger by its square bends the
	# same way at its start: ground and roofs stay as they are, and a lantern
	# goes on getting softer until it is close to the lens. A little above the
	# square, because the engine takes the same few samples over a wider circle
	# and would leave palms at the lower edge crisper. Past .5 that shows.
	var reach=lerpf(.436,.5,smoothstep(12.,25.,distance))
	var width=maxf(.97,plane*(.588 if flyby else reach))
	var gain=lerpf(CLOSE_POWER,NORMAL_POWER,smoothstep(9.,27.,distance))*pow(reach/.436,2.65)*(1.-smoothstep(38.,AIR_END,distance))
	if distance>=TACTICAL_END and !airborne():gain=.0
	if flyby:gain=.161*(1.-smoothstep(10.,22.1,distance))
	if close_lens and !flyby:
		# only leaves that nearly touch the lens go soft. The ground at
		# the lower edge of the frame stays sharp, and a high camera sees no blur.
		plane=clampf(minf(plane,minf(4.,terrain_z*.2)),.5,4.)
		width=maxf(.6,plane*.5)
		gain=.10*(1.-smoothstep(16.,26.,distance))
	var instant=reset or depth_plane<=.0
	var k=1. if instant else 1.-exp(-dt*8.46)
	var speed=k if plane>depth_plane else 1.-pow(1.-k,2.4)
	depth_plane=lerpf(depth_plane,plane,speed)
	# A rapid zoom in can outrun the damped focus. Never let the old
	# plane cross the subject while the rest of the lens catches up.
	if !flyby:depth_plane=minf(depth_plane,subject)
	lens_width=lerpf(lens_width,width,speed)
	var exposure=k if instant or flyby else 1.-exp(-dt*5.36)
	lens_gain=lerpf(lens_gain,gain,exposure)
	if lens_gain<.00076 and gain==.0:lens_gain=.0
	if attr.dof_blur_near_enabled!=(lens_gain>.0):attr.dof_blur_near_enabled=lens_gain>.0
	if lens_gain<=.0:return
	if absf(attr.dof_blur_near_distance-depth_plane)>.002:attr.dof_blur_near_distance=depth_plane
	if absf(attr.dof_blur_near_transition-lens_width)>.002:attr.dof_blur_near_transition=lens_width
	if absf(attr.dof_blur_amount-lens_gain)>.00008:attr.dof_blur_amount=lens_gain

# The blur costs a pass over the whole picture. High up it only runs while
# something in the air is close enough to need it.
func airborne():
	if g.lanterns and g.lanterns.nearest<depth_plane:return true
	var ship=g.climate.balloon if g.climate else null
	return is_instance_valid(ship) and ship.is_visible_in_tree() and (cam.position-ship.position).dot(cam.basis.z)<depth_plane

# MultiMesh trees share a draw. Move only blocked silhouettes into a small
# reusable set of individual meshes so they can be alpha blended. Leave
# shadowing, tree felling and terrain deformation in the forest's control.
var cells={}
var copse={}
var scenic=false
var roots=[]
var prior=[]
var cache=Transform3D.IDENTITY
var sampled_rev=-1
var sampled_foot=false
var sampled_count=-1
var fixtures={}
var mounted_lights={}
var sampled_pin=-1
var sampled_frame=-1
var verify=.0
var farthest=.0
var extra_x=.0
var enabled=false
var bounds={}
var spare=[]
var masks={}
var solid={}
var clock=.0
var painter

func cut(mesh,amount,base=.0):
	if painter:painter.apply(mesh,amount,base)
	else:mesh.transparency=lerpf(base,1.,amount)

# Report the effective transparency of an opaque-coverage transition as
# well as the native opacity on a translucent leaf, trail, or worn tool.
func opacity(mesh):
	if mesh.has_meta("sight_switch"):
		var state=mesh.get_meta("sight_switch")
		return lerpf(mesh.transparency,1.,state[2])
	return mesh.transparency

func handoff(node,meshes=[]):
	if !is_instance_valid(node):return
	if solid.has(node.get_instance_id()):
		release_structure(node)
		return
	for mesh in meshes if !meshes.is_empty() else node.find_children("*","MeshInstance3D",true,false):
		if !is_instance_valid(mesh) or !mesh.has_meta("sight_switch"):continue
		var amount=opacity(mesh)
		release_coat(mesh)
		mesh.transparency=amount

func shade_only(mesh,amount):
	if painter:painter.apply(mesh,amount,.0,true)
	else:mesh.transparency=amount

func release_coat(mesh):
	if painter:painter.remove(mesh)

var view=Transform3D.IDENTITY
var rays=[]
var framed=Vector2.ZERO
var counter=0

func index_scenery():
	for i in w.props.size():
		var o=w.props[i]
		if o.size<.24:continue
		var cell=Vector2i((o.p*.25).floor())
		if !cells.has(cell):cells[cell]=[]
		cells[cell].append(i)
		if !bounds.has(o.kind):bounds[o.kind]=o.mm.mesh.get_aabb()
	for row in g.climate.woods:
		var cell=Vector2i((row.p*.25).floor())
		if !copse.has(cell):copse[cell]=[]
		copse[cell].append(row)
	for mat in w.plant_mats.values():mat.set_shader_parameter("sight_mask",true)
	# Roof lanterns and the braziers flanking each entrance have separate
	# roots. Link their visual cutaway to the matching structure.
	var posts=[]
	posts.append_array(g.world.homes)
	for gate in g.gates:
		posts.append(gate.p)
		fixtures[gate.p]=[gate.orb]
	for row in g.dwellings:posts.append(row.p)
	for lamp in g.climate.lamps:
		if lamp.has("tower"):continue
		var place0=null
		var closest=.34 if !lamp.burn else 2.179
		for p in posts:
			var d=p.distance_squared_to(lamp.p)
			if d<closest:
				place0=p
				closest=d
		if place0!=null:
			if !fixtures.has(place0):fixtures[place0]=[]
			fixtures[place0].append(lamp.node)
			mounted_lights[lamp.node.get_instance_id()]=true

func add_ray(pt,r,distance):
	if pt==null:return
	var ray=view*pt
	var z=-ray.z
	if z<1.38 or z>distance*1.35:return
	var x=ray.x/z
	var y=ray.y/z
	if absf(x)>.61 or absf(y)>.34:return
	for old in rays:
		if absf(old.x-x)+absf(old.y-y)<.016 and absf(old.z-z)<.27:return
	rays.append(Vector4(x,y,z,r))
	farthest=maxf(farthest,z)
	extra_x=maxf(extra_x,absf(x))

func block_level(t,box,tree=false,site=false):
	# Only something right in front of the lens steps aside. People who walk
	# behind a tree never clear it: with a whole company on the march the
	# trees blinked in and out all over the hill while the view stood still.
	# A roof or crown has a wider silhouette than the trunk below it.
	var size0=t.basis.x.length()
	if size0<.19:return .0
	var radius=maxf(box.size.x,box.size.z)*size0*.467
	var center=box.get_center()
	var bottom=box.position.y+box.size.y*(.513 if tree else .113)
	var top=box.end.y-box.size.y*.107
	var foot=view*(t*Vector3(center.x,bottom,center.z))
	var head=view*(t*Vector3(center.x,top,center.z))
	var depth=-(foot.z+head.z)*.5
	if depth< -radius or depth>previous_distance*1.43:return .0
	if absf(head.x)>depth*.682+radius+.92:return .0
	var level=.0
	if depth<2.66:
		var cover=Vector2(foot.x,foot.y).lerp(Vector2(head.x,head.y),.5)
		level=(1.-smoothstep(radius,radius+1.23,cover.length()))*(1.-smoothstep(1.16,2.66,depth))
	if scenic:return level
	# A house drifting over the centre of an empty map is scenery. Only
	# open it when the near face crowds the lens in a close tactical shot.
	var close=1.-smoothstep(9.4,12.25,previous_distance)
	var reach=2.83+close*2.39
	var front=-maxf(foot.z,head.z)-radius*.28
	if front<=reach and close>.0 and depth<minf(previous_distance*.69,5.28):
		var span=maxf(radius*2.,Vector2(foot.x,foot.y).distance_to(Vector2(head.x,head.y)))
		var fill=smoothstep(.363,.579,span/maxf(.38,depth))
		var nearest=Geometry2D.get_closest_point_to_segment(Vector2.ZERO,Vector2(foot.x,foot.y),Vector2(head.x,head.y)).length()
		level=maxf(level,close*fill*(1.-smoothstep(radius*.67,radius+.196,nearest)))
	return clampf(level,.0,1.)

func mask(i,alpha):
	var o=w.props[i]
	if !masks.has(i):
		var proxy
		if spare.is_empty():
			proxy=MeshInstance3D.new()
			g.board.add_child(proxy)
		else:proxy=spare.pop_back()
		var tint=o.tint
		proxy.mesh=o.mm.mesh
		proxy.material_override=w.plant_mats[o.get("skin",o.kind.resource_path)]
		proxy.set_instance_shader_parameter("sight_tint",Vector3(tint.r,tint.g,tint.b))
		proxy.visible=true
		var color=tint
		color.a=.0
		o.mm.set_instance_color(o.id,color)
		masks[i]={"o":o,"mesh":proxy,"tint":tint,"alpha":.0,"goal":.0,"flow":.0,"hold":.0}
	masks[i].goal=alpha

# A pair of thresholds and a short linger prevent needles and roof edges
# toggling the entire object. A held obstruction exits completely, never
# a stationary transparent ghost. Reverse the same curve if the eye moves.
func level(item,dt,reset):
	var active=item.goal>.20 or (item.flow>.0 and item.goal>.039)
	if active:item.hold=.151
	elif reset:item.hold=.0
	else:item.hold=maxf(.0,item.hold-clampf(dt,.0,.075))
	var hide=item.hold>.0
	if reset:item.flow=1. if hide else .0
	else:item.flow=Passage.progress(item.flow,item.hold,dt)
	item.alpha=smoothstep(.0,1.,item.flow)

func release_prop(o,i):
	var item=masks.get(i)
	if !item:return .0
	o.mm.set_instance_color(o.id,item.tint)
	release_coat(item.mesh)
	item.mesh.visible=false
	spare.append(item.mesh)
	masks.erase(i)
	return item.alpha

func fade_prop(i,item,dt,reset):
	var o=item.o
	var mesh=item.mesh
	mesh.transform=o.view_pose if o.has("view_pose") else o.mm.get_instance_transform(o.id)
	level(item,dt,reset)
	# "staged": a story scene has taken this plant off its set.
	if item.flow<=.0 or o.get("cleared",false) or o.has("staged") or mesh.basis.x.length()<.05:
		release_prop(o,i)
		return
	cut(mesh,item.alpha)
	mesh.visible=item.alpha<1.

func fraction(node):
	if !is_instance_valid(node):return .0
	var item=solid.get(node.get_instance_id())
	return item.alpha if item else .0

func release_structure(node):
	if !is_instance_valid(node):return .0
	var id=node.get_instance_id()
	var item=solid.get(id)
	if !item:return .0
	# Physics reads each mesh's current opacity as its initial value.
	# Restore the normal visibility layers before handing off ownership.
	for row in item.parts:
		if !is_instance_valid(row.mesh):continue
		if row.hidden:row.mesh.layers=row.layer
		release_coat(row.mesh)
		row.mesh.transparency=lerpf(row.original,1.,item.alpha)
	solid.erase(id)
	return item.alpha

# Building a frame, changing a roof and fading the whole structure can
# share the same frame. Keep the construction layer separate from the
# camera layer, including an annex added underneath an existing child.
func panel(node,mesh,alpha):
	var item=solid.get(node.get_instance_id())
	if !item:
		mesh.transparency=alpha
		return
	var current=null
	for row in item.parts:
		if is_instance_valid(row.mesh) and row.mesh==mesh:
			current=row
			break
	if !current:
		current={"mesh":mesh,"original":alpha,"applied":alpha,"hidden":false,"layer":mesh.layers}
		item.parts.append(current)
		item.count=-1
	current.original=alpha
	cut(mesh,item.alpha,alpha)
	current.applied=mesh.transparency
	if item.flow>=1. and !current.hidden:
		current.hidden=true
		current.layer=mesh.layers
		mesh.layers=0

func group(node,amount,master=null,u=null):
	if !is_instance_valid(node):return null
	var key=node.get_instance_id()
	var item=solid.get(key)
	if amount<.035 and !item:return null
	if !item:
		item={"node":node,"parts":[],"alpha":.0,"flow":.0,"hold":.0,"goal":.0,"count":-1,"unit":u}
		solid[key]=item
	if item.count!=node.get_child_count():
		# A workshop may add an annex while the main hall is cut away.
		item.count=node.get_child_count()
		var known={}
		for row in item.parts:
			if is_instance_valid(row.mesh):known[row.mesh]=true
		var all=node.find_children("*","GeometryInstance3D",true,false)
		if node is GeometryInstance3D:all.append(node)
		for mesh in all:
			if !known.has(mesh):
				item.parts.append({"mesh":mesh,"original":mesh.transparency,"applied":mesh.transparency,"hidden":false,"layer":mesh.layers})
	if master and item.flow<=.0:
		item.flow=master.flow
		item.alpha=master.alpha
		item.hold=master.hold
	item.goal=maxf(item.goal,amount)
	return item

func structure(o,p,tree=false):
	if !is_instance_valid(o) or !o.visible or p.distance_squared_to(framed)>154. or !o.get_child_count():return null
	if o.get_instance_id()==pinned or o.get_instance_id()==foundation:return null
	var gap=framed.distance_squared_to(p)
	if gap<(.28 if tree else .92):return null
	# Measure the subject area in metres near latitudes where cells
	# compress. The cage centred under the cursor must remain clickable.
	if !tree and gap<4. and (w.up(framed)-w.up(p)).length_squared()*w.R*w.R<.999:return null
	var m=o.get_child(0)
	if !(m is MeshInstance3D):return null
	var amount=block_level(m.global_transform,m.get_aabb(),tree,!tree)
	var item=group(o,amount)
	if item and !tree and fixtures.has(p):
		for part in fixtures[p]:group(part,amount,item)
	return item

func fade_solid(i,item,dt,reset):
	if !is_instance_valid(item.node):
		solid.erase(i)
		return
	var unit=item.unit
	if unit and (unit.hp<=.0 or unit.air>.0 or unit.ragdoll):
		release_structure(item.node)
		return
	level(item,dt,reset)
	if unit and is_instance_valid(unit.body):
		unit.body.set_instance_shader_parameter("fall_visibility",1.-item.alpha)
	# Repair benches can enter and leave an already hidden structure
	# without changing its number of direct children. Discard dead rows.
	for n in range(item.parts.size()-1,-1,-1):
		var row=item.parts[n]
		var mesh=row.mesh
		if !is_instance_valid(mesh):
			item.parts.remove_at(n)
			continue
		# Read updates from native landing, assembly and reload animations.
		# Never overwrite a light's own fade, an empty bow or a hidden ring.
		if mesh.has_meta("shaft_alpha"):row.original=mesh.get_meta("shaft_alpha")
		elif absf(mesh.transparency-row.applied)>.0001:row.original=mesh.transparency
		var a=lerpf(row.original,1.,item.alpha)
		if painter or absf(mesh.transparency-a)>.000001:cut(mesh,item.alpha,row.original)
		row.applied=mesh.transparency
		if item.flow>=1. and !row.hidden:
			row.layer=mesh.layers
			row.hidden=true
			mesh.layers=0
		elif row.hidden and item.flow<1.:
			mesh.layers=row.layer
			row.hidden=false
	if item.flow<=.0:solid.erase(i)

func scan(distance,flyby):
	view=cam.transform.affine_inverse()
	framed=last
	rays.clear()
	roots.clear()
	farthest=3.0 if scenic else 5.55
	extra_x=.26
	var near_actor=false
	if !flyby and !scenic:
		for u in g.chosen:
			if rays.size()>=14:break
			if u.ship or u.hp<=.0 or u.p.distance_squared_to(last)>distance*distance*.83:continue
			if u.p.distance_squared_to(last)<.81:near_actor=true
			roots.append(w.spot(u.p))
			add_ray(u.node.position+w.up(u.p)*(.391 if u.hero else .233),.255,distance)
			if u.foe and u.foe_type=="unit" and rays.size()<9:
				var target=g.by_id(u.foe)
				if target and !target.ship and !target.veil:add_ray(w.spot(target.p,.339),.19,distance)
		# Selecting a staffed lookout clears the ordinary unit selection.
		# Retain a ray to its sentry only in a close tactical shot. Do not
		# add to roots, so the usual 5.22 m near-face cutoff stays absolute.
		if distance<=9.4 and g.expedition and g.combat and g.combat.watch and g.combat.watch.focused:
			var watch=g.combat.watch.selected()
			if watch and watch.gunner and watch.p.distance_squared_to(last)<9.:
				for guard in g.combat.watch.crew.people(watch):
					add_ray(guard.node.position+w.up(guard.p)*.295,.222,distance)
		if g.fleet and g.fleet.selected():
			var craft=g.fleet.selected()
			add_ray(w.up(craft.p)*(w.R+craft.alt+.28),.476,distance)
		if g.armed!="" and g.pointed!=null:add_ray(w.spot(g.pointed,.193),.267,distance)
	# Motion and view changes invalidate the small local candidate set.
	# Hold a stationary shot without rescanning every tree every frame.
	var art_count=g.outposts.records.size()+g.climate.towers.size()
	if g.village:art_count+=g.village.sites.size()
	if verify>.0 and enabled and sampled_foot==near_actor and sampled_pin==pinned and sampled_frame==foundation and sampled_count==art_count and sampled_rev==w.revision and w.edits.is_empty() and prior.size()==rays.size() and cache.origin.distance_squared_to(cam.position)<.0049 and cache.basis.z.distance_squared_to(cam.basis.z)<.000064:
		var stable=true
		for i in rays.size():
			var delta=prior[i]-rays[i]
			if absf(delta.x)+absf(delta.y)>.0058 or absf(delta.z)>.078:
				stable=false
				break
		if stable:return
	verify=.428
	counter+=1
	enabled=true
	sampled_count=art_count
	sampled_foot=near_actor
	sampled_pin=pinned
	sampled_frame=foundation
	sampled_rev=w.revision
	prior=rays.duplicate()
	cache=cam.transform
	for i in masks:masks[i].goal=.0
	for i in solid:solid[i].goal=.0
	var eye=w.coords(cam.position)
	var chip=2.12+minf(5.1,distance*(.086+extra_x*.918))
	var lo=Vector2i(((eye.min(last)-Vector2.ONE*chip)*.25).floor())
	var hi=Vector2i(((eye.max(last)+Vector2.ONE*chip)*.25).floor())
	for x in range(lo.x,hi.x+1):
		for y in range(lo.y,hi.y+1):
			var cell=Vector2i(x,y)
			for row in copse.get(cell,[]):
				if !row.get("cleared",false):structure(row.node,row.p,row.kind=="oak")
			for i in cells.get(cell,[]):
				var o=w.props[i]
				if o.get("cleared",false) or o.has("staged"):continue
				var range2=o.p.distance_squared_to(last)
				if o.small:
					if range2>8.6 or distance>13.:continue
				# Preserve an inspected tree, but never let it turn opaque
				# exactly when a selected follower crosses under its trunk.
				elif range2<.15 and !near_actor:continue
				var t=o.view_pose if o.has("view_pose") else o.mm.get_instance_transform(o.id)
				var local=view*t.origin
				var broad=1.27*o.size+.785
				if -local.z>farthest+broad or local.z>broad or absf(local.x)>broad-local.z*extra_x:continue
				var amount=block_level(t,bounds[o.kind],o.kind==w.trees or o.kind==w.oak)
				if amount>.049:mask(i,amount)
	for gate in g.gates:structure(gate.node,gate.p)
	for row in g.climate.towers:
		var cover=structure(row.tower,row.p)
		if !cover:continue
		group(row.node,cover.goal,cover)
		for seat in ([row]+row.mates if row.get("gunner",0) else []):
			if seat.station=="approaching":continue
			var u=g.by_id(seat.gunner)
			if u and u.garrison:group(u.node,cover.goal,cover,u)
	for lamp in g.climate.lamps:
		if lamp.has("tower") or !is_instance_valid(lamp.node) or !lamp.node.visible or lamp.p.distance_squared_to(framed)>128.:continue
		if mounted_lights.has(lamp.node.get_instance_id()) or lamp.p.distance_squared_to(framed)<.55:continue
		var amount=block_level(lamp.node.global_transform,AABB(Vector3(-.26,-.04,-.26),Vector3(.52,.866,.52)))
		if amount>.031:group(lamp.node,amount)
	for row in g.outposts.records:
		if row.alive and row.kind!="stockade":structure(row.node,row.p)
	if g.village:
		for row in g.village.sites:
			if row.state=="ruin":continue
			var art=g.village.visuals.get(row.id)
			if !art:continue
			var cover=structure(art.node,row.p) if row.kind!="lookout" else null
			if is_instance_valid(art.foundation):
				if cover:group(art.foundation,cover.goal,cover)
				else:structure(art.foundation,row.p)

func reveal(dt,distance,reset,flyby):
	clock-=dt
	verify-=dt
	if masks.is_empty() and solid.is_empty() and distance>23.28:
		enabled=false
		return
	var title=flyby or g.front or g.state=="menu"
	if scenic!=title:
		scenic=title
		verify=.0
		clock=.0
	if reset or clock<=.0:
		clock=.063
		if distance<23.28:scan(distance,flyby)
		else:
			enabled=false
			for i in masks:masks[i].goal=.0
			for i in solid:solid[i].goal=.0
	if !masks.is_empty():
		for i in masks.keys():fade_prop(i,masks[i],dt,reset)
	if !solid.is_empty():
		for i in solid.keys():fade_solid(i,solid[i],dt,reset)
