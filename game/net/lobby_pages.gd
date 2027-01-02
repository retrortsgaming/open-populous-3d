extends RefCounted

# The pages before a match: name and code, and loading. The room between them is
# lobby_room.gd. One table of measures for each page. All text sits on the grid of the menu kit.
const W=preload("res://net/wire.gd")
const CELL=Vector2(50,58)
const ROW=78.
const BIN=Color("5f6f72")
var l                      # lobby.gd
var name_box=Rect2()
var name_size=22
var cells=[]

func _init(lobby):l=lobby

# --- Parts ------------------------------------------------------------------

func act_button(id,r,caption,primary=false,enabled=true,symbol=""):
	if enabled:
		l.kit.button(id,r,caption,primary,symbol)
		return
	l.kit.plate(r,.0,primary,false)
	l.label(l.kit.carved,caption,r.get_center().x,r.get_center().y+6,20 if primary else 18,Color("8f9c9b"),1,r.size.x-24)

# At most two lines, broken between words.
func lines(text:String,f,x,y,sz,c,room:float,align=0,step=24.):
	var row=""
	var rows=[]
	for word in text.split(" "):
		if row!="" and rows.size()<1 and l.width(f,row+" "+word,sz)>room:
			rows.append(row)
			row=word
		else:row+=(" " if row!="" else "")+word
	rows.append(row)
	for i in rows.size():l.label(f,rows[i],x,y+i*step,sz,c,align,room)
	return rows.size()

# The sign of a tribe. Its shape says the same as its colour. An empty place is
# a hollow grey ring.
func badge(r:int,c:Vector2,k:float,full=true):
	if !full:
		for i in 12:l.draw_arc(c,k-1.,TAU*i/12.,TAU*(i+.58)/12.,5,BIN,2.2,true)
		return
	l.draw_circle(c+Vector2(0,1.6),k+1.6,Color("00000080"),true,-1.,true)
	l.draw_circle(c,k+1.2,l.PAINT[r].lightened(.42),true,-1.,true)
	l.draw_circle(c,k-.6,l.PAINT[r].darkened(.38),true,-1.,true)
	var ink=Color("fff6df")
	var u=k/22.
	match r:
		0:
			for j in 3:
				var wave=PackedVector2Array()
				for n in 13:wave.append(c+Vector2((n-6)*1.9,-6.+j*6.+sin(n*PI/3.)*2.1)*u)
				l.draw_polyline(wave,ink,2.3*u,true)
		1:
			l.draw_colored_polygon(PackedVector2Array([c+Vector2(1,-13)*u,c+Vector2(8,-2)*u,c+Vector2(8,5)*u,c+Vector2(4,11)*u,c+Vector2(-4,11)*u,c+Vector2(-8,5)*u,c+Vector2(-7,-2)*u,c+Vector2(-3,1)*u]),ink)
			l.draw_colored_polygon(PackedVector2Array([c+Vector2(0,1)*u,c+Vector2(4,6)*u,c+Vector2(0,11)*u,c+Vector2(-4,6)*u]),l.PAINT[r].darkened(.38))
		2:
			# A frond: one stem and three pairs of leaves.
			l.draw_line(c+Vector2(0,13)*u,c+Vector2(0,-12)*u,ink,2.2*u,true)
			for n in 3:
				for side in [-1,1]:
					var root=c+Vector2(0,8-n*6.5)*u
					var tip=root+Vector2(side*(10.-n*1.8),-6.5)*u
					var out=(tip-root).orthogonal().normalized()*2.5*u
					l.draw_colored_polygon(PackedVector2Array([root,(root+tip)*.5+out,tip,(root+tip)*.5-out]),ink)
		3:
			l.draw_circle(c,5.4*u,ink,true,-1.,true)
			for n in 8:l.draw_line(c+Vector2.from_angle(n*PI*.25)*8.*u,c+Vector2.from_angle(n*PI*.25)*12.5*u,ink,2.4*u,true)

func tick(c:Vector2,tone:Color):
	l.draw_polyline(PackedVector2Array([c+Vector2(-6,0),c+Vector2(-2,5),c+Vector2(7,-6)]),tone,2.6,true)

func tint(r:int)->Color:return l.PAINT[r].lightened(.38)

# --- Text fields ------------------------------------------------------------

func letter_at(field:String,p:Vector2)->int:
	if field=="code":
		for i in cells.size():
			if p.x<cells[i].get_center().x:return i
		return cells.size()
	var line=l.person
	for i in line.text.length():
		if p.x<name_box.position.x+14+(l.width(l.strong,line.text.left(i),name_size)+l.width(l.strong,line.text.left(i+1),name_size))*.5:return i
	return line.text.length()

func frame_of(r:Rect2,active:bool,hot:float):
	l.kit.well(r)
	l.kit.stroke(r.grow(-.6),3.6,Color("a7ffeb") if active else Color("6d7f80").lerp(l.kit.LIGHT,hot),Color("6fc7b6") if active else Color("4a5a5d").lerp(l.kit.GOLD,hot))

func caret(x,top,bottom):
	if l.g.settings.calm or l.line_of(l.typing).caret_shown():l.draw_line(Vector2(x,top),Vector2(x,bottom),Color("fff6da"),2.,true)

func name_row(r:Rect2):
	var line=l.person
	var active=l.typing=="name"
	var hot=l.kit.light("name",!active and l.kit.hot_at("name",r))
	l.buttons.append(["name",r])
	l.kit.row(r,hot)
	var y=r.get_center().y
	l.kit.carve(l.kit.carved,"Your name",r.position.x+16,y+7,20,l.PALE)
	name_box=Rect2(r.position.x+160,r.position.y+8,r.size.x-256,r.size.y-16)
	frame_of(name_box,active,hot)
	var room=name_box.size.x-28
	name_size=22
	while l.width(l.strong,line.text,name_size)>room:name_size-=1
	var x=name_box.position.x+14
	if active:
		if line.from()!=line.to():
			var a=x+l.width(l.strong,line.text.left(line.from()),name_size)
			l.rect(a,name_box.position.y+7,x+l.width(l.strong,line.text.left(line.to()),name_size)-a,name_box.size.y-14,Color("2f7f8ccc"))
		caret(x+l.width(l.strong,line.text.left(line.caret),name_size),name_box.position.y+8,name_box.end.y-8)
	if line.text!="":l.label(l.strong,line.text,x,y+8,name_size,l.PALE,0,room+1)
	elif !active:l.label(l.font,"Type a name",x,y+7,18,l.QUIET)
	l.label(l.strong,"Editing" if active else "Edit",r.end.x-48,y+6,17,l.JADE if active else l.kit.GOLD.lerp(l.kit.LIGHT,hot),1,80)

func code_row(r:Rect2):
	var line=l.room_code
	var active=l.typing=="code"
	var hot=l.kit.light("code",!active and l.kit.hot_at("code",r))
	l.buttons.append(["code",r])
	var x=r.get_center().x-(CELL.x*6+8*4+26)*.5
	cells=[]
	for i in 6:
		cells.append(Rect2(Vector2(x,r.position.y+(r.size.y-CELL.y)*.5),CELL))
		x+=CELL.x+(26 if i==2 else 8)
	for i in 6:
		var c=cells[i]
		frame_of(c,active,hot)
		if active and i>=line.from() and i<line.to():l.rect(c.position.x+4,c.position.y+4,c.size.x-8,c.size.y-8,Color("2f7f8ccc"))
		if i<line.text.length():l.label(l.kit.carved,line.text[i],c.get_center().x,c.get_center().y+12,34,l.PALE,1)
	l.rect(cells[2].end.x+7,cells[2].get_center().y-1,12,2,l.BRASS)
	if active and line.from()==line.to():
		var c=cells[mini(line.caret,5)]
		caret(c.get_center().x if line.caret>=line.text.length() and line.caret<6 else (c.end.x-4 if line.caret==6 else c.position.x+4),c.position.y+9,c.end.y-9)

# --- Name and code ----------------------------------------------------------

func home(mid:Vector2):
	var menu=l.kit
	menu.begin("together/home")
	menu.dim()
	var box=Rect2(mid.x-450,mid.y-340,900,680)
	menu.shell(box)
	var x=box.position.x+50
	var w=box.size.x-100
	var top=box.position.y
	menu.carve(l.face,"Multiplayer & Skirmish",mid.x,top+76,46,l.PALE,1)
	l.label(l.font,"Play with friends, or alone against computers",mid.x,top+108,18,menu.FAINT,1,w)
	name_row(Rect2(x,top+132,w,64))
	var fault=l.person.note if l.person.note!="" else l.name_fault()
	if fault!="":l.label(l.font,fault,x+160,top+218,17,l.HONEY,0,w-160)
	else:l.label(l.font,"The others see this name. Write your own if you like." if l.given!="" and l.person.text==l.given else "The others see this name. It is kept for next time.",x+160,top+218,17,menu.FAINT,0,w-160)
	menu.rule(mid.x,top+242,w,Color(l.BRASS,.95))
	if l.busy():
		opening(mid.x,top+330,w)
	else:
		var go=l.main_action()
		var left=Rect2(x,top+262,310,292)
		var right=Rect2(x+330,top+262,w-330,292)
		menu.well(left)
		menu.well(right)
		menu.carve(menu.carved,"Join a friend",right.get_center().x,right.position.y+34,22,l.PALE,1)
		code_row(Rect2(right.position.x+14,right.position.y+48,right.size.x-28,78))
		var says=l.room_code.note
		l.label(l.font,says if says!="" else "Type or paste the code. The room opens by itself.",right.get_center().x,right.position.y+150,17,l.HONEY if says!="" else menu.FAINT,1,right.size.x-24)
		act_button("paste",Rect2(right.position.x+18,right.end.y-66,160,48),"Paste code")
		act_button("join",Rect2(right.position.x+190,right.end.y-66,right.size.x-208,48),"Join room",go=="join")
		menu.carve(menu.carved,"Be the host",left.get_center().x,left.position.y+34,22,l.PALE,1)
		lines("You choose the map and get a code to send to your friends.",l.font,left.get_center().x,left.position.y+66,18,menu.TEXT,left.size.x-40,1,24.)
		act_button("host",Rect2(left.position.x+18,left.position.y+120,left.size.x-36,48),"Host a room",go=="host")
		menu.rule(left.get_center().x,left.position.y+184,left.size.x-60,Color(l.BRASS,.7))
		l.label(l.font,"No friends needed, only computers.",left.get_center().x,left.position.y+210,17,menu.FAINT,1,left.size.x-30)
		act_button("skirmish",Rect2(left.position.x+18,left.end.y-66,left.size.x-36,48),"Play Skirmish")
	if l.said()!="":lines(l.said(),l.strong,mid.x,top+578,18,l.HONEY,w,1,22.)
	act_button("back",Rect2(mid.x-110,box.end.y-76,220,48),"Back")

func opening(x,y,w):
	var text="Opening the map" if l.solo else "Opening the room" if l.link.hosting else "Looking for room %s"%spaced(l.room_code.text)
	l.kit.carve(l.kit.carved,text,x,y,26,l.PALE,1,w)
	dots(Vector2(x,y+34))
	if !l.link.hosting and l.online=="":l.label(l.font,"Both PCs must be on the same local network.",x,y+76,18,l.kit.FAINT,1,w)
	act_button("cancel",Rect2(x-110,y+104,220,48),"Cancel")

func dots(c:Vector2):
	var t=Time.get_ticks_msec()*.0035
	for i in 3:l.pip(c+Vector2((i-1)*24,0),1.5,Color(l.HONEY,.9 if l.g.settings.calm else .3+.65*maxf(.0,sin(t-i*.9))))

static func spaced(code:String)->String:return code if code.length()<4 else code.left(3)+" "+code.substr(3)

# --- Map pictures -----------------------------------------------------------

# The small picture that comes with a map, held or it turns white. The room page
# draws the map itself (map_sheet.gd) and shows this one only until that is done.
var art={}
func stored(id:String):
	if !art.has(id):art[id]=l.atlas.picture(id) if l.atlas and id!="" else null
	return art[id]

# --- Loading ----------------------------------------------------------------

func loading(mid:Vector2):
	var menu=l.kit
	menu.begin("together/loading")
	if !l.g.booting:menu.dim()
	var box=Rect2(mid.x-330,mid.y-220,660,440)
	var t=l.setup
	if l.staying or l.quitting or t.is_empty():
		box=Rect2(mid.x-250,mid.y-80,500,160)
		menu.shell(box)
		menu.carve(menu.carved,"Leaving the match" if !l.staying else "Back to the room",mid.x,mid.y-4,24,l.PALE,1,440)
		dots(mid+Vector2(0,34))
		return
	menu.shell(box)
	var top=box.position.y
	menu.carve(l.face,"Loading the match",mid.x,top+60,34,l.PALE,1,560)
	var m=l.map_of(str(t.map))
	l.label(l.font,str(m.get("name","")),mid.x,top+88,18,menu.FAINT,1,560)
	var late=l.link.waiting_for().split(", ",false) if l.link else PackedStringArray()
	var slow=[]
	var cut:bool=l.link!=null and l.link.lost
	var y=top+106
	for r in 4:
		if t.seats[r]<0 and !t.bots[r]:continue
		var mine:bool=r==t.row
		var there=!l.g.booting if mine else !t.names[r] in late
		var word="Ready" if there else "Loading"
		if t.bots[r]:word="Ready"
		elif l.table().has("gone") and l.table().gone[r]:word="Left. The computer plays."
		elif cut and !mine:word="" # nothing is known about the others now
		elif !mine:
			if l.table().has("away") and l.table().away[r]:word="Line lost"
			if !there:slow.append(t.names[r])
		l.room.badge(r,Vector2(box.position.x+66,y+25),17.,"computer" if t.bots[r] else "person",.0)
		l.label(menu.carved,l.who(r)+("  (you)" if mine else ""),box.position.x+100,y+32,20,l.PALE,0,300)
		if word=="Ready":tick(Vector2(box.end.x-222,y+25),l.JADE)
		l.label(l.strong,word,box.end.x-200,y+31,18,l.JADE if word=="Ready" else l.HONEY,0,160)
		y+=48
	var says="Your connection is lost. Trying to return." if cut else "Building your world" if l.g.booting else ("Waiting for "+l.with_tribe(", ".join(slow)) if !slow.is_empty() else "Starting")
	l.label(l.font,says,mid.x,box.end.y-98,18,menu.TEXT,1,560)
	act_button("quit",Rect2(mid.x-120,box.end.y-80,240,48),"Leave match")
