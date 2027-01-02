extends RefCounted

# The network side of one match: room, table, ready, start, turns, world marks,
# lost line and return, computer takeover, leaving. It knows nothing about the
# game. A turn is 4 steps of 25 ms. See relay/README.md for the messages.
#   seat: a connection, given by the relay     row: a place at the table, a tribe
const W=preload("res://net/wire.gd")
const Line=preload("res://net/line.gd")
const Relay=preload("res://net/lan_relay.gd")
const STEPS=4
const AHEAD=8                         # turns another player can be ahead
const RING=16                         # own turns kept, to send again after a return
const QUEUE=512
const PER_TURN=128
const GIVE_UP=40000                   # the relay holds a seat for 30 s
const FAR="The game cannot reach the rooms right now. Check your internet connection and try again."
const BYE={
	"code":"There is no room with this code.","full":"The room is full.","started":"This match has already started.",
	"version":"You and the host need the same version and the same system: Windows, Mac or Linux.",
	"name":"The host's game did not accept this name.","table":"The host has no free place. Ask the host to remove a computer player.",
	"game":"The relay is not made for this game.","pv":"The relay needs another game version.","taken":"The room could not be opened. Try again.",
	"idle":"The room was closed because nothing happened for a long time.","slow":"Loading took too long.",
	"stalled":"Your game stood still for too long.","replaced":"This room was opened in another window.","refused":"The host did not let you in.",
	"removed":"The host took you out of the room."}

signal changed()
signal started(setup:Dictionary)
signal ended(reason:String)

var state:="off"                      # "off" "opening" "lobby" "loading" "playing" "ended"
var row:=-1
var code:=""
var table:={}
var setup:={}                         # the frozen start, never changed by a takeover
var hosting:=false
var problem:=""                       # why the last button did nothing
var reason:=""                        # why it ended
var warning:=""                       # the room works, but something is wrong
var fault:={}                         # first turn at which the worlds differ, without names
var ping:=0.                          # ms to the relay and back
var lead:=1                           # turns an order travels ahead
var lost:=false                       # my own line is down, trying to return
# Set by the game before host() or join():
var version:=str(ProjectSettings.get_setting("application/config/version",""))
var map_check:Callable                # map_check.call(table) -> "" or the reason
var bind_address:="*"
var search_at:=[]                     # empty: the whole local network
var online:=""                        # a guest asks here when nobody on the local network has the room
var turn_ms:=100.

var _me:=""                           # number of this running game
var _name:=""
var _route:=""
var _url:=""
var _seat:=-1
var _key:=""
var _how:=""
var _line
var _relay
var _events:=[]
var _busy:=false
var _heard:=0
var _pumped:=0
var _lost_at:=0
var _next_try:=0
var _next_ping:=0
var _next_hello:=0
var _dirty:=false
var _table_at:=0
var _udp:PacketPeerUDP
var _nonce:=""
var _seek_until:=0
var _next_seek:=0
var _jitter:=0.
# the match
var _start_text:=""
var _loaded_text:=""
var _marks0:=[null,null,null,null]    # world check of every row before the first step
var _frames:=[{},{},{},{}]            # turn -> orders
var _from:=[-1,-1,-1,-1]              # first turn the computer plays, -1: a person
var _opened:=-1
var _sent:=-1
var _now_orders:=[]
var _ring:=[]
var _orders:=[]
var _marks:={}                        # turn -> [text or null of every row]
var _mark_out:=[]
var _pings:=[0.,0.,0.,0.]
var _who:=[0,0,0,0]                   # host: the person in every seat, numbered by the relay
var _asked:=-1                        # newest step the game wanted to run
var _blocked:=0
var _closing:=""                      # the match ends when the turns at hand are played
var _next_table:={}
var _over:=false
var _thrown:=0                        # returns in a row that the relay ended at once
var _lower:=0
var _next_lead:=0

func _init():_me=Crypto.new().generate_random_bytes(12).hex_encode()

# ---------------------------------------------------------------- room

func host(player:String,route:="lan")->bool:
	if not _fresh(player,route):return false
	hosting=true;_how="host"
	table=_empty_table();table.names[0]=_name;table.ready[0]=true
	if route=="lan":
		_relay=Relay.new()
		if not _relay.begin(bind_address):
			_relay=null;return _no("This PC could not open a LAN room. Another program may use the ports.")
		if not _relay.found:warning="Friends cannot find this LAN room. Close it and try again."
		_url="ws://127.0.0.1:%d"%_relay.port
	return _dial()

func join(player:String,room:String,route:="lan")->bool:
	var bad=W.code_fault(room)
	if bad!="":problem=bad;return false
	if not _fresh(player,route):return false
	_how="join";code=W.clean_code(room)
	if route!="lan":return _dial()
	_seek(6000 if _address(online)=="" else 1700);return true

func by_internet()->bool:return _route!="" and _route!="lan"

# Said before the line is closed: only this frees the seat at once.
func leave():
	_hang_up(true);_reset();state="off";row=-1;code="";table={}
	_say("changed");_tell()

func _fresh(player:String,route:String)->bool:
	if state!="off" and state!="ended":return _no("Leave the room first.")
	problem=W.name_fault(player)
	if problem!="":return false
	if route!="lan" and _address(route)=="":return _no("The online address is not valid.")
	_hang_up(false);_reset()
	_name=player.strip_edges();_route=route;_url=_address(route) if route!="lan" else ""
	row=-1;code="";table={};reason="";warning="";ping=0.;_jitter=0.;hosting=false;_seat=-1;_key="";_who=[0,0,0,0];state="opening"
	return true

func _no(why:String)->bool:
	problem=why
	if state=="opening":state="off"
	return false

# wss anywhere, plain ws only on this PC. No quiet change from online to LAN.
static func _address(route:String)->String:
	var r=route.strip_edges().trim_suffix("/")
	if RegEx.create_from_string("^wss://[A-Za-z0-9.\\-]+(:\\d+)?$").search(r)!=null:return r
	return r if RegEx.create_from_string("^ws://127\\.0\\.0\\.1(:\\d+)?$").search(r)!=null else ""

func _dial()->bool:
	_line=Line.new();_heard=Time.get_ticks_msec()
	if not _line.go(_url+("/v1/host" if _how=="host" else "/v1/room/"+code)):_no("The address of the room is not valid.");_hang_up(false);return false
	return true

func _seek(ms:int):
	_nonce=Crypto.new().generate_random_bytes(6).hex_encode()
	if _udp==null:
		_udp=PacketPeerUDP.new();_udp.set_broadcast_enabled(true);_udp.bind(0,bind_address)
	_seek_until=Time.get_ticks_msec()+ms;_next_seek=0

func _look(now:int):
	if _udp==null:return
	while _udp.get_available_packet_count()>0:
		var raw=_udp.get_packet()
		var w=raw.get_string_from_ascii().split(" ") if raw.size()<=80 else []
		if w.size()!=5 or w[0]!=W.MARK or w[1]!="!" or w[2]!=code or w[3]!=_nonce or not w[4].is_valid_int():continue
		_url="ws://%s:%d"%[_udp.get_packet_ip(),int(w[4])]
		_udp.close();_udp=null
		if state=="opening":_dial()
		return
	if now>_seek_until:
		_udp.close();_udp=null
		if state=="opening" and _address(online)!="":
			_route=online;_url=_address(online);_dial()
		elif state=="opening":_finish("No room with this code was found on this network. Check the code and that both PCs are on the same network.")
	elif now>=_next_seek:
		_next_seek=now+400
		for a in search_at if not search_at.is_empty() else _everywhere():
			for p in Relay.SEARCH:
				if _udp.set_dest_address(a,p)==OK:_udp.put_packet(("%s ? %s %s"%[W.MARK,code,_nonce]).to_ascii_buffer())

# With a VPN the general broadcast may leave by the wrong card, so every
# network of this PC is asked as well.
static func _everywhere()->Array:
	var out=["255.255.255.255","127.0.0.1"]
	for a in IP.get_local_addresses():
		var p=a.split(".")
		if p.size()==4 and p[0]!="127" and p[0]!="169":out.append("%s.%s.%s.255"%[p[0],p[1],p[2]])
	return out

func _hang_up(polite:bool):
	if _line!=null and polite and _line.state=="on":
		_line.send({"t":"leave"})
		var end=Time.get_ticks_msec()+(400 if _relay!=null else 150)
		while Time.get_ticks_msec()<end and _line.state=="on":   # the relay answers by closing
			_line.poll()
			if _relay!=null:_relay.pump()
			OS.delay_msec(2)
		while _relay!=null and not _relay.idle() and Time.get_ticks_msec()<end:_relay.pump();OS.delay_msec(2)
	if _line!=null:_line.cut()
	if _relay!=null:_relay.stop()
	if _udp!=null:_udp.close()
	_line=null;_relay=null;_udp=null;lost=false;_lost_at=0

func _reset():
	setup={};fault={};lead=1
	_start_text="";_loaded_text="";_marks0=[null,null,null,null];_frames=[{},{},{},{}];_from=[-1,-1,-1,-1]
	_opened=-1;_sent=-1;_now_orders=[];_ring=[];_orders=[];_marks={};_mark_out=[];_pings=[0.,0.,0.,0.]
	_asked=-1;_blocked=0;_closing="";_next_table={};_over=false;_lower=0;_next_lead=0;_dirty=false;_thrown=0

# ---------------------------------------------------------------- table

static func _empty_table()->Dictionary:
	return {"names":["","","",""],"seats":[0,-1,-1,-1],"bots":[false,false,false,false],"alliances":[1,2,3,4],
		"ready":[false,false,false,false],"away":[false,false,false,false],"size":4,"map":"","mode":"","rules":{},"rev":1}

func set_bot(r:int,on:bool)->bool:
	if not _mine() or r<1 or r>=table.size or table.seats[r]>=0 or table.bots[r]==on:return false
	table.bots[r]=on;table.names[r]=""
	if not on:_unbind(r)
	return _change()

# A computer on every empty place, as one change.
func fill_bots()->bool:
	if not _mine():return false
	var empty=range(1,table.size).filter(func(r):return table.seats[r]<0 and not table.bots[r])
	for r in empty:table.bots[r]=true;table.names[r]=""
	return not empty.is_empty() and _change()

# Everybody for themselves.
func split_up()->bool:
	if not _mine() or table.alliances==[1,2,3,4]:return false
	table.alliances=[1,2,3,4];return _change()

# An empty place is on nobody's side: whoever comes there next starts alone.
func _unbind(r:int):
	for n in range(1,5):
		if range(4).all(func(k):return k==r or table.alliances[k]!=n):table.alliances[r]=n;return

# Somebody who never gets ready must not hold up the others for ever. The relay
# frees the seat; with the code they can come back.
func send_away(r:int)->bool:
	if not _mine() or lost or state!="lobby" or r<1 or r>=table.size or table.seats[r]<0:return false
	_line.send({"t":"refuse","to":table.seats[r],"why":"removed"})
	_clear(r);return _change()

func set_alliance(r:int,n:int)->bool:
	if not _mine() or r<0 or r>=table.size or n<1 or n>4 or table.alliances[r]==n:return false
	table.alliances[r]=n;return _change()

# "map", "mode", "size" (places of the map) and "rules" (all at once); any
# other word is one single rule.
func set_option(key:String,value)->bool:
	if not _mine() or not W.plain(value):return false
	if key=="size":
		if not value is int or value<2 or value>4 or value==table.size:return false
		var here=range(4).filter(func(r):return table.seats[r]>=0)
		if here.size()>value:problem="%d people are here. Choose a map for %d or more."%[here.size(),here.size()];return false
		# Nobody is thrown out: people move to a free place first, then to that of a computer.
		for r in here:
			if r<value:continue
			var to=range(1,value).filter(func(k):return table.seats[k]<0 and not table.bots[k])+range(1,value).filter(func(k):return table.bots[k])
			_swap(r,to[0])
		for r in range(value,4):table.bots[r]=false;table.names[r]="";_unbind(r)
		table.size=value
	elif key in ["map","mode"]:
		if typeof(value)==typeof(table[key]) and value==table[key]:return false
		table[key]=value
	elif key=="rules":
		if not value is Dictionary or W.pack(value)==W.pack(table.rules):return false
		table.rules=value.duplicate(true)
	else:
		if table.rules.has(key) and W.pack([value])==W.pack([table.rules[key]]):return false
		table.rules[key]=value.duplicate(true) if value is Array or value is Dictionary else value
	return _change()

func set_ready(on:bool)->bool:
	if hosting or state!="lobby" or lost or row<0:return false
	_line.send({"t":"ready","rev":table.rev,"on":on,"p":roundi(ping)});return true

# The first thing that keeps the match from starting: [what, in plain words].
# Host and guests ask the same question; "" means it can start.
func start_case()->Array:
	if state=="off" or state=="ended" or table.is_empty():return ["closed","The room is closed."]
	if lost:return ["line","Your connection is lost."]
	if state=="opening":return ["line","Connecting to the room."]
	if state!="lobby":return ["running","The match has already started."]
	if str(table.map)=="" and not map_check.is_valid():return ["map","Choose a map."]
	var why=str(map_check.call(table)) if map_check.is_valid() else ""
	if why!="":return ["map",why]
	var empty=range(table.size).filter(func(r):return table.seats[r]<0 and not table.bots[r]).size()
	if empty>0:return ["empty","1 place is empty." if empty==1 else "%d places are empty."%empty]
	var names=func(test):return " and ".join(range(table.size).filter(test).map(func(r):return table.names[r]))
	var gone=names.call(func(r):return table.away[r])
	if gone!="":return ["away","Waiting for %s to come back."%gone]
	if range(table.size).all(func(r):return table.alliances[r]==table.alliances[0]):return ["team","All are on one team. Change a team."]
	var late=names.call(func(r):return not table.ready[r])
	if late!="":return ["ready","Waiting for %s to press Ready."%late]
	return ["",""]

# "" when Start is allowed. The button, the text in its place and start_match()
# all use this one answer.
func start_block()->String:
	return start_case()[1] if hosting or state in ["off","ended"] else "Only the host can start."

func start_match()->bool:
	problem=start_block()
	if problem!="":return false
	var dice=Crypto.new()
	var far=[0.]
	for r in table.size:
		if table.seats[r]>0:far.append(_pings[r])
	lead=_wanted(far.max())
	var m=_table_words("start")
	m.id=dice.generate_random_bytes(16).hex_encode()
	m.seed=1+dice.generate_random_bytes(4).decode_u32(0)%0x7ffffffe
	m.lead=lead
	_start_text=JSON.stringify(m)
	_line.send(_start_text)
	_begin(W.parse(_start_text));_tell()
	return true

# After a match: the same room, the same people, a new table.
func again()->bool:
	if not hosting or not _over or state!="playing" or lost:return false
	_line.send({"t":"lobby"});_to_lobby()
	for r in 4:
		if table.seats[r]>=0 and (table.gone[r] or r>=table.size):_clear(r)
	_change();return true

func _mine()->bool:problem="";return hosting and state in ["opening","lobby"]

func _clear(r:int):
	table.seats[r]=-1;table.names[r]="";table.bots[r]=false;table.ready[r]=false;table.away[r]=false;_pings[r]=0.
	_unbind(r)

# Two rows change places, with everything that belongs to who sits there.
func _swap(a:int,b:int):
	for list in [table.seats,table.names,table.bots,table.alliances,table.ready,table.away,_pings]:
		var x=list[a];list[a]=list[b];list[b]=x

func _change()->bool:
	table.rev+=1
	for r in 4:table.ready[r]=r==0 or table.bots[r]
	_dirty=true;_say("changed");_tell();return true

func _table_words(t:String)->Dictionary:
	return {"t":t,"rev":table.rev,"size":table.size,"o":W.pack({"map":table.map,"mode":table.mode,"rules":table.rules}),"names":table.names,
		"seats":table.seats,"bots":table.bots,"alliances":table.alliances,"ready":table.ready,"away":table.away}

# A table from the wire, or {} when anything in it is wrong.
static func read_table(m:Dictionary)->Dictionary:
	if not W.whole(m.get("rev"),1,1<<40) or not W.whole(m.get("size"),2,4) or W.people(m.get("seats")).is_empty():return {}
	var t={"rev":int(m.rev),"size":int(m.size),"seats":m.seats.map(func(s):return int(s))}
	var o=W.unpack(m.get("o"))
	if not o is Dictionary or not o.has("map") or not o.has("mode") or not o.get("rules") is Dictionary:return {}
	t.map=o.map;t.mode=o.mode;t.rules=o.rules
	for k in ["names","bots","alliances","ready","away"]:
		var list=m.get(k)
		if not list is Array or list.size()!=4:return {}
		for v in list:
			if not (v is String and v.length()<=W.NAME if k=="names" else W.whole(v,1,4) if k=="alliances" else v is bool):return {}
		t[k]=list.map(func(v):return int(v)) if k=="alliances" else list.duplicate()
	for r in 4:
		if t.seats[r]>=0 and (t.bots[r] or r>=t.size or t.names[r]=="") or t.bots[r] and r>=t.size:return {}
	return t

# The parts a guest agrees to with Ready.
static func _same_deal(a:Dictionary,b:Dictionary)->bool:
	for k in ["rev","size","seats","names","bots","alliances"]:
		if a[k]!=b[k]:return false
	return W.pack([a.map,a.mode,a.rules])==W.pack([b.map,b.mode,b.rules])

# ---------------------------------------------------------------- match

func _begin(m:Dictionary):
	var t=read_table(m)
	if t.is_empty() or not W.hex32(m.get("id")) or not W.whole(m.get("seed"),1,0x7fffffff) or not W.whole(m.get("lead"),1,3):
		_finish("The start message of the host was damaged.");return
	if not hosting and (table.is_empty() or not _same_deal(t,table) or not _seat in t.seats):
		_finish("The host changed the match at the last moment. Join again.");return
	var text=_start_text;var pings=_pings
	_reset();_start_text=text;_pings=pings
	lead=int(m.lead);row=t.seats.find(_seat)
	for r in 4:
		if t.seats[r]<0:_from[r]=0
	setup={"id":m.id,"seed":int(m.seed),"map":t.map,"mode":t.mode,"rules":t.rules,"names":t.names,"bots":t.bots,
		"alliances":t.alliances,"seats":t.seats,"size":t.size,"row":row}
	setup=setup.duplicate(true);table=t;table.gone=[false,false,false,false]
	state="loading";_say("changed");_say("started",setup.duplicate(true))

# My world is built. Everybody waits here until all have the same one.
func loaded(world_mark:String):
	if state!="loading" or _loaded_text!="":return
	_loaded_text=JSON.stringify({"t":"loaded","id":setup.id,"m":world_mark.left(200),"p":roundi(ping)})
	_line.send(_loaded_text);_marks0[row]=world_mark.left(200)
	_all_loaded();_tell()

func _all_loaded():
	if state!="loading" or _marks0[row]==null:return
	var first=null
	for r in 4:
		if _person(r,0):
			if _marks0[r]==null:return
			if first==null:first=_marks0[r]
	for r in 4:
		if _person(r,0) and _marks0[r]!=first:
			_differ(-1,_marks0);return
	state="playing";_say("changed");_fill()

func _person(r:int,turn:int)->bool:return _from[r]<0 or turn<_from[r]

# In the log once a second at most, so that a lost click can be explained later.
var _refused_at:=-9999
func _refusal(why:String,order:Dictionary):
	if Time.get_ticks_msec()-_refused_at<1000:return
	_refused_at=Time.get_ticks_msec()
	print("ORDER REFUSED ",why,"  ",str(order).left(300))

# false: the list of waiting orders is full or this is no plain order.
func submit(order:Dictionary)->bool:
	if state!="playing" or _over or _orders.size()>=QUEUE:
		_refusal("state %s over %s waiting %d"%[state,_over,_orders.size()],order);return false
	if not W.plain(order) or var_to_bytes([order]).size()>W.PACKED:
		_refusal("not plain or too long",order);return false
	_orders.append(order.duplicate(true));return true

func can_step(step:int)->bool:
	if state!="playing" or step<0:return false
	_asked=maxi(_asked,step)
	var turn=step/STEPS
	return turn<=_opened or step%STEPS==0 and turn==_opened+1 and not _spent()

# No turn left to play for now. When the host closed the match, his last turn
# is the last of all: the computer does not play on for him.
func _spent()->bool:
	var r=setup.seats.find(0) if _closing!="" and _closing!="lobby" else -1
	return r>=0 and not _person(r,_opened+1) or not _complete(_opened+1)

func _complete(turn:int)->bool:
	for r in 4:
		if _person(r,turn) and not _frames[r].has(turn):return false
	return true

func mark(step:int,text:String):
	var turn=step/STEPS
	if state!="playing" or step%STEPS!=0 or turn!=_opened+1:return
	_note(turn,row,text.left(64));_mark_out.append([turn,text.left(64)])

func orders_for(step:int)->Array:
	if step%STEPS!=0:return []
	var turn=step/STEPS
	if turn==_opened:return _now_orders
	if not can_step(step) or turn!=_opened+1:return []
	_opened=turn;_blocked=0;_thrown=0;_now_orders=[]
	for r in 4:                           # never by time of arrival
		if _person(r,turn):
			for o in _frames[r][turn]:_now_orders.append({"row":r,"order":o})
		_frames[r].erase(turn)
	_fill();_compare(turn);_tell()
	return _now_orders

func takeovers(step:int)->Array:
	var out=[]
	if step%STEPS==0:
		for r in 4:
			if setup.has("seats") and setup.seats[r]>=0 and _from[r]==step/STEPS:out.append(r)
	return out

# The result is known. From here a closed line is no longer an error.
func finish():
	if not _over and state=="playing":_done()
	_over=true

# The relay stops counting how long nobody moves.
func _done():
	if not lost and _line!=null:_line.send({"t":"done","id":setup.id})

func waiting_for()->String:
	if lost:return "the connection"
	var out=[]
	if state=="loading":
		for r in 4:
			if r!=row and _person(r,0) and _marks0[r]==null:out.append(table.names[r])
	elif state=="playing" and _blocked>0 and Time.get_ticks_msec()-_blocked>600:
		for r in 4:
			if r!=row and _person(r,_opened+1) and not _frames[r].has(_opened+1):out.append(table.names[r])
	return ", ".join(out)

func _fill():
	while _sent<_opened+lead:
		_sent+=1
		var list=[];var size=16
		while not _orders.is_empty() and list.size()<PER_TURN:
			size+=var_to_bytes(_orders[0]).size()
			if size>W.PACKED and not list.is_empty():break
			list.append(_orders.pop_front())
		var m={"t":"turn","id":setup.id,"n":_sent,"o":W.pack(list)}
		if not _mark_out.is_empty():m.k=_mark_out;_mark_out=[]
		if _sent%20==0:m.p=roundi(ping)
		var text=JSON.stringify(m)
		_ring.append(text)
		if _ring.size()>RING:_ring.pop_front()
		if not lost:_line.send(text)
		_frame(row,W.parse(text))         # my own orders take the same way as all others

func _frame(r:int,m:Dictionary):
	if not W.whole(m.get("n"),0,1<<40):return
	var n=int(m.n)
	if n<=_opened or n>_opened+AHEAD+1 or _frames[r].has(n) or not _person(r,n):return
	var list=W.unpack(m.get("o"))
	if not list is Array or list.size()>PER_TURN or not list.all(func(o):return o is Dictionary):list=[]
	_frames[r][n]=list
	if W.number(m.get("p")):_pings[r]=clampf(m.p,0.,5000.)
	var k=m.get("k")
	if r!=row and k is Array and k.size()<=RING:
		for x in k:
			if x is Array and x.size()==2 and W.whole(x[0],0,1<<40) and x[1] is String and x[0]<=n and x[0]>_opened-64:
				_note(int(x[0]),r,x[1].left(64))
				if x[0]<=_opened:_compare(int(x[0]))

func _note(turn:int,r:int,text:String):
	if not _marks.has(turn):_marks[turn]=[null,null,null,null]
	_marks[turn][r]=text
	_marks.erase(turn-64)

func _compare(turn:int):
	if state!="playing" or not _marks.has(turn):return
	var all=_marks[turn]
	for r in 4:
		if all[r]!=null and all[row]!=null and all[r]!=all[row]:_differ(turn,all);return

func _differ(turn:int,all:Array):
	fault={"turn":turn,"step":turn*STEPS,"row":row,"marks":all.duplicate(),"seed":setup.get("seed",0)}
	if not lost and _line!=null:_line.send({"t":"differ","id":setup.id,"n":turn})
	_finish("The games no longer show the same world, so the match was stopped.")

func _left(r:int,last:int):
	if r<0 or _from[r]>=0:return
	# After a restart of the relay it may no longer know the last turn. Nobody can take back a turn that is played.
	last=maxi(last,_opened)
	_from[r]=last+1
	for n in _frames[r].keys():
		if n>last:_frames[r].erase(n)
	table.bots[r]=true;table.gone[r]=true;table.away[r]=false
	_say("changed");_all_loaded()

func _wanted(far:float)->int:
	return clampi(ceili(((ping+far)*.5+_jitter+25.)/turn_ms),1,3)

# ---------------------------------------------------------------- pump

func pump(_delta:=0.):
	if _busy:return
	_busy=true
	var now=Time.get_ticks_msec()
	if now-_pumped>1000:_heard+=now-_pumped   # this game stood still, nobody else was silent
	_pumped=now
	if _relay!=null:_relay.pump()
	_look(now)
	if _line!=null:_talk(now)
	if _relay!=null:_relay.pump()
	_busy=false;_tell()

func _talk(now:int):
	var line=_line;var before=line.state
	var news=line.poll()
	if before=="opening" and line.state=="on":
		_heard=now
		var hi={"t":"enter","pv":W.PV,"game":W.GAME,"as":"back" if _seat>=0 else _how,"me":_me,"code":code}
		if _seat>=0:hi.seat=_seat;hi.key=_key
		line.send(hi)
	for raw in news:
		if _line!=line:return
		_heard=now;_read(W.parse(raw),now)
	if _line!=line or state=="ended" or state=="off":return
	if line.state=="on" and now-_heard>(60000 if state=="loading" else 15000):line.cut()
	if line.state=="off":_line_lost(now)
	elif line.state=="on" and _seat>=0 and not lost:
		if now>=_next_ping:_next_ping=now+2000;line.send({"t":"ping","c":now})
		if state=="opening" and not hosting and now>=_next_hello:_next_hello=now+2000;_hello()
		if _dirty and hosting and state=="lobby" and now-_table_at>=100:_dirty=false;_table_at=now;line.send(_table_words("table"))
	if state=="playing":_watch(now)
	if _line==line:line.flush()

func _watch(now:int):
	if not _spent():_blocked=0
	elif _blocked==0:_blocked=now
	# The end comes when the game has run every step of the last turn and asks for the next one.
	if _closing!="" and (_over or _blocked>0 and (_asked>=(_opened+1)*STEPS or now-_blocked>3000)):
		if _closing=="lobby":_to_lobby()
		else:_finish("" if _over else _closing)
		return
	# Decided, and the host has gone: nobody can open the room again.
	if _over and not hosting and table.get("gone",[false])[0]:_finish("");return
	if now>=_next_lead:                   # a slow line gets more turns, a good one gives them back later
		_next_lead=now+500
		var far=0.
		for r in 4:
			if r!=row and setup.seats[r]>=0 and _person(r,_opened+1):far=maxf(far,_pings[r])
		var n=_wanted(far)
		if n>lead:lead=n
		if n>=lead:_lower=now
		elif now-_lower>10000:lead-=1;_lower=now

func _line_lost(now:int):
	if _closing!="" and _closing!="lobby":return   # expected; _watch() ends the match after the last turn
	if _line.code in [Relay.Rules.SHUT.refused,Relay.Rules.SHUT.over,Relay.Rules.SHUT.replaced]:_bye(_line.why);return
	if _seat<0:_finish("The room could not be reached." if not by_internet() else FAR if hosting else FAR);return
	if not lost:
		_thrown+=1 if _line.code==Relay.Rules.SHUT.bad else 0
		if _thrown>=5:_finish("The connection was lost and did not come back.");return
		lost=true;_lost_at=now;_next_try=now+300;_say("changed")
		if _route=="lan" and not hosting:_seek(GIVE_UP)
	if now-_lost_at>GIVE_UP:_finish("The connection was lost and did not come back.");return
	if now>=_next_try:
		_next_try=now+2000
		_line.go(_url+"/v1/room/"+code)

func _hello():_line.send({"t":"hello","name":_name,"version":version,"p":roundi(ping)})

func _read(m:Dictionary,now:int):
	if m.is_empty():return
	var s=int(m.s) if W.whole(m.get("s"),0,3) else -1
	match m.t:
		"room":_room(m)
		"pong":
			if not W.number(m.get("c")):return
			var took=clampf(now-m.c,0.,5000.)
			_jitter=maxf(_jitter*.8,absf(took-ping)*.5) if ping>0. else 0.
			ping=took if ping<=0. else lerpf(ping,took,.3)
		"bye":_bye(W.word(m,"why"))
		"peer":
			if W.whole(m.get("seat"),0,3):_peer(int(m.seat),W.word(m,"is"),int(m.last) if W.whole(m.get("last"),-1,1<<40) else -1)
		"hello":
			if hosting and s>0:_greet(s,m)
		"ready":
			var r=table.seats.find(s) if hosting and s>0 and state=="lobby" else -1
			if r<0 or not m.get("on") is bool or table.away[r]:return
			if W.number(m.get("p")):_pings[r]=clampf(m.p,0.,5000.)
			if not W.whole(m.get("rev"),0,1<<40) or int(m.rev)!=table.rev or table.ready[r]==m.on:return   # agreed to an older table
			table.ready[r]=m.on;_dirty=true;_say("changed")
		"refuse":
			if s==0 and not hosting:_finish(BYE.get(W.word(m,"why"),BYE.refused))
		"table":
			if s==0 and not hosting:_take_table(m)
		"start":
			if hosting or s!=0 or setup.get("id","")==W.word(m,"id"):return
			if state=="playing" and _over:_to_lobby()
			if state=="lobby":_begin(m)
		"lobby":
			if s==0 and not hosting and state in ["loading","playing"]:
				if state=="loading":_to_lobby()
				else:_closing="lobby"
		"loaded","turn","differ":
			var r=setup.seats.find(s) if setup.has("seats") and s>=0 else -1
			if r<0 or r==row or W.word(m,"id")!=setup.id:return
			if m.t=="turn":_frame(r,m)
			elif m.t=="differ":
				if state in ["loading","playing"] and not _over:_differ(int(m.n) if W.whole(m.get("n"),-1,1<<40) else -1,[null,null,null,null])
			elif m.get("m") is String and _marks0[r]==null:
				if W.number(m.get("p")):_pings[r]=clampf(m.p,0.,5000.)
				_marks0[r]=m.m.left(200);_all_loaded()

func _room(m:Dictionary):
	if not W.whole(m.get("seat"),0,3) or not m.get("peers") is Array or m.peers.size()!=4:return
	var back=_seat>=0
	_seat=int(m.seat);_key=W.word(m,"key");code=W.word(m,"code");lost=false;_lost_at=0;_next_ping=0
	if _udp!=null:_udp.close();_udp=null
	if hosting and not back:row=0;state="lobby";_dirty=true
	if not hosting and state in ["opening","lobby"]:_hello();_next_hello=Time.get_ticks_msec()+2000
	if back:_back(m)
	_say("changed")

# I am back. First what happened to the others, then what they missed of me.
func _back(m:Dictionary):
	var phase=W.word(m,"phase")
	if hosting and state=="loading" and phase=="lobby":   # nobody heard the start
		for s in range(1,4):
			if s in setup.seats and m.peers[s]!="free" and _other(m,s):_to_lobby();break
	if state=="lobby":
		if hosting:
			if phase!="lobby":_line.send({"t":"lobby"})   # said before, lost with the line
			var went=false
			for r in range(1,4):
				var s=table.seats[r]
				if s<0:continue
				if m.peers[s] in ["free","left"] or _other(m,s):_clear(r);went=true
				else:table.away[r]=m.peers[s]=="held"
			if went:_change()
			_dirty=true
		return
	if not state in ["loading","playing"]:return
	if phase=="lobby":
		if hosting:_line.send(_start_text)
		elif state=="loading":_to_lobby();return   # nothing played yet, so nothing to finish
		else:_closing="lobby";return
	var gone=m.get("gone")
	for s in 4:
		var r=setup.seats.find(s)
		if r<0 or r==row:continue
		table.away[r]=m.peers[s]=="held"
		if gone is Array and gone.size()==4 and W.whole(gone[s],-1,1<<40):_left(r,int(gone[s]))
	if _loaded_text!="":_line.send(_loaded_text)
	for text in _ring:_line.send(text)
	if _over:_done()

# Somebody else sits in this seat than the one I let in.
func _other(m:Dictionary,s:int)->bool:
	var who=m.get("who")
	return not who is Array or who.size()!=4 or not W.whole(who[s],_who[s],_who[s])

func _bye(why:String):
	if state=="playing" and why=="host":_closing="The host closed the match.";return   # play what is here first
	var text=BYE.get(why,"The connection was closed.")
	if why=="host":text="The host closed the room."
	elif why=="code" and _seat>=0:text="The room was closed while you were away."
	elif why=="code" and by_internet():text="There is no room with this code. Check it with your friend."
	elif why=="gone" or why=="lost":text="You were away too long. The computer plays on for you." if state in ["loading","playing"] else "You were away too long and lost your place."
	_finish("" if _over else text)

func _peer(s:int,what:String,last:int):
	if state in ["loading","playing"]:
		var r=setup.seats.find(s)
		if r<0 or r==row:return
		if what=="left":_left(r,last)
		elif _from[r]<0:table.away[r]=what=="drop";_say("changed")
		return
	if state!="lobby":return
	var r=table.seats.find(s)
	if r<0:return
	if what=="left":
		if hosting:_clear(r);_change()
		return
	table.away[r]=what=="drop"
	if what=="drop" and r>0:table.ready[r]=false
	_dirty=hosting;_say("changed")

func _greet(s:int,m:Dictionary):
	if state!="lobby":return
	_dirty=true
	var w=int(m.w) if W.whole(m.get("w"),1,1<<40) else 0
	if s in table.seats:
		if w==_who[s]:return              # asked again; the table goes out once more
		_clear(table.seats.find(s));_change()
	var why="version" if W.word(m,"version")!=version else "name" if W.name_fault(W.word(m,"name"))!="" else ""
	var free=-1
	for r in range(1,table.size):
		if free<0 and table.seats[r]<0 and not table.bots[r]:free=r
	# Only where a computer player sits can the host make room.
	if why=="" and free<0:why="table" if true in table.bots.slice(0,table.size) else "full"
	if why!="":_line.send({"t":"refuse","to":s,"why":why});return
	table.names[free]=W.free_name(W.word(m,"name"),table.names)
	_who[s]=w;table.seats[free]=s;table.away[free]=false
	_pings[free]=clampf(m.p,0.,5000.) if W.number(m.get("p")) else 0.
	_change()

func _take_table(m:Dictionary):
	if _closing=="lobby":_next_table=m;return   # I am still playing the last turns
	if not state in ["opening","lobby"]:return
	var t=read_table(m)
	if t.is_empty():return
	if not table.is_empty() and (t.rev<table.rev or t.rev==table.rev and not _same_deal(t,table)):return
	var r=t.seats.find(_seat)
	if r<0:
		if state=="lobby":_finish("The host gave your place away.")
		return
	table=t;row=r;state="lobby";_say("changed")

func _to_lobby():
	var keep=table;var new=_next_table
	_reset();table=keep;state="lobby";_dirty=hosting;_say("changed")
	if not new.is_empty():_take_table(new)

func _finish(why:String):
	if state=="ended" or state=="off":return
	reason=why;_hang_up(true);state="ended"
	_say("changed");_say("ended",why)

# Signals go out when the work is done, so the game may call leave() or host()
# from inside them.
func _say(what:String,with=null):
	if what=="changed" and _events.any(func(e):return e[0]=="changed"):return
	_events.append([what,with])

func _tell():
	if _busy:return
	while not _events.is_empty():
		var e=_events.pop_front()
		if e[1]==null:emit_signal(e[0])
		else:emit_signal(e[0],e[1])
