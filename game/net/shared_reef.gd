extends Node3D

# Coral reefs in the clear shallows of the shared maps. For the eye only: they lie
# under the sea, nothing asks for them, boats pass over. Settled once for one tribe
# and turned with the land, so everybody has the same.
const Maps=preload("res://net/shared_maps.gd")
const PAINT=preload("res://reef.gdshader")
# n      reefs for each tribe, along the coasts and in the bays
# small  single heads of coral out on the sand beside them
# mix    how often each of the three reefs comes: gold and violet, rose and amber, blue and green
# tone   brightness, below 1 for a grey sky
# Only where the water is light and shallow: on a dark slope a reef looks like a stain.
const GARDENS={
	"coral_ring":{"n":11,"small":10,"mix":[3,3,3],"tone":1.},
	"trade_winds":{"n":9,"small":8,"mix":[3,2,3],"tone":1.}}
const FAR=62.           # metres from the camera; beyond that nobody sees a reef (also in reef.gdshader)
const CELL=26.          # metres of sea in one draw group
const TOP=.18           # the highest coral of a reef stays so far under the still sea. (Stones that
                        # come out were tried: from far they are dark things that float.)
const LONG=2.9          # half the length of a reef of size 1, along the coast
const BROAD=1.8
const SMALL=3           # from this number on the meshes are single heads, not reefs
static var meshes=[]
static var highs=[]     # height of each mesh over its foot
var g
var w
var paint
var groups=[]           # [node, its middle]
var places=[]           # [point, mesh, size, way it lies on the chart, height of the bed]
var last=-1.

static func grows(id:String)->bool:return GARDENS.has(id)

func _init(game):
	g=game
	w=g.world
	name="CoralGardens"
	g.board.add_child(self)
	var plan=GARDENS[w.match_map.id]
	settle(plan)
	if DisplayServer.get_name()=="headless":return
	if meshes.is_empty():
		for i in 5:
			var garden=Garden.new()
			meshes.append(garden.build(i))
			highs.append(garden.high)
	paint=ShaderMaterial.new()
	paint.shader=PAINT
	paint.render_priority=-3 # first of all that lies on the sea: wakes, foam and fish go over it
	paint.set_shader_parameter("field",w.tex)
	for key in ["currents","map_ocean"]:paint.set_shader_parameter(key,w.sea_mat.get_shader_parameter(key))
	show_gardens(plan)

static func dice(i:int,k:int)->float:
	var n=posmod(i*7919+k*104729+(i*i+k)*31,99991)
	return float(posmod(n*n%99991*37+n*211+k*4051,99991))/99991.

# --- where they grow -------------------------------------------------------------

# Metres to the nearest land and the way along that coast; nothing if it is too near.
func coast(q:Vector2,way:Array):
	var sum=Vector2.ZERO
	var near=99.
	for r in [2.6,3.6,4.8,6.2,8.,10.]:
		for i in 16:
			var d=Vector2.from_angle(i*TAU/16.)
			if w.altitude(Maps.turn(way,q+d*r))>.0:
				sum+=d/(r*r)
				near=minf(near,r)
	return [near,sum.orthogonal().angle() if sum.length()>.001 else .0]

# Deep enough all over, for this shape.
func bed(q:Vector2,way:Array,angle:float,axes:Vector2,least:float,most:float)->bool:
	for i in 12:
		var d=Vector2.from_angle(i*TAU/12.)
		var h=w.altitude(Maps.turn(way,q+(d*axes).rotated(angle)))
		if h>least or h<most:return false
	return true

func settle(plan):
	var m=w.match_map
	var ways:Array=Maps.TURNS[m.turn]
	var shore=float(m.shore)
	var got=[]
	var singles=0
	var reefs=0
	var sum=plan.mix[0]+plan.mix[1]+plan.mix[2]
	var part=[.0,.0,.0]
	# First the reefs, near a coast or in a bay and never out in the middle where the
	# boats go; then single heads on the sand not far from them.
	for i in 20000:
		var single=reefs>=plan.n or i>=15000
		if single and singles>=plan.small:break
		var p=Vector2(dice(i,1)*2.-1.,dice(i,2)*2.-1.)*Vector2(minf(shore,70.),50.)
		var size=lerpf(.86,1.22,dice(i,3)) if !single else lerpf(.7,1.15,dice(i,3))
		var fold=Maps.fold(m,p)
		if fold[1]<(1.6 if single else LONG*size+.5):continue
		var q=Vector2(fold[0]).snappedf(1./64.)
		var h=w.altitude(Maps.turn(ways[0],q))
		# On the light shelf.
		var most=-.92 if i<5000 else (-1.1 if i<8000 else -1.35)
		if single:most=-1. # small and alone they are only a stain on the darker slope
		if h>-.36 or h<most:continue
		# The coasts of the tribes are not alike to the last metre: deep nowhere.
		if ways.any(func(way):return absf(w.altitude(Maps.turn(way,q))-h)>.3):continue
		# Not into its own picture on the other side of the line between two tribes.
		var apart=INF
		for k in range(1,ways.size()):apart=minf(apart,Maps.turn(ways[k],q).distance_to(Maps.turn(ways[0],q)))
		if apart<(2.4 if single else 2.*LONG*size+.8):continue
		if single:
			var next=INF
			for o in got:next=minf(next,o[0].distance_to(q)-(LONG*o[2] if o[1]<SMALL else .0))
			if next<1.1 or next>4.2 and reefs>0:continue
			if !bed(q,ways[0],.0,Vector2.ONE*.8,-.28,most-.12):continue
			got.append([q,SMALL+singles%2,size,dice(i,6)*TAU,h])
			singles+=1
			continue
		if got.any(func(o):return o[0].distance_to(q)<(LONG+.4)*(size+o[2])):continue
		var at=coast(q,ways[0])
		if at[0]<3. or at[0]>(6.5 if i<4000 else 8.5):continue
		var angle=at[1]+lerpf(-.35,.35,dice(i,4))
		if !bed(q,ways[0],angle,Vector2(LONG,BROAD)*size*1.05,-.27,most-.12):continue
		# Every reef its own two colours; the kinds take turns by their share.
		var which=0
		for k in 3:
			part[k]+=float(plan.mix[k])/sum
			if part[k]>part[which]:which=k
		part[which]-=1.
		got.append([q,which,size,angle,h])
		reefs+=1
	for o in got:
		for way in ways:
			var at=Maps.turn(way,o[0])
			places.append([at,o[1],o[2],(Maps.turn(way,o[0]+Vector2.from_angle(o[3]))-at).angle(),o[4]])

# --- the picture ------------------------------------------------------------------

func show_gardens(plan):
	var cells={}
	for i in places.size():
		var key=[Vector2i((places[i][0]/CELL).floor()),places[i][1]]
		if !cells.has(key):cells[key]=[]
		cells[key].append(i)
	for key in cells:
		var list=cells[key]
		var pool=MultiMesh.new()
		pool.transform_format=MultiMesh.TRANSFORM_3D
		pool.use_custom_data=true
		pool.mesh=meshes[key[1]]
		pool.instance_count=list.size()
		var middle=Vector3.ZERO
		for i in list:middle+=w.up(places[i][0])*w.R/list.size()
		for n in list.size():
			var i=list[n]
			var o=places[i]
			var f:Basis=w.frame(o[0])
			var tall=o[2]*lerpf(.88,1.06,dice(i,8))
			# On the bed where that is deep enough, else a little sunk into it.
			var foot=-highs[o[1]]*tall-lerpf(TOP,TOP+.12,dice(i,9))
			foot-=clampf((-.95-o[4])*.22,.0,.28)
			if o[1]>=SMALL:foot-=.08
			var basis=f.rotated(f.y,-o[3]).scaled_local(Vector3(o[2],tall,o[2]))
			pool.set_instance_transform(n,Transform3D(basis,f.y*(w.R+foot)-middle))
			pool.set_instance_custom_data(n,Color(plan.tone*lerpf(.90,1.12,dice(i,7)),.0,dice(i,10),.0))
		var node=MultiMeshInstance3D.new()
		node.multimesh=pool
		node.material_override=paint
		node.position=middle
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.extra_cull_margin=.5
		add_child(node)
		groups.append([node,middle])

func render(t:float):
	if paint==null:return
	# Only what is near and on this side of the world. With no reef in sight the card
	# need not copy the picture of the sea for them.
	var eye:Vector3=g.cam.global_position
	var reach=minf(sqrt(maxf(.0,eye.length_squared()-w.R*w.R))+4.,FAR)+CELL*.6
	for o in groups:o[0].visible=o[1].distance_squared_to(eye)<reach*reach
	if t==last:return
	last=t
	g.water.upload(paint,t)
	paint.set_shader_parameter("field",w.tex)
	paint.set_shader_parameter("climate",g.climate.state)

# --- the corals -------------------------------------------------------------------

# One reef: heads of coral close together on a low dark rock, the big ones in the
# middle, small ones at the edge, two leading colours, open sand between and around.
class Garden:
	const ROCK=Color("3b3834")
	const WEED=Color("434d34")
	const GOLD=[Color("a58546"),Color("e6d5a8")]
	const VIOLET=[Color("8a4fb8"),Color("d6b2f0")]
	const ROSE=[Color("d04e72"),Color("fbc4cc")]
	const AMBER=[Color("c26f3c"),Color("f0bd86")]
	const BLUE=[Color("5b6aa6"),Color("c9d2f2")]
	const GREEN=[Color("6f9440"),Color("bfd382")]
	const CREAM=[Color("937c4e"),Color("d8c292")]
	const PLUM=[Color("ac3868"),Color("e88cac")]
	# The two leading colours of each reef, the quiet ones between them, and what grows.
	const LOOKS=[
		[GOLD,VIOLET,[CREAM,GREEN],["horn","horn","brain","knobs","horn","fan","brain","horn","knobs"]],
		[ROSE,AMBER,[CREAM,CREAM],["horn","knobs","horn","brain","brain","horn","pipes","horn","fan"]],
		[BLUE,GREEN,[CREAM,PLUM],["horn","brain","horn","knobs","horn","brain","fan","horn","knobs"]],
		[CREAM,ROSE,[GREEN,GOLD],["brain","knobs","horn","horn","knobs","brain"]],
		[BLUE,ROSE,[GREEN,CREAM],["horn","brain","knobs","horn","brain","knobs"]]]
	const SIZES=[.46,.44,.40,.38,.36,.34,.34,.32,.31,.30,.30,.28,.28,.27,.26,.25,.25,.24,.23,.22,.22,.21,.20,.20,.19,.18,.18,.17,.16,.16,.15,.15,.14,.14]
	var pos=PackedVector3Array()
	var normal=PackedVector3Array()
	var ink=PackedColorArray()
	var skin=PackedVector2Array()
	var bend=PackedVector2Array()
	var indices=PackedInt32Array()
	var rng=RandomNumberGenerator.new()
	var plain=0             # 0 all of it, 1 and 2 simpler for further away
	var spots=[]            # [place on the rock, radius, what, colours]
	var high=.0
	var mark=.0             # what the shader does with it: 0 plain, 1 furrows, 2 rock
	var groove=Vector2.ZERO

	func put(p:Vector3,n:Vector3,c:Color,sway=.0,alpha=1.)->int:
		var l=c.srgb_to_linear()
		l.a=alpha
		pos.append(p)
		normal.append(n.normalized())
		ink.append(l)
		skin.append(Vector2(p.x,p.z)+groove)
		bend.append(Vector2(sway,mark))
		if mark<2.:high=maxf(high,p.y)
		return pos.size()-1

	func quad(a,b,c,d):indices.append_array(PackedInt32Array([a,b,c,a,c,d]))

	func ring(a:int,b:int,n:int):
		for j in n:quad(a+j,a+(j+1)%n,b+(j+1)%n,b+j)

	# A round limb through these points with a blunt pale end.
	func limb(line:Array,thick:Array,shades:Array,sides:int,sway=.0):
		var start=pos.size()
		var side=Vector3.RIGHT
		for i in line.size():
			var dir=(line[mini(i+1,line.size()-1)]-line[maxi(0,i-1)]).normalized()
			side=(side-dir*side.dot(dir)).normalized()
			var over=dir.cross(side)
			var t=float(i)/(line.size()-1)
			for j in sides:
				var a=TAU*j/sides
				var d=side*cos(a)+over*sin(a)
				put(line[i]+d*thick[i],d+dir*t*.5,shades[i],sway*t)
		var end=line[-1]+(line[-1]-line[-2]).normalized()*thick[-1]*1.3
		var tip=put(end,line[-1]-line[-2],shades[-1],sway)
		for i in line.size()-1:ring(start+i*sides,start+(i+1)*sides,sides)
		var n=start+(line.size()-1)*sides
		for j in sides:indices.append_array(PackedInt32Array([n+j,n+(j+1)%sides,tip]))

	# Staghorn: a thicket of forked branches, all ways, in an uneven patch.
	func horn(at:Vector3,r:float,c:Array):
		var n=roundi(lerpf(9.,30.,smoothstep(.14,.46,r)))
		var tall=r*.42+.12
		var body:Color=c[0]
		var turn=rng.randf()*TAU
		var flow=Vector3(cos(turn),.0,sin(turn))
		for i in n:
			var a=i*2.39996+rng.randf_range(-.7,.7)
			var out=sqrt((i+.4)/n)
			var spot=Vector3(cos(a),.0,sin(a))*out*r*.88
			spot=spot+flow*spot.dot(flow)*.28
			var b=rng.randf()*TAU
			var lean=(Vector3(cos(b),.0,sin(b))*rng.randf_range(.25,.95)+flow*.25+Vector3.UP).normalized()
			var l=tall*rng.randf_range(.72,1.12)*(1.-.28*out*out)
			var root=at+spot-Vector3.UP*.03
			var tip=root+lean*l
			var knee=root.lerp(tip,.52)+Vector3(-lean.z,.0,lean.x)*l*rng.randf_range(-.14,.14)
			var thick=rng.randf_range(.026,.036)
			var pale=body.lerp(c[1],rng.randf_range(.55,.95))
			limb([root,knee,tip],[thick*1.25,thick*(1.+.12*plain),thick*.62] if plain<2 else [thick*1.6,thick*1.5,thick*1.1],[body.darkened(.72),body.darkened(.16),pale],[5,4,3][plain])
			for k in 2:
				var e=b+(k*2-1)*rng.randf_range(.9,2.1)
				var m=l*rng.randf_range(.36,.58)
				var rise=rng.randf_range(.45,1.1)
				if plain==2:continue
				var from=root.lerp(knee,.72) if k else knee
				var to=from+Vector3(cos(e),rise,sin(e)).normalized()*m
				limb([from,to],[thick*.84,thick*.56],[body.darkened(.34),pale],[4,3,3][plain])

	# Brain coral: a heavy uneven dome, its furrows are drawn by the shader.
	func brain(at:Vector3,r:float,c:Array):
		r*=.86
		c=[c[0].lerp(CREAM[0],.42),c[1].lerp(CREAM[1],.42)] # big round things in full colour look like fruit
		var n=[20,12,8][plain]
		var m=[8,5,3][plain]
		var s=rng.randf()*TAU
		var flat=rng.randf_range(.52,.72)
		var start=pos.size()
		mark=1.
		groove=Vector2(rng.randf(),rng.randf())*7.
		for i in m+1:
			var phi=PI*.5*i/m*1.10
			for j in n:
				var a=TAU*j/n
				var d=Vector3(cos(a)*sin(phi),cos(phi),sin(a)*sin(phi))
				var lump=1.+(.12*sin(a*2.+s)+.07*sin(a*3.-s*2.))*sin(phi)+.03*sin(d.x*6.+s)*sin(d.z*6.)
				put(at+d*r*lump*Vector3(1.,flat,1.),d,c[0].darkened(.62*smoothstep(.45,1.05,phi/(PI*.5))).lerp(c[1],.30*maxf(.0,d.y)*d.y))
		mark=.0
		groove=Vector2.ZERO
		for i in m:ring(start+i*n,start+(i+1)*n,n)

	# Sea fans: two or three leaves behind each other, leaning, so that one sees their
	# faces from above too. They sway.
	func fan(at:Vector3,r:float,c:Array):
		var turn=rng.randf()*TAU
		for k in 3:
			var frame=Basis(Vector3.UP,turn+rng.randf_range(-.4,.4))*Basis(Vector3.RIGHT,rng.randf_range(.55,.95))
			var foot=at+Basis(Vector3.UP,turn)*Vector3(rng.randf_range(-.35,.35)*r,-.02,(k-1)*r*.52)
			var tall=r*[1.0,1.12,.80][k]
			var s=rng.randf()*TAU
			var n=[16,8,4][plain]
			var rows=[5,3,2][plain]
			var start=pos.size()
			for i in rows+1:
				var t=float(i)/rows
				for j in n+1:
					var a=lerpf(-1.12,1.12,float(j)/n)
					var edge=tall*(1.+.09*sin(a*5.+s)+.05*sin(a*11.))*(1.-.22*absf(a))
					var p=Vector3(sin(a)*edge*t,cos(a)*edge*t,.06*tall*sin(a*3.+s)*t+.14*tall*t*t)
					var rib=.5+.5*cos(j*PI) if plain==0 else .6
					put(foot+frame*p,frame*Vector3(.25*sin(a),.35,1.),c[0].darkened(.55*(1.-t)+.22*(1.-rib)).lerp(c[1],t*t*t*t*.75),t*t)
			for i in rows:
				for j in n:quad(start+i*(n+1)+j,start+i*(n+1)+j+1,start+(i+1)*(n+1)+j+1,start+(i+1)*(n+1)+j)

	# Tube sponges: thick open pipes of different length, dark inside.
	func pipes(at:Vector3,r:float,c:Array):
		var many=7 if r>.3 else 4
		for i in many:
			var a=i*2.39996+rng.randf()*.6
			var out=sqrt((i+.2)/many)
			var d=Vector3(cos(a),.0,sin(a))
			var root=at+d*out*r*.62
			var lean=(Vector3.UP+d*(.16+.34*out)).normalized()
			var l=(r*.85+.12)*rng.randf_range(.62,1.)*(1.-.40*out)
			var wide=r*rng.randf_range(.17,.23)
			var n=[9,6,4][plain]
			var start=pos.size()
			var side=lean.cross(Vector3.FORWARD).normalized()
			var over=lean.cross(side)
			for row in [[.0,.80,.66,1.],[.55,1.,.16,1.],[.93,1.12,-.25,1.],[1.,.98,-.40,.2],[.96,.70,.55,-1.],[.60,.55,.90,-1.]]:
				for j in n:
					var b=TAU*j/n
					var e=side*cos(b)+over*sin(b)
					put(root+lean*l*row[0]+e*wide*row[1],e*row[3]+lean*(1.-absf(row[3])),c[0].darkened(row[2]) if row[2]>=.0 else c[0].lerp(c[1],-row[2]))
			for k in 5:ring(start+k*n,start+(k+1)*n,n)

	# Finger coral: a low heap of round knobs.
	func knobs(at:Vector3,r:float,c:Array):
		var many=12 if r>.3 else 8
		var turn=rng.randf()*TAU
		for i in many:
			var a=turn+i*2.39996
			var out=sqrt((i+.3)/many)
			var wide=r*rng.randf_range(.20,.28)
			var tall=r*rng.randf_range(.42,.62)*(1.-.45*out*out)+wide*.3
			var p=at+Vector3(cos(a),.0,sin(a))*out*r*.86
			var n=[7,5,4][plain]
			var start=pos.size()
			for row in [[.0,.92,.0],[.62,1.,.25],[.90,.66,.8]]:
				for j in n:
					var b=TAU*j/n
					var e=Vector3(cos(b),.0,sin(b))
					put(p+e*wide*row[1]+Vector3.UP*tall*row[0],e*(1.-row[2]*.6)+Vector3.UP*row[2],c[0].darkened(.62*(1.-row[0])).lerp(c[1],.35*row[2]))
			var top=put(p+Vector3.UP*tall,Vector3.UP,c[0].lerp(c[1],.55))
			for k in 2:ring(start+k*n,start+(k+1)*n,n)
			for j in n:indices.append_array(PackedInt32Array([start+2*n+j,start+2*n+(j+1)%n,top]))

	# The rock they stand on: highest in the middle, its edge melts into the sand.
	func height(p:Vector2,axes:Vector2)->float:
		return .20*(1.-smoothstep(.0,1.05,(p/axes).length()))+.045*sin(p.x*3.7+1.)*sin(p.y*4.3+p.x)

	func rock(axes:Vector2):
		mark=2.
		var step=[.20,.29,.42][plain]
		var nx=ceili((axes.x+.5)*2./step)
		var ny=ceili((axes.y+.5)*2./step)
		var start=pos.size()
		var covers=[]
		for y in ny+1:
			for x in nx+1:
				var p=Vector2(x-nx*.5,y-ny*.5)*step
				var d=INF
				for s in spots:d=minf(d,p.distance_to(s[0])-s[1]*.92)
				var wild=.10*sin(p.x*4.7+p.y*2.1)+.08*sin(p.y*6.3-p.x*3.1)
				var cover=1.-smoothstep(.02,.52,d+wild)
				covers.append(cover)
				var h=height(p,axes)
				put(Vector3(p.x,h,p.y),Vector3(p.x*.12-.12*cos(p.x*5.1)*sin(p.y*4.3),1.,p.y*.12),ROCK.lerp(WEED,.5+.5*sin(p.x*3.3+p.y*4.1)),.0,cover)
		for y in ny:
			for x in nx:
				var a=y*(nx+1)+x
				if maxf(maxf(covers[a],covers[a+1]),maxf(covers[a+nx+1],covers[a+nx+2]))>.01:quad(start+a,start+a+1,start+a+nx+2,start+a+nx+1)
		mark=.0

	# The same reef three times, each simpler; all in one list of points.
	func build(kind:int)->Mesh:
		var steps=[]
		for i in 3:
			plain=i
			indices=PackedInt32Array()
			grow(kind)
			steps.append(indices)
		var arrays=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=pos
		arrays[Mesh.ARRAY_NORMAL]=normal
		arrays[Mesh.ARRAY_COLOR]=ink
		arrays[Mesh.ARRAY_TEX_UV]=skin
		arrays[Mesh.ARRAY_TEX_UV2]=bend
		arrays[Mesh.ARRAY_INDEX]=steps[0]
		var mesh=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{.012:steps[1],.050:steps[2]})
		return mesh

	func grow(kind:int):
		var axes=Vector2(LONG,BROAD) if kind<3 else Vector2(.66,.50)
		if plain==0:
			rng.seed=77+kind*13
			var look=LOOKS[kind]
			var cut=rng.randf()*TAU
			# The big heads take the places near the middle, small ones what is left. Lanes of
			# sand run through, and each part of the reef has its own leading colour.
			for i in SIZES.size() if kind<3 else 7:
				var r:float=SIZES[i] if kind<3 else SIZES[8+i*3]
				var best=Vector2.ZERO
				var least=INF
				for k in 160:
					var p=Vector2.from_angle(rng.randf()*TAU)*sqrt(rng.randf())*axes
					var lane=absf(sin(p.x*1.25+.9*sin(p.y*1.7+cut)+cut))
					var far=(p/axes).length()+rng.randf()*.40
					if kind<3 and lane<.24+r*.5:continue
					if far<least and spots.all(func(s):return s[0].distance_to(p)>(s[1]+r)*.90):
						least=far
						best=p
				if least==INF:continue
				var side=0 if sin(best.x*1.25+.9*sin(best.y*1.7+cut)+cut)>.0 else 1
				var hue=look[2][i/3%2] if i%3==2 else look[side]
				spots.append([best,r,look[3][(i*2+i/9)%look[3].size()],hue])
		rock(axes)
		for i in spots.size():
			rng.seed=1000*kind+i*17+5 # the same head at every distance
			var p:Vector2=spots[i][0]
			call(spots[i][2],Vector3(p.x,height(p,axes)-.02,p.y),spots[i][1],spots[i][3])
