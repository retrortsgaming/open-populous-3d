extends RefCounted

# During and after a shared match: who we wait for, watching after a defeat,
# the question before leaving and the result of every tribe.
# Numbers the rules may give for each row, with the head of their column.
const NUMBERS=[["people","People"],["peak","Most"],["built","Built"],["lost","Lost"],["foes","Foes"],["gates","Gates"]]
var l
var bar=Rect2()            # what the banner covers, clicks there are ours

func _init(lobby):l=lobby

func me_out()->bool:
	return l.g.shared and l.report.is_empty() and l.me()>=0 and l.me()<4 and l.out[l.me()]>=0.

func wanted()->bool:
	return l.view=="" and l.g.shared and l.g.state in ["play","pause"] and (l.wait_text!="" or me_out())

# Small and out of the way: the match stays in view.
func banner():
	bar=Rect2()
	if !wanted() or l.g.state=="pause":return
	var menu=l.kit
	menu.begin("together/banner")
	var x=roundf(l.size.x*.5+105.)
	var title0="Waiting for "+l.with_tribe(l.wait_text)
	var small="The match goes on as soon as everyone is here."
	if l.wait_text=="the connection":
		title0="Your connection is lost"
		small="Trying to return. Your place is kept for half a minute."
	elif l.wait_text!="":
		for r in 4:
			if l.table().away[r] and l.table().names[r] in l.wait_text.split(", "):small="Their line is lost. The place is kept for half a minute."
	else:
		title0="Your tribe is beaten. You are watching."
		small=fate(l.story.back()) if !l.story.is_empty() else ""
		if l.link and l.link.hosting and !l.link.by_internet() and others():small="Stay to keep the match open for the others."
	bar=Rect2(x-330,76,660,86)
	if menu.stone:menu.shade(bar,8.,12.,.8)
	menu._flat(bar,7.,Color("121c21ee"))
	menu.stroke(bar.grow(-.6),6.4,Color("b9904f"),Color("6b4d26"))
	l.label(menu.carved,title0,bar.position.x+24,bar.position.y+36,20,l.PALE,0,420)
	l.label(l.font,small,bar.position.x+24,bar.position.y+63,16,menu.FAINT,0,420)
	l.pages.act_button("ask",Rect2(bar.end.x-184,bar.position.y+21,164,44),"Leave match")

# Is anybody else still here, or only the computer?
func others()->bool:return range(1,4).any(func(r):return l.setup.seats[r]>=0 and !l.gone[r])

func question(mid:Vector2):
	var menu=l.kit
	menu.begin("together/question")
	menu.dim()
	var box=Rect2(mid.x-300,mid.y-140,600,280)
	menu.shell(box)
	if l.asking=="room":
		menu.carve(l.face,"Leave this room?",mid.x,box.position.y+72,36,l.PALE,1,520)
		var t=l.table()
		var names=[] if t.is_empty() else range(1,4).filter(func(r):return t.seats[r]>=0).map(func(r):return t.names[r])
		l.label(l.font,"You are the host. The room closes for "+" and ".join(names)+".",mid.x,box.position.y+124,18,menu.TEXT,1,540)
		l.pages.act_button("stay",Rect2(box.position.x+40,box.end.y-88,250,52),"Stay",true)
		l.pages.act_button("leave",Rect2(box.end.x-290,box.end.y-88,250,52),"Leave room")
		return
	menu.carve(l.face,"Leave this match?",mid.x,box.position.y+72,36,l.PALE,1,520)
	var says="The computer takes over your tribe. The others play on."
	if l.link and l.link.hosting and !(l.link.by_internet() and others()):
		says="You are the host. The match ends for everyone." if others() else "The match ends."
	elif me_out():says="Your tribe is beaten. The others play on."
	l.label(l.font,says,mid.x,box.position.y+116,18,menu.TEXT,1,520)
	l.label(l.font,"The match goes on while you decide.",mid.x,box.position.y+143,17,menu.FAINT,1,520)
	l.pages.act_button("stay",Rect2(box.position.x+40,box.end.y-88,250,52),"Stay",true)
	l.pages.act_button("leave",Rect2(box.end.x-290,box.end.y-88,250,52),"Leave and close" if l.asking=="exit" else "Leave match")

func over(mid:Vector2):
	var menu=l.kit
	menu.begin("together/over")
	menu.dim()
	var box=Rect2(mid.x-340,mid.y-150,680,300)
	menu.shell(box)
	menu.carve(l.face,"The match has ended",mid.x,box.position.y+76,38,l.PALE,1,600)
	l.pages.lines(l.note if l.note!="" else "The room was closed.",l.font,mid.x,box.position.y+122,19,menu.TEXT,600,1,27.)
	l.pages.act_button("home",Rect2(box.position.x+40,box.end.y-88,290,52),"Back to multiplayer",true)
	l.pages.act_button("title",Rect2(box.end.x-330,box.end.y-88,290,52),"Main menu")

# --- The result -------------------------------------------------------------

func outcome(r:int)->String:
	var w=l.report.winners
	var mine=l.setup.alliances[r]
	if w.is_empty():return "Draw"
	if !mine in w:return "Loss"
	return "Win" if w.size()==1 else "Draw"

func names_of(rows:Array)->String:
	var names=rows.map(func(r):return "%s (%s)"%[l.who(r),l.tribe(r)])
	if names.size()<2:return "".join(names)
	return ", ".join(names.slice(0,-1))+" and "+names[-1]

func fate(e:Dictionary)->String:
	var who0="%s (%s)"%[l.who(e.row),l.tribe(e.row)]
	return who0+" is beaten" if e.by<0 or e.by==e.row else "%s was beaten by %s (%s)"%[who0,l.who(e.by),l.tribe(e.by)]

func result(mid:Vector2):
	var alpha=l.g.ending_alpha()
	l.self_modulate.a=alpha
	if alpha<=.0:return
	var menu=l.kit
	menu.begin("together/result")
	menu.dim()
	var rows=[]
	for r in 4:
		if l.setup.seats[r]>=0 or l.setup.bots[r]:rows.append(r)
	var columns=NUMBERS.filter(func(c):return rows.any(func(r):return numbers(r).has(c[0])))
	var fallen=l.story.size()
	var tall=292.+rows.size()*62.+(42.+fallen*25. if fallen>0 else .0)
	var box=Rect2(mid.x-540,roundf(mid.y-tall*.5),1080,tall)
	menu.shell(box)
	var top=box.position.y
	var x=box.position.x+46
	var w=box.size.x-92
	var mine=outcome(l.setup.row)
	menu.carve(l.face,{"Win":"Victory","Loss":"Defeat","Draw":"Draw"}[mine],mid.x,top+76,50,l.PALE,1)
	var best=rows.filter(func(r):return outcome(r)=="Win")
	var says=names_of(best)+(" win" if best.size()>1 else " wins") if !best.is_empty() else "Nobody wins"
	l.label(l.font,"%s   ·   %s"%[says,l.h.stamp(l.report.t)],mid.x,top+108,18,menu.FAINT,1,w)
	var y=top+146
	var first=x+470.
	var pitch=(x+w-first)/maxf(1.,columns.size())
	for i in columns.size():l.label(menu.carved,columns[i][1],first+pitch*(i+.5),y,16,menu.GOLD,1,pitch-10)
	menu.carve(menu.carved,"Tribe",x+64,y,16,menu.GOLD)
	menu.carve(menu.carved,"Result",x+350,y,16,menu.GOLD)
	y+=12
	for r in rows:
		var line=Rect2(x,y,w,54)
		var how=outcome(r)
		menu._flat(line,5.,Color("1d2c33c8"))
		if r==l.setup.row:menu.stroke(line.grow(-.6),4.4,Color("c79a52"),Color("7a5a2c"))
		l.rect(x+2,y+5,5,44,l.PAINT[r])
		l.room.badge(r,Vector2(x+36,y+27),17.,l.room.kind(l.setup,r),.0)
		l.label(menu.carved,l.who(r),x+64,y+25,20,l.PALE,0,270)
		var side=l.room.team(l.setup,r)
		var tags=l.tribe(r)+"  ·  "+("Alone" if side==0 else "Team %d"%side)+("  ·  You" if r==l.setup.row else "")
		if l.gone[r] and l.setup.seats[r]>=0:tags+="  ·  Left, computer played on"
		l.label(l.font,tags,x+64,y+45,15,l.pages.tint(r),0,275)
		l.label(l.strong,how,x+350,y+(24 if l.out[r]>=0. else 33),19,{"Win":l.JADE,"Loss":Color("ff9a80"),"Draw":l.HONEY}[how],0,110)
		if l.out[r]>=0.:l.label(l.font,"Out at "+l.h.stamp(l.out[r]),x+350,y+45,15,menu.FAINT,0,110)
		for i in columns.size():l.label(l.strong,str(numbers(r).get(columns[i][0],"-")),first+pitch*(i+.5),y+33,19,menu.TEXT,1,pitch-10)
		y+=62
	if fallen>0:
		y+=22
		menu.carve(menu.carved,"Beaten tribes",x,y,16,menu.GOLD)
		for e in l.story:
			y+=25
			l.label(l.strong,l.h.stamp(e.t),x,y,17,l.HONEY)
			l.label(l.font,fate(e),x+70,y,17,menu.TEXT,0,w-80)
	var open0:bool=l.link!=null and l.link.state in ["playing","lobby"]
	var note0=l.said()
	if note0=="":note0="" if open0 else "The room is closed."
	if note0!="":l.label(l.strong,note0,mid.x,box.end.y-98,17,l.HONEY,1,w)
	if open0:l.pages.act_button("again",Rect2(x,box.end.y-80,w*.5-8,52),"Back to room",true)
	l.pages.act_button("title",Rect2(x+w*.5+8,box.end.y-80,w*.5-8,52) if open0 else Rect2(x,box.end.y-80,w,52),"Main menu",!open0)

func numbers(r:int)->Dictionary:
	return l.report.rows[r] if r<l.report.rows.size() and l.report.rows[r] is Dictionary else {}
