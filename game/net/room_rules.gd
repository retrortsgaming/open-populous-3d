extends RefCounted

# The rules of one room, without sockets and without a clock of its own. Every
# entry point takes the time in ms and returns the answers for the shell:
#   [conn,text]           send this text
#   [conn,null,code,why]  close this connection, a moment later: Godot drops
#                         messages that arrive together with the close
# relay/room_core.js holds the same rules for the relay on the Internet.
# Change both together.
const W=preload("res://net/wire.gd")
const SEATS=4
const FIRST=1024
static var rate=30.                    # only a test changes it
const BURST=60.
const STRIKES=5
const ENTER=5000
const HOLD=30000
const QUIET={"lobby":20000,"loading":50000,"playing":12000}
const LOADING=100000
const STALL=60000
const IDLE=2*3600*1000                # also a forgotten result page; turns count as doing something
const STARTS=10                       # starts in reserve, one comes back every START_EACH ms
const START_EACH=3000.
const RING=16
const SHUT={"done":1000,"bad":4400,"refused":4403,"silent":4408,"replaced":4409,"over":4410,"big":4413,"fast":4429}
const HOST_ONLY=["table","refuse","start","lobby"]
const TO_HOST=["hello","ready"]
const IN_MATCH=["loaded","turn","differ","done"]

var code:=""
var random:Callable                   # random.call(n) -> n bytes
var host_closes:=true                 # the relay lives in the host's game
var phase:="lobby"
var dead:=false
var seats:=[null,null,null,null]
var links:={}                         # conn -> {seat,since,tokens,at,bad}
var start:=""
var id:=""
var start_at:=0
var touched:=0
var moved:=0                          # when the match last got on
var count:=0                          # people seated so far
var starts:=float(STARTS)
var starts_at:=0
var _out:=[]

func _init(room_code:String,dice:Callable,now:int,closes:=true):
	code=room_code;random=dice;touched=now;moved=now;starts_at=now;host_closes=closes

func open(conn,now:int)->Array:
	links[conn]={"seat":-1,"since":now,"tokens":BURST,"at":now,"bad":0}
	return _take()

func text(conn,raw,now:int)->Array:
	if not links.has(conn):return _take()
	var l=links[conn]
	if l.seat>=0:seats[l.seat].heard=now
	l.tokens=minf(BURST,l.tokens+maxf(0.,now-l.at)*rate/1000.);l.at=now
	if l.tokens<1.:
		_shut(conn,"fast","fast",now);return _take()
	l.tokens-=1.
	var size=raw.to_utf8_buffer().size() if raw is String else W.MESSAGE+1
	if size>(FIRST if l.seat<0 else W.MESSAGE):
		_shut(conn,"big","big",now);return _take()
	var m=W.parse(raw)
	if m.is_empty():_bad(conn,l,now)
	elif l.seat<0:_enter(conn,l,m,now)
	else:_message(conn,l,m,size,now)
	return _take()

func closed(conn,now:int)->Array:
	if links.has(conn):
		var seat=links[conn].seat
		links.erase(conn)
		if seat>=0:_drop(seat,now)
	return _take()

func tick(now:int)->Array:
	for conn in links.keys():
		if links[conn].seat<0 and now-links[conn].since>=ENTER:_shut(conn,"silent","silent",now)
	var quiet=QUIET[phase]
	var stuck=_stuck() if now-moved>=STALL else []
	for s in SEATS:
		if dead:break
		var p=seats[s]
		if p==null or p.gone:continue
		if p.conn!=null and now-p.heard>=quiet:_shut(p.conn,"silent","silent",now)
		if p.conn==null and now>=p.held:_free(s,"lost",now)
		elif phase=="loading" and p.loaded=="" and now-start_at>=LOADING:_free(s,"slow",now)
		elif s in stuck and p.conn!=null:_free(s,"stalled",now)
	if not dead and now-touched>=IDLE:_end("idle")
	return _take()

# The whole game stood still, the relay with it: nobody else was silent.
func shift(ms:int):
	start_at+=ms;touched+=ms;moved+=ms
	for l in links.values():l.since+=ms;l.at+=ms
	for p in seats:
		if p!=null:p.heard+=ms;p.held+=ms

func _take()->Array:
	var o=_out;_out=[];return o

func _newest()->int:
	var n=-1
	for p in seats:
		if p!=null and not p.gone:n=maxi(n,p.last)
	return n

# The oldest last turn: everybody waits for the players who have it. Who knows
# the result owes no more turns.
func _oldest()->int:
	var n=1<<50
	for p in seats:
		if p!=null and not p.gone and not p.done:n=mini(n,p.last)
	return n

# The seats that hold up the others. Being ahead by less than somebody else is
# no fault: everybody has an own lead.
func _stuck()->Array:
	var old=_oldest()
	if phase!="playing" or old>=_newest():return []
	return range(SEATS).filter(func(s):
		var p=seats[s]
		return p!=null and not p.gone and not p.done and p.conn!=null and p.last==old)

func _send(conn,m):_out.append([conn,m if m is String else JSON.stringify(m)])

func _others(seat:int,m):
	var line=m if m is String else JSON.stringify(m)
	for s in SEATS:
		if s!=seat and seats[s]!=null and seats[s].conn!=null:_send(seats[s].conn,line)

func _bad(conn,l,now:int):
	l.bad+=1
	if l.bad>=STRIKES or l.seat<0:_shut(conn,"bad","bad",now)

func _shut(conn,kind:String,why:String,now:int):
	var seat=links[conn].seat
	links.erase(conn)
	_out.append([conn,null,SHUT[kind],why])
	if seat>=0:_drop(seat,now)

func _refuse(conn,why:String):
	_send(conn,{"t":"bye","why":why})
	links.erase(conn)
	_out.append([conn,null,SHUT.refused,why])

func _enter(conn,l,m:Dictionary,now:int):
	if m.t!="enter":_bad(conn,l,now);return
	if not W.whole(m.get("pv"),W.PV,W.PV):_refuse(conn,"pv");return
	if W.word(m,"game")!=W.GAME:_refuse(conn,"game");return
	var me=W.word(m,"me")
	if me.length()<8 or me.length()>40:_refuse(conn,"bad");return
	var how=W.word(m,"as")
	if how=="host":
		if code=="" or dead or seats.any(func(p):return p!=null):_refuse(conn,"taken")
		else:_sit(conn,l,0,me,now)
		return
	if W.clean_code(W.word(m,"code"))!=code or seats[0]==null or dead:_refuse(conn,"code");return
	if how=="back":
		var p=seats[int(m.seat)] if W.whole(m.get("seat"),0,SEATS-1) else null
		if p==null or p.gone or p.key!=W.word(m,"key"):_refuse(conn,"gone")
		else:_return(conn,l,int(m.seat),now)
		return
	if how!="join":_refuse(conn,"bad");return
	for s in SEATS:                       # the same running game after a change of network
		if seats[s]!=null and not seats[s].gone and seats[s].me==me:
			_return(conn,l,s,now);return
	if phase!="lobby":_refuse(conn,"started");return
	var free=seats.find(null)
	if free<0:_refuse(conn,"full");return
	_sit(conn,l,free,me,now)

func _record(conn,key:String,me:String,who:int,gone:bool,now:int)->Dictionary:
	return {"key":key,"me":me,"who":who,"conn":conn,"held":0,"heard":now,"gone":gone,"done":false,"loaded":"","last":-1,"ring":[]}

func _sit(conn,l,seat:int,me:String,now:int):
	count+=1
	seats[seat]=_record(conn,random.call(16).hex_encode(),me,count,false,now)
	l.seat=seat;touched=now
	_welcome(conn,seat,false)
	_others(seat,{"t":"peer","seat":seat,"is":"on"})

func _return(conn,l,seat:int,now:int):
	var p=seats[seat]
	if p.conn!=null:
		links.erase(p.conn)
		_out.append([p.conn,null,SHUT.replaced,"replaced"])
	p.conn=conn;p.held=0;p.heard=now
	if p.last<=_oldest():moved=now
	l.seat=seat;touched=now
	_welcome(conn,seat,true)
	if phase!="lobby":
		_send(conn,start)
		for s in SEATS:
			if s!=seat and seats[s]!=null and seats[s].loaded!="":_send(conn,seats[s].loaded)
		for s in SEATS:
			if s!=seat and seats[s]!=null:
				for line in seats[s].ring:_send(conn,line)
	_others(seat,{"t":"peer","seat":seat,"is":"back"})

func _welcome(conn,seat:int,back:bool):
	var peers=[];var gone=[];var who=[]
	for p in seats:
		peers.append("free" if p==null else "left" if p.gone else "held" if p.conn==null else "on")
		gone.append(p.last if p!=null and p.gone else null)
		who.append(p.who if p!=null and not p.gone else null)
	_send(conn,{"t":"room","pv":W.PV,"code":code,"seat":seat,"key":seats[seat].key,"back":back,"phase":phase,"peers":peers,"gone":gone,"who":who})

func _drop(seat:int,now:int):
	seats[seat].conn=null;seats[seat].held=now+HOLD
	_others(seat,{"t":"peer","seat":seat,"is":"drop"})

# The seat is given up for good: an explicit leave, or the hold is over.
func _free(seat:int,why:String,now:int):
	var p=seats[seat]
	if p.conn!=null:
		_send(p.conn,{"t":"bye","why":why})
		links.erase(p.conn)
		_out.append([p.conn,null,SHUT.done if why=="leave" else SHUT.over,why])
		p.conn=null
	touched=now;moved=now
	if phase=="lobby":
		seats[seat]=null
		if seat==0:_end("host");return
	else:p.gone=true
	# last: the newest turn of this seat that everybody gets. From the turn
	# after it the computer plays.
	_others(seat,{"t":"peer","seat":seat,"is":"left","why":why,"last":p.last})
	if seat==0 and host_closes:_end("host");return
	if not seats.any(func(q):return q!=null and not q.gone):_end("empty");return
	_all_loaded(now)

func _end(why:String):
	dead=true
	for conn in links:
		_send(conn,{"t":"bye","why":why})
		_out.append([conn,null,SHUT.over,why])
	links.clear();seats=[null,null,null,null]

func _all_loaded(now:int):
	if phase!="loading" or seats.any(func(p):return p!=null and not p.gone and p.loaded==""):return
	phase="playing";moved=now

func _message(conn,l,m:Dictionary,size:int,now:int):
	var seat=l.seat;var p=seats[seat];var t=m.t
	if t=="ping":
		_send(conn,{"t":"pong","c":m.c if W.number(m.get("c")) else 0});return
	if t=="leave":_free(seat,"leave",now);return
	if (seat!=0) if t in HOST_ONLY else not (t in TO_HOST or t in IN_MATCH):_bad(conn,l,now);return
	touched=now
	m.s=seat                              # the relay says who speaks, never the message
	if t in TO_HOST:
		m.w=p.who                         # the same seat can hold somebody else later
		if seat!=0 and phase=="lobby" and seats[0].conn!=null:_send(seats[0].conn,m)
		return
	if t=="refuse":
		if not W.whole(m.get("to"),1,SEATS-1):_bad(conn,l,now);return
		var q=seats[int(m.to)]
		if q==null or phase!="lobby":return
		if q.conn!=null:_send(q.conn,m)
		_free(int(m.to),W.short_word(m,"why","refused"),now);return
	if t=="table":
		if phase=="lobby":_others(seat,m)
		return
	if t=="start":_start(conn,l,m,now);return
	if t=="lobby":
		if phase=="lobby":return
		phase="lobby";start="";id=""
		for s in SEATS:
			if seats[s]!=null and seats[s].gone:seats[s]=null
		_others(seat,m);return
	if phase=="lobby" or W.word(m,"id")!=id:return   # late words of a match that is over
	if t=="done":p.done=true;moved=now;return
	if t=="differ":_others(seat,m);return
	var line=JSON.stringify(m)
	if t=="loaded":
		if p.loaded!="":return
		p.loaded=line
		_others(seat,line);_all_loaded(now);return
	if size>W.TURN:_shut(conn,"big","big",now);return
	if not W.whole(m.get("n"),0,1<<40):_bad(conn,l,now);return
	if m.n<=p.last:return                 # sent again after a return
	if m.n!=p.last+1:_shut(conn,"bad","gap",now);return
	var old=_oldest();var level=old>=_newest()
	p.last=int(m.n)
	if level or _oldest()>old:moved=now
	p.ring.append(line)
	if p.ring.size()>RING:p.ring.pop_front()
	_others(seat,line)

func _start(conn,l,m:Dictionary,now:int):
	var list=m.get("seats")
	var people=W.people(list)
	if phase!="lobby" or not W.hex32(m.get("id")) or people.is_empty():_bad(conn,l,now);return
	starts=minf(STARTS,starts+(now-starts_at)/START_EACH);starts_at=now
	if starts<1.:_bad(conn,l,now);return
	starts-=1.
	for s in SEATS:                       # somebody without a place at the table
		if seats[s]==null or s in people:continue
		if seats[s].conn!=null:_refuse(seats[s].conn,"started")
		seats[s]=null
	phase="loading";id=m.id;start_at=now;start=JSON.stringify(m)
	for q in seats:
		if q!=null:q.loaded="";q.done=false;q.last=-1;q.ring=[]
	_others(0,start)
	for s in people:                      # left in the same moment
		if seats[s]!=null:continue
		seats[s]=_record(null,"","",0,true,now)
		for q in seats:
			if q!=null and q.conn!=null:_send(q.conn,{"t":"peer","seat":s,"is":"left","why":"leave","last":-1})
