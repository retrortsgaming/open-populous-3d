extends "res://sea_glass.gd"

# The build 45 menu materials: slate for shells and buttons, hammered gold
# for frames and the one main action, plum cloth for "you are here" and
# parchment for anything to read. Same shapes, bounds and rules as the
# kit it replaces.
const SLATE_HI=Color("465d64")
const SLATE=Color("2c3e45")
const SLATE_LO=Color("18242a")
const WALL=Color("263840")
const WALL_LO=Color("121c21")
const PLUM_HI=Color("7a3350")
const PLUM_LO=Color("3e1a33")
const PAPER=Color("e9d8ac")
const PAPER_LO=Color("d5bd87")
const INKED=Color("2a1b10")
const SOFT_INK=Color("5c3d22")
const STITCH=Color("d6a04c")
const MEAN={"slate":.785,"parchment":.915,"cloth":.727,"gold":1.}
const SPAN={"slate":512.,"parchment":480.,"cloth":190.,"gold":230.}
static var stock={}
const Looks=preload("res://looks.gd")
var pressed_at={}
# A page that opens over the world fades in with its own dusk. A page that
# follows another only settles, because the dusk is already there.
var born=-9.
var fades=false
var drawn=-9   # the frame this kit drew a page in last
var headless=DisplayServer.get_name()=="headless"

func _init(hud):
	super(hud)
	stone=true
	DEEP=Color("0b1114")
	LIP=Color("6d7f80")
	GOLD=Color("e2b866")
	LIGHT=Color("ffe5a8")
	TEXT=Color("f4e8cc")
	SEA=Color("9fe3cf")
	FAINT=Color("c2cbc3")
	hand=h.family(["Constantia","Cambria","Georgia","Noto Serif"])
	var bold=h.family(["Constantia","Cambria","Georgia","Noto Serif"],700)
	# Constantia's own figures hang below the line. Ask for lining ones of
	# equal width, so a clock never shifts and numbers sit level.
	carved=FontVariation.new()
	carved.base_font=bold
	carved.opentype_features={"lnum":1,"tnum":1}
	var plain=FontVariation.new()
	plain.base_font=hand
	plain.opentype_features={"lnum":1}
	hand=plain
	if stock.is_empty():
		for id in ["slate","parchment","cloth","gold","edges","frets"]:
			var t=CanvasTexture.new()
			t.diffuse_texture=load("res://menu_art/"+id+".png")
			t.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			t.texture_repeat=CanvasItem.TEXTURE_REPEAT_ENABLED if id!="frets" else CanvasItem.TEXTURE_REPEAT_DISABLED
			stock[id]=t

func begin(tag):
	var before=scope
	# Was no page to be seen in between? Counted in frames: on a slow PC the time
	# between two pictures of the same page can be as long as you like.
	var frame=Engine.get_frames_drawn()
	var idle=frame-drawn>2
	drawn=frame
	super(tag)
	if tag!=before or idle:
		born=clock
		fades=idle or before in ["","title"] or tag=="title"
	if fades and h.game.state in ["menu","pause"] and arrival()<1.:
		h.self_modulate.a*=arrival()

# 0 to 1 over the opening. Real time, so it also ends while paused.
func arrival():
	if headless or !Looks.on("ui_motion"):return 1.
	var t=clampf((clock-born)/(.20 if fades else .14),0.,1.)
	return 1.-pow(1.-t,3.)

func settle_page(r):
	var k=arrival()
	if k>=1. or h.game.settings.calm or h.game.state not in ["menu","pause"]:return
	var s=lerpf(.985 if fades else .994,1.,k)
	h.brush.draw_set_transform(r.get_center()*(1.-s)+Vector2(0,(1.-k)*5.),.0,Vector2(s,s))

# A material inside any convex outline, lit from above. The extra centre
# point lets a large panel fall off softly toward its own edges.
func fill(path,kind,high,low,glow=.0):
	var box=Rect2(path[0],Vector2.ZERO)
	for p in path:box=box.expand(p)
	var middle=box.get_center()
	var points=PackedVector2Array([middle])
	points.append_array(path)
	var colors=PackedColorArray()
	var uvs=PackedVector2Array()
	var indices=PackedInt32Array()
	for i in points.size():
		var p=points[i]
		var c=high.lerp(low,clampf((p.y-box.position.y)/maxf(1.,box.size.y),0.,1.))
		if i==0:c=c.lightened(glow) if glow>=.0 else c.darkened(-glow)
		var k=1./MEAN[kind]
		colors.append(Color(c.r*k,c.g*k,c.b*k,c.a))
		uvs.append(p/SPAN[kind])
		if i>0:indices.append_array(PackedInt32Array([0,i,1+i%path.size()]))
	RenderingServer.canvas_item_add_triangle_array(h.get_canvas_item(),indices,points,colors,uvs,PackedInt32Array(),PackedFloat32Array(),stock[kind].get_rid())

func outline(path,color,width0=1.2):
	var line=PackedVector2Array(path)
	line.append(line[0])
	h.brush.draw_polyline(line,color,width0,true)

# Straight mouldings with mitred joints. Each side has its own strip, lit
# for the direction it faces, so the light never turns around a corner.
func moulding(r,k,thick,tint=Color.WHITE):
	var outer=_rim(r,k)
	var inner=_rim(r.grow(-thick),maxf(1.,k-thick*.414))
	var strip=[0,0,2,3,3,1,1,0]
	for i in 8:
		var j=(i+1)%8
		var length0=outer[i].distance_to(outer[j])
		var y0=(strip[i]*96.+16.)/512.
		var y1=y0+64./512.
		var u=length0/160.
		var inset=(length0-inner[i].distance_to(inner[j]))*.5/160.
		h.brush.draw_polygon(PackedVector2Array([outer[i],outer[j],inner[j],inner[i]]),PackedColorArray([tint]),
			PackedVector2Array([Vector2(0,y0),Vector2(u,y0),Vector2(u-inset,y1),Vector2(inset,y1)]),stock.edges)
	outline(outer,Color("140b05"),1.3)
	outline(inner,Color("0a0704cc"),1.1)

# One soft shadow below the panel: three rings whose alpha falls to nothing.
func shade(r,k,reach,strength):
	var base=r
	base.position.y+=reach*.45
	var rings=[[-reach*.45-8.,.62],[0.,.60],[reach*.30,.34],[reach*.72,.09],[reach*1.25,.0]]
	var points=PackedVector2Array()
	var colors=PackedColorArray()
	var indices=PackedInt32Array()
	for ring in rings:
		var bend=maxf(3.,k+maxf(-2.,ring[0]*1.1))
		var s=base.grow(ring[0])
		# Round corners, so that no straight chamfer shows in the falloff.
		for corner in 4:
			var out=Vector2(1 if corner in [1,2] else -1,1 if corner>1 else -1)
			var middle=s.get_center()+(s.size*.5-Vector2(bend,bend))*out
			for step in 5:
				points.append(middle+Vector2.from_angle(PI*(1.+corner*.5+step*.125))*bend)
				colors.append(Color(.0,.008,.015,ring[1]*strength))
	for i in rings.size()-1:
		for j in 20:
			var a=i*20+j
			var b=i*20+(j+1)%20
			indices.append_array(PackedInt32Array([a,b,b+20,a,b+20,a+20]))
	RenderingServer.canvas_item_add_triangle_array(h.get_canvas_item(),indices,points,colors)

func dim():
	# Dusk around the page. The middle of the scene stays readable.
	var z=h.size
	var c=z*.5
	var points=PackedVector2Array([c])
	var colors=PackedColorArray([Color("040a10a0")])
	var indices=PackedInt32Array()
	for ring in 2:
		for i in 32:
			var d=Vector2.from_angle(TAU*i/32.)
			points.append(c+d*Vector2(z.x,z.y)*(.42 if ring==0 else .76))
			colors.append(Color("040a10a8") if ring==0 else Color("02060aee"))
	for i in 32:
		var j=(i+1)%32
		indices.append_array(PackedInt32Array([0,1+i,1+j,1+i,33+i,33+j,1+i,33+j,1+j]))
	RenderingServer.canvas_item_add_triangle_array(h.get_canvas_item(),indices,points,colors)

func shell(r):
	settle_page(r)
	shade(r,16.,26.,1.)
	fill(_rim(r.grow(-6.),12.),"slate",WALL,WALL_LO,.13)
	# The frame throws a short shadow onto the stone.
	var inside=r.grow(-8.)
	h.brush.draw_polygon(PackedVector2Array([inside.position,Vector2(inside.end.x,inside.position.y),Vector2(inside.end.x-10,inside.position.y+11),inside.position+Vector2(10,11)]),
		PackedColorArray([Color("00000088"),Color("00000088"),Color("00000000"),Color("00000000")]))
	h.brush.draw_polygon(PackedVector2Array([inside.position,inside.position+Vector2(9,11),Vector2(inside.position.x+9,inside.end.y-9),Vector2(inside.position.x,inside.end.y)]),
		PackedColorArray([Color("00000066"),Color("00000000"),Color("00000000"),Color("00000066")]))
	moulding(r,15.,9.)
	for i in 4:
		var side=Vector2(i%2,int(i/2.))
		var at=r.position+Vector2(8,8)+side*(r.size-Vector2(52,52))
		h.brush.draw_texture_rect_region(stock.frets,Rect2(at,Vector2(36,36)),Rect2(side*256.,Vector2(256,256)))

# A page to read. Always lies inside a stone shell.
func sheet(r,glow=.05):
	for i in 4:_flat(Rect2(r.position+Vector2(0,1.5+i*.8),r.size).grow(3.-i*.7),5.,Color(.0,.0,.0,.13))
	fill(_rim(r,4.),"parchment",PAPER,PAPER_LO,glow)
	# Handled edges are darker. Four thin fades, never a hard brown line.
	var e=22.
	var brown=Color("6b441f5e")
	var none=Color("6b441f00")
	var a=r.position
	var b=r.end
	for q in [[a,Vector2(b.x,a.y),Vector2(b.x-e,a.y+e),a+Vector2(e,e)],[Vector2(b.x,a.y),b,b-Vector2(e,e),Vector2(b.x-e,a.y+e)],
			[b,Vector2(a.x,b.y),Vector2(a.x+e,b.y-e),b-Vector2(e,e)],[Vector2(a.x,b.y),a,a+Vector2(e,e),Vector2(a.x+e,b.y-e)]]:
		h.brush.draw_polygon(PackedVector2Array(q),PackedColorArray([brown,brown,none,none]))
	outline(_rim(r,4.),Color("4a2f16b0"),1.1)

func fold(x,y,length0):
	# A rule on parchment, in ink instead of gold.
	rule(x,y,length0,Color("7a5630c8"))

func well(r):
	_flat(r,4.,Color("0a1216b8"))
	outline(_rim(r.grow(-.5),3.6),Color("05090bc0"),1.1)
	h.brush.draw_line(Vector2(r.position.x+5,r.end.y+.4),Vector2(r.end.x-5,r.end.y+.4),Color("7f949533"),1.,true)

# Letters cut into the material. Only the visible run is measured.
func carve(f,t,x,y,sz,c,align=0,limit=-1,shadow=Color("060a0cc0")):
	t=str(t)
	var fit=sz
	while limit>0 and h.width(f,t,fit)>limit and fit>11:fit-=1
	var p=Vector2(x-h.width(f,t,fit)*align*.5,y).round()
	h.brush.draw_string(f,p+Vector2(0,1.3),t,HORIZONTAL_ALIGNMENT_LEFT,-1,fit,Color(shadow,shadow.a*c.a))
	h.label(f,t,x,y,sz,c,align,limit)

func heading(overline,x,y):
	carve(carved,overline,x,y+6,16,GOLD,1,181)
	for side in [-1,1]:
		var inner=Vector2(x+side*104.,y)
		var outer=inner+Vector2(side*87.,0)
		h.brush.draw_polyline_colors(PackedVector2Array([inner,outer]),PackedColorArray([Color(GOLD,.05),Color(GOLD,.9)]),1.3,true)
		diamond(outer,1.05,LIGHT)

func keycap(center,caption,w=27.,lit=.0,ink=LIGHT):
	var box=Rect2((center-Vector2(w*.5,12.)).round(),Vector2(w,24))
	_flat(Rect2(box.position+Vector2(0,1.6),box.size),4.,Color("05080ad8"))
	bevel(box,4.,Color("55686b").lerp(Color("8b7a4e"),lit),Color("26343a").lerp(Color("4b3f28"),lit))
	_flat(Rect2(box.position+Vector2(2,1.5),box.size-Vector2(4,5)),3.,Color("1a262bd8"))
	h.label(h.strong,caption,center.x,center.y+4,15,ink,1,w-5.)

# The left column of the guide. Real keys sit on small ivory caps and
# names of things are plain words, so one can tell them apart at a glance.
const KEYS=["Drag","Shift","Right-click","Space","Backspace","Delete","WASD","Q E","Z, X or C","Ctrl","Alt","?","Y","B","O","T","U","H","J","P","G","K"]
static func is_key(word):
	return word in KEYS or " + " in word or word.is_valid_int() or (word.length()<4 and word.begins_with("F") and word.substr(1).is_valid_int())

func key_words(line,x,base,size0,room):
	var f=h.strong
	while h.width(f,line,size0)>room and size0>11:size0-=1
	var at=x
	var joint=h.width(f,"   /   ",size0)
	var words=line.split("   /   ")
	var any_key=false
	for word in words:
		var w=h.width(f,word,size0)
		if is_key(word):
			any_key=true
			var box=Rect2(at-6.,base-15.,w+12.,20.)
			_flat(Rect2(box.position+Vector2(0,1.6),box.size),4.,Color("4a2f1699"))
			bevel(box,4.,Color("fff6da"),Color("dfc995"))
			outline(_rim(box.grow(-.4),3.7),Color("7a5630b0"),1.)
		at+=w+joint
	h.label(f,line,x,base,size0,INKED if any_key else Color("7a3b16"),0,room)

func press_depth(id,hot):
	if hot and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):pressed_at[id]=clock
	if !pressed_at.has(id):return .0
	var t=1.-smoothstep(.0,.13,clock-pressed_at[id])
	if t<=.0:pressed_at.erase(id)
	return t

func plate(r,lit=.0,primary=false,enabled=true,down=.0):
	if !enabled:
		# Empty stone: flat, no edge light. It reads as not there yet.
		_flat(r,5.,Color("131c20c8"))
		outline(_rim(r.grow(-.6),4.4),Color("3b4a4e"),1.)
		return
	var body=r
	body.position.y+=1.6*down
	var under=Rect2(r.position+Vector2(0,3.2),r.size)
	_flat(under.grow(1.),6.,Color("00000055"))
	_flat(under,5.,Color("4a2c10") if primary else Color("0a1013"))
	if primary:
		var up=.10*lit-.16*down
		fill(_rim(body,5.),"gold",Color(1.20+up,1.24+up,1.36+up),Color(.86+up,.79+up,.66+up),.03)
		stroke(body.grow(-.8),4.4,Color("fff3c4"),Color("8a5a20"))
		outline(_rim(body.grow(.4),5.2),Color("2a1808"),1.2)
	else:
		var high=SLATE_HI.lerp(Color("5d7374"),lit*.8).darkened(.22*down)
		var low=SLATE.lerp(Color("36494d"),lit*.8).darkened(.22*down)
		fill(_rim(body,5.),"slate",high,low,.02)
		stroke(body.grow(-.7),4.4,Color("91a5a4").lerp(LIGHT,lit),Color("33444a").lerp(Color("b98440"),lit))
		outline(_rim(body.grow(.5),5.2),Color("080d10"),1.2)

func button(id,r,caption,primary=false,symbol=""):
	var hot=hot_at(id,r)
	var lit=light(id,hot)
	h.buttons.append([id,r])
	var down=press_depth(id,hot)
	plate(r,lit,primary,true,down)
	var at=r.get_center()+Vector2(0,1.6*down)
	var tone=Color("2d1c0d") if primary else TEXT.lerp(LIGHT,lit)
	var size0=20 if primary else 18
	var room=r.size.x-(30 if primary else 19)
	if symbol!="":
		var span=h.width(carved,caption,size0)
		if span+43.<r.size.x:
			insignia(symbol,at-Vector2(span*.5+6.,.0),GOLD.lerp(LIGHT,lit))
			at.x+=15
			room-=26.
	carve(carved,caption,at.x,at.y+6,size0,tone,1,room,Color("ffe9ae90") if primary else Color("060a0cc0"))

# The page you are on is cloth, sewn into the frame. The others are stone.
func tab(id,r,caption,active):
	var hot=hot_at(id,r)
	var lit=light(id,hot)
	h.buttons.append([id,r])
	if active:cloth(r,lit)
	else:plate(r,lit,false,true,press_depth(id,hot))
	var size0=16 if r.size.x<100. else 18
	carve(h.strong if r.size.x<100. else carved,caption,r.get_center().x,r.get_center().y+6,size0,LIGHT if active else TEXT.lerp(LIGHT,lit),1,r.size.x-(8. if r.size.x<100. else 12.))

func cloth(r,lit=.0,hem=3.6):
	_flat(Rect2(r.position+Vector2(0,2),r.size),4.,Color("00000066"))
	fill(_rim(r,4.),"cloth",PLUM_HI.lightened(.07*lit),PLUM_LO.lightened(.07*lit),.05)
	outline(_rim(r.grow(.3),4.2),Color("170a12"),1.2)
	if hem<0.:
		# A narrow ribbon is sewn down at both ends, clear of its text.
		var y0=r.position.y+6.
		while y0<r.end.y-7.:
			for x0 in [r.position.x+4.,r.end.x-4.]:h.brush.draw_line(Vector2(x0,y0),Vector2(x0,minf(y0+5.,r.end.y-5.)),STITCH,1.35,true)
			y0+=8.
		stroke(r.grow(-.6),3.6,Color(STITCH,.34),Color(STITCH,.16))
		return
	# Running stitch along the hem.
	var x=r.position.x+7.
	while x<r.end.x-9.:
		for y in [r.position.y+hem,r.end.y-hem]:h.brush.draw_line(Vector2(x,y),Vector2(minf(x+5.,r.end.x-6.),y),STITCH,1.35,true)
		x+=9.

func row(r,lit,selected=false):
	if selected:
		cloth(r,lit,-1.)
		return
	if lit<=.0:return
	fill(_rim(r,4.),"slate",Color(SLATE_HI.lightened(.06),lit*.85),Color(SLATE,lit*.85),.02)
	stroke(r.grow(-.6),3.6,Color(LIGHT,.5*lit),Color(GOLD,.35*lit))

func toggle(id,r,caption,lit):
	var on=caption=="On"
	var target=1. if on else .0
	if !switches.has(id):switches[id]=Vector3(target,target,clock)
	var s=switches[id]
	var amount=lerpf(s.x,s.y,smoothstep(.0,.13,clock-s.z))
	if target!=s.y:switches[id]=Vector3(amount,target,clock)
	var c=r.get_center()
	var track=Rect2(c.x+3,c.y-9,44,18)
	_flat(track.grow(1.2),7.,Color("06090b"))
	bevel(track,6.,Color("131c20").lerp(Color("0f5d50"),amount),Color("2a383d").lerp(Color("2b9680"),amount))
	bead(c+Vector2(13+24*amount,0.),7.6,amount,lit)
	h.label(h.strong,caption,c.x-28,c.y+6,18,TEXT.lerp(LIGHT,lit) if on else FAINT.darkened(.12),1,55)

# A turned gold bead: slider knobs and switches. Dull when off.
func bead(p,k,amount,lit):
	h.brush.draw_circle(p+Vector2(0,1.6),k+.6,Color("000000a0"),true,-1.,true)
	h.brush.draw_circle(p,k+.7,Color("201206"),true,-1.,true)
	h.brush.draw_circle(p,k,Color("7d8a88").lerp(Color("b97b2c"),amount),true,-1.,true)
	h.brush.draw_circle(p-Vector2(.5,.9),k*.80,Color("a9b3ad").lerp(Color("e4b557"),amount).lightened(.12*lit),true,-1.,true)
	h.brush.draw_circle(p-Vector2(1.6,2.3),k*.36,Color("d4dad3").lerp(Color("fff0c0"),amount),true,-1.,true)

func slider(slot,factor,lit):
	_flat(slot.grow(2.),5.,Color("06090b"))
	bevel(slot,4.,Color("131c20"),Color("2a383d"))
	var done=slot
	done.size.x=maxf(6.,slot.size.x*factor)
	if factor>.0:
		bevel(done,3.,Color("3fb79d"),Color("17685a"))
		h.brush.draw_line(done.position+Vector2(3,1.6),Vector2(done.end.x-3,done.position.y+1.6),Color("a9f0dc90"),1.1,true)
	bead(Vector2(slot.position.x+slot.size.x*factor,slot.get_center().y),9.2+lit*.8,1.,lit)

func choice(id,r,featured=false,compact=false):
	var hot=hot_at(id,r)
	var lit=light(id,hot)
	h.buttons.append([id,r])
	var at=r.get_center()
	shade(r,8.,13.,.95)
	fill(_rim(r.grow(-2.),7.),"slate",SLATE_HI.lerp(Color("567075"),lit),SLATE_LO.lerp(Color("2f454c"),lit),.05)
	moulding(r,8.,5.4 if featured else 4.,Color.WHITE.lerp(Color(1.22,1.2,1.12),lit) if featured else Color(.74,.76,.80).lerp(Color(1.1,1.08,1.),lit))
	var o=Vector2(r.position.x+43,at.y)
	var radius=22. if compact else 27.5
	h.brush.draw_circle(o+Vector2(0,1.5),radius+2.,Color("00000070"),true,-1.,true)
	h.brush.draw_circle(o,radius+1.2,Color("8d6a35").lerp(LIGHT,lit*.6),true,-1.,true)
	h.brush.draw_circle(o,radius-.6,Color("0c1418"),true,-1.,true)
	h.brush.draw_arc(o,radius-1.6,PI*1.05,PI*1.95,24,Color("000000a0"),2.4,true)
	if lit>.0:
		var t=(lit-.42)/.58
		rule(lerpf(r.position.x+70.,r.end.x-70.,t),r.position.y+2.6,150.,Color("fff6da",sin(t*PI)*.9))
	return lit
