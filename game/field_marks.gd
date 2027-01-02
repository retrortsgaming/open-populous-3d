extends RefCounted
# Marks over the island: health bars, name plates and gate plates. All of them
# come from the interface sheet as plain textured quads, so a crowded fight
# batches instead of issuing anti-aliased lines per fighter.
const C=preload("res://carve.gd")
var h
var on=false
var held={}
var tails={}
var last_count=0
var count=0
var beat=0
var white=C.AT.white[0].grow(-4)
var back=C.AT.unitbar[0]
func _init(hud):h=hud
func begin():
	on=h.Looks.on("panel_bars")
	last_count=count
	count=0
	if !on:return
	held.clear()
	for u in h.game.chosen:held[u.id]=true
	beat+=1
	# Forget people who left. A stale entry is harmless, this only bounds memory.
	if beat%600==0 and tails.size()>700:tails.clear()
func flat(r,c):h.brush.draw_texture_rect_region(C.SHEET,r,white,c)
static func health(v):return C.LEAF if v>.6 else (C.AMBER if v>.3 else C.EMBER)
func gauge(r,v,tone):
	v=clampf(v,.0,1.)
	if r.size.y>=4.:C.slices(h.brush,"unitbar",r.grow_individual(2,1.6,2,1.6))
	else:flat(r.grow(1.),Color(.04,.06,.07,.82))
	if v*r.size.x<1.:return
	var f=Rect2(r.position,Vector2(roundf(r.size.x*v),r.size.y))
	if r.size.y>=4.:C.slices(h.brush,"fill",f,tone,2.)
	else:flat(f,tone)
# Health of a building: the ramp says how hurt, the cap says whose.
func building(r,v,team,flash=false):
	gauge(r,v,Color.WHITE if flash else health(v))
	flat(Rect2(r.position.x-5.,r.position.y-1.,5.,r.size.y+2.),Color(.04,.06,.07,.9))
	flat(Rect2(r.position.x-4.,r.position.y,3.,r.size.y),h.tribe_ink(team) if h.game.shared and team>=0 else (C.RIVAL if team==1 else (C.LIGHTBLUE if team==0 else C.HONEY)))
func tag(r,alpha=1.):
	C.sheet(h.brush,r,"slate",0,Color(1,1,1,.92*alpha),.7)
# A bar that faded out draws nothing. Answered before the bar is projected,
# since half a front carries old wounds.
func quiet(u:Dictionary,now:float)->bool:
	var rec=tails.get(u.id)
	if rec==null or now-rec[2]<4.1:return false
	var ratio:float=u.hp/u.max
	if ratio<.35 or ratio<rec[0]-.0005 or rec[1]>ratio+.004 or held.has(u.id):return false
	rec[0]=ratio
	rec[1]=ratio
	rec[3]=now
	return true
# All health bars in one draw. The C++ army knows where everybody stands and
# keeps the same tail and fade as unit() below. Returns the people who carry
# another mark as well, or null when this has to be done by the script.
var view=PackedFloat32Array()
var rest=PackedFloat32Array()
var at=PackedVector2Array()
var uv=PackedVector2Array()
var ink=PackedColorArray()
var order=PackedInt32Array()
func swift(lens:Projection,eye:Vector3,half:Vector2,rim:float,raider):
	var g=h.game
	var army=g.combat.army
	if !army or !h.Looks.on("swift_marks"):return null
	if view.is_empty():
		view.resize(41)
		rest.resize(512)
		var sheet:Vector2=C.SHEET.get_size()
		var k=33
		# Half a texel in, as the clipped texture rectangles did.
		for r:Rect2 in [back.grow(-.5),white]:
			for v in [r.position.x/sheet.x,r.position.y/sheet.y,r.size.x/sheet.x,r.size.y/sheet.y]:
				view[k]=v
				k+=1
	for c in 4:
		var column:Vector4=lens[c]
		for r in 4:view[c*4+r]=column[r]
	view[16]=eye.x
	view[17]=eye.y
	view[18]=eye.z
	view[19]=half.x
	view[20]=half.y
	view[21]=h.size.x
	view[22]=h.size.y
	view[23]=rim
	view[24]=1.-smoothstep(27.,54.,g.distance)
	var k=25
	for r:Rect2 in [h.chip_header,h.chip_oracle]:
		view[k]=r.position.x
		view[k+1]=r.position.y
		view[k+2]=r.size.x
		view[k+3]=r.size.y
		k+=4
	var made:Vector2=army.bars(view,g.elapsed,held,int(raider) if raider!=null else 0,rest)
	if made.x<0.:return null
	var n=int(made.x)
	if n:
		if at.size()!=n*4:
			at.resize(n*4)
			uv.resize(n*4)
			ink.resize(n*4)
			var i=order.size()/6
			order.resize(n*6)
			while i<n:
				var a=i*4
				var j=i*6
				order[j]=a
				order[j+1]=a+1
				order[j+2]=a+2
				order[j+3]=a
				order[j+4]=a+2
				order[j+5]=a+3
				i+=1
		army.bars_fill(at,uv,ink)
		RenderingServer.canvas_item_add_triangle_array(h.brush.get_canvas_item(),order,at,ink,uv,PackedInt32Array(),PackedFloat32Array(),C.SHEET.get_rid())
	var out=[]
	for i in int(made.y):out.append(g.units[int(rest[i])])
	return out
func unit(u,pos,c,alpha):
	var now=h.game.elapsed
	var ratio=clampf(u.hp/u.max,0.,1.)
	var rec=tails.get(u.id)
	if rec==null:
		rec=[ratio,ratio,now if u.flash>0. else -9.,now]
		tails[u.id]=rec
	if ratio<rec[0]-.0005 or u.flash>0.:rec[2]=now
	rec[0]=ratio
	var dt=clampf(now-rec[3],.0,.1)
	rec[3]=now
	if rec[1]>ratio:rec[1]=maxf(ratio,rec[1]-dt*maxf(.55,(rec[1]-ratio)*4.))
	else:rec[1]=ratio
	var mine=held.has(u.id)
	var keep=mine or u.hero or h.campaign.tracked_raider==u.id or ratio<.35
	var fresh=1.-smoothstep(3.6,4.1,now-rec[2])
	if !keep and fresh<=.0:return
	count+=1
	var small=last_count>24 and !keep
	var a=alpha*(1. if keep else fresh)*(.85 if small else 1.)
	if a<.02:return
	var w=13. if small else (27. if u.hero else 21.)
	var y=roundf(pos.y)
	var x=roundf(pos.x-w*.5)
	var tall=2. if small else 3.
	h.brush.draw_texture_rect_region(C.SHEET,Rect2(x-2.,y-3.,w+4.,tall+4.),back,Color(1,1,1,a))
	if rec[1]>ratio+.004:flat(Rect2(x+w*ratio,y-1.,w*(rec[1]-ratio),tall),Color(1.,.93,.80,.92*a))
	# The bar always keeps its side's colour. Danger is a short beat of light.
	var tone=Color.WHITE if u.flash>.08 else c
	if ratio<.26 and u.flash<=.08:tone=c.lerp(Color("fff1d6"),.62*pow(maxf(.0,sin(now*5.2+u.id)),5.))
	flat(Rect2(x,y-1.,maxf(1.,w*ratio),tall),Color(tone,a))
	flat(Rect2(x,y-1.,maxf(1.,w*ratio),1.),Color(1,1,1,.34*a))
