extends RefCounted

# Pages of the campaign that are kept rather than scored: the shelf of
# keepsakes in the campaign book and the page written after a match.
# Only the paint and the words live here. Progress, saves and rewards are
# read from the same places as before, and every id keeps its meaning.
const Looks=preload("res://looks.gd")
const Keep=preload("res://keepsakes.gd")
const Carve=preload("res://carve.gd")
var h
var g
var book
var fitted={}

func _init(hud,campaign):
	h=hud
	g=hud.game
	book=campaign

static func modern(id):
	return Looks.on(id) and Looks.on("ui_menus")

# Wrapped lines at one size, reduced only if the text would leave its area.
func set_text(text0,font,size0,room,lines,least=15):
	var key0="%s|%d|%d|%d"%[text0,size0,roundi(room),lines]
	if fitted.has(key0):return fitted[key0]
	if fitted.size()>80:fitted.clear()
	var rows=h.wrap_words(font,text0,size0,room)
	while rows.size()>lines and size0>least:
		size0-=1
		rows=h.wrap_words(font,text0,size0,room)
	# Even lines read calmly. Never leave one word on its own.
	if rows.size()>1:
		for span in range(int(room)-12,int(room*.62),-12):
			var next=h.wrap_words(font,text0,size0,span)
			if next.size()!=rows.size():break
			if h.width(font,next[-1],size0)<=h.width(font,rows[-1],size0):continue
			rows=next
	fitted[key0]=[rows,size0]
	return fitted[key0]

func write(text0,font,x,base,size0,room,lines,color,align=0,pitch=.0):
	var set0=set_text(text0,font,size0,room,lines)
	var step=ceilf(h.font.get_height(set0[1]))+1. if pitch==.0 else pitch
	for line in set0[0]:
		h.label(font,line,x,base,set0[1],color,align,room+1)
		base+=step
	return base

func object(id,r,light=1.,alpha=1.):
	# A pool of lamplight under the object, then the object itself.
	var c=r.get_center()
	for i in 5:h.brush.draw_circle(c+Vector2(0,r.size.y*.06),r.size.x*(.52-.075*i),Color(1.,.86,.52,.060*light*alpha),true,-1.,true)
	if id=="lantern":
		for i in 5:h.brush.draw_circle(c,r.size.x*(.50-.06*i),Color(1.,.56,.12,.055*light*alpha),true,-1.,true)
	h.brush.draw_texture_rect(Keep.picture(id),r,false,Color(1,1,1,alpha))

# A paper lantern. lit runs from cold to burning.
func lamp(p,k,lit):
	if lit>.0:
		for i in 4:h.brush.draw_circle(p,(17.-3.4*i)*k,Color(1.,.62,.22,(.05+.035*i)*lit),true,-1.,true)
	var body=PackedVector2Array()
	for q in [Vector2(-4,-7.5),Vector2(4,-7.5),Vector2(6.6,-3),Vector2(6.6,3),Vector2(4,7.5),Vector2(-4,7.5),Vector2(-6.6,3),Vector2(-6.6,-3)]:body.append(p+q*k)
	var top=Color("3a474b").lerp(Color("f0913a"),lit)
	var low=Color("2a3539").lerp(Color("ffd983"),lit)
	var colors=PackedColorArray()
	for q in body:colors.append(top.lerp(low,clampf((q.y-p.y)/(15.*k)+.5,0.,1.)))
	h.brush.draw_polygon(body,colors)
	body.append(body[0])
	h.brush.draw_polyline(body,Color("121a1d").lerp(Color("5b2d10"),lit),1.2,true)
	for x in [-2.6,2.6]:h.brush.draw_line(p+Vector2(x,-7)*k,p+Vector2(x*1.15,7)*k,Color(Color("121a1d").lerp(Color("8a4a1c"),lit),.55),1.,true)
	for y in [-8.2,8.2]:h.brush.draw_line(p+Vector2(-4.4,y)*k,p+Vector2(4.4,y)*k,Color("55656a").lerp(Color("6b3b18"),lit),1.9*k,true)
	if lit>.0:h.brush.draw_circle(p+Vector2(0,2.2)*k,2.3*k,Color(1.,.97,.80,.92*lit),true,-1.,true)

# --- The campaign book ------------------------------------------------

func chapter_row(i,r):
	var menu=h.stone.glass
	var open0=g.atlas.unlocked(i)
	var won=g.atlas.cleared(i)
	var current=book.selected==i
	var id="chapter_"+str(i)
	var lit=menu.light(id,book.row_hot(r))
	var a=r.position
	var c=r.get_center()
	menu.row(r,lit,current)
	if current and h.book.focus==i and book.focus_id=="":menu.focus(r.grow(-1),.0)
	var p=Vector2(a.x+27,c.y)
	if i>0:
		# The route is lit up to the last chapter that was finished.
		var warm=g.atlas.cleared(i-1)
		h.brush.draw_line(p-Vector2(0,33),p-Vector2(0,12),Color("e8a548") if warm else Color("4a5a5f"),2. if warm else 1.3,true)
	lamp(p,1.12,1. if won else (.34 if open0 else .0))
	var tone=menu.LIGHT if current else (menu.TEXT if open0 else Color("bccac6"))
	var room=r.size.x-(150. if won else 118.)
	h.label(menu.carved,"%d"%(i+1),a.x+64,c.y+6,16,Color(tone,.8),1,26)
	if won:
		menu.carve(menu.carved,g.atlas.entry(i).name,a.x+84,c.y-4,17,tone,0,room)
		h.label(h.font,Keep.row(i)[1],a.x+84,c.y+15,14,Color("d9c6d0") if current else menu.FAINT,0,room)
		var seat=Rect2(r.end.x-55,c.y-20,40,40)
		object(Keep.row(i)[0],seat,1.6)
	else:
		menu.carve(menu.carved,g.atlas.entry(i).name,a.x+84,c.y+6,18,tone,0,room)
		if open0:
			menu.diamond(Vector2(r.end.x-35,c.y),1.5,menu.GOLD)
		else:book.latch(Vector2(r.end.x-35,c.y),Color("bccac6"))
	h.buttons.append([id,r])

func tools(left,y,width,compact):
	var data=g.atlas.entry(book.selected)
	var prior=g.atlas.entry(book.selected-1).allow if book.selected>0 else []
	var ids=[]
	for id in data.allow:
		if id not in prior and g.A.ACTIONS.has(id):ids.append(id)
	if ids.is_empty():
		write(data.unlocks,h.font,left,y+5,16,width,2,h.stone.glass.SOFT_INK)
		return
	var step=minf(122.,width/float(ids.size()))
	var edge=left+.5*(width-ids.size()*step)
	var k=.78 if compact else 1.
	for i in ids.size():
		var p=Vector2(roundf(edge+(i+.5)*step),y)
		h.brush.draw_circle(p+Vector2(0,2.2),24.5*k,Color("4a2f1680"),true,-1.,true)
		h.brush.draw_circle(p,24.*k,Color("8f5e22"),true,-1.,true)
		h.brush.draw_circle(p,22.6*k,Color("e6bb62"),true,-1.,true)
		h.brush.draw_circle(p,20.8*k,Color("fff0c8"),true,-1.,true)
		h.rail.mark(ids[i],p,35.*k)
		book.tool_name(ids[i],p.x,y+(37. if compact else 45.),step-4.,15,h.stone.glass.INKED)

func section(caption,x,base,width):
	var menu=h.stone.glass
	h.label(menu.carved,caption,x,base,17,Color("7a3b16"),0,width)
	var from=x+h.width(menu.carved,caption,17)+14.
	h.brush.draw_polyline_colors(PackedVector2Array([Vector2(from,base-5),Vector2(x+width,base-5)]),PackedColorArray([Color("7a563099"),Color("7a563000")]),1.2,true)

func campaign(x,y):
	var menu=h.stone.glass
	var box=Rect2(x-472,y-352,944,704)
	var top=box.position.y
	var left=box.position.x+43
	var right=x-9
	var width=428.
	menu.shell(box)
	var edge=ceilf(h.width(h.face,book.STORY,38)*.5)+44.
	for side in [-1,1]:lamp(Vector2(x+side*edge,top+56),1.75,1.)
	menu.carve(h.face,book.STORY,x,top+69,38,h.PALE,1)
	var complete=0
	for i in g.atlas.count():
		if g.atlas.cleared(i):complete+=1
	var preview=g.atlas.practice_picker()
	if preview:h.label(h.strong,"PRACTICE    •    All %d missions open    •    No saves or unlocks"%g.atlas.count(),x,top+100,16,menu.GOLD,1,842)
	else:h.label(menu.hand,"%d of %d missions complete"%[complete,g.atlas.count()],x,top+100,17,menu.FAINT,1)
	if book.focus_id!="" and h.book.keyboard_at.distance_squared_to(h.cursor)>16.:
		book.focus_id=""
		h.book.focus=-1
	for i in g.atlas.count():chapter_row(i,Rect2(left,top+128+i*44,364,42))
	menu.sheet(Rect2(x-39,top+122,476,450))
	var data=g.atlas.entry(book.selected)
	var open0=g.atlas.unlocked(book.selected)
	var done=g.atlas.cleared(book.selected)
	var status="Practice" if preview else ("Complete" if done else ("Available" if open0 else "Locked"))
	var mode=data.mode if open0 else book.PREVIEWS[book.selected][0]
	h.label(menu.carved,"MISSION %02d    /    %s    /    %s"%[book.selected+1,mode,status],right,top+153,15,Color("2f6a45") if done else (Color("7a3b16") if open0 else menu.SOFT_INK),0,width)
	h.label(h.face,data.name,right,top+192,34,menu.INKED,0,width)
	if done:remembered(data,right,top,width)
	else:ahead(data,right,top,width,data.brief if open0 else book.PREVIEWS[book.selected][1])
	footer(x,top,left,open0,done,preview)

# A chapter still to come: why we go, and what to do there.
func ahead(data,right,top,width,brief):
	var menu=h.stone.glass
	write(brief,menu.hand,right,top+223,18,width,4,menu.SOFT_INK,0,25.)
	var note=Rect2(right-6,top+322,width+12,100)
	h.brush.draw_rect(note,Color("8a5a2022"))
	h.brush.draw_line(note.position+Vector2(1,0),Vector2(note.position.x+1,note.end.y),Color("a8481f"),3.,true)
	h.label(menu.carved,"Objective",right+12,top+347,17,Color("7a3b16"))
	write(data.goal,h.font,right+12,top+373,18,width-20,2,menu.INKED,0,26.)
	section("New this mission",right,top+452,width)
	tools(right,top+500,width,false)

# A finished chapter: what we brought back and what is different now.
func remembered(data,right,top,width):
	var menu=h.stone.glass
	var kept=Keep.row(book.selected)
	object(kept[0],Rect2(right-14,top+194,186,186))
	var x0=right+186.
	var w0=width-186.
	h.label(menu.carved,"BROUGHT HOME",x0,top+238,14,Color("7a3b16"),0,w0)
	var base=write(kept[1],menu.carved,x0,top+264,21,w0,2,menu.INKED,0,25.)
	write(kept[2],menu.hand,x0,base+5,18,w0,4,menu.SOFT_INK,0,24.)
	section("What it changed",right,top+398,width)
	write(kept[3],menu.hand,right,top+424,18,width,2,menu.INKED,0,24.)
	section("Learned there",right,top+484,width)
	tools(right,top+517,width,true)

func footer(x,top,left,open0,done,preview):
	var menu=h.stone.glass
	var note=book.page_note(open0,preview)
	h.label(h.font,note,x,top+601,16,menu.FAINT if open0 else menu.TEXT,1,846)
	var foot=top+624
	var again=book.resumable()
	menu.button("back",Rect2(left,foot,168 if again else 316,45),"Back")
	if again:menu.button("continue_mission",Rect2(left+180,foot,328,45),"Resume    "+g.atlas_log.resume_label())
	var start=Rect2(left+(520 if again else 328),foot,338 if again else 530,45)
	if open0:menu.button("begin_mission",start,"Start practice" if preview else ("Replay mission" if done else "Start mission"),true)
	else:
		menu.plate(start,.0,false,false)
		h.label(menu.carved,"Locked",start.get_center().x,foot+29,18,Color("8d9a99"),1)
	if book.focus_id!="":
		var r=h.button_at(book.focus_id)
		if r.has_area():menu.focus(r)
		else:
			book.focus_id=""
			h.book.focus=-1

# --- Title and saves -----------------------------------------------------

func entry(r,lit):
	var menu=h.stone.glass
	var y=r.position.y
	var total=g.atlas.count()
	var done=0
	for i in total:
		if g.atlas_log.earned(i):done+=1
	var o=Vector2(r.position.x+43,y+29)
	for j in 3:lamp(o+Vector2((j-1)*12.5,[2,-4,5][j]),.72,1. if done>=total or j<2 else .30)
	menu.carve(h.face,"Campaign",r.position.x+87,y+27,23,h.PALE.lerp(h.SHELL,lit),0,170)
	var line="The Third Lantern"
	if done>0:line="%d of %d lanterns lit"%[done,total]
	if done>=total:line="All ten lanterns lit"
	h.label(h.font,line,r.position.x+87,y+48,15,menu.LIGHT,0,150)
	var preview=g.atlas.practice_picker()
	h.label(h.font,"Practice on    Alt + P" if preview else "Alt + P   Practice",r.end.x-65,y+35,16,h.HONEY if preview else menu.LIGHT,2,159)
	menu.keycap(Vector2(r.end.x-32,y+29),"C",28.,lit)

func checkpoint(p,ok):
	var stage=g.archive.recent.get("campaign",{}).get("stage",0)
	if ok and stage>0:object(Keep.row(stage-1)[0],Rect2(p-Vector2(30,31),Vector2(60,60)),1.4)
	else:lamp(p,1.7,.9 if ok else .0)

# --- After a match --------------------------------------------------------

func since():
	return maxf(.0,g.final_t-g.result_wait)

func title_on_page(over,name0,sub,x,top):
	var menu=h.stone.glass
	menu.heading(over,x,top+36)
	h.label(h.face,name0,x,top+107,37,menu.INKED,1,484)
	h.label(menu.hand,sub,x,top+132,16,menu.SOFT_INK,1,484)

# The ten lanterns of the route. The one just earned lights while you look.
func route(x,y,finale):
	var menu=h.stone.glass
	var total=g.atlas.count()
	var step=49.
	var left=x-(total-1)*step*.5
	var count=0
	for i in total:
		var p=Vector2(left+i*step,y)
		var earned=g.atlas.cleared(i)
		var glow=1. if earned else .0
		if earned:count+=1
		if earned and i==g.stage_index:glow=smoothstep(.45,1.5,since())
		if i>0:
			h.brush.draw_line(p-Vector2(step-10.,0),p-Vector2(10,0),Color("b86a24") if earned else Color("7a563066"),2. if earned else 1.2,true)
		lamp(p+Vector2(0,sin(g.final_t*1.3+i*.9)*1.6 if finale and earned else .0),(1.5 if finale else 1.12)+.22*sin(clampf((since()-.45)/1.05,.0,1.)*PI)*float(earned and i==g.stage_index),glow)
	var caption="%d of %d missions complete"%[count,total]
	if h.victory_practice():caption="Practice run. Saving and unlocks are off."
	elif g.atlas_log and g.atlas_log.warning!="":caption="Progress is in memory only."
	elif finale and count==total:caption="Campaign complete     •     %d of %d"%[count,total]
	h.label(menu.carved,caption,x,y+(45 if finale else 37),18 if finale else 16,Color("2f6a45"),1,480)

func win(box):
	var menu=h.stone.glass
	var story=book.active()
	menu.begin("victory")
	menu.shell(box)
	var x=box.get_center().x
	var top=box.position.y
	var low=box.end.y-158
	menu.sheet(Rect2(x-266,top+56,532,low-top-72))
	if story:chapter_page(x,top)
	else:match_page(x,top)
	if h.victory_next():
		menu.button("mission_next",Rect2(x-254,low,303,52),"Next mission",true)
		menu.button("replay",Rect2(x+60,low,194,52),"Replay")
	else:menu.button("replay",Rect2(x-254,low,508,52),"Replay mission" if story else "Play this world again",true)
	h.result_footer(x,box.end.y-84,story)

func chapter_page(x,top):
	var menu=h.stone.glass
	var finale=g.stage_index+1==g.atlas.count()
	var data=book.record()
	var kept=Keep.row(g.stage_index)
	title_on_page(book.title(),book.STORY if finale else data.name,data.mode+"     •     "+h.stamp(g.elapsed),x,top)
	# What we carry away from here, and what is different because of it.
	var show=smoothstep(.0,.7,since())
	object(kept[0],Rect2(x-256,top+132-6.*(1.-show),172,172),show,show)
	var x0=x-70.
	h.label(menu.carved,"BROUGHT HOME",x0,top+178,14,Color("7a3b16"),0,316)
	var base=write(kept[1],menu.carved,x0,top+204,21,316,2,menu.INKED,0,25.)
	write(kept[3],menu.hand,x0,base+5,17,316,3,menu.SOFT_INK,0,23.)
	menu.fold(x,top+308,440.)
	book.typeset_ending(data.ending,finale)
	var pitch=ceili(h.font.get_height(book.epilogue_size))+2
	var y=top+(388. if finale else 348.)-(book.epilogue_rows.size()-1)*pitch*.5+5.
	for row in book.epilogue_rows:
		h.label(menu.hand,row,x,y,book.epilogue_size,menu.INKED,1,494)
		y+=pitch
	route(x,top+(494. if finale else 409.),finale)
	if h.victory_next():
		var ids=h.victory_awards()
		h.label(menu.carved,"Next    /    "+g.atlas.entry(g.stage_index+1).name,x,top+490.,19,menu.INKED,1,480)
		var step=minf(122.,490./maxi(1,ids.size()))
		for i in ids.size():
			var p=Vector2(roundf(x+(i-(ids.size()-1)*.5)*step),top+523.)
			h.brush.draw_circle(p+Vector2(0,1.6),18.,Color("4a2f1680"),true,-1.,true)
			h.brush.draw_circle(p,17.6,Color("8f5e22"),true,-1.,true)
			h.brush.draw_circle(p,15.8,Color("fff0c8"),true,-1.,true)
			h.rail.mark(ids[i],p,26.)
			book.tool_name(ids[i],p.x,top+560.,step-4.,15,menu.INKED)

func facts(rows,x,y,width):
	var menu=h.stone.glass
	var step=width/float(rows.size())
	for i in rows.size():
		var c=x+(i-(rows.size()-1)*.5)*step
		h.label(menu.carved,rows[i][0],c,y,25,menu.INKED,1,step-10.)
		h.label(h.font,rows[i][1],c,y+22,15,menu.SOFT_INK,1,step-8.)
		if i:h.brush.draw_line(Vector2(c-step*.5,y-18),Vector2(c-step*.5,y+20),Color("7a563070"),1.,true)

func match_page(x,top):
	var menu=h.stone.glass
	var long0=g.expedition
	title_on_page("THE LONG TIDE" if long0 else "THE TWIN GATES","The tide is ours" if long0 else "Both gates are ours","World %d     •     %s"%[g.map_seed,h.stamp(g.elapsed)],x,top)
	var show=smoothstep(.0,.7,since())
	object("lantern",Rect2(x-248,top+146,150,150),show,show)
	var home=maxi(0,g.player_count)
	var said="We held both gates together for %d seconds. Light the lanterns, so they can see it from the water."%int(g.GOAL)
	if long0:said="The sea came and went, and the gates were still ours."
	if g.tide and !g.tide.ended.is_empty():said=g.tide.ended+" "+said
	write(said,menu.hand,x-84,top+190,19,326,4,menu.INKED,0,26.)
	menu.fold(x,top+300,440.)
	facts([[str(home),"people came home"],[str(g.dead),"foes fallen"],[h.stamp(g.elapsed),"on the clock"]],x,top+338,492.)
	var step=minf(162.,488./maxi(1,g.gates.size()))
	for i in g.gates.size():
		var gate=g.gates[i]
		var p=Vector2(roundf(x+(i-(g.gates.size()-1)*.5)*step),top+400)
		var ink0=h.COOL if gate.own>0 else (h.RED if gate.own<0 else h.SOFT)
		h.brush.draw_circle(p+Vector2(0,2),22.,Color("4a2f1688"),true,-1.,true)
		h.brush.draw_circle(p,21.,Color("12242b"),true,-1.,true)
		h.brush.draw_arc(p,21.,0.,TAU,48,Color("b07a32"),2.,true)
		h.brush.draw_arc(p,17.6,0.,TAU,48,Color(ink0,.5),1.2,true)
		h.rail.gold.gate_pip(p,gate.own)
		h.label(menu.carved,gate.name,p.x,top+438,17,menu.INKED,1,step-6.)
		h.label(h.font,"Yours" if gate.own>0 else ("Enemy" if gate.own<0 else "Neutral"),p.x,top+457,15,Color("1d5585") if gate.own>0 else (Color("8a1f12") if gate.own<0 else menu.SOFT_INK),1,step-6.)

# A lost match is a page too: a cold lantern, one honest line and the way back.
func lose(x,y):
	var menu=h.stone.glass
	var story=book.active()
	menu.begin("lost")
	var dark=g.hp<=.0
	var why="The hearth fell before the work was done." if dark else "We could not hold what we came for."
	if !story and g.tide and g.tide.ended!="":why=g.tide.ended
	why+=" The boats are still in the bay. We can try again."
	# A page with less to say is a shorter page, not one with a hole in it.
	var cut=.0 if story or set_text(why,menu.hand,18,336,4)[0].size()>3 else 40.
	var card=Rect2(x-326,y-274+cut*.5,652,548-cut)
	menu.shell(card)
	var top=card.position.y
	menu.heading(book.title() if story else ("THE LONG TIDE" if g.expedition else "THE TWIN GATES"),x,top+36)
	menu.sheet(Rect2(x-290,top+56,580,312-cut))
	# The story note's medal, with its lantern out.
	for part in [["medal",1.55,Color.WHITE],["i_lantern",1.95,Color(.46,.54,.58)]]:
		var a=Carve.AT[part[0]]
		var span=a[1]*part[1]
		h.brush.draw_texture_rect_region(Carve.SHEET,Rect2(Vector2(x-178,top+170-cut*.25)-span*.5,span),a[0],part[2])
	var x0=x-66.
	h.label(h.face,"The fire went out" if dark else ("Not this time" if story or !g.expedition else "The tide turned"),x0,top+112,33,menu.INKED,0,336)
	h.label(menu.hand,(book.record().name if story else "World %d"%g.map_seed)+"     •     "+h.stamp(g.elapsed),x0,top+138,16,menu.SOFT_INK,0,336)
	write(why,menu.hand,x0,top+176,18,336,4,menu.INKED,0,25.)
	if story and book.practice():h.label(h.strong,book.result_line(),x0,top+266,15,Color("8a1f12"),0,336)
	elif story and book.mission:h.label(h.strong,"You reached    /    "+("The wait" if book.mission.silent() else book.mission.headline()),x0,top+266,15,Color("7a3b16"),0,336)
	var rows=[[str(g.dead),"foes fallen"],[str(g.player_count),"people left"]]
	if !story and g.expedition and g.tide and !g.shared:rows.push_front(["%d to %d"%[g.tide.score[0],g.tide.score[1]],"tides won"])
	elif story:rows.push_front(["%d of %d"%[book.mission.phase_index()+1 if book.mission else 1,book.mission.phase_count() if book.mission else 1],"part of the chapter"])
	else:rows=[["%d of %d"%[g.gates.filter(func(q):return q.own>0).size(),g.gates.size()],"gates held"],[str(g.wave),"raids met"]]+rows
	facts(rows,x,top+320-cut,540.)
	menu.button("replay",Rect2(x-268,top+388-cut,536,50),"Retry mission" if story else "Play this world again",true)
	h.result_footer(x,card.end.y-84,story,268.)
