extends Control
# One layout for drawing, tooltips, shortcuts and pointer hits.
const Worship=preload("res://worship_hud.gd")
const RAIL_WIDTH=229.
const Settlement=preload("res://village.gd")
const GateView=preload("res://net/gate_view.gd")
const A=preload("res://catalogue.gd")
const Looks=preload("res://looks.gd")
const Carve=preload("res://carve.gd")
const Marks=preload("res://field_marks.gd")
const SIGNS=preload("res://inlay.gd").RUNES
const LETTERING=preload("res://lettering.png")
const INK=Color("0c2228")
const SHADE=Color("050f17")
const WOOD=Color("62371e")
const BRASS=Color("bd874b")
const HONEY=Color("f1c676")
const PALE=Color("fff1d2")
const COOL=Color("85ccff")
const LEAF=Color("baf582") # a building may stand here, build_light.gdshaderinc
const RED=Color("ff8368")
const SOFT=Color("b1cdc4")
const INLAY=Color("1a2331")
const UMBER=Color("452a1e")
const SHELL=Color("fce3a2")
const LAZULI=Color("215387")
const DUST=Color("8f633f")
const JADE=Color("80e3c9")
const HULL=Color("102d34")
const SUN=Color("f5cf81")
const EDGES=Color("845433")
var game
var images={}
var buttons=[]
var mapbox=Rect2()
var map_discs
var map_compass=PackedVector2Array()
var version_text=""
var hint=""
var aim_frame=-1
var aim_action=""
var aim_ground=null
var aim_result=""
var cursor=Vector2.ZERO
var font
var strong
var face
var rail
# Build 45 paint. "carved" and "hand" are the serif pair, "pen" and "bold" are
# whatever the current look writes notes with.
var carve
var carved
var hand
var pen
var bold
var skinned=false
# The wood rail of the first build 45. Off: the rail is yellow, whatever the rest wears.
var wooden=false
var rail_kind=""
var mapped=false
var toast
var relief_map
var back_ms=-9999
var marks
var cached={}
var last_note=Rect2()
var paper_box=Rect2() # where the sheet last lay; last_note is cleared for every drawing
var paper_id=""
var paper_age=.0
var paper_alpha=.0
var line_bottom=0.
var metrics=[]
var chip_header=Rect2()
var chip_taken=[]         # names and bars already drawn in this frame, for the rings and tips of worship_hud.gd
var chip_oracle=Rect2()
var chip_action=Rect2()   # the button of a story beat
var chip_arrows=PackedVector3Array()   # x, resting tip and foot, see story_voice.gd
var chip_lifted={}        # names that stand over an arrow at the moment
var tip_lines=[]
var last_alert=""
var ticks={}
var atlas
var book
var stone
var campaign
var pause
var orders
var discovery
var tips
var drag_bounds=Rect2()
var drag_at=-1000
var drag_alpha=.0
var measuring_draw=false
# Everything on this node draws through "brush": the panel itself, or the
# field canvas while the marks over the island are painted.
var brush:CanvasItem=self
var field
var split=false
var age=.0
var last_tick=-1
var last_key=0
var last_cursor=Vector2.ZERO
var panel_draws=0
var panel_waits=false
var last_chosen=0
var chosen_ms=-1000
var draw_total=0
var draw_count=0
var scene_us=0
var rail_us=0
var chart_us=0
var tray_us=0
var text_us=0
var text_calls=0
func profile_reset():
	draw_total=0
	draw_count=0
	scene_us=0
	rail_us=0
	chart_us=0
	tray_us=0
	text_us=0
	text_calls=0
	measuring_draw=true
func profile_report():
	measuring_draw=false
	# Rail includes the chart and tray. Text spans every region.
	print("HUD CPU elapsed_us=",draw_total," calls=",draw_count," scene_us=",scene_us," rail_us=",rail_us," chart_us=",chart_us," tray_us=",tray_us," text_us=",text_us," text_calls=",text_calls)
	return {"elapsed_us":draw_total,"calls":draw_count,"scene_us":scene_us,"rail_us":rail_us,"chart_us":chart_us,"tray_us":tray_us,"text_us":text_us,"text_calls":text_calls}
func family(names,bold=400):
	var f=SystemFont.new()
	f.font_names=PackedStringArray(names+["Georgia","Noto Serif","DejaVu Serif","Liberation Serif"])
	f.font_weight=bold
	f.antialiasing=TextServer.FONT_ANTIALIASING_GRAY
	f.hinting=TextServer.HINTING_LIGHT
	# The carved face keeps its true letter spacing in small windows, where
	# whole-pixel steps made words run into each other.
	if names[0]=="Constantia":f.subpixel_positioning=TextServer.SUBPIXEL_POSITIONING_ONE_QUARTER
	return f
func _ready():
	process_priority=500
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	if Looks.on("hud_cache"):
		field=preload("res://hud_field.gd").new()
		field.h=self
		field.show_behind_parent=true
		field.mouse_filter=Control.MOUSE_FILTER_IGNORE
		field.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(field)
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	font=family(["Segoe UI","Verdana","Noto Sans","DejaVu Sans","Liberation Sans"])
	strong=family(["Segoe UI","Verdana","Noto Sans","DejaVu Sans","Liberation Sans"],650)
	face=family(["Cambria","Georgia","Times New Roman"],700)
	version_text=str(ProjectSettings.get_setting("application/config/version","dev"))
	carved=engraved(["Constantia","Cambria","Georgia","Noto Serif"],700)
	hand=engraved(["Constantia","Cambria","Georgia","Noto Serif"],400)
	carve=Carve.new(self)
	toast=preload("res://bulletin.gd").new(self)
	marks=Marks.new(self)
	prepare_chart()
	prepare_portraits()
	book=preload("res://fieldbook.gd").new(self)
	campaign=preload("res://campaign_book.gd").new(self)
	pause=preload("res://pause_page.gd").new(self)
	orders=preload("res://orders_strip.gd").new(self)
	discovery=preload("res://encounters.gd").new(self)
	tips=preload("res://hover_tips.gd").new(self)
	visibility_changed.connect(discovery.reset)
	visibility_changed.connect(func():
		if visible:back_ms=Time.get_ticks_msec())
	tree_exiting.connect(discovery.reset)
	dress()
# Constantia draws old-style figures by default. Timers need level, equal ones.
func engraved(names,weight):
	var f=FontVariation.new()
	f.base_font=family(names,weight)
	# The light cut sets words close. One more unit keeps them apart when small.
	if weight<600:f.spacing_space=1
	f.opentype_features={TextServerManager.get_primary_interface().name_to_tag("lnum"):1,TextServerManager.get_primary_interface().name_to_tag("tnum"):1}
	return f
var _classic
func classic_gold():
	if _classic==null:_classic=preload("res://goldwork.gd").new(self)
	return _classic
# Swap the whole look at once. Safe at any time: a rail holds no game state.
func rail_choice()->String:
	if Looks.on("panel"):
		for id in ["wood"]:
			if Looks.on("rail_"+id):return id
	return ""
func dress():
	skinned=Looks.on("panel")
	pen=hand if skinned else font
	bold=carved if skinned else strong
	rail_kind=rail_choice()
	wooden=rail_kind=="wood"
	if wooden:rail=preload("res://sidebar_carved.gd").new(self)
	else:rail=preload("res://sidebar.gd").new(self)
	toast.reset()
	mapped=Looks.on("panel_map")
	prepare_chart()
	if mapped and relief_map==null:
		relief_map=preload("res://chart.gd").new()
		add_child(relief_map)
# Map dots keep a dark rim over pale beaches and snow. Rasterize the
# six tiny concentric markers together once, avoiding per-frame triangles.
func prepare_chart():
	var sheet=Image.create_empty(224,32,false,Image.FORMAT_RGBA8)
	var dots=[
		[3.,2.4,1.67,SHADE,COOL],[3.,2.4,1.67,SHADE,RED],
		[8.,6.65,5.25,SHADE,Color("128ecc")],[8.,6.65,5.25,Color("551706"),Color("fc3c12")],
		[4.5,3.6,2.24,WOOD,PALE],
		[3.6,3.08,1.56,Color("0966a2"),Color("fff9d8")],
		[3.8,3.4,2.3,INK,Color.WHITE] # a person of any tribe, tinted while drawing
	]
	for k in dots.size():
		var marker=dots[k]
		for y in 32:
			for x in 32:
				var d=Vector2(x-15.5,y-15.5).length()*marker[0]/16.
				# Rivals are square on the new map, so colour is not the only cue.
				if mapped and k==1:d=maxf(absf(x-15.5),absf(y-15.5))*marker[0]/14.6
				var tint=marker[3].lerp(marker[4],1.-smoothstep(marker[2]-.36,marker[2]+.36,d))
				if k==5:tint=tint.lerp(SHADE,smoothstep(2.15,2.94,d))
				tint.a=1.-smoothstep(marker[1]-.43,marker[1]+.43,d)
				sheet.set_pixel(k*32+x,y,tint)
	sheet.fix_alpha_edges()
	sheet.generate_mipmaps()
	map_discs=ImageTexture.create_from_image(sheet)
	map_compass.clear()
	for j in 57:map_compass.append(Vector2.from_angle(j*TAU/56.))
# Blue and red of a free match; in a match for several tribes everybody has the
# colour of the tribe.
func tribe_ink(team,calm=false):
	if game.shared:return game.tribes.color(team)
	return COOL if team==0 or calm else RED
# The mark of a gate on the chart and the panel, in a match with others with the
# colour of its tribe.
func gate_pip(pos,gate,chart=false):
	rail.gold.gate_pip(pos,gate.own if !game.shared else 0,chart)
	if game.shared:
		pip(pos,1.75 if chart else 2.1,INK)
		pip(pos,1.35 if chart else 1.7,game.tribes.gate_ink(gate))
# The bar under a gate: the tribe that has it or whose alliance is taking it.
func gate_side_ink(gate)->Color:
	if gate.row>=0:return game.tribes.color(gate.row)
	return game.tribes.color(game.tribes.side.find(gate.side)) if gate.side>0 else SOFT
func chart_dot(p,k,tint=Color.WHITE):
	var extent=3. if k<2 else (8. if k<4 else (4.5 if k==4 else (3.6 if k==5 else 3.8)))
	brush.draw_texture_rect_region(map_discs,Rect2(p-Vector2.ONE*extent,Vector2.ONE*(extent*2.)),Rect2(k*32,0,32,32),tint)
# Every kind has a shape of its own on the small map: people are dots, a hearth is a
# house, a gate a diamond, your own Navigator a white star with a blue rim.
const ROOF=[Vector2(0.,-6.2),Vector2(6.4,-.4),Vector2(4.3,-.4),Vector2(4.3,5.),Vector2(-4.3,5.),Vector2(-4.3,-.4),Vector2(-6.4,-.4)]
func chart_house(p,tint):
	var shape=PackedVector2Array(ROOF.map(func(q):return p+q))
	brush.draw_colored_polygon(shape,tint)
	brush.draw_rect(Rect2(p+Vector2(-1.3,1.2),Vector2(2.6,3.8)),INK)
	shape.append(shape[0])
	brush.draw_polyline(shape,INK,1.8,true)
const GROW="Click a finished lodge. It gets 4 more beds"
func chart_star(p):
	var shape=PackedVector2Array()
	for i in 10:shape.append(p+Vector2.UP.rotated(i*PI/5.)*(6.6 if i%2==0 else 2.9))
	brush.draw_colored_polygon(shape,Color.WHITE)
	shape.append(shape[0])
	brush.draw_polyline(shape,Color("0b4fc4"),1.9,true)
# Sidebar art comes from its own packed sheet. Only the two lookout
# portraits use the original enamel on a dark background.
func prepare_portraits():
	for key in ["slinger","lookout"]:
		var glyph=SIGNS[key]
		var picture=Image.create_empty(36,36,false,Image.FORMAT_RGBA8)
		for pass0 in 2:
			for y in 16:
				for x in mini(16,glyph[y].length()):
					var ch=glyph[y][x]
					if ch==".":continue
					var pigment=Color("1a2131") if ch=="#" else (LAZULI if ch=="+" else Color("973617"))
					pigment=pigment.lightened(.06*(1.-y/15.))
					if pass0==0:pigment=Color("ffe5afc0")
					picture.fill_rect(Rect2i(2+x*2,2+y*2+(1-pass0),2,2),pigment)
		images[key]=ImageTexture.create_from_image(picture)
func rect(x,y,w,h,c):
	if w>0 and h>0:brush.draw_rect(Rect2(round(x),round(y),round(w),round(h)),c)
func panel(box,bright=false):
	var b=Rect2(box.position.round(),box.size.round())
	var offset=Vector2(0,4)
	slab(Rect2(b.position+offset,b.size),Color("02080991"))
	slab(b,SHADE)
	slab(b.grow(-1),BRASS if bright else EDGES)
	slab(b.grow(-2),Color("e6c286") if bright else BRASS)
	slab(b.grow(-3),INK)
	slab(b.grow(-5),HULL if bright else Color("0d232b"))
	rect(b.position.x+9,b.position.y+2,b.size.x-18,1,Color(PALE,.62))
	for side in [b.position.x+9,b.end.x-9]:
		for y in [b.position.y+9,b.end.y-9]:
			pip(Vector2(side,y),.8,DUST)
			pip(Vector2(side,y-1),.47,SHELL)
func slab(box,c):
	var p=box.position
	var w=box.size.x
	var h=box.size.y
	rect(p.x+5,p.y,w-10,2,c)
	rect(p.x+2,p.y+2,w-4,3,c)
	rect(p.x,p.y+5,w,h-10,c)
	rect(p.x+2,p.y+h-5,w-4,3,c)
	rect(p.x+5,p.y+h-2,w-10,2,c)
func pip(p,k,c):
	if !p.is_finite() or p.x < -32. or p.x>size.x+32. or p.y < -32. or p.y>size.y+32.:return
	brush.draw_colored_polygon(PackedVector2Array([p+Vector2.UP*k*3.65,p+Vector2.RIGHT*k*3.35,p+Vector2.DOWN*k*3.65,p+Vector2.LEFT*k*3.35]),c)
# Loose diamonds of a crowd in one draw. A polygon each gets its own buffers.
var gems=PackedVector2Array()
var gem_ink=PackedColorArray()
# The signs over warded, purified, rallied and hidden people, in one draw too.
var crests=preload("res://crests.gd").new()
func gem(p:Vector2,k:float,c:Color):
	if !p.is_finite() or p.x < -32. or p.x>size.x+32. or p.y < -32. or p.y>size.y+32.:return
	gems.append(p+Vector2.UP*k*3.65)
	gems.append(p+Vector2.RIGHT*k*3.35)
	gems.append(p+Vector2.DOWN*k*3.65)
	gems.append(p+Vector2.LEFT*k*3.35)
	for i in 4:gem_ink.append(c)
func spill_gems():
	if gems.is_empty():return
	var order=PackedInt32Array()
	order.resize(gems.size()/4*6)
	var at=0
	for i in range(0,gems.size(),4):
		order[at]=i
		order[at+1]=i+1
		order[at+2]=i+2
		order[at+3]=i
		order[at+4]=i+2
		order[at+5]=i+3
		at+=6
	RenderingServer.canvas_item_add_triangle_array(brush.get_canvas_item(),order,gems,gem_ink)
	gems.clear()
	gem_ink.clear()
func sun(p,k):
	for i in 8:pip((p+Vector2.from_angle(i*PI*.25)*k*5.7).round(),k*.49,BRASS)
	pip(p,k*1.35,HONEY)
	pip(p,k*.92,WOOD)
	pip(p,k*.54,PALE)
func width(f,t,sz):
	return f.get_string_size(str(t),HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x
func stamp(t):
	return "%02d:%02d"%[int(t/60.),int(t)%60]
func label(f,t,x,y,sz,c,align=0,limit=-1):
	t=str(t)
	if t=="":return
	var mark_us=Time.get_ticks_usec() if measuring_draw else 0
	var length0=width(f,t,sz)
	while limit>0 and length0>limit and sz>11:
		sz-=1
		length0=width(f,t,sz)
	var p=Vector2(x-length0*align*.5,y).round()
	brush.draw_string(f,p,t,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,c)
	if measuring_draw:
		text_us+=Time.get_ticks_usec()-mark_us
		text_calls+=1
	if game.qa and game.qa.mode in ["ui_trial","interface_trial","rally_trial","menus_trial","hover_trial"]:
		metrics.append([t,Rect2(p-Vector2(0,f.get_ascent(sz)),Vector2(length0,f.get_height(sz))),sz,limit])
func ink(t,x,y,sz=17,c=PALE,center=false):
	label(strong,t,x,y,sz,c,1 if center else 0)
func word(t,x,y,sz=18,c=PALE,center=false):
	label(font,t,x,y,sz,c,1 if center else 0)
func measured(t,r,sz,limit):
	if game.qa and game.qa.mode in ["ui_trial","interface_trial","rally_trial","menus_trial","hover_trial"]:metrics.append([t,r,sz,limit])
func meter(x,y,w,h,v,c):
	if skinned:
		marks.gauge(Rect2(x,y,w,h),v,c)
		return
	rect(x-1,y-1,w+2,h+2,SHADE)
	rect(x,y,w,h,Color("263e44"))
	var filled=roundi(w*clampf(v,.0,1.))
	if filled==0:return
	rect(x,y,filled,h,c.darkened(.14))
	rect(x,y,filled,maxi(1,floori(h*.68)),c)
	if h>=4:
		rect(x,y,filled,1,c.lightened(.37))
		rect(x+filled-1,y,1,h,c.lightened(.27))
func rule(y):
	for x in [9,104]:
		rect(x,y,87,1,Color("83633c"))
		rect(x,y+1,87,1,SHADE)
	pip(Vector2(100,y),.78,HONEY)
func ridge(r,active,hover):
	if skinned:
		carve.button(r.grow(-1.),{"face":"btn_slate","hot":1. if hover else .0,"off":.0 if active or hover else .7})
		return
	var edge=JADE if active else (HONEY if hover else Color("496259"))
	rect(r.position.x,r.position.y,r.size.x,r.size.y,SHADE)
	brush.draw_rect(r.grow(-1),edge)
	brush.draw_rect(r.grow(-2),Color("275555") if active else (Color("22434a") if hover else HULL))
	rect(r.position.x+2,r.position.y+2,r.size.x-4,1,Color(edge,.39))
	if active:rect(r.position.x+6,r.end.y-3,r.size.x-12,2,JADE)
func button(id,r,t,active=false):
	var hot=book.hot(id,r)
	buttons.append([id,r])
	if active:
		brush.draw_rect(r,WOOD)
		brush.draw_rect(r.grow(-1),SHELL)
		brush.draw_rect(r.grow(-3),SHELL if hot else HONEY)
		rect(r.position.x+3,r.end.y-4,r.size.x-6,2,BRASS)
		for side in [-1,1]:pip(r.get_center()+Vector2(side*(r.size.x*.5-21),0),1.2,DUST)
	else:ridge(r,false,hot)
	label(strong,t,r.get_center().x,r.get_center().y+6,18,INK if active else (HONEY if hot else PALE),1,r.size.x-14)
func button_at(id):
	for item in buttons:
		if item[0]==id:return item[1]
	return Rect2()
func relief(r,down=false,lit=false):
	if skinned:
		carve.button(r.grow(-1.),{"hot":1. if lit else .0,"down":.6 if down else .0},true)
		return
	var p=r.position
	var z=r.size
	brush.draw_rect(r,Color("432f20"))
	brush.draw_rect(r.grow(-1),Color("fff2cb") if lit else SHELL)
	brush.draw_rect(r.grow(-2),Color("62afad") if down else (Color("fbe3ab") if lit else Color("dfb466")))
	rect(p.x+1,r.end.y-3,z.x-2,2,Color("ac6c36"))
func tab_cell(page):
	return rail.page_box(page)
func seal_cell(i):
	var ids=A.items(game.page_index,game.expedition)
	var top=rail.tray_drop
	var tight=int(rail.close)
	if ids.size()==2:return Rect2(12,top+368+i*130,206,128)
	if ids.size()==3:return Rect2(12,top+368-tight+i*(87-tight*2),206,86-tight*2)
	if game.page_index in [2,3]:
		if ids.size()==5 and i==4:return Rect2(64,top+542-tight*2,103,86-tight)
		if ids.size()==7 and i==6:return Rect2(64,top+368-tight+3*(65-tight*3),103,65-tight*3)
		if ids.size()==9:return Rect2(12+(i%3)*69,top+368-tight+int(i/3)*(87-tight*2),68,86-tight*2)
		if ids.size()>6:return Rect2(12+(i%2)*103,top+368-tight+int(i/2)*(65-tight*3),103,65-tight*3)
		return Rect2(12+(i%2)*103,top+368-tight+int(i/2)*(87-tight*2),103,86-tight*2)
	var x=12+(i%3)*69
	var y=top+394+int(i/3)*75.5
	if ids.size()==6:y+=37.75
	elif i>=6 and ids.size()==8:x+=34.5
	elif i==6 and ids.size()==7:x+=69
	return Rect2(x,y,69,75)
func diamond_cell(id,r):
	return r.position.x<RAIL_WIDTH and r.size==Vector2(69,75) and A.ACTIONS.has(id)
func hit(id,r,s):
	if !r.has_point(s):return false
	if !diamond_cell(id,r):return true
	# A narrow tolerance around the polished rim keeps 720p aiming forgiving.
	var d=(s-r.get_center()).abs()
	return d.x/35.+d.y/37.5<=1.126
func command_outline(id,r):
	if !diamond_cell(id,r):return PackedVector2Array([r.position,Vector2(r.end.x,r.position.y),r.end,Vector2(r.position.x,r.end.y),r.position])
	var points=PackedVector2Array()
	for i in 4:
		var tip=r.get_center()+[Vector2(30,0),Vector2(0,32),Vector2(-30,0),Vector2(0,-32)][i]
		for step in 5:points.append(tip+Vector2.from_angle(PI*(i*.5-.25+step*.125))*5.)
	points.append(points[0])
	return points
func chart(g):
	mapbox=rail.chart_box
	if rail.gold.has_method("map_frame"):rail.gold.map_frame(mapbox)
	elif !wooden:
		brush.draw_rect(mapbox.grow(3),Color("ffda5d")*rail.gold.rim_tint)
		brush.draw_rect(mapbox.grow(2),Color("f9ba26")*rail.gold.rim_tint)
		brush.draw_rect(mapbox.grow(1),Color("c2780d")*rail.gold.rim_tint)
	if mapped:
		relief_map.follow(g.world)
		brush.draw_texture_rect(relief_map.get_texture(),mapbox,false,rail.gold.map_tint)
	else:brush.draw_texture_rect(g.world.map_tex,mapbox,false,rail.gold.map_tint)
	var scale0=mapbox.size/g.world.view
	var c=mapbox.get_center()
	orders.chart(c,scale0)
	# Selected people keep their blue ring with an ivory center. The home,
	# gate and navigator marks remain on top at crowded landing points.
	var selected={}
	for u in g.chosen:selected[u.id]=true
	var marks0={}
	var dots=[]
	var frame=mapbox.grow(-2.)
	for u in g.units:
		if u.ship:continue
		var m=(c+u.p*scale0).round()
		if !frame.has_point(m):continue
		var mark=5 if selected.has(u.id) else int(u.team!=game.me and !u.untouchable)
		if game.shared:mark=5 if mark==5 else 10+u.team
		if marks0.has(m) and (mark!=5 or marks0[m]==5):continue
		marks0[m]=mark
		# Chosen people lie on top of the others.
		if mark>=10:chart_dot(m,6,game.tribes.color(mark-10))
		elif game.shared:dots.append(m)
		else:chart_dot(m,mark)
	spill_gems()
	for m in dots:chart_dot(m,5)
	if g.fleet:
		for o in g.fleet.items:
			var m=(c+o.p*scale0).round()
			if mapbox.has_point(m):
				pip(m,1.25,INK)
				pip(m,.85,g.tribes.color(o.team) if g.shared else (SHELL if !o.team else RED))
	for gate in g.gates:
		var pos=(c+gate.p*scale0).round()
		gate_pip(pos,gate,true)
		if gate.fight:
			if mapped:alarm_ring(pos)
			else:brush.draw_arc(pos,8.,0,TAU,36,PALE,1.,true)
		if !campaign.mission and campaign.on_gate(gate):
			brush.draw_arc(pos,10.5,0.,TAU,32,Color(SHELL,.89),1.25,true)
	orders.watch_map(c,scale0)
	orders.camps(c,scale0)
	Worship.chart(self,c,scale0)
	discovery.scout_chart(c,scale0)
	if g.shared:hearths(g,c,scale0,mapped)
	for p in ([g.BASE,g.RED] if !g.shared else []):
		var pos=(c+p*scale0).round()
		chart_house(pos,COOL if p==g.BASE else RED)
		if mapped and p==g.BASE and g.home_flash>0:alarm_ring(pos)
	if g.respawn<=0. and g.leader!=null:
		var hp0=(c+g.leader.p*scale0).round()
		# The navigator stands beside the home mark, never on top of it.
		if mapped:
			var gap=hp0-(c+g.tribes.list[g.me].home*scale0).round()
			if gap.length_squared()<56.:hp0+=(gap.normalized() if gap.length_squared()>1. else Vector2(.7,-.7))*(8.-gap.length())
		if mapbox.has_point(hp0):
			chart_star(hp0)
	for ford in g.active_crossings:
		if g.world.altitude(ford)<0:brush.draw_arc(c+ford*scale0,4.7,0,TAU,20,HONEY,1.3,true)
	var pt=c+g.centre*scale0
	if mapped and mapbox.has_point(pt):view_wedge(g,pt)
	elif mapbox.has_point(pt):
		var rad=minf(42.,g.distance*.84)
		var rim=Color(PALE,.78)
		if mapbox.grow(-rad).has_point(pt):
			brush.draw_arc(pt,rad,.0,TAU,57,rim,1.27,true)
		else:
			var arc=PackedVector2Array()
			for along in map_compass:
				var p=pt+along*rad
				if mapbox.has_point(p):arc.append(p)
				elif !arc.is_empty():
					if arc.size()>1:brush.draw_polyline(arc,rim,1.27,true)
					arc.clear()
			if arc.size()>1:brush.draw_polyline(arc,rim,1.27,true)
		var dir=Vector2.UP.rotated(-g.yaw)
		var top=pt+rad*dir
		if mapbox.grow(-6).has_point(top):brush.draw_colored_polygon(PackedVector2Array([top+dir*6,top+dir.orthogonal()*4,top-dir.orthogonal()*4]),PALE)
	# Finish the minimap with the objective ring so neither a camp nor
	# the camera circle can hide the intended destination.
	campaign.chart(c,scale0)
	if g.state=="play" and orders.producing():g.rally.chart(self)
	buttons.append(["map",mapbox])
func alarm_ring(pos):
	var t=fmod(Time.get_ticks_msec()*.001,1.15)/1.15
	brush.draw_arc(pos,7.+7.*t,0,TAU,28,Color(Carve.EMBER,1.-t),2.,true)
# What the camera sees, as a soft wedge opening away from the eye.
func view_wedge(g,pt):
	var frame=mapbox.grow(-1.)
	var far=clampf(g.distance*.95,13.,44.)
	var dir=Vector2.UP.rotated(-g.yaw)
	var side=dir.orthogonal()
	var eye=pt-dir*far*.42
	var shape=PackedVector2Array([eye-side*far*.20,eye+side*far*.20])
	for j in 7:
		var k=1.-j/3.
		shape.append(eye+dir*far*(1.08-.10*k*k)+side*far*.62*k)
	# Whichever winding the turn gives, the near edge joins the far arc cleanly.
	if (shape[1]-shape[0]).dot(shape[2]-shape[-1])<0.:
		var swap0=shape[0]
		shape[0]=shape[1]
		shape[1]=swap0
	var box=PackedVector2Array([frame.position,Vector2(frame.end.x,frame.position.y),frame.end,Vector2(frame.position.x,frame.end.y)])
	for cut in Geometry2D.intersect_polygons(shape,box):
		if cut.size()<3:continue
		brush.draw_colored_polygon(cut,Color(1.,.95,.80,.11))
		cut.append(cut[0])
		brush.draw_polyline(cut,Color(SHADE,.62),2.6,true)
		brush.draw_polyline(cut,Color(1.,.95,.82,.86),1.2,true)
func army_selected(g):
	if g.chosen.is_empty():return false
	for u in g.chosen:
		if u.team!=game.me or u.ship or u.get("garrison",0) or u.get("reserved_watch",0) or u.role in ["hand","echo","turncoat"]:return false
	var count=0
	for u in g.units:
		if u.team==game.me and !u.ship and !u.get("garrison",0) and !u.get("reserved_watch",0) and u.role not in ["hand","echo","turncoat"]:
			count+=1
			if count>g.chosen.size():return false
	return count==g.chosen.size()

func population_box(g):
	return Rect2(13,292+rail.stats_drop,119 if g.expedition else 204,35)
# This player only watches: every order on the panel is shut and says why.
func fallen()->bool:return game.shared and !game.tribes.alive(game.me)
func lock_on(id)->String:
	var why=campaign.restriction(id)
	return game.tribes.BEATEN if why=="" and fallen() else why
func side_button(id,r,text0,key=""):
	var hot=r.has_point(cursor)
	if skinned:
		var glow=carve.ease_to("side_"+id,1. if hot else .0,14.)
		carve.button(r.grow(-1.),{"face":"btn_slate","hot":glow})
		buttons.append([id,r])
		var mid=r.get_center()
		var x0=mid.x
		if key!="":
			var kw=carve.key_width(key)
			carve.key(Vector2(r.position.x+7.+kw*.5,mid.y),key)
			x0=mid.x+kw*.5
		label(carved,text0,x0,mid.y+5,15,Carve.BONE.lerp(Color.WHITE,glow),1,r.size.x-(14.+carve.key_width(key) if key!="" else 12.))
		return
	ridge(r,false,hot)
	buttons.append([id,r])
	var a=r.get_center()
	if key!="":
		label(strong,key,r.position.x+14,a.y+5,13,HONEY,1)
		label(strong,text0,a.x+9,a.y+5,15,PALE if !hot else SHELL,1,r.size.x-26)
	else:label(strong,text0,a.x,a.y+5,16,PALE if !hot else HONEY,1,r.size.x-8)
# The building that was clicked, in the words of the hint under the pointer.
func site_words(site)->String:
	var words="Hearth" if site.kind=="hearth" else A.ACTIONS[site.kind].title
	if site.has("outpost"):words="Outpost"
	if site.team!=game.me:return game.tribes.called(site.team)+" "+words.to_lower()+(", ally" if game.shared and game.tribes.friend(site.team) else "")
	if site.state=="upgrading":words+="    /    Expanding"
	elif site.state=="building":words+="    /    Building"
	return words
func status(g):
	var status0=str(g.chosen.size())+" selected"
	if g.chosen.is_empty():
		status0="No selection"
		if g.village and g.village.selected:
			var site=g.village.registry.get(g.village.selected)
			if site and site.state!="ruin":
				status0=site_words(site)
	if g.chosen.size()>1 and g.chosen[0].role=="hand" and g.chosen.all(func(u):return u.role=="hand"):
		status0="%d builders"%g.chosen.size()
	if g.chosen.size()==1:
		var unit=g.chosen[0]
		status0="Navigator" if unit.hero else A.ACTIONS.get(unit.role,{}).get("title",unit.role.capitalize())
		if unit.role=="hand" and g.village:status0+=" / "+g.village.task_name(unit)
		if unit.role=="turncoat" and g.covert:status0+=" / "+g.covert.state_name(unit)
	if g.get("waypoints") and !g.chosen.is_empty():
		var badge=g.waypoints.badge(g.chosen[0])
		if badge!="":status0=badge+"    /    "+str(g.chosen.size())+" selected"
	var flock=g.fleet.picked() if g.fleet else []
	if flock.size()+g.chosen.size()>1 and !flock.is_empty():
		var flying=flock.filter(func(c):return c.air).size()
		if g.chosen.is_empty() and flying in [0,flock.size()]:status0="%d %s"%[flock.size(),"balloons" if flying else "skiffs"]
		else:status0="%d selected"%(flock.size()+g.chosen.size())
	if orders.producing():status0=g.rally.label()
	var outpost=orders.focused_post()
	if outpost:status0="Outpost" if outpost.has("outpost") else "Lookout"
	if discovery.scouting():status0="Battle scout"
	if g.armed!="" and g.chosen.is_empty():status0=A.ACTIONS[g.armed].title
	elif flock.size()==1 and g.chosen.is_empty():
		var c=g.fleet.selected()
		if c:status0=("Balloon" if c.air else "Skiff")+"   "+str(c.passengers.size())+" aboard"
		if c and c.air:status0="Balloon   "+("empty" if c.passengers.is_empty() else g.fleet.manifest(c).trim_suffix(" aboard"))
	# The training tab owns the banner while work is in progress. On the other
	# pages it stays a selection summary. Both show a progress strip on Train.
	if !g.training.is_empty():
		var tab_id=3 if g.expedition else 2
		var tab=tab_cell(tab_id)
		var job=g.training[0]
		var info=A.ACTIONS[job.role]
		var progress=clampf(1.-job.left/maxf(.25,info.duration),0.,1.)
		var w=tab.size.x-14
		if wooden:rail.bar("queue",tab.position.x+8,tab.position.y+27,w-2,2,progress,Carve.LEAF)
		else:rect(tab.position.x+6,tab.position.y+28,w+2,4,Color("4e180e"))
		if progress>0. and !wooden:
			brush.draw_texture_rect(rail.gold.faces.enamel,Rect2(tab.position.x+7,tab.position.y+29,w*progress,3),false,Color("b7e967")*rail.gold.paint_tint)
		if g.page_index==tab_id:
			status0=training_summary()
	if wooden:rail.text(carved,status0,115,658,17,Color("fff0cf"),1,170)
	else:label(strong,status0,115,659+rail.banner_drop,18,rail.status_ink(),1,189)

func training_summary():
	if game.training.is_empty():return ""
	var job=game.training[0]
	var title0=A.ACTIONS[job.role].title
	var left=str(ceili(maxf(.0,job.left)/game.tribes.pace(game.me)))+"s"
	var more="    +%d"%(game.training.size()-1) if game.training.size()>1 else ""
	return title0+"    "+left+more
func sidebar():
	var g=game
	if skinned and !wooden:carve.daylight(game.climate,rail.dt,false)
	rail.draw_board()
	if g.state!="play":return
	if g.mixbus.muted:word("Muted",250,198,16,PALE)
	if g.testing:
		if skinned:strip(Rect2(243,61,188,34))
		else:slab(Rect2(243,61,188,34),INK)
		label(strong,"Test mode    Alt + P",337,84,16,HONEY,1,168)
		var all_on=g.get("free_play")==true
		button("unlock_all",Rect2(435,61,155,34),"Unlocked" if all_on else "Unlock all",all_on)
		for i in 6:
			var tile=Rect2(243+(i%3)*116,100+int(i/3)*36,114,34)
			relief(tile,g.armed==A.LAB[i],tile.has_point(cursor))
			var name0=A.ACTIONS[A.LAB[i]].title
			if A.LAB[i]=="tower":name0+=" %d/%d"%[Settlement.standing_lookouts(g,0),Settlement.LOOKOUT_LIMIT]
			label(strong,"F"+str(4+i)+"  "+name0,tile.get_center().x,tile.position.y+22,15,INK,1,105)
			buttons.append([A.LAB[i],tile])
	var stamp0=g.climate.label
	if g.climate.state.w>.61:
		var falls="Snowfall" if g.climate.state.z>.5 else "Rain"
		# In a match the hour stays on the chip, whatever falls.
		if g.climate.hour()==null:stamp0=falls
		elif stamp0!="Snowy night":stamp0+=", "+falls.to_lower()
	if g.climate.erupt>.69 and g.centre.distance_to(g.world.VENT)<20.:stamp0="Eruption"
	var w0=ceilf(width(carved,stamp0,15)+74.) if skinned else maxf(112.,ceilf(width(strong,stamp0,15)+52.))
	var x=size.x-w0-22
	var r=Rect2(x,15,w0,31)
	buttons.append(["sky",r])
	field_strip(r,r.has_point(cursor))
	if skinned:
		var sky0="moon" if g.climate.state.x>.6 else ("snow" if g.climate.state.z>.5 else ("rain" if g.climate.state.w>.61 else "sun"))
		carve.key(Vector2(x+17,31),"N")
		carve.icon(sky0,Vector2(x+43,30.5),19)
		label(carved,stamp0,x+58,36,15,Carve.BONE)
		return
	label(strong,"N",x+17,36,13,Color("efbf62"),1)
	rect(x+31,22,1,17,Color(BRASS,.81))
	label(strong,stamp0,x+40,36,15,PALE)
# Dark strips over the island: slate with a gold hairline, or build 44 navy.
func strip(r,alpha=.94):
	if skinned:Carve.sheet(brush,r,"slate",0,Color(1,1,1,minf(1.,alpha+.04)))
	else:slab(r,Color(SHADE,alpha))
func field_strip(r,hot):
	if skinned:
		Carve.sheet(brush,r,"slate",0,Color(1.22,1.2,1.16) if hot else Color.WHITE)
		return
	slab(r,Color(Color("081320"),.96 if hot else .86))
	rect(r.position.x+6,r.position.y,r.size.x-12,1,Color(Color("324157"),.38))
	rect(r.position.x+5,r.end.y-1,r.size.x-10,1,Color(Color("090d1b"),.6))
func guide():
	if game.state=="play":game.pause_game()
	book.open("guide")
func menu_key(e):
	if game.photo and game.state in ["won","lost"]:return e.keycode not in [KEY_M,KEY_F3,KEY_F10,KEY_ESCAPE]
	if stone.key(e):return true
	# The first Enter may skip the fly-in. Only an already visible and
	# enabled next chapter accepts a second press as a default action.
	if game.state=="won" and !game.photo and !game.booting and !book.showing() and book.menu_focus=="" and e.keycode in [KEY_ENTER,KEY_KP_ENTER] and !e.ctrl_pressed and !e.alt_pressed and !e.meta_pressed:
		var next=button_at("mission_next")
		if self_modulate.a>=.999 and game.ending_alpha()>=.999 and next.has_area():
			press(next.get_center(),MOUSE_BUTTON_LEFT)
		return true
	if game.state in ["menu","pause","play"] and (e.keycode==KEY_SLASH or e.unicode==63):
		if book.showing():book.leave()
		else:guide()
		return true
	if game.state=="menu" and !game.booting and !book.showing() and e.keycode==KEY_C and !e.ctrl_pressed and !e.alt_pressed and !e.meta_pressed and campaign.available():
		campaign.click_sound()
		campaign.open()
		return true
	if book.command(e):return true
	rail.shortcut(e)
	return false
# A pitched camera projects a roof against ground several steps behind
# the lodge. Test the visible body first, after unit selection has failed.
func pick_site(mouse,ground):
	var g=game
	if !g.village:return null
	var found=g.village.nearby(ground,-1,.64) if ground!=null else null
	if g.distance>=54:return found
	var best=1.
	for s in g.village.sites:
		if s.state=="ruin" or !g.visible_at(s.p):continue
		if ground!=null and s.p.distance_squared_to(ground)>289.:continue
		var height=1.44
		if s.kind=="lookout":height=3.36
		elif s.kind in ["hall","hearth"]:height=2.24
		if s.state=="building":height*=lerpf(.28,1.,s.progress/maxf(.25,s.duration))
		var roof=g.world.spot(s.p,height)
		var upper=g.cam.unproject_position(roof)
		var lower=g.position2(s.p,.09)
		var radius=upper.distance_to(g.cam.unproject_position(roof+g.cam.basis.x*s.r*.76))
		var mid=Geometry2D.get_closest_point_to_segment(mouse,lower,upper)
		var ratio=mid.distance_to(mouse)/maxf(5.,radius)
		if ratio<best:
			var view=g.village.visuals.get(s.id)
			if view and obstructed(view.node,.8):continue
			found=s
			best=ratio
	return found

# Check before choose_box clears the existing selection, only for a plain click.
func offer_settler(screen,command=false):
	return discovery and discovery.offer(screen,command)
func recruit_point(screen,ground):
	return discovery.aim(screen,ground) if discovery else ground
# A projected roof may sit against terrain several steps behind it.
func project_point(screen,ground):
	var g=game
	if !g.village or screen.x<RAIL_WIDTH or g.distance>=54.:return ground
	var expanding=g.armed=="upgrade"
	if !expanding:
		if g.armed!="" or !g.chosen.any(func(u):return u.role=="hand" and u.team==game.me and !u.ship):return ground
		if ground!=null:
			for gate in g.gates:
				if ground.distance_squared_to(gate.p)<=7.29:return ground
	var s=pick_site(screen,ground)
	if s==null or s.team!=game.me or s.state=="ruin":
		if expanding or s!=null:return ground
		var lot=pick_tree(screen,ground)
		return lot.p if lot else ground
	if expanding:return s.p if s.kind=="lodge" else ground
	if s.state in ["upgrading","building"] or g.village.health(s)<s.max-.1:return s.p
	return ground

# The tree under the pointer, its trunk or its crown: the ground behind it can lie
# several steps further on. Only while nobody but builders is selected.
func pick_tree(screen,ground):
	var g=game
	if g.chosen.any(func(u):return u.role!="hand"):return null
	var found=null
	var best=1.
	for lot in g.village.groves:
		if lot.stock<=0 or ground!=null and lot.p.distance_squared_to(ground)>196. or !g.visible_at(lot.p):continue
		var prop=g.world.props[lot.i]
		if prop.get("cleared",false):continue
		var top=g.world.spot(lot.p,prop.size*1.05)
		if g.cam.is_position_behind(top):continue
		var upper=g.cam.unproject_position(top)
		if absf(upper.x-screen.x)>220.:continue
		var lower=g.position2(lot.p,.05)
		var wide=upper.distance_to(g.cam.unproject_position(top+g.cam.basis.x*prop.size*.30))
		var ratio=Geometry2D.get_closest_point_to_segment(screen,lower,upper).distance_to(screen)/maxf(7.,wide)
		if ratio<best:
			best=ratio
			found=lot
	return found

# The maps of a shared match name their gates themselves.
func named_gate(id):
	if game.shared:
		for gate in game.gates:
			if gate.name.to_lower()==id:return gate
	return null
func release_button(s,b):
	if b==MOUSE_BUTTON_LEFT and stone.prefs.visible:stone.prefs.release(s);return
	rail.let_go(s,b)
func press(s,b,shift=null,ctrl=null,alt=null):
	if b in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:book.reset_menu()
	if book.showing():
		if book.page=="settings":stone.prefs.click(s,b)
		else:book.respond(s,b)
		return true
	var g=game
	if b==MOUSE_BUTTON_LEFT and g.state=="play" and g.armed=="" and toast and toast.press(s):return true
	if g.state=="play" and b==MOUSE_BUTTON_RIGHT and g.armed!="":
		rail.result(g.armed,"cancel")
		if g.get("journal_hook"):g.trace_intent("cancel")
		g.cancel_target()
		return true
	if b!=MOUSE_BUTTON_LEFT and s.x>=RAIL_WIDTH and g.state=="play":
		if orders.context.has_point(s):return true
		for pair in buttons:
			if hit(pair[0],pair[1],s):return true
	if b==MOUSE_BUTTON_RIGHT:
		if g.state=="play" and mapbox.has_point(s):
			rail.contact("map",b)
			var p=(s-mapbox.get_center())/mapbox.size*g.world.view
			var camp=discovery.map_camp(s)
			if !discovery.scouting():
				var exact=campaign.target
				if exact!=null and !g.chosen.is_empty() and !orders.producing() and p.distance_squared_to(exact)<12.25:
					# Clicking the marked destination beside a gate must not
					# silently route the group to the gate instead.
					p=exact
					if camp and camp.p.distance_squared_to(exact)>9.:camp=null
				else:
					for gate in g.gates:
						if p.distance_to(gate.p)<5.4:p=gate.p
					var stone=g.worship.vigils.near(p,2.4) if g.worship else null
					if stone:p=stone.p
			orders.to_chart(p,shift,ctrl,alt,camp)
			return true
		if g.state=="play":
			var deck0=A.items(g.page_index,g.expedition)
			for i in deck0.size():
				if !hit(deck0[i],seal_cell(i),s):continue
				var id=deck0[i]
				if fallen():
					rail.contact(id,b)
					rail.result(id,"deny")
					g.reject(g.tribes.BEATEN)
				elif A.ACTIONS[id].kind=="train":
					rail.contact(id,b)
					rail.result(id,"cancel" if g.training.any(func(job):return job.role==id) else "deny")
					g.refund(id)
				elif A.ACTIONS[id].kind=="spell" and g.worship and g.worship.Rules.on("stores") and g.worship.stores.KEEP.has(id):
					rail.contact(id,b)
					if !g.orders.hold("pour",null,id):
						g.trace_intent("pour",null,id)
						g.worship.stores.toggle(id)
				else:g.cancel_target()
				return true
		return s.x<RAIL_WIDTH
	if b!=MOUSE_BUTTON_LEFT:return s.x<RAIL_WIDTH
	for item in buttons:
		if !hit(item[0],item[1],s):continue
		var id=item[0]
		var side=g.state=="play" and item[1].position.x<RAIL_WIDTH
		if side:
			rail.contact(id,b)
			rail.command(id)
		if g.state=="play" and id in ["hero","all","builders"] and fallen():
			g.reject(g.tribes.BEATEN)
			return true
		if g.state=="play" and A.ACTIONS.has(id):g.arm(id);return true
		if g.state=="play" and id.begins_with("deck"):g.deck(int(id[-1]));return true
		var campaign_sound=campaign.active() and id in ["objective_top","objective","mission_next","replay"]
		if !side and id not in ["unlock_all","train_rally","clear_rally"] and !campaign_sound:g.mixbus.fx("click",.4)
		orders.leave_out=Input.is_key_pressed(KEY_SHIFT) if shift==null else shift
		if g.state=="play" and orders.action(id):return true
		if g.state=="pause" and id=="save":
			if g.archive and g.archive.can_save():g.archive.save()
			return true
		if g.state=="pause" and id in ["menu","play","replay","exit"]:
			if !book.protect(id):book.depart(id)
			return true
		if g.state=="pause" and pause.action(id):return true
		if campaign.action(id):return true
		var gate=named_gate(id)
		if gate:
			g.tracking=false
			g.focus=gate.p
			g.zoom=21.
			return true
		match id:
			"settings","archive":book.open(id)
			"guide":guide()
			"builders":g.builders()
			"oracle":
				if rail.at_oracle():g.go_home()
				else:g.watch_basin()
			"basin":g.watch_basin()
			"scout":g.watch_scout()
			"play":
				if g.state=="menu":g.expedition=false
				g.begin()
			"long":g.expedition=true;g.begin()
			"replay":g.repeat_seed=true;g.begin()
			"objective","tide":
				if g.tide:g.tide.visit()
			"crown","reach":
				g.tracking=false
				g.focus=g.gates[2 if id=="crown" else 3].p
				g.zoom=21.
			"together":g.lobby.open()
			"exit":g.close_game()
			"find":g.pick_dir()
			"menu":g.return_to_title()
			"pause":g.pause_game()
			"views":pass
			"magic":
				if g.page_index not in rail.MAGIC:g.deck(rail.magic_page())
			"sky":g.climate.cycle()
			"all":g.select_army()
			"hero":
				if g.respawn>0. or g.leader==null:return true
				if orders.producing():g.rally.blur()
				if discovery.scouting():g.scout.deselect()
				if g.combat:g.combat.watch.focused=0
				if g.village:g.village.selected=0
				if g.leader.ship and g.fleet:g.fleet.select(g.fleet.get_craft(g.leader.ship))
				else:
					if g.fleet:g.fleet.deselect()
					g.chosen=[g.leader]
					g.mixbus.pick("leader")
				g.tracking=false
				g.focus=g.leader.p
				g.zoom=minf(22.,g.zoom)
			"home":g.go_home()
			"west":g.tracking=false;g.focus=g.GATES[0];g.zoom=21.
			"east":g.tracking=false;g.focus=g.GATES[1];g.zoom=21.
			"map":
				g.tracking=false
				var camp=discovery.map_camp(s)
				g.focus=camp.p if camp else (s-mapbox.get_center())/mapbox.size*g.world.view
				g.zoom=19. if camp else 24.
		return true
	return g.state!="play" or s.x<RAIL_WIDTH or orders.context.has_point(s)
# Terrain, tooltip and software cursor share one reason for this render frame.
# Actual casts always revalidate through game.reason on the input event.
func aim_status():
	var frame=Engine.get_process_frames()
	if aim_frame!=frame or aim_action!=game.armed or aim_ground!=game.pointed:
		aim_frame=frame
		aim_action=game.armed
		aim_ground=game.pointed
		aim_result=game.reason(aim_ground,aim_action)
		if game.later.soon(aim_action,aim_result):aim_result=""
		if aim_result!="" and game.marks:aim_result=game.marks.glow.hint(aim_ground,aim_result)
	return aim_result

# Called once a frame. Marks move with the camera, so they always redraw.
# The panels redraw at once when touched, else about twenty times a second
# and rather on a frame that carries no simulation tick.
# The choice falls at the very end of the frame's scripts, so whatever a click
# or a rule changed in this frame is already in this frame's picture.
var due=-1.
var panel_rows=0
# Time since the panels last drew, so their motion keeps its real speed.
var since=-1.
func panel_step()->float:
	var out=since if since>=.0 else get_process_delta_time()
	since=-1.
	return out

func refresh(dt:float):
	due=maxf(due,.0)+dt

func _process(_dt):
	if due<.0:return
	var dt=due
	due=-1.
	settle(dt)

func settle(dt:float):
	var g=game
	if !field or !is_instance_valid(g) or g.state!="play" or g.constructing or g.armed!="" or book.showing() or g.photo:
		if split:
			split=false
			field.visible=false
		since=dt
		queue_redraw()
		return
	if !split:
		split=true
		field.visible=true
		age=1.
	age+=dt
	var calm=g.tick_count==last_tick and !(g.world.meadow and g.world.meadow.wrote==Engine.get_process_frames())
	last_tick=g.tick_count
	# "Land" turns quiet in the same frame as the craft takes the order.
	var vessel=g.fleet.selected() if g.fleet else null
	var now=hash([g.chosen.size(),g.notice,g.expiry>.0,Input.get_mouse_button_mask(),g.testing,g.stats,size,[g.village.selected,g.village.wood[g.me]] if g.village else 0,g.combat.watch.hovered if g.combat and g.combat.watch else 0,book.page,[g.fleet.squad,g.fleet.teams.hash(),g.groups.size()] if g.fleet else 0,[vessel.phase,vessel.passengers.size()] if vessel else ""])
	var over=g.cursor.x<RAIL_WIDTH or hint!="" or paper_id!="" or last_note.has_point(g.cursor)
	if !over and g.cursor!=last_cursor:
		for item in buttons:
			if item[1].has_point(g.cursor) or item[1].has_point(last_cursor):
				over=true
				break
	var busy=rail.lively(false) or now!=last_key or (over and g.cursor!=last_cursor) or paper_id!="" or g.drag!=null
	# The strip of a chosen building opens smoothly. After that its bar moves like
	# any other: drawn on every frame it cost a fifth of the time there is.
	var chosen0=g.village.selected if g.village else 0
	if chosen0!=last_chosen:chosen_ms=Time.get_ticks_msec()
	last_chosen=chosen0
	if chosen0 and Time.get_ticks_msec()-chosen_ms<360:busy=true
	# The panels fade back in after a scene.
	if skinned and Time.get_ticks_msec()-back_ms<360:busy=true
	# Bars that only fill by themselves move on frames without a battle step,
	# or twenty times a second where there is none.
	var filling:bool=rail.meters_moving or (g.evening and rail.pulsing()) or chosen0!=0
	if !busy and !filling:
		for l in g.lodges:
			if l.time>0:
				filling=true
				break
	last_key=now
	last_cursor=g.cursor
	# A panel drawing costs milliseconds, so it waits for a frame without a
	# battle step. Below 40 FPS every frame has one: then nine times a second.
	var want:bool=busy or age>=(.050 if filling else .110) or (calm and (filling or age>=.040))
	# While the picture runs late, nine times a second is enough for the panels.
	if g.strain>.5 and !busy:want=age>=(.110 if calm else .160)
	# Beside a battle step only panels that move by themselves wait for the next
	# picture. What the player does shows at once.
	panel_waits=want and !busy and !calm and !panel_waits and g.evening
	if want and !panel_waits:
		since=age
		age=.0
		queue_redraw()
	# After the panels: the marks use what the panels just laid out.
	field.queue_redraw()

func paint_field(canvas:CanvasItem):
	if !split or !is_instance_valid(game) or game.constructing or game.state!="play" or !is_instance_valid(game.world) or !is_instance_valid(game.climate) or !is_instance_valid(game.cam) or (game.expedition and !game.village):return
	var began=Time.get_ticks_usec() if measuring_draw else 0
	if canvas.texture_filter!=texture_filter:canvas.texture_filter=texture_filter
	if canvas.modulate.a!=self_modulate.a:canvas.modulate.a=self_modulate.a
	cursor=game.cursor
	brush=canvas
	if metrics.size()>panel_rows:metrics.resize(panel_rows)
	orders.routes()
	scene_marks()
	brush=self
	if measuring_draw:
		var spent=Time.get_ticks_usec()-began
		scene_us+=spent
		draw_total+=spent

func _draw():
	panel_draws+=1
	# Building a scene spans several frames. Canvas visibility changes can
	# request a redraw between releasing the old board and binding the new.
	if !is_instance_valid(game) or game.constructing or (game.expedition and !game.village) or !is_instance_valid(game.world) or !is_instance_valid(game.climate) or !is_instance_valid(game.basin):
		buttons.clear()
		metrics.clear()
		hint=""
		return
	var started_us=Time.get_ticks_usec() if measuring_draw else 0
	cursor=game.cursor
	if skinned!=Looks.on("panel") or mapped!=Looks.on("panel_map") or rail_kind!=rail_choice():dress()
	# The lettered front screen retains its original sampling. The small
	# pictograms in play use the full mip chain from the painted vectors.
	var art_filter=CanvasItem.TEXTURE_FILTER_LINEAR if game.state=="menu" else CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if texture_filter!=art_filter:texture_filter=art_filter
	book.base_frame()
	campaign.prepare()
	rail.prepare()
	orders.context=Rect2()
	orders.visible_project=0
	orders.visible_producer=-1
	buttons.clear()
	metrics.clear()
	if !split:orders.routes()
	hint=""
	last_note=Rect2()
	line_bottom=0.
	var g=game
	if g.state!="play":discovery.reset()
	var opacity=g.ending_alpha() if g.state in ["won","lost"] else 1.
	# Come back softly after a scene has had the screen to itself.
	if skinned and g.state=="play":opacity*=smoothstep(.0,.32,(Time.get_ticks_msec()-back_ms)*.001)
	if self_modulate.a!=opacity:self_modulate.a=opacity
	if g.state!="play":drag_alpha=.0
	# No buttons before the page can be seen, not even for its first frame.
	# In play the panel fades in after a scene, so there it keeps drawing.
	if opacity<.001 and g.state!="play":return
	# A match with other people has its own result page, net/lobby_match.gd.
	if g.shared and g.state in ["won","lost"]:return
	if book.showing():
		if g.state=="pause":display()
		metrics.clear()
		book.page_frame()
	elif g.state=="menu":
		if !(g.lobby and g.lobby.covering()):title()
	elif g.state=="won":victory_card()
	else:
		if g.state=="play":
			var mark_us=Time.get_ticks_usec() if measuring_draw else 0
			if !split:scene_marks()
			if measuring_draw and !split:scene_us+=Time.get_ticks_usec()-mark_us
		display()
		if g.state!="play":overlay()
	book.menu_mark()
	# An opening page may have been drawn a touch smaller.
	brush.draw_set_transform(Vector2.ZERO)
	panel_rows=metrics.size()
	if g.stats:word("%d FPS"%Engine.get_frames_per_second(),size.x-112,123,17,COOL)
	if measuring_draw:
		draw_total+=Time.get_ticks_usec()-started_us
		draw_count+=1

# A pair of open spiral endpieces sit above the tall initials, in the
# transparent wings of the title lettering. No background image or mask.
func title_spiral(center,side,k):
	var copper=PackedVector2Array()
	var gold=PackedVector2Array()
	var edge=PackedVector2Array()
	for point in [Vector2(-20,17),Vector2(-20,-14),Vector2(12,-14),Vector2(12,9),Vector2(-9,9),Vector2(-9,-5),Vector2(3.5,-5),Vector2(3.5,1.8)]:
		var p=center+point.rotated(-.34)*Vector2(-side*k,k)
		copper.append(p+Vector2(0,1.65*k))
		gold.append(p)
		edge.append(p-Vector2(0,1.2*k))
	brush.draw_polyline(copper,Color("281504"),7.*k,true)
	brush.draw_polyline(copper,Color("a45617"),5.6*k,true)
	brush.draw_polyline(gold,Color("ecaf44"),4.3*k,true)
	brush.draw_polyline(edge,Color("ffe5a0"),1.1*k,true)
	pip(gold[0],.84*k,HONEY)

func wordmark(x,top,w):
	var h=w/3.
	var logo_h=w*LETTERING.get_height()/float(LETTERING.get_width())
	var r=Rect2(x-w*.5,top+roundf((h-logo_h)*.5),w,logo_h)
	brush.draw_texture_rect(LETTERING,Rect2(r.position+Vector2(1,4),r.size),false,Color(0,0,0,.7))
	brush.draw_texture_rect(LETTERING,r,false)
	for side in [-1,1]:
		title_spiral(Vector2(x+side*w*.411,r.position.y+logo_h*.147),side,.91*w/562.)
	label(strong,"FREE OPEN-SOURCE FAN REMAKE",x,top+h+12,14 if stone.glass.stone else 17,Color(SHELL,.86) if stone.glass.stone else SHELL,1)
	label(font,"A relaxing strategy game with ASMR-inspired sound",x,top+h+43,18,PALE,1,w-10)

func title():
	stone.hover=""
	var menu=stone.glass
	menu.begin("title")
	var w=size.x
	var x=round(clampf(w*.219,312.,415.))
	var y=round(size.y*.49)
	# Fall off into the live island, leaving the buildings uncovered.
	var stops=PackedVector2Array([Vector2(0,0),Vector2(x*1.22,0),Vector2(x*1.22,size.y),Vector2(0,size.y)])
	brush.draw_polygon(stops,PackedColorArray([Color("051217fc"),Color("08171edc"),Color("08171eef"),Color("051217ff")]))
	var outer=PackedVector2Array([stops[1],Vector2(x*2.35,0),Vector2(x*2.35,size.y),stops[2]])
	brush.draw_polygon(outer,PackedColorArray([Color("08171edc"),Color("08171e00"),Color("08171e00"),Color("08171eef")]))
	wordmark(x,y-343,minf(562.,x*1.71))
	var yes=game.store_id[0]!=""
	for j in (2 if yes else 1):
		var r=Rect2(x-234,y-77+j*98,468,88)
		var featured=j==0
		var id=("play" if yes else "find") if featured else "long"
		var lit=menu.choice(id,r,featured)
		var name0=["The Twin Gates","The Long Tide"][j]
		var desc=["Hold both gates together for 65 seconds.","Hold the marked gate. First to 12 wins."][j]
		if !yes:name0="Find Populous 3";desc="Choose your installed game folder."
		if !j:sun(Vector2(r.position.x+43,r.get_center().y),2.71)
		else:
			var p=Vector2(r.position.x+43,r.get_center().y-5)
			pip(p-Vector2(0,5),2.17,HONEY)
			pip(p-Vector2(0,5),1.07,INK)
			for k in 3:
				var pos=p+Vector2(0,k*6+3)
				var wave=PackedVector2Array()
				for n in 5:wave.append(pos+Vector2((n-2)*(8.-k*.9),-3*(n%2)))
				brush.draw_polyline(wave,JADE if k==1 else BRASS,2.4,true)
		label(face,name0,r.position.x+87,r.position.y+37,28,PALE.lerp(SHELL,lit),0,291)
		label(font,desc,r.position.x+87,r.position.y+65,17,menu.FAINT,0,361)
		var key=("T" if yes else "Enter") if featured else "L"
		menu.keycap(Vector2(r.end.x-(32 if yes else 44),r.position.y+29),key,28. if yes else 55.,lit)
	if !yes:
		label(strong,"Retail CD, GOG or Steam",x,y+204,18,SHELL,1,466)
		label(font,"Choose the folder with PopTB.exe.",x,y+232,17,menu.FAINT,1,466)
	var advance=70 if yes and campaign.available() else 0
	if advance:campaign.entry_button(x,y+122)
	if yes:
		menu.button("together",Rect2(x-234,y+122+advance,468,47),"Multiplayer & Skirmish",false,"together")
		advance+=57
	for j in 4:
		if !yes and j==0:continue
		var r=Rect2(x-234+(j%2)*239,y+122+advance+int(j/2.)*57,229,47)
		if !yes:
			r.position.y=y+38+int(j/2.)*57
			if j==1:r.position.x=x-234;r.size.x=468
		var id=["archive","settings","guide","exit"][j]
		menu.button(id,r,["Saved games","Settings","Field guide","Exit game"][j],false,id)
	var status_y=y+260+advance
	if game.get("archive") and game.archive.remaining>0:label(font,game.archive.message,x,status_y,16,SHELL,1,548)
	elif game.expiry>0:label(font,game.notice,x,status_y,16,RED,1,548)
	elif yes:label(font,game.store_id[0]+" installation detected",x,status_y,16,menu.FAINT,1,548)
	# Bright terrain and white water pass directly behind this footer.
	var strip=PackedVector2Array([Vector2(0,size.y-126),Vector2(w,size.y-126),Vector2(w,size.y),Vector2(0,size.y)])
	brush.draw_polygon(strip,PackedColorArray([Color(SHADE,.0),Color(SHADE,.0),Color(SHADE,.96),Color(SHADE,.96)]))
	menu.footer(size.y-20)

# Keep the entire right side of the victory fly-in unobstructed. Only
# the card casts a shadow. The simulation owns both timing and rewards.
func victory_box():
	var left=roundf(clampf(size.x*.052,68.,184.))
	var height=640. if campaign.active() else 544.
	if campaign.Pages.modern("ui_result"):height=768. if campaign.active() else 652.
	return Rect2(left,roundf(size.y*.5-height*.5),588.,height)

func victory_practice():
	return campaign.active() and (campaign.practice() or game.testing or (game.atlas_log and game.atlas_log.diagnostic_level>=0))

func victory_next():
	return campaign.next_open() and !victory_practice() and game.atlas.cleared(game.stage_index)

func victory_awards():
	var ids=[]
	if !victory_next():return ids
	var here=campaign.record()
	var following=game.atlas.entry(game.stage_index+1)
	# An earlier replay may already have these. Describe what changes
	# in the next chapter without claiming a second profile unlock.
	for id in following.allow:
		if id not in here.allow and A.ACTIONS.has(id):ids.append(id)
	return ids

func victory_wings(center):
	for side in [-1,1]:
		var origin=center+Vector2(123*side,2)
		var stem=PackedVector2Array()
		for q in [Vector2(0,9),Vector2(15,9),Vector2(30,6),Vector2(45,-1),Vector2(56,-12)]:
			stem.append(origin+q*Vector2(side,1))
		brush.draw_polyline(stem,BRASS,1.8,true)
		for j in 3:
			var dir=Vector2(side,0).rotated(-side*(.21+j*.29))
			var at=stem[j+1]
			var rise=Vector2(dir.y*side,-dir.x*side)
			for k in [-1,1]:
				var tip=at+dir*11.+rise*10.*k
				var leaf=PackedVector2Array([at,at+dir*3.+rise*8.*k,tip,at+dir*9.+rise*3.*k])
				brush.draw_colored_polygon(leaf,HONEY if k==1 else BRASS)
				brush.draw_line(at,tip,SHELL if k==1 else HONEY,1.,true)
		pip(stem[-1],1.28,SHELL)

func victory_track(x,top,finale):
	var g=game
	var total=g.atlas.count()
	var stride=minf(42.,418./maxi(1,total-1))
	var left=x-(total-1)*stride*.5
	var y=top+(399. if finale else 280.)
	var count=0
	brush.draw_line(Vector2(left,y),Vector2(2*x-left,y),Color(EDGES,.75),2.,true)
	for i in total:
		var pos=Vector2(left+i*stride,y)
		var earned=g.atlas.cleared(i)
		if earned:
			count+=1
			if i>0 and g.atlas.cleared(i-1):brush.draw_line(pos-Vector2(stride-8.,0),pos-Vector2(8,0),HONEY,2.,true)
		pip(pos,2.50,HONEY if earned else Color("56716e"))
		pip(pos,1.86,INK)
		if earned:pip(pos,1.34,SHELL)
		if i==g.stage_index:
			var tip=pos-Vector2(0,17)
			brush.draw_polyline(PackedVector2Array([tip+Vector2(-5,-3),tip+Vector2(0,1),tip+Vector2(5,-3)]),JADE,2.,true)
	var caption="%d of %d missions complete"%[count,total]
	if victory_practice():caption="Practice run. Saving and unlocks are off."
	elif g.atlas_log and g.atlas_log.warning!="":caption="Progress is in memory only."
	elif finale and count==total:caption="Campaign complete     •     %d of %d"%[count,total]
	label(strong,caption,x,y+36,17,JADE,1,508)
	if victory_next():
		var following=g.atlas.entry(g.stage_index+1)
		label(face,"Next    /    "+following.name,x,y+79,24,PALE,1,506)
		var ids=victory_awards()
		var step=minf(142.,506./maxi(1,ids.size()))
		for i in ids.size():
			var center=Vector2(roundf(x+(i-(ids.size()-1)*.5)*step),y+123.)
			brush.draw_circle(center,26.,Color("402215"),true,-1.,true)
			brush.draw_circle(center,24.5,HONEY,true,-1.,true)
			brush.draw_circle(center,22.,Color("ffe19c"),true,-1.,true)
			rail.mark(ids[i],center,37.)
			label(strong,A.ACTIONS[ids[i]].title,center.x,y+173,16,PALE,1,step-5.)
	elif !finale:
		campaign.lantern(Vector2(x,y+94),1.16)
		label(face,"Mission complete",x,y+154,26,SHELL,1,505)

# A match for several tribes: every hearth that still burns, in its own colour.
func hearths(g,c,scale0,mapped):
	for t in g.tribes.list:
		if t.out>=.0:continue
		var pos=(c+t.home*scale0).round()
		chart_house(pos,g.tribes.color(t.row))
		if (mapped and t.row==g.me and g.home_flash>0) or t.alarm_until>g.tick_count:alarm_ring(pos)

func victory_gates(x,top):
	var g=game
	var caption=""
	if g.tide and !g.tide.ended.is_empty():
		caption=g.tide.ended
	elif !g.expedition and g.hold>=g.GOAL:
		caption="Both gates held for %d seconds."%int(g.GOAL)
	else:
		var held=g.gates.filter(func(gate):return gate.own>0).size()
		caption="%d of %d gates held"%[held,g.gates.size()]
	label(face,caption,x,top+204,24,SHELL,1,504)
	var step=minf(162.,488./maxi(1,g.gates.size()))
	for i in g.gates.size():
		var gate=g.gates[i]
		var point=Vector2(roundf(x+(i-(g.gates.size()-1)*.5)*step),top+261)
		var ink0=COOL if gate.own>0 else (RED if gate.own<0 else SOFT)
		brush.draw_circle(point,24.,INK,true,-1.,true)
		brush.draw_arc(point,24.,0.,TAU,48,Color(ink0,.63),1.5,true)
		gate_pip(point,gate)
		label(strong,gate.name,point.x,top+316,18,PALE,1,step-6.)
		var who="Yours" if gate.own>0 else ("Enemy" if gate.own<0 else "Neutral")
		label(font,who,point.x,top+341,16,ink0,1,step-6.)

var story_page
func victory_card():
	# A staged ending keeps its living picture and its own card. The chronicle
	# page answers when that look is off or no scene was played.
	if story_page==null:story_page=preload("res://story_card.gd").new(self)
	if story_page.wants():
		story_page.draw()
		return
	if campaign.Pages.modern("ui_result"):
		campaign.pages.win(victory_box())
		return
	var g=game
	var story=campaign.active()
	var box=victory_box()
	var x=box.get_center().x
	var top=box.position.y
	var menu=stone.glass
	menu.begin("victory")
	menu.shell(box)
	var mode=campaign.title() if story else ("THE LONG TIDE" if g.expedition else "THE TWIN GATES")
	var finale=story and g.stage_index+1==g.atlas.count()
	menu.heading(mode,x,top+36)
	if finale:
		label(face,campaign.STORY,x,top+101,43,SHELL,1,496)
	else:
		victory_wings(Vector2(x,top+86))
		label(face,"Victory",x,top+108,59,PALE,1,222)
	var where=campaign.record().name if story else ("World %d"%g.map_seed)
	if finale:where=campaign.record().mode
	label(strong,where+"     •     "+stamp(g.elapsed),x,top+143,18,SOFT,1,508)
	if story:
		campaign.epilogue(x,top,finale)
		victory_track(x,top,finale)
	else:victory_gates(x,top)
	var row=box.end.y-158
	if victory_next():
		menu.button("mission_next",Rect2(x-254,row,303,52),"Next mission",true)
		menu.button("replay",Rect2(x+60,row,194,52),"Replay")
	else:
		menu.button("replay",Rect2(x-254,row,508,52),"Replay mission" if story else "Play this world again",true)
	result_footer(x,box.end.y-84,story)

func result_footer(x,low,playing_mission,wide=254.):
	var side_w=roundf((wide*2.-20.)/3.)
	var inner=wide-side_w-10.
	stone.glass.button("campaign" if playing_mission else "play",Rect2(x-wide,low,side_w,47),"Campaign" if playing_mission else "New world")
	stone.glass.button("menu",Rect2(x-inner,low,inner*2.,47),"Main menu")
	stone.glass.button("exit",Rect2(x+wide-side_w,low,side_w,47),"Exit game")

# The card after a lost match. The pause has a page of its own, pause_page.gd.
func overlay():
	buttons.clear()
	metrics.clear()
	hint=""
	var g=game
	var x=roundf(size.x*.5)
	var y=roundf(size.y*.5)
	var menu=stone.glass
	menu.dim()
	if g.state=="pause":
		pause.draw(x,y)
		return
	if campaign.Pages.modern("ui_result"):
		campaign.pages.lose(x,y)
		return
	menu.begin(g.state)
	var card=Rect2(x-326,y-240,652,480)
	menu.shell(card)
	var top=card.position.y
	var title0="THE LONG TIDE" if g.expedition else "THE TWIN GATES"
	var playing_mission=campaign.active()
	if playing_mission:title0=campaign.title()
	menu.heading(title0,x,top+38)
	menu.carve(face,"Defeat",x,top+100,47,PALE,1)
	var heading="World %d      •      %s      •      %s"%[g.map_seed,stamp(g.elapsed),g.climate.label]
	if playing_mission:heading=campaign.record().name+"      •      "+stamp(g.elapsed)
	label(font,heading,x,top+134,18,menu.FAINT,1,532)
	var subtitle="The hearth has gone dark."
	if g.expedition:
		subtitle="The enemy rules the islands."
		if g.tide and g.tide.ended!="":subtitle=g.tide.ended
	if playing_mission:subtitle=campaign.result_line()
	label(face,subtitle,x,top+192,24,PALE,1,546)
	var stat="Raids     %d"%g.wave
	if g.shared:stat="Gates     %d"%g.ranked
	elif g.expedition and g.tide:stat="Score     %d to %d"%[g.tide.score[0],g.tide.score[1]]
	if playing_mission:stat="Mission    %02d / %02d"%[g.stage_index+1,g.atlas.count()]
	label(font,stat+"           Foes fallen     %d           People     %d"%[g.dead,g.player_count],x,top+237,18,PALE,1,540)
	if playing_mission and campaign.mission:
		var last=campaign.mission.headline()+"     •     "+campaign.mission.progress()
		label(font,last,x,top+269,18,JADE,1,540)
	else:label(font,"Gates held     %d of %d           Hearth     %d%%"%[g.ranked,g.gates.size(),clampi(ceili(g.hp/4.8),0,100)],x,top+269,18,JADE,1,540)
	menu.button("replay",Rect2(x-268,top+300,536,47),"Retry mission" if playing_mission else "Play this world again",true)
	result_footer(x,card.end.y-84,playing_mission,268.)

func marked(p,r,tone):
	for j in 4:
		var a=j*PI*.5
		brush.draw_arc(p,r,a-.55,a+.55,10,Color(SHADE,.72),3.,true)
		brush.draw_arc(p,r,a-.55,a+.55,10,tone,1.3,true)
# The field is drawn before the fixed controls. Reserve their live shape
# here, keeping selected names below the strip and small bars on their unit.
func goal_area(w):
	return Rect2(roundf(size.x*.5+98.-w*.5),14,w,41)
func reserve_chips(g):
	var basin=g.basin.active_view()
	chip_header=Rect2()
	if campaign.mission:
		if !basin:chip_header=campaign.banner_box().grow(6.)
	elif g.tide:chip_header=goal_area(444.).grow(6.)
	chip_oracle=Rect2(243,15,362,41).grow(6.) if basin else Rect2()
	if !basin and campaign.mission and campaign.practice():chip_oracle=campaign.practice_box().grow(6.)
	var voice=campaign.mission.tale.voice if campaign.mission and "tale" in campaign.mission else null
	if voice:voice.lay_out()
	chip_action=voice.key_box.grow(6.) if voice and voice.key_box.size.x>0. else Rect2()
	chip_arrows=voice.arrows if voice else PackedVector3Array()
# A gate's name never covers a story arrow nor the thing below it (a pole, a
# bell): it steps up over the arrow. Measured from the arrow at rest, not from
# its bobbing, and a name that stands there lets go a little later than it came.
func over_arrow(p,half_width,id):
	var y=p.y
	var hold=10. if chip_lifted.get(id,false) else 0.
	var up=false
	for at in chip_arrows:
		if absf(at.x-p.x)>half_width+12.+hold+clampf((at.z-at.y)*.6,0.,60.):continue
		if p.y+6.+hold<=at.y-16. or p.y-21.-hold>=at.z:continue
		y=minf(y,at.y-26.)
		up=true
	chip_lifted[id]=up
	# And then over the button too, when that is in the way.
	if up and chip_action.size.x>0. and absf(p.x-chip_action.get_center().x)<half_width+chip_action.size.x*.5 and y+8.>chip_action.position.y and y-21.<chip_action.end.y:
		y=chip_action.position.y-8.
	return y
func chip_y(p,half_width,above):
	var y=p.y
	# The one button a story beat brings keeps its place, names go under it.
	if chip_action.size.x>0. and p.x+half_width>chip_action.position.x and p.x-half_width<chip_action.end.x and y+8.>chip_action.position.y and y-above<chip_action.end.y:
		y=chip_action.end.y+above
	if y-above>=62.:return y
	if chip_header.size.x>0. and p.x+half_width>chip_header.position.x and p.x-half_width<chip_header.end.x:
		y=maxf(y,chip_header.end.y+above)
	if chip_oracle.size.x>0. and p.x+half_width>chip_oracle.position.x and p.x-half_width<chip_oracle.end.x:
		y=maxf(y,chip_oracle.end.y+above)
	return y
# A match for several tribes: one mark for every gate in the colour of its
# tribe, and the clock of an alliance that holds them all.
func shared_status(g):
	if !g.tide:return
	var best=0
	for side in g.tide.held.size():
		if g.tide.held[side]>g.tide.held[best]:best=side
	var time=g.tide.held[best]
	var mine=best==g.tribes.side[g.me]
	var r=goal_area(444.)
	field_strip(r,false)
	var x=r.position.x
	var pitch=26. if g.gates.size()<6 else 18.
	for i in g.gates.size():
		var gate=g.gates[i]
		var spot=Vector2(x+24+i*pitch,34)
		pip(spot,2.3,INK)
		pip(spot,1.8,g.tribes.gate_ink(gate))
		if gate.fight:marked(spot,10.,HONEY)
	var said="Hold every gate for %d seconds"%int(g.tide.KEEP)
	if time>.0:said=("Hold on. " if mine else "Take a gate. " if g.tribes.alive(g.me) else "All gates held. ")+"%d seconds left"%ceili(g.tide.KEEP-time)
	elif !g.tribes.alive(g.me):said="Your tribe is out of the match"
	label(bold,said,x+36+g.gates.size()*pitch,40,15,PALE if time<=.0 else (JADE if mine else RED),0,396-g.gates.size()*pitch)
	if skinned and time>.0:marks.gauge(Rect2(x+12,48,420,3),time/g.tide.KEEP,Carve.LIGHTBLUE if mine else Carve.EMBER)

func tide_count(tide)->String:return "Tide %d / %d"%[tide.turns+1,tide.LAST] if tide.turns<tide.LAST else "Overtime"

func tide_status(g):
	var tide=g.tide
	if !tide:return
	var gate=g.gates[tide.mark]
	var title0=gate.name
	var hint0=tide.need(0)
	# Slack Water decides the match on its own. The gate can wait.
	if skinned and g.worship and g.worship.slack.on:hint0="Final Battle is on"
	var ratio0=tide.held[0]/maxf(1.,tide.HOLD)
	var ratio1=tide.held[1]/maxf(1.,tide.HOLD)
	var tone=RED if ratio1>0. or tide.force[1]>0 else (JADE if ratio0>.0 else SHELL)
	var w=444.
	var r=goal_area(w)
	var x=r.position.x
	var at=cursor if g.state=="play" else Vector2.ZERO
	buttons.append(["tide",r])
	field_strip(r,r.has_point(at))
	var center=Vector2(x+21,34)
	pip(center,1.41,tone)
	marked(center,10.,tone)
	label(bold,title0,x+40,40,16,Color("ffc35e"),0,54)
	label(bold,stamp(ceili(maxf(.0,tide.until))),x+123,40,16,RED if tide.until<=tide.HOLD else PALE,1,52)
	rect(x+153,22,1,25,Color(BRASS,.64))
	label(bold,hint0,x+167,39,15,tone,0,162)
	rect(x+338,22,1,25,Color(BRASS,.64))
	var turn=tide_count(tide)
	label(bold,turn,x+390,39,14,SOFT if tide.turns<tide.LAST-4 else HONEY,1,88)
	var rate=maxf(ratio0,ratio1)
	if skinned:
		marks.gauge(Rect2(x+12,48,w-24,3),rate,Carve.EMBER if ratio1>ratio0 else Carve.LIGHTBLUE)
		return
	rect(x+13,50,w-26,1,Color(SOFT,.43))
	rect(x+13,49,roundf((w-26)*clampf(rate,.0,1.)),2,RED if ratio1>ratio0 else COOL)
# Project the top of the same mesh that is drawn. A source at lamp height
# or a fixed world offset floats far over the roof at close zoom.
func roof_peak(node,point,fallback):
	if is_instance_valid(node) and node.is_inside_tree() and node.get_child_count():
		var mesh=node.get_child(0)
		if mesh is MeshInstance3D and mesh.mesh:
			var bounds=mesh.get_aabb()
			return mesh.global_transform*(bounds.position+bounds.size*Vector3(.5,1.,.5))
	return game.world.spot(point,fallback)

# A roof fading to reveal the people behind it should not leave a bar
# floating over them. A deliberate selection or direct aim still wins.
func obstructed(node,threshold=.55):
	return game.sight and game.sight.fraction(node)>threshold
func structure_chips(g):
	if g.distance>=54.:return
	var screen=Rect2(Vector2(RAIL_WIDTH+1,9),size-Vector2(RAIL_WIDTH+3,18))
	var watch=g.combat.get("watch") if g.combat else null
	var aimed=watch.hovered if watch else -1
	var focus0=orders.focused_post()
	orders.plates.clear()
	for t in g.climate.towers:
		if !t.has("hp") or t.hp<=0 or !t.has("id"):continue
		var target=t.id==aimed or (focus0 and t.id==focus0.id)
		var stationed=t.get("station","")=="manned" and t.team==game.me
		var told=orders.tells_places(t,t.id==aimed)
		if !target and !stationed and !told and t.hp>=t.max:continue
		if !g.visible_at(t.p) or (!target and obstructed(t.tower)):continue
		var head=roof_peak(t.tower,t.p,t.height)
		if !g.cam.is_position_in_frustum(head):continue
		var pos=g.cam.unproject_position(head).round()-Vector2(0,14)
		if !screen.has_point(pos):continue
		if !target and chip_y(pos,19.,13. if stationed else 1.)>pos.y:continue
		if stationed and !target:
			orders.crew_mark(pos-Vector2(0,8),1.2)
			if told:orders.places_plate(t,pos-Vector2(0,26))
			if t.hp>=t.max:continue
		elif !target and told:
			orders.places_plate(t,pos-Vector2(0,8))
			if t.hp>=t.max:continue
		var tone=tribe_ink(t.team) if t.team>=0 else HONEY
		if target:
			pos.x=clampf(pos.x,screen.position.x+66,screen.end.x-66)
			pos.y=maxf(34.,chip_y(pos,53.,23.))
		var length0=48 if target else 36
		var pulse=g.elapsed-t.get("touched",-9.)
		var left=pos.x-length0*.5
		if marks.on:marks.building(Rect2(left,pos.y,length0,4),t.hp/t.max,t.team,pulse<.11)
		else:meter(left,pos.y,length0,4,t.hp/t.max,PALE if pulse<.11 else tone)
		if target:
			var level=str(ceili(t.hp))+" / "+str(ceili(t.max))
			var inset=15. if stationed else .0
			var width0=width(strong,level,13)+19+inset
			if marks.on:marks.tag(Rect2(pos.x-width0*.5-3,pos.y-25,width0+6,22))
			else:slab(Rect2(pos.x-width0*.5,pos.y-23,width0,22),Color(SHADE,.86))
			if stationed:orders.crew_mark(Vector2(pos.x-width0*.5+12,pos.y-12),1.2)
			label(strong,level,pos.x+inset*.5,pos.y-7,13,tone,1)
			if told:orders.places_plate(t,pos-Vector2(0,36))
			if t.team>=0:meter(left,pos.y+6,length0,2,1.-t.clock/(7.25 if t.has("outpost") else watch.RELOAD),HONEY)
	if !g.village:return
	for site in g.village.sites:
		if site.state=="ruin" or (site.kind=="lookout" and site.state=="ready") or (site.team==game.me and site.kind=="hearth"):continue
		var busy=site.state in ["building","upgrading"]
		var selected=g.village.selected==site.id and (busy or g.chosen.is_empty()) and !g.fleet.current
		var hp=g.village.health(site)
		if !busy and !selected and hp>=site.max and site.kind!="hearth":continue
		if !g.visible_at(site.p):continue
		var view=g.village.visuals.get(site.id)
		if !selected and view and obstructed(view.node):continue
		var roof=roof_peak(view.node if view else null,site.p,1.77 if busy else 2.4)
		if !g.cam.is_position_in_frustum(roof):continue
		var pos=g.cam.unproject_position(roof).round()-Vector2(0,15)
		if !screen.has_point(pos):continue
		var tone=tribe_ink(site.team)
		if selected:
			pos.x=clampf(pos.x,screen.position.x+89,screen.end.x-89)
			pos.y=maxf(34.,chip_y(pos,89.,24.))
		elif chip_y(pos,52.,10.)>pos.y:continue
		var length0=60 if busy or selected else 47
		var protected_site=campaign.protected_hearth(site)
		if protected_site:campaign.shield(Vector2(pos.x-length0*.5-12,pos.y+2))
		if marks.on:marks.building(Rect2(pos.x-length0*.5,pos.y,length0,4),hp/site.max,site.team)
		else:meter(pos.x-length0*.5,pos.y,length0,4,hp/site.max,tone)
		if busy:
			meter(pos.x-length0*.5,pos.y+6,length0,3,site.progress/maxf(.25,site.duration),HONEY)
		if selected:
			var name0="Hearth" if site.kind=="hearth" else A.ACTIONS[site.kind].title
			if site.has("outpost"):name0="Outpost"
			var title0=name0+"   "+str(ceili(hp))+" / "+str(ceili(site.max))
			if protected_site:title0=name0+"    /    Shielded"
			var width0=width(strong,title0,13)+18
			if marks.on:marks.tag(Rect2(pos.x-width0*.5-3,pos.y-26,width0+6,22))
			else:slab(Rect2(pos.x-width0*.5,pos.y-24,width0,22),Color(SHADE,.86))
			label(strong,title0,pos.x,pos.y-8,13,tone,1)
# A soft edge stays legible against pale sand and night water. The
# selection logic receives the exact pointer rectangle, including corners.
func selection_frame(g):
	var now=Time.get_ticks_msec()
	if g.drag!=null:
		drag_bounds=Rect2(g.drag,cursor-g.drag).abs()
		drag_at=now
		drag_alpha=1. if drag_bounds.size.length_squared()>196. else .0
	else:drag_alpha=1.-smoothstep(.0,132.,float(now-drag_at))
	if drag_alpha<=.0:return
	var dim=minf(drag_bounds.size.x,drag_bounds.size.y)
	var glow=Color(COOL,.11*drag_alpha)
	var edge=Color("a7deff",.75*drag_alpha)
	var shadow=Color(SHADE,.38*drag_alpha)
	if dim<3.:
		brush.draw_line(drag_bounds.position,drag_bounds.end,shadow,2.7,true)
		brush.draw_line(drag_bounds.position,drag_bounds.end,edge,1.,true)
		return
	var radius=minf(dim*.34,8.)
	var r=drag_bounds.grow(-radius)
	var bends=[Vector2(r.end.x,r.position.y),r.end,Vector2(r.position.x,r.end.y),r.position]
	var path=PackedVector2Array()
	for i in 4:
		for j in 7:path.append(bends[i]+Vector2.from_angle((i-1+j/6.)*PI*.5)*radius)
	brush.draw_colored_polygon(path,Color(COOL,.042*drag_alpha))
	path.append(path[0])
	brush.draw_polyline(path,glow,5.25,true)
	brush.draw_polyline(path,shadow,2.78,true)
	brush.draw_polyline(path,edge,1.05,true)
	for i in 4:
		brush.draw_arc(bends[i],radius,(i-1)*PI*.5,i*PI*.5,7,Color("d9f6ff",.82*drag_alpha),1.44,true)

func scene_marks():
	var g=game
	marks.begin()
	reserve_chips(g)
	chip_taken.clear()
	var told=null
	for gate in g.gates:
		if !g.visible_at(gate.p):continue
		var c=COOL if gate.own>0 else (RED if gate.own<0 else HONEY)
		if g.shared:c=g.tribes.gate_ink(gate)
		if !g.cam.is_position_in_frustum(g.world.spot(gate.p,3.2)):continue
		var pos=g.position2(gate.p,3.2)
		if g.distance<55:
			if pos.x<RAIL_WIDTH+4:continue
			pos.y=maxf(pos.y,47.)
			var title0=gate.name.to_upper()
			if gate.own>0 and gate.v<1.:title0="RAID";c=RED
			if gate.fight:title0="CLASH"
			var dx=roundf(width(strong,title0,13)*.5+10)
			pos.x=clampf(pos.x,maxf(247.,RAIL_WIDTH+dx+13.),size.x-dx-13.)
			var goal=campaign.on_gate(gate)
			pos.y=over_arrow(pos,dx,gate.name)
			pos.y=chip_y(pos,dx,42. if goal else 19.)
			if goal:
				marked(pos-Vector2(0,32),8.,HONEY)
				pip(pos-Vector2(0,32),1.2,SHELL)
			if marks.on:
				var alert=gate.fight or title0=="RAID"
				var wide=dx+9.
				chip_taken.append(Rect2(pos.x-wide,pos.y-21,wide*2,27))
				marks.tag(Rect2(pos.x-wide,pos.y-21,wide*2,27))
				if alert:brush.draw_rect(Rect2(pos.x-wide+2,pos.y-18,wide*2-4,20),Color(Carve.EMBER,.16+.10*sin(Time.get_ticks_msec()*.006)))
				gate_pip(Vector2(pos.x-wide+11,pos.y-9),gate,true)
				label(carved,title0,pos.x+7,pos.y-5,13,c if g.shared and !alert else Color("9fd8ff") if gate.own>0 and !alert else (Carve.TROUBLE if c==RED or alert else Carve.HONEY),1)
				marks.gauge(Rect2(pos.x-wide+20,pos.y,wide*2-27,2),absf(gate.v),gate_side_ink(gate) if g.shared else Carve.LIGHTBLUE if gate.v>=0 else Carve.RIVAL)
			else:
				slab(Rect2(pos.x-dx,pos.y-19,dx*2,24),Color(SHADE,.68))
				label(strong,title0,pos.x,pos.y-4,13,c,1)
				meter(pos.x-dx+6,pos.y+1,dx*2-12,2,absf(gate.v),gate_side_ink(gate) if g.shared else COOL if gate.v>=0 else RED)
		else:pip(pos,3,c)
		if g.shared and told==null and GateView.hovered(self,gate,pos):told=[gate,pos]
	if g.shared:GateView.look(self,told)
	var hearth=roof_peak(g.home_node,g.tribes.list[g.me].home,3.05)
	if g.visible_at(g.tribes.list[g.me].home) and g.cam.is_position_in_frustum(hearth):
		var pos=g.cam.unproject_position(hearth).round()-Vector2(0,30)
		if pos.y>=.0 and chip_y(pos,35.,8.)<=pos.y:
			pip(pos,2,HONEY)
			chip_taken.append(Rect2(pos.x-34,pos.y-4,70,24))
			if marks.on:marks.building(Rect2(pos.x-31,pos.y+13,64,5),g.hp/480.,g.me,g.home_flash>0 and sin(Time.get_ticks_msec()*.02)>.4)
			else:meter(pos.x-34,pos.y+13,68,6,g.hp/480.,RED if g.hp<180 or g.home_flash>0 else COOL)
	structure_chips(g)
	Worship.plates(self)
	if orders.producing() and g.armed=="":g.rally.draw(self)
	if g.armed=="kinship":orders.recruits()
	var globe=g.distance>54.
	var clip=Rect2(Vector2(-40,-40),size+Vector2(80,80))
	# One matrix for everybody. The camera calls it replaces were the larger
	# part of this loop once a whole front carries health bars.
	var eye:Vector3=g.cam.global_position
	var lens:Projection=g.cam.get_camera_projection()*Projection(g.cam.global_transform.affine_inverse())
	var half:Vector2=g.get_viewport().get_visible_rect().size*.5
	var rim:float=g.world.R-.1
	var barred:bool=marks.on and !globe
	var raider=campaign.tracked_raider
	var clock:float=g.elapsed
	# The C++ army draws the bars and names the few people with other marks.
	var folk=marks.swift(lens,eye,half,rim,raider) if barred else null
	var plain:bool=folk==null
	orders.mage_mark(lens,eye,half,rim,clip)
	for u:Dictionary in (g.units if plain else folk):
		# Most units have no overhead decoration in a close view.
		# Skip their terrain, frustum and projection work entirely.
		var agent=u.role=="turncoat" and u.team==game.me
		if !globe and !agent and u.id!=campaign.tracked_raider and !u.hero and u.role!="echo" and u.hp>=u.max and u.flash<=.0 and u.stun<=.0 and !u.ward and !u.veil and u.rally<=.0 and u.clean<=.0:continue
		if u.ship or u.get("garrison",0) or u.get("drown",0.)>0:continue
		if plain and barred and u.flash<=.0 and u.stun<=.0 and !agent and !u.hero and u.id!=raider and u.role!="echo" and !u.ward and !u.veil and u.rally<=.0 and u.clean<=.0 and marks.quiet(u,clock):continue
		var root:Vector3=u.node.position
		var up:Vector3=root.normalized()
		if up.dot(eye)<=rim:continue
		root+=up*(.764 if !u.hero else 1.07)
		var seen:Vector4=lens*Vector4(root.x,root.y,root.z,1.)
		if seen.w<=.05 or absf(seen.x)>seen.w or absf(seen.y)>seen.w:continue
		var pos:=Vector2((1.+seen.x/seen.w)*half.x,(1.-seen.y/seen.w)*half.y)
		var c=tribe_ink(u.team,u.untouchable)
		if !clip.has_point(pos):continue
		if globe:gem(pos,1,c);continue
		if u.stun>0:pos.y-=3
		if pos.y<100.:
			var top_pad=36. if campaign.tracked_raider==u.id else (23. if u.hero or u.role=="echo" else 15.)
			if chip_y(pos,17.,top_pad)>pos.y:continue
		if campaign.tracked_raider==u.id:campaign.raider_mark(u,pos)
		if u.hero:pip(pos-Vector2(0,8),1.6,HONEY)
		if agent:orders.spy_mark(u,pos)
		if u.role=="echo":
			var tag=pos-Vector2(0,14)
			for off in [-4,4]:
				pip(tag+Vector2(off,0),1.72,SHADE)
				pip(tag+Vector2(off,0),1.06,HONEY)
		elif u.ward or u.veil or u.rally>0 or u.clean>0:
			var bright=Color("89ffc2") if u.clean>0 else (COOL if u.ward else (SOFT if u.veil else HONEY))
			crests.add(crests.VEIL if u.veil else (crests.RALLY if u.rally>0 else crests.WARD),pos-Vector2(0,17 if u.hero else 9),SHADE,bright)
		if plain and (u.hp<u.max or u.flash>0):
			var ratio=clampf(u.hp/u.max,0.,1.)
			var alpha=1.-smoothstep(27.,54.,g.distance)
			if marks.on:marks.unit(u,pos,c,alpha)
			else:
				var radius=11.6+float(u.hero)*2.8
				var from=Vector2(roundf(pos.x-radius),roundf(pos.y))
				var to=from+Vector2(roundf(radius*2.),0.)
				brush.draw_line(from,to,Color(SHADE,.64*alpha),4.,true)
				var tone=PALE if u.flash>.08 else (Color("ffa050") if ratio<.26 else c)
				brush.draw_line(from,from.lerp(to,ratio),Color(tone,alpha),2.,true)
		if u.stun>0:
			for j in 3:
				var a=g.elapsed*4.+j*TAU/3.
				var sparkle=pos+Vector2(cos(a)*8.,sin(a)*2.5-9.)
				gem(sparkle,.88,SHADE)
				gem(sparkle,.62,HONEY)
	crests.spill(brush.get_canvas_item())
	spill_gems()
	if g.fleet:
		for craft in g.fleet.items:
			if !g.visible_at(craft.p):continue
			var m=g.world.up(craft.p)*(g.world.R+craft.alt+(.96 if craft.air else 1.71))
			if !g.cam.is_position_in_frustum(m):continue
			var px=g.cam.unproject_position(m)
			var tone=tribe_ink(craft.team)
			if g.distance>=45.:pip(px,1.3,tone)
			elif craft.has("raise") and craft.team==game.me:
				# How far the work is, like the bar of a building site.
				if chip_y(px,20.,22.)<=px.y:meter(px.x-19,px.y-9,38,3,craft.raise.t,HONEY)
			elif g.fleet.is_picked(craft) or craft.touched>0:
				if chip_y(px,20.,22.)>px.y:continue
				if craft.hp<craft.max:meter(px.x-19,px.y-9,38,3,craft.hp/craft.max,tone)
				if g.fleet.is_picked(craft):
					pip(px+Vector2(0,-17),1.1,SHADE)
					pip(px+Vector2(0,-17),.82,JADE)
	if !g.expedition and g.ranked<1 and g.elapsed<115 and g.distance<55:
		for p in g.active_crossings:
			if g.world.altitude(p)<0 and g.visible_at(p):
				pip(g.position2(p,.09),1.4,HONEY)
	campaign.draw_locator()
	Worship.tips(self)
	if g.drag!=null or drag_alpha>0.:selection_frame(g)
	if g.armed!="" and g.pointed!=null and cursor.x>RAIL_WIDTH:
		var ok=aim_status()==""
		# Buildings: the green of the light on the ground (build_light.gdshaderinc).
		var shade=(LEAF if game.marks and game.marks.glow.holo and game.marks.glow.fits(g.armed) else Color("89dfff")) if ok else RED
		var center=g.position2(g.pointed,.12)
		pip(center,2.18,SHADE)
		pip(center,1.23,shade)
		if g.armed=="lookout" and g.village and g.visible_at(g.pointed):
			var gate=g.village.outpost_gate(g.pointed)
			var scale0=Settlement.OUTPOST_SCALE if gate>=0 else 1.
			var location=(center-Vector2(0,34.*scale0)).round()
			if location.x>RAIL_WIDTH+22. and location.y>69. and location.x<size.x-21. and location.y<size.y-98.:
				brush.draw_circle(location,19.*scale0,Color(SHADE,.83),true,-1.,true)
				brush.draw_arc(location,18.5*scale0,0.,TAU,32,Color(shade,.91),1.6,true)
				rail.mark("lookout",location,31.*scale0,Color.WHITE if ok else Color("ffc5b4bb"))
				if gate>=0:
					pip(location+Vector2(0,20.*scale0),1.12,shade)
		if g.armed=="tempest" and g.respawn<=0:
			var dir=(g.pointed-g.leader.p).normalized()
			if dir==Vector2.ZERO:dir=Vector2.RIGHT
			for j in 6:
				var at=g.position2(g.pointed+dir*(1.31+1.5168*j),.18)
				pip(at,1.94,SHADE)
				pip(at,1.11,shade)

func display():
	var x=round(size.x*.5)+105
	var y=size.y
	var g=game
	var mark_us=Time.get_ticks_usec() if measuring_draw else 0
	sidebar()
	if measuring_draw:rail_us+=Time.get_ticks_usec()-mark_us
	if g.state!="play":return
	if campaign.mission:campaign.banner()
	elif g.shared:shared_status(g)
	elif g.tide:tide_status(g)
	if g.basin.active_view():
		var r=Rect2(243,15,362,41)
		strip(r,.86)
		ink("ORACLE",259,42,16,HONEY)
		for j in 4:
			pip(Vector2(354+48*j,35),1.77,g.basin.colors[j].lightened(.28))
			ink(g.basin.score[j],365+48*j,41,17,PALE)
		ink(str(ceili(g.basin.next-g.basin.age))+"s",558,42,16,SOFT)
	for l in g.lodges:
		if l.time>0 and g.visible_at(l.p):
			var point=g.position2(l.p,1.9)
			if chip_y(point,36.,1.)<=point.y:meter(point.x-35,point.y,70,6,1.-l.time/36.,HONEY)
	if g.state!="play":return
	var msg=""
	var color=PALE
	if g.armed=="" and hint=="" and !g.basin.active_view():orders.panel(x,y)
	discovery.refresh()
	var guidance=orders.hint()
	var work_help=orders.site_hint() if orders.visible_project else ""
	if hint!="" or paper_id!="":show_paper()
	if hint!="":
		if skinned:toast.say("",PALE,"hint","",x,y)
		return
	if g.armed!="" and mapbox.has_point(cursor):
		var action="Click an ivory dot to look, then aim on the ground" if g.armed=="kinship" else "Click the map to look, then aim on the ground"
		msg=A.ACTIONS[g.armed].title+"    /    "+action+"    /    Right-click to cancel"
		color=HONEY
	elif g.armed!="" and cursor.x<RAIL_WIDTH:
		msg=guidance if guidance!="" else A.ACTIONS[g.armed].title+"    /    Aim on the ground    /    Right-click to cancel"
	elif g.armed!="":
		msg=aim_status()
		# No lodge under the pointer is not a mistake yet.
		if g.armed=="upgrade" and msg==g.village.NO_LODGE:msg="" if g.village.growing().any(func(s):return s.team==g.me) else "No lodge can grow now. Build one, or wait until it is finished."
		if msg=="":
			var spell=A.ACTIONS[g.armed].kind=="spell"
			var next="Click to cast" if spell else "Click to place"
			if g.armed=="upgrade":next=GROW
			color=LEAF if game.marks and game.marks.glow.holo and game.marks.glow.fits(g.armed) else COOL
			if spell and g.get("casting") and g.pointed!=null and g.casting.distant(g.armed,g.pointed):
				next="Too far away. Your navigator walks there first, then casts" if !g.leader.ship else "Too far away. Your %s goes closer first, then she casts"%g.fleet.noun(g.leader.ship)
				color=HONEY
			var hand=A.ACTIONS[g.armed].title
			if g.armed=="lookout" and g.village:
				var gate=g.village.outpost_gate(g.pointed)
				if gate>=0:hand=g.gates[gate].name+" outpost"
				else:hand="Home lookout   %d/%d"%[Settlement.standing_lookouts(g,0),Settlement.LOOKOUT_LIMIT]
			elif g.armed=="campfire":
				hand="Guard a campfire"
				next="Click dry ground"
			msg=hand+orders.target_count()+"    /    "+next+"    /    Right-click to cancel"
		else:color=RED
	elif guidance!="":msg=guidance
	elif g.fleet and g.fleet.current and g.fleet.selected() and g.fleet.selected().phase=="unloading":msg="Landing in progress. Wait for the crew to disembark."
	elif g.expiry>0:msg=g.notice
	elif g.shared and Worship.pointed(self)!="":msg=Worship.pointed(self)
	elif g.get("casting") and g.casting.id!="":
		msg=A.ACTIONS[g.casting.id].title+"    /    "+("Your navigator is walking into range" if !g.leader.ship else "Your %s is going into range"%g.fleet.noun(g.leader.ship))+"    /    Esc to cancel"
		color=HONEY
	elif discovery.scouting():msg="Right-click land to fly, a red fighter to attack. The archer shoots by itself. Backspace stops."
	elif orders.focused_post():msg=orders.post_hint(orders.focused_post())
	elif orders.producing():msg=orders.rally_hint()
	elif work_help!="":msg=work_help
	elif g.basin.active_view():
		msg="Oracle Basin    /    Click Home to return to the village." if campaign.mission else "Support blue with Skyfire, Firestorm or Poison Cloud    /    Space  Home"
	elif g.fleet and g.fleet.current and g.fleet.squad.size()+g.chosen.size()>1:msg=orders.group_help()
	elif g.fleet and g.fleet.current:
		var vessel=g.fleet.selected()
		if vessel and vessel.has("raise"):msg="Select people, then right-click. They board as soon as "+("the balloon stands." if vessel.air else "the skiff floats.")
		elif vessel and vessel.air:msg=orders.balloon_help(vessel)
		elif vessel and vessel.phase=="boarding":msg="Right-click a destination. Your crew leaves after boarding."
		elif vessel and !vessel.passengers.is_empty():msg="Right-click a beach to land. Hold the shore while your crew steps off."
		else:msg="Select people, then right-click your craft to board."
	elif g.lesson and g.lesson.active:
		# The lesson supplies the next step, even in its compact view.
		# An actual threat or an inspected shield still needs a response.
		if campaign.mission:msg=campaign.hint()
		elif !g.expedition and g.ranked==1 and g.elapsed<135:
			for gate in g.gates:
				if gate.fight or (gate.own==1 and gate.get("alert",false)):
					msg=orders.twin_guide()
					break
	elif campaign.mission:msg=campaign.hint()
	elif g.shared and g.elapsed<23. and g.tribes.alive(g.me):msg=g.tribes.goal()+"     /     "+g.tribes.Edge.rule()
	elif g.tide and !g.shared and g.elapsed<23.:msg="Y  Visit the marked gate. Hold it with two people for the last 26s and keep 12 timber."
	elif !g.expedition and g.ranked==1 and g.elapsed<135:msg=orders.twin_guide()
	elif !g.expedition and g.elapsed<13:msg="Drag to select     /     Right-click to move and fight     /     B  Crossings     /     T  Follow     /     Esc  Pause"
	elif g.tracking:msg="Following your people     /     T  Release camera"
	if skinned:
		# An open story card already shows this line.
		if g.lesson and g.lesson.visible and !g.lesson.folded and msg==g.lesson.prompt:msg=""
		toast.say(msg,Carve.BONE if color==PALE else (color if color==LEAF else Color("9fd8ff") if color==COOL else (Carve.HONEY if color==HONEY else Carve.TROUBLE)),bulletin_kind(msg,color),bulletin_icon(msg,color),x,y)
	elif msg!="":
		var span=minf(width(font,msg,17)+42,size.x-277)
		slab(Rect2(x-span/2,y-69,span,39),Color(SHADE,.91))
		label(font,msg,x,y-43,17,color,1,span-24)
# What sort of line this is. The words and their priority are decided above.
func bulletin_kind(msg,color):
	if color==RED:return "deny"
	if game.armed!="":return "order"
	if game.expiry>0 and msg==game.notice:
		var low=msg.to_lower()
		if low.begins_with("enemies ") or low.begins_with("enemy boats"):return "alarm"
		# My own stone tells what it gave me. Only the birds are a danger to me.
		if low.contains("   /   send ") or (low.contains(" captured   /") and !low.begins_with("raven")):return "notice"
		for sign0 in ["attack","raid","burning","lost","fell","under fire","storm","danger"]:
			if low.contains(sign0):return "notice" if good_news(msg) else "alarm"
		return "notice"
	return "hint"
# A stone that offers a Firestorm, or a line about a spell of mine, is no danger.
func good_news(msg)->bool:
	for start in ["A new Tide Stone","Saving up","You cannot save"]:
		if msg.begins_with(start):return true
	var head=msg.get_slice("   /   ",0)
	return head!=msg and A.ACTIONS.values().any(func(item):return item.kind=="spell" and item.title==head)
func bulletin_icon(msg,color):
	var which=bulletin_kind(msg,color)
	if game.armed!="":return game.armed
	if which=="alarm":return "alarm"
	if which=="notice":return "lantern" if campaign.mission else "notice"
	if discovery.scouting():return "airship"
	if game.casting and game.casting.id!="":return game.casting.id
	if game.fleet and game.fleet.current:return "airship" if game.fleet.selected() and game.fleet.selected().air else "skiff"
	if campaign.mission and msg==campaign.hint():return "lantern"
	return ""
func wrap_words(f,s,sz,limit):
	var lines=[]
	var line=""
	for entry in s.split(" ",false):
		var candidate=entry if line=="" else line+" "+entry
		if line!="" and width(f,candidate,sz)>limit:
			lines.append(line)
			line=entry
		else:line=candidate
	if line!="":lines.append(line)
	return lines
# These are evaluated for one hovered command, never the entire deck.
func queue_help(id,can_add):
	var wait_time=.0
	var last=-1
	var delay=0
	var pace:float=game.tribes.pace(game.me)
	for j in game.training.size():
		var job=game.training[j]
		wait_time+=maxf(.0,job.left)/pace
		if job.role==id:
			last=j
			delay=ceili(wait_time)
	if last>=0:
		if game.armed!="":return "Cancel targeting first, then right-click to remove the last one queued."
		var queue="Queue %d of %d, ready in %ds. "%[last+1,game.training.size(),delay]
		var who=game.training[last]
		if game.mana>=150. and who.wood==0:return queue+"Right-click to cancel. No refund at full light."
		if game.mana+who.light>150.:return queue+"Right-click to cancel. Refunds stop at 150 light."
		return queue+"Right-click to cancel for a refund."
	if can_add and wait_time>0:return "Training starts in %ds."%ceili(wait_time)
	return ""
func barrier(item,why):
	var g=game
	if why=="Complete a hall first." and g.village:
		for s in g.village.sites:
			if s.team==game.me and s.kind=="hall" and s.state=="building":return "Wait for your hall to be finished."
		return "Build a hall first (Shift + 2)."
	if why=="Build a dye house first." and g.village:
		for s in g.village.sites:
			if s.team==game.me and s.kind=="dyehouse" and s.state=="building":return "Wait for your dye house to be finished."
		return "Build a dye house first (Shift + 7)."
	if why.begins_with("No free beds."):return "No free beds. "+orders.bed_help()+"."
	if why.begins_with("You need") and why.ends_with("light."):
		return "You need %d more light."%maxi(1,ceili(g.light_cost(A.ACTIONS.find_key(item))-g.mana))
	if why.begins_with("You need") and why.ends_with("timber.") and g.village:
		return "You need %d more timber."%maxi(1,item.wood-g.village.wood[g.me])
	return why
# The key belongs on its own baseline against the far edge. The left
# shoulder joins the actual action, even for the bottom row in a full list.
func close_paper():
	paper_id=""
	paper_age=.0
	paper_alpha=.0
	tip_lines.clear()

func show_paper():
	# One piece of parchment across neighbouring items. Never move or
	# delay the type. A click settles the paper on that same frame.
	if hint!="":
		paper_id=hint
		paper_age=.115 if rail.pressure(hint)>.0 else minf(.115,paper_age+rail.dt)
		paper_alpha=lerpf(.74,1.,smoothstep(.0,.115,paper_age))
	else:
		var g=game
		var active=g.armed!="" or g.drag!=null or g.rotating or rail.held!="" or rail.hover!="" or rail.pressure(paper_id)>.0
		# The company strip of a mixed group is nearly always up. Only a strip
		# that lies over the sheet cuts its short exit.
		var covered=orders.context.intersects(paper_box) or discovery.current!="" or (g.lesson and g.lesson.active)
		paper_alpha=maxf(.0,paper_alpha-rail.dt/.085)
		if paper_alpha<=.0 or active or covered or !button_at(paper_id).has_area():
			close_paper()
			return
	# The live button under the mouse always decides input. Fading out
	# here never retains a hot rectangle or delays the next command.
	tooltip(paper_id)
	if last_note.has_area():paper_box=last_note

func note_ink(color):
	# Balance the darker paper by deepening the pigment on arrival.
	return Color(color*paper_alpha,1.) if hint!="" else Color(color,paper_alpha)

func note_heading(title0,key,anchor):
	rail.gold.note(last_note,anchor,paper_alpha)
	var x=last_note.position.x+16
	var y=last_note.position.y
	var room=last_note.size.x-32
	if key!="":
		var key_w=ceilf(width(bold,key,15))
		room-=key_w+24
		var split=last_note.end.x-16-key_w-12
		rect(split,y+12,1,16,Color(rail.UMBER,.45*paper_alpha))
		rect(split+1,y+12,1,16,Color(rail.BUTTER*rail.gold.rim_tint,.8*paper_alpha))
		label(bold,key,last_note.end.x-16,y+26,15,note_ink(rail.gold.PLUM),2)
	label(carved if skinned else face,title0,x,y+28,21 if skinned else 22,note_ink(rail.INK),0,room)
func note_rule(y):
	rect(last_note.position.x+16,y,last_note.size.x-32,1,Color(rail.UMBER,.35*paper_alpha))
	rect(last_note.position.x+16,y+1,last_note.size.x-32,1,Color(rail.BUTTER*rail.gold.rim_tint,.9*paper_alpha))

# These two permanent shortcuts are not cards. They have no deck,
# cooldown or price, and remain discoverable in every match.
func shortcut_tip(id):
	var g=game
	var oracle=id=="oracle"
	var there=oracle and rail.at_oracle()
	var heading="Oracle Basin" if oracle else "Guard a campfire"
	var key=("Space" if there else "Key G") if oracle else ""
	var message="Set a campfire on dry ground. Your group gathers to guard it. Give them a new order to leave."
	var reason=""
	if oracle:
		if there:message="Click again to return to your hearth."
		elif campaign.mission:message="Watch the four tribes at the statue. Click again to return home."
		else:message="Watch the battle at the statue. Support blue with Skyfire, Firestorm or Poison Cloud. Click again to return home."
	elif A.ACTIONS.has(id) and g.armed!=id:reason=g.shows(id)
	var span=292.
	var lines=wrap_words(pen,message,16,span)
	var blocked=wrap_words(bold,reason,15,span)
	var gap=ceilf(pen.get_height(16))+1.
	var length0=48.+gap*(lines.size()+blocked.size())+(4. if !blocked.is_empty() else .0)
	var top=roundf(clampf(button_at(id).get_center().y-length0*.5,210. if g.testing else 62.,size.y-length0-18.))
	last_note=Rect2(239,top,span+32.,length0)
	note_heading(heading,key,button_at(id).get_center().y)
	note_rule(top+33)
	var y=top+35
	tip_lines.clear()
	for line in lines:
		label(pen,line,255,y+pen.get_ascent(16),16,note_ink(rail.quiet_ink()),0,span)
		tip_lines.append(line)
		y+=gap
	if !blocked.is_empty():y+=4
	for line in blocked:
		label(bold,line,255,y+bold.get_ascent(15),15,note_ink(rail.warning_ink()),0,span)
		y+=gap
	line_bottom=y

func tooltip(id):
	if id in ["oracle","campfire"]:
		shortcut_tip(id)
		return
	var g=game
	var item=A.ACTIONS[id]
	var slot=A.slot(id,g.expedition)
	if slot.x<0:return
	var center=seal_cell(slot.y).get_center()
	var w=minf(336.,size.x-264.)
	if w<150:return
	var limit=w-32
	var pace:float=g.tribes.pace(g.me) # gates of a shared match make it quicker
	var locked=lock_on(id)
	var why=g.shows(id) if locked=="" else locked
	var cost=str(g.light_cost(id))+" light" if item.light else "No cost"
	if g.light_cost(id)<item.light:cost+=" at your boatyard"
	if g.expedition and item.get("wood",0)>0:cost+="   •   "+str(item.wood)+" timber"
	var project=g.expedition and item.kind in ["build","upgrade"]
	var carpenter=id=="lodge" and !g.expedition
	if item.get("duration",0)>0 and !project and !carpenter:
		cost+="   •   "+str(ceili(item.duration/pace))+"s"+(" training" if item.kind=="train" else " build")
	if item.cool:cost+="   •   "+str(int(item.cool))+"s cooldown"
	if g.testing:cost="Free in test mode"
	var explanation=item.tip if g.expedition else item.get("quick",item.tip)
	if g.testing and !g.expedition and id=="lodge":explanation="Add four beds near home. Free guardians arrive faster."
	var body=wrap_words(pen,explanation,16,limit)
	var price=wrap_words(bold,cost,15,limit)
	var extra=[]
	if id=="lookout":
		var home_count=Settlement.standing_lookouts(g,g.me)
		extra.append("Home lookouts   %d/%d"%[home_count,Settlement.LOOKOUT_LIMIT])
		if g.village:
			var slots=0
			for i in g.gates.size():
				if g.tribes.holds(g.me,g.gates[i]) and !g.village.gate_post(i):slots+=1
			extra.append("Held gates with room for an outpost   %d"%slots)
	if !g.testing and locked=="":
		if carpenter:extra.append(str(int(item.duration))+"s work plus travel")
		if project:
			var solo=ceili(item.duration/(pace*g.village.build_rate(1)))
			var pair=ceili(item.duration/(2.*pace*g.village.build_rate(2)))
			extra.append_array(wrap_words(bold,"1 builder %ds  •  2 builders about %ds"%[solo,pair],14,limit))
		if item.kind=="train":
			extra.append_array(wrap_words(bold,queue_help(id,why==""),14,limit))
		if g.tide and !g.shared and !campaign.mission and item.get("wood",0)>0 and why=="":
			var left=g.village.wood[g.me]-item.wood
			if left<=g.tide.PRICE:
				var gate=g.gates[g.tide.mark].name
				extra.append_array(wrap_words(bold,"%d timber left. %s needs %d."%[left,gate,g.tide.PRICE],14,limit))
	if item.kind=="spell" and id!="slack":extra.append("Range %d steps, more from a hill"%item.range)
	if item.kind=="spell" and !g.testing and locked=="":
		var held_note=Worship.seal_note(g,id)
		if held_note!="":extra.append_array(wrap_words(bold,held_note,14,limit))
	var warning=wrap_words(bold,barrier(item,why),15,limit)
	var pitch=ceilf(pen.get_height(16))+1.
	var compact=ceilf(bold.get_height(15))+1.
	var h=42+body.size()*pitch+(price.size()+extra.size()+warning.size())*compact+19
	if !extra.is_empty():h+=6
	if why!="":h+=6
	var y0=roundf(clampf(center.y-h*.5,206. if g.testing else 62.,size.y-h-18.))
	last_note=Rect2(239,y0,w,h)
	tip_lines.clear()
	var key=A.shortcut(id,g.expedition)
	if key.length()==1:key="Key "+key
	note_heading(item.title,key,center.y)
	var baseline=y0+35
	for line in price:
		label(bold,line,255,baseline+bold.get_ascent(15),15,note_ink(rail.quiet_ink()),0,limit)
		baseline+=compact
	note_rule(baseline+2)
	baseline+=7
	for line in body:
		label(pen,line,255,baseline+pen.get_ascent(16),16,note_ink(rail.INK),0,limit)
		tip_lines.append(line)
		baseline+=pitch
	if !extra.is_empty():baseline+=6
	for line in extra:
		label(bold,line,255,baseline+bold.get_ascent(14),14,note_ink(rail.blue_ink()),0,limit)
		baseline+=compact
	if why!="":baseline+=6
	for line in warning:
		label(bold,line,255,baseline+bold.get_ascent(15),15,note_ink(rail.warning_ink()),0,limit)
		baseline+=compact
	line_bottom=baseline
