extends RefCounted

# Plates over the stones, their marks on the map, and the ready casts on a
# seal. Drawn with the HUD's own type and slabs, so it always matches.
const A=preload("res://catalogue.gd")
const KNEEL=Color("ffd68a")

# The plate behind a line over the island, and a thin bar on it. Both follow
# the interface look, so the stones never bring back the build 44 slabs.
static func _plate(h,r,alpha):
	if h.skinned:h.marks.tag(r,minf(1.,alpha+.14))
	else:h.slab(r,Color(h.SHADE,alpha))
static func _bar(h,r,v,tone):
	if h.skinned:
		h.marks.gauge(r,v,tone)
		return
	h.brush.draw_rect(r,Color(h.SOFT,.28))
	if v>.0:h.brush.draw_rect(Rect2(r.position,Vector2(r.size.x*clampf(v,.0,1.),r.size.y)),tone)

static func _duel(h,k):
	if h.skinned:
		_carved_duel(h,k)
		return
	var s=k.s
	var mid=(h.RAIL_WIDTH+h.size.x)*.5
	var r=Rect2(roundf(mid-190),60,380,58)
	h.strip(r,.88)
	var left=ceili((k.LIMIT-(h.game.tick_count-s.at))*.025) if s.phase=="duel" else 0
	h.label(h.bold,"SLACK WATER",mid,r.position.y+19,16,Color("a8f2ec"),1)
	if s.phase=="call":
		h.label(h.pen,"The sea is standing still",mid,r.position.y+41,15,h.PALE,1)
		return
	h.label(h.pen,{"lift":"Stand ready","fall":"The water is coming back"}.get(s.phase,"%d:%02d"%[floori(left/60.),left%60]),mid,r.position.y+41,15,h.PALE,1)
	var most=maxf(1.,maxf(s.ids[0].size(),s.ids[1].size()))
	for side in 2:
		var n=k.counts[side] if s.phase!="lift" else s.ids[side].size()
		var x=r.position.x+16 if !side else r.end.x-16
		h.label(h.bold,str(n),x,r.position.y+30,24,h.COOL if !side else h.RED,0 if !side else 2)
		var span=(r.size.x-32)*.5-4
		var w0=span*clampf(n/most,.0,1.)
		h.brush.draw_rect(Rect2(x if !side else x-w0,r.end.y-7,w0,3),h.COOL if !side else h.RED)

# The duel on slate: who still stands on each side, and the time between.
static func _carved_duel(h,k):
	const C=preload("res://carve.gd")
	var s=k.s
	# On the same middle line as the tide strip or the tracker above it.
	var r=Rect2(h.goal_area(408.).position.x,64,408,66)
	var mid=r.position.x+204.
	h.strip(r,.94)
	h.carve.icon("slack",Vector2(mid-72,r.position.y+18),22)
	h.label(h.carved,"Slack Water",mid+8,r.position.y+24,17,Color("a8f2ec"),1,130)
	if s.phase=="call":
		h.label(h.pen,"The sea is standing still",mid,r.position.y+49,16,C.BONE,1)
		return
	var left=ceili((k.LIMIT-(h.game.tick_count-s.at))*.025) if s.phase=="duel" else 0
	var line={"lift":"Stand ready","fall":"The water is coming back"}.get(s.phase,"%d:%02d"%[floori(left/60.),left%60])
	var clock=s.phase=="duel"
	h.label(h.carved if clock else h.pen,line,mid,r.position.y+(48 if clock else 47),19 if clock else 15,C.TROUBLE if clock and left<=10 else C.BONE,1)
	var most=maxf(1.,maxf(s.ids[0].size(),s.ids[1].size()))
	for side in 2:
		var n=k.counts[side] if s.phase!="lift" else s.ids[side].size()
		var x=r.position.x+18 if !side else r.end.x-18
		h.label(h.carved,str(n),x,r.position.y+40,27,Color("8fd0ff") if !side else C.TROUBLE,0 if !side else 2)
		var bar=Rect2(r.position.x+16 if !side else mid+6,r.end.y-11,182,4)
		h.marks.gauge(bar,.0,C.LIGHTBLUE)
		var w0=roundf(bar.size.x*clampf(n/most,.0,1.))
		if w0>=1.:C.slices(h.brush,"fill",Rect2(bar.position.x if !side else bar.end.x-w0,bar.position.y,w0,4),C.LIGHTBLUE if !side else C.RIVAL,2.)

static func _note(h,p,height,title0,line,share,tone):
	var g=h.game
	if !g.visible_at(p):return
	var top=g.world.spot(p,height)
	if !g.cam.is_position_in_frustum(top):return
	var pos=g.cam.unproject_position(top).round()
	if pos.x<h.RAIL_WIDTH+60. or pos.x>h.size.x-60. or pos.y<70.:return
	var w0=roundf(maxf(h.width(h.bold,title0,14),h.width(h.pen,line,13))+22.)
	var r=Rect2(pos.x-w0*.5,pos.y-43,w0,43)
	_plate(h,r,.8)
	h.label(h.bold,title0,pos.x,r.position.y+16,14,tone,1)
	h.label(h.pen,line,pos.x,r.position.y+32,13,h.PALE,1)
	if share>.0:
		_bar(h,Rect2(r.position.x+5,r.end.y-4,w0-10,2),share,tone)

static func _homes(h,g,o):
	for row in o.cells.rows:
		if row.open>=0:continue
		var n=row.get("hands",0)
		var line="Three people at the gate can open it"
		if n<0:line="Drive the guards away first"
		elif n>0:line="Breaking the lock" if n>=o.cells.NEED else "Breaking the lock, %d of %d people"%[n,o.cells.NEED]
		# Over the gate, where the work is.
		_note(h,o.cells.Prison.at(o.cells.pen(row),.0,o.cells.GATE),1.75,"Prison",line,row.work/float(o.cells.TICKS),h.HONEY)
	for id in o.cradle.resting:
		var s=g.village.registry.get(id)
		if s==null or s.team:continue
		var n=o.cradle.resting[id].size()
		if n<2:continue
		var line="%d resting"%n
		line="A family is on its way" if o.cradle.room(0)>0 else "No free bed"
		_note(h,s.p,2.7,"Warm beds",line,o.cradle.progress.get(id,.0) if n>=2 else .0,Color("ffc27a"))

static func headline(o,s):
	match s.kind:
		"tide":return "%s  x%d"%[A.ACTIONS[s.gift].title,s.count] if A.ACTIONS.has(s.gift) else "A gift"
		"weather":return {"storm":"Storm","harvest":"Harvest","road":"Road","drown":"Drown","embers":"Embers"}.get(s.effect,"The sky")
		"raven":return "Hunts both sides"
		"song":return "Teaches "+A.ACTIONS[s.teach].title if A.ACTIONS.has(s.teach) else "An old song"
	return "A secret"

static func state_line(o,s):
	if s.state=="rising":return "Rising"
	if s.state=="spent":return "It has been heard" if s.kind=="needle" else "Its song is known"
	if s.rest>0:return "Resting  %ds"%ceili(s.rest*.025)
	var n=s.get("heads",[0,0])
	if n[0]>0 and n[1]>0:return "Both sides are praying"
	if o.vigils.KINDS[s.kind].hero:return "The Navigator is kneeling" if n[0]+n[1]>0 else "Navigator only"
	if n[1]>0:return "Rivals  %d of %d kneeling"%[n[1],s.need]
	return "%d of %d kneeling"%[n[0],s.need]

static func plates(h):
	var g=h.game
	var o=g.worship
	if !o or !o.view or g.photo:return
	if o.slack.on:
		_duel(h,o.slack)
		return
	if g.distance>=54.:return
	_homes(h,g,o)
	for s in o.vigils.stones:
		if s.state in ["sunk","sinking"] or !g.visible_at(s.p):continue
		var v=o.view.rows.get(s.id)
		if v==null:continue
		var top=g.world.spot(s.p,v.tall+.42)
		if !g.cam.is_position_in_frustum(top):continue
		var pos=g.cam.unproject_position(top).round()
		var hover=pos.distance_to(h.cursor)<46. or (g.pointed!=null and s.p.distance_squared_to(g.pointed)<3.2)
		var busy=s.progress>.0 or s.rest>0 or s.state!="open"
		var lines=busy or hover or g.distance<30.
		if pos.x<h.RAIL_WIDTH+8. or pos.x>h.size.x-8.:continue
		var title0=o.vigils.title(s)
		var gift=headline(o,s)
		var status=state_line(o,s)
		var w0=maxf(h.width(h.bold,title0,14),h.width(h.bold,gift,13)+(22. if s.kind in ["tide","song"] else .0))
		if lines:w0=maxf(w0,h.width(h.pen,status,13))
		w0=roundf(w0+22.)
		var tall=60. if lines else 41.
		pos.x=clampf(pos.x,h.RAIL_WIDTH+10.+w0*.5,h.size.x-10.-w0*.5)
		pos.y=maxf(h.chip_y(pos,w0*.5,tall+4.),tall+8.)
		var r=Rect2(pos.x-w0*.5,pos.y-tall,w0,tall)
		_plate(h,r,.86 if hover or busy else .66)
		var tone=h.HONEY if s.side<0 else (h.COOL if s.side==0 else h.RED)
		h.label(h.bold,title0,pos.x,r.position.y+16,14,tone,1)
		var x=pos.x
		if s.kind in ["tide","song"]:
			var id=s.gift if s.kind=="tide" else s.teach
			x+=9.
			h.rail.mark(id,Vector2(pos.x-h.width(h.bold,gift,13)*.5-4.,r.position.y+28),19.)
		h.label(h.bold,gift,x,r.position.y+33,13,h.PALE,1)
		if lines:h.label(h.pen,status,pos.x,r.position.y+50,13,h.SOFT if s.side<0 else tone,1)
		var share=clampf(s.progress/float(s.ticks),.0,1.)
		if s.rest>0:share=1.-float(s.rest)/maxf(1.,float(o.vigils.KINDS[s.kind].get("rest",1)))
		_bar(h,Rect2(r.position.x+5,r.end.y-4 if h.skinned else r.end.y-3,w0-10,2),share,tone if s.rest<=0 else h.SOFT)

# A small upright stone on the map: gold while it waits, the colour of the
# side at prayer, grey while it rests.
static func chart(h,c,scale0):
	var g=h.game
	var o=g.worship
	if !o:return
	for row in o.cells.rows:
		var m=(c+row.p*scale0).round()
		if row.open>=0 or !h.mapbox.grow(-4.).has_point(m):continue
		h.brush.draw_rect(Rect2(m-Vector2(4,4),Vector2(8,8)),h.INK)
		for i in 3:h.brush.draw_rect(Rect2(m+Vector2(-3+i*2.5,-3),Vector2(1.4,6)),h.HONEY)
	for s in o.vigils.stones:
		if s.state=="sunk":continue
		var m=(c+s.p*scale0).round()
		if !h.mapbox.grow(-4.).has_point(m):continue
		var tone=KNEEL if s.side<0 else (h.SHELL if s.side==0 else h.RED)
		if s.rest>0 or s.state=="spent":tone=Color("a59a86")
		var shape=PackedVector2Array([m+Vector2(-3,4),m+Vector2(-2.3,-3),m+Vector2(0,-5),m+Vector2(2.3,-3),m+Vector2(3,4)])
		var rim=PackedVector2Array()
		for p in shape:rim.append(m+(p-m)*1.42)
		h.brush.draw_colored_polygon(rim,h.INK)
		h.brush.draw_colored_polygon(shape,tone)
		if s.progress>.0:h.brush.draw_arc(m,8.,-PI*.5,-PI*.5+TAU*s.progress/s.ticks,20,tone,1.5,true)

# Ready casts sit along the rim: pale for a gift, gold for one you paid.
static func seal(h,id,mid,scale0):
	var g=h.game
	var o=g.worship
	if !o or !o.stores.KEEP.has(id):return
	var me=g.local_team if g.mp_active else 0
	var gifts=o.stores.gifts(id,me)
	var held=o.stores.stored(id,me)
	var pouring=o.stores.sides[me].pour==id
	if pouring:
		var share=clampf(o.stores.sides[me].fill/o.stores.price(id),.0,1.)
		# The carved seal is a little larger, and light runs along its gold rim.
		var reach=(Vector2(33.5,35.5) if h.skinned else Vector2(30,32))*scale0
		var tips=[mid-Vector2(0,reach.y),mid+Vector2(reach.x,0),mid+Vector2(0,reach.y),mid-Vector2(reach.x,0),mid-Vector2(0,reach.y)]
		var line=PackedVector2Array([tips[0]])
		for i in 4:
			var part=clampf(share*4.-i,.0,1.)
			if part<=.0:break
			line.append(tips[i].lerp(tips[i+1],part))
		var glow=.65+.35*sin(g.elapsed*3.4)
		if line.size()>1:
			h.brush.draw_polyline(line,Color(h.INK,.8),5.,true)
			h.brush.draw_polyline(line,Color(Color("ffe08a"),glow),2.6,true)
		h.pip(line[line.size()-1],2.2,Color("fff3c4"))
	var n=gifts+held
	if n<=0:return
	for i in n:
		# The carved seal keeps its price on the lower rim: casts sit on top.
		var p=mid+Vector2((i-(n-1)*.5)*8.5,-31. if h.skinned else 29.)*scale0
		var gift=i<gifts
		h.brush.draw_circle(p,4.6,h.INK,true,-1,true)
		if gift:
			var s=3.9
			h.brush.draw_colored_polygon(PackedVector2Array([p+Vector2(0,-s),p+Vector2(s*.32,-s*.32),p+Vector2(s,0),p+Vector2(s*.32,s*.32),p+Vector2(0,s),p+Vector2(-s*.32,s*.32),p+Vector2(-s,0),p+Vector2(-s*.32,-s*.32)]),Color("f4fbff"))
		else:h.brush.draw_circle(p,2.9,Color("ffd05e"),true,-1,true)

static func seal_note(g,id):
	if !g.worship or !g.worship.stores.KEEP.has(id):return ""
	var st=g.worship.stores
	var me=g.local_team if g.mp_active else 0
	var gifts=st.gifts(id,me)
	var held=st.stored(id,me)
	var line=""
	if gifts:line="%d gift%s ready"%[gifts,"" if gifts==1 else "s"]
	if held:line+=("  +  " if line!="" else "")+"%d stored"%held
	if st.sides[me].pour==id:return (line+"   /   " if line!="" else "")+"Filling %d%%. Right-click to stop."%int(100.*st.sides[me].fill/st.price(id))
	if held>=st.KEEP[id]:return line+"   /   Full"
	return (line+"   /   " if line!="" else "")+"Right-click to store a cast for %d Light."%ceili(st.price(id))
