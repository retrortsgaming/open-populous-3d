extends RefCounted

# The relay inside the host's own game: a WebSocket server on TCP and an answer
# to the search by room code on UDP. The rules are in room_rules.gd.
const W=preload("res://net/wire.gd")
const Rules=preload("res://net/room_rules.gd")
const SEARCH=[8930,8931,8932,8933]    # one each for up to four hosts on one PC
const FIRST=8934
const LAST=8949
const CROWD=12

var code:=""
var port:=0
var found:=false                      # friends can find the room by its code
var rules
var _tcp:=TCPServer.new()
var _udp:=PacketPeerUDP.new()
var _peers:={}                        # number -> {ws,since,open}
var _closing:=[]
var _next:=1
var _last:=0
var _answers:=0.
var _crypto:=Crypto.new()

func begin(bind:="*")->bool:
	for p in range(FIRST,LAST+1):
		if _tcp.listen(p,bind)==OK:port=p;break
	if port==0:return false
	for p in SEARCH:
		if _udp.bind(p,bind)==OK:found=true;break
	var dice=func(n):return _crypto.generate_random_bytes(n)
	code=W.new_code(dice)
	_last=Time.get_ticks_msec()
	rules=Rules.new(code,dice,_last,true)
	return true

func pump():
	if port==0:return
	var now=Time.get_ticks_msec()
	if now-_last>1000:rules.shift(now-_last)
	_answers=minf(20.,_answers+(now-_last)*.02);_last=now
	_search()
	while _tcp.is_connection_available():
		var s=_tcp.take_connection()
		if _peers.size()>=CROWD:s.disconnect_from_host();continue
		s.set_no_delay(true)
		var ws=WebSocketPeer.new()
		ws.inbound_buffer_size=1<<18;ws.outbound_buffer_size=1<<20;ws.max_queued_packets=4096
		if ws.accept_stream(s)==OK:
			_peers[_next]={"ws":ws,"since":now,"open":false};_next+=1
	for n in _peers.keys():
		if not _peers.has(n):continue
		var p=_peers[n];p.ws.poll()
		var s=p.ws.get_ready_state()
		if s==WebSocketPeer.STATE_OPEN and not p.open:
			p.open=true;_carry(rules.open(n,now))
		while _peers.has(n) and p.ws.get_available_packet_count()>0:
			var raw=p.ws.get_packet()
			_carry(rules.text(n,raw.get_string_from_utf8() if p.ws.was_string_packet() else null,now))
		if _peers.has(n) and (s==WebSocketPeer.STATE_CLOSED or not p.open and now-p.since>Rules.ENTER):
			_peers.erase(n);_carry(rules.closed(n,now))
	_carry(rules.tick(now))
	for p in _peers.values():p.ws.poll()   # send now, not in the next frame
	for c in _closing.duplicate():
		c.ws.poll()
		if c.code>0 and now-c.since>120:c.ws.close(c.code,c.why);c.code=0;c.ws.poll()
		if c.ws.get_ready_state()==WebSocketPeer.STATE_CLOSED or now-c.since>1500:_closing.erase(c)

func idle()->bool:return _closing.is_empty() and _peers.is_empty()

func stop():
	for p in _peers.values():p.ws.close(1001,"host")
	_peers={};_closing=[];_tcp.stop();_udp.close();port=0;found=false

func _carry(answers:Array):
	for a in answers:
		if not _peers.has(a[0]):continue
		var ws=_peers[a[0]].ws
		if a[1]!=null:ws.send_text(a[1])
		else:
			_closing.append({"ws":ws,"since":_last,"code":a[2],"why":a[3]});_peers.erase(a[0])

func _search():
	while found and _udp.get_available_packet_count()>0:
		var ask=_udp.get_packet()
		if ask.size()>64 or _answers<1.:continue
		var w=ask.get_string_from_ascii().split(" ")
		if w.size()!=4 or w[0]!=W.MARK or w[1]!="?" or w[2]!=code or rules.dead:continue
		_answers-=1.
		_udp.set_dest_address(_udp.get_packet_ip(),_udp.get_packet_port())
		_udp.put_packet(("%s ! %s %s %d"%[W.MARK,code,w[3],port]).to_ascii_buffer())
