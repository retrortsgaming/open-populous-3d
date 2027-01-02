extends RefCounted

# The old caravan roads of the desert maps ("trails" in shared_maps.gd). Paint only:
# nobody walks faster there and no rule asks for them. Drawn once for the first home and
# turned for the others like the land. The curves become one small picture on the grid
# of the ground, so any number of them costs the shader a single look-up.
#   red    how far the middle of the road is, in half widths of that road, over FAR
#   green  how much of the road is left: worn away where it ends at nothing
const FAR=3.6       # half widths: the pale sand beside the road ends before that
const PARTS=7       # straight bits between two points of the drawing
const WEAR=3.2      # metres over which a loose end fades
const W=512
const H=256

# All roads of a map as [half width, points, start is loose, end is loose].
static func lines(m:Dictionary,ways:Array)->Array:
	var out=[]
	var trails:Array=m.get("trails",[])
	for t in trails:
		var pts=[]
		for i in range(1,t.size()):pts.append(Vector2(t[i][0],t[i][1]))
		var way=_curve(pts,m.turn!="three")
		var loose=[]
		for p in [pts[0],pts[-1]]:
			loose.append(!m.gates.any(func(g):return g.distance_to(p)<.1) and !trails.any(func(o):return o!=t and range(1,o.size()).any(func(i):return p.distance_to(Vector2(o[i][0],o[i][1]))<.1)))
		for o in ways:
			out.append([float(t[0]),PackedVector2Array(way.map(func(p):return Vector2(o[0]*p.x+o[1]*p.y,o[2]*p.x+o[3]*p.y))),loose[0],loose[1]])
	return out

# A soft line through all points. At the gate in the middle it goes straight over into
# the road of the tribe on the other side.
static func _curve(pts:Array,through:bool)->Array:
	var p=pts.duplicate()
	p.push_front(p[0]*2.-p[1])
	p.append(-p[-2] if through and p[-1]==Vector2.ZERO else p[-1]*2.-p[-2])
	var out=[]
	for i in range(1,p.size()-2):
		for k in PARTS:out.append(p[i].cubic_interpolate(p[i+1],p[i-1],p[i+2],float(k)/PARTS))
	out.append(p[-2])
	return out

static func picture(m:Dictionary,ways:Array,radius:float)->ImageTexture:
	var near:PackedFloat32Array=[]
	near.resize(W*H)
	near.fill(1.)
	var left:PackedFloat32Array=[]
	left.resize(W*H)
	for line in lines(m,ways):
		var pts:PackedVector2Array=line[1]
		var reach:float=line[0]*FAR
		var whole:float=.0
		for i in range(1,pts.size()):whole+=pts[i-1].distance_to(pts[i])
		var gone:float=.0
		for i in range(1,pts.size()):
			var a:Vector2=pts[i-1]
			var ab:Vector2=pts[i]-a
			var long0:float=ab.length()
			# East and west a step on the chart is shorter on the ground.
			var squeeze:float=cos(a.y/radius)
			var flat:Vector2=Vector2(ab.x*squeeze,ab.y)
			var pad:Vector2=Vector2(reach/squeeze,reach)
			var lo:Vector2i=Vector2i(((a.min(pts[i])-pad)*2.).floor())
			var hi:Vector2i=Vector2i(((a.max(pts[i])+pad)*2.).ceil())
			for y:int in range(maxi(lo.y,-H/2),mini(hi.y,H/2-1)+1):
				for x:int in range(lo.x,hi.x+1):
					var q:Vector2=Vector2(x*.5-a.x,y*.5-a.y)
					q.x*=squeeze
					var t:float=clampf(q.dot(flat)/maxf(.0001,flat.length_squared()),.0,1.)
					var d:float=q.distance_to(flat*t)/reach
					var c:int=(y+H/2)*W+posmod(x+W/2,W)
					if d>=near[c]:continue
					near[c]=d
					var at:float=gone+long0*t
					var worn:float=1.
					if line[2]:worn=minf(worn,smoothstep(.0,WEAR,at))
					if line[3]:worn=minf(worn,smoothstep(.0,WEAR,whole-at))
					left[c]=worn
			gone+=long0
	var bytes:PackedByteArray=[]
	bytes.resize(W*H*2)
	for i in W*H:
		bytes[i*2]=roundi(near[i]*255.)
		bytes[i*2+1]=roundi(left[i]*255.)
	return ImageTexture.create_from_image(Image.create_from_data(W,H,false,Image.FORMAT_RG8,bytes))
