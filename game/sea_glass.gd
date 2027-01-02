extends RefCounted

# A single family of brass and enamel shapes. Only open menus draw them.
# Motion follows the pointer or existing keyboard focus. A hover never
# survives the edge of a control, changes its bounds or plays a sound.
# slate.gd paints the same shapes in stone, gold and parchment (look ui_menus).
var DEEP=Color("06151f")
var LIP=Color("527577")
var GOLD=Color("efbb67")
var LIGHT=Color("ffe5a0")
var TEXT=Color("fff2d6")
var SEA=Color("98ead4")
var FAINT=Color("bad5ce")

var h
# True for the kit that paints stone, gold and parchment.
var stone=false
var scope=""
var clock=.0
var entered={}
var switches={}

# Faces for names and for sentences. The older kit has one of each.
var carved
var hand
func _init(hud):
	h=hud
	carved=h.strong
	hand=h.font

func begin(tag):
	var now=Time.get_ticks_msec()*.001
	if scope!=tag or now-clock>.7:
		entered.clear()
		switches.clear()
	scope=tag
	clock=now

func light(id,hot):
	if !hot:
		entered.erase(id)
		return .0
	if !entered.has(id):entered[id]=clock
	return .42+.58*smoothstep(.0,.125,clock-entered[id])

func hot_at(id,r):
	var book=h.book
	if book.page!="" and book.focus>=0:return book.focus==h.buttons.size()
	return book.hot(id,r)

func _rim(r,k):
	var a=r.position
	var b=r.end
	return PackedVector2Array([
		a+Vector2(k,0),Vector2(b.x-k,a.y),Vector2(b.x,a.y+k),b-Vector2(0,k),
		b-Vector2(k,0),Vector2(a.x+k,b.y),Vector2(a.x,b.y-k),a+Vector2(0,k)])

func bevel(r,k,high,low):
	var colors=PackedColorArray([high,high,high,low,low,low,low,high])
	h.brush.draw_polygon(_rim(r,k),colors)

func _flat(r,k,tint):
	h.brush.draw_colored_polygon(_rim(r,k),tint)

func stroke(r,k,high,low):
	# A one-unit nested fill can lose a complete edge at 720p. Cover
	# even the subpixel left and bottom spans with a continuous AA line.
	var path=_rim(r,k)
	path.append(path[0])
	h.brush.draw_polyline_colors(path,PackedColorArray([high,high,high,low,low,low,low,high,high]),1.32,true)

func rule(x,y,length0,tint):
	var center=Vector2(x,y)
	var half=Vector2(length0*.5,0.)
	h.brush.draw_polyline_colors(PackedVector2Array([center-half,center,center+half]),
		PackedColorArray([Color(tint,.0),tint,Color(tint,.0)]),1.25,true)

func diamond(o,k,tint):
	h.pip(o+Vector2.DOWN,k,DEEP)
	h.pip(o,k,tint.darkened(.24))
	h.brush.draw_colored_polygon(PackedVector2Array([o+Vector2.LEFT*k*3.35,o+Vector2.UP*k*3.65,o+Vector2.RIGHT*k*3.35]),tint.lightened(.19))

func _fret(corner,s):
	# A squared-off curl like the two spirals in the title lettering.
	var points=PackedVector2Array()
	for d in [Vector2(32,7),Vector2(17,7),Vector2(7,17),Vector2(7,32),Vector2(15,32),Vector2(15,22),Vector2(23,14),Vector2(31,14),Vector2(31,21),Vector2(25,21)]:
		points.append(corner+d*s)
	h.brush.draw_polyline(points,Color("483a2d"),3.2,true)
	h.brush.draw_polyline(points,Color("d8a863"),1.45,true)
	diamond(corner+Vector2(25,21)*s,.78,LIGHT)

# The world behind an open page.
func dim():
	h.rect(0,0,h.size.x,h.size.y,Color("020e18aa"))

func shell(r):
	var shadow=r
	shadow.position.y+=6.
	_flat(shadow.grow(6.),20.,Color("010b161a"))
	_flat(shadow.grow(2.),17.,Color("02081473"))
	_flat(r.grow(1.),16.,DEEP)
	bevel(r,15.,Color("ffe0a2"),Color("aa723b"))
	_flat(r.grow(-2.),14.,DEEP)
	bevel(r.grow(-4.),13.,Color("2d5a5a"),Color("4b5a4a"))
	bevel(r.grow(-5.),12.,Color("143a43"),Color("081e2b"))
	for corner in [Vector2(-1,-1),Vector2(1,-1),Vector2(-1,1),Vector2(1,1)]:
		_fret(r.get_center()+r.size*corner*.5,-corner)

func heading(overline,x,y):
	h.label(h.strong,overline,x,y+6,16,LIGHT,1,181)
	for side in [-1,1]:
		var inner=Vector2(x+side*104.,y)
		var outer=inner+Vector2(side*87.,0)
		h.brush.draw_polyline_colors(PackedVector2Array([inner,outer]),
			PackedColorArray([Color(GOLD,.14),GOLD]),1.45,true)
		diamond(outer,1.21,LIGHT)
		h.pip(outer+Vector2(side*9,0),.55,GOLD)

func focus(r,inset=2.):
	var path=_rim(r.grow(inset),6.)
	path.append(path[0])
	h.brush.draw_polyline(path,Color("05141a"),4.,true)
	h.brush.draw_polyline(path,Color("a7ffeb"),2.,true)

func keycap(center,caption,w=27.,lit=.0,ink=LIGHT):
	var box=Rect2((center-Vector2(w*.5,12.)).round(),Vector2(w,24))
	_flat(box,3.,Color("0a222b"))
	stroke(box.grow(-.6),2.65,LIP.lerp(LIGHT,lit),LIP.lerp(GOLD,lit))
	h.label(h.strong,caption,center.x,center.y+5,15,ink,1,w-5.)

# Raised controls, flat toggles and sun-coloured primary actions.
func press_depth(_id,_hot):
	return .0

func plate(r,lit=.0,primary=false,enabled=true,_down=.0):
	if !enabled:
		_flat(r,5.,Color("0b232e"))
		stroke(r.grow(-.6),4.4,Color("3e5b61"),Color("314d55"))
		return
	var shade=r
	shade.position.y+=2.
	_flat(shade,5.,Color("021017a8"))
	if primary:
		bevel(r,5.,Color("fff1ba"),Color("935323"))
		_flat(r.grow(-1.),4.,Color("c68a42"))
		bevel(r.grow(-2.),3.,Color("ffe7a2").lerp(Color("fff3c1"),lit),Color("eaae53").lerp(Color("ffcf78"),lit))
		h.rect(r.position.x+7,r.position.y+2,r.size.x-14,1,Color("fff6c1"))
		for side in [-1,1]:
			var p=r.get_center()+Vector2((r.size.x*.5-21.-lit*3.)*side,0)
			h.pip(p,1.12,Color("805225"))
			h.pip(p,.55,Color("ffedac"))
	else:
		bevel(r,5.,Color("1e454b").lerp(Color("2c6766"),lit),Color("102c36").lerp(Color("184450"),lit))
		stroke(r.grow(-.6),4.4,Color("73958d").lerp(LIGHT,lit),Color("436369").lerp(GOLD,lit))
		if lit>.0:rule(r.get_center().x,r.end.y-2,lit*(r.size.x-16.),LIGHT)

func row(r,lit,selected=false):
	if lit<=.0 and !selected:return
	var preview=!selected and scope.ends_with("/campaign")
	var color=Color("21494e") if selected else Color("123740")
	var high=Color("1a444c") if preview else Color("275757")
	var low=Color("112f39") if preview else Color("1d4b52")
	bevel(r,4.,color.lerp(high,lit),color.lerp(low,lit))
	if preview:
		# Only the selected chapter gets a solid band. A pointed mark
		# means the mouse is over a different chapter without choosing it.
		var p=Vector2(r.position.x+7.+lit*2.,r.get_center().y)
		h.brush.draw_polyline(PackedVector2Array([p-Vector2(6,7),p,p+Vector2(-6,7)]),SEA,2.4,true)
	else:
		h.rect(r.position.x,r.position.y+4,3,r.size.y-8,GOLD.lerp(LIGHT,lit) if selected else SEA)

func _stroke(o,path,tint):
	var line=PackedVector2Array()
	for p in path:line.append(o+p)
	h.brush.draw_polyline(line,tint,1.85,true)

func insignia(symbol,o,tint):
	# Forms are defined around a twenty-pixel square and kept out of type.
	o=o.round()
	match symbol:
		"settings":
			for i in 8:
				var p=Vector2.from_angle(PI*.25*i)
				h.brush.draw_line(o+p*6.,o+p*9.5,tint,2.4,true)
			h.brush.draw_arc(o,6.25,0.,TAU,22,tint,1.8,true)
			h.brush.draw_circle(o,2.45,tint,true,-1.,true)
		"guide":
			for side in [-1,1]:
				_stroke(o,[Vector2(0,-5),Vector2(side*4,-7),Vector2(side*10,-7),Vector2(side*10,6),Vector2(side*4,6),Vector2(0,8)],tint)
			h.brush.draw_line(o-Vector2(0,5),o+Vector2(0,8),tint,1.7,true)
		"exit":
			_stroke(o,[Vector2(1,-5),Vector2(1,-8),Vector2(-8,-8),Vector2(-8,8),Vector2(1,8),Vector2(1,5)],tint)
			_stroke(o,[Vector2(5,-4),Vector2(9,0),Vector2(5,4)],tint)
			h.brush.draw_line(o-Vector2(3,0),o+Vector2(9,0),tint,1.9,true)
		"archive":
			_stroke(o,[Vector2(-7,-8),Vector2(7,-8),Vector2(7,8),Vector2(-7,8),Vector2(-7,-8)],tint)
			h.brush.draw_line(o+Vector2(-4,-8),o+Vector2(-4,8),tint,1.3,true)
			h.brush.draw_colored_polygon(PackedVector2Array([o+Vector2(-1,-8),o+Vector2(4,-8),o+Vector2(4,2),o+Vector2(1.5,0),o+Vector2(-1,2)]),tint)
		"together":
			# Two people side by side.
			for side in [-1,1]:
				h.brush.draw_circle(o+Vector2(side*5,-4.5),3.3,tint,false,1.8,true)
				h.brush.draw_arc(o+Vector2(side*5,8),5.2,PI,TAU,14,tint,1.8,true)
		"resume":
			_stroke(o,[Vector2(-5,-8),Vector2(8,0),Vector2(-5,8),Vector2(-5,-8),Vector2(8,0)],tint)
		"back":
			_stroke(o,[Vector2(-2,-7),Vector2(-9,0),Vector2(-2,7)],tint)
			_stroke(o,[Vector2(-9,0),Vector2(9,0)],tint)
		"campaign":
			# The folded chart of the route.
			_stroke(o,[Vector2(-9,-6),Vector2(-3,-8),Vector2(3,-6),Vector2(9,-8),Vector2(9,6),Vector2(3,8),Vector2(-3,6),Vector2(-9,8),Vector2(-9,-6)],tint)
			for x in [-3,3]:h.brush.draw_line(o+Vector2(x,-7),o+Vector2(x,7),tint,1.5,true)
		"world":
			h.brush.draw_arc(o,8.35,.0,TAU,32,tint,1.85,true)
			_stroke(o,[Vector2(-8,0),Vector2(8,0)],tint)
			for side in [-1,1]:_stroke(o,[Vector2(0,-8),Vector2(side*3,-4.5),Vector2(side*4,0),Vector2(side*3,4.5),Vector2(0,8)],tint)
		"menu":
			_stroke(o,[Vector2(-9.5,0),Vector2(0,-8.5),Vector2(9.5,0)],tint)
			_stroke(o,[Vector2(-6.5,-2),Vector2(-6.5,8),Vector2(6.5,8),Vector2(6.5,-2)],tint)
		"locate":
			h.brush.draw_arc(o+Vector2(0,-2.5),6.2,PI*.85,PI*2.15,24,tint,1.85,true)
			_stroke(o,[Vector2(-5.5,.3),Vector2(0,9),Vector2(5.5,.3)],tint)
			h.brush.draw_circle(o+Vector2(0,-2.5),2.1,tint,true,-1.,true)
		"sound","silent":
			_stroke(o,[Vector2(-9,-3),Vector2(-5,-3),Vector2(0,-7.5),Vector2(0,7.5),Vector2(-5,3),Vector2(-9,3),Vector2(-9,-3)],tint)
			if symbol=="sound":
				for k in 2:h.brush.draw_arc(o+Vector2(1,0),4.+4.*k,-PI*.27,PI*.27,12,tint,1.7,true)
			else:
				for side in [-1,1]:_stroke(o,[Vector2(3.5,-3.5*side),Vector2(9.5,3.5*side)],tint)
		"save","load":
			_stroke(o,[Vector2(-9,-1),Vector2(-9,8),Vector2(9,8),Vector2(9,-1)],tint)
			var sign0=1 if symbol=="save" else -1
			var tip=o+Vector2(0,3 if sign0==1 else -8)
			_stroke(tip,[Vector2(-4,-4*sign0),Vector2.ZERO,Vector2(4,-4*sign0)],tint)
			h.brush.draw_line(tip,tip-Vector2(0,11*sign0),tint,1.9,true)
		"auto","replay":
			if symbol=="auto":
				h.brush.draw_arc(o,8.35,.0,TAU,32,tint,1.8,true)
				_stroke(o,[Vector2(0,-5),Vector2(0,0),Vector2(4,2)],tint)
			else:
				h.brush.draw_arc(o,7.65,-PI*.81,PI*.87,29,tint,1.9,true)
				_stroke(o,[Vector2(-7,-10),Vector2(-7,-4),Vector2(-1,-4)],tint)

func button(id,r,caption,primary=false,symbol=""):
	var lit=light(id,hot_at(id,r))
	h.buttons.append([id,r])
	plate(r,lit,primary)
	var at=r.get_center()
	var text_color=Color("302519") if primary else TEXT.lerp(LIGHT,lit)
	var size0=19 if primary else 18
	var room=r.size.x-(57 if primary else 19)
	if symbol!="":
		var span=h.width(h.strong,caption,size0)
		if span+43.<r.size.x:
			insignia(symbol,at-Vector2(span*.5+6.,.0),GOLD.lerp(LIGHT,lit))
			at.x+=15
			room-=26.
	h.label(h.strong,caption,at.x,at.y+6,size0,text_color,1,room)

# One line of a command list: sign, words and shortcut, always in the same
# places, so a column of them reads as a table.
func command(id,r,symbol,caption,key="",primary=false,enabled=true):
	var hot=enabled and hot_at(id,r)
	var lit=light(id,hot)
	var down=press_depth(id,hot)
	plate(r,lit,primary,enabled,down)
	if enabled:h.buttons.append([id,r])
	var y=r.get_center().y+1.6*down
	var ink=Color("2d1c0d") if primary else (TEXT.lerp(LIGHT,lit) if enabled else FAINT.darkened(.28))
	insignia(symbol,Vector2(r.position.x+28,y),GOLD.lerp(LIGHT,lit) if enabled and !primary else ink)
	var room=r.size.x-66.
	if key!="":
		var w=maxf(30.,ceilf(h.width(h.strong,key,15))+20.)
		keycap(Vector2(r.end.x-14.-w*.5,y),key,w,lit,LIGHT if enabled else ink)
		room-=w+10.
	carve(carved,caption,r.position.x+52,y+6,20 if primary else 18,ink,0,room,Color("ffe9ae90") if primary else Color("060a0cc0"))

func tab(id,r,caption,active):
	button(id,r,caption,active)

func slider(slot,factor,lit):
	h.brush.draw_rect(slot.grow(2),DEEP)
	h.brush.draw_rect(slot,Color("325260"))
	var end_x=slot.position.x+slot.size.x*factor
	h.rect(slot.position.x,slot.position.y,end_x-slot.position.x,slot.size.y,Color("63c4ad"))
	h.rect(slot.position.x,slot.position.y,end_x-slot.position.x,2,h.JADE)
	var point=Vector2(end_x,slot.get_center().y)
	h.brush.draw_circle(point,10.+lit,DEEP,true,-1.,true)
	h.brush.draw_circle(point,8.5+lit,h.HONEY.lerp(h.SHELL,lit),true,-1.,true)
	h.pip(point,1.08,h.UMBER)

func carve(f,t,x,y,sz,c,align=0,limit=-1,_shadow=Color.TRANSPARENT):
	h.label(f,t,x,y,sz,c,align,limit)

func well(r):
	h.brush.draw_rect(r,Color("0619276a"))

# On and off remain written out. Switch position, shape and brightness
# all change together, so colour is never the only cue.
func toggle(id,r,caption,lit):
	var on=caption=="On"
	var target=1. if on else .0
	if !switches.has(id):switches[id]=Vector3(target,target,clock)
	var s=switches[id]
	var amount=lerpf(s.x,s.y,smoothstep(.0,.115,clock-s.z))
	if target!=s.y:switches[id]=Vector3(amount,target,clock)
	var c=r.get_center()
	var track=Rect2(c.x+3,c.y-9,43,18)
	var edge=Color("678889").lerp(Color("72cdbb"),target)
	_flat(track,5.,Color("091e27").lerp(Color("147568"),target))
	stroke(track.grow(.5),5.5,edge,edge.darkened(.13))
	var p=c+Vector2(13+23*amount,0.)
	h.brush.draw_circle(p,6.55,FAINT.lerp(Color("d4fff0"),amount),true,-1.,true)
	h.label(h.strong,caption,c.x-28,c.y+6,18,SEA.lerp(Color("d7fff1"),lit) if on else FAINT,1,55)

func pointer(p,side,tone):
	_stroke(p,[Vector2(-side*5,-6),Vector2.ZERO,Vector2(-side*5,6)],tone)

# Each main choice has its own setting. The three symbols are the same
# ones used on the chart, drawn independently of the camera background.
func choice(id,r,featured=false,compact=false):
	var lit=light(id,hot_at(id,r))
	h.buttons.append([id,r])
	var at=r.get_center()
	var shadow=r
	shadow.position.y+=3.
	_flat(shadow,8.,Color("020b12a6"))
	var rim=Color("d4c393") if featured else Color("84b9b1")
	_flat(r,9.,DEEP)
	stroke(r.grow(-.65),8.35,rim.lerp(Color("ffecb6"),lit),Color("71674f" if featured else "426665").lerp(GOLD,lit))
	var top=Color("224e56" if featured else "193b47")
	var base=Color("10303c" if featured else "0e2632")
	bevel(r.grow(-3.),7.,top.lerp(Color("285f5f"),lit),base.lerp(Color("154753"),lit))
	var o=Vector2(r.position.x+43,at.y)
	var radius=23.5 if compact else 28.
	h.brush.draw_circle(o,radius,Color("08232efa"),true,-1.,true)
	h.brush.draw_arc(o,radius,-PI*.81,PI*.24,29,Color(rim,.72),1.25,true)
	h.brush.draw_arc(o,radius,PI*.32,PI*1.18,26,Color(rim,.43),1.25,true)
	diamond(o+Vector2(-radius*.67,-radius*.75),.66+lit*.37,GOLD)
	if lit>.0:
		# A brief reflection across the bevel, never an ambient flicker.
		var t=(lit-.42)/.58
		rule(lerpf(r.position.x+70.,r.end.x-70.,t),r.position.y+2.25,120.,Color(LIGHT,.26+.74*sin(t*PI)))
	return lit

func footer(y):
	var border=Color("bc9b61a0")
	h.rect(27,y-31,h.size.x-54,1,border)
	for edge in [27.,h.size.x-27.]:diamond(Vector2(edge,y-31.),.83,GOLD)
	h.label(h.font,"OpenPopulous3D    /    "+h.version_text+"     •     Independent fan project",29,y,16,FAINT,0,h.size.x-690)
	# With no highlighted row, Enter has a specific default action. Keep
	# all keycaps stationary when pointer or keyboard takes focus again.
	var enter="Select"
	if h.stone.hover=="":
		enter="Campaign" if h.campaign.available() else ("Play" if h.game.store_id[0]!="" else "Find game")
	var reserve=maxf(h.width(h.strong,"Campaign",15),h.width(h.strong,"Find game",15))
	var x=h.size.x-29.
	for pair in [["M","Sound",27.],["F11","Fullscreen",40.],["Enter",enter,52.],["Tab","Navigate",36.]]:
		x-=reserve if pair[0]=="Enter" else h.width(h.strong,pair[1],15)
		h.label(h.strong,pair[1],x,y,15,TEXT)
		x-=9.
		keycap(Vector2(x-pair[2]*.5,y-5.),pair[0],pair[2])
		x-=pair[2]+26.
