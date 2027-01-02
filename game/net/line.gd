extends RefCounted

# One WebSocket connection to a relay. Messages wait here when many come at
# once: the relay closes a line that speaks more than 30 times a second.
static var rate=25.                    # a test that runs faster than real time asks for more
const BURST=40.
const TRY=5000

var state:="off"                      # "off" "opening" "on"
var why:=""                           # reason and number given by the relay when it closed
var code:=0
var _ws:WebSocketPeer
var _queue:=[]
var _tokens:=BURST
var _at:=0
var _since:=0

func go(url:String)->bool:
	cut()
	_ws=WebSocketPeer.new()
	_ws.inbound_buffer_size=1<<20;_ws.outbound_buffer_size=1<<18
	_queue=[];_tokens=BURST;_at=Time.get_ticks_msec();_since=_at;why="";code=0
	if _ws.connect_to_url(url)!=OK:_ws=null;return false
	state="opening";return true

func cut():
	if _ws!=null:_ws.close(1000,"")
	_ws=null;state="off";_queue=[]

func send(m):_queue.append(m if m is String else JSON.stringify(m))
func idle()->bool:return _ws==null or _queue.is_empty() and _ws.get_current_outbound_buffered_amount()==0

# Sends what may go now. Never reads: poll() is the only one that takes messages.
func flush():
	var now=Time.get_ticks_msec()
	_tokens=minf(BURST,_tokens+(now-_at)*rate/1000.);_at=now
	if state!="on":return
	while not _queue.is_empty() and _tokens>=1.:
		if _ws.send_text(_queue[0])!=OK:break
		_queue.pop_front();_tokens-=1.

# New messages since the last call. state goes to "off" when the line is lost.
func poll()->Array:
	var out=[]
	if _ws==null:return out
	var now=Time.get_ticks_msec()
	_ws.poll()
	var s=_ws.get_ready_state()
	if s==WebSocketPeer.STATE_OPEN:
		if state=="opening":state="on";_ws.set_no_delay(true)
		flush()
	while _ws.get_available_packet_count()>0:
		var raw=_ws.get_packet()
		if _ws.was_string_packet():out.append(raw.get_string_from_utf8())
	if s==WebSocketPeer.STATE_CLOSED or state=="opening" and now-_since>TRY:
		why=_ws.get_close_reason();code=_ws.get_close_code()
		_ws=null;state="off"
	return out
