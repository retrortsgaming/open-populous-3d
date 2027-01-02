extends RefCounted

# Words, limits and checks shared by the match link and the relay in the game.
const PV=1                            # relay protocol
const GAME="op3d-1"                   # game protocol; a relay refuses every other name
const MARK="OP3D1"                    # LAN search
const LETTERS="ACDEFGHJKMNPQRTUVWXY34679"   # no B/8, I/1/L, O/0, S/5, Z/2
const CODE_LENGTH=6
const MESSAGE=64*1024
const TURN=16*1024
const PACKED=11*1024                  # orders of one turn before base64
const NAME=20
const DEPTH=6

static func parse(raw)->Dictionary:
	if not raw is String:return {}
	var j=JSON.new()
	if j.parse(raw)!=OK or not j.data is Dictionary or not j.data.get("t") is String:return {}
	return j.data

static func number(v)->bool:return (v is int or v is float) and is_finite(v)
static func whole(v,lo:int,hi:int)->bool:return number(v) and v==floorf(v) and v>=lo and v<=hi
static func word(m:Dictionary,k:String)->String:return m[k] if m.get(k) is String else ""

static func short_word(m:Dictionary,k:String,other:String)->String:
	var v=word(m,k)
	return v if RegEx.create_from_string("^[a-z]{1,16}$").search(v)!=null else other

static func hex32(v)->bool:
	if not v is String or v.length()!=32:return false
	for c in v:
		if not c in "0123456789abcdef":return false
	return true

# The seats of a list of 4 rows, or [] when the list is wrong.
static func people(list)->Array:
	if not list is Array or list.size()!=4:return []
	var out=[]
	for s in list:
		if not whole(s,-1,3) or int(s) in out:return []
		if s>=0:out.append(int(s))
	return out if whole(list[0],0,0) else []

static func plain_code(text:String)->String:
	var code=""
	for c in text.to_upper():
		if not c in " -\t\r\n":code+=c
	return code

static func clean_code(text:String)->String:
	var code=plain_code(text)
	if code.length()!=CODE_LENGTH:return ""
	for c in code:
		if not c in LETTERS:return ""
	return code

static func code_fault(text:String)->String:
	var code=plain_code(text)
	for c in code:
		if not c in LETTERS:return "The character %s is never used in a room code. Check the code again."%c
	return "" if code.length()==CODE_LENGTH else "Enter all six characters."

static func new_code(random:Callable)->String:
	var top=256-256%LETTERS.length()
	var code=""
	while code.length()<CODE_LENGTH:
		for b in random.call(CODE_LENGTH):
			if b<top and code.length()<CODE_LENGTH:code+=LETTERS[b%LETTERS.length()]
	return code

static func name_fault(text:String)->String:
	var n=text.strip_edges()
	if n=="":return "Enter a name."
	if n.length()>NAME:return "A name has at most %d characters."%NAME
	var r=RegEx.create_from_string("^[\\p{L}\\p{M}\\p{N} _.\\-]+$")
	if r.search(n)==null:return "Use letters, digits, space, dot, hyphen or underscore."
	var u=n.to_upper()
	if u=="BOT" or u=="CPU" or u.begins_with("BOT ") or u.begins_with("CPU ") or u=="COMPUTER":return "This name is kept for computer players. Choose another one."
	return ""

# Two players called Alex: the second is shown as "Alex 2" in this room.
static func free_name(text:String,taken:Array)->String:
	var used=taken.map(func(n):return str(n).to_lower())
	var n=text.strip_edges();var k=2
	while n.to_lower() in used:
		var tail=" %d"%k
		n=text.strip_edges().left(NAME-tail.length())+tail;k+=1
	return n

# Orders and rules travel as bytes in base64: whole numbers stay whole and a
# float keeps every bit, which JSON would not promise. Only plain values pass.
static func pack(v)->String:return Marshalls.raw_to_base64(var_to_bytes(v))

static func unpack(text):
	if not text is String or text.length()>MESSAGE or text.length()%4!=0:return null
	for c in text.to_ascii_buffer():
		if not (c>=48 and c<=57 or c>=65 and c<=90 or c>=97 and c<=122 or c==43 or c==47 or c==61):return null
	var raw=Marshalls.base64_to_raw(text)
	if raw.size()<4 or raw.size()%4!=0 or not raw[0] in [TYPE_DICTIONARY,TYPE_ARRAY]:return null
	var v=bytes_to_var(raw)
	return v if plain(v) else null

static func plain(v,depth:=0)->bool:
	if depth>DEPTH:return false
	match typeof(v):
		TYPE_INT,TYPE_BOOL,TYPE_STRING:return true
		TYPE_FLOAT:return is_finite(v)
		TYPE_ARRAY:
			for x in v:
				if not plain(x,depth+1):return false
			return true
		TYPE_DICTIONARY:
			for k in v:
				if not k is String or not plain(v[k],depth+1):return false
			return true
	return false
