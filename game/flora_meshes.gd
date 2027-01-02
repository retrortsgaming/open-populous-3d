extends RefCounted

# Small plants for the shared maps (net/shared_flora.gd), one unit high. Each comes
# twice: as seen near by, and from far off with fewer and wider leaves.
# UV: x 0 leaf, 1 bloom, 2 wood or stone, 3 a pad of snow; y how far up. UV2: x open to the sky, y a random number.
var rng=RandomNumberGenerator.new()
var V=PackedVector3Array()
var N=PackedVector3Array()
var U=PackedVector2Array()
var U2=PackedVector2Array()
var I=PackedInt32Array()

static func pair(kind:String)->Array:
	return [new().make(kind,false),new().make(kind,true)]

func make(kind:String,far:bool)->ArrayMesh:
	rng.seed=hash(kind)
	call(kind,far)
	var slots=[]
	slots.resize(Mesh.ARRAY_MAX)
	slots[Mesh.ARRAY_VERTEX]=V
	slots[Mesh.ARRAY_NORMAL]=N
	slots[Mesh.ARRAY_TEX_UV]=U
	slots[Mesh.ARRAY_TEX_UV2]=U2
	slots[Mesh.ARRAY_INDEX]=I
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,slots)
	return mesh

func vert(v:Vector3,n:Vector3,part:float,k:float,open:float,own:float)->int:
	V.append(v)
	N.append(n.normalized())
	U.append(Vector2(part,k))
	U2.append(Vector2(open,own))
	return V.size()-1

func tri(a,b,c):
	I.append(a);I.append(b);I.append(c)

func quad(a,b,c,d):
	tri(a,b,c);tri(a,c,d)

func out(a:float)->Vector3:
	return Vector3(cos(a),.0,sin(a))

# A leaf of grass: root, a bent shoulder, a tip.
func blade(root:Vector3,lean:Vector3,tall:float,wide:float,part=.0,bent=.55):
	var own=rng.randf()
	var side=lean.cross(Vector3.UP).normalized().rotated(Vector3.UP,rng.randf_range(-.7,.7))*wide
	var n=Vector3.UP*.7+lean.normalized()*.6
	var mid=root+Vector3.UP*tall*bent+lean*.30
	var tip=root+Vector3.UP*tall+lean
	var a=vert(root-side*.7,n,part,.0,.45,own)
	var b=vert(root+side*.7,n,part,.0,.45,own)
	var c=vert(mid-side,n,part,mid.y,.85,own)
	var d=vert(mid+side,n,part,mid.y,.85,own)
	var e=vert(tip,n,part,1.,1.,own)
	quad(a,b,d,c)
	tri(c,d,e)

func short_blade(root:Vector3,lean:Vector3,tall:float,wide:float):
	var own=rng.randf()
	var side=lean.cross(Vector3.UP).normalized()*wide
	var n=Vector3.UP*.7+lean.normalized()*.6
	tri(vert(root-side,n,.0,.05,.5,own),vert(root+side,n,.0,.05,.5,own),vert(root+Vector3.UP*tall+lean,n,.0,1.,1.,own))

func tuft(n:int,spread:float,lo:float,hi:float,wide:float,lean:float,far:bool):
	for i in n:
		var a=i*2.4+rng.randf_range(-.4,.4)
		var r=spread*sqrt((i+.5)/n)
		var root=out(a)*r+Vector3.DOWN*.04
		var tall=rng.randf_range(lo,hi)
		var dir=out(a+rng.randf_range(-.6,.6))*lean*rng.randf_range(.6,1.3)
		if far:short_blade(root,dir,tall,wide)
		else:blade(root,dir,tall,wide)

func grass(far:bool):
	if far:tuft(7,.98,.55,1.,.070,.44,true)
	else:tuft(12,.98,.5,1.,.068,.44,false)

# Dry straw: one narrow foot, thin stalks that fan out of it. A tuft of its own on snow and sand.
func straw(far:bool):
	var n=10 if far else 17
	for i in n:
		var a=i*2.4+rng.randf_range(-.35,.35)
		var t=sqrt((i+.5)/n)
		var root=out(a)*.15*t+Vector3.DOWN*.12
		var dir=out(a+rng.randf_range(-.5,.5))*lerpf(.10,.58,t)*rng.randf_range(.75,1.25)
		var tall=lerpf(1.08,.66,t)*rng.randf_range(.82,1.08)
		if far:short_blade(root,dir,tall,.040)
		else:blade(root,dir,tall,.024,.0,.60)

# Long grass of the steppe: many thin leaves bent one way, a few slim ears above them.
func steppe(far:bool):
	if far:tuft(7,.98,.50,.95,.064,.50,true)
	else:tuft(12,.98,.45,.92,.058,.52,false)
	for i in (1 if far else 3):
		var a=i*2.4+1.1
		var root=out(a)*rng.randf_range(.15,.85)
		var lean=out(a+rng.randf_range(-.5,.5))*rng.randf_range(.18,.36)
		var top=root+Vector3.UP*.86+lean*.8
		if !far:blade(root,lean*.8,.88,.016)
		_plume(top,(Vector3.UP*.9+lean*1.6).normalized(),.26,.044 if far else .030,true)

# Steppe grass with heavy seed heads.
func plume(far:bool):
	if far:tuft(6,.85,.5,.75,.20,.36,true)
	else:tuft(12,.9,.45,.75,.080,.40,false)
	for i in (4 if far else 8):
		var a=i*2.4+1.1
		var root=out(a)*rng.randf_range(.1,.8)
		var lean=out(a+rng.randf_range(-.5,.5))*rng.randf_range(.16,.34)
		var top=root+Vector3.UP*.72+lean*.7
		if !far:blade(root,lean*.7,.74,.020)
		_plume(top,(Vector3.UP*.9+lean*1.4).normalized(),.32,.115 if far else .070,far)

func _plume(at:Vector3,dir:Vector3,long:float,wide:float,far:bool):
	var own=rng.randf()
	var side=dir.cross(Vector3(.3,.2,.9)).normalized()
	var fore=dir.cross(side)
	var foot=vert(at-dir*long*.15,side,1.,.45,.8,own)
	var tip=vert(at+dir*long,dir,1.,1.,1.,own)
	var ring=[]
	for i in (2 if far else 4):
		var d=side*cos(TAU*i/(2. if far else 4.))+fore*sin(TAU*i/(2. if far else 4.))
		ring.append(vert(at+dir*long*.38+d*wide,d+Vector3.UP*.4,1.,.72,.95,own))
	if far:quad(foot,ring[0],tip,ring[1])
	else:
		for i in 4:
			tri(foot,ring[i],ring[(i+1)%4])
			tri(ring[i],tip,ring[(i+1)%4])

# Five or six flowers on thin stems.
func flower(far:bool):
	if far:tuft(6,.8,.35,.60,.10,.4,true)
	else:tuft(9,.86,.35,.62,.090,.42,false)
	for i in (8 if far else 11):
		var a=i*2.4+.6
		var root=out(a)*.92*sqrt((i+.5)/(8. if far else 11.))
		var lean=out(a+rng.randf_range(-.6,.6))*rng.randf_range(.1,.3)
		var tall=rng.randf_range(.68,.98)
		if !far:blade(root,lean,tall,.018)
		_head(root+Vector3.UP*tall+lean,(Vector3.UP+lean*2.2).normalized(),[.150,.095,.125,.075,.165,.105][i%6],far)

func _head(at:Vector3,up:Vector3,r:float,far:bool):
	var own=rng.randf()
	var side=up.cross(Vector3(.3,.1,.9)).normalized()
	var fore=up.cross(side)
	var turn=rng.randf()*TAU
	if far:
		var q=[]
		for i in 5:q.append(vert(at+(side*cos(turn+TAU*.2*i)+fore*sin(turn+TAU*.2*i))*r,up,1.,.95,1.,own))
		quad(q[0],q[1],q[2],q[3])
		tri(q[0],q[3],q[4])
		return
	var mid=vert(at-up*r*.28,up,1.,.30,.8,own)
	var rim=[]
	for i in 10:
		var a=turn+TAU*i/10.
		var far_out=r if i%2==0 else r*.74
		rim.append(vert(at+(side*cos(a)+fore*sin(a))*far_out+up*r*(.16 if i%2==0 else .02),up+(side*cos(a)+fore*sin(a))*.3,1.,1. if i%2==0 else .8,1.,own))
	for i in 10:tri(mid,rim[i],rim[(i+1)%10])

# Lupins, foxgloves, heather: tall candles of bloom.
func spike(far:bool):
	if far:tuft(5,.65,.35,.55,.10,.4,true)
	else:tuft(7,.62,.3,.55,.075,.42,false)
	for i in (4 if far else 7):
		var a=i*2.4+.3
		var root=out(a)*.74*sqrt((i+.4)/7.)
		var lean=out(a)*rng.randf_range(.05,.2)
		var tall=rng.randf_range(.75,1.)
		_candle(root+Vector3.UP*tall*.36+lean*.3,root+Vector3.UP*tall+lean,.15 if far else .11,3 if far else 5)

func _candle(from:Vector3,to:Vector3,r:float,sides:int):
	var own=rng.randf()
	var up=(to-from).normalized()
	var side=up.cross(Vector3(.3,.1,.9)).normalized()
	var fore=up.cross(side)
	var rows=[]
	var rings=[[.0,.55],[.28,1.],[.62,.74]] if sides>3 else [[.05,.7],[.4,1.]]
	for j in rings.size():
		var row=[]
		for i in sides:
			var a=TAU*(i+.5*(j%2))/sides
			var d=side*cos(a)+fore*sin(a)
			row.append(vert(from.lerp(to,rings[j][0])+d*r*rings[j][1],d+up*.3,1.,.45+.45*rings[j][0],.8+.2*rings[j][0],own))
		rows.append(row)
	var tip=vert(to,up,1.,1.1,1.,own)
	for j in rows.size()-1:
		for i in sides:quad(rows[j][i],rows[j+1][i],rows[j+1][(i+1)%sides],rows[j][(i+1)%sides])
	for i in sides:tri(rows[-1][i],tip,rows[-1][(i+1)%sides])

# Arching fronds, narrow and pointed, that hang over at the end. Leaflets on both sides.
func fern(far:bool):
	for i in (8 if far else 10):
		var a=i*2.4+rng.randf_range(-.3,.3)
		_frond(out(a),rng.randf_range(.70,1.20),rng.randf_range(.62,1.05),3 if far else 7,.17 if far else .15)

func _frond(dir:Vector3,long:float,tall:float,steps:int,wide:float):
	var own=rng.randf()
	var side=dir.cross(Vector3.UP).normalized()
	var turned=side*rng.randf_range(-.22,.22)
	var line=[]
	for j in steps+1:
		var t=float(j)/steps
		line.append((dir+turned*t)*long*(t*.40+.60*t*t)+Vector3.UP*tall*(sin(t*2.75)*.92-.05*(1.-t)))
	var last=vert(line[0],Vector3.UP,.0,.0,.3,own)
	for j in steps:
		var t=(j+.6)/steps
		var w=wide*(1.-t)*minf(1.,.45+t*2.6)*1.25+.012
		var next=vert(line[j+1],Vector3.UP+dir*.2,.0,.15+.85*(j+1.)/steps,.6+.4*t,own)
		var reach=line[j].lerp(line[j+1],.80)+Vector3.DOWN*w*.35+dir*w*.35
		for s in [-1.,1.]:tri(last,vert(reach+side*s*w,Vector3.UP+side*s*.4,.0,.25+.75*t,.9,own),next)
		last=next

# Broad leaves of the tropics, folded along the rib.
func bigleaf(far:bool):
	for i in (7 if far else 8):
		_paddle(out(i*2.4+rng.randf()*.4),rng.randf_range(.55,.95),rng.randf_range(.65,1.),.16,3 if far else 4)

func _paddle(dir:Vector3,long:float,tall:float,wide:float,steps:int,sharp=false):
	var own=rng.randf()
	var side=dir.cross(Vector3.UP).normalized()
	var last=[]
	for j in steps+1:
		var t=float(j)/steps
		var at=dir*long*(.25*t+.75*t*t)+Vector3.UP*tall*(sin(t*2.1)*1.05-.04*(1.-t))
		var w=wide*(maxf(.06,sin(PI*pow(t,.8))) if !sharp else (1.-t*.95)*.5+.02)
		if j==steps:w=.01
		var k=.25+.75*t
		var row=[vert(at-side*w+Vector3.UP*w*.35,Vector3.UP-side*.45,.0,k,.6+.4*t,own),vert(at,Vector3.UP+dir*.3,.0,k*.72,.5+.4*t,own),vert(at+side*w+Vector3.UP*w*.35,Vector3.UP+side*.45,.0,k,.6+.4*t,own)]
		if !last.is_empty():
			quad(last[0],row[0],row[1],last[1])
			quad(last[1],row[1],row[2],last[2])
		last=row

# The same with a red and yellow bloom standing in the middle.
func canna(far:bool):
	bigleaf(far)
	for i in (2 if far else 3):
		var a=i*2.1+.5
		_candle(out(a)*.12+Vector3.UP*.62,out(a)*.24+Vector3.UP*(1.22-.12*i),.12,3 if far else 5)

# A rosette of stiff pointed leaves.
func agave(far:bool):
	var n=7 if far else 12
	for i in n:
		var inner=float(i)/n
		_paddle(out(i*2.4),lerpf(.95,.25,inner),lerpf(.42,1.,inner)*.9,.16,1 if far else 2,true)

func reed(far:bool):
	for i in (4 if far else 8):
		var a=i*2.4
		var root=out(a)*.42*sqrt((i+.5)/8.)+Vector3.DOWN*.12
		var lean=out(a+rng.randf_range(-.5,.5))*rng.randf_range(.10,.26)
		if far:short_blade(root,lean,rng.randf_range(.7,1.),.075)
		else:blade(root,lean,rng.randf_range(.7,1.),.034)
	for i in (2 if far else 3):
		var a=i*2.4+1.3
		var root=out(a)*.2
		var lean=out(a)*.08
		if !far:blade(root,lean,.86,.012)
		_candle(root+Vector3.UP*.76+lean*.8,root+Vector3.UP*.98+lean,.046 if far else .036,3 if far else 4)

# A low bush without leaves, full of small berries, with snow on its shoulders.
func berry(far:bool):
	var n=7 if far else 12
	for i in n:
		var a=i*2.4+rng.randf()*.4
		var own=rng.randf()
		var r=sqrt((i+.6)/n)
		var foot=out(a)*.16*r+Vector3.DOWN*.04
		var knee=out(a)*.42*r+Vector3.UP*(.62-.20*r)
		var tip=out(a+rng.randf_range(-.3,.3))*.72*r+Vector3.UP*(1.-.42*r*r)
		_stick(foot,knee,.060 if far else .042,own)
		_stick(knee,tip,.050 if far else .032,own)
		if !far:_stick(knee,knee+(tip-knee).rotated(Vector3.UP,.9)*.8,.026,own)
		for j in (1 if far else 3):
			var at=knee.lerp(tip,[.95,.60,.30][j])+Vector3(rng.randf_range(-.07,.07),rng.randf_range(-.02,.05),rng.randf_range(-.07,.07))
			_blob(at,Vector3.ONE*(.085 if far else .050),1.,4,2,.0,.0,own,.7)
	for i in (3 if far else 5):
		var at=out(i*2.4+.5)*.44*sqrt(i/5.)
		_blob(at+Vector3.UP*(.80-.55*at.length()),Vector3(.24,.085,.20),3.,6,2 if far else 3,.0,rng.randf_range(-.15,.15),-1.,.75)

# Crooked dry wood, thorns of the desert and burnt bushes.
func thorn(far:bool):
	for i in (6 if far else 10):
		var a=i*2.4+rng.randf()*.5
		var own=rng.randf()
		var at=out(a)*.06+Vector3.DOWN*.04
		var dir=(out(a)*rng.randf_range(.5,1.1)+Vector3.UP*rng.randf_range(.6,1.1)).normalized()
		var wide=.050 if far else .032
		for j in (1 if far else 2):
			var to=at+dir*(.95 if far else .52)
			_stick(at,to,wide,own)
			if !far:_stick(at.lerp(to,.7),at.lerp(to,.7)+(dir+out(a+[1.4,-1.5][j]*1.)*1.1).normalized()*.34,wide*.7,own)
			at=to
			dir=(dir+Vector3(rng.randfn(),rng.randf_range(-.2,.9),rng.randfn())*.45).normalized()
			wide*=.7

func _stick(a:Vector3,b:Vector3,wide:float,own:float):
	var side=(b-a).cross(Vector3(.4,.3,.8)).normalized()*wide
	var n=Vector3.UP*.6+(b-a).normalized()*.4+side.normalized()*.4
	quad(vert(a-side,n,2.,a.y,.6,own),vert(a+side,n,2.,a.y,.8,own),vert(b+side*.4,n,2.,b.y,1.,own),vert(b-side*.4,n,2.,b.y,.9,own))

func _blob(c:Vector3,r:Vector3,part:float,sides:int,rows:int,rib=.0,turned=.0,own=-1.,shade=.45):
	if own<.0:own=rng.randf()
	var axis=Basis(Vector3.BACK,turned)
	var last=[]
	for j in rows+1:
		var v=PI*(1.-float(j)/rows)
		var row=[]
		for i in sides:
			var a=TAU*i/sides
			var d=Vector3(cos(a)*sin(v),cos(v),sin(a)*sin(v))
			var e=1.-rib*(i%2)
			var at=c+axis*(d*r*Vector3(e,1.,e))
			row.append(vert(at,axis*(d/r),part,clampf(at.y,.0,1.),lerpf(shade,1.,.5+.5*d.y)*(1.-rib*.8*(i%2)),own))
		if !last.is_empty():
			for i in sides:quad(last[i],row[i],row[(i+1)%sides],last[(i+1)%sides])
		last=row

# A ribbed column with two arms, and a few blooms on top.
func cactus(far:bool):
	var s=8 if far else 10
	var r=5 if far else 7
	_blob(Vector3(.0,.34,.0),Vector3(.150,.67,.150),.0,s,r,.22,.0,.5)
	for a in [[-1.,.42,.62],[1.,.30,.50]]:
		var x=a[0]*.27
		_blob(Vector3(x*.58,a[1],.0),Vector3(.085,.19,.085),.0,6,3,.1,PI*.5*a[0],.4)
		_blob(Vector3(x,a[2],.02),Vector3(.092,.23,.092),.0,mini(s,8),4,.2,.0,.6)
		if !far:_head(Vector3(x,a[2]+.24,.02),Vector3.UP,.045,false)
	_head(Vector3(.0,1.01,.0),Vector3.UP,.055,far)

# Flat pads that grow out of each other.
func pear(far:bool):
	var pads=[[Vector3(.0,.20,.0),.30,.0],[Vector3(-.24,.62,.05),.25,.35],[Vector3(.22,.60,-.05),.27,-.4],[Vector3(.05,.80,.12),.2,.1],[Vector3(-.42,.30,-.1),.22,.9],[Vector3(.45,.30,.12),.2,-1.]]
	for p in pads.slice(0,5 if far else 6):
		_blob(p[0],Vector3(p[1]*.78,p[1],.085),.0,6,3 if far else 4,.0,p[2],-1.,.6)
		var top=p[0]+Basis(Vector3.BACK,p[2])*Vector3(.0,p[1]*1.02,.0)
		_head(top,Basis(Vector3.BACK,p[2])*Vector3.UP,.055,far)

func mushroom(far:bool):
	for i in (3 if far else 5):
		var at=out(i*2.4)*.58*sqrt(i/5.)
		var tall=[1.,.72,.55,.8,.45][i]
		var r=[.40,.31,.26,.34,.22][i]
		var own=rng.randf()
		if !far:_blob(at+Vector3.UP*tall*.4,Vector3(.075,tall*.5,.075),2.,5,3,.0,.0,own,.6)
		var sides=5 if far else 8
		var top=vert(at+Vector3.UP*tall,Vector3.UP,1.,1.,1.,own)
		var rows=[]
		for ring in ([[1.,.62]] if far else [[.62,.90],[1.,.64],[.3,.62]]):
			var row=[]
			for j in sides:
				var d=out(TAU*j/sides)
				row.append(vert(at+d*r*ring[0]+Vector3.UP*tall*ring[1],d*ring[0]+Vector3.UP*(1.2-ring[0]),1.,.4+.6*ring[1],1. if ring[1]>.63 else .6,own))
			rows.append(row)
		for j in sides:
			tri(top,rows[0][(j+1)%sides],rows[0][j])
			for q in rows.size()-1:quad(rows[q][j],rows[q][(j+1)%sides],rows[q+1][(j+1)%sides],rows[q+1][j])

# Fallen leaves, flat on the ground. One unit wide.
func litter(far:bool):
	for i in (14 if far else 22):
		var at=out(i*2.4)*sqrt((i+.5)/(14. if far else 22.))+Vector3.UP*rng.randf_range(.03,.10)
		var a=out(rng.randf()*TAU)*(.140 if far else .115)
		var b=a.cross(Vector3.UP)*.62
		a.y=rng.randf_range(-.03,.05)
		b.y=rng.randf_range(-.03,.05)
		var own=rng.randf()
		quad(vert(at-a,Vector3.UP,1.,.6,1.,own),vert(at-b,Vector3.UP,1.,.8,1.,own),vert(at+a,Vector3.UP,1.,1.,1.,own),vert(at+b,Vector3.UP,1.,.8,1.,own))

# A handful of small stones lying together. One unit wide.
func pebbles(far:bool):
	for i in (4 if far else 7):
		var r=[.34,.22,.27,.16,.19,.12,.14][i]
		var at=out(i*2.4)*.85*sqrt(i/7.)+Vector3.UP*r*.28
		_blob(at,Vector3(r,r*.62,r*rng.randf_range(.7,.95)),2.,5 if far else 7,2 if far else 4,.10,rng.randf_range(-.3,.3))
