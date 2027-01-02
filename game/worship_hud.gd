extends RefCounted

# The tips over the stones (when they show: hover_tips.gd), a small ring while
# somebody works there, their marks on the map, and the ready casts on a seal.
# Drawn with the HUD's own type and slabs, so it always matches.
const A=preload("res://catalogue.gd")
const KNEEL=Color("ffd68a")
const Landmarks=preload("res://net/landmarks.gd")
# What the strip of the Final Battle says before and after the fight.
const CALL="Up to 40 fighters each go to one place"
const PHASE={"lift":"Get ready to fight","fall":"The battle is over"}

# Letters of a tip: name, gift, and the lines below. Large and light enough to
# be read at a glance on any screen.
const NAME=18
const GIFT=17
const LINE=16
const DIM=Color("e6f1eb")
const TEETH=6.          # from a tip to the thing it stands over

# The plate of a tip, and a thin bar on it. Both follow the interface look, so
# the stones never bring back the build 44 slabs.
static func _plate(h,r,a):
	if h.skinned:h.marks.tag(r,1.08*a)
	else:h.slab(r,Color(h.SHADE,.94*a))
static func _bar(h,r,v,tone,a):
	if h.skinned:h.Carve.slices(h.brush,"unitbar",r.grow_individual(2,1.6,2,1.6),Color(1,1,1,a))
	else:h.brush.draw_rect(r,Color(h.SOFT,.28*a))
	var w=roundf(r.size.x*clampf(v,.0,1.))
	if w<1.:return
	if h.skinned:h.Carve.slices(h.brush,"fill",Rect2(r.position,Vector2(w,r.size.y)),Color(tone,a),2.)
	else:h.brush.draw_rect(Rect2(r.position,Vector2(w,r.size.y)),Color(tone,a))

static func _duel(h,k):
	if h.skinned:
		_carved_duel(h,k)
		return
	var s=k.s
	var mid=(h.RAIL_WIDTH+h.size.x)*.5
	var r=Rect2(roundf(mid-190),60,380,58)
	h.strip(r,.88)
	var left=ceili((k.LIMIT-(h.game.tick_count-s.at))*.025) if s.phase=="duel" else 0
	h.label(h.bold,"FINAL BATTLE",mid,r.position.y+19,16,Color("a8f2ec"),1)
	if s.phase=="call":
		h.label(h.pen,CALL,mid,r.position.y+41,15,h.PALE,1)
		return
	h.label(h.pen,PHASE.get(s.phase,"%d:%02d"%[floori(left/60.),left%60]),mid,r.position.y+41,15,h.PALE,1)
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
	h.label(h.carved,"Final Battle",mid+8,r.position.y+24,17,Color("a8f2ec"),1,130)
	if s.phase=="call":
		h.label(h.pen,CALL,mid,r.position.y+49,16,C.BONE,1)
		return
	var left=ceili((k.LIMIT-(h.game.tick_count-s.at))*.025) if s.phase=="duel" else 0
	var line=PHASE.get(s.phase,"%d:%02d"%[floori(left/60.),left%60])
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

# A tip: name, what you get, what it does, and at the foot either what is missing
# or how long it still takes. Never both. A thin bar shows how far it already is.
static func _tip(h,thing,a):
	var g=h.game
	var row=thing.card.call()
	var top=g.world.spot(thing.p,thing.tall+.3)
	# So close that its head is behind us: the foot does as well.
	if g.cam.is_position_behind(top):top=g.world.spot(thing.p,.05)
	var r=h.tips.place(thing.key,g.cam.unproject_position(top)-Vector2(0,TEETH),row.box)
	var x=r.get_center().x
	_plate(h,r,a)
	h.label(h.bold,row.title,x,r.position.y+23,NAME,Color(row.tone if row.ink==h.PALE else row.ink,a),1)
	var mid=x
	if row.icon!="":
		mid+=12.
		h.rail.mark(row.icon,Vector2(x-h.width(h.bold,row.gift,GIFT)*.5-3.,r.position.y+39),23.,Color(1,1,1,a))
	h.label(h.bold,row.gift,mid,r.position.y+45,GIFT,Color(h.PALE,a),1)
	h.label(h.pen,row.good,x,r.position.y+66,LINE,Color(DIM,a),1)
	# What is missing, or how far it is. The ring on the ground shows the rest.
	if row.clock!="":
		var room=h.width(h.bold,row.clock,LINE)+10.
		_bar(h,Rect2(r.position.x+13,r.end.y-20,r.size.x-26-room,6),row.share,row.tone,a)
		h.label(h.bold,row.clock,r.end.x-13,r.end.y-11,LINE,Color(row.ink,a),2)
	elif row.status!="":
		h.label(h.bold,row.status,x,r.position.y+88,LINE,Color(row.ink,a),1)
		# Somebody already works here, a friend or an enemy: say how far they are.
		if row.begun:_bar(h,Rect2(r.position.x+13,r.end.y-15,r.size.x-26,6),row.share,row.tone,a)

# The size of a tip. The clock shares its line with the bar.
static func box(h,row):
	var w0=maxf(h.width(h.bold,row.title,NAME),h.width(h.bold,row.gift,GIFT)+(26. if row.icon!="" else .0))
	w0=maxf(w0,maxf(h.width(h.pen,row.good,LINE),h.width(h.bold,row.status,LINE)))
	row.box=Vector2(roundf(w0+28.),78. if row.status+row.clock=="" else (100. if row.status=="" or !row.begun else 116.))
	return row

# While somebody works there and no tip is up: how far they are, and who.
static func _ring(h,p,tall,share,tone,fight,a):
	var g=h.game
	var top=g.world.spot(p,tall+.3)
	if a<=.02 or !g.visible_at(p) or !g.cam.is_position_in_frustum(top):return
	var at=g.cam.unproject_position(top).round()-Vector2(0,13)
	if at.x<h.RAIL_WIDTH+18. or at.x>h.size.x-18.:return
	at.y=h.chip_y(at,13.,13.)
	if at.y<13.:return
	at=aside(h,Rect2(at-Vector2(13,13),Vector2(26,26))).get_center()
	h.brush.draw_circle(at,11.5,Color(h.SHADE,.82*a),true,-1.,true)
	h.brush.draw_arc(at,8.,.0,TAU,32,Color(h.SOFT,.30*a),3.4,true)
	if share>.005:h.brush.draw_arc(at,8.,-PI*.5,-PI*.5+TAU*share,32,Color(tone,a),3.4,true)
	# Two sides at once: nobody gets on.
	if fight:h.brush.draw_circle(at,3.,Color(h.RED,a*(.65+.35*sin(Time.get_ticks_msec()*.006))),true,-1.,true)

# Everything that can have a tip, with the words as a call: nobody needs them
# before the pointer is there.
static func things(h)->Array:
	var g=h.game
	var o=g.worship
	var out=[]
	for s in o.vigils.stones:
		if s.state in ["sunk","sinking"] or !o.view.rows.has(s.id):continue
		out.append({"key":"stone%d"%s.id,"p":s.p,"r":o.vigils.radius_of(s),"tall":o.view.rows[s.id].tall,"card":card.bind(h,o,s)})
	for row in o.cells.rows:
		# In the hands of our own people it has a sign of its own (encounters.gd).
		if row.open>=0 or !row.holder:continue
		out.append({"key":"cell%d"%row.id,"p":row.p,"r":o.cells.R,"tall":1.75,"card":_prison.bind(h,o,row)})
	for id in o.cradle.resting:
		var s=g.village.registry.get(id)
		if s==null or !g.tribes.mine(s.team) or o.cradle.resting[id].size()<2:continue
		out.append({"key":"bed%d"%id,"p":s.p,"r":s.r,"tall":2.5,"card":_bed.bind(h,o,s)})
	return out

static func _prison(h,o,row)->Dictionary:
	var g=h.game
	var n=row.get("hands",0)
	var line="Send %d people to the gate for %d s"%[o.cells.NEED,roundi(o.cells.TICKS*.025)]
	if n<0:line="Beat the guards first"
	elif n>0:line="Send %d more"%(o.cells.NEED-n) if n<o.cells.NEED else ""
	var held=prisoners(g,row)
	return box(h,{"title":"Prison","icon":"","gift":"Free %s"%("1 prisoner" if held==1 else ("%d prisoners"%held if held else "the prisoners")),"good":"They join your village","status":line,
		"clock":seconds((o.cells.TICKS-row.work)*.025) if line=="" else "","begun":row.work>.0,"share":row.work/float(o.cells.TICKS),"tone":h.HONEY,"ink":h.PALE})

static func _bed(h,o,s)->Dictionary:
	var n=o.cradle.resting[s.id].size()
	var free=o.cradle.room(s.team)>0
	var share=o.cradle.progress.get(s.id,.0)
	return box(h,{"title":"Lodge","icon":"","gift":"A new builder comes for free" if free else "No free bed for a new builder","good":"%d people rest here and heal"%n,
		"status":"" if free else "Build one more lodge","clock":seconds(o.cradle.wait(n,s.team)*(1.-share)) if free else "","begun":false,"share":share if free else .0,"tone":Color("ffc27a"),"ink":h.PALE})

static func seconds(t)->String:return "%d s"%maxi(1,ceili(t))

static func prisoners(g,row)->int:
	var n=row.held.size()
	if row.camp>=0:
		for s in g.omens.settlers:n+=int(s.camp==row.camp and s.state=="free")
	return n

# In a free match a Weather Stone that rests already holds its next gift.
static func coming(o,s):return s.kind=="weather" and s.rest>0 and o.g.stage_index<0

static func headline(o,s):
	if owned(o,s):return "You have "+A.ACTIONS[s.teach].title
	if s.kind=="needle" and s.state=="spent":return "You see where enemy boats land" if o.g.stage_index==2 else "The place is on your map"
	if rival(o,s):return "Enemies get "+o.vigils.gift_words(prize(o,s),s.count)
	var text=o.vigils.gives(s)
	return "Next: "+text.left(1).to_lower()+text.substr(1) if coming(o,s) else text

static func owned(o,s)->bool:return s.kind=="song" and o.vigils.knows(s.teach)

static func purpose(o,s):
	if owned(o,s):return o.vigils.use(s.teach)
	if s.kind=="needle" and s.state=="spent":return "Watch for the mark on your map"
	if s.kind=="landmark" and s.rest>0:return Landmarks.state_line(o.g,s)
	if rival(o,s):return "Stop them before they finish"
	return o.vigils.good(s)

# What is missing here, in a few words. Empty while a clock or nothing runs.
static func state_line(o,s):
	if s.kind=="landmark":return Landmarks.state_line(o.g,s)
	if s.state=="rising":return "Ready in a moment"
	if s.state=="spent" or owned(o,s):return ""
	if s.rest>0:return ""
	var n=s.get("heads",[0,0])
	if n[1]>0:return "Drive the enemies away"
	if n[0]>=s.need:return ""
	# They are still walking: do not ask for the same people again.
	var going=0
	for u in o.vigils.at_stone(s.id,0):going+=int(u.kneel==s.id or u.vow_on)
	var left=s.need-maxi(n[0],going)
	if left<=0:return "On their way"
	if left>=s.need:return o.vigils.ask(s)
	return "Send %d more people"%left if left>1 else "Send 1 more person"

# How long it still takes, once nothing is missing.
static func clock(o,s):
	if s.kind=="landmark":return Landmarks.left(o.g,s)
	if s.state!="open" or owned(o,s):return ""
	if s.rest>0:return "Again in "+seconds(s.rest*.025)
	var n=s.get("heads",[0,0])
	return seconds((s.ticks-s.progress)*.025) if n[0]>=s.need and n[1]<=0 else ""

# Everything a tip says and the box that holds it.
static func card(h,o,s)->Dictionary:
	var g=h.game
	var tone=side_ink(h,s)
	var share=clampf(s.progress/float(s.ticks),.0,1.)
	if s.rest>0:share=1.-float(s.rest)/maxf(1.,float(o.vigils.KINDS[s.kind].get("rest",1)))
	return box(h,{"title":o.vigils.title(s),"icon":(s.teach if s.kind=="song" else prize(o,s)) if s.kind in ["tide","song","landmark"] else "","gift":headline(o,s),"good":purpose(o,s),"status":state_line(o,s),"clock":clock(o,s),
		"begun":s.progress>.0,"share":share,"tone":tone if s.rest<=0 else h.HONEY,"ink":h.PALE if s.side<0 else tone.lightened(.3)})

static func side_ink(h,s)->Color:
	if s.side<0:return h.HONEY
	return h.game.tribes.color(s.side) if h.game.shared else (h.COOL if s.side==0 else h.RED)

# Nothing lies over a name, a bar or another plate: up, or down where the screen ends.
static func aside(h,r:Rect2)->Rect2:
	var down=false
	for step in 8:
		var hit=h.chip_taken.filter(func(o):return o.intersects(r.grow(3.)))
		if hit.is_empty():break
		down=down or hit[0].position.y-r.size.y-5.<62.
		r.position.y=hit[0].end.y+5. if down else hit[0].position.y-r.size.y-5.
	h.chip_taken.append(r)
	return r

# What the enemies at a Tide Stone get is not always what we would get.
static func rival(o,s)->bool:
	var n=s.get("heads",[0,0])
	return s.kind=="tide" and !o.g.shared and n[1]>0 and n[0]<=0
static func prize(o,s)->String:
	return o.stores.RIVAL.get(s.gift,s.gift) if rival(o,s) else s.gift

# What stays without the pointer: the strip of the Final Battle, and a small
# ring over a place where somebody works right now.
static func plates(h):
	var g=h.game
	var o=g.worship
	if !o or !o.view or g.photo:return
	if o.slack.on:
		_duel(h,o.slack)
		return
	if g.distance>=54.:return
	for s in o.vigils.stones:
		if s.state!="open" or s.rest>0 or !o.view.rows.has(s.id):continue
		if s.progress<=.0 and !s.get("heads",[]).any(func(n):return n>0):continue
		_ring(h,s.p,o.view.rows[s.id].tall,s.progress/float(s.ticks),side_ink(h,s),contested(g,s),1.-h.tips.seen("stone%d"%s.id))
	for row in o.cells.rows:
		if row.open>=0 or !row.holder or row.work<=.0:continue
		# Over the gate, where the work is.
		_ring(h,o.cells.Prison.at(o.cells.pen(row),.0,o.cells.GATE),1.45,row.work/float(o.cells.TICKS),h.HONEY,false,1.-h.tips.seen("cell%d"%row.id))

static func contested(g,s)->bool:
	var first=-1
	var n=s.get("heads",[])
	for r in n.size():
		if n[r]<=0:continue
		if first>=0 and !g.tribes.is_ally(first,r):return true
		first=r
	return false

# After everything else over the island, so no bar crosses the words.
static func tips(h):
	var g=h.game
	var o=g.worship
	if !o or !o.view or g.photo or o.slack.on or g.distance>=54.:
		h.tips.reset()
		return
	var list=things(h)
	h.tips.look(list)
	for thing in list:
		var a=h.tips.seen(thing.key)
		if a>.0 and g.visible_at(thing.p):_tip(h,thing,a)

# What a landmark is good for, while the pointer is on its mark on the map. On
# the island its tip says it.
static func pointed(h)->String:
	var g=h.game
	var o=g.worship
	if !o or g.photo or g.basin.active_view() or !h.mapbox.has_point(h.cursor):return ""
	var s=o.vigils.near((h.cursor-h.mapbox.get_center())/h.mapbox.size*g.world.view,1.8)
	if s==null or s.kind!="landmark":return ""
	return o.vigils.tip(s) if s.rest<=0 else "%s   /   %s. %s. %s."%[s.title,o.vigils.gives(s),Landmarks.state_line(g,s),Landmarks.left(g,s)]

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
		elif g.shared:tone=g.tribes.color(s.side) if s.side>=0 else g.tribes.FREE
		if s.kind=="landmark":
			_steps(h,m,tone)
			if s.progress>.0:h.brush.draw_arc(m,9.,-PI*.5,-PI*.5+TAU*s.progress/s.ticks,20,tone,1.8,true)
			continue
		var shape=PackedVector2Array([m+Vector2(-3,4),m+Vector2(-2.3,-3),m+Vector2(0,-5),m+Vector2(2.3,-3),m+Vector2(3,4)])
		var rim=PackedVector2Array()
		for p in shape:rim.append(m+(p-m)*1.42)
		h.brush.draw_colored_polygon(rim,h.INK)
		h.brush.draw_colored_polygon(shape,tone)
		if s.progress>.0:h.brush.draw_arc(m,8.,-PI*.5,-PI*.5+TAU*s.progress/s.ticks,20,tone,1.5,true)

# A landmark: a small stepped temple.
static func _steps(h,m,tone):
	for grow in [1.3,.0]:
		for row in [[5.2,1.,5.],[3.6,-2.,1.4],[1.8,-5.,-1.6]]:
			h.brush.draw_rect(Rect2(m.x-row[0]-grow,m.y+row[1]-grow,row[0]*2.+grow*2.,row[2]-row[1]+grow*2.),h.INK if grow>.0 else tone)

# Ready casts sit along the rim: pale for a gift, gold for one you paid.
static func seal(h,id,mid,scale0):
	var g=h.game
	var o=g.worship
	if !o or !o.stores.KEEP.has(id):return
	var gifts=o.stores.gifts(id,g.me)
	var held=o.stores.stored(id,g.me)
	var pouring=o.stores.sides[g.me].pour==id
	if pouring:
		var share=clampf(o.stores.sides[g.me].fill/o.stores.price(id),.0,1.)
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
	var gifts=st.gifts(id,g.me)
	var held=st.stored(id,g.me)
	var line=""
	if gifts:line="%d free cast%s"%[gifts,"" if gifts==1 else "s"]
	if held:line+=("  +  " if line!="" else "")+"%d saved"%held
	if st.sides[g.me].pour==id:return (line+"   /   " if line!="" else "")+"Saving up %d%%. Right-click to stop."%int(100.*st.sides[g.me].fill/st.price(id))
	if held>=st.KEEP[id]:return line+"   /   Full"
	return (line+"   /   " if line!="" else "")+"Right-click to save one for later: %d Light."%ceili(st.price(id))
