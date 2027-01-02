extends RefCounted
# Build 45 sound layer. It sits beside mix.gd and keeps every build 44 path:
#   snd_takes   new recorded takes for the weak pools, steps, falls, alarm and horn
#   snd_beds    wind, snow, rain, fire and village beds that differ from each other
#   snd_battle  a crowd bed that follows the real fighting, with a few heard moments on top
#   snd_magic   gathering, travel, impact and tail around every spell
#   snd_space   far sounds lose their top and gain a little open air
# All takes are recordings, cut, faded and levelled. Nothing here makes a tone.
const Looks=preload("res://looks.gd")
const COUNTS=preload("res://sound45_table.gd").COUNTS

# Build 44 pool -> recorded ids that take its place, and pools that only grow.
const REPLACE={
	"warn":["warn"],"horn":["horn"],"heal":["heal"],"capture":["capture"],"trance":["trance"],"mist":["mist"],"cold":["cold"],
	"recall":["recall"],"echo":["echo"],"purify":["purify"],"rally":["rally"],"ward":["ward"],"kinship":["kinship"],"veil":["veil"],
	"tide":["tide"],"swipe":["swipe"],"hit":["hit"],"effort":["effort_m"],"fallen":["fallen"],"walk":["walk"],
	"signal_threat":["threat"],"signal_lost":["lost"],"signal_camp":["join"],
	"wolf_warn":["wolf_growl"],"wolf_bite":["wolf_jaws"],"wolf_snap":["wolf_jaws"],"wolf_hurt":["wolf_yelp"],"wolf_fall":["wolf_death"],"wolf_call":["wolf_howl"]}
const GROW={"rise":["rise"],"rift":["rift"],"meteor":["meteor"],"quake":["quake"],"fray":["fray"],"charge":["charge"]}
const BEDS={"weather_sd_woodland1":"bed_leaves","weather_sd_lull1":"bed_valley","weather_sd_alpine1":"bed_frost",
	"weather_sd_sleet1":"bed_slush","weather_sd_night1":"bed_field","weather_rain":"rain","hive":"hive","bonfire":"bonfire"}
# Moving or listener-wide loops. One bus each, silent and stopped until fed.
const LAYERS={"bat_mid":.56,"bat_near":.64,"bat_roar":.58,"bat_far":1.25,
	"amb_village_day":.19,"amb_village_night":.17,"amb_shore_night":.17,"amb_harbour":.17,"amb_snow_hush":.13,"amb_ash":.12,"amb_summit":.14,
	"mood":.14,"hull_burn":.30,"mage_fly":.58,"oars_quiet":.24,"vigil_hum":.22,"sermon_talk":.23}
# Shared room for the new one-shots: family -> [gap, most in a window, window].
const FAMILY={"moment":[1.35,4,11.],"cry":[7.,2,24.],"voicefall":[1.15,5,11.],"mg":[.045,9,3.2],"lamp":[.25,5,2.6],"stone45":[.4,3,4.],
	"story45":[.05,6,3.],"store45":[1.,2,4.],"ember45":[.17,5,2.4],"bell45":[1.2,2,6.],"small45":[.12,5,2.6],"ui45":[.06,4,1.6],"wolf_fight":[.05,12,3.]}
const COMMON={"wolf_warn":"wolf_fight","wolf_snarl":"wolf_fight","wolf_bite":"wolf_fight","wolf_snap":"wolf_fight","wolf_hurt":"wolf_fight",
	"shield_crash":"moment","blade_ring":"moment","shaft_break":"moment","war_cry":"cry","fall_voice":"voicefall",
	"lamp_light":"lamp","lamp_out":"lamp","lantern_go":"lamp","match_strike":"lamp","branch_join":"lamp","lamp_smother":"lamp",
	"vigil_start":"stone45","vigil_tug":"stone45","vigil_full":"stone45","vigil_tide":"stone45","vigil_weather":"stone45","vigil_needle":"stone45",
	"vigil_song":"stone45","stone_sinks":"stone45","stone_rises":"stone45","harvest":"stone45","slack_start":"stone45","slack_end":"stone45",
	"store_pour":"store45","store_full":"store45","store_cast":"store45","gift_in":"store45","ember_shot":"ember45","ember_hit":"ember45",
	"bell_ring":"bell45","lookout_bell":"bell45","drum_far":"bell45","drum_near":"bell45","page_turn":"ui45","step_done":"ui45","chapter_open":"ui45",
	"keep_close":"ui45","go_release":"ui45","step_sand":"walk","step_ice":"walk"}
const STEADY=["drum_far","drum_near","bell_ring","vigil_needle","vigil_song","step_done"] # tuned: never repitched

# cue -> element, impact [gain, delay], travel [gain, delay], tail [gain, delay]
const SPELL={
	"rise":["earth",[.30,.42],[],[.34,2.1]],"rift":["water",[.30,.5],[],[.36,2.2]],"terrace":["earth",[.40,.1],[],[.34,1.4]],
	"storm":["bolt",[.46,.0],[],[.44,.55]],"tempest":["bolt",[],[],[.40,4.6]],"meteor":["fire",[],[.42,.25],[.42,3.9]],
	"quake":["earth",[.46,.05],[],[.44,2.7]],"gale":["air",[],[.44,.35],[.38,2.6]],"tsunami":["water",[],[.44,1.2],[]],
	"caldera":["fire",[],[],[.44,5.2]],"heal":["light",[.30,.1],[],[.30,1.2]],"ward":["light",[.30,.06],[],[.26,1.3]],
	"purify":["light",[.26,.1],[],[.28,1.3]],"kinship":["light",[.26,.0],[],[.26,1.2]],"rally":["light",[.30,.0],[],[.22,1.2]],
	"trance":["light",[],[],[.30,1.8]],"recall":["air",[.22,1.3],[.30,.0],[]],"veil":["air",[],[.22,.1],[.26,1.6]],
	"echo":["light",[],[],[.28,1.2]],"mist":["dark",[.40,.0],[],[.32,2.2]],"hornets":["dark",[.30,.0],[],[]],
	"shove":["air",[.44,.0],[],[.28,1.1]],"osprey":["air",[],[.36,.45],[]],"cold":["",[],[],[]]}
const ELEMENT={"upwell":"earth","undertow":"water","skyfire":"bolt","bloom":"light","firestorm":"fire","earthquake":"earth","tsunami":"water",
	"gale":"air","ward":"light","veil":"air","terrace":"earth","purify":"light","caldera":"fire","echo":"light","tempest":"bolt","rally":"light",
	"miasma":"dark","shove":"air","kinship":"light","hornets":"dark","trance":"light","osprey":"air","recall":"air"}
const HEAVY=["rise","rift","storm","tempest","meteor","quake","gale","tsunami","caldera","terrace","shove"]

var takes=true
var beds=true
var battle=true
var magic=true
var space=true
var due=[]          # layered parts still to come: [seconds left, cue, gain, point, side]
var rng=RandomNumberGenerator.new()
# Fighting heard at the listener, in blows a second.
var close=.0
var wide=.0
var tally=.0
var tally_wide=.0
var side=.0
var side_sum=.0
var heat=.0         # 0 quiet, 1 the biggest clash
var lull=.0
var next_moment=.0
var next_cry=.0
var next_blow=.0
var blow_run=0
var next_soft={}
var last_kind=""
var onset=false
var moments=0
var duck_to=1.
var duck_hold=.0
var duck_gain=1.
var mood_id=""
var mood_next=""
var mood_level=.0
var amb={}
var amb_at=.0

func read_flags():
	takes=Looks.on("snd_takes")
	beds=Looks.on("snd_beds")
	battle=Looks.on("snd_battle")
	magic=Looks.on("snd_magic")
	space=Looks.on("snd_space")

# Paper instead of a click when a page really turns.
func page(b,plain):
	if takes:b.fx("page_turn",.42)
	else:b.fx("click",plain)
func book(b):
	if takes:b.fx("chapter_open",.34,.6)

func names(id):
	var list=[]
	for i in COUNTS.get(id,0):list.append("c45_"+id+str(i+1))
	return list

func register(b):
	rng.randomize()
	read_flags()
	for id in COUNTS:
		if !b.pools.has(id):b.pools[id]=names(id)
	# Fighters are men, so men cry out. Women and children have their own body and stay quiet.
	b.pools["fall_voice"]=names("fall_man")
	if takes:
		for key in REPLACE:
			var list=[]
			for id in REPLACE[key]:list.append_array(names(id))
			if !list.is_empty():b.pools[key]=list
		for key in GROW:
			for id in GROW[key]:b.pools[key]=b.pools[key]+names(id)
	if beds:
		for key in BEDS:
			var list=names(BEDS[key])
			if list.is_empty():continue
			b.pools[key]=list
	for id in COUNTS:
		if !loops(id):continue
		for key in names(id):b.get_clip(key).loop=true
	b.pools["mood"]=names("amb_shore_night")

func loops(id):
	return id.begins_with("amb_") or id.begins_with("bed_") or id.begins_with("bat_") or id in ["rain","hive","bonfire","hull_burn","oars_quiet","vigil_hum","sermon_talk"]

func family(n):
	if n.begins_with("mg_") or n.begins_with("mage_"):return "mg"
	return COMMON.get(n,"")

func reset():
	due.clear()
	amb.clear()
	close=.0
	wide=.0
	tally=.0
	tally_wide=.0
	heat=.0
	lull=.0
	onset=false
	next_moment=.0
	next_cry=.0
	next_blow=.0
	next_soft.clear()
	blow_run=0
	duck_to=1.
	duck_hold=.0
	mood_id=""
	mood_next=""
	mood_level=.0

# ---------------------------------------------------------------- battle
# Called for each real blow. No scan of the armies and no random stream of
# the simulation: the sound only listens.
func blow(b,g,u,p):
	if !battle:return
	var near=g.distance_gain(p)
	if !g.visible_at(p):near*=.3
	tally_wide+=1.
	if near<.05:return
	var here=near*b.focus_gain
	tally+=here
	side_sum+=here*b.pan_for(g,p,near)
	if here<.34 or b.clock<next_moment or b.lesson_blocked():return
	if !g.get_viewport().get_visible_rect().has_point(g.position2(p)):return
	if heat<.10 and lull<3.:return
	# One heard moment, then room for the crowd again. Bigger fights bring
	# them a little closer together, never on a fixed beat.
	var opening=!onset
	next_moment=b.clock+rng.randf_range(2.1,5.2)-1.1*heat
	if opening:
		onset=true
		if close+tally<2.5:return
		if b.spot("shield_crash",p,.56,.1,0):moments+=1
		if heat>.2 or tally_wide>5.:cry(b,p,.42,.34)
		return
	var roll=rng.randf()
	if heat>.34 and b.clock>=next_cry:
		cry(b,p,.40)
		return
	var n="shield_crash" if roll<.46 else ("blade_ring" if roll<.76 else "shaft_break")
	if n==last_kind:n=["blade_ring","shaft_break","shield_crash"][["shield_crash","blade_ring","shaft_break"].find(n)]
	last_kind=n
	if b.spot(n,p,{"shield_crash":.48,"blade_ring":.40,"shaft_break":.41}[n]*(.86+.2*heat),.1,0):moments+=1

func cry(b,p,gain,wait=.0):
	next_cry=b.clock+rng.randf_range(12.,21.)
	due.append([wait,"war_cry",gain,p,0])

# Irregular spacing for single blows. Two or three may answer each other
# quickly, then the crowd carries the next half second.
func room(b,family0,near):
	if !battle or heat<.12:return true
	if family0 in ["walk","mass","bows"]:
		# Feet, bodies and slings belong to the crowd once it is loud.
		if b.clock<next_soft.get(family0,-1.):return false
		next_soft[family0]=b.clock+rng.randf_range(.5,.8+1.1*heat)
		return true
	if family0 not in ["contact","airpass","strain"]:return true
	if b.clock<next_blow:return false
	if blow_run>0:
		blow_run-=1
		next_blow=b.clock+rng.randf_range(.07,.19)
	else:
		blow_run=rng.randi_range(0,2)
		next_blow=b.clock+rng.randf_range(.24,.44+.62*heat)*(1.25-.4*near)
	return true

func blow_gain(family0):
	if !battle or family0 not in ["contact","airpass","strain","walk","fall"]:return 1.
	return 1.-(.42 if family0 in ["airpass","walk"] else .20)*heat

func feed(b,name,weight,pan,range0,owner=1):
	if weight<.004 or !b.live.has(name):return
	var layer=b.live[name]
	layer.side=pan
	layer.owner=owner
	layer.weight=clampf(weight,.0,1.)
	layer.range=range0
	layer.fresh=true

func battle_step(b,g,dt):
	var k=1.-exp(-dt*(1.7 if tally>close*dt else .62))
	close=lerpf(close,tally/maxf(dt,.001),k)
	wide=lerpf(wide,tally_wide/maxf(dt,.001),1.-exp(-dt*(1.4 if tally_wide>0 else .5)))
	if tally>.0:
		side=lerpf(side,clampf(side_sum/tally,-.7,.7),1.-exp(-dt*1.6))
		lull=.0
	else:lull+=dt
	tally=.0
	tally_wide=.0
	side_sum=.0
	heat=lerpf(heat,smoothstep(1.2,46.,close),1.-exp(-dt*1.1))
	if lull>9.:onset=false
	if !battle or g.state!="play":return
	var lens=(.30+.70*b.altitude_gain)*sqrt(duck_gain) # leave air around a spell or an alarm
	var share=clampf(1.-close/maxf(.5,wide*.55),.0,1.)
	feed(b,"bat_mid",smoothstep(1.2,15.,close)*(1.-.55*smoothstep(26.,70.,close))*lens,side,.55+.45*b.altitude_gain)
	feed(b,"bat_near",smoothstep(6.,38.,close)*lens,side*.7,.35+.65*b.altitude_gain)
	feed(b,"bat_roar",smoothstep(22.,95.,close)*(.55+.45*lens),side*.4,.30+.70*b.altitude_gain)
	feed(b,"bat_far",smoothstep(4.,60.,wide)*(.35+.65*share)*(1.-.75*heat),side*.3,.35)

# ---------------------------------------------------------------- magic
func windup(b,id,p,team=0):
	if !magic or !ELEMENT.has(id):return
	add(b,.0,"mg_"+ELEMENT[id]+"_cast",.34 if !team else .24,p)

func interrupted():
	for i in range(due.size()-1,-1,-1):
		if due[i][1].ends_with("_cast"):due.remove_at(i)

func release(b,cue,p,scale=1.):
	if !magic or !SPELL.has(cue):return
	var row=SPELL[cue]
	if cue in HEAVY:duck(.70,.55)
	# The gathering ends where the spell begins.
	for e in b.actors:
		if e.family=="mg" and e.key.contains("_cast"):e.target=.0
	var part=["boom","fly","tail"]
	for i in 3:
		if row[i+1].is_empty():continue
		add(b,row[i+1][1],"mg_"+row[0]+"_"+part[i],row[i+1][0]*scale,p)

# The rest of a spell happens in the world: rocks land, the wave breaks,
# the wind lets go. Those real contacts call here through spot().
func struck(b,n,p,gain,source):
	if n=="fallen" and takes and b.get_parent().state=="play":
		# The body is always the fall. Only some of them cry out.
		if rng.randf()<.36:add(b,.0,"fall_voice",.19,p)
		return
	if !magic or b.get_parent().state!="play":return
	match n:
		"impact":
			if b.clock<b.recent.get("mg_hit_fire",-9.)+(.92 if !source else .4):return
			b.recent["mg_hit_fire"]=b.clock
			add(b,.0,"mg_fire_boom",.40 if source else .33,p)
		"zap":
			if b.clock<b.recent.get("mg_hit_bolt",-9.)+1.7:return
			b.recent["mg_hit_bolt"]=b.clock
			add(b,.0,"mg_bolt_boom",.30,p)
		"gust":
			add(b,.0,"mg_air_boom",.46,p)
			duck(.70,.6)
		"wave":
			add(b,.0,"mg_water_boom",.52,p)
			add(b,2.2,"mg_water_tail",.42,p)
			duck(.66,.9)

# The score steps back for a signal, once, and never for less than it needs.
func sounded(n,near):
	if !takes:return
	if n in ["warn","horn"]:duck(.62,1.1)
	elif n in ["bell_ring","drum_far"] and near>.2:duck(.70,1.5)

func add(b,wait,cue,gain,p):
	if !b.pools.has(cue) or b.pools[cue].is_empty() or due.size()>=24:return
	due.append([wait,cue,gain,p,0])

func duck(level,hold):
	duck_to=minf(duck_to,level)
	duck_hold=maxf(duck_hold,hold)

# ---------------------------------------------------------------- places
# A scene or a mission may ask for its own bed: mood("amb_gorge",.8). Send an
# empty name to let it go. One bed at a time, always through silence.
func mood(id,level=1.):
	mood_next=id if COUNTS.has(id) else ""
	mood_level=clampf(level,.0,1.)

func places(b,g):
	amb.clear()
	if !beds or g.front or g.state=="menu" or g.booting or !is_instance_valid(g.world):return
	var low=b.focus_gain*(.35+.65*b.altitude_gain)
	if low<.03:return
	var homes=.0
	var pan=.0
	for site in g.dwellings:
		if is_instance_valid(site.node) and site.node.visible:
			var n=1.-smoothstep(2.4,13.,site.p.distance_to(g.centre))
			homes+=n
			pan+=n*b.pan_for(g,site.p,n)
	if g.expedition and g.village:
		for site in g.village.sites:
			if site.state=="ready":
				var n=1.-smoothstep(2.4,13.,site.p.distance_to(g.centre))
				homes+=n
				pan+=n*b.pan_for(g,site.p,n)
	pan=clampf(pan/maxf(1.,homes),-.5,.5)
	var calm=(1.-.92*heat)*(1.-.7*clampf(b.airs.x,.0,1.))
	if b.hot:calm*=.45
	var night=clampf(b.airs.w,.0,1.)
	var life=smoothstep(.7,3.4,homes)*low*calm
	amb["amb_village_day"]=[life*(1.-smoothstep(.12,.6,night)),pan]
	amb["amb_village_night"]=[life*smoothstep(.2,.75,night),pan]
	amb["amb_shore_night"]=[b.wet*smoothstep(.2,.8,night)*low*calm,b.coast_side]
	var snow=clampf(b.airs.y,.0,1.)*b.snowbank
	amb["amb_snow_hush"]=[snow*(1.-smoothstep(.2,.7,b.breeze))*low,.0]
	amb["amb_ash"]=[smoothstep(.08,.7,b.airs.z)*low,.0]
	amb["amb_summit"]=[smoothstep(2.1,4.2,g.world.altitude(g.centre))*low*(1.-.6*heat),.0]
	if g.fleet and b.wet>.03:
		var boats=.0
		var lean=.0
		for c in g.fleet.items:
			if c.air or c.velocity>.06:continue
			var n=1.-smoothstep(1.5,9.,c.p.distance_to(g.centre))
			boats+=n
			lean+=n*b.pan_for(g,c.p,n)
		amb["amb_harbour"]=[smoothstep(.3,1.8,boats)*low*calm,clampf(lean/maxf(.6,boats),-.6,.6)]

func step(b,dt,g):
	if duck_hold>.0:
		duck_hold-=dt
		duck_gain=lerpf(duck_gain,duck_to,1.-exp(-dt*16.))
	else:
		duck_to=1.
		duck_gain=lerpf(duck_gain,1.,1.-exp(-dt*1.9))
	battle_step(b,g,dt)
	if g.state!="play":return
	for i in range(due.size()-1,-1,-1):
		due[i][0]-=dt
		if due[i][0]>.0:continue
		var e=due[i]
		due.remove_at(i)
		b.spot(e[1],e[3],e[2],.04,0)
	if b.clock>=amb_at:
		amb_at=b.clock+.24
		places(b,g)
	for name in amb:feed(b,name,amb[name][0],amb[name][1],1.)
	if mood_next!=mood_id:
		if b.live.mood.volume<.0015 or mood_id=="":
			mood_id=mood_next
			if mood_id!="":
				b.pools["mood"]=names(mood_id)
				b.bags.erase("mood")
	elif mood_id!="":feed(b,"mood",mood_level,.0,1.)
