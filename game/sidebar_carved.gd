extends "res://sidebar.gd"
# Build 45 paint for the rail: carved walnut in a gold frame. Every hit box,
# shortcut, timing and word comes from sidebar.gd. Only the drawing changes,
# so turning Looks "panel" off returns the build 44 rail untouched.
const C=preload("res://carve.gd")
const CARVED=true
var glint=.0

func _init(hud):
	h=hud
	g=h.game
	gold=h.carve
	sigils=preload("res://sigils.gd").icons()
	art=preload("res://sidebar_art.gd").new(h,sigils)

func rail_ink():return C.BONE
func rail_quiet():return C.QUIET
func alert_ink():return C.TROUBLE
# Cut letters: one dark lower edge, then the word. Only the word is measured.
func text(f,t,x,y,sz,c,align=0,limit=-1,depth=.8):
	t=str(t)
	if t=="":return
	var length0=h.width(f,t,sz)
	while limit>0 and length0>limit and sz>12:
		sz-=1
		length0=h.width(f,t,sz)
	h.brush.draw_string(f,Vector2(x-length0*align*.5,y).round()+Vector2(0,1.2),t,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,Color(C.DEEP,depth*c.a))
	h.label(f,t,x,y,sz,c*gold.paint_tint,align,limit)
func mark(id,mid,w,tint=Color.WHITE):
	if !gold.icon(id,mid,w,tint*gold.paint_tint):super.mark(id,mid,w,tint)

func bar(id,x,y,w,height,want,c):
	want=clampf(want,.0,1.)
	var visual=smooth_meter(id,want)
	var r=Rect2(x,y-1.,w,height+2.) if height>=5 else Rect2(x,y-.5,w,height+1.)
	var span=Vector2.ZERO
	if id=="light" and g.armed!="":
		var paid=light_spend(int(w))
		if paid.y>paid.x:span=Vector2(paid)/w
	if height>=5:gold.meter(r,want if visual>want else visual,c,visual,span)
	else:
		gold.plate("unitbar",r.grow_individual(1.5,1.5,1.5,1.5),gold.rim_tint)
		if want*w>=1.:gold.plate("fill",Rect2(r.position,Vector2(want*w,r.size.y)),c*gold.paint_tint,2.)
func wash(id,r,active=false):
	var hot=heat(id)
	var down=pressure(id)
	var fail=refused_level(id)
	var flash=update_level(id)
	if released==id and release_age<.24:flash=maxf(flash,.58*sin(PI*release_age/.24))
	if hot+down+fail+flash==.0 and !active:return
	if fail>.0:gold.plate("wash",r,Color(1.,.38,.20,.42*fail))
	var a=maxf(.19*hot,.30*flash)
	if active:a=maxf(a,.12)
	if a>.0:gold.plate("wash",r,Color(1.,.84,.55,a))
	if down>.0:gold.plate("wash",r,Color(.03,.01,.0,.40*down))
func accent(x,y,width0,_tone):
	var r=Rect2(x-width0*.5,y,width0,2)
	h.brush.draw_rect(r.grow(1),Color(C.DEEP,.8))
	h.brush.draw_rect(r,C.HONEY*gold.rim_tint)
	gold.sprite("i_pip",Vector2(x,y+1.),gold.rim_tint,.62)
func rule(y):
	h.rect(20,y,190,1,Color(C.DEEP,.75))
	h.rect(20,y+1,190,1,Color(C.HONEY,.13))

func navigation():
	if g.respawn<=.0:meters.erase("revive")
	var all0=h.army_selected(g)
	var places=3 if g.shared else 4 # the Basin is closed in a match with others
	var wide=207./places
	for j in places:
		var id=["home","hero","all","oracle"][j]
		var r=Rect2(12+j*wide,160,wide,55)
		var focus=(j==1 and g.chosen.size()==1 and g.chosen[0].hero) or (j==2 and all0) or (j==3 and at_oracle())
		if id=="oracle" and r.has_point(h.cursor):h.hint="oracle"
		var shut=j in [1,2] and h.fallen()
		var hot=heat(id)
		var down=pressure(id)
		wash(id,r.grow(-1))
		h.buttons.append([id,r])
		var mid=roundf(r.get_center().x)
		if j==1 and g.respawn>0.:
			text(h.carved,"%ds"%ceili(g.respawn),mid,182,17,C.TROUBLE,1,47)
			bar("revive",mid-18,188,36,2,1.-g.respawn/14.,C.LIGHTBLUE)
		elif shut:gold.grey(id,Vector2(mid,178+down*1.8-hot),31.,Color(.86,.9,.92,.85))
		else:
			mark(id,Vector2(mid,178+down*1.8-hot),31.+2.*(hot-down),Color.WHITE if focus or hot>.0 else Color(.96,.94,.92))
		text(h.carved,["Home","Hero","Army","Basin"][j],mid,206,15,C.QUIET*Color(.8,.8,.8) if shut else C.BONE if focus or hot>.4 else C.QUIET.lerp(C.BONE,.35),1,48)
		if focus:accent(mid,212,32,C.HONEY)
func change(id,value,threshold,base):
	var reaction=watch(id,value,threshold)
	return base.lerp(C.TROUBLE if reaction<0. else Color("b9ea86"),absf(reaction))
static func health_tone(v):
	return C.LEAF if v>.6 else (C.AMBER if v>.3 else C.EMBER)
func resource(y,id,name0,value,show,tone,frac):
	var col=change(id,value,2. if id=="light" else 1.,C.BONE)
	text(h.carved,name0,22,y,17,C.QUIET)
	text(h.carved,show,209,y,17,col,2)
	bar(id,22,y+7,187,5,frac,tone)
func counters():
	var hp=clampi(ceili(g.hp/4.8),0,100)
	var low=C.EMBER if g.home_flash>0 else health_tone(g.hp/480.)
	resource(238,"hearth","Hearth",hp,str(hp)+"%",low,g.hp/480.)
	resource(274,"light","Light",g.mana,"Max" if g.testing else str(int(g.mana)),C.LIGHTBLUE,g.mana/150.)
	var box=h.population_box(g)
	var limit=96 if g.testing else g.limit
	var beds=g.training.size()+int(g.respawn>0.)
	var count=str(g.player_count)
	if beds:count+="+"+str(beds)
	var col=change("people",g.player_count,1.,C.TROUBLE if g.player_count+beds>=limit else C.BONE)
	wash("people",box.grow(-1))
	mark("people",Vector2(32,310),21)
	text(h.carved,count+" / "+str(limit),48 if g.expedition else 209,316,17,col,0 if g.expedition else 2,82 if g.expedition else 101)
	if g.expedition:
		h.rect(132,300,1,20,Color(C.DEEP,.8))
		h.rect(133,300,1,20,Color(C.HONEY,.16))
		h.buttons.append(["builders",CREW_CHIP])
		wash("builders",CREW_CHIP.grow(-1))
		var wood=g.village.wood[g.me]
		var at=Vector2(152 if wood>=100 else 156,310)
		var shut=h.fallen()
		if shut:gold.grey("timber",at,24,Color(.86,.9,.92,.85))
		else:mark("timber",at,24)
		text(h.carved,wood,209,316,17,C.QUIET*Color(.8,.8,.8) if shut else change("timber",wood,1.,C.BONE),2,42)
	else:text(h.carved,"People",48,316,17,C.QUIET)

func spell_tabs():
	for page in MAGIC:
		var id="deck"+str(page)
		var r=page_box(page)
		var active=page==g.page_index
		var down=pressure(id)
		var face=Rect2(r.position+Vector2(1.5,1),r.size-Vector2(3,2))
		if active:gold.plate("sub_on",face,gold.plum_tint)
		elif page!=0 and MAGIC[MAGIC.find(page)-1]!=g.page_index:
			h.rect(r.position.x,373,1,14,Color(C.DEEP,.8))
			h.rect(r.position.x+1,373,1,14,Color(C.HONEY,.16))
		wash(id,face)
		text(h.carved,A.LABELS[page],r.get_center().x,385+roundf(down),15,C.BONE if active else C.QUIET.lerp(C.BONE,heat(id)),1,r.size.x-5)
		h.buttons.append([id,r])
func pages():
	var magic=g.page_index in MAGIC
	var selected=0 if magic else g.page_index
	for j in ([0,2,3] if g.expedition else [0,2]):
		var r=major(j)
		var id="magic" if j==0 else "deck"+str(j)
		var title0="Magic" if j==0 else A.labels(g.expedition)[j]
		var active=j==selected
		var depth=pressure(id)
		gold.plate("tab_on" if active else "tab_off",r,gold.plum_tint if active else gold.face_tint)
		wash(id,r.grow(-1))
		text(h.carved,title0,r.get_center().x,354+roundf(depth),17,(Color("fff0cf") if active else C.QUIET.lerp(C.BONE,heat(id))),1,r.size.x-6)
		h.buttons.append([id,r])
	if turn_time<.17 and !tab_origin.is_equal_approx(major(g.page_index).get_center()):
		h.rect(roundf(tab_mark.x)-12,363,24,2,Color(C.HONEY,1.-smoothstep(.10,.17,turn_time)))
	var items=A.items(g.page_index,g.expedition)
	if magic:spell_tabs()
	for i in items.size():card(items[i],i)
# A cooled spell winds its gold rim back on, clockwise from the top.
func rewind(center,scale0,fraction):
	var tips=[Vector2(0,-35.5),Vector2(33.5,0),Vector2(0,35.5),Vector2(-33.5,0),Vector2(0,-35.5)]
	var line=PackedVector2Array([center+tips[0]*scale0])
	for i in 4:
		var part=clampf(fraction*4.-i,.0,1.)
		if part<=.0:break
		line.append(center+tips[i].lerp(tips[i+1],part)*scale0)
	if line.size()<2:return
	h.brush.draw_polyline(line,Color(C.DEEP,.8),4.6,true)
	h.brush.draw_polyline(line,Color("ffd87c")*gold.rim_tint,2.6,true)
func shake(id):
	if refused!=id or refusal_age>.20:return .0
	return sin(refusal_age*62.)*3.*(1.-refusal_age/.20)
func card(id,i):
	var item=A.ACTIONS[id]
	var r=h.seal_cell(i)
	var active=g.armed==id
	if h.hit(id,r,h.cursor):h.hint=id
	h.buttons.append([id,r])
	var locked=h.lock_on(id)!=""
	var usable=!locked and g.shows(id)==""
	var timer=g.ready_time[id]
	var ready=recharge(id,timer,usable)
	# A gift or a stored cast needs neither light nor a rest.
	var price=g.light_cost(id)
	var stocked=item.kind=="spell" and usable and g.worship!=null and g.worship.held(id)
	if stocked:
		timer=.0
		price=0
	var hot=heat(id)
	var down=pressure(id)
	var pane=1. if !enabled else smoothstep(.0,.132,turn_time-i*.008)
	var fail=refused_level(id)
	var short_light=!g.testing and g.mana<price
	if r.size.x>80:
		town_card(id,item,r,active,locked,usable,timer,ready,hot,down,pane,fail)
		return
	var size0=gold.seal_scale(down,hot,pane,ready)
	var mid=r.get_center()+Vector2(shake(id),2.4*down-1.2*hot+2.*(1.-pane))
	var face="seal_off" if locked else ("seal_on" if active else ("seal_low" if timer>.0 or !usable else "seal"))
	var fade=Color(1,1,1,.55+.45*pane)
	if active:gold.sprite("seal_glow",mid,Color(1.,.80,.42,.62+.20*sin(g.elapsed*2.6)),size0*1.02)
	elif ready>.0:gold.sprite("seal_glow",mid,Color(1.,.86,.5,ready),size0*(1.02+.05*ready))
	# Out of reach is also darker, not only colder, so it reads without colour.
	var weight=Color(.66,.67,.70) if face=="seal_low" and timer<=.0 else Color.WHITE
	gold.sprite(face,mid,(gold.plum_tint if active else gold.seal_tint)*fade.lerp(Color(.80,.76,.74),down*.6)*weight,size0)
	if timer>.0 and !locked:rewind(mid,size0,clampf(1.-timer/maxf(.1,item.cool),.0,1.))
	if hot>.0:
		gold.sprite("seal_lit",mid,Color(1.,.88,.62,(.10 if locked else .20)*hot),size0)
		if !locked:gold.sprite("seal_ring",mid,Color(1.,.86,.52,.55*hot),size0)
	if ready>.0:gold.sprite("seal_lit",mid,Color(1.,.93,.7,.62*ready),size0)
	if fail>.0:gold.sprite("seal_lit",mid,Color(1.,.26,.10,.62*fail),size0)
	var glyph=39.*size0*SEAL_FIT.get(id,1.)
	var paint=mid+Vector2(-2. if id=="skyfire" else .0,-6.5)*size0
	if locked:gold.grey(id,paint,glyph,Color(.92,.98,1.,.88)*fade)
	elif timer>.0:gold.icon(id,paint,glyph*.95,Color(.50,.54,.58,.92)*fade)
	else:gold.icon(id,paint,glyph,(Color.WHITE if usable or active else Color(.66,.66,.68,.88))*fade*gold.paint_tint)
	var foot=mid+Vector2(0,20.5)*size0
	var chip=Vector2(28.,15.)*size0
	gold.plate("inset",Rect2(foot-chip*.5-Vector2(1,1),chip+Vector2(2,2)),(Color(.62,.66,.70) if locked else gold.rim_tint)*fade)
	if locked:gold.lock(foot-Vector2(0,.5),12.,Color(.86,.9,.92))
	elif timer>.0:text(h.carved,str(ceili(timer))+"s",foot.x,foot.y+4.5,13,C.BONE,1,30)
	elif price:text(h.carved,price,foot.x,foot.y+5.,14,C.TROUBLE if short_light else (Color("fff0cf") if active else C.BONE),1,24)
	else:text(h.carved,"Free",foot.x,foot.y+4.5,13,C.BONE,1,30)
	if item.kind=="spell" and !h.fallen():h.Worship.seal(h,id,mid,size0)

func town_card(id,item,r,active,locked,usable,timer,ready,hot,down,pane,fail):
	var tall=r.size.y>100
	var dense=r.size.y<80
	var price=g.light_cost(id)
	var short=!g.testing and g.mana<price
	# A boatyard makes craft cheaper: the new price is green.
	var light_ink=C.TROUBLE if short else (Color("b9ea86") if price<item.light else C.BONE)
	var box=Rect2(r.position+Vector2(3.+shake(id),3.+1.2*down-.6*hot),r.size-Vector2(6,6))
	var fade=Color(1,1,1,.55+.45*pane)
	var dull=locked or (!usable and !active)
	gold.plate("card_on" if active else "card",box,(gold.plum_tint if active else gold.face_tint)*fade*(Color(.60,.62,.66) if locked else (Color(.80,.79,.79) if dull else Color.WHITE)))
	if hot>.0 and !active:gold.plate("rim",box,Color(1,1,1,hot*(.35 if locked else .95)))
	if hot>.0:gold.plate("wash",box,Color(1.,.86,.58,.13*hot))
	if down>.0:gold.plate("wash",box,Color(.03,.01,.0,.36*down))
	if ready>.0:gold.plate("wash",box,Color(1.,.90,.62,.55*ready))
	if fail>.0:gold.plate("wash",box,Color(1.,.26,.10,.55*fail))
	var cx=box.get_center().x
	var top=box.position.y-3.
	# Eight cards: the price stays clear of the rim, also on the shorter cards of a small window.
	var lift=1.+(65.-r.size.y)*.5 if dense else .0
	var anchor=Vector2(cx,top+(39. if tall else (18.5 if dense else 25.))-lift)
	var glyph=(54.+2.*(hot-down+ready)) if tall else (37.+1.3*hot-1.2*down+.8*ready)*(.76 if dense else 1.)
	if locked:gold.grey(id,anchor,glyph,Color(.82,.88,.90,.75)*fade)
	else:mark(id,anchor,glyph,(Color.WHITE if !dull else Color(.70,.69,.70,.9))*fade)
	var ink=C.BONE if !dull else (C.STONE*Color(.78,.78,.80) if locked else C.QUIET)
	text(h.carved,item.title,cx,top+(84 if tall else (43.5 if dense else 56))-lift,17 if tall else 15,ink,1,r.size.x-11)
	var y=top+(105 if tall else (57.5 if dense else 74))-lift
	var told=g.mage.note(g.me) if id=="mage" and g.mage and !locked else ""
	if locked:gold.lock(Vector2(cx,y-5),14.)
	elif told!="":
		# One Mage at a time: the card says so in place of the price.
		text(h.carved,told,cx,y,14,C.BONE if told=="1 of 1" else C.HONEY,1,r.size.x-12)
		if told!="1 of 1":bar("cool_"+id,cx-26,y+4,52,3,1.-g.mage.wait(g.me)/60.,C.HONEY)
	elif timer>.0:
		text(h.carved,str(ceili(timer))+"s",cx-15,y,14,C.BONE,1,40)
		bar("cool_"+id,cx+2,y-6,30,3,clampf(1.-timer/maxf(.1,item.cool),.0,1.),C.HONEY)
	elif g.expedition and item.get("wood",0)>0:
		mark("light",Vector2(cx-34,y-4.5),17)
		text(h.carved,price,cx-16,y,14,light_ink,1)
		# Eight cards: a smaller log leaves room for the tail of a g above it.
		mark("timber",Vector2(cx+12,y-(4. if dense else 4.5)),15. if dense else 17.)
		text(h.carved,item.wood,cx+31,y,14,C.TROUBLE if !g.testing and g.village.wood[g.me]<item.wood else C.BONE,1)
	elif item.light:
		mark("light",Vector2(cx-12,y-4.5),17)
		text(h.carved,price,cx+8,y,14,light_ink,1)
	else:text(h.carved,"Free",cx,y,14,C.QUIET,1)
	if item.kind=="train" and !g.training.is_empty():
		var count=0
		for job in g.training:
			if job.role==id:count+=1
		if count:
			var badge=Vector2(r.end.x-15,r.position.y+15)
			gold.sprite("badge",badge,gold.rim_tint)
			text(h.carved,str(count),badge.x,badge.y+5,14,Color("fff0cf"),1,17)
func option(id,r,text0,size0=16,_color=INK):
	var face=r.grow(-1.5)
	gold.plate("card",face,gold.face_tint)
	wash(id,face)
	if heat(id)>.0:gold.plate("rim",face,Color(1,1,1,heat(id)*.8))
	h.buttons.append([id,r])
	text(h.carved,text0,r.get_center().x,r.get_center().y+5+roundf(pressure(id)),size0,C.BONE,1,r.size.x-8)
func team_ink(v):
	return Color("8fd0ff") if v>0 else (C.TROUBLE if v<0 else C.BONE)
func gates():
	for j in g.gates.size():
		var gate=g.gates[j]
		var id=gate.name.to_lower()
		var r=Rect2(12+(j%2)*103,679+floor(j/2.)*44,103,43)
		wash(id,r.grow(-1))
		h.buttons.append([id,r])
		text(h.carved,gate.name,r.get_center().x,r.position.y+22,16,team_ink(gate.own),1)
		bar(id,r.position.x+14,r.position.y+30,r.size.x-28,3,absf(gate.v),C.LIGHTBLUE if gate.v>=0 else C.RIVAL)
func gate_marks(mark0):
	var name0=g.gates[mark0].name if mark0>=0 else ""
	var selected=-1
	var top=756 if g.shared else 751
	for i in g.gates.size():
		var gate=g.gates[i]
		var id=gate.name.to_lower()
		var pitch=46. if g.gates.size()<5 else (37. if g.gates.size()==5 else 186./g.gates.size())
		var r=Rect2(23+i*pitch,top,pitch,805-top)
		var c=Vector2(r.get_center().x,778)
		if r.has_point(h.cursor):name0=gate.name;selected=i
		wash(id,r.grow(-1))
		h.buttons.append([id,r])
		var color=C.LIGHTBLUE if gate.v>.01 else (C.RIVAL if gate.v<-.01 else C.QUIET)
		var pos=c-Vector2(0,5)
		h.gate_pip(pos,gate)
		if i==mark0:
			h.brush.draw_arc(pos,14.5,.0,TAU,32,Color(C.DEEP,.85),3.6,true)
			h.brush.draw_arc(pos,14.5,.0,TAU,32,Color("ffdf94")*gold.rim_tint,1.8,true)
		if gate.fight:h.marked(pos,14.5,C.RIVAL)
		if g.shared and gate.side>0:color=g.tribes.color(gate.row if gate.row>=0 else g.tribes.side.find(gate.side))
		bar(id,c.x-minf(14.,pitch*.5-1.),c.y+14,minf(28.,pitch-2.),3,gate.w if g.shared else absf(gate.v),color)
	var label0=name0+" gate" if name0!="" else "Gates"
	if selected>=0 and selected!=mark0:
		label0=name0+"    /    "+g.tribes.holder(g.gates[selected])
	var r=Rect2(13,679,205,44 if g.shared else 36)
	wash("objective",r.grow(-1))
	h.buttons.append(["objective",r])
	if g.shared:
		GateView.heading(h,selected,text,h.carved,C.HONEY,Color("b9ea86"))
		return
	text(h.carved,label0,115,705,19,C.HONEY,1,190)

func chapter_route():
	var mission=h.campaign.mission
	var total=maxi(1,mission.phase_count())
	var index=clampi(mission.phase_index(),0,total-1)
	var box=Rect2(13,679,205,124)
	h.buttons.append(["objective",box])
	text(h.carved,"Mission %02d"%(g.stage_index+1),23,701,14,C.QUIET,0,114)
	text(h.carved,h.stamp(g.elapsed),208,701,14,C.QUIET,2,68)
	text(h.carved,h.campaign.record().name,115,727,19,C.HONEY,1,188)
	var stride=minf(32.,163./maxi(1,total-1))
	var left=roundf(115.-(total-1)*stride*.5)
	var fit=clampf(stride/18.,.55,1.)
	var y=746.
	var w=roundf(stride*(total-1))
	if w>0:
		h.rect(left,y-1,w,3,Color(C.DEEP,.85))
		h.rect(left,y+2,w,1,Color(C.HONEY,.16))
	if index>0:h.rect(left,y-1,roundf(stride*index),2,C.HONEY*gold.rim_tint)
	for i in total:
		var p=Vector2(left+roundf(i*stride),y)
		if i==index:
			var beat=.5+.5*sin(Time.get_ticks_msec()*.0026)
			h.brush.draw_circle(p,(8.6+1.2*beat)*fit,Color(1.,.76,.36,.20+.08*beat),true,-1.,true)
			gold.sprite("i_pip",p,gold.rim_tint,1.16*fit)
		else:gold.sprite("i_pip" if i<index else "i_pip_off",p,gold.rim_tint*(Color(.86,.84,.80) if i<index else Color(.9,.9,.9)),(.80 if i<index else .72)*fit)
	var key=Rect2(23,764,184,34)
	var c0=gold.button(key,{"hot":heat("objective"),"down":pressure("objective")},true)
	gold.icon("find_ink",Vector2(c0.x-68,c0.y),21)
	h.label(h.carved,"Find objective",c0.x+11,c0.y+5.5,16,C.INK,1,140)

func objective():
	if opened:
		gates()
		var y=768 if g.expedition else 741
		if !g.shared:
			option("basin",Rect2(12,y,103,39),"Basin")
			option("scout",Rect2(115,y,103,39),"Scout")
	elif h.campaign.mission:chapter_route()
	elif !g.expedition:
		gates()
		text(h.carved,"Hold both gates",22,748,15,C.BONE,0,131)
		text(h.carved,"%ds"%ceili(g.GOAL-g.hold),209,748,17,C.HONEY,2,47)
		bar("hold",22,757,187,5,g.hold/g.GOAL,C.HONEY)
		text(h.carved,"Next raid",22,794,16,C.QUIET)
		text(h.carved,h.stamp(maxf(0,g.next_wave-g.elapsed)),209,794,17,C.TROUBLE if g.next_wave-g.elapsed<12 else C.BONE,2)
	elif g.tide:
		var tide=g.tide
		gate_marks(tide.mark if !g.shared else -1)
		if g.shared:
			standing_line()
			return
		var title0="Next wins" if tide.extra else ("Final tide" if tide.turns+1>=tide.LAST else "First to %d"%tide.GOAL)
		text(h.carved,str(tide.score[0]),36,739,23,Color("8fd0ff"),1,33)
		text(h.carved,title0,115,736,16,C.BONE,1,112)
		text(h.carved,str(tide.score[1]),195,739,23,C.TROUBLE,1,33)

# People and gates of every tribe of the match.
func standing_line():GateView.table(h,text,h.carved,C.BONE,C.QUIET,C.DEEP)

func controls(spare):
	if spare>=76:h.orders.key_list(802.,spare)
	var y=835+spare
	for id in ["pause","guide"]:
		var r=Rect2(17 if id=="pause" else 172,y,43,43)
		var mid=gold.stud(r,false,pressure(id),heat(id))
		gold.icon("pause" if id=="pause" else "help",mid,24)
		h.buttons.append([id,r])
	for id in ["views","campfire"]:
		var fire=id=="campfire"
		var r=Rect2(116 if fire else 64,y-9,50,62)
		var active=g.armed=="campfire" if fire else opened
		var hot=heat(id)
		var down=pressure(id)
		var bad=fire and !active and A.ACTIONS.has(id) and g.shows(id)!=""
		var center=r.get_center()+Vector2(0,down*1.8-hot-9)
		h.buttons.append([id,r])
		if fire and r.has_point(h.cursor):h.hint=id
		wash(id,r.grow(-1.))
		if bad:gold.grey("campfire",center,35,Color(.86,.9,.92,.85))
		else:mark("campfire" if fire else "feather",center,(35 if fire else 38)+2.*(hot-down))
		text(h.carved,"Guard" if fire else "Views",center.x,y+46,15,C.QUIET*Color(.8,.8,.8) if bad else C.BONE,1,47)
		if active:accent(center.x,y+50,32,C.HONEY)
