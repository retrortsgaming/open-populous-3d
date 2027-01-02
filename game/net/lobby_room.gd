extends RefCounted

# The room before a match. The map is the hero on the left, with its start places
# in the colours of the tribes; the players are on the right, and under them is
# the one place that says what happens next: Start, or why not yet.
# A place is told by its shape and its word, never by colour alone:
#   YOU and FRIEND  a round badge, a name, Ready or Not ready
#   COMPUTER        a square badge with a face, how strong it plays, Remove
#   EMPTY           a dashed frame, a hollow ring, Add computer
# Whoever chooses a map chooses how many play: every map has a fixed number of
# places, so there is no second setting for it.
const Words=preload("res://net/map_words.gd")
const Landmarks=preload("res://net/landmarks.gd")
const Edge=preload("res://net/gate_edge.gd")
const TALL=832.
const POP=520             # ms a place takes to show that it changed
const GRACE=1200          # ms in which the game of a friend answers a change by itself
const LINES={2:208.,3:136.,4:100.}   # how tall a player is, so that the list is always full
const AMBER=Color("e2a848")
var l
var pages
var sheet                 # net/map_sheet.gd, the live pictures of the maps
var hero=Rect2()
var rows=[Rect2(),Rect2(),Rect2(),Rect2()]
var spots=[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
var kinds=[]              # what every place was when it was last looked at
var turned=[-9999,-9999,-9999,-9999]
var seen=-1               # the table that was last looked at
var open_since=0          # when Start became possible
var turned_page=0         # when the table changed last
var was=[false,false,false,false]   # who was ready before that

func _init(lobby,parts):
	l=lobby
	pages=parts
	sheet=preload("res://net/map_sheet.gd").new()
	l.add_child(sheet)

# --- What changed -----------------------------------------------------------

static func kind(t:Dictionary,r:int)->String:
	if r>=t.size:return ""
	return "computer" if t.bots[r] else "person" if t.seats[r]>=0 else "empty"

func forget():
	kinds=[]
	seen=-1
	open_since=0
	was=[false,false,false,false]

# After every word from the link: a place that got or lost somebody shows and
# sounds it once, however many changed at the same time.
func news():
	var t=l.table()
	if l.view!="room" or t.is_empty():return
	var now=Time.get_ticks_msec()
	var next=range(4).map(func(r):return kind(t,r))
	var cue=""
	# A refusal belongs to the table it was said about.
	if l.note_rev>=0 and t.rev!=l.note_rev:l.note_until=0
	if t.rev!=seen:turned_page=now
	seen=t.rev
	if !kinds.is_empty():
		for r in 4:
			if next[r]==kinds[r] or next[r]=="":continue
			turned[r]=now
			if next[r]=="person":cue="door_open"
			elif next[r]=="computer" and cue!="door_open":cue="flag_up"
			elif next[r]=="empty" and kinds[r]!="" and cue=="":cue="keep_close" if kinds[r]=="person" else "flag_down"
	for r in 4:
		if t.ready[r]:was[r]=true
		elif now-turned_page>=GRACE or kinds.is_empty() or next[r]!=kinds[r]:was[r]=false
	kinds=next
	var why=l.link.start_case()[0]
	if why=="" and open_since==0:
		open_since=now
		if cue=="":cue="step_done"
	elif why!="" and !passing(why):open_since=0
	if cue!="":l.g.mixbus.fx(cue,.5)

# After every change the game of a friend says Ready again by itself. Start does
# not fall shut for that blink of an eye, it only waits.
func passing(why:String)->bool:
	return why=="ready" and open_since>0 and Time.get_ticks_msec()-turned_page<GRACE

# Was ready, and the word for the new table is still on its way.
func again(t:Dictionary,r:int)->bool:
	return !t.ready[r] and was[r] and !t.away[r] and Time.get_ticks_msec()-turned_page<GRACE

# The first friend the match waits for, -1 for none.
func slow(t:Dictionary)->int:
	for r in range(1,t.size):
		if t.seats[r]>=0 and t.away[r]:return r
	for r in range(1,t.size):
		if t.seats[r]>=0 and !t.ready[r]:return r
	return -1

# 1 at the moment a place changed, then down to 0.
func fresh(r:int)->float:
	return 0. if l.g.settings.calm else 1.-clampf((Time.get_ticks_msec()-turned[r])/float(POP),0.,1.)

# --- Parts ------------------------------------------------------------------

func flow(text:String,f,x,y,sz,c,room:float,step:float,most=4)->float:
	var row=""
	for word in text.split(" "):
		if row!="" and l.width(f,row+" "+word,sz)>room and most>1:
			l.label(f,row,x,y,sz,c)
			y+=step
			most-=1
			row=word
		else:row+=(" " if row!="" else "")+word
	l.label(f,row,x,y,sz,c,0,room)
	return y

# As much of a name as fits, with dots for the rest.
func short(text:String,f,sz:int,room:float)->String:
	if l.width(f,text,sz)<=room:return text
	while text.length()>1 and l.width(f,text+"...",sz)>room:text=text.left(-1)
	return text.strip_edges()+"..."

func pill(text:String,x:float,y:float,fill:Color,ink:Color,hollow=false)->float:
	var w=l.width(l.strong,text,15)+20.
	var r=Rect2(x,y-13,w,24)
	if hollow:l.kit.stroke(r,5.,fill,fill)
	else:l.kit._flat(r,5.,fill)
	l.label(l.strong,text,x+10,y+5,15,ink)
	return x+w

func dashed(r:Rect2,c:Color):
	for side in [[r.position,Vector2(r.end.x,r.position.y)],[Vector2(r.end.x,r.position.y),r.end],[r.end,Vector2(r.position.x,r.end.y)],[Vector2(r.position.x,r.end.y),r.position]]:
		l.draw_dashed_line(side[0],side[1],c,1.8,9.,true,true)

func plus(c:Vector2,k:float,tone:Color):
	l.draw_line(c-Vector2(k,0),c+Vector2(k,0),tone,2.8,true)
	l.draw_line(c-Vector2(0,k),c+Vector2(0,k),tone,2.8,true)

# A computer is not a round tribe sign: a square with a face.
func machine(r:int,c:Vector2,k:float):
	var box=Rect2(c-Vector2(k,k*.86),Vector2(k*2.,k*1.86))
	l.draw_line(c-Vector2(0,k*.8),c-Vector2(0,k*1.22),l.PAINT[r].lightened(.42),2.4,true)
	l.draw_circle(c-Vector2(0,k*1.26),k*.14,Color("fff6df"),true,-1.,true)
	l.kit._flat(Rect2(box.position+Vector2(0,2),box.size).grow(1.6),k*.3,Color("00000080"))
	l.kit._flat(box.grow(1.2),k*.3,l.PAINT[r].lightened(.42))
	l.kit._flat(box.grow(-1.),k*.26,l.PAINT[r].darkened(.38))
	for side in [-1,1]:l.rect(c.x+side*k*.40-k*.15,c.y-k*.28,k*.30,k*.34,Color("fff6df"))
	l.rect(c.x-k*.42,c.y+k*.36,k*.84,k*.16,Color("fff6df"))

func badge(r:int,c:Vector2,k:float,what:String,pop:float):
	k*=1.+.34*sin(pop*PI)*pop
	if what=="computer":machine(r,c+Vector2(0,k*.12),k*.92)
	elif what=="person":pages.badge(r,c,k)
	else:pages.badge(r,c,k,false)

func arrow(c:Vector2,side:int,hot:bool):
	l.draw_circle(c,21.,Color("0b1418d8"),true,-1.,true)
	l.draw_arc(c,21.,.0,TAU,40,l.HONEY if hot else l.BRASS,2.,true)
	l.draw_polyline(PackedVector2Array([c+Vector2(-side*4.,-9.),c+Vector2(side*5.,0),c+Vector2(-side*4.,9.)]),l.HONEY if hot else l.PALE,3.,true)

# The tribe and its colour: the first is what the match says, the second what one sees.
func hue(r:int)->String:return l.TRIBES[r]+" "+l.HUES[r]

# --- Teams ------------------------------------------------------------------

# Everybody on the side of r, without r.
func friends(t:Dictionary,r:int)->Array:
	return range(t.size).filter(func(k):return k!=r and kind(t,k)!="empty" and t.alliances[k]==t.alliances[r])

# 0: alone. Otherwise the number of the team, counted from the top.
func team(t:Dictionary,r:int)->int:
	if friends(t,r).is_empty():return 0
	var seen=[]
	for k in t.size:
		if kind(t,k)!="empty" and !friends(t,k).is_empty() and t.alliances[k] not in seen:seen.append(t.alliances[k])
	return seen.find(t.alliances[r])+1

func partners(t:Dictionary,r:int)->String:
	var f=friends(t,r)
	if f.is_empty():return ""
	if f.size()>1:return "with %d others"%f.size()
	if f[0]==l.me():return "with you"
	return "with "+(t.names[f[0]] if t.seats[f[0]]>=0 else hue(f[0]))

# The sides a place can choose: alone, or with one of the others.
func sides(t:Dictionary,r:int)->Array:
	var out=[]
	for k in t.size:
		if k!=r and kind(t,k)!="empty" and t.alliances[k] not in out:out.append(t.alliances[k])
	for n in range(1,5):
		if n not in range(4).filter(func(k):return k!=r).map(func(k):return t.alliances[k]):return [n]+out
	return out

func next_side(t:Dictionary,r:int,way:int)->int:
	var list=sides(t,r)
	var at=list.find(t.alliances[r]) if !friends(t,r).is_empty() else 0
	return list[posmod(at+way,list.size())]

# --- The page ---------------------------------------------------------------

# behind: a question stands over it, which has an opening of its own.
func draw(mid:Vector2,behind=false):
	var menu=l.kit
	if !behind:menu.begin("together/room")
	menu.dim()
	var box=Rect2(mid.x-760,maxf(50.,roundf(mid.y-TALL*.5)),1520,TALL)
	menu.shell(box)
	var t=l.table()
	if t.is_empty() or l.me()<0:return
	var x=box.position.x+44
	var y=box.position.y+28
	head(Rect2(x,y,1432,86),t)
	map_side(Rect2(x,y+98,868,678),t)
	people(Rect2(x+888,y+98,544,530),t)
	start(Rect2(x+888,y+640,544,136),t)

func head(r:Rect2,t:Dictionary):
	var menu=l.kit
	var far:bool=l.link.by_internet()
	menu.well(r)
	var x=r.position.x+22
	var y=r.position.y
	if l.solo:
		menu.carve(l.face,"Skirmish",x,y+57,42,l.PALE)
		var gap=x+l.width(l.face,"Skirmish",42)+34.
		l.label(l.strong,"You against computers.",gap,r.get_center().y-7,18,menu.TEXT)
		l.label(l.font,"Choose how many play, the map, the teams and how strong the computers are.",gap,r.get_center().y+19,18,menu.FAINT,0,r.end.x-gap-210.)
		pages.act_button("leave_room",Rect2(r.end.x-186,y+17,166,52),"Back")
		return
	menu.carve(menu.carved,"Room code",x,y+25,17,menu.GOLD)
	# Only a build without the internet rooms has to say where its rooms are.
	if !far:pill("LOCAL NETWORK ROOM",x+100,y+19,Color("5d5330"),l.PALE)
	var glow=.0 if l.g.settings.calm else 1.-clampf((Time.get_ticks_msec()-l.fresh_code)/1400.,0.,1.)
	menu.carve(menu.carved,pages.spaced(l.link.code),x,y+75,50,l.PALE.lerp(Color("ffffff"),glow))
	if glow>.0:menu.rule(x+140,y+82,300,Color(l.HONEY,glow))
	var done=Time.get_ticks_msec()<l.copied_until
	var b=Rect2(x+318,y+17,184,52)
	pages.act_button("copy",b,"Copied" if done else "Copy code")
	if done:pages.tick(Vector2(b.position.x+32,b.get_center().y),l.JADE)
	var says="Send this code to a friend.\nThey choose Multiplayer & Skirmish, then type or paste it." if far else "Send this code to a friend on the same network.\nThey choose Multiplayer & Skirmish, then type or paste it."
	var tone=menu.TEXT
	var full=range(t.size).all(func(i):return kind(t,i)!="empty")
	if l.link.warning!="":
		says=l.link.warning
		tone=l.HONEY
	elif full:
		says="The room is full."
		if true in t.bots.slice(0,t.size):says+=" Remove a computer to make room for a friend." if l.link.hosting else " The host can remove a computer to make room."
	var room=r.end.x-b.end.x-232.
	var rows0=says.split("\n")
	if rows0.size()==1:pages.lines(says,l.font,b.end.x+24,r.get_center().y+(6 if l.width(l.font,says,18)<=room else -7),18,tone,room,0,26.)
	else:
		l.label(l.strong,rows0[0],b.end.x+24,r.get_center().y-7,18,tone,0,room)
		l.label(l.font,rows0[1],b.end.x+24,r.get_center().y+19,18,tone,0,room)
	pages.act_button("leave_room",Rect2(r.end.x-186,y+17,166,52),"Leave room")

# --- The map ----------------------------------------------------------------

func map_side(r:Rect2,t:Dictionary):
	var menu=l.kit
	var host0:bool=l.link.hosting
	menu.well(r)
	hero=Rect2(r.position+Vector2(14,14),Vector2(596,484))
	picture(t)
	about(Rect2(hero.end.x+22,hero.position.y,r.end.x-hero.end.x-38,hero.size.y),t)
	# Choosing: how many play, then which land.
	var y=hero.end.y+12
	var x=r.position.x+14
	var list=l.maps(t.size)
	if host0:
		for i in 3:
			var cell=Rect2(x+i*122,y,116,38)
			if l.maps(i+2).is_empty():pages.act_button("size_%d"%(i+2),cell,"%d players"%(i+2),false,false)
			else:menu.tab("size_%d"%(i+2),cell,"%d players"%(i+2),t.size==i+2)
	else:l.label(l.font,"%s chooses the map."%t.names[0],x+2,y+25,18,menu.FAINT,0,480)
	var at=0
	for i in list.size():
		if list[i].id==t.map:at=i+1
	if at>0:l.label(l.font,"Map %d of %d"%[at,list.size()],r.end.x-62,y+25,17,menu.FAINT,1)
	if list.is_empty():return
	y+=48
	var gap=10.
	var many=maxi(4,list.size())
	var w=floorf((r.size.x-28.-gap*(many-1))/many)
	for i in list.size():thumb(Rect2(x+i*(w+gap),y,w,r.end.y-y-10.),list[i],list[i].id==t.map,host0)

func thumb(r:Rect2,m:Dictionary,on:bool,host0:bool):
	var menu=l.kit
	var id="pick_"+str(m.id)
	var hot:bool=host0 and menu.hot_at(id,r)
	var lit=menu.light(id,hot)
	if host0:l.buttons.append([id,r])
	var view=Rect2(r.position+Vector2(3,3),Vector2(r.size.x-6,r.size.y-30))
	menu._flat(r,5.,Color("3a2033") if on else Color("141f24").lerp(Color("2a3b40"),lit))
	menu.stroke(r.grow(-.6),4.4,l.HONEY if on else Color("5b6b6c").lerp(menu.LIGHT,lit),l.BRASS if on else Color("33444a").lerp(menu.GOLD,lit))
	if on:menu.stroke(r.grow(-1.8),4.,l.HONEY,l.BRASS)
	var k=dots()
	var art=sheet.small(m.id,Vector2i((view.size*k).round()))
	var shade=Color.WHITE if on or hot else Color(.80,.82,.84) if host0 else Color(.55,.58,.60)
	if art:l.draw_texture_rect(art,view,false,shade)
	else:cover(view,m.id,shade)
	l.label(l.strong,str(m.name),r.get_center().x,r.end.y-9,16,l.PALE if on else menu.TEXT.lerp(menu.LIGHT,lit) if host0 else menu.FAINT,1,r.size.x-8)

# Pixels of the screen in one unit of the page.
func dots()->float:return maxf(1.,l.get_viewport().get_final_transform().get_scale().y)

# Until the land is made: the small picture that comes with the map.
func cover(r:Rect2,id:String,shade=Color.WHITE):
	l.kit._flat(r,1.,Color("0c2a38"))
	var art=pages.stored(id)
	if !art:
		l.kit.insignia("world",r.get_center(),l.kit.GOLD)
		return
	var full=Vector2(art.get_size())
	var k=minf(full.x/r.size.x,full.y/r.size.y)
	l.draw_texture_rect_region(art,r,Rect2((full-r.size*k)*.5,r.size*k),shade)

func picture(t:Dictionary):
	var menu=l.kit
	var host0:bool=l.link.hosting
	var id=str(t.map)
	var many:bool=l.maps(t.size).size()>1
	var hot:bool=host0 and many and menu.hot_at("map",hero)
	menu._flat(hero.grow(3.),4.,Color("2a1808"))
	menu._flat(hero.grow(2.),3.,Color("c79a52") if hot else Color("8d6a35"))
	var art=sheet.show(id,Vector2i((hero.size*dots()).round()))
	if art:
		var old=sheet.before()
		if old[0]:l.draw_texture_rect(old[0],hero,false)
		l.draw_texture_rect(art,hero,false,Color(1,1,1,old[1]))
	else:cover(hero,id)
	if host0 and many:l.buttons.append(["map",hero])
	if art or sheet.dark or sheet.baked:
		var m=l.facts(id)
		for p in m.get("gates",[]):
			var c=sheet.place(id,p,hero)
			l.draw_circle(c,11.,Color("0a1216c0"),true,-1.,true)
			l.draw_arc(c,11.,.0,TAU,28,Color(l.HONEY,.75),1.4,true)
			menu.diamond(c,2.,l.HONEY)
		for p in sheet.lands.get(id,{}).get("marks",[]):temple(sheet.place(id,p,hero))
		var homes=m.get("homes",[])
		for r in mini(t.size,homes.size()):mark(r,sheet.place(id,homes[r],hero),t)
	else:l.label(l.font,"Drawing the map",hero.get_center().x,hero.end.y-18,17,l.PALE,1)
	if host0 and many:
		for side in [-1,1]:
			var c=Vector2(hero.get_center().x+side*(hero.size.x*.5-32.),hero.end.y-34.)
			arrow(c,side,hot and l.marked=="" and signf(l.cursor.x-hero.get_center().x)==side)

# A landmark: the small stepped temple of the map in the match, a little larger.
func temple(c:Vector2):
	for grow in [2.2,.0]:
		for row in [[8.5,2.,8.5],[5.8,-3.,2.4],[3.,-8.,-2.6]]:
			l.draw_rect(Rect2(c.x-row[0]-grow,c.y+row[1]-grow,(row[0]+grow)*2.,row[2]-row[1]+grow*2.),Color("0a1216") if grow>.0 else Color("f3ead2"))

# A start place on the map: the same badge as in the list, and who starts there.
func mark(r:int,c:Vector2,t:Dictionary):
	var what=kind(t,r)
	var pop=fresh(r)
	spots[r]=c
	var here:bool=rows[r].has_point(l.cursor) or c.distance_to(l.cursor)<26.
	if what!="empty":
		for i in 4:l.draw_circle(c,34.-i*4.,Color(l.PAINT[r].lightened(.3),.10+.05*i),true,-1.,true)
	else:l.draw_circle(c,22.,Color("081014b0"),true,-1.,true)
	if pop>.0:l.draw_arc(c,22.+52.*(1.-pop),.0,TAU,48,Color(l.PAINT[r].lightened(.4),pop),4.,true)
	if here:l.draw_arc(c,30.,.0,TAU,48,l.HONEY,2.6,true)
	if what=="empty":
		for i in 12:l.draw_arc(c,18.,TAU*i/12.,TAU*(i+.60)/12.,6,l.PAINT[r].lightened(.25),3.,true)
	else:
		badge(r,c,18.,what,pop)
		if t.away[r]:l.draw_circle(c,20.5,Color("0a1216b0"),true,-1.,true)
	var text="Line lost" if t.away[r] else "Empty" if what=="empty" else "You" if r==l.me() else "Computer" if what=="computer" else short(t.names[r],l.strong,16,150.)
	var w=l.width(l.strong,text,16)+18.
	var plate=Rect2(clampf(c.x-w*.5,hero.position.x+4.,hero.end.x-w-4.),c.y+24.,w,24.)
	if plate.end.y>hero.end.y-4.:plate.position.y=c.y-50.
	l.kit._flat(plate,5.,Color("0a1216d0"))
	l.label(l.strong,text,plate.get_center().x,plate.position.y+18,16,Color("aeb9b7") if what=="empty" else pages.tint(r).lightened(.25),1)

func special(id:String,m:Dictionary)->String:
	if Words.SPECIAL.has(id):return Words.SPECIAL[id]
	return "Every tribe has an island of its own." if m.get("boats",false) else ""

func about(r:Rect2,t:Dictionary):
	var menu=l.kit
	var id=str(t.map)
	var m=l.map_of(id)
	var x=r.position.x
	if m.is_empty():
		flow("No maps found" if !l.atlas else "Choose a map",menu.carved,x,r.position.y+26,26,l.PALE,r.size.x,30.)
		return
	var more=l.facts(id)
	var y=flow(str(m.name),menu.carved,x,r.position.y+26,28,l.PALE,r.size.x,31.,2)
	menu.rule(x+r.size.x*.5,y+16,r.size.x,Color(l.BRASS,.9))
	y+=42
	var list=[["Players",str(m.size)]]
	var country=more.get("country",{}).get("word","")
	if country!="":list.append(["Climate",country])
	if m.has("hour"):list.append(["Time",str(m.get("start",m.hour))])
	list.append(["Size","Large" if m.get("large",false) else "Normal"])
	list.append(["Travel","By boat" if m.get("boats",false) else "On foot"])
	for row in list:
		l.label(l.font,row[0],x,y,17,menu.FAINT)
		l.label(l.strong,row[1],x+72,y,17,l.HONEY if row[1] in ["Large","By boat"] else menu.TEXT,0,r.size.x-72)
		y+=25
	var line=special(id,m)
	if line!="":y=flow(line,l.font,x,y+16,18,l.PALE,r.size.x,25.,5)
	# The one thing only this map has, and what it is good for.
	var prize=Landmarks.TABLE.get(id,{})
	if !prize.is_empty():
		y+=36
		temple(Vector2(x+11,y-6))
		l.label(l.strong,str(prize.title),x+30,y,17,l.HONEY,0,r.size.x-30)
		flow(Landmarks.prizes(prize),l.font,x,y+24,16,menu.FAINT,r.size.x,21.,2)
	# How a match is won, beside the marks it is won with.
	y=r.end.y-68-42
	menu.rule(x+r.size.x*.5,y-24,r.size.x,Color(l.BRASS,.6))
	l.draw_circle(Vector2(x+11,y-6),11.,Color("0a1216c0"),true,-1.,true)
	l.draw_arc(Vector2(x+11,y-6),11.,.0,TAU,28,Color(l.HONEY,.75),1.4,true)
	menu.diamond(Vector2(x+11,y-6),2.,l.HONEY)
	l.label(l.strong,"%d gates"%more.gates.size() if more.has("gates") else "Gates",x+30,y,17,l.HONEY)
	y=flow(Edge.each(),l.font,x,y+24,16,l.PALE,r.size.x,21.,2)
	flow("Hold all gates for %d seconds or break every enemy hearth to win."%roundi(l.g.GOAL),l.font,x,y+24,16,menu.FAINT,r.size.x,21.,3)

# --- The players ------------------------------------------------------------

func people(r:Rect2,t:Dictionary):
	var menu=l.kit
	var used=range(t.size).filter(func(i):return kind(t,i)!="empty").size()
	menu.carve(menu.carved,"Players",r.position.x+2,r.position.y+22,22,menu.GOLD)
	l.label(l.font,"%d of %d places filled"%[used,t.size],r.end.x-2-l.width(l.font,"%d of %d places filled"%[used,t.size],17),r.position.y+22,17,menu.FAINT)
	var y=r.position.y+36
	for i in 4:
		rows[i]=Rect2()
		if i>=t.size:continue
		rows[i]=Rect2(r.position.x,y,r.size.x,LINES[t.size])
		place(rows[i],i,t)
		y+=LINES[t.size]+8.
	strength(Rect2(r.position.x,y+4.,r.size.x,52),t)

func place(r:Rect2,i:int,t:Dictionary):
	var menu=l.kit
	var host0:bool=l.link.hosting
	var what=kind(t,i)
	var pop=fresh(i)
	var mine:bool=i==l.me()
	var top=r.position.y+(r.size.y-100.)*.5     # what stands in it is always 100 tall
	var big=26.+(r.size.y-100.)*.11
	var hub=Vector2(r.position.x+46+(big-26.)*.9,r.get_center().y)
	var x=hub.x+42+(big-26.)
	var hand=Rect2(r.end.x-190,top+9,178,46)     # the upper control on the right
	if what=="empty":
		menu._flat(r,5.,Color("080e1188"))
		dashed(r.grow(-1.5),Color("62737a"))
		badge(i,hub,big-1.,what,pop)
		l.label(menu.carved,"Empty",x,top+44,24,Color("b4bfbd"))
		l.label(l.font,("%s. Nobody plays here." if l.solo else "%s. Open for a friend.")%hue(i),x,top+72,17,Color("93a3a2"),0,250)
		if host0:
			var b=Rect2(r.end.x-190,r.get_center().y-29,178,58)
			pages.act_button("bot_%d"%i,b,"Add computer")
		if pop>.0:menu._flat(r,5.,Color(.9,.55,.3,.22*pop))
		return
	menu._flat(r,5.,Color("26404ad8") if mine else Color("1d2c33d8"))
	menu.stroke(r.grow(-.6),4.4,Color("c7d6d2") if mine else Color("7d9190"),Color("5d757a") if mine else Color("41535a"))
	l.rect(r.position.x+2,r.position.y+5,7,r.size.y-10,l.PAINT[i])
	badge(i,hub,big,what,pop)
	var name0="Computer, "+l.Bots.WORDS[l.strength()] if what=="computer" else short(t.names[i],menu.carved,24,hand.position.x-x-14)
	l.label(menu.carved,name0,x,top+42,24,menu.FAINT if t.away[i] else l.PALE)
	var word="COMPUTER" if what=="computer" else "YOU" if mine else "FRIEND"
	var end=pill(word,x,top+70,l.PAINT[i].darkened(.42) if what=="computer" else Color("e9dcb8") if mine else Color("2f7d6c"),Color("2a1b10") if mine else l.PALE)
	l.label(l.font,hue(i)+(", host" if i==0 else ""),end+12,top+75,17,pages.tint(i),0,hand.position.x-end-20)
	side(hand,i,t)
	# Below the team: is this one ready, or the way to take the computer out.
	var low=Rect2(hand.position.x,top+60,178,33)
	if what=="computer":
		if host0:pages.act_button("bot_%d"%i,low,"Remove")
		else:state(low,"Ready",true)
	elif t.away[i]:state(low,"Line lost",false,true)
	elif i==0 and !t.ready[0]:state(low,"Host",true)
	elif again(t,i) and !(mine and l.holding):state(low,"Ready",true,false,.45)
	else:state(low,"Ready" if t.ready[i] else "Not ready",t.ready[i])
	if pop>.0:menu._flat(r,5.,Color(l.PAINT[i].lightened(.5),.34*pop))

func state(r:Rect2,word:String,good:bool,cut=false,strong=1.):
	var tone=Color(l.JADE if good else Color("ff9a80") if cut else l.HONEY,strong)
	var w=l.width(l.strong,word,19)
	var c=r.get_center()
	if good:pages.tick(Vector2(c.x-w*.5-9,c.y),tone)
	elif cut:
		# A line with a gap and a stroke through it.
		var m=Vector2(c.x-w*.5-12,c.y)
		for way in [-1,1]:l.draw_line(m+Vector2(way*3.5,0),m+Vector2(way*10.,0),tone,2.6,true)
		l.draw_line(m+Vector2(-2.5,6.5),m+Vector2(2.5,-6.5),tone,2.2,true)
	else:
		l.draw_arc(Vector2(c.x-w*.5-11,c.y),7.5,.0,TAU,24,tone,2.2,true)
		l.draw_polyline(PackedVector2Array([Vector2(c.x-w*.5-11,c.y-4.5),Vector2(c.x-w*.5-11,c.y),Vector2(c.x-w*.5-7.5,c.y+2.)]),tone,2.,true)
	l.label(l.strong,word,c.x+9,c.y+7,19,tone,1)

# The team in words: Alone, or Team 1 and with whom.
func side(b:Rect2,i:int,t:Dictionary):
	var menu=l.kit
	var n=team(t,i)
	var word="Alone" if n==0 else "Team %d"%n
	var with=partners(t,i)
	var tone=menu.TEXT
	if l.link.hosting:
		var id="team_%d"%i
		var hot=menu.hot_at(id,b)
		var lit=menu.light(id,hot)
		l.buttons.append([id,b])
		menu.plate(b,lit,false,true,menu.press_depth(id,hot))
		tone=menu.TEXT.lerp(menu.LIGHT,lit)
		for way in [-1,1]:menu.pointer(Vector2(b.get_center().x+way*77,b.get_center().y),way,l.HONEY if hot else l.BRASS)
	if n==0:l.label(l.strong,word,b.get_center().x,b.get_center().y+6,18,tone,1)
	else:
		l.label(l.strong,word,b.get_center().x,b.position.y+20,18,l.JADE,1)
		l.label(l.font,short(with,l.font,15,136.),b.get_center().x,b.position.y+38,15,tone,1)

# How strong every computer plays: those in the list, and whoever takes over for
# a player who leaves.
func strength(r:Rect2,_t:Dictionary):
	var menu=l.kit
	var word=l.Bots.WORDS[l.strength()]
	menu.well(r)
	l.label(l.strong,"Computer level",r.position.x+20,r.get_center().y+6,18,menu.TEXT)
	l.label(l.font,"the same for all",r.position.x+156,r.get_center().y+6,17,menu.FAINT)
	var b=Rect2(r.end.x-190,r.position.y+5,178,r.size.y-10)
	if !l.link.hosting:
		l.label(l.strong,word,b.get_center().x,b.get_center().y+6,19,l.PALE,1)
		return
	var hot=menu.hot_at("computer",b)
	var lit=menu.light("computer",hot)
	l.buttons.append(["computer",b])
	menu.plate(b,lit,false,true,menu.press_depth("computer",hot))
	menu.carve(menu.carved,word,b.get_center().x,b.get_center().y+6,19,menu.TEXT.lerp(menu.LIGHT,lit),1,110)
	for way in [-1,1]:menu.pointer(Vector2(b.get_center().x+way*77,b.get_center().y),way,l.HONEY if hot else l.BRASS)

# --- What happens next ------------------------------------------------------

# For every reason: the second line for the host and for a guest, and the button
# that solves it.
const NEXT={
	"empty":["Send the code to a friend, or let computers play.","The host can fill it with a computer.","fill"],
	"team":["A match needs at least two sides.","The host has to change a team.","apart"],
	"away":["The place is kept for half a minute.","The place is kept for half a minute.","kick"],
	"ready":["You can start as soon as they are ready.","The host can start after that.","kick"],
	"map":["","The host has to choose another map.",""],
	"line":["Trying to get back. Your place is kept.","Trying to get back. Your place is kept.",""],
	"running":["","Wait here until the host opens the room again.",""],
	"closed":["","",""]}

func start(r:Rect2,t:Dictionary):
	var menu=l.kit
	var case=l.link.start_case()
	var host0:bool=l.link.hosting
	if case[0]=="" and host0:
		go(r,l.said() if l.said()!="" else "Ready when you are." if l.solo else "Everyone is ready.","Start match",l.said()=="")
		return
	if host0 and passing(case[0]):
		go(r,"One moment, %s gets the change."%short(t.names[maxi(0,slow(t))],l.strong,18,200.),"Start match",false,false)
		return
	if case[0]!="":open_since=0
	var mine:bool=!host0 and l.link.state=="lobby" and !l.link.lost
	var agreed:bool=mine and (t.ready[l.me()] or !l.holding and again(t,l.me()))
	if agreed and case[0]=="ready" and Time.get_ticks_msec()-turned_page<GRACE:case=["",""]
	if mine and !t.ready[l.me()] and l.holding:
		go(r,"Press this when map and teams suit you.","I am ready",false)
		return
	menu.well(r)
	menu.stroke(r.grow(-1.),4.,AMBER,AMBER.darkened(.35))
	menu.stroke(r.grow(-2.2),4.,AMBER.darkened(.1),AMBER.darkened(.45))
	var x=r.position.x+66
	var room=r.size.x-86
	var first=case[1]
	var second=NEXT[case[0]][0 if host0 else 1] if case[0]!="" else ""
	if l.solo and case[0]=="empty":second="Every place needs a computer."
	if mine:
		if !agreed:
			first="Telling the host that you are ready."
			second=""
		elif case[0]=="":
			first="You are ready."
			second="Waiting for %s to start the match."%t.names[0]
		elif case[0]=="empty" and "places" in case[1]:second="The host can fill them with computers."
	var tone=l.HONEY
	if l.said()!="":
		second=l.said()
		tone=Color("ff9a80")
	var solve=NEXT[case[0]][2] if case[0]!="" and host0 else ""
	var lift=0. if solve!="" or mine else 24.
	if !(mine and case[0]==""):
		l.label(l.strong,"THE MATCH CANNOT START YET",x,r.position.y+22+lift,15,AMBER)
		lift+=16.
	hourglass(Vector2(r.position.x+36,r.position.y+30+lift))
	l.label(menu.carved,first,x,r.position.y+31+lift,23,l.PALE,0,room)
	if second!="":pages.lines(second,l.font,x,r.position.y+54+lift,17,tone if l.said()!="" else menu.TEXT,room,0,22.)
	var b=Rect2(r.position.x+18,r.end.y-56,r.size.x-36,46)
	if solve=="fill":pages.act_button("fill",b,"Fill with computers" if "places" in case[1] else "Fill with a computer")
	elif solve=="apart":pages.act_button("apart",b,"Everyone alone")
	elif solve=="kick" and slow(t)>0 and (case[0]=="away" or Time.get_ticks_msec()-turned_page>GRACE):
		pages.act_button("kick",Rect2(b.end.x-330,b.position.y,330,b.size.y),"Remove %s"%short(t.names[slow(t)],l.kit.carved,18,170.))
	elif agreed:
		if case[0]!="":
			pages.tick(Vector2(b.position.x+16,b.get_center().y),l.JADE)
			l.label(l.strong,"You are ready",b.position.x+34,b.get_center().y+7,19,l.JADE)
		pages.act_button("go",Rect2(b.end.x-230,b.position.y,230,b.size.y),"I am not ready")

# Gold, large and lit: there is only one button like this on the page.
func go(r:Rect2,says:String,caption:String,good:bool,live=true):
	var menu=l.kit
	var t=Time.get_ticks_msec()*.001
	var beat=.0 if !live else .6 if l.g.settings.calm else .5+.5*sin(t*3.)
	var b=Rect2(r.position.x,r.position.y+34,r.size.x,r.size.y-36)
	var w=l.width(l.strong,says,18)
	if good:pages.tick(Vector2(r.get_center().x-w*.5-12,r.position.y+13),l.JADE)
	l.label(l.strong,says,r.get_center().x+(8 if good else 0),r.position.y+19,18,l.JADE if good else l.HONEY,1,r.size.x)
	for i in 4:menu._flat(b.grow(3.+i*3.5),9.+i*3.,Color(1.,.78,.36,(.05+.09*beat)*(1.-i*.2)))
	var hot:bool=live and menu.hot_at("go",b)
	var lit=menu.light("go",hot)
	if live:l.buttons.append(["go",b])
	var down=menu.press_depth("go",hot)
	menu.plate(b,maxf(lit,.35*beat),true,true,down)
	menu.carve(menu.carved,caption,b.get_center().x,b.get_center().y+12+1.6*down,36,Color("2d1c0d"),1,b.size.x-60,Color("ffe9ae90"))
	if open_since>0 and !l.g.settings.calm:
		# One bright pass over the gold when it becomes possible.
		var k=(Time.get_ticks_msec()-open_since)/700.
		if k<1.:menu.rule(lerpf(b.position.x+90,b.end.x-90,k),b.position.y+4,180.,Color("fffbe8",sin(k*PI)))

func hourglass(c:Vector2):
	var turn0=Transform2D(0. if l.g.settings.calm else sin(Time.get_ticks_msec()*.0016)*.12,c)
	for k in [-1,1]:
		l.draw_polyline(turn0*PackedVector2Array([Vector2(-12,k*17),Vector2(12,k*17)]),AMBER,3.4,true)
		l.draw_polyline(turn0*PackedVector2Array([Vector2(-9,k*15),Vector2(-8,k*8),Vector2(0,0),Vector2(8,k*8),Vector2(9,k*15)]),AMBER,2.2,true)
	l.draw_colored_polygon(turn0*PackedVector2Array([Vector2(-7,14),Vector2(0,5),Vector2(7,14)]),l.HONEY)
	l.draw_colored_polygon(turn0*PackedVector2Array([Vector2(-5,-8),Vector2(5,-8),Vector2(0,-1)]),l.HONEY)
