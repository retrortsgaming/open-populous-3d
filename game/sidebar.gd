extends RefCounted

# Time-based motion follows real input, independent of simulation speed.
# Commands still run immediately. A quick tap animates through one complete
# down/up stroke, and keeping a button held leaves the mechanism depressed.
const A=preload("res://catalogue.gd")
const GateView=preload("res://net/gate_view.gd")
const PAPER=Color("ffdc7f")
const FAWN=Color("fff0b0")
const INK=Color("3b1005")
const UMBER=Color("6b3214")
const RED=Color("a51104")
const GREEN=Color("376531")
const BLUE=Color("00509b")
const RULE=Color("ae6329")
const MAGIC=[0,1,4]
# Keep the tips of the painted sigils clear of each diamond's upper edges.
const SEAL_FIT={
	"rally":.86,"shove":.92,"hornets":.92,"trance":.92,"purify":.92,"tsunami":.92,
	"skyfire":.89,"firestorm":.88,"ward":.92,"gale":.94
}
const CREW_CHIP=Rect2(133,292,83,35)
var SELECTION=Rect2(11,635,209,35)
var HEART=Rect2(12,217,206,36)
var LIGHT=Rect2(12,253,206,36)
# Where a painted rail places its chart and how far its sections move down.
var chart_box=Rect2(13,12,205,138)
var stats_drop=0
var tray_drop=0
var banner_drop=0
var close=false
var key_ink=Color("471103")
const BUTTER=Color("fff0bc")
var gold
var sigils
var opened=false
var h
var g
var art
var dt=.0
var world_instance=0
var seen_page=-1
var last_magic=0
var tab_origin=Vector2.ZERO
var tab_mark=Vector2.ZERO
var turn_time=5.
var hover=""
var held=""
var held_key=0
var touched=""
var stroke=.0
var fresh_press=false
var release_age=1.
var released=""
var refused=""
var refusal_age=5.
var updated=""
var update_age=5.
var came_back=""
var ready_age=5.
var cooling={}
var lit={}
var meters={}
var pulse={}
var monitor={}
var last_status=""
var status_age=2.
var room=149.
var enabled=false

func _init(hud):
	h=hud
	g=h.game
	gold=h.classic_gold()
	sigils=preload("res://sigils.gd").icons()
	art=preload("res://sidebar_art.gd").new(h,sigils)

func sound(stage,id=""):
	if g.mixbus and g.mixbus.has_method("sidebar"):g.mixbus.sidebar(stage,id)
func contact(id,b):
	held=id
	held_key=b
	touched=id
	stroke=1.
	fresh_press=true
	sound("press",id)
func let_go(_pos,b):
	if held=="" or held_key!=b:return
	released=held
	release_age=.0
	if touched==held:stroke=1.
	sound("release",held)
	held=""
	held_key=0
func result(id,stage):
	if stage=="deny":
		refused=id
		refusal_age=.0
	elif stage=="confirm" or stage=="armed" or stage=="cancel":
		updated=id
		update_age=.0
	sound(stage,id)
func command(id):
	if g.page_index in MAGIC:last_magic=g.page_index
	if id=="magic":
		opened=false
		if g.page_index not in MAGIC:result(id,"tab")
		return
	if id=="views":
		opened=!opened
		result(id,"tab")
		return
	if opened:opened=false
	if id.begins_with("deck"):
		if int(id[-1])!=g.page_index:result(id,"tab")
		elif g.armed!="":result(g.armed,"cancel")
		return
	if A.ACTIONS.has(id):
		var stage="armed"
		if g.armed==id:stage="cancel"
		elif g.shows(id)!="":stage="deny"
		elif A.ACTIONS[id].kind in ["train","order"]:stage="confirm"
		result(id,stage)
		return
	if id=="hero" and (g.respawn>0. or g.leader==null) or id in ["all","builders"] and h.fallen():result(id,"deny")
func tap(id):
	touched=id
	stroke=1.
	fresh_press=true
	command(id)
func shortcut(e):
	if g.state!="play" or g.photo or g.booting:return
	if e.keycode==KEY_ESCAPE:
		if g.armed!="":result(g.armed,"cancel")
		return
	if e.keycode==KEY_F2:
		tap("deck"+str(A.advance(g.page_index,g.expedition)))
	elif A.digit(e)>=0:
		var page=A.key_page(e,g.page_index)
		var row=A.items(page,g.expedition) if page>=0 else []
		var k=A.digit(e)
		if k<row.size():tap(row[k])
	elif e.keycode in [KEY_SPACE,KEY_H,KEY_F,KEY_G,KEY_J,KEY_Y,KEY_K]:
		var tag={KEY_SPACE:"home",KEY_H:"hero",KEY_F:"all",KEY_G:"oracle",KEY_J:"scout",KEY_Y:"objective",KEY_K:"builders"}[e.keycode]
		if h.button_at(tag).has_area():tap(tag)
func abort():
	h.close_paper()
	if hover!="":sound("out")
	hover=""
	touched=""
	held=""
	held_key=0
	stroke=.0
	fresh_press=false
	released=""
	# A refusal must never outlive a pause. Its clock stops with the rail.
	refused=""
	updated=""
	came_back=""
	lit.clear()
	enabled=false
func over():
	if !enabled or h.cursor.x>=h.RAIL_WIDTH:return ""
	for item in h.buttons:
		if item[1].position.x<h.RAIL_WIDTH and h.hit(item[0],item[1],h.cursor):return item[0]
	if h.population_box(g).has_point(h.cursor):return "people"
	if SELECTION.has_point(h.cursor):return "selection"
	return ""
var meters_moving=false
func prepare():
	dt=clampf(h.panel_step(),.0,.10)
	meters_moving=false
	if g.state=="menu" or g.booting:
		if world_instance or enabled:
			world_instance=0
			abort()
		return
	if !g.world:return
	var instance=g.world.get_instance_id()
	var reset=world_instance!=instance
	gold.daylight(g.climate,dt,reset)
	if reset:
		opened=false
		world_instance=instance
		abort()
		meters.clear()
		monitor.clear()
		pulse.clear()
		cooling.clear()
		came_back=""
		updated=""
		refused=""
		seen_page=-1
		last_magic=0
		last_status=""
		status_age=2.
	var live=g.state=="play" and !h.book.showing() and !g.photo
	if !live:
		opened=false
		if enabled:abort()
		return
	# Mouse-up may be delivered to another window after an Alt+Tab.
	if held!="" and !g.qa and !Input.is_mouse_button_pressed(held_key):let_go(h.cursor,held_key)
	status_age+=dt
	if !fresh_press:stroke=move_toward(stroke,.0,dt*7.4)
	fresh_press=false
	release_age+=dt
	refusal_age+=dt
	update_age+=dt
	ready_age+=dt
	turn_time+=dt
	if g.page_index in MAGIC:last_magic=g.page_index
	if g.page_index!=seen_page:
		var target=major(g.page_index).get_center()
		tab_origin=tab_mark if seen_page!=-1 else target
		turn_time=.0 if seen_page!=-1 else 1.
		seen_page=g.page_index
		cooling.clear()
	var travel=smoothstep(.0,.17,turn_time)
	tab_mark=tab_origin.lerp(major(seen_page).get_center(),travel)
	var hot=over()
	if hot!=hover:
		if hot=="" or hot in ["selection","people","map"]:sound("out")
		else:sound("hover",hot)
		hover=hot
	if hot!="":lit[hot]=lit.get(hot,.0)
	for id in lit.keys():
		var v=move_toward(lit[id],1. if id==hot else .0,dt*(12. if id==hot else 7.))
		if v<=.0:lit.erase(id)
		else:lit[id]=v
	enabled=true
# Something on the rail is still moving, so it draws on every frame.
func lively(meters=true)->bool:
	if g.page_index!=seen_page or held!="" or stroke>.0 or fresh_press or turn_time<.2 or minf(minf(refusal_age,update_age),minf(ready_age,release_age))<.5:return true
	for id in lit:
		if lit[id]<1. or id!=hover:return true
	if !g.evening and pulsing():return true
	return meters and meters_moving
# A number that just changed glows for half a second. In a battle somebody
# falls all the time, so this may skip frames like a filling bar.
func pulsing()->bool:
	for id in pulse:
		if pulse[id]!=.0:return true
	return false

func heat(id):
	return smoothstep(.0,1.,lit.get(id,.0))
func pressure(id):
	if id==held:return 1.
	return smoothstep(.13,.96,stroke) if touched==id else .0
func refused_level(id):
	return (1.-smoothstep(.04,.36,refusal_age)) if refused==id else .0
func update_level(id):
	return (1.-smoothstep(.0,.33,update_age)) if updated==id else .0
func recharge(id,timer,usable):
	if timer>.0:cooling[id]=true
	elif cooling.erase(id) and enabled and usable and turn_time>.22 and !g.testing:
		came_back=id
		ready_age=.0
		result(id,"ready")
	return 1.-smoothstep(.0,.48,ready_age) if came_back==id else .0
func watch(id,current,minimum=1.):
	var before=monitor.get(id,current)
	if absf(current-before)>=minimum:pulse[id]=signf(current-before)
	monitor[id]=current
	pulse[id]=move_toward(pulse.get(id,.0),.0,dt*1.72)
	return pulse[id]
func smooth_meter(id,want):
	var old=meters.get(id,want)
	var value=lerpf(old,want,1.-exp(-dt*13.))
	if absf(want-value)<.0015:value=want
	else:meters_moving=true
	# Keep information live at the endpoints. Small losses cannot vanish
	# behind rounding, even while the lagging indicator catches up.
	meters[id]=value
	return value
func magic_page():
	return g.page_index if g.page_index in MAGIC else last_magic
func major(page):
	if page in MAGIC:page=0
	var j=[0,2,3].find(page)
	if j<0 or (!g.expedition and j==2):return Rect2()
	var w=69. if g.expedition else 103.5
	return Rect2(12+w*j,332+tray_drop,w,33)
func page_box(page):
	# Guidance first points to Magic when the spell buttons are hidden.
	if page in MAGIC and g.page_index in MAGIC:
		return Rect2(12+MAGIC.find(page)*69,367+tray_drop,69,26)
	return major(page)
func mark(id,mid,w,tint=Color.WHITE):
	tint*=gold.paint_tint
	if sigils.has(id):
		var r=Rect2(mid-Vector2.ONE*w*.5,Vector2.ONE*w)
		h.brush.draw_texture_rect(sigils[id],r,false,tint)
	else:art.at(id,mid,w,tint)
# Show the cost on the current balance, never on a lagging damage tail.
# Both edges derive from the same price and capacity as the numeric labels.
func light_spend(w):
	if g.testing or g.armed=="" or !A.ACTIONS.has(g.armed):return Vector2i.ZERO
	if A.ACTIONS[g.armed].kind=="spell" and g.worship and g.worship.held(g.armed):return Vector2i.ZERO
	var price=g.light_cost(g.armed)
	if price<=0 or price>g.mana:return Vector2i.ZERO
	var right=clampi(roundi(g.mana*w/150.),1,w)
	var left=clampi(roundi((g.mana-price)*w/150.),0,right-1)
	return Vector2i(left,right)

func bar(id,x,y,w,height,want,c):
	want=clampf(want,.0,1.)
	var visual=smooth_meter(id,want)
	var count=clampi(roundi(w*visual),0,int(w))
	var exact=clampi(roundi(w*want),0,int(w))
	var large=height>=5
	if large:
		height+=1
		h.brush.draw_texture_rect(gold.faces.trough,Rect2(x-2,y-2,w+4,height+5),false,gold.rim_tint)
		h.rect(x-1,y-1,w+2,height+2,Color("421316"))
		h.rect(x,y,w,height,Color("6b3219"))
		h.rect(x,y,w,1,Color("37110e"))
	else:
		h.rect(x-1,y,w+2,height+2,Color(BUTTER*gold.rim_tint,.8))
		h.rect(x-1,y-1,w+2,height+2,INK)
		h.rect(x,y,w,height,Color("663127"))
	c*=gold.paint_tint
	if count>0:
		h.brush.draw_texture_rect(gold.faces.enamel,Rect2(x,y,count,height),false,c)
		h.rect(x,y,count,1,Color(Color.WHITE,.28))
		if count>exact:
			var tail=Color("ffbf80") if id=="hearth" and want<.38 else Color("ee5626")
			h.rect(x+exact,y,count-exact,height,tail*gold.paint_tint)
			if large and exact>0 and count-exact>=3:h.rect(x+exact,y,1,height,INK)
		elif large and count<w and count>1:h.rect(x+count-1,y,1,height,c.lightened(.48))
	if count<exact:h.rect(x+count,y,exact-count,height,c.lightened(.45))
	if id=="light" and g.armed!="":
		var span=light_spend(int(w))
		if span.y>span.x:
			h.brush.draw_texture_rect(gold.faces.enamel,Rect2(x+span.x,y,span.y-span.x,height),false,Color("ffde70")*gold.seal_tint)
			h.rect(x+span.x,y,span.y-span.x,1,BUTTER*gold.rim_tint)
			if span.x>0:
				h.rect(x+span.x-1,y-1,2,height+2,INK)
				h.rect(x+span.x,y,1,height,BUTTER*gold.rim_tint)
func wash(id,r,active=false):
	var hot=heat(id)
	var down=pressure(id)
	var fail=refused_level(id)
	var flash=update_level(id)
	if released==id and release_age<.24:flash=maxf(flash,.58*sin(PI*release_age/.24))
	if hot+down+fail+flash==.0 and !active:return
	var color=FAWN.lerp(Color("dc8426"),down).lerp(Color("f88048"),fail)*gold.seal_tint
	if active:color=Color("fff1a7").lerp(Color("f5b345"),down)
	var alpha=maxf(maxf(flash*.48,hot*.85),maxf(down*.88,fail*.82))
	if active:alpha=1.
	elif hover!="" and hover!=id and held!=id:alpha*=.20
	cut(r,Color(color,alpha))
	if active:h.rect(r.position.x+5,r.end.y-2,r.size.x-10,2,INK)
func cut(r,c):
	h.rect(r.position.x+2,r.position.y,r.size.x-4,2,c)
	h.rect(r.position.x,r.position.y+2,r.size.x,r.size.y-4,c)
	h.rect(r.position.x+2,r.end.y-2,r.size.x-4,2,c)
# The notched accent marks a persistent choice. Hover and press use a wash,
# so moving the pointer across another shortcut never moves the selection.
func accent(x,y,width0,tone):
	var start=x-width0*.5
	h.rect(start,y,width0,2,tone)
	h.rect(start+5,y+2,width0-10,1,Color(tone,.71))
	h.rect(x-3,y+2,6,2,tone)

func rule(y):
	h.rect(16,y,198,1,Color(RULE,.72))
	h.rect(16,y+1,198,1,Color(FAWN*gold.rim_tint,.72))
# Use the destination while the camera is in flight. A second click
# always comes back, even on the first frame after the jump.
func at_oracle():
	return g.basin and (g.focus.is_equal_approx(g.world.BASIN+Vector2(-1.,1.)) or (g.basin.active_view() and !g.focus.is_equal_approx(g.BASE)))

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
		wash(id,r.grow(-2))
		h.buttons.append([id,r])
		var mid=r.get_center().x
		if j==1 and g.respawn>0.:
			h.label(h.strong,"%ds"%ceili(g.respawn),mid,182,16,warning_ink(),1,47)
			bar("revive",mid-18,187,36,2,1.-g.respawn/14.,BLUE)
		else:
			var p=Vector2(mid,177+down*1.8-hot)
			mark(id,p,29+2.*(hot-down),Color("80503b8f") if shut else Color.WHITE)
		h.label(h.strong,["Home","Hero","Army","Basin"][j],mid,207,16,quiet_ink() if shut else INK,1,48)
		if focus:accent(mid,212,34,Color("842413")*gold.rim_tint)
# Secondary labels need darker pigments as the amber face darkens.
# The gauges keep their brighter blue and red so ownership stays distinct.
# Words painted straight on the rail. Notes on paper keep the darker inks.
func status_ink():return BUTTER
func rail_ink():return INK
func rail_quiet():return quiet_ink()
func warning_ink():
	return RED.lerp(Color("590505"),gold.shade)
func blue_ink():
	return BLUE.lerp(Color("002446"),gold.shade)
func quiet_ink():
	return UMBER.lerp(Color("3c1905"),gold.shade)
func change(id,value,threshold,base):
	var reaction=watch(id,value,threshold)
	return base.lerp(warning_ink() if reaction<0. else GREEN.lerp(Color("102808"),gold.shade),absf(reaction))
func resource(y,id,name0,value,show,tone,frac):
	var col=change(id,value,2. if id=="light" else 1.,INK)
	h.label(h.strong,name0,21,y,18,INK)
	h.label(h.strong,show,209,y,18,col,2)
	bar(id,22,y+7,187,5,frac,tone)
func counters():
	var hp=clampi(ceili(g.hp/4.8),0,100)
	resource(238,"hearth","Hearth",hp,str(hp)+"%",Color("f34d24") if hp<38 or g.home_flash>0 else Color("62c80d"),g.hp/480.)
	resource(274,"light","Light",g.mana,"Max" if g.testing else str(int(g.mana)),Color("20aefe"),g.mana/150.)
	var box=h.population_box(g)
	var limit=96 if g.testing else g.limit
	var beds=g.training.size()+int(g.respawn>0.)
	var count=str(g.player_count)
	if beds:count+="+"+str(beds)
	var col=change("people",g.player_count,1.,warning_ink() if g.player_count+beds>=limit else INK)
	wash("people",box)
	mark("all",Vector2(32,309),21)
	h.label(h.strong,count+" / "+str(limit),50 if g.expedition else 209,316,18,col,0 if g.expedition else 2,82 if g.expedition else 101)
	if g.expedition:
		h.buttons.append(["builders",CREW_CHIP])
		wash("builders",CREW_CHIP)
		var wood=g.village.wood[g.me]
		var shut=h.fallen()
		mark("timber",Vector2(152 if wood>=100 else 157,309),24,Color("80503b8f") if shut else Color.WHITE)
		h.label(h.strong,wood,209,316,18,quiet_ink() if shut else change("timber",wood,1.,INK),2,42)
	else:h.label(h.strong,"People",49,316,17,INK)

func spell_tabs():
	# Three permanent choices on the same centers as the glyph columns.
	# Inset the painted face only. The full cell stays clickable at 720p.
	for page in MAGIC:
		var id="deck"+str(page)
		var r=page_box(page)
		var active=page==g.page_index
		var hot=heat(id)
		var down=pressure(id)
		var face=r.grow(-1.)
		if active:
			cut(face,Color("471531")*gold.plum_tint)
			h.rect(face.position.x+3,face.position.y,face.size.x-6,1,Color("873643")*gold.plum_tint)
			h.rect(face.position.x+5,face.end.y-2,face.size.x-10,1,Color("ca7e31")*gold.rim_tint)
		else:
			if page!=0 and MAGIC[MAGIC.find(page)-1]!=g.page_index:
				h.rect(r.position.x,372,1,16,Color(RULE,.75))
				h.rect(r.position.x+1,372,1,16,Color(FAWN*gold.rim_tint,.74))
		if hot>0.:cut(face,Color(FAWN*gold.rim_tint,hot*(.10 if active else .47)))
		if down>0.:cut(face,Color(INK,down*(.29 if active else .14)))
		h.label(h.strong,A.LABELS[page],r.get_center().x,385+roundf(down),16,BUTTER if active else INK,1,r.size.x-5)
		h.buttons.append([id,r])

func pages():
	var magic=g.page_index in MAGIC
	var selected=0 if magic else g.page_index
	for j in ([0,2,3] if g.expedition else [0,2]):
		var r=major(j)
		var id="magic" if j==0 else "deck"+str(j)
		var title0="Magic" if j==0 else A.labels(g.expedition)[j]
		var active=j==selected
		h.slab(r,Color("702309") if active else Color("c8740b"))
		h.rect(r.position.x,r.end.y-9,r.size.x,9,Color("6e1d02") if active else Color("c7730b"))
		gold.plane("dark" if active else "tab",Rect2(r.position+Vector2(1,2),r.size-Vector2(2,2)),Color.WHITE if active else Color("fff7da"))
		h.rect(r.position.x+3,r.position.y+1,r.size.x-6,1,Color("96503a") if active else Color("fff883")*gold.rim_tint)
		if heat(id)>0.:cut(r.grow(-1),Color(FAWN*gold.rim_tint,heat(id)*(.12 if active else .34)))
		var depth=pressure(id)
		if depth>.0:
			cut(r.grow(-1),Color(Color("39120f"),depth*(.34 if active else .19)))
			h.rect(r.position.x+3,r.position.y+2,r.size.x-6,2,Color(gold.RIM,depth*.73))
		h.label(h.strong,title0,r.get_center().x,355+roundf(pressure(id)),18,BUTTER if active else INK,1,r.size.x-6)
		h.buttons.append([id,r])
	if turn_time<.17 and !tab_origin.is_equal_approx(major(g.page_index).get_center()):
		h.rect(roundf(tab_mark.x)-10,364,20,2,Color(BUTTER,1.-smoothstep(.10,.17,turn_time)))
	var items=A.items(g.page_index,g.expedition)
	if magic:spell_tabs()
	else:
		if items.size()==2:rule(497)
		elif items.size()==3:
			for y in [453,540]:rule(y)
		elif items.size()==9:
			for y in [453,540]:rule(y)
			for x in [80,149]:
				h.rect(x,375,1,243,Color(RULE,.55))
				h.rect(x+1,375,1,243,Color(BUTTER,.78))
		elif items.size()>6:
			for y in [431,496,561]:rule(y)
			h.rect(115,375,1,181 if items.size()==7 else 245,Color(RULE,.55))
			h.rect(116,375,1,181 if items.size()==7 else 245,Color(BUTTER,.78))
		else:
			for y in [453,540]:rule(y)
			h.rect(115,375,1,159 if items.size()==5 else 243,Color(RULE,.55))
			h.rect(116,375,1,159 if items.size()==5 else 243,Color(BUTTER,.78))
	for i in items.size():card(items[i],i)
func card(id,i):
	var item=A.ACTIONS[id]
	var r=h.seal_cell(i)
	var cx=r.get_center().x
	var active=g.armed==id
	if h.hit(id,r,h.cursor):h.hint=id
	h.buttons.append([id,r])
	var locked=h.lock_on(id)!=""
	var usable=!locked and g.shows(id)==""
	var timer=g.ready_time[id]
	var ready=recharge(id,timer,usable)
	var hot=heat(id)
	var down=pressure(id)
	var pane=1. if !enabled else smoothstep(.0,.132,turn_time-i*.008)
	var fail=refused_level(id)
	var col=INK if usable else Color("794425").lerp(Color("461d07"),gold.shade)
	var wide=r.size.x>80
	var cost_y=.0
	var seal_size=1.
	if !wide:
		seal_size=gold.seal_scale(down,hot,pane,ready)
		var mid=gold.diamond(r.get_center(),active,down,hot,fail,pane,ready)
		var size0=(38.5 if sigils.has(id) else 39.)*seal_size*SEAL_FIT.get(id,1.)
		var offset=Vector2(0,-6)
		if id=="skyfire":offset.x-=2.
		elif id=="firestorm":offset+=Vector2(-2,1)
		if timer>0.:
			size0*=.90
			offset.y-=.8
		var paint=mid+offset*seal_size
		var rune=id if usable or active or sigils.has(id) else "dim_"+id
		var tint=Color.WHITE if usable or active else Color("cd9b72ae")
		if locked:tint=Color("80503b8f")
		if active and !sigils.has(id):
			h.pip(mid-Vector2(0,6),6.5,Color("ffde89"))
		mark(rune,paint,size0,Color(tint,tint.a*(.46+.54*pane)))
		if active:col=BUTTER
		if item.kind=="spell" and !h.fallen():h.Worship.seal(h,id,mid,seal_size)
		cost_y=mid.y+(22. if timer>0. else 24.)*seal_size
	else:
		var short_list=r.size.y>100
		var dense=r.size.y<80
		var box=r.grow(-3)
		if active:
			h.slab(box,Color("6d2414"))
			h.slab(box.grow(-1),gold.deep)
			col=BUTTER
		else:wash(id,box)
		# The lodge peak and hall banner sit high in the source artwork.
		# Bound the lift to the free space above the icon on the dense grid.
		var offset=(down*2.-hot+2.*(1.-pane)) if short_list else (.85*down-.45*hot+.60*(1.-pane))
		var anchor=Vector2(cx,r.position.y+(39. if short_list else (15.2 if dense else 21.9))+offset)
		var size0=(52.+2.*(hot-down+ready)) if short_list else (34.5+1.3*hot-1.2*down+.8*ready)
		# Clear air between picture and name: about four points on every grid.
		if dense:size0*=.745
		if active and !sigils.has(id):h.pip(anchor,size0*.17,Color("ffe395"))
		var muted=!usable and !active
		var tint=Color("80503b8f") if locked else (Color("bd8c66b9") if muted and sigils.has(id) else Color.WHITE)
		mark("dim_"+id if muted and !sigils.has(id) else id,anchor,size0,Color(tint,tint.a*(.51+pane*.49)))
		var label_y=r.position.y+(84 if short_list else (43 if dense else 55))
		h.label(h.strong,item.title,cx,label_y,18 if short_list else (15 if dense else 16),col,1,r.size.x-9)
		cost_y=r.position.y+(105 if short_list else (61 if dense else 75))
	var lack=Color("ffbaa1") if active else RED.lerp(Color("690a04"),gold.shade)
	var told=g.mage.note(g.me) if id=="mage" and g.mage and !locked else ""
	if locked:
		h.campaign.latch(Vector2(cx,cost_y-6),INK)
	elif told!="":
		h.label(h.strong,told,cx,cost_y,14,col if told=="1 of 1" else lack,1,r.size.x-9)
	elif timer>0:
		h.label(h.strong,str(ceili(timer))+"s",cx,cost_y,13 if !wide else 15,lack,1,32 if !wide else 50)
		var fraction=clampf(1.-timer/maxf(.1,item.cool),.0,1.)
		# The old 24-point bar crossed both sloped edges. This one and
		# the icon ride the same face through hover, press and key entry.
		var half=12. if wide else 6.9*seal_size
		var y=cost_y+3.*seal_size
		h.brush.draw_rect(Rect2(cx-half,y,2.*half,2.*seal_size),Color("cc8c35")*gold.rim_tint)
		if fraction>.0:h.brush.draw_rect(Rect2(cx-half,y,2.*half*fraction,2.*seal_size),INK)
	elif wide and g.expedition and item.get("wood",0)>0:
		mark("light",Vector2(cx-36,cost_y-5),16)
		var price=g.light_cost(id)
		h.label(h.strong,price,cx-17,cost_y,14,lack if !g.testing and g.mana<price else (Color("0d5a3a") if price<item.light and !active else col),1)
		mark("timber",Vector2(cx+10,cost_y-5),16)
		h.label(h.strong,item.wood,cx+30,cost_y,14,lack if !g.testing and g.village.wood[g.me]<item.wood else col,1)
	elif item.light:
		if wide:mark("light",Vector2(cx-13,cost_y-5),16)
		h.label(h.strong,item.light,cx+7 if wide else cx,cost_y,14,lack if !g.testing and g.mana<item.light else col,1)
	else:h.label(h.strong,"Free",cx,cost_y,14,col,1)
	if item.kind=="train" and !g.training.is_empty():
		var count=0
		for job in g.training:
			if job.role==id:count+=1
		if count:
			var badge=Vector2(r.end.x-15,r.position.y+15)
			h.brush.draw_circle(badge+Vector2.DOWN,11.,gold.GLINT*gold.rim_tint,true,-1,true)
			h.brush.draw_circle(badge,10.5,gold.deep*gold.plum_tint,true,-1,true)
			h.label(h.strong,str(count),badge.x,badge.y+5,14,BUTTER,1,17)
func option(id,r,text0,size0=16,color=INK):
	wash(id,r.grow(-1))
	h.buttons.append([id,r])
	h.label(h.strong,text0,r.get_center().x,r.get_center().y+5+roundf(pressure(id)),size0,color,1,r.size.x-5)
func gates():
	for j in g.gates.size():
		var gate=g.gates[j]
		var id=gate.name.to_lower()
		var r=Rect2(12+(j%2)*103,679+floor(j/2.)*44,103,43)
		var tone=blue_ink() if gate.own>0 else (warning_ink() if gate.own<0 else INK)
		wash(id,r)
		h.buttons.append([id,r])
		h.label(h.strong,gate.name,r.get_center().x,r.position.y+22,17,tone,1)
		bar(id,r.position.x+14,r.position.y+30,r.size.x-28,3,absf(gate.v),BLUE if gate.v>=0 else RED)
func gate_marks(mark):
	# Gates stay individually accessible in the Long Tide scoreboard.
	var name=g.gates[mark].name if mark>=0 else ""
	var selected=-1
	var top=756 if g.shared else 751
	for i in g.gates.size():
		var gate=g.gates[i]
		var id=gate.name.to_lower()
		var pitch=46. if g.gates.size()<5 else (37. if g.gates.size()==5 else 186./g.gates.size())
		var r=Rect2(23+i*pitch,top,pitch,805-top)
		var c=Vector2(r.get_center().x,778)
		if r.has_point(h.cursor):name=gate.name;selected=i
		wash(id,r.grow(-1))
		h.buttons.append([id,r])
		var color=BLUE if gate.v>.01 else (RED if gate.v<-.01 else Color("8c4c26"))
		var pos=c-Vector2(0,5)
		h.gate_pip(pos,gate)
		# Match the ring on the chart. The mark identifies the current
		# objective while the center and its gauge keep showing ownership.
		if i==mark:
			h.brush.draw_arc(pos,14.,.0,TAU,32,Color(INK,.76),3.,true)
			h.brush.draw_arc(pos,14.,.0,TAU,32,BUTTER*gold.rim_tint,1.8,true)
		if gate.fight:h.marked(pos,14.,RED)
		if g.shared and gate.side>0:color=g.tribes.color(gate.row if gate.row>=0 else g.tribes.side.find(gate.side))
		bar(id,c.x-minf(14.,pitch*.5-1.),c.y+14,minf(28.,pitch-2.),3,gate.w if g.shared else absf(gate.v),color)
	var label0=name+" gate" if name!="" else "Gates"
	if selected>=0 and selected!=mark:
		label0=name+"    /    "+g.tribes.holder(g.gates[selected])
	var r=Rect2(13,679,205,44 if g.shared else 36)
	wash("objective",r.grow(-1))
	h.buttons.append(["objective",r])
	if g.shared:
		GateView.heading(h,selected,h.label,h.strong,INK,blue_ink())
		return
	h.label(h.strong,label0,115,705,20,INK,1,190)
# The story follows the party, even on chapters with no fighting at gates.
# Leave gate ownership and individual camera shortcuts in the Views drawer.
func chapter_route():
	var mission=h.campaign.mission
	var total=maxi(1,mission.phase_count())
	var index=clampi(mission.phase_index(),0,total-1)
	var box=Rect2(13,679,205,124)
	h.buttons.append(["objective",box])
	h.label(h.strong,"Mission %02d"%(g.stage_index+1),22,703,16,quiet_ink(),0,114)
	h.label(h.strong,h.stamp(g.elapsed),208,703,16,quiet_ink(),2,68)
	h.label(h.face,h.campaign.record().name,115,731,19,INK,1,190)
	var stride=minf(32.,163./maxi(1,total-1))
	var left=roundf(115.-(total-1)*stride*.5)
	var scale0=minf(1.,stride/18.)
	var color=gold.deep*gold.plum_tint
	var y=750
	var w=roundf(stride*(total-1))
	var done=roundf(stride*index)
	if w>0:
		h.rect(left,y,w,1,Color(RULE,.83))
		h.rect(left,y+1,w,1,Color(FAWN*gold.rim_tint,.73))
	if done>0:h.rect(left,y-1,done,2,color)
	for i in total:
		var p=Vector2(left+roundf(i*stride),y)
		var focus=i==index
		h.pip(p,(2.43 if focus else 1.65)*scale0,color if i<=index else quiet_ink())
		if i>=index:h.pip(p,(1.64 if focus else 1.02)*scale0,BUTTER*gold.rim_tint)
		if focus:h.pip(p,.9*scale0,blue_ink())
	var hot=heat("objective")
	var down=pressure("objective")
	var key=Rect2(23,766+roundf(down),184,32)
	cut(key,Color(quiet_ink(),.79))
	cut(key.grow(-1),FAWN.lerp(Color("de8425"),down).lerp(BUTTER,hot)*gold.seal_tint)
	var center=key.get_center()
	var mark0=Vector2(center.x-68,center.y)
	h.brush.draw_arc(mark0,6.,.0,TAU,24,color,1.35,true)
	for axis in [Vector2.LEFT,Vector2.UP,Vector2.RIGHT,Vector2.DOWN]:
		h.brush.draw_line(mark0+axis*4.,mark0+axis*9.,color,1.5,true)
	h.pip(mark0,.65,color)
	h.label(h.strong,"Find objective",center.x+11,center.y+6,16,INK,1,140)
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
		h.label(h.strong,"Hold both gates",21,748,16,INK,0,131)
		h.label(h.strong,"%ds"%ceili(g.GOAL-g.hold),209,748,18,INK,2,47)
		bar("hold",22,757,187,5,g.hold/g.GOAL,Color("c76212"))
		h.label(h.strong,"Next raid",21,794,17,quiet_ink())
		h.label(h.strong,h.stamp(maxf(0,g.next_wave-g.elapsed)),209,794,18,warning_ink() if g.next_wave-g.elapsed<12 else INK,2)
	elif g.tide:
		var tide=g.tide
		gate_marks(tide.mark if !g.shared else -1)
		if g.shared:
			standing_line()
			return
		var title0="Next wins" if tide.extra else ("Final tide" if tide.turns+1>=tide.LAST else "First to %d"%tide.GOAL)
		h.label(h.strong,str(tide.score[0]),36,739,23,blue_ink(),1,33)
		h.label(h.strong,title0,115,736,17,INK,1,112)
		h.label(h.strong,str(tide.score[1]),195,739,23,Color("b20a00").lerp(Color("590505"),gold.shade),1,33)

# People and gates of every tribe of the match.
func standing_line():GateView.table(h,h.label,h.strong,INK,quiet_ink(),INK)

func key_rows(spare):
	if spare>=76:h.orders.key_list(802.,spare)
func controls(spare):
	key_rows(spare)
	var y=835+spare
	for id in ["pause","guide"]:
		var r=Rect2(17 if id=="pause" else 172,y,43,43)
		var mid=gold.stud(r,false,pressure(id),heat(id))
		if id=="pause":
			for x in [-8,3]:
				h.rect(mid.x+x,mid.y-10,5,20,key_ink)
				h.rect(mid.x+x,mid.y+10,5,1,FAWN*gold.rim_tint)
		else:h.label(h.strong,"?",mid.x,mid.y+11,31,key_ink,1,29)
		h.buttons.append([id,r])
	for id in ["views","campfire"]:
		var fire=id=="campfire"
		var r=Rect2(116 if fire else 64,y-9,50,62)
		var active=g.armed=="campfire" if fire else opened
		var hot=heat(id)
		var down=pressure(id)
		var bad=fire and !active and A.ACTIONS.has(id) and g.shows(id)!=""
		var tint=Color("93563ed1") if bad else Color.WHITE
		var center=r.get_center()+Vector2(0,down*1.8-hot-9)
		h.buttons.append([id,r])
		if fire and r.has_point(h.cursor):h.hint=id
		wash(id,r.grow(-1.))
		mark("campfire" if fire else "feather",center,(35 if fire else 40)+2.*(hot-down),tint)
		h.label(h.strong,"Guard" if fire else "Views",center.x,y+46,15,quiet_ink() if bad else INK,1,47)
		if active:accent(center.x,y+50,34,INK)
func draw_board():
	var spare=roundf(maxf(.0,h.size.y-900.))
	gold.backing(spare)
	var start=Time.get_ticks_usec() if h.measuring_draw else 0
	h.chart(g)
	var hot=heat("map")
	if hot>.0:h.brush.draw_rect(h.mapbox.grow(1),Color(FAWN,.89*hot),false,1.)
	gold.map_lip()
	if h.measuring_draw:h.chart_us+=Time.get_ticks_usec()-start
	navigation()
	counters()
	if h.measuring_draw:start=Time.get_ticks_usec()
	pages()
	if h.measuring_draw:h.tray_us+=Time.get_ticks_usec()-start
	gold.ribbon()
	h.status(g)
	objective()
	controls(spare)
