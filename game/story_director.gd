extends RefCounted

# The campaign's memory, voice and clock. Everything here runs on fixed
# mission ticks and is stored in mission.state, so a save in the middle of a
# line, a tide or a storm goes on exactly where it was. Presentation lives in
# story_voice.gd. Beats and rows are data: story_script.gd (SAYS, SKY, MID)
# and the EVENTS below.
#
# For the mission scripts:
#   mission.tale.event("clue1")     fires "<beat>:clue1" once (SAYS + EVENTS)
#   READY                           missions whose rows are live
#   EVENTS rows                     [trigger, action, args...]
#   actions                         shower raise sink raid horn sound sails ping ritual
const Voice=preload("res://story_voice.gd")
const Rows=preload("res://story_script.gd")
const Stones=preload("res://stone_book.gd")
const HZ=40
# Missions that play their build 45 route.
const READY=[0,1,2,3,4,5,6,7,8,9]
const GAP=14           # 0.35 s between two lines of one row
const HUSH=3*HZ        # nobody talks over the last blow of a fight
const STALE=20*HZ
const HANDOFF=6*HZ     # the lesson card waits this long before a new reason
const MOODS={
	"blizzard":[.44,.0,1.,1.,.1,.0,.0],"snownight":[.78,.0,1.,.42,.0,.0,.0],"snowdawn":[.3,.0,1.,.0,.92,.0,.0],
	"day":[.0,.0,.0,.0,.0,.0,.3],"gold":[.0,.12,.0,.0,.62,.0,.1],"dusk":[.12,.0,.0,.0,1.,.0,.0],
	"blue":[.62,.0,.0,.0,.55,.0,.0],"night":[.82,.0,.0,.0,.0,.0,.0],"dawn":[.3,.0,.0,.0,.92,.0,.2],
	"storm":[.34,.0,.0,1.,.1,.0,.0],"gale":[.78,.0,.0,1.,.12,.0,.0],"snow":[.14,.0,1.,1.,.12,.0,.0],"winter":[.0,.0,1.,.0,.25,.0,.0],
	"ash":[.62,.2,.0,.0,.6,1.,.0],"ashnight":[.86,.05,.0,.0,.22,.55,.0],
	"whiteout":[.74,.0,1.,1.,.0,.0,.0],"snow_night":[.8,.0,1.,.0,.0,.0,.0]}
const EVENTS={
	0:[
		["v1a:done","ritual","west",4],
		["v1c:+30","shower",40],
		["v1d:+1","sails","east",2,20]
	],
	1:[
		["v2c:done","sound","tv_splash2","ford"],
		["v2d:done","ferry","ford","east",70],
		["v2e:+1","sails","east",2,24]
	],
	2:[
		["v3h:done","calm"]
	],
	3:[],
	4:[
		["v5b:+24","sails","east",2,26],
		["v5j:done","sound","tv_splash2","wreck"],
		["v5e:+1","horn","east"],
		["v5k:done","sound","tv_tide1","grave"],
		["v5h:+2","sound","carry","crown"]
	],
	5:[
		["v6a:+46","raid","home",2]
	],
	7:[
		["v8b:+58","raid","reach",3],
		["v8b:+58","horn","reach"],
		["v8b:+112","raid","reach",4],
		["v8k:done","bell",1]
	],
	8:[
		["v9g:+2","horn","crown"],
		["v9g:+70","horn","east"]
	],
	9:[
		["v10b:+1","sails","reach",3,26],
		["v10f:done","calm"],
		["v10q:+1","ritual","crown",7]
	]
}
# Said again, more plainly, when nothing has moved for a while.
const HELP={
	"v1a":"Drag a box over your people, then right-click West on the small map.",
	"v1b":"Select two people and right-click Crown. They have to stand inside the ring together.",
	"v1c":"Stay close to the keeper in green. He stops when fewer than two of ours are beside him.",
	"v1d":"Bring everyone into the ring at East. The raiders only come once two of ours stand there.",
	"v1e":"Select two people and right-click the hearth. They light the fire by themselves.",
	"v2a":"Choose Lodge in Build and click a flat clearing near the hearth.",
	"v2b":"Choose Guardian in Train. It needs a free bed in a lodge.",
	"v2c":"Choose Upwell under Magic and click the gold ripple. The Navigator has to be close.",
	"v2h":"Select anyone fast and right-click the rock in the narrows. She follows whoever reaches her first.",
	"v2d":"If the road is under water, raise it again with Upwell. Then send people into the ring at East.",
	"v2e":"Keep two or more in the ring at East. If some run for home, the tide will cut them off.",
	"v2f":"Keep two people beside the ferryman. If the road is under water, raise it with Upwell.",
	"v2g":"Select two people and right-click Reach on the small map. They light the fire by themselves.",
	"v3a":"Choose Hall in Build and click open ground near the hearth.",
	"v3b":"Choose Lookout in Build and click a clear spot at the edge of the village.",
	"v3c":"Train an Archer, select them, and right-click the blue lookout.",
	"v3k":"Drag a box over two people beside the hearth, then choose Walk the ridge under the goal.",
	"v3d":"Keep your people around the hearth. Skyfire on a boat in the bay sinks it before it lands.",
	"v3g":"Keep two people beside the sailmaker all the way up the hill.",
	"v3h":"The flag only flies while two of ours stand at the pole. Drop it to rest, raise it to bring boats in.",
	"v3i":"Select two people and right-click Crown on the small map. They light the fire by themselves.",
	"v4u":"Choose Expand in Build and click one of your lodges. It gains a storey and four beds.",
	"v4s":"Drag a box over your people and right-click one of the white dots on the small map. Any of the three.",
	"v4k":"Walk through the wide ring. A track only shows when one of ours is a few steps from it.",
	"v4l":"Select two people and right-click the mark a little way down the road. They light the fire by themselves.",
	"v4i":"Keep your people around the families at Reach until both boats are beaten.",
	"v4j":"Select two people and right-click Reach on the small map. They light the fire by themselves.",
	"v5a":"Choose Skiff in Build and click the water beside the home cove.",
	"v5b":"Select people, right-click the sail, then right-click the beach at Reach. The skiff goes back for the rest.",
	"v5c":"Send everyone into the ring at Reach and keep them there while the second boat comes in.",
	"v5j":"Drag a box over eight people and right-click the wreck. Then watch for Pull now under the goal.",
	"v5e":"Take everyone up the shore to East. Keep the Navigator near so she can use Skyfire.",
	"v5f":"Stay close to the pilot in green. He stops when fewer than three of ours are beside him.",
	"v5k":"Select one person and right-click the stones above Crown.",
	"v5g":"Split up. The Navigator puts out one hull with Undertow while four people stand close beside the other.",
	"v5h":"Keep three people beside the pilot all the way down to Reach.",
	"v5r":"Select someone who sailed here, right-click the sail at Reach, then right-click the home cove.",
	"v5i":"Select two people and right-click the hearth. They light the fire by themselves.",
	"v6a":"Build a Hall, then choose Balloon under Build. Select two people and right-click the basket, then right-click Crown.",
	"v6b":"Both of them have to stand inside the ring on Crown.",
	"v6j":"Select two people and right-click West on the small map. They light the fire by themselves.",
	"v7a":"Choose Expand in Build and click one of your lodges. It needs a builder and 12 timber.",
	"v7e":"Drag a box over four people, then right-click West on the small map.",
	"v7f":"Keep three people beside her all the way to the hearth. Homeward brings the others back at once.",
	"v7k":"Select two people and right-click Reach on the small map. They light the fire by themselves.",
	"v8a":"Choose Skiff under Boats and click the water in the cove below the village.",
	"v8b":"Select up to five people and right-click the sail. Then right-click the far beach at Reach.",
	"v8d":"Keep three people beside the keeper all the way up to Crown.",
	"v8e":"Select everyone and right-click East. They have to be driven right out of the ring.",
	"v8k":"Select two people and right-click the bell at East. The keeper is on his way.",
	"v8j":"Select everyone and right-click the marked prison. Beat the soldiers there. Then right-click its gate with three people.",
	"v8f":"The house with the lights has people inside. Right-click it with three people when no soldier is near, and its door opens.",
	"v8g":"Select everyone and right-click the bell at East. Keep them there and beat whoever lands.",
	"v8i":"Select two people and right-click Reach on the small map. They light the fire by themselves.",
	"v9c":"Keep three of ours beside the runner in green. He stops when we fall behind.",
	"v9d":"Split up: some at East where they wait, some on the road ahead of them. Whoever sits down needs one of us beside them.",
	"v9f":"Select two people and right-click the stone on Crown. They light the fire by themselves.",
	"v9g":"Keep the Navigator near the stone. Tempest and Firestorm work best where their line is thickest.",
	"v9i":"Send people to the places where somebody is kneeling. He's one of them.",
	"v10n":"Send one person to stand beside your brother. He walks on when someone is with him.",
	"v10a":"Choose Guardian in Train, three times. Each one needs a free bed in a lodge.",
	"v10b":"Keep your people around the hearth. The next landing comes when this one is beaten.",
	"v10f":"Bring the Navigator and your fighters to Crown and keep them there. Green can't hold it alone.",
	"v10q":"Bring everyone up to Crown. Cast Heal on a group: it keeps the most people on their feet.",
	"v10r":"Two people beside each household is enough. Split your company, one half for each road.",
	"v10s":"Click the skiff, then right-click the blinking lamp out at sea. Then right-click the beach.",
	"v10t":"Bring three of ours into the gold ring. When twelve kneel, choose Upwell and click a ripple.",
	"v10h":"Send someone to walk beside your brother. He stops when nobody is with him.",
	"v10i":"Select two people and right-click the hearth. They light the fire by themselves."
}
var owner_ref
var v:
	get:return owner_ref.get_ref()
var g
var w
var home={}      # line id -> trigger suffix, built once
var voice

func _init(mission):
	owner_ref=weakref(mission)
	g=mission.g
	w=g.world
	for row in says():
		for id in row[1]:
			if !home.has(id):home[id]=row[0]

static func blank():
	return {"fired":[],"talk":[],"count":0,"lost":0,"timer":0,"flag":false,"marks":[],"sub":[],
		"memory":{},"aux":{},"small":[],"scene":"","say":"","say_at":0,"say_until":0,"hold_until":0,
		"sky_at":0,"sky_row":-1,"shower":0,"shower_for":0,"sink_at":0,"stall_at":0,"stall":0.,"aided":false,"beaten":0}

func live():
	return v.index in READY

func says():
	return Rows.SAYS.get(v.index,[])+Stones.SAYS.get(v.index,[]) if live() else []

func rows():
	return EVENTS.get(v.index,[]) if live() else []

static func words(id):
	return Rows.WORDS.get(id,Stones.WORDS.get(id,["",""]))

static func clip(id):
	for path in ["res://sound/c45_"+id+".ogg","res://sound/learn_"+id+".ogg"]:
		if ResourceLoader.exists(path):return load(path)
	return null

# The length of a line in ticks. A recording decides when there is one.
static func span(id,text0=""):
	var sound=clip(id)
	if sound:return ceili(sound.get_length()*HZ)
	return ceili(maxf(1.7,float((text0 if text0!="" else words(id)[1]).length())/15.5+.8)*HZ)

func condition(test):
	if test=="":return true
	if test.begins_with("!"):return !condition(test.substr(1))
	return v.state.aux.get(test,0)>0

# --- triggers ----------------------------------------------------------------

func event(what):
	var key=v.page()+":"+str(what)
	_fire(key)

func _fire(key):
	var s=v.state
	if key in s.fired:return
	var hit=false
	for row in says():
		if row[0]!=key:continue
		hit=true
		if condition(row[2]):_queue(row[1])
	for row in rows():
		if row[0]!=key:continue
		hit=true
		_act(row)
	if hit:
		if s.fired.size()<96:s.fired.append(key)
		v.trace(["event",key])

func _queue(ids):
	var s=v.state
	for id in ids:
		if s.talk.size()<12:s.talk.append([id,s.clock])

func _timed():
	var s=v.state
	var beat=v.page()+":+"
	var age=s.clock-s.phase_at
	for list0 in [says(),rows()]:
		for row in list0:
			if row[0].begins_with(beat) and age>=int(row[0].substr(beat.length()))*HZ:_fire(row[0])

# --- talk ----------------------------------------------------------------------

func speaking():
	return v.state.say!=""

func talking():
	return speaking() or !v.state.talk.is_empty()

# The card for a new beat opens after a pause and always speaks first. Lines
# that close the previous beat are allowed in front of it.
func _reason_window():
	var s=v.state
	var page=v.page()
	s.hold_until=s.clock+HANDOFF+mini(12*HZ,span(page,v.ScriptBook.COPY[page][1]))+HZ

func _speech():
	var s=v.state
	if s.say!="":
		if s.clock<s.say_until:return
		s.say=""
	if s.talk.is_empty() or s.clock<s.say_until+GAP:return
	var id=s.talk[0][0]
	var closing=str(home.get(id,"")).ends_with(":done")
	if !closing and s.clock<s.hold_until and !v.urgent():return
	var since=maxi(s.talk[0][1],s.hold_until)
	if s.clock-since>STALE:
		var gone=home.get(id,"")
		while !s.talk.is_empty() and home.get(s.talk[0][0],"")==gone:s.talk.pop_front()
		return
	if closing and s.clock-s.talk[0][1]<HUSH and v.fought_beat():return
	s.talk.pop_front()
	# The rest of the same row is in the middle of a sentence, not late.
	for item in s.talk:
		if home.get(item[0],"")==home.get(id,""):item[1]=s.clock
	s.say=id
	s.say_at=s.clock
	s.say_until=s.clock+span(id)
	if closing:s.hold_until+=s.say_until-s.clock+GAP
	v.trace(["say",id,words(id)[0]])

# --- timed world events ----------------------------------------------------------

func _act(row):
	var s=v.state
	match row[1]:
		"shower":
			s.shower=s.clock
			s.shower_for=row[2]*HZ
		"calm":
			s.shower_for=0
		"ritual":
			g.fx.ritual(v.locate(row[2]),row[3],3.4)
		"sound":
			g.mixbus.spot(row[2],v.locate(row[3]),.6,.3,71)
		"horn":
			g.mixbus.spot("horn",v.locate(row[2]),.36,9.,861)
		"bell":preload("res://m08_shore.gd").toll(v,row[2])
		"ping":
			g.clickmark=v.locate(row[2])
			g.marking=1.3
		"raise":
			w.reshape(v.locate(row[2]),true)
		"sink":sink()
		"raid":
			s.foes.append_array(v.front.raid(v._approach(v.locate(row[2]),s.phase),v.locate(row[2]),row[3],row[2]=="home"))
		"sails","ferry":
			if row[1]=="sails":
				if v.red_sails(row[2],row[3]):g.mixbus.spot("sail_drop",v.locate(row[2]),.6,.8,74)
			# the ferry is a picture only (story_props.gd)

# The sea takes the raised road back. It waits for people: in the campaign
# the water separates, it never drowns anyone who was given a few seconds.
func sink():
	if v.state.sink_at==0:
		v.state.sink_at=v.state.clock
		g.mixbus.spot("road_sink",w.BRIDGES[1],.85,2.,73)

func sinking():
	return v.state.sink_at>0

func road_up():
	return w.passable(w.BRIDGES[1])

func on_road(p,r=5.4):
	return p.distance_squared_to(w.BRIDGES[1])<r*r and _low(p)

func _low(p):
	return w.altitude(p)<.66

func _tide():
	var s=v.state
	if s.sink_at==0 or s.clock%10!=0:return
	if !road_up():
		s.sink_at=0
		return
	var ford=w.BRIDGES[1]
	var age=s.clock-s.sink_at
	var held=false
	for u in g.units:
		if u.hp<=.0 or u.ship or !on_road(u.p):continue
		held=true
		var side=ford+(u.p-ford).normalized()*8.6 if u.p.distance_to(ford)>.4 else ford+ford.direction_to(g.BASE)*8.6
		var bank=w.nearest(side,5)
		if bank==null:continue
		if age>18*HZ:
			# The last wave carries a straggler the rest of the way.
			u.p=u.p.move_toward(bank,.9)
			g.place_unit(u)
		elif age>3*HZ and (u.goal.distance_to(ford)<7. or u.index>=u.route.size()):
			g.combat.unpin(u)
			g.order(u,bank)
	if held or !w.edits.is_empty():return
	w.reshape(ford,false)
	g.shake.hit("undertow",ford)
	g.mixbus.spot("rift",ford,.8,.3,72)
	g.fx.ritual(ford,1,4.2)
	s.sink_at=0
	s.aux.sunk=s.clock
	v.trace(["the tide took the road"])

# --- sky --------------------------------------------------------------------------

func _sky_mark():
	if !live():return
	var table=Rows.SKY[v.index]
	for i in table.size():
		if table[i][0]==v.page() and v.state.sky_row!=i:
			v.state.sky_row=i
			v.state.sky_at=v.state.clock

# What the top corner says while the story decides the light.
const HOURS={"blizzard":"Snowstorm","snownight":"Night","snowdawn":"First light",
	"day":"Day","gold":"Late afternoon","dusk":"Dusk","blue":"Nightfall","night":"Night","dawn":"First light",
	"storm":"Storm","gale":"Storm","snow":"Snow","winter":"Winter","ash":"Ash","whiteout":"Snow","snow_night":"Night","ashnight":"Night"}
func hour():
	return HOURS.get(Rows.SKY[v.index][maxi(0,v.state.sky_row)][1],"")

# Null means the ordinary seasons. A pure function of the saved clock.
func sky():
	if !live():return null
	var table=Rows.SKY[v.index]
	# Before the first tick has marked a row the story is on its first one.
	var row=maxi(0,v.state.sky_row)
	var now=MOODS[table[row][1]]
	var before=MOODS[table[maxi(0,row-1)][1]]
	var k=1. if table[row][2]<=0 else smoothstep(.0,1.,float(v.state.clock-v.state.sky_at)/(table[row][2]*HZ))
	var mix=[]
	var rain=.0
	var s=v.state
	if s.shower_for>0:
		var t=s.clock-s.shower
		rain=smoothstep(.0,6.*HZ,t)*(1.-smoothstep(s.shower_for-6.*HZ,float(s.shower_for),t))*.86
	for i in 7:mix.append(lerpf(before[i],now[i],k))
	mix[3]=maxf(mix[3],rain)
	return mix

# --- mercy -------------------------------------------------------------------------

# Nothing has moved for a while.
func stuck():
	return live() and v.state.clock-v.state.stall_at>25*HZ

func help_text():
	return HELP.get(v.page(),"") if stuck() else ""

func pulsing():
	return live() and v.state.clock-v.state.stall_at>90*HZ

func raid_scale():
	return .7 if live() and v.state.beaten>=2 else 1.

# True while the village needs a breath: the next wave is held back.
func breather():
	if !live() or g.hp>=120.:return false
	var s=v.state
	var since=s.aux.get("breath",0)
	if since==0:
		s.aux.breath=s.clock
		return true
	return s.clock-since<20*HZ

func _mercy():
	var s=v.state
	if !live() or s.clock%HZ!=0:return
	var now=v.ratio()
	if absf(now-s.stall)>.0005 or v._working():
		s.stall=now
		s.stall_at=s.clock
	if g.hp>=160.:s.aux.erase("breath")
	# A wave that emptied the ring counts as lost. After two the raiders thin out.
	if s.wave>0 and !s.foes.is_empty() and s.aux.get("lost_wave",0)<s.wave and v._anchored(v.destination(),12.,1)==0:
		s.aux.lost_wave=s.wave
		s.beaten=mini(9,s.beaten+1)
		v.trace(["wave lost",s.wave,s.beaten])
	if g.mana<v.light_floor():g.mana=minf(150.,g.mana+1.2)
	if s.aided:return
	var fighters=0
	for u in g.units:
		if !u.team and u.hp>.0 and u.role not in ["hand","echo"] and !u.get("mustered",false):fighters+=1
	if fighters>=4 or g.player_count+g.training.size()+int(g.respawn>0)<g.limit:return
	s.aided=true
	for j in 3:
		var u=g.spawn(g.BASE+Vector2(2.2+.8*j,1.5),0)
		if u:g.porter.home_door(u)
	g.inform("Three people left their supper to help you.",4.)
	v.trace(["volunteers"])

func entered():
	v.state.stall_at=v.state.clock
	v.state.stall=v.ratio()
	v.state.beaten=0
	_reason_window()
	_sky_mark()

func finished():
	event("done")
	if live():
		var scene=Rows.MID.get(v.page(),"")
		if scene!="":v.state.scene=scene

func step():
	if !live():return
	_timed()
	Stones.step(self)
	_speech()
	_tide()
	_mercy()

func render(dt):
	if !live():return
	if !voice:
		for old in g.hud.get_children():
			if old is Voice:old.leave()
		voice=Voice.new(self)
		g.hud.add_child(voice)
	voice.step(dt)
