extends RefCounted

# One line of text: the player's name or a room code. It holds the words, the
# caret and the selection. The lobby hands it keys and clicks and draws it.
const W=preload("res://net/wire.gd")
var kind="name"
var most=W.NAME
var text=""
var caret=0
var anchor=0              # the other end of the selection
var note=""               # why the last key or paste did nothing
var touched=0             # the caret blinks from here
var fed=0                 # counts what was really typed or pasted
# The clipboard, given by the lobby. Test runs never touch the player's own.
var read:Callable
var write:Callable

func _init(what,reader,writer):
	kind=what
	if kind=="code":most=W.CODE_LENGTH
	read=reader
	write=writer

func put(to:String):
	text=to
	caret=to.length()
	anchor=caret
	note=""
	touched=Time.get_ticks_msec()

func all():
	anchor=0
	caret=text.length()
	touched=Time.get_ticks_msec()

func from()->int:return mini(caret,anchor)
func to()->int:return maxi(caret,anchor)
func picked()->String:return text.substr(from(),to()-from())

func move(where:int,keep:bool):
	caret=clampi(where,0,text.length())
	if !keep:anchor=caret
	touched=Time.get_ticks_msec()

# Typed or pasted. Replaces what is selected, says why something was left out.
func insert(raw:String)->bool:
	note=""
	if kind=="code" and W.clean_code(raw)!="":
		put(W.clean_code(raw))
		fed+=1
		return true
	var add=""
	var letters=RegEx.create_from_string("^[\\p{L}\\p{M}\\p{N} _.\\-]$")
	for c in (W.plain_code(raw) if kind=="code" else raw):
		if kind=="code":
			if c in W.LETTERS:add+=c
			else:note="The character %s is never used in a room code."%c
		elif letters.search(c):add+=c
		elif c.unicode_at(0)>=32:note="Use letters, digits, space, dot, hyphen or underscore."
	var room=most-text.length()+to()-from()
	if add.length()>room:
		add=add.left(room)
		note="A code has six characters." if kind=="code" else "A name has at most %d characters."%most
	if add=="":return false
	var at=from()
	text=text.left(at)+add+text.substr(to())
	move(at+add.length(),false)
	if raw.length()==1:fed+=1   # odd bits of other text never pass for a code
	return true

func erase(a:int,b:int):
	note=""
	if a==b:return
	text=text.left(a)+text.substr(b)
	move(a,false)

# The next word border, for Ctrl with an arrow, Backspace or Delete.
func border(way:int)->int:
	var i=caret
	while i+mini(way,0)>=0 and i+mini(way,0)<text.length() and text[i+mini(way,0)]==" ":i+=way
	while i+mini(way,0)>=0 and i+mini(way,0)<text.length() and text[i+mini(way,0)]!=" ":i+=way
	return i

# true: the key belongs to the text. Tab, Enter and Escape are the lobby's.
func key(e)->bool:
	touched=Time.get_ticks_msec()
	var mod:bool=e.ctrl_pressed and !e.alt_pressed
	var code=e.keycode
	if mod and (code<KEY_A or code>KEY_Z) and e.physical_keycode>=KEY_A and e.physical_keycode<=KEY_Z:code=e.physical_keycode
	if mod or e.shift_pressed and code in [KEY_INSERT,KEY_DELETE]:
		match code:
			KEY_A:all();return true
			KEY_C,KEY_INSERT when mod:
				if picked()!="":write.call(picked())
				return true
			KEY_X,KEY_DELETE when code==KEY_X or !mod:
				if picked()!="":write.call(picked())
				erase(from(),to())
				return true
			KEY_V,KEY_INSERT:insert(str(read.call()));return true
	match code:
		KEY_LEFT:
			if from()!=to() and !e.shift_pressed and !mod:move(from(),false)
			else:move(border(-1) if mod else caret-1,e.shift_pressed)
			return true
		KEY_RIGHT:
			if from()!=to() and !e.shift_pressed and !mod:move(to(),false)
			else:move(border(1) if mod else caret+1,e.shift_pressed)
			return true
		KEY_HOME:move(0,e.shift_pressed);return true
		KEY_END:move(text.length(),e.shift_pressed);return true
		KEY_BACKSPACE:
			if from()==to():erase(border(-1) if mod else maxi(0,caret-1),caret)
			else:erase(from(),to())
			return true
		KEY_DELETE:
			if from()==to():erase(caret,border(1) if mod else mini(text.length(),caret+1))
			else:erase(from(),to())
			return true
	# Ctrl and Alt together are AltGr, which writes letters.
	if e.unicode<32 or e.unicode==127 or e.ctrl_pressed!=e.alt_pressed:return false
	insert(String.chr(e.unicode))
	return true

func caret_shown()->bool:return (Time.get_ticks_msec()-touched)%1060<560
