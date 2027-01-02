extends RefCounted

# Build 45 score. Every cue grows out of one lantern signal: two short notes,
# then a third, a little late. The ten older tracks stay in their own bag in
# mix.gd; this adds a piece of its own for each mission, a battle layer in
# three strengths that share one clock, and an ending for every result.
const Looks=preload("res://looks.gd")
const PRE="c45_m_"
const BAR=2.5
const BATTLE=["battle_low","battle_high","battle_last","four_fronts"]
const QUIET_BEATS=["v7t","v9a","v9i"]
const FOUR_BEATS=["v9g","v10f"]
const ENTER=[3,12]
const HIGH_AT=20
const LONGEST=150.
const BREATHER=45.
const STORY_GAIN=1.04
const BATTLE_GAIN=.56

var on=false
var layers:AudioStreamPlayer
var mix=[.0,.0,.0,.0]
var goal=[.0,.0,.0,.0]
var battle=false
var level=.0
var mood=1.
var fighters=0
var crowd=.0
var forced=-1
var next_count=.0
var hot_for=.0
var quiet_for=60.
var strong_for=.0
var in_battle=.0
var rest=.0
var wait_bar=-1.
var strength=-1
var turn=0
var stage=-2
var result:AudioStreamPlayer
var result_queue=[]
var result_at=-1.
var result_done=false
var result_gain=.0
var log_rows=[]
var known={}

static func file(name0:String)->String:
	# Scenes may say end_m01, m_end_m01, mu_end_m01 or the whole file name.
	var base=name0.trim_prefix("c45_").trim_prefix("mu_").trim_prefix("m_")
	return PRE+base

func has(name0:String)->bool:
	var key=file(name0)
	if !known.has(key):known[key]=ResourceLoader.exists("res://sound/"+key+".ogg")
	return known[key]

func prepare(b):
	on=Looks.on("story_score")
	if !on:return
	result=AudioStreamPlayer.new()
	b.add_child(result)
	layers=AudioStreamPlayer.new()
	b.add_child(layers)
	var pack=AudioStreamSynchronized.new()
	pack.stream_count=BATTLE.size()
	for i in BATTLE.size():
		if !has(BATTLE[i]):
			on=false
			return
		var clip=b.get_clip(file(BATTLE[i]))
		clip.loop=true
		pack.set_sync_stream(i,clip)
		pack.set_sync_stream_volume(i,-80.)
	layers.stream=pack
	layers.volume_linear=.0

func owns(key:String)->bool:
	return on and key.begins_with(PRE)

# Mission n opens with its own piece, then its second one where the story is
# long, then one older track, and round again. Skirmishes keep the ten.
func choice(b,g)->String:
	if !on:return ""
	var now=g.stage_index if g.mission else -1
	if now!=stage:
		stage=now
		turn=0
	if stage<0:
		var night=b.airs.w>.55
		if night and quiet_for>90. and b.song!=file("calm") and has("calm"):return file("calm")
		return ""
	var rows=["m%02d"%(stage+1)]
	if has("m%02db"%(stage+1)):rows.append("m%02db"%(stage+1))
	rows.append("")
	var pick=rows[turn%rows.size()]
	turn+=1
	return file(pick) if pick!="" and has(pick) else ""

func restarted():
	turn=0

func gain(key:String)->float:
	return STORY_GAIN if owns(key) else 1.

func scene(g)->bool:
	var c=g.get("cinema")
	return c!=null and c.has_method("active") and c.active()

# True when this result is told by a scene of its own.
func staged_result(g)->bool:
	if !on or g.state not in ["won","lost"] or g.get("shared") and g.state=="won" or !g.has_method("ending_scenes"):return false
	return !g.ending_scenes(g.state=="won").is_empty()

func hush(g)->bool:
	if !g.mission:return false
	if g.mission.has_method("silent") and g.mission.silent():return true
	# Above the Clouds has no battle music until a warning fire is lit.
	if g.stage_index==5 and g.hp>=120. and g.mission.get("tale")!=null and g.mission.state.get("memory",{}).get("quiet6",true):return true
	return g.mission.get("tale")!=null and g.mission.page() in QUIET_BEATS

func note(b,what):
	log_rows.append([snappedf(b.clock,.01),what])
	if log_rows.size()>60:log_rows.pop_front()
	if b.mix_debug:print("SCORE ",snappedf(b.clock,.01)," ",what)

func count(g):
	if forced>=0:
		crowd=.0
		fighters=forced
		return
	# Fighters let go of a target between blows. The number falls slowly, so a
	# crowd in the middle of a fight does not look like two people for a moment.
	var n=0
	for u in g.units:
		if u.hp>.0 and u.target>=0 and !u.ship:n+=1
	crowd=maxf(n,crowd*.88)
	fighters=0 if crowd<1. else roundi(crowd)

func wanted(b,g,dt)->int:
	# -1 calm, 0 low, 1 high, 2 last stand, 3 four peoples at one stone
	if b.clock>=next_count:
		next_count=b.clock+.4
		count(g)
	var busy=b.hot and (fighters>=ENTER[0 if g.mission else 1] or g.home_flash>.0)
	hot_for=hot_for+dt if busy else .0
	quiet_for=.0 if busy else quiet_for+dt
	strong_for=strong_for+dt if busy and fighters>=HIGH_AT else maxf(.0,strong_for-dt*.4)
	if rest>.0:rest-=dt
	var last=g.hp>.0 and g.hp<120. and b.hot
	if !battle:
		if last or (rest<=.0 and hot_for>(6. if g.mission and g.stage_index==5 else 1.8)):return choose(g,last)
		return -1
	in_battle+=dt
	if quiet_for>12.:return -1
	if in_battle>LONGEST and !last:
		rest=BREATHER
		return -1
	return choose(g,last)

func choose(g,last)->int:
	if last:return 2
	if g.mission and g.mission.has_method("page") and g.mission.page() in FOUR_BEATS and fighters>=6:return 3
	return 1 if strong_for>4. or (strength==1 and strong_for>.0) else 0

func step(b,dt,g):
	if !on:return
	results(b,dt,g)
	var play=g.state=="play" and !g.front and !g.booting
	var quiet=b.muted or b.music<=.001 or b.vol<=.001
	var hold=quiet or g.state=="pause"
	if !play and g.state!="pause":
		if battle:leave(b,"over")
		quiet_for=60.
		hot_for=.0
		strong_for=.0
		crowd=.0
	var silent=play and hush(g)
	if play and !hold:
		var want=-1 if silent or scene(g) else wanted(b,g,dt)
		if want>=0 and !battle:enter(b,want)
		elif want<0 and battle:leave(b,"calm")
		elif battle and want!=strength:shift(b,want)
	# The music slider can be heard in a pause, in the middle of a battle too.
	var still=quiet or (g.state=="pause" and !b.audition)
	if layers.playing and layers.stream_paused!=still:layers.stream_paused=still
	if hold:return
	# Strength changes only on a bar line of the running pattern.
	if battle and wait_bar>=.0:
		var at=layers.get_playback_position()
		if at>=wait_bar or at<wait_bar-BAR*1.5:
			wait_bar=-1.
			for i in goal.size():goal[i]=1. if i==strength else .0
			note(b,"bar "+BATTLE[strength])
	for i in mix.size():
		mix[i]=move_toward(mix[i],goal[i],dt/BAR)
		layers.stream.set_sync_stream_volume(i,linear_to_db(maxf(.0001,sin(mix[i]*PI*.5))))
	level=move_toward(level,1. if battle else .0,dt/(2. if battle else 5.))
	if !battle and level<=.0 and layers.playing:layers.stop()
	# Quiet beats keep a soft score: a player hears full silence as missing music.
	# Only the short wait for an answer is really still.
	var waits=silent and g.mission.has_method("silent") and g.mission.silent()
	var calm=.0 if waits or !play else (.6 if silent else 1.)*(1.-level)
	mood=move_toward(mood,calm,dt/(2.5 if calm<mood else 5.))

func enter(b,want):
	battle=true
	in_battle=.0
	strength=want
	wait_bar=-1.
	for i in goal.size():
		goal[i]=1. if i==want else .0
		if !layers.playing:mix[i]=goal[i]
	if !layers.playing:
		layers.volume_linear=.0
		layers.play()
	note(b,"battle "+BATTLE[want]+" fighters "+str(fighters))

func leave(b,why):
	battle=false
	strength=-1
	wait_bar=-1.
	note(b,"battle ends, "+why)

func shift(b,want):
	strength=want
	wait_bar=(floorf(layers.get_playback_position()/BAR)+1.)*BAR
	if wait_bar>=90.:wait_bar=.0
	note(b,"next bar "+BATTLE[want])

# The mood waits in place under a battle instead of playing on unheard.
func parked()->bool:
	return on and mood<=.0005

func levels(b,duck:float):
	if !on:return
	var master=b.vol*b.master_gate*b.music
	var story=float(b.get("scene_music")) if b.get("scene_music")!=null else 1.
	layers.volume_linear=BATTLE_GAIN*master*duck*story*sin(level*PI*.5)
	result.volume_linear=result_gain*.6*master*duck

# A result without a story scene still gets its own ending.
func results(b,dt,g):
	var over=g.state in ["won","lost"]
	if !over:
		if result_at>=.0 or result.playing:
			result_gain=move_toward(result_gain,.0,dt/.6)
			result_queue.clear()
			if result_gain<=.0:
				result.stop()
				result_at=-1.
		result_done=false
		return
	if scene(g) or staged_result(g):
		result_done=true
		result_queue.clear()
		# After a loss the page with the result stood in silence until somebody clicked.
		if g.state=="lost" and !scene(g) and has("still_cold"):
			if !result.playing:
				result.stream=b.get_clip(file("still_cold")).duplicate()
				result.stream.loop=true
				result_gain=.0
				result.volume_linear=.0
				result.play()
				note(b,"quiet after a loss")
			result_gain=move_toward(result_gain,.55,dt/3.6)
			return
		if result.playing:
			result_gain=move_toward(result_gain,.0,dt/1.2)
			if result_gain<=.0:result.stop()
		return
	if !result_done:
		result_done=true
		result_queue=endings(g)
		result_at=b.clock+(1.5 if g.get("shared") else 2.6 if g.state=="won" else .9)
	if result_at>=.0 and b.clock>=result_at and !result.playing and !result_queue.is_empty():
		var key=result_queue.pop_front()
		if has(key):
			result.stream=b.get_clip(file(key))
			result.stream.loop=false
			result_gain=1.
			result.volume_linear=.0
			result.play()
			note(b,"ending "+key)

func endings(g)->Array:
	if g.state=="lost":return ["lose"]
	if g.get("shared"):return ["finale","end_long"]
	if g.mission:
		return ["end_m10","finale","credits"] if g.stage_index==9 else ["end_m%02d"%(g.stage_index+1)]
	return ["end_long"] if g.expedition else ["end_twin"]
