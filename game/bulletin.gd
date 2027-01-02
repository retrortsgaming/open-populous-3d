extends RefCounted
# The line at the foot of the screen. Same words and the same priorities as
# build 44, now with a kind (hint, order, notice, alarm), an icon, drawn keys
# and an eased entrance. Text that only changes its numbers stays put.
const C=preload("res://carve.gd")
const SEP="    /    "
var h
var said=""
var stem=""
var parts=[]
var kind="hint"
var glyph=""
var tone=Color.WHITE
var at0=0
var shown=.0
var swap=1.
var wide=.0
var frame_ms=0
var digits=RegEx.create_from_string("[0-9]+")
var box=Rect2()       # where the line is, for a click on it
var keyed=RegEx.create_from_string("^(Esc|Space|Backspace|F[0-9]+|[A-Z0-9])\\s{2,}(.+)$")
func _init(hud):h=hud
func reset():
	said=""
	stem=""
	shown=.0
	wide=.0
func say(msg,color,which,picture,x,y):
	var now=Time.get_ticks_msec()
	var dt=clampf((now-frame_ms)*.001,.0,.1)
	frame_ms=now
	if msg!="":
		var key=digits.sub(msg,"#",true)+which
		if key!=stem:
			if stem=="" or shown<.05:wide=.0
			stem=key
			swap=.0 if shown>.2 else 1.
			at0=now
		if msg!=said:
			said=msg
			parts.clear()
			for piece in msg.split(" / "):
				piece=piece.strip_edges()
				if piece=="":continue
				var hit=keyed.search(piece)
				parts.append([hit.get_string(1),hit.get_string(2)] if hit else ["",piece])
		kind=which
		tone=color
		glyph=picture
		shown=minf(1.,shown+dt/.16)
		swap=minf(1.,swap+dt/.15)
	else:
		shown=maxf(.0,shown-dt/.22)
		if shown<=.0:
			stem=""
			said=""
			box=Rect2()
			return
	draw(x,y,dt,msg!="")
func draw(x,y,dt,live):
	var limit=h.size.x-277.
	var sz=17
	var f=h.pen
	var lead=36. if glyph!="" else 16.
	var run=measure(f,sz)
	while run+lead+18.>limit and sz>13:
		sz-=1
		run=measure(f,sz)
	var want=run+lead+18.
	wide=want if wide<=.0 else lerpf(wide,want,1.-exp(-dt*22.))
	if absf(wide-want)<.6:wide=want
	var a=smoothstep(.0,1.,shown)
	var top=y-69.+(1.-a)*8.
	var r=Rect2(roundf(x-wide*.5),roundf(top),roundf(wide),39)
	box=r if live and shown>.5 else Rect2()
	var way=live and h.game.notice_at!=null and said==h.game.notice
	C.sheet(h.brush,r,"slate",0,(Color(1.25,1.2,1.1,a) if way and r.has_point(h.game.get_viewport().get_mouse_position()) else Color(1,1,1,.96*a)))
	if kind in ["alarm","deny"]:
		var beat=.75+.25*cos((Time.get_ticks_msec()-at0)*.006) if Time.get_ticks_msec()-at0<2100 else 1.
		h.brush.draw_rect(Rect2(r.position+Vector2(3,6),Vector2(3,27)),Color(C.EMBER,a*beat))
	elif kind=="notice":h.brush.draw_rect(Rect2(r.position+Vector2(3,6),Vector2(3,27)),Color("9a4a66")*Color(1,1,1,a))
	var ink=a*smoothstep(.0,1.,swap)
	if glyph!="":h.carve.icon(glyph,Vector2(r.position.x+22.,top+19.5),25,Color(1,1,1,ink))
	var px=r.position.x+lead
	var base=top+26.
	var body=tone
	for i in parts.size():
		if i:
			h.brush.draw_circle(Vector2(px+11.,top+20.),1.6,Color(C.HONEY,.75*ink),true,-1.,true)
			px+=22.
		var piece=parts[i]
		if piece[0]!="":
			var w=maxf(21.,ceilf(h.width(h.strong,piece[0],13))+12.)
			C.slices(h.brush,"keycap",Rect2(px,top+8.5,w,22.),Color(1,1,1,ink))
			h.brush.draw_string(h.strong,Vector2(px+w*.5-h.width(h.strong,piece[0],13)*.5,top+23.5).round(),piece[0],HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color(C.INK,ink))
			px+=w+7.
		var c=body if i==0 else C.STONE
		h.brush.draw_string(f,Vector2(px,base+1.),piece[1],HORIZONTAL_ALIGNMENT_LEFT,-1,sz,Color(C.DEEP,.7*ink))
		h.brush.draw_string(f,Vector2(px,base),piece[1],HORIZONTAL_ALIGNMENT_LEFT,-1,sz,Color(c,ink))
		px+=h.width(f,piece[1],sz)
	if live:h.measured(said,Rect2(x-want*.5+4.,y-62.,want-8.,24.),sz,want)
# A line that tells of something out there leads to it.
func press(s)->bool:
	var g=h.game
	if g.notice_at==null or g.expiry<=.0 or said!=g.notice or !box.has_point(s):return false
	g.look_at_place(g.notice_at)
	g.mixbus.fx("click",.3)
	return true
func measure(f,sz):
	var run=.0
	for i in parts.size():
		if i:run+=22.
		if parts[i][0]!="":run+=maxf(21.,ceilf(h.width(h.strong,parts[i][0],13))+12.)+7.
		run+=h.width(f,parts[i][1],sz)
	# In a small window the letters come out a little wider than measured.
	return run*1.02
