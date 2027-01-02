extends RefCounted

# The one gate between a player and the rules. A click or a key becomes a
# finished order of plain numbers, words and IDs. It waits here, or travels
# through the link, and is checked, paid for and carried out at the start of a
# step, in the same way on every PC. What is selected, armed or looked at on
# this PC never decides anything: the order brings its own people and power.
const A=preload("res://catalogue.gd")
const Mark=preload("res://net/world_mark.gd")
const TURN=4
const MOST=256
# k what, u people, p place, a power or kind, f forced, t target,
# c craft, s building, w lookout. v: further craft of a group, only then there
const KEYS=["k","u","p","a","f","t","c","s","w"]
const PLACED=["send","send_settler","waypoint","invoke","rally","scout"]
const CREWED=["send","send_settler","halt","waypoint","attack_watch","attack_wolf","attack"] # a craft can do these without anybody on foot
const MOST_CRAFT=64
const PEOPLE=["waypoint","ferry","man_watch","attack_watch","attack_wolf","attack","sabotage"]
const LOST={"nobody left":"Nobody left to do that.","craft lost":"That craft is gone.","lookout lost":"That lookout is gone.","building lost":"That building is gone.","no spies":"There are no spies in this match.","beaten":"Your tribe is beaten. You are watching."}
var g
var queue=[]        # without a link: what waits for the next step
var live=false      # a click or a key is being handled right now
var busy=false      # an order is being carried out
var stepping=false  # the world is inside a step
var foreign=false   # the order is somebody else's: no words or sounds here
var unscout=false   # the order took the selection away from the battle scout
var prompt=false    # old tests look at the result right after the click
var minded=[[],[],[],[]] # the builders each player has selected, in a shared match
var told=[]
var refused=0
var why=""

func _init(game):
	g=game

func fresh():
	queue=[]
	busy=false
	stepping=false
	foreign=false
	unscout=false
	minded=[[],[],[],[]]
	told=[]
	refused=0
	why=""

# A call from the interface is held back as an order. The same call from a
# step, from a story or while the order is carried out goes straight through.
func open()->bool:
	return !busy and !stepping and (live or g.shared)

func hold(kind:String,p=null,id="",flag=false,target=0)->bool:
	if !open():return false
	submit(kind,{"p":p,"a":id,"f":flag,"t":target})
	return true

func submit(kind:String,data={})->bool:
	if g.fleet:g.fleet.fold()
	var p=data.get("p")
	var o={"k":kind,"u":data.get("u",ids(g.chosen)),"p":[p.x,p.y] if p is Vector2 else [],
		"a":str(data.get("a","")),"f":int(data.get("f",false)),"t":int(data.get("t",0)),
		"c":data.get("c",g.fleet.current if g.fleet else 0),"s":data.get("s",_site()),"w":data.get("w",g.combat.watch.focused)}
	var others=data.get("v",g.fleet.squad.slice(1,MOST_CRAFT+1) if g.fleet and !data.has("c") else [])
	if !others.is_empty():o["v"]=others # o.v= would make a StringName key, and the link takes only plain words
	if !g.shared:
		queue.append(o)
		return true
	if !g.link.submit(o):
		if kind!="mind":g.reject("Order not sent. Try again in a moment.")
		return false
	if p is Vector2 and kind!="invoke":
		g.clickmark=p
		g.marking=1.25
	return true

# The Twin Gates knows its hearth as building 1, as the order recorder does.
func _site()->int:
	if g.expedition:return g.village.selected if g.village else 0
	return 1 if g.rally and g.rally.home_selected else 0

static func ids(list)->Array:
	var out=[]
	for u in list:out.append(u.id)
	return out

# First thing in every step, before the world moves.
func step():
	stepping=true
	if !g.shared:
		flush()
		return
	var n:int=g.tick_count
	if n%TURN==0:g.link.mark(n,Mark.text(g))
	for r in g.link.takeovers(n):g.bots.take(r)
	for item in g.link.orders_for(n):apply(item.row,item.order)
	g.bots.step(n)
	# Selected builders wait longer for a word (homelife.gd), and a selected
	# archer climbs no lookout (tower.gd). Those are rules, so the others have to
	# know it. Told once a second and only when it changed.
	if n%40==3:
		var now=ids(g.chosen.filter(func(u):return u.role in ["hand","slinger"]))
		if now!=told and submit("mind",{"u":now}):told=now

func flush():
	while !queue.is_empty():apply(0,queue.pop_front())

func _no(reason)->bool:
	why=reason
	refused+=1
	return false

static func _count(v)->bool:
	return (v is int or (v is float and is_finite(v) and v==floorf(v))) and v>=0 and v<=2147483647

static func sound(o)->bool:
	if !(o is Dictionary) or o.size()!=KEYS.size()+int(o.has("v")) or !o.has_all(KEYS):return false
	if o.has("v"):
		if !(o.v is Array) or o.v.is_empty() or o.v.size()>MOST_CRAFT:return false
		for id in o.v:
			if !_count(id) or id<1:return false
	if !(o.k is String) or !(o.a is String) or o.k.length()>20 or o.a.length()>40:return false
	for key in ["f","t","c","s","w"]:
		if !_count(o[key]):return false
	if !(o.u is Array) or o.u.size()>MOST or !(o.p is Array) or o.p.size() not in [0,2]:return false
	for v in o.p:
		if !(v is float or v is int) or !is_finite(v) or absf(v)>1024.:return false
	var seen={}
	for id in o.u:
		if !_count(id) or id<1 or seen.has(int(id)):return false
		seen[int(id)]=true
	return (o.k in PLACED)==(o.p.size()==2)

func apply(who:int,o)->bool:
	# Words, markers and interface sounds belong to the player who gave the
	# order: g.inform and mix.gd deaf() stay silent while g.row is another tribe.
	# What happens in the world is still seen and heard by everybody.
	foreign=g.shared and who!=g.me
	var marks=[g.clickmark,g.marking,g.notice,g.expiry]
	var before=refused
	why=""
	var done=_apply(who,o)
	if foreign:
		g.clickmark=marks[0]
		g.marking=marks[1]
		# What I was reading stays, unless this order gave me something to read.
		if g.notice==marks[2]:g.expiry=marks[3]
	elif (refused>before or g.shared and !done and g.notice==marks[2] and g.expiry==marks[3]) and why!="not in play" and !(o is Dictionary and str(o.get("k"))=="mind"):
		g.tribes.act(who)
		g.reject(LOST.get(why,"That order was not possible."))
	foreign=false
	g.tribes.act(0)
	return done

# Does this order fall away when everybody it was given to has died? A spell,
# training or a building needs none of the people who happened to be selected.
static func needs_people(o)->bool:
	return o.k in PEOPLE or (!o.u.is_empty() and (o.k in ["send","send_settler","halt"] or o.k=="arm" and o.a=="work"))

func _apply(who:int,o)->bool:
	if !sound(o):return _no("malformed")
	# A player moves only his own tribe, and only while it stands.
	if !g.tribes.led(who) or who>=g.tribes.n:return _no("no such tribe")
	if !g.tribes.alive(who):return _no("beaten")
	if g.state!="play":return _no("not in play")
	if o.k=="mind":
		# Only the own people: a name from another tribe would hold up its work.
		minded[who]=o.u.map(func(id):return int(id)).filter(func(id):
			var u=g.by_id(id)
			return u!=null and u.team==who)
		return true
	var team=[]
	for id in o.u:
		var u=g.by_id(int(id))
		if u and u.team==who and u.hp>.0:team.append(u)
	var craft=[]
	for id in [o.c]+o.get("v",[]):
		var c=g.fleet.get_craft(int(id)) if g.fleet and int(id) else null
		if c and c.team==who and !(c.id in craft):craft.append(c.id)
	# Whoever sits in a craft by now means the craft.
	for u in team:
		var c=g.fleet.get_craft(u.ship) if g.fleet and u.ship else null
		if c and c.team==who and !(c.id in craft):craft.append(c.id)
	team=team.filter(func(u):return !u.ship)
	if team.is_empty() and needs_people(o) and (craft.is_empty() or !(o.k in CREWED)):return _no("nobody left")
	if int(o.c) and craft.is_empty() and team.is_empty() and o.k in ["send","halt","unload","cancel_craft"]:return _no("craft lost")
	var site=int(o.s)
	if g.expedition and site:
		var s=g.village.registry.get(site)
		if !s or s.team!=who:site=0
	var post=int(o.w)
	if post:
		var t=g.combat.watch.registry.get(post)
		if !t or t.team!=who:post=0
	g.tribes.act(who)
	var mine=_hand()
	var given=[team,craft,site if g.expedition else 0,!g.expedition and site==1,post,o.k=="scout_hold",o.a if o.k=="invoke" else ""]
	if o.k=="scout":given[5]=mine[5]
	unscout=false
	busy=true
	_take(given)
	# A preview from the last mouse move is known on this PC only.
	if g.fleet:g.fleet.preview_key=[]
	var before=ids(team)
	var done=_carry(o)
	busy=false
	# Orders may change what is selected, a new boat for example. Only the
	# player who gave the order sees that, and only what really changed.
	var after=_hand()
	# A new boat or a manned lookout is selected alone, whatever was picked
	# between the click and this step.
	var alone=!foreign and (!after[1].is_empty() and after[1]!=given[1] or after[4] and after[4]!=given[4])
	for i in mine.size()-1:
		if alone and i<5:
			mine[i]=after[i]
			continue
		var changed=ids(after[i])!=before if i==0 else after[i]!=given[i]
		if changed and !foreign:mine[i]=after[i]
	_take(mine)
	if unscout and !foreign and g.scout:g.scout.deselect()
	return done

func _hand()->Array:
	return [g.chosen,g.fleet.squad.duplicate() if g.fleet else [],g.village.selected if g.village else 0,
		g.rally.home_selected if g.rally else false,g.combat.watch.focused,g.scout.selected if g.scout else false,g.armed]

func _take(h:Array):
	g.chosen=h[0]
	if g.fleet:g.fleet.gather(h[1])
	if g.village:g.village.selected=h[2]
	if g.rally:g.rally.home_selected=h[3]
	g.combat.watch.focused=h[4]
	if g.scout:g.scout.selected=h[5]
	g.armed=h[6]

func _post(id,enemy=false):
	var t=g.combat.watch.registry.get(id)
	return t if t and t.hp>.0 and (g.tribes.is_enemy(g.row,t.team) if enemy else t.team==g.row) else null

func _carry(o)->bool:
	var p=Vector2(o.p[0],o.p[1]) if o.p.size()==2 else null
	var flag:bool=int(o.f)!=0
	var target=int(o.t)
	match o.k:
		"send":g.send(p,flag)
		"send_settler":g.send_to_settler(p)
		"waypoint":
			if !(o.a in g.waypoints.ACTS):return _no("unknown order")
			g.waypoints.command(p,flag,o.a,target)
		"halt":g.halt()
		"arm":
			# Only what needs no aim: training, sending builders to work, Slack Water.
			if !A.ACTIONS.has(o.a) or !instant(o.a):return _no("needs a place")
			g.arm(o.a)
		"invoke":
			if !A.ACTIONS.has(o.a) or instant(o.a):return _no("unknown power")
			g.invoke(p)
		"refund":
			if !A.ACTIONS.has(o.a):return _no("unknown power")
			g.refund(o.a)
		"pour":
			if !g.worship or !g.worship.Rules.on("stores") or !g.worship.stores.KEEP.has(o.a):return _no("cannot be stored")
			g.trace_intent("pour",null,o.a)
			g.worship.stores.toggle(o.a)
		"abort":
			g.trace_intent("abort")
			g.casting.abort()
		"rally":return g.rally.assign(target,p)
		"rally_clear":return g.rally.reset(target)
		"scout":return g.scout!=null and g.scout.dispatch(p)
		"scout_hold":return g.scout!=null and g.scout.hold()
		"unload":
			if !g.fleet or !g.fleet.selected():return _no("craft lost")
			g.fleet.unload()
		"cancel_craft":return g.fleet!=null and g.fleet.raising!=null and g.fleet.raising.cancel()
		"cancel_site":return g.village!=null and g.village.cancel_site()
		"ferry":
			var c=g.fleet.get_craft(target) if g.fleet else null
			if !c:return _no("craft lost")
			g.trace_intent("ferry",null,"",false,target)
			if c.team!=g.row:
				if g.fleet.squad.is_empty():g.mark_foe(c.p)
				else:_strike("craft",c)
			else:
				var others=g.fleet.squad.duplicate()
				# Whoever boards is that craft from here on, and the others stay selected.
				if g.fleet.request(c,g.chosen.duplicate()) and g.fleet.current==c.id:g.fleet.gather([c.id]+others)
		"man_watch":
			var t=_post(target)
			if !t:return _no("lookout lost")
			g.trace_intent("man_watch",null,"",false,target)
			return g.combat.watch.call_archer(t)
		"leave_watch":
			var t=_post(target)
			return g.combat.watch.release(t,flag) if t else _no("lookout lost")
		"attack_watch":
			var t=_post(target,true)
			if !t:return _no("lookout lost")
			g.trace_intent("attack_watch",null,"",false,target)
			return _strike("tower",t)
		"attack":
			if !(o.a in ["unit","craft","tower","site","wolf"]):return _no("unknown order")
			g.trace_intent("attack",null,o.a,false,target)
			var foe=g.combat.resolve(o.a,target)
			if !foe or o.a!="wolf" and !g.tribes.is_enemy(g.row,foe.team):return _no("he is gone")
			# A task of the story at that place comes first, as with every other click.
			if !g.chosen.is_empty() and g.mission and g.mission.has_method("send") and g.mission.send(foe.p):return true
			return _strike(o.a,foe)
		"attack_wolf":
			g.trace_intent("attack_wolf",null,"",false,target)
			var wolf=g.combat.resolve("wolf",target)
			if wolf and g.fleet and !g.fleet.squad.is_empty():return _strike("wolf",wolf)
			return g.combat.attack_wolf(target)
		"sabotage":
			if g.shared:return _no("no spies")
			var mark=g.covert.target(o.a,target) if g.covert and o.a in ["site","tower"] else null
			if !mark:return _no("building lost")
			g.covert.send(g.covert.band(),o.a,mark)
		"press":
			if g.mission and g.mission.has_method("press_button") and !g.mission.button().is_empty():g.mission.press_button()
		_:return _no("unknown order")
	return true

# A right-click on an enemy himself, whatever stands around him.
func attack(kind:String,id:int)->bool:
	if !hold("attack",null,kind,false,id):_carry({"k":"attack","p":[],"a":kind,"f":0,"t":id})
	return true

# The people selected attack it, and so do the craft with archers or a Mage aboard.
func _strike(kind:String,foe)->bool:
	# A spell she was walking to is given up for the attack.
	if g.leader in g.chosen and g.casting:g.casting.clear()
	var craft=g.fleet.squad.duplicate() if g.fleet else []
	var done=false
	if !g.chosen.is_empty():
		if g.fleet:g.fleet.deselect()
		done=g.combat.direct(kind,foe) if kind!="wolf" else g.combat.attack_wolf(foe.id)
		if g.fleet:g.fleet.gather(craft)
	if !craft.is_empty() and g.fleet.strike(kind,foe):done=true
	return done

# Orders that need no place on the ground.
func instant(id)->bool:
	return A.ACTIONS[id].kind in ["train","order"] or id=="slack"

# Is somebody thinking about this builder right now?
func waiting(id)->bool:
	if !g.shared:return g.chosen.any(func(u):return u.id==id)
	var u=g.by_id(id)
	return u!=null and g.tribes.led(u.team) and id in minded[u.team]
