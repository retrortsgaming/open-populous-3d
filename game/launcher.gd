extends "res://harbour.gd"

# The first page: it finds the original game, looks for a newer version, and
# starts the match. It wears the loading picture, so Play sails straight on.
signal play

const Updater=preload("res://updater.gd")
const Bank=preload("res://safe_slot.gd")
const ASK="This free game is for owners of the original. Choose the folder where it is installed (GOG, Steam or CD)."
const MAIN=Rect2(646,662,380,78)
const MORE=Rect2(691,759,290,44)
const LOOK=Rect2(1384,889,266,34)
const EXIT=Rect2(1612,16,44,40)

var updater=Updater.new()
var install=preload("res://install.gd").new()
var bank=Bank.new()
var owner_store=["",""]
var searched=false
var auto_look=true
var finishing=false
var hot=-1
var pressed=-1
var focus=-1
var clock=.0
var picker
var gone=false
var folder_note=""
var plain:SystemFont

static func options_path()->String:
	return "" if Bank.home()=="" else Bank.home()+"/launcher.cfg"

func _ready():
	super()
	# Georgia and Constantia draw a zero like the letter o.
	plain=SystemFont.new()
	plain.font_names=PackedStringArray(["Segoe UI","Helvetica Neue","Noto Sans","DejaVu Sans","Liberation Sans"])
	plain.font_weight=600
	mouse_filter=Control.MOUSE_FILTER_STOP
	focus_mode=Control.FOCUS_ALL
	add_child(updater)
	updater.changed.connect(queue_redraw)
	if finishing:
		install_new()
		return
	if updater.installing():
		updater.tell("ready","An update is being installed. The new version starts by itself.")
		await get_tree().create_timer(4.).timeout
		get_tree().quit()
		return
	var file=ConfigFile.new()
	if options_path()!="" and file.load(options_path())==OK:auto_look=file.get_value("launcher","look",true)==true
	if OS.get_cmdline_user_args().has("--updated"):
		updater.tell("latest","Version "+updater.current+" is installed.")
		updater.tidy()
	else:
		updater.tidy()
		if auto_look:updater.check()
	if OS.get_cmdline_user_args().has("--launcher-test"):self_test()
	search()

# OpenPopulous3D -- --launcher-test shot=<file.png>: shows this page, takes a
# picture, updates when a newer version is offered, and leaves. With the word
# press-play it sails on into the game.
func self_test():
	var from=Time.get_ticks_msec()
	while Time.get_ticks_msec()-from<15000 and (!searched or updater.state=="checking" or Time.get_ticks_msec()-from<2500):await get_tree().process_frame
	await RenderingServer.frame_post_draw
	for word in OS.get_cmdline_user_args():
		if word.begins_with("shot="):get_viewport().get_texture().get_image().save_png(word.substr(5))
	print("LAUNCHER original game: ",owner_store[0] if owned() else "not found",", button: ",main_words(),", update: ",updater.state," ",updater.note)
	if OS.get_cmdline_user_args().has("press-play"):act(0)
	elif updater.state=="found":fetch()
	else:get_tree().quit()

func search():
	owner_store=await updater.aside(func():return install.find_game(bank))
	searched=true
	queue_redraw()

func install_new():
	var good=await updater.finish()
	if updater.stuck: # stay, so that the player can read where the old files are
		get_tree().auto_accept_quit=true
		return
	await get_tree().create_timer(.6 if good else 6.).timeout
	updater.restart(["--updated"] if good else [])
	get_tree().quit()

func _process(dt):
	clock+=dt
	queue_redraw()

func owned():return owner_store[0]!=""
func busy():return updater.state in ["working","ready"]

func main_words():
	return "Play" if owned() or !searched else "Choose folder"

func more_words():
	match updater.state:
		"checking":return "Checking"
		"found":return "Update to "+updater.offer.version
		"working":return "Cancel" if updater.rate<.87 else "Installing"
		"ready":return "Restarting"
		"failed":return "Try again" if updater.offer.is_empty() or updater.retry else "Download page"
	return "Look for updates"

func usable(id):
	if finishing:return false
	if id==0:return searched and !busy()
	if id==1:return updater.state!="checking" and updater.state!="ready" and !(updater.state=="working" and updater.rate>=.87)
	return true

func act(id):
	if gone or !usable(id):return
	if id==0:
		if owned():
			gone=true
			play.emit()
		else:choose()
	elif id==1:
		match updater.state:
			"found":fetch()
			"working":updater.cancel()
			"failed":
				if updater.offer.is_empty():updater.check()
				elif updater.retry:fetch()
				else:OS.shell_open(updater.PAGE)
			_:updater.check()
	elif id==2:
		auto_look=!auto_look
		if options_path()!="":
			DirAccess.make_dir_recursive_absolute(Bank.home())
			var file=ConfigFile.new()
			file.set_value("launcher","look",auto_look)
			file.save(options_path())
	elif id==3:
		updater.cancel()
		get_tree().quit()
	queue_redraw()

func fetch():
	if await updater.install():
		await get_tree().create_timer(.5).timeout
		get_tree().quit()

func choose():
	if picker:return
	picker=FileDialog.new()
	picker.access=FileDialog.ACCESS_FILESYSTEM
	picker.file_mode=FileDialog.FILE_MODE_OPEN_DIR
	picker.use_native_dialog=true
	picker.title="Find Populous: The Beginning (CD, GOG or Steam)"
	add_child(picker)
	picker.dir_selected.connect(func(dir):
		owner_store=install.select_folder(dir,bank)
		folder_note="" if owned() else install.lacking(dir)
		close_picker())
	picker.canceled.connect(close_picker)
	picker.popup_centered_ratio(.66)

func close_picker():
	if picker:picker.queue_free()
	picker=null
	queue_redraw()

func spot(id)->Rect2:
	var k=minf(size.x/VIEW.x,size.y/VIEW.y)
	var room=size/k
	var r=[MAIN,MORE,LOOK,EXIT][id]
	# The buttons keep to the middle, the corner pieces to their corner.
	r.position.x+=(room.x-VIEW.x)*(.5 if id<2 else 1.)
	if id<3:r.position.y+=room.y-VIEW.y
	return r

func under(at:Vector2)->int:
	var k=minf(size.x/VIEW.x,size.y/VIEW.y)
	for id in 4:
		if spot(id).has_point(at/k):return id
	return -1

func _gui_input(event):
	if event is InputEventMouseMotion:
		hot=under(event.position)
		if hot>=0:focus=-1
		mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if hot>=0 and usable(hot) else Control.CURSOR_ARROW
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed:
			pressed=under(event.position)
			# The second half of a double click would press what the button has just become.
			if pressed==1 and event.double_click:pressed=-1
		else:
			var id=pressed
			pressed=-1
			if id>=0 and id==under(event.position):act(id)

func _unhandled_key_input(event):
	if !event.pressed or event.echo or picker:return
	match event.keycode:
		KEY_ESCAPE:act(1 if updater.state=="working" else 3)
		KEY_ENTER,KEY_KP_ENTER,KEY_SPACE:act(maxi(focus,0))
		KEY_TAB,KEY_DOWN,KEY_RIGHT:focus=(focus+1)%4
		KEY_UP,KEY_LEFT:focus=posmod(focus-1,4)
		_:return
	get_viewport().set_input_as_handled()

func carve(r:Rect2,cut:float)->PackedVector2Array:
	var a=r.position
	var b=r.end
	return PackedVector2Array([Vector2(a.x+cut,a.y),Vector2(b.x-cut,a.y),Vector2(b.x,a.y+cut),Vector2(b.x,b.y-cut),
		Vector2(b.x-cut,b.y),Vector2(a.x+cut,b.y),Vector2(a.x,b.y-cut),Vector2(a.x,a.y+cut)])

func loop(pts:PackedVector2Array,rgb:int,strength:float,width:float):
	pts.append(pts[0])
	draw_polyline(pts,ink(rgb,strength),width,true)

func plate(r:Rect2,cut:float,colours:Array):
	var pts=carve(r,cut)
	var tones=PackedColorArray()
	for p in pts:
		var v=(p.y-r.position.y)/r.size.y
		tones.append(ink(colours[0],1.).lerp(ink(colours[1],1.),v*2.) if v<.5 else ink(colours[1],1.).lerp(ink(colours[2],1.),v*2.-1.))
	draw_polygon(pts,tones)

func line(face,text:String,x:float,y:float,em:int,rgb:int,align=.5,shade=true):
	var span=face.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,em).x
	var p=Vector2(x-span*align,y)
	if shade:draw_string_outline(face,p+Vector2(0,1),text,HORIZONTAL_ALIGNMENT_LEFT,-1,em,5,ink(0x041324,.62))
	draw_string(face,p,text,HORIZONTAL_ALIGNMENT_LEFT,-1,em,ink(rgb,1.))
	return p.x

func main_button():
	var r=spot(0)
	var on=usable(0)
	var lit=on and (hot==0 or focus==0)
	if on and pressed==0 and hot==0:r.position.y+=2.
	loop(carve(Rect2(r.position+Vector2(0,3),r.size),16.),0x041323,.45,8.)
	draw_colored_polygon(carve(r,16.),ink(0x9e4512 if on else 0x404550,1.))
	loop(carve(r,16.),0x231627,1.,4.)
	loop(carve(r,16.),0xffdf6d if on else 0xaba891,1.,1.7)
	var face=r.grow(-5.)
	face.size.y-=3.
	plate(face,13.,([0xfff6b6,0xffdc58,0xffad27] if lit else [0xffed85,0xffcb43,0xf69a21]) if on else [0xe4d8b8,0xbab5a7,0x968d83])
	loop(carve(face,13.),0x652e16 if on else 0x444253,1.,2.)
	if on:
		# One slow glint along the upper edge.
		var x=face.position.x+16.+(face.size.x-92.)*(.5+.5*sin(clock*1.1))
		for i in 12:ray(0xffffff,.08*(6.-absf(i-5.5)),2.2,x+i*5.,face.position.y+2.,x+i*5.+5.)
	var mid=r.get_center()
	var words=main_words().to_upper()
	var em=36 if words.length()<6 else 27
	var base=mid.y+em*.34-1.
	line(typeface,words,mid.x,base+1.6,em,0xfff0a0,.5,false)
	line(typeface,words,mid.x,base,em,0x321920 if on else 0x4c4947,.5,false)
	for side in [-1.,1.]:
		var pts=PackedVector2Array()
		var dx=-8.*side
		for p in [Vector2(dx*.97,8),Vector2(-dx,8),Vector2(-dx,-8),Vector2(dx,-8),Vector2(dx,3.9),Vector2(-.48*dx,3.9),Vector2(-.48*dx,-3.7),Vector2(.46*dx,-3.7),Vector2(.46*dx,0),Vector2.ZERO]:
			pts.append(p.rotated(PI*.25)+Vector2(mid.x+side*150.,mid.y-1.))
		draw_polyline(pts,ink(0x9b4913 if on else 0x827668,1.),2.6,true)
	if focus==0:loop(carve(r.grow(5.),19.),0xfff5cc,1.,2.)

func more_button():
	var r=spot(1)
	var on=usable(1)
	var lit=on and (hot==1 or focus==1)
	var call=updater.state=="found"
	draw_colored_polygon(carve(r,9.),ink(0x263850 if lit else 0x041324,.94 if lit else .74))
	loop(carve(r,9.),0xffde77 if lit or call else (0xe7bd70 if on else 0x879da8),1.,1.8 if lit or call else 1.2)
	var mid=r.get_center()
	var words=more_words()
	if !on and updater.state in ["checking","working","ready"]:words+=".".repeat(1+int(clock*2.)%3)
	line(plain,words,mid.x,mid.y+7.,19,0xffdc73 if lit or call else (0xfff0cc if on else 0xb7c9cf),.5,false)
	if focus==1:loop(carve(r.grow(5.),12.),0xfff5cc,1.,2.)

func owner_line():
	var mid=spot(0).get_center().x
	var y=spot(0).position.y-26.
	var tall=!owned() and searched
	var width=maxf(520.,(40. if tall else 104.)+hand.get_string_size(ASK if tall else "Your Steam copy of Populous: The Beginning was found",HORIZONTAL_ALIGNMENT_LEFT,-1,22).x)
	draw_colored_polygon(carve(Rect2(mid-width*.5,y-(65. if tall else 33.),width,79. if tall else 47.),10.),ink(0x041324,.66))
	if !searched:
		line(hand,"Looking for your copy of Populous: The Beginning",mid,y,23,0xe4f0ef)
		return
	if owned():
		var name={"GOG":"GOG copy","Steam":"Steam copy","CD":"CD copy"}.get(owner_store[0],"copy")
		var x=line(hand,"Your "+name+" of Populous: The Beginning was found",mid+15.,y,23,0xfff3d9)
		var c=Vector2(x-24.,y-8.)
		draw_circle(c,12.5,ink(0x041324,.8),true,-1.,true)
		draw_circle(c,11.,ink(0xffcb43,1.),true,-1.,true)
		draw_polyline(PackedVector2Array([c+Vector2(-5,.5),c+Vector2(-1.4,4.4),c+Vector2(5.4,-4.2)]),ink(0x321920,1.),2.8,true)
	else:
		line(hand,"Your copy of Populous: The Beginning was not found",mid,y-31.,25,0xffdc86)
		line(hand,ASK if folder_note=="" else folder_note,mid,y,21,0xe4f0ef if folder_note=="" else 0xffdc86)

func foot():
	var h=size.y/minf(size.x/VIEW.x,size.y/VIEW.y)
	var mid=spot(1).get_center().x
	if updater.rate>=.0:
		var bar=Rect2(mid-210.,spot(1).end.y+19.,420.,7.)
		draw_rect(bar.grow(1.5),ink(0x95afb9,.8))
		draw_rect(bar,ink(0x030f21,1.))
		draw_rect(Rect2(bar.position,Vector2(bar.size.x*clampf(updater.rate,.0,1.),bar.size.y)),ink(0xffcf38,1.))
		line(plain,updater.note+"  ·  "+str(int(100*updater.rate))+"%",mid,bar.end.y+31.,18,0xe4f0ef)
	elif updater.note!="":line(plain,updater.note,mid,spot(1).end.y+36.,18,0xe4f0ef)
	line(plain,"Version "+updater.current,24.,h-24.,17,0xdce9ed,.0)
	if finishing:return
	var r=spot(2)
	var lit=hot==2 or focus==2
	var x=line(plain,"Look for updates at start",r.end.x-6.,h-24.,17,0xffdc73 if lit else 0xdce9ed,1.)
	var box=Rect2(x-27.,h-40.,18.,18.)
	draw_rect(box,ink(0x041324,.8))
	draw_rect(box,ink(0xffde77 if lit else 0xe7bd70,1.),false,1.6)
	if auto_look:draw_polyline(PackedVector2Array([box.position+Vector2(4,9),box.position+Vector2(7.5,13),box.position+Vector2(14,5)]),ink(0xffdc73,1.),2.4,true)
	var e=spot(3)
	lit=hot==3 or focus==3
	draw_colored_polygon(carve(e,6.),ink(0x8c362e if lit else 0x031a30,.88 if lit else .5))
	var c=e.get_center()
	for s in [1.,-1.]:draw_line(c+Vector2(-7,-7*s),c+Vector2(7,7*s),ink(0xfff3d9,1.),2.4,true)

# The cover draws its sailing boat here. This page has its buttons instead.
func rail(_w,_y,_k,_phase):
	if !finishing:
		owner_line()
		main_button()
		more_button()
	foot()
