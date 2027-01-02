extends Control

# Multiplayer as the player sees it: name and code, the room, loading, waiting,
# leaving, watching and the shared result. It talks to net/match_link.gd and
# draws with the menu kit of the title, on a layer of its own above everything
# but the pointer. lobby_pages.gd draws the pages before a
# match, lobby_room.gd the room, lobby_match.gd those during and after it.
#
# What the rules of a shared match tell it (all optional, on the step it happens):
#   beaten(row, by)          a tribe is out. by: the row that did it, or -1
#   decide(winners, rows)    the match is decided, before main.gd finish().
#                            winners: alliance numbers. One: they win. More, or
#                            none: a draw between them. rows: for every row a
#                            Dictionary with any of the NUMBERS of lobby_match.gd
const W=preload("res://net/wire.gd")
const Link=preload("res://net/match_link.gd")
const Online=preload("res://net/online.gd")
const Field=preload("res://net/lobby_field.gd")
const Build=preload("res://net/build_check.gd")
const Looks=preload("res://looks.gd")
const Rules=preload("res://rules.gd")
const Bots=preload("res://net/bots.gd")
const Hud=preload("res://hud.gd")
const TRIBES=["Azure","Ember","Fern","Ochre"]
const HUES=["blue","red","green","gold"]
const PAINT=[Color("3f8df0"),Color("e65a3e"),Color("56b850"),Color("e9b23c")]
# The menu kits draw through these names, as they do on the HUD.
const PALE=Hud.PALE
const HONEY=Hud.HONEY
const SHELL=Hud.SHELL
const BRASS=Hud.BRASS
const JADE=Hud.JADE
const RED=Hud.RED
const UMBER=Hud.UMBER
const QUIET=Color("93a3a2")
var g
var game
var h
var book=self
var brush:CanvasItem=self
var font
var strong
var face
var page=""
var focus=-1
var buttons=[]
var metrics=[]
var cursor=Vector2.ZERO
var kits={}
var kit:
	get:
		var file="res://slate.gd" if Looks.on("ui_menus") else "res://sea_glass.gd"
		if !kits.has(file):kits[file]=load(file).new(self)
		return kits[file]
var pages
var room
var ends

var link
var online=Online.ADDRESS # "" when this copy has no relay on the Internet
var route:String:                            # where rooms are: nobody has to choose
	get:return online if online!="" else "lan"
var view=""               # "" "home" "room" "loading" "result" "over"
var asking=""             # "" "leave" "exit": the question before leaving a match, "room": before closing a room with friends in it
var person
var room_code
var typing=""             # "" "name" "code": the field that gets the keys
var marked=""             # the control the keyboard is on
var given=""              # the name a new player has until there is one of his own
var note=""               # why something did not work
var note_until=0
var note_rev=-1           # the table a refusal was said about, -1: it stays until its time is over
var copied_until=0
var fresh_code=0
var answered=-1           # the table this guest already said Ready to
var answered_at=0
var solo=false            # Skirmish: a room only on this PC, all others are computers
var holding=false         # the guest took Ready back on purpose
var acted=["",0]
var opened_at=0
var dragging=""
var setup={}
var story=[]              # beaten tribes: {t, row, by}
var out=[-1.,-1.,-1.,-1.] # when each tribe was beaten
var report={}
var gone=[false,false,false,false]
var staying=false         # back to the room: the world goes, the room stays
var quitting=false
var wait_text=""
var wait_since=0
# Tests put their own here.
var make_link=func():return Link.new()
var atlas=null:
	set(to):
		atlas=to
		shelf={}
		known={}
var shelf={}              # places -> maps, asked for once
var known={}              # id -> all that shared_maps.gd says about it
var wheel_at=0
var board=null            # a clipboard of its own in test runs

func _init(main):
	g=main
	game=main
	h=g.hud
	font=h.font
	strong=h.strong
	face=h.face
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if OS.get_cmdline_user_args().has("--test-run"):board=""
	person=Field.new("name",paste,copy)
	room_code=Field.new("code",paste,copy)
	person.put(g.settings.player_name)
	if ResourceLoader.exists("res://net/shared_maps.gd"):atlas=atlas_of(load("res://net/shared_maps.gd"))
	pages=preload("res://net/lobby_pages.gd").new(self)
	room=preload("res://net/lobby_room.gd").new(self,pages)
	ends=preload("res://net/lobby_match.gd").new(self)
	visible=false

func copy(text):
	if board==null:DisplayServer.clipboard_set(text)
	else:board=text

func paste()->String:return DisplayServer.clipboard_get() if board==null else board

# --- What the kits and pages ask for ----------------------------------------

func family(names,bold=400):return h.family(names,bold)
func width(f,t,sz):return f.get_string_size(str(t),HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x
func rect(x,y,w,tall,c):draw_rect(Rect2(x,y,w,tall),c)
func pip(p,k,c):draw_colored_polygon(PackedVector2Array([p+Vector2(0,-3.5*k),p+Vector2(3.5*k,0),p+Vector2(0,3.5*k),p+Vector2(-3.5*k,0)]),c)

func label(f,t,x,y,sz,c,align=0,limit=-1):
	t=str(t)
	if t=="":return
	var long0=width(f,t,sz)
	while limit>0 and long0>limit and sz>11:
		sz-=1
		long0=width(f,t,sz)
	var p=Vector2(x-long0*align*.5,y).round()
	draw_string(f,p,t,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,c)
	if board!=null:metrics.append([t,Rect2(p-Vector2(0,f.get_ascent(sz)),Vector2(long0,f.get_height(sz))),sz,limit])

func hot(id,bounds):
	if marked!="":return marked==id
	return bounds.has_point(cursor)

func button_at(id):
	for pair in buttons:
		if pair[0]==id:return pair[1]
	return Rect2()

func tell(text:String,ms=6000,rev=-1):
	note=text
	note_rev=rev
	note_until=Time.get_ticks_msec()+ms

func said()->String:return note if Time.get_ticks_msec()<note_until else ""

# --- Who is who -------------------------------------------------------------

func tribe(r:int)->String:return TRIBES[r]
func table()->Dictionary:return link.table if link else {}
func me()->int:return link.row if link else -1

# The name on a row. A computer player has none of its own.
func who(r:int)->String:
	var t=setup if g.shared and !setup.is_empty() else table()
	if t.is_empty():return ""
	return str(t.names[r]) if t.seats[r]>=0 else "Computer"

# Waiting for Kim says little on a map of colours, so the tribe stands beside it.
func with_tribe(names:String)->String:
	var out0=[]
	for n in names.split(", "):
		var r=table().names.find(n) if table().has("names") else -1
		out0.append("%s (%s)"%[n,tribe(r)] if r>=0 else n)
	return ", ".join(out0)

# --- Maps -------------------------------------------------------------------

# The map list may be static functions or need an object.
func atlas_of(script):
	for m in script.get_script_method_list():
		if m.name=="list" and !(m.flags&METHOD_FLAG_STATIC):return script.new()
	return script

func maps(size0:int)->Array:
	if !shelf.has(size0):shelf[size0]=atlas.list(size0) if atlas else []
	return shelf[size0]

func map_of(id:String)->Dictionary:
	if id=="":return {}
	for n in [2,3,4]:
		for m in maps(n):
			if m.id==id:return m
	return {}

# Homes, gates and country, straight from the map itself.
func facts(id:String)->Dictionary:
	if !known.has(id):
		var can:bool=atlas!=null and id!="" and (atlas is GDScript and atlas.get_script_method_list().any(func(m):return m.name=="find") or !(atlas is GDScript) and atlas.has_method("find"))
		known[id]=atlas.find(id) if can else {}
	return known[id]

# The same answer stops the Start button and the start itself.
func map_fault(t:Dictionary)->String:
	if map_of(str(t.map)).is_empty():return "This map is not available. Choose another one."
	if map_of(str(t.map)).size!=t.size:return "This map has %d places. Choose another one."%map_of(str(t.map)).size
	return ""

func pick_size(n:int):
	var list=maps(n)
	if list.is_empty():return
	# The number that is lit already changes nothing: map and Ready stay.
	if link.table.size==n and map_of(str(link.table.map)).get("size",0)==n:return
	if link.table.size!=n and !link.set_option("size",n):
		if link.problem!="":tell(link.problem,6000,link.table.rev)
		return
	link.set_option("map",list[0].id)
	if solo:link.fill_bots()

func pick_map(id:String):
	var m=map_of(id)
	if m.is_empty() or id==link.table.map:return
	if m.size!=link.table.size:link.set_option("size",m.size)
	if m.size==link.table.size:link.set_option("map",id)
	if solo:link.fill_bots()

func turn_map(way:int):
	var list=maps(link.table.size)
	if list.size()<2:return
	var at=0
	for i in list.size():
		if list[i].id==link.table.map:at=i
	link.set_option("map",list[posmod(at+way,list.size())].id)

# Different rules, maps or army code would drift apart, so they never meet.
func build_mark()->String:
	return Build.text(h.version_text,str(atlas.digest()).left(10) if atlas else "none")

func rules()->Dictionary:
	Rules.on("slack")
	var now=Rules.table.duplicate()
	now.slack=false
	now[Bots.RULE]="normal"
	return now

# How strong the computer players are, one word for the whole room.
func strength()->String:
	return Bots.named(link.table.rules if link and link.table.get("rules") is Dictionary else {})

func turn_strength(way:int):
	var words=Bots.LEVELS.keys()
	link.set_option(Bots.RULE,words[posmod(words.find(strength())+way,words.size())])

# --- Opening and closing ----------------------------------------------------

func available()->bool:return g.store_id[0]!=""

func covering()->bool:
	return asking!="" or view!="" and !(view=="result" and (g.photo or g.ending_alpha()<.8))

# A page or a question is always seen, also when photo mode (F10) hid everything.
func unveil():
	if !g.photo:return
	g.photo=false
	h.visible=true

func show_view(to:String):
	if to!="":unveil()
	if to!="room":room.forget()
	if to=="loading":room.sheet.rest()
	view=to
	marked=""
	typing=""
	dragging=""
	opened_at=Time.get_ticks_msec()
	acted=["",0]
	g.drag=null
	g.rotating=false
	h.queue_redraw()

func open():
	if !available() or g.booting:return
	note_until=0
	room_code.put("")
	person.put(g.settings.player_name)
	given=""
	if person.text=="":person.put(spare_name())
	show_view("home")
	if given!="":edit("name")

# Nobody has to think of a name before the first match: the code alone is enough.
func spare_name()->String:
	var dice=RandomNumberGenerator.new()
	dice.randomize()
	given="Player %d"%dice.randi_range(10,99)
	return given

func leave_home():
	keep_name()
	person.put(g.settings.player_name)
	room_code.put("")
	note_until=0
	drop_link()
	show_view("")

func drop_link():
	if link:
		for s in [[link.changed,changed],[link.started,begin],[link.ended,ended]]:
			if s[0].is_connected(s[1]):s[0].disconnect(s[1])
		link.leave()
	link=null
	g.link=null
	solo=false

func edit(field:String):
	if typing=="name" and field!="name":keep_name()
	typing=field
	marked=""
	if field!="":line_of(field).all()

func line_of(field:String):return person if field=="name" else room_code

# Saved only when it is a real change and a name the room accepts. What others
# in a room see beside it is never saved.
func keep_name()->bool:
	var fault=W.name_fault(person.text)
	if fault!="":return false
	person.put(person.text.strip_edges())
	g.settings.rename(person.text)
	return true

func name_fault()->String:
	var fault=W.name_fault(person.text)
	return fault if fault!="" and (typing!="name" or person.text!="") else ""

# The gold button on the first page. Enter does what it says.
func main_action()->String:
	if asking!="":return "stay"
	match view:
		"home":
			if busy():return "cancel"
			return "join" if room_code.text!="" or typing=="code" else "host"
		"room":return "go"
		"result":return "again" if link and link.state in ["playing","lobby"] else "title"
		"over":return "home"
		"loading":return ""
	return ""

func busy()->bool:return link!=null and link.state=="opening"

func ready_to_go()->bool:
	if !keep_name():
		edit("name")
		person.note=W.name_fault(person.text)
		return false
	if g.install.check(g.store_id[1],g.store_id[0])=="":
		tell("The original game was not found. Go back and choose its folder.")
		return false
	return true

func fresh_link():
	drop_link()
	link=make_link.call()
	link.version=build_mark()
	link.map_check=map_fault
	link.changed.connect(changed)
	link.started.connect(begin)
	link.ended.connect(ended)
	g.link=link
	setup={}
	report={}
	note_until=0

func host(alone=false):
	if busy() or !ready_to_go():return
	fresh_link()
	solo=alone
	# Nobody can come in: this PC alone, and no question from the firewall.
	if solo:link.bind_address="127.0.0.1"
	if !link.host(person.text,"lan" if solo else route):
		tell(link.problem)
		drop_link()
		return
	typing=""
	marked=""
	link.set_option("mode","shared")
	link.set_option("rules",rules())
	for n in [4,3,2]:
		if !maps(n).is_empty():
			pick_size(n)
			break
	if solo:link.fill_bots()
	changed()

# The last character of a code opens the room. Nobody has to press Join too.
func whole_code(before:int):
	if view=="home" and !busy() and room_code.fed!=before and W.clean_code(room_code.text)!="":
		g.mixbus.fx("click",.4)
		if person.text.strip_edges()=="":person.put(spare_name())
		join()

# A complete code finds its own way, wherever the keys go. Only a word that is
# pasted over the own name stays a name, also one with six fitting letters.
func finds_way(e)->bool:
	var paste0:bool=e.ctrl_pressed and !e.alt_pressed and KEY_V in [e.keycode,e.physical_keycode] or e.shift_pressed and e.keycode==KEY_INSERT
	if !paste0 or view!="home" or busy() or typing=="code" or W.clean_code(paste())=="":return false
	return typing=="" or person.text!="" and (person.text==given or person.picked()=="")

func take_code():
	edit("code")
	var before=room_code.fed
	room_code.insert(paste())
	whole_code(before)

# A guest is ready on arrival and after every change of the host, until the
# player takes it back. Said again when it got lost with the line.
func say_ready():
	if holding or view!="room" or !link or link.hosting or link.state!="lobby" or me()<0:return
	if answered==link.table.rev and (link.table.ready[me()] or Time.get_ticks_msec()-answered_at<4000):return
	if link.table.ready[me()] or link.set_ready(true):
		if !link.table.ready[me()]:answered_at=Time.get_ticks_msec()
		answered=link.table.rev

func join():
	if busy() or !ready_to_go():return
	var fault=W.code_fault(room_code.text)
	if fault!="":
		edit("code")
		room_code.note=fault
		return
	fresh_link()
	answered=-1
	holding=false
	link.online=online
	if !link.join(person.text,room_code.text,route):
		tell(link.problem)
		drop_link()
		return
	typing=""
	marked=""

# --- News from the link -----------------------------------------------------

func changed():
	if !link:return
	if link.state=="lobby" and view=="home":
		room_code.put("")
		fresh_code=Time.get_ticks_msec()
		show_view("room")
	if view=="room" and link.state=="ended":asking=""
	room.news()
	if g.shared and link.table.has("gone"):
		for r in 4:
			if link.table.gone[r] and !gone[r]:
				gone[r]=true
				if r!=me() and report.is_empty():g.inform("%s left. The computer plays %s now."%[who(r),tribe(r)],7.)

func ended(reason:String):
	if view=="home" or view=="room":
		asking=""
		var lookup:bool=view=="home" and !link.hosting if link else false
		if view=="room":show_view("home")
		drop_link()
		if lookup and room_code.text!="":edit("code")
		tell(reason if reason!="" else "The room was closed.",20000)
		return
	if !report.is_empty() or quitting:return
	if view!="loading" or !g.booting:
		asking=""
		show_view("over")
	note=reason

func begin(start:Dictionary):
	setup=start
	story=[]
	out=[-1.,-1.,-1.,-1.]
	gone=[false,false,false,false]
	report={}
	asking=""
	quitting=false
	h.book.leave()
	show_view("loading")
	while g.booting:await get_tree().process_frame
	await g.begin_shared(link,setup)
	if staying:return
	if quitting:
		await to_title()
	elif link==null or link.state in ["off","ended"]:
		if !g.shared:note="The match could not be built. The original game was not found."
		show_view("over")

func to_title(then=""):
	quitting=true
	drop_link()
	asking=""
	while g.booting:await get_tree().process_frame
	await g.return_to_title()
	quitting=false
	setup={}
	report={}
	show_view(then)

# Leaving frees the seat at once, then the world is put away.
func leave_match():
	asking=""
	if quitting or staying:return
	var loading:bool=view=="loading" and g.booting
	quitting=true
	if link:link.leave()
	if !loading:to_title()

func back_to_room():
	if !link or link.state in ["off","ended"]:
		await to_title("home")
		tell("The room is closed.",20000)
		return
	if link.hosting and link.state=="playing" and !link.again():
		tell("The room is not reachable right now. Try again.")
		return
	drop_world()

# The world goes, the room stays.
func drop_world(why=""):
	staying=true
	asking=""
	h.book.leave()
	show_view("loading")
	await g.return_to_title()
	staying=false
	setup={}
	report={}
	if link and link.state!="off" and link.state!="ended":
		show_view("room")
		if why!="":tell(why,12000)
	else:
		var text="The room was closed."
		if link and link.reason!="":text=link.reason
		drop_link()
		show_view("home")
		tell(text,20000)

# The window is being closed. During a match the question comes first, and the
# world goes on behind it. Closing twice closes.
func hold_exit()->bool:
	if !g.shared or !link or link.state!="playing" or !report.is_empty() or asking=="exit":return false
	ask("exit")
	return true

func leave_room():
	drop_link()
	show_view("home")

func ask(what:String):
	if g.state=="pause":g.pause_game()
	h.book.leave()
	unveil()
	marked=""
	asking=what
	opened_at=Time.get_ticks_msec()
	acted=["",0]
	g.drag=null
	g.rotating=false

# The game ends: the seat is freed and the name is kept.
func closing():
	if view=="home":keep_name()
	drop_link()

# --- The match --------------------------------------------------------------

func beaten(row:int,by:int=-1):
	if row<0 or row>3 or out[row]>=0.:return
	out[row]=g.elapsed
	story.append({"t":g.elapsed,"row":row,"by":by})
	if row==me():
		g.cancel_target() # a building in hand is put away
		g.tribes.tell(g.me,"Your hearth has fallen.",7.)
	else:g.tribes.tell(g.me,ends.fate(story.back())+".",7.)

func decide(winners:Array,rows:Array=[]):
	if !report.is_empty():return
	report={"winners":winners,"rows":rows,"t":g.elapsed}
	if link:link.finish()

# From main.gd finish(). Rules that know two sides only end here as well.
func decided(won:bool):
	asking=""
	if report.is_empty() and !setup.is_empty():
		var other=setup.alliances[0]
		for r in 4:
			if (setup.seats[r]>=0 or setup.bots[r]) and setup.alliances[r]!=setup.alliances[0]:other=setup.alliances[r]
		decide([setup.alliances[0] if won else other])

# --- Every frame ------------------------------------------------------------

func _process(_dt):
	cursor=g.cursor
	if g.shared and view=="" and g.state in ["won","lost"] and !report.is_empty() and !quitting:show_view("result")
	if view=="loading" and !g.booting and !quitting and !staying and link and link.state=="playing":
		show_view("")
		g.inform("The match begins.",3.)
	# The link went back to the room without a result, for example because the
	# start did not reach everyone. A world still being built is finished first.
	if g.shared and view in ["loading",""] and !g.booting and !quitting and !staying and report.is_empty() and link and link.state=="lobby":
		drop_world("The start did not reach everyone. Try again." if link.hosting else "The match was stopped. Everyone is back in the room.")
	say_ready()
	var w="" if !link or !g.shared or link.state!="playing" or !report.is_empty() else link.waiting_for()
	var now=Time.get_ticks_msec()
	if w!="":
		if wait_text=="":wait_since=now
		wait_text=w
	elif wait_text!="" and now-wait_since>900:wait_text=""
	var wanted:bool=(covering() or view=="result" or ends.wanted()) and !g.photo
	if visible!=wanted:visible=wanted
	if visible:queue_redraw()

func _draw():
	buttons.clear()
	metrics.clear()
	self_modulate.a=1.
	var mid=(size*.5).round()
	if asking!="":
		if asking=="room" and view=="room":
			# The room stays in sight behind the question, but nothing in it answers.
			var at=cursor
			var born=kit.get("born")
			cursor=Vector2(-999,-999)
			if born!=null:kit.born=-99.
			room.draw(mid,true)
			if born!=null:kit.born=born
			cursor=at
			metrics.clear()
		else:ends.banner()
		buttons.clear()
		ends.question(mid)
	else:
		match view:
			"home":pages.home(mid)
			"room":room.draw(mid)
			"loading":pages.loading(mid)
			"result":ends.result(mid)
			"over":ends.over(mid)
			"":ends.banner()
	draw_set_transform(Vector2.ZERO)
	if marked!="":
		var r=button_at(marked)
		if r.has_area():kit.focus(r)
		else:marked=""

# --- Keys and mouse ---------------------------------------------------------

# From main.gd, before anything else sees the key. true: it was ours.
func event(e)->bool:
	if e is InputEventKey:
		if !covering():return false
		if e.keycode==KEY_F11 or e.alt_pressed and !e.ctrl_pressed and e.keycode in [KEY_ENTER,KEY_F4] or view=="result" and e.keycode==KEY_F10:return false
		if e.pressed:key(e)
		return true
	if e is InputEventMouseMotion:
		if dragging!="" and typing==dragging:line_of(typing).move(pages.letter_at(typing,e.position),true)
		return covering()
	if e is InputEventMouseButton:
		if !e.pressed:
			dragging=""
			return covering()
		cursor=e.position
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			if covering():wheel(e.position,-1 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1)
			return covering()
		if covering():
			press(e.position,e.button_index,e.shift_pressed,e.double_click)
			return true
		if visible and ends.bar.has_point(e.position):
			press(e.position,e.button_index)
			return true
	return false

func press(p:Vector2,b:int,shift=false,twice=false):
	if b not in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:return
	marked=""
	for pair in buttons:
		if !pair[1].has_point(p):continue
		var id=pair[0]
		# A double click is one click. The first half can put another button in the
		# same place: Start where Fill with computers was, Cancel where Paste was.
		if twice and !turns(id) and id not in ["name","code"]:return
		if id in ["name","code"]:
			if b!=MOUSE_BUTTON_LEFT:return
			var line=line_of(id)
			if typing!=id:edit(id)
			elif twice:line.all()
			else:
				line.move(pages.letter_at(id,p),shift)
				dragging=id
			return
		if typing!="":edit("")
		if b==MOUSE_BUTTON_LEFT:act(id,-1 if turns(id) and p.x<pair[1].get_center().x else 1)
		elif turns(id):act(id,-1)
		return
	if typing!="":edit("")

# Left half and right click go back, right half goes on, and so does the wheel.
func turns(id:String)->bool:return id.begins_with("team_") or id in ["map","computer"]

# Over the map, its row of small maps or the numbers above it: the next map.
func wheel(p:Vector2,way:int):
	var now=Time.get_ticks_msec()
	if now-wheel_at<90:return
	for pair in buttons:
		if !pair[1].has_point(p):continue
		var id="map" if pair[0].begins_with("pick_") or pair[0].begins_with("size_") else pair[0]
		if !turns(id):return
		wheel_at=now
		marked=""
		act(id,way)
		return

func key(e):
	var code=e.keycode
	if finds_way(e):
		take_code()
		return
	if typing!="" and code not in [KEY_TAB,KEY_ENTER,KEY_KP_ENTER,KEY_ESCAPE,KEY_UP,KEY_DOWN]:
		var before=room_code.fed
		line_of(typing).key(e)
		if typing=="code":whole_code(before)
		return
	if e.echo and code not in [KEY_TAB,KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT,KEY_PAGEUP,KEY_PAGEDOWN]:return
	match code:
		KEY_ESCAPE:back()
		KEY_TAB:walk(-1 if e.shift_pressed else 1)
		KEY_UP:walk(-1)
		KEY_DOWN:walk(1)
		KEY_LEFT,KEY_RIGHT:
			var way=1 if code==KEY_RIGHT else -1
			if turns(marked):act(marked,way)
			elif marked=="" and button_at("map").has_area():act("map",way)
			else:walk(way)
		KEY_PAGEUP,KEY_PAGEDOWN:
			if button_at("map").has_area():act("map",1 if code==KEY_PAGEDOWN else -1)
		KEY_ENTER,KEY_KP_ENTER,KEY_SPACE:
			if marked!="":act(marked)
			elif code!=KEY_SPACE and main_action()!="cancel" and Time.get_ticks_msec()-opened_at>400:act(main_action())

func walk(way:int):
	if buttons.is_empty():return
	var at=-1
	var now=typing if typing!="" else marked
	for i in buttons.size():
		if buttons[i][0]==now:at=i
	at=(0 if way>0 else buttons.size()-1) if at<0 else posmod(at+way,buttons.size())
	var id=buttons[at][0]
	if id in ["name","code"]:edit(id)
	else:
		if typing!="":edit("")
		marked=id
	g.mixbus.fx("click",.17)

func back():
	g.mixbus.fx("click",.36)
	if asking!="":asking=""
	elif view=="home":
		if busy():act("cancel")
		else:leave_home()
	elif view=="room":act("leave_room")
	elif view=="loading":act("quit")

# One control, once. A second click of a double click never undoes the first.
func act(id:String,way=1):
	var now=Time.get_ticks_msec()
	if id=="" or quitting or staying or !button_at(id).has_area():return
	if acted[0]==id and now-acted[1]<350 and !turns(id):return
	acted=[id,now]
	if !turns(id):g.mixbus.fx("click",.4)
	else:g.mixbus.fx("click",.25)
	var r=int(id.right(1)) if id.right(1).is_valid_int() else -1
	if id.begins_with("pick_"):pick_map(id.substr(5))
	elif id.begins_with("team_"):link.set_alliance(r,room.next_side(link.table,r,way))
	elif id.begins_with("bot_"):link.set_bot(r,!link.table.bots[r])
	elif id.begins_with("size_"):pick_size(r)
	else:
		match id:
			"back":leave_home()
			"host":host()
			"skirmish":host(true)
			"join":join()
			"paste":take_code()
			"cancel":
				drop_link()
				note_until=0
			"copy":
				copy(link.code)
				copied_until=now+2200
			"map":turn_map(way)
			"computer":turn_strength(way)
			"go":
				if link.hosting:
					if !link.start_match() and link.problem!="":tell(link.problem,6000,link.table.rev)
				elif link.state=="lobby":
					holding=!holding
					link.set_ready(!holding)
			"fill":link.fill_bots()
			"apart":link.split_up()
			"kick":link.send_away(room.slow(link.table))
			"leave_room":
				# Alone, or a guest: nobody else is hurt, so nothing is asked.
				if link.hosting and range(1,4).any(func(k):return link.table.seats[k]>=0):ask("room")
				else:leave_room()
			"stay":asking=""
			"leave":
				if asking=="room":
					asking=""
					leave_room()
				elif asking=="exit":
					asking=""
					g.close_game()
				else:leave_match()
			"quit":leave_match()
			"ask":ask("leave")
			"again":back_to_room()
			"title":to_title()
			"home":to_title("home")
