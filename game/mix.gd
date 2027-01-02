extends Node
var drift=preload("res://drift.gd").new()
var islands=preload("res://island_events.gd").new()
var valley=preload("res://valley_score.gd").new()
var story=preload("res://score_director.gd").new()
var s45=preload("res://sound45.gd").new() # build 45 takes, beds, crowd and spell layers

func gate_state(p,before,after,people,foes):
	islands.gate_state(self,p,before,after,people,foes)

# In a match with other people: is this about somebody else's tribe? Then no
# words, no clicks and no fanfares here. What happens in the world is heard as
# always.
func deaf()->bool:
	var g=get_parent()
	return g!=null and (g.get("hush")==true or g.get("shared")==true and g.row!=g.me)

func welcome(p,role,total=1):
	if deaf():return false
	# Not in the first breaths after a scene.
	var c=get_parent().get("cinema") if get_parent() else null
	if c and get_parent().elapsed-c.closed_at<5.:return false
	return islands.notice(self,"camp" if role=="camp" else "arrival",p,total)

func notice(kind,p):
	if deaf():return false
	return islands.notice(self,kind,p)

func pick(kind,unit_count=1,speak=false):
	if deaf():return false
	return islands.pick(self,kind,unit_count,speak)

const INTERACTIONS=preload("res://sound/interactions.tres")
const ENCOUNTERS=preload("res://sound/encounters.tres")
# Each four-take pool contains one complete performance per event. The
# layered transients use one playback slot, including at the busiest gate.
const ENCOUNTER_TAKES=["ballista","windlass","boards","masonry","hook","stagger","framefall",
	"spark","burn","balm","mend","tempest","cinder"]
# Shared cap across weapons. Make room for a rare lookout shot and
# the matching catch on its windlass, even in a crowded melee.
const FIELD_WINDOW=2.36
const FIELD_LIMIT={"airpass":9,"windlass":17,"casting":11,"help":11,
	"bows":12,"spell_hit":13,"restoring":13,"contact":15,"watchbow":18}

# Number of takes, gain, listener recovery, shared event budget.
# Each part has its own recovery so a basket can land after tearing.
const ACTION_CUES={
	"prayer_in":[4,.271,1.42,"priest"],"prayer_yes":[4,.341,.97,"priest"],"prayer_out":[3,.146,1.19,"priest"],
	"balloon_pop":[4,.456,.484,"air"],"balloon_tear":[4,.313,.536,"air"],
	"balloon_land":[4,.448,.502,"air"],"balloon_water":[4,.411,.527,"air"],
	"eagle_lock":[3,.144,2.38,"bird"],"eagle_dive":[4,.231,1.56,"bird"],
	"structure_crack":[4,.267,.452,"ruins"],"structure_debris":[4,.239,.53,"ruins"],
	"structure_roof":[4,.401,.548,"ruins"],"structure_settle":[4,.208,.623,"ruins"],"lantern":[3,.195,13.2,"quiet"],"circle":[4,.254,25.9,"quiet"]}
const ACTION_BUDGET={"priest":[4,4.93],"air":[7,3.54],"ruins":[7,3.16],"bird":[4,5.08],"quiet":[2,21.]}

func action_bank():
	for key in ACTION_CUES:
		var list=[]
		for j in ACTION_CUES[key][0]:
			var id=("sd_sx_roof" if key=="structure_roof" else "sd_rite_"+key)+str(j+1)
			assert(bank.has(id),"Missing event take "+id)
			list.append(id)
		pools["act_"+key]=list

func action_cue(p,n,id,weight=1.):
	if !ACTION_CUES.has(n):return false
	var g=get_parent()
	if g.state!="play" or g.front or muted or vol<=.001 or effects<.01:return false
	var spec=ACTION_CUES[n]
	var family=spec[3]
	var near=g.distance_gain(p)*focus_gain*(.56+.44*altitude_gain)
	if near<.085:return false
	if !g.visible_at(p):near*=.236
	if family=="ruins":
		if near<.095:return false
		if n in ["structure_debris","structure_settle"] and clock-recent.get("act_structure_roof",-100.)<.237:return false
	if family=="quiet":
		if hot or action>.32 or near<.27 or clock<recent.get("notice",-100.)+2.7:return false
		if clock<maxf(recent.get("act_circle",-100.),recent.get("act_lantern",-100.))+2.14:return false
		if !g.get_viewport().get_visible_rect().has_point(g.position2(p)):return false
	if n=="eagle_lock" and (clock<recent.get("osprey",-100.)+.86 or lesson_blocked()):return false
	var key="actions/"+family
	var limits=ACTION_BUDGET[family]
	if !series.has(key):series[key]=[]
	var times=series[key]
	while !times.is_empty() and clock-times[0]>limits[1]:times.pop_front()
	# Keep one slot for the largest falling mass. Suppress duplicate small
	# fragment sounds if that impact occurs in the same frame.
	if times.size()>=limits[0]-int(n in ["structure_debris","structure_settle"]):return false
	var source=810000000+int(id)
	if !fx("act_"+n,spec[1]*weight,spec[2],near,pan_for(g,p,near),source):return false
	if n=="structure_roof":
		for event in actors:
			if event.family=="act_structure_debris" and event.source==source:event.fade=true
	times.append(clock)
	return true

func prayer(p,event,priest_id):
	match event:
		"begin":return action_cue(p,"prayer_in",priest_id)
		"success":return action_cue(p,"prayer_yes",priest_id)
		"break":
			for e in actors:
				if e.family=="act_prayer_in" and e.source==810000000+int(priest_id):e.fade=true
			return action_cue(p,"prayer_out",priest_id)
	return false

func balloon_break(p,event,id):
	return action_cue(p,"balloon_"+event,id)

func structure(p,kind,id,weight=1.):
	var force=lerpf(.53,1.08,smoothstep(.15,.96,weight)) if kind=="roof" else 1.
	return action_cue(p,"structure_"+kind,id,force)

func breaking(p,kind,size,source,level):
	# A lightly built house gives at its joints. A stone foundation has
	# a longer, lower failure. Never double the onset with a shatter.
	var stone=kind in ["hearth","hall","longhouse","mooring","shrine","totem","stone","statue","spire","tidestone","gate","gatehouse"]
	var mass=lerpf(.85,1.07,smoothstep(.58,2.16,size))
	return spot("collapse",p,level*mass,.53,source,"" if stone else "sx_framefall")

func osprey_dive(p,event,id):
	return action_cue(p,"eagle_"+event,id)

func circle_start(p,id):
	return action_cue(p,"circle",id)

func lantern(p,id):
	return action_cue(p,"lantern",id)

const PACK=preload("res://sound/pack.tres")
# Count, volume and shared recovery. Each animal also has local recovery.
# The recordings of build 45 take their place in sound45.gd; wolf() has their levels.
const CREATURES={"warn":[4,.298,2.73],"bite":[6,.242,.403],"hurt":[4,.227,.612],
	"fall":[4,.316,.728],"call":[4,.348,47.],"minnow":[4,.113,2.4]}

func animals():
	var clips=PACK.get_meta("clips")
	for key in clips:
		var clip=AudioStreamOggVorbis.load_from_buffer(Marshalls.base64_to_raw(clips[key]))
		assert(clip and clip.get_length()>.08,"Broken animal cue "+key)
		bank[key]=clip
	for name in CREATURES:
		var pool=[]
		for j in CREATURES[name][0]:pool.append("sd_pack_"+name+str(j+1))
		pools["wolf_"+name if name!="minnow" else "minnow"]=pool

# Gain and shared recovery of the new takes. A bite and a death always sound:
# they belong to something seen at that very moment.
const PACK_TONES={"warn":[.47,.9],"snarl":[.50,.12],"bite":[.56,.05],"snap":[.27,.05],"hurt":[.45,.2],"fall":[.55,.5],"call":[.52,9.]}
var howl_span=3.       # seconds the last howl lasts, for the wolf that sings it
var howl_heard=3.      # and how long the voice itself is heard before it dies away
const HOWL_VOICE={"c45_wolf_howl1":3.4,"c45_wolf_howl2":2.95,"c45_wolf_howl3":3.3}

# story: a mission asks for this howl, so it need not wait for a quiet moment.
func wolf(p,id,kind,story=false):
	if !PACK_TONES.has(kind):return false
	if kind in ["hurt","fall"]:
		# One throat, one voice: the growl breaks off when the blow lands.
		for e in actors:
			if e.source==990000+int(id) and (e.key.contains("growl") or e.key.contains("snarl")):e.fade=true
		if kind=="fall":sources.erase(str(990000+int(id))+"/wolf_fight")
	var g=get_parent()
	if g.state!="play" or g.front or muted or vol<=.001 or effects<.01:return false
	var near=g.distance_gain(p)*focus_gain
	if near<.08 and !(story and kind=="call"):return false
	if !g.visible_at(p):near*=.236
	if kind=="call":
		if story:near=maxf(near,.45)
		elif near<.189 or hot or action>.11 or voice.playing or calls.playing or lesson_blocked():return false
		elif clock<recent.get("wolf_other",-100.)+6.84 or clock<recent.get("notice",-100.)+6. or clock<recent.get("wolf_call",-100.)+47.:return false
		elif clock<recent.get("finch",-100.)+12. or clock<recent.get("tern",-100.)+12.:return false
	elif kind in ["snarl","hurt","warn"] and clock<recent.get("wolf_other",-100.)+.12:return false
	var tone=PACK_TONES[kind]
	var source=990000+int(id)
	if !fx("wolf_"+kind,tone[0],tone[1],near,pan_for(g,p,near),source):return false
	if kind=="call":
		next_bird=maxf(next_bird,clock+19.)
		for e in actors:
			if e.family=="wolf_call" and e.source==source and e.start==clock:
				howl_span=e.node.stream.get_length()/maxf(.5,e.node.pitch_scale)
				howl_heard=HOWL_VOICE.get(e.key,howl_span*.8)/maxf(.5,e.node.pitch_scale)
		# At night a pack far beyond the hills answers, one group after the other,
		# and the music leaves them room.
		if g.climate.state.x>.35:
			var from=talk_rng.randf()*TAU
			for j in 3:s45.add(self,howl_heard-.15+[.0,.85,1.9][j],"wolf_far",[.46,.38,.30][j],g.centre+Vector2.from_angle(from+[.0,.8,-.6][j])*4.)
			s45.duck(.42,howl_heard+5.)
	else:recent.wolf_other=clock
	return true

# The singer was disturbed: the note breaks off with the pose, and nobody answers.
func hush_wolf(id):
	for e in actors:
		if e.family=="wolf_call" and e.source==990000+int(id):e.fade=true
	for i in range(s45.due.size()-1,-1,-1):
		if s45.due[i][1]=="wolf_far":s45.due.remove_at(i)
	s45.duck_hold=.0

func finish_tone():
	# A score, command or cast may share the last tick of a match.
	# Let the new chord land alone before the recorded result enters.
	hush_chant()
	if lesson_id!="" and !lesson_id.begins_with("won"):end_tutor()
	if voice.playing:
		intro_at=clock
		intro_span=.08
		cast_cut_voice=true
	for e in actors:
		if e.family!="" and e.family not in ["panel","ui"]:e.fade=true
	chapter=""
	deferred=""
	lesson_result=""
	answer_until=-1.
	return islands.victory(self)

# Birds call only while some of them are in the picture (flightlife.gd, net/shared_flights.gd).
func bird_pass(p,coastal,token):
	var g=get_parent()
	if clock<next_bird or !g.visible_at(p) or g.distance_gain(p)<.29:return false
	return wildlife(g,p,coastal,token)

var tracks={}
var bank={}
var recent={}
var last={}
var voice:AudioStreamPlayer
var hot=false
var muted=false
var action=0.0
var count=0
const FULL=.82
var vol=FULL
var effects=1.
var talk=1.
var sources={}
var voices={}
var channels=[]
const LIBRARY=["gale","gust","veil","terrace","caldera","tempest","splash","sling","salve","clash","launchboat","board","land","sink","paper","coin","tide"]
const COMMON={"mallet":"tool","frame":"rigging","lash":"rigging","joinery":"finished","pierce":"contact","deflect":"contact","skitter":"contact","furrow":"contact","punch":"contact","thunk":"contact","volley":"watchbow","arrow":"airpass","swipe":"airpass","trudge":"walk","paddle":"walk","landbody":"mass","under":"water","splinter":"crack","douse":"steam","fallen":"fall","effort":"strain","timber":"tree","collapse":"break","fray":"crowd","charge":"crowd","hit":"contact","clash":"contact","chop":"labor","carry":"labor","build":"labor","launch":"bows","sling":"bows","salve":"help","coin":"labor","click":"ui","clickb":"ui","paper":"ui","miss":"ui","splash":"water","board":"boats","basket":"boats","settle":"boats","ropes":"boats","land":"boats","death":"fall","shatter":"break","zap":"thunder","storm":"thunder","impact":"rock","meteor":"rock",
	"sx_windlass":"windlass","sx_spark":"casting","sx_burn":"spell_hit","sx_mend":"restoring"}
const COOLDOWN={"tool":.321,"rigging":.43,"finished":.476,"blister":.329,"rung":.225,"tree":.635,"watchbow":.39,"stoop":.46,"airpass":.23,"vocal":5.3,"mass":.41,"steam":.47,"crack":.49,"walk":.286,"strain":.79,"break":.74,"crowd":6.2,"contact":.156,"labor":.76,"bows":.21,"help":.91,"boats":.4,"ui":.056,"water":.32,"fall":.35,"thunder":.37,"rock":.26,
	"windlass":.629,"casting":.34,"spell_hit":.286,"restoring":.786}
const FEATURED=["safe","cold","shove","kinship","hornets","trance","osprey","recall","tsunami","collapse","fallen","gale","ward","veil","terrace","purify","caldera","echo","tempest","rally","rise","rift","heal","mist","storm","meteor","quake","warn","capture","horn","point","tide"]
var mix_debug=false
var played={}
var blocked={}
var takes={}
var music=.75
# The sound page asks to hear the music while the game is paused.
var audition=false
var clock=0.0
var airs=Vector4.ZERO
var pools={}

const SPY_TAKES={"spycoat":"sy_coat","spytorch":"sy_torch","spythatch":"sy_thatch","turncoat":"say_turncoat","spylit":"say_spylit","spyfound":"say_spyfound","stranger":"say_stranger"}
const SPY_SPARE={"spycoat":"hut","spytorch":"sx_spark","spythatch":"sx_burn"}
const SPY_ELSE={"turncoat":"hand","spylit":"","spyfound":"","stranger":""}
const LINES={"guardian":8,"move":8,"ready":6,"danger":5,"fall":3,"returning":3,"lost":3,"one":3,"both":3,"risevoice":4,"opening":2,"victory":2,"defeat":2,"hand":3,"mender":3,"jobs":4,"aboard":4,"landed":3,"sail":3,"camp":3,"longintro":2,"watch":3,"bank":3,"rival":3,"longwon":2,"longlost":2,"archer":3}
const Chants=preload("res://chants.gd")
const CHANTS=Chants.FILES
const SPEECH_GAP={
	"guardian":46.,"hand":28.,"slinger":28.,"archer":28.,"mender":28.,"camp":22.,
	"ready":11.9,"move":9.7,"jobs":10.2,"danger":18.,"lost":12.,"one":12.,"both":16.,
	"watch":18.,"returning":18.,"fall":9.,"aboard":9.,"landed":12.,"sail":10.,"risevoice":34.,
	"bank":12.,"rival":12.,"rush":29.
}
const MageVoice=preload("res://mage_sound.gd")
const FIELDS=["ready","move","jobs","aboard","landed","sail","rush","mage_select","mage_go","mage_attack"]
const MARKERS=["opening","longintro","victory","defeat","longwon","longlost"]
const EVENTS=["danger","fall","lost","both","bank","rival","watch","returning","mage_fallen"]
const JOBS=["guardian","hand","mender","archer","camp"]
var talk_rng=RandomNumberGenerator.new()
var bags={}
var calls:AudioStreamPlayer
var speech=""
var cast_id=""
var waiting_call=""
var last_call_request=-100.
var call_after=-100.
var phrase=""
var speak_until=-100.
var intro_at=.0
var intro_span=.0
var speech_target=.95
# Natural breaks between words, in seconds from these bundled performances.
# Short windows only. A cast must still respond to the command.
const BREATHS={
	"sd_opening1a":[.477,.586,.826,1.15],"sd_opening1b":[1.189],
	"sd_opening2a":[.306],"sd_opening2b":[.608,.785,.959,1.473,1.931,2.17,2.43],
	"sd_longintro1a":[.396,.788],"sd_longintro1b":[.56,1.29,1.409,1.675,2.08,2.37],
	"sd_longintro2a":[.453],"sd_longintro2b":[.57,1.299,1.716,2.054,2.157],
	"say_one2":[1.08],
	"say_move2":[0.473],
	"say_ready4":[0.448],
	"say_move1":[0.503],
	"say_move5":[0.503],
	"say_jobs2":[0.503],
	"say_jobs4":[0.432],
	"say_aboard3":[0.388],
	"say_aboard4":[0.938],
	"say_landed1":[0.938],
	"say_landed2":[0.288],
	"say_sail1":[0.522],
	"say_sail2":[0.638],
	"say_rush4":[0.578],
	"say_danger3":[0.703],
	"say_danger4":[0.508,0.682],
	"say_danger5":[0.693,1.458,1.933],
	"say_watch1":[0.233,0.993],
	"say_watch2":[0.188,0.448],
	"say_watch3":[0.623],
	"say_fall1":[0.233],
	"say_fall3":[0.782,1.302],
	"say_returning3":[0.233],
	"say_lost1":[0.217],
	"say_one1":[0.568,1.228,2.112],
	"say_one3":[0.568,1.157],
	"say_both1":[0.823,1.282,2.147],
	"say_both2":[0.843,1.167],
	"say_both3":[0.372,0.568,1.143,1.522],
	"say_risevoice4":[0.478],
	"say_guardian1":[1.177],
	"say_guardian4":[0.912],
	"say_guardian5":[0.557,1.127],
	"say_guardian6":[1.103],
	"say_camp3":[0.532],
	"say_hand3":[0.763,1.147],
	"say_mender2":[1.133],
	"say_bank2":[0.208],
	"say_rival3":[0.787],
	"say_longwon1":[0.208,1.127,1.958],
	"say_longlost1":[1.022],
	"say_defeat2":[1.272,2.598],
	"say_victory2":[1.143,1.598]
}
var cast_tail=.21
var cast_selected=false
var cast_crest=.0
var cast_release=.0
var cast_seek_fade=1.
var cast_handoff=.0
var cast_guide=1.
var cast_retiring
var cast_fade_from=.0
var cast_fade_time=.0
var cast_cut_voice=false
var cast_shifter
var cast_bus=-1
var cast_scaled=false
# The shouted third effort carries farther than the short breaths.
const EFFORT_REST={"tv_effort1":4.62,"tv_effort2":4.62,"tv_effort3":7.6}
var speech_max=0.
var age_battle=-100.
var fauna=RandomNumberGenerator.new()
var next_bird=.0
var next_land=.0
var wet=.0
var cover=.0
var breeze=.0
var canopy=.0
var leaf_motion=.0
var world_release=[]
var release_time=.0
const RELEASE_SECONDS=.076
const BED_LIMIT=.238
const RAIN_LIMIT=.391
const RAIN_PATHS=["rain","tv_rainbed1","tv_rainbed2","tv_rainbed3"]
const FLYBY_RAIN=["rain","tv_rainbed1"]
var title_silent=false
var clips_played={}
var line_history=[]
var critters=1.
var labor_gap=-100.
var last_charge=-100.
var next_charge_check=.0
var next_fray=.0
var answer_until=-1.
var answer_after=.0
var answer_source=-1
var answer_point=Vector2.ZERO
func pool_setup():
	talk_rng.randomize()
	for key in LINES:
		var list=[]
		for j in LINES[key]:list.append("say_"+key+str(j+1))
		pools[key]=list
	pools["rush"]=["say_rush1","say_rush3","say_rush4","say_rush5"]
	for key in CHANTS:pools["call_"+key]=CHANTS[key].duplicate()
	# Keep complete performances only. The fourth fall and effort are cut short.
	for key in ["effort","fallen","tsunami"]:
		var list=[]
		for j in 3:list.append("tv_"+key+str(j+1))
		pools[key]=list
	sample_bank()
	# Spy effects, and spy lines as soon as somebody has recorded them.
	for key in SPY_TAKES:
		var list=[]
		for j in 4:
			var file=SPY_TAKES[key]+str(j+1)
			if ResourceLoader.exists("res://sound/"+file+".ogg"):list.append(file)
		if !list.is_empty():pools[key]=list
		elif SPY_SPARE.has(key):pools[key]=pools[SPY_SPARE[key]].duplicate()
	MageVoice.register(self)
	make_players()
	for key in pools:
		for v in pools[key]:get_clip(v)
	calls=AudioStreamPlayer.new()
	cast_retiring=AudioStreamPlayer.new()
	add_child(calls)
	add_child(cast_retiring)
	cast_bus=AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(cast_bus,&"ShamanTiming")
	AudioServer.set_bus_send(cast_bus,&"Master")
	cast_shifter=AudioEffectPitchShift.new()
	cast_shifter.fft_size=AudioEffectPitchShift.FFT_SIZE_1024
	cast_shifter.oversampling=4
	AudioServer.add_bus_effect(cast_bus,cast_shifter)
	AudioServer.set_bus_effect_enabled(cast_bus,0,false)
const PALETTE = preload("res://sound/foley.tres")
const PALETTE_LAYERS={
	"mallet":7,"lash":4,"frame":4,"joinery":3,"magma":2,"blister":6,
	"pierce":5,"deflect":4,"skitter":4,"furrow":4,
	"rung":5,"finch":3,"tern":3,
	"ropes":3,"basket":3,"settle":3,
	"cold":3,"heal":3,"purify":3,"ward":3,"echo":3,"mist":3,"capture":3,"point":3,"horn":3,"rally":3,"warn":3,
	"timber":4,"collapse":4,"shatter":4,"charge":3,"fray":3,
	"rise":3,"rift":3,"storm":3,"meteor":3,"quake":3,"impact":4,"zap":4,
	"shove":3,"kinship":3,"hornets":3,"trance":3,"osprey":3,"recall":3,"stoop":3,"hive":3,
	"miss":3,"walk":6,"trudge":5,"paddle":5,
	"build":5,"chop":5,"hut":3,"launch":6,"volley":4,"arrow":6,
	"thunk":5,"punch":5,"swipe":4,"landbody":5,"splinter":4,
	"douse":4,"under":3,"hit":5,"carry":4,
	"wave":2,"twister":2,"bonfire":2,"oars":2,"canvas":2
}
const FOLLOW_LEVEL={"magma":.221,"hive":.536,"wave":.46,"twister":.413,"bonfire":.233,"oars":.257,"canvas":.204}
const WEATHER_BEDS=["sd_woodland1","sd_surf1","sd_alpine1","sd_sleet1","sd_night1","sd_lull1"]
const FOREGROUND=["charge","fray","mallet","lash","frame","joinery","blister","pierce","deflect","skitter","furrow","rung","stoop","launch","volley","clash","arrow","thunk","punch","swipe","landbody","fallen","effort","hit","build","chop","carry","walk","trudge","paddle","bonfire","canvas","oars","splinter"]
const BURST_RATE={"tool":[9,5.08],"rigging":[4,5.6],"finished":[2,4.52],"blister":[6,4.57],"rung":[11,3.6],"tree":[4,4.12],"watchbow":[3,3.8],"bows":[6,2.1],"contact":[8,2.22],"walk":[8,3.8],"labor":[4,4.7],"strain":[4,4.32],"fall":[4,3.9],"break":[4,3.5],"crowd":[2,21.],"ui":[8,1.48],"airpass":[5,2.41],"water":[4,2.52],"vocal":[2,10.],
	"windlass":[3,4.76],"casting":[4,2.55],"spell_hit":[5,2.73],"help":[3,4.35],"restoring":[3,4.35],"rock":[5,3.19],"thunder":[5,3.77]}
const LOOP_STEMS=["score","drones","drums","chorus","rain","caldera","tv_rainbed1","tv_rainbed2","tv_rainbed3"]
const WORLD_ALERTS=["warn","tide","horn","capture","point","rally"]
const HERO_FX=["shove","kinship","hornets","trance","osprey","recall","tsunami","gale","ward","veil","terrace","purify","caldera","echo","tempest","rally","rise","rift","heal","mist","storm","meteor","quake"]
const INTRO=["opening","longintro"]
const MAX_ONESHOTS=20
var available=[]
var actors=[]
var live={}
var series={}
var steps={}
var next_cleanup=.0
var info=[]
var last_skip={}
var deferred=""
var deferred_until=.0
var chapter=""
var next_chapter=.0
var voice_dim=1.
const CALL_GAIN=.654
var world_fade=1.
# A story scene brings its own music and quiet. Both rest at one.
var scene_music=1.
var scene_world=1.
# A story scene is on: the battle under it has no voice and no noise. Nobody who
# is not in the picture may speak. Set by cinema.gd.
var trace="fxlog" in OS.get_cmdline_user_args() # tests: name every effect that sounds
var scene_hold=false
var hold_gain=1.
var still=.0
var settle=1. # the camp comes back softly after a scene: no axe at full weight in the quiet
func step_hold(dt):
	hold_gain=move_toward(hold_gain,.0 if scene_hold else 1.,dt/(.25 if scene_hold else .8))
	# First two seconds of quiet: the dry knock of an axe right after the last word is what
	# sounded like a scratch. Then slowly up.
	still=2. if scene_hold else maxf(.0,still-dt)
	settle=.05 if still>.0 else move_toward(settle,1.,dt*.13)
	if !scene_hold:return
	deferred=""
	chapter=""
	waiting_call=""
	for e in actors:
		if e.family!="":e.fade=true
	if hold_gain>.0:return
	if voice.playing:voice.stop()
	if calls.playing:calls.stop()
	if lesson_id!="":end_tutor()
var focus_gain=1.
var altitude_gain=1.
var snowbank=.0
var backdrop={}
var coast_side=.0
var roof_side=.0
const WEATHER_PAN={"sd_surf1":"shore","tv_rainbed3":"shore","tv_rainbed2":"roof","tv_rainbed1":"gusts","sd_sleet1":"roof","sd_night1":"grove","sd_lull1":"gusts","sd_woodland1":"grove"}
var init_us=0
var master_gate=1.
var is_silent=false
var occupancy_peak=0

const SIDEBAR=preload("res://sound/sidebar.tres")
# Variation count, gain, repeat time. A neutral wood seat with crystal detail.
const BUTTONS={
	"hover":[5,.294,.435],"press":[5,.486,.133],"release":[4,.366,.14],
	"tab":[4,.501,.216],"armed":[4,.458,.281],"cancel":[3,.465,.233],
	"deny":[3,.509,.48],"confirm":[4,.492,.35],"ready":[3,.308,3.8]
}
var panel_last={}
var panel_due=.0
var panel_cue=""
var panel_outer=-1
var panel_contact=-100.
var panel_detail=false
var panel_quota={}
var panel_slot=""
var panel_pressed=""
var panel_quiet=false

func panel_budget(group,n,span):
	if !panel_quota.has(group):panel_quota[group]=[]
	var list=panel_quota[group]
	while !list.is_empty() and clock-list[0]>span:list.pop_front()
	if list.size()>=n:return false
	list.append(clock)
	return true

func panel_play(stage):
	if muted or effects<.01 or vol<=.001 or get_parent().state!="play":return false
	var settings=BUTTONS[stage]
	var strength=1.
	if clock-panel_last.get(stage,-40.)<settings[2]:return false
	if stage=="hover":
		# Keep ordinary decisions distinct. Skimming a whole row cannot run a scale.
		if clock-panel_contact<.21 or !panel_budget("touch",2,1.94):return false
		if panel_quota.touch.size()==2 and clock-panel_quota.touch[-2]<.97:
			strength=.56
	elif stage=="press":
		if !panel_budget("finger",4,1.47):return false
		# Rapid presses settle into the score instead of forming a roll.
		if panel_quota.finger.size()>=2 and clock-panel_quota.finger[-2]<.342:
			strength=[1.,.724,.541,.415][panel_quota.finger.size()-1]
	elif stage=="ready":
		if hot or voice.playing or calls.playing or lesson_blocked() or clock-panel_contact<.62:return false
	else:
		if !panel_budget("result",5,2.1):return false
		if panel_quota.result.size()>=2 and clock-panel_quota.result[-2]<.411:strength=.67
	if fx("panel_"+stage,settings[1]*strength,.035,1.,-.24):
		panel_last[stage]=clock
		return true
	return false

func sidebar(stage,slot=""):
	# Keep the existing menu sounds. Only an in-game pointer or command
	# handled by the sidebar can suppress its same-frame generic click.
	if get_parent().state!="play" or muted or effects<.01 or vol<=.001:return false
	if stage=="out":
		if panel_cue=="hover":panel_cue=""
		return false
	if !BUTTONS.has(stage):return false
	if stage=="hover":
		if panel_cue!="" and panel_cue!="hover":return false
		if clock-panel_contact<.18:return false
		if panel_slot==str(slot) and clock-panel_last.get("hover",-50.)<.81:return false
		panel_slot=str(slot)
		panel_cue=stage
		panel_due=clock+.057
		return true
	if stage=="ready":
		if panel_cue!="":return false
		return panel_play(stage)
	if stage=="release":
		if panel_detail or panel_quiet or clock-panel_contact>2.6:return false
		if panel_cue!="" and panel_cue!="hover":return false
		panel_detail=true
		panel_cue=stage
		panel_due=maxf(clock,panel_contact+.057)
		return true
	panel_outer=Engine.get_process_frames()
	if stage=="press":
		panel_cue=""
		panel_contact=clock
		panel_detail=false
		var fast_repeat=panel_pressed==str(slot) and clock-panel_last.get("press",-99.)<.217
		panel_pressed=str(slot)
		panel_quiet=fast_repeat or !panel_play(stage)
		return !panel_quiet
	# If selection changes on mouse-down, leave room for the contact.
	# Avoid a third tick on mouse-up. Keyboard changes can speak at once.
	if panel_detail and clock-panel_contact<.116 and stage!="deny":return false
	if clock-panel_contact>.093:panel_contact=clock-.061
	panel_detail=true
	panel_cue=stage
	panel_due=maxf(clock,panel_contact+.053)
	return true

func update_panel(g):
	if panel_cue=="":return
	if g.state!="play" or muted or effects<.01 or clock>panel_due+.159:
		panel_cue=""
		return
	if clock>=panel_due:
		var cue=panel_cue
		panel_cue=""
		panel_play(cue)

func sample_bank():
	var first=Time.get_ticks_usec()
	var samples=PALETTE.get_meta("clips").duplicate()
	samples.merge(SIDEBAR.get_meta("clips"))
	samples.merge(INTERACTIONS.get_meta("clips"))
	samples.merge(ENCOUNTERS.get_meta("clips"))
	for cue in ENCOUNTER_TAKES:
		var list0=[]
		for j in 4:
			var id="sd_sx_"+cue+str(j+1)
			assert(samples.has(id),"Missing encounter take "+id)
			list0.append(id)
		pools["sx_"+cue]=list0
	for stage in BUTTONS:
		var rows=[]
		for j in BUTTONS[stage][0]:rows.append("sd_panel_"+stage+str(j+1))
		pools["panel_"+stage]=rows
	for key in samples:
		var encoded=Marshalls.base64_to_raw(samples[key])
		var clip=AudioStreamOggVorbis.load_from_buffer(encoded)
		assert(clip and clip.get_length()>.08,"Broken Island performance "+key)
		bank[key]=clip
	for name in PALETTE_LAYERS:
		var list=[]
		for j in PALETTE_LAYERS[name]:
			var key="sd_"+name+str(j+1)
			list.append(key)
			if FOLLOW_LEVEL.has(name):bank[key].loop=true
		pools[name]=list
	islands.register(self)
	drift.register(self)
	animals()
	action_bank()
	s45.register(self)
	init_us=Time.get_ticks_usec()-first
	if mix_debug:print("AUDIO_BANK ",samples.size()," cues ",init_us," us")

func make_players():
	for i in MAX_ONESHOTS:
		var p=AudioStreamPlayer.new()
		add_child(p)
		p.finished.connect(recycle.bind(i))
		actors.append({"node":p,"family":"","key":"","start":.0,"source":0,"target":.0,"spoken":false,"current":.0,"fade":false})
		available.append(i)
	for name in FOLLOW_LEVEL.keys()+s45.LAYERS.keys():
		var index=AudioServer.bus_count
		var title="Island_"+name
		AudioServer.add_bus()
		AudioServer.set_bus_name(index,title)
		AudioServer.set_bus_send(index,&"Master")
		var pan=AudioEffectPanner.new()
		AudioServer.add_bus_effect(index,pan)
		var filter=AudioEffectLowPassFilter.new()
		filter.cutoff_hz=11300.
		AudioServer.add_bus_effect(index,filter)
		var p=AudioStreamPlayer.new()
		add_child(p)
		p.volume_db=-72.
		p.bus=StringName(title)
		drift.attach(self,name,p)
		live[name]={"node":p,"pan":pan,"filter":filter,"volume":.0,"range":.0,"next":.0,"side":.0,"owner":0,"wait":-10.,"audible":false,"fresh":false,"weight":.0}

func recycle(i):
	var e=actors[i]
	if e.family=="":return
	if mix_debug and e.spoken:stamp("end",e.family,e.key,e.source,.0,.0)
	count-=1
	voices[e.family]-=1
	e.node.stop()
	e.node.stream=null
	e.family=""
	e.fade=false
	available.append(i)

# Pausing the mixer script does not stop AudioStreamPlayer. Ease the old
# board out under the loading cover. Leave menu clicks and music alone.
func begin_world_release():
	world_release.clear()
	release_time=.0
	if get_parent().state=="menu":
		for p in [tracks.score,song_next,tracks.drums,tracks.drones,tracks.chorus]:hold_source(p)
	for name in drift.slots:
		hold_source(tracks[name] if drift.BEDS.has(name) else live[name].node)
		hold_source(drift.slots[name].aux)
	for actor in actors:
		if actor.family not in ["","ui","panel"]:hold_source(actor.node)
	for player in [voice,calls,cast_retiring,lesson_player,lesson_tail,islands.bell,islands.melody]:
		hold_source(player)

func hold_source(player):
	if player and player.playing and !player.stream_paused and player.volume_linear>.0001:
		world_release.append([player,player.volume_linear])

func release_world_step(dt):
	if world_release.is_empty():return true
	release_time+=clampf(dt,.001,.04)
	var k=1.-smoothstep(.0,RELEASE_SECONDS,release_time)
	for row in world_release:row[0].volume_linear=row[1]*k
	if release_time<RELEASE_SECONDS:return false
	world_release.clear()
	return true

func clear_ambience():
	world_release.clear()
	drift.stop_world(self)
	for layer in live.values():
		layer.wait=-10.
		layer.owner=0
		layer.fresh=false
		layer.weight=.0
		layer.audible=false
		layer.next=.0
		layer.volume=.0
		layer.range=.0
		layer.side=.0
	airs=Vector4.ZERO
	coast_side=.0
	roof_side=.0
	for pan in backdrop.values():pan.pan=.0
	focus_gain=1.
	altitude_gain=1.
	cover=.0
	wet=.0
	snowbank=.0
	breeze=.0
	critters=.0
	canopy=.0
	leaf_motion=.0
	next_land=.0

func reset_stage():
	s45.reset()
	islands.reset()
	music_reset()
	reset_lessons()
	clear_ambience()
	shaft_contact=false
	panel_last.clear()
	panel_quota.clear()
	panel_contact=-100.
	panel_outer=-1
	panel_cue=""
	panel_slot=""
	panel_pressed=""
	panel_quiet=false
	panel_detail=false
	voice.stop()
	clear_cast()
	hot=false
	speech=""
	cast_id=""
	waiting_call=""
	last_call_request=-100.
	call_after=-100.
	phrase=""
	speech_target=.95
	speak_until=-100.
	intro_span=.0
	last_charge=-100.
	next_charge_check=.0
	next_fray=.0
	answer_until=-1.
	answer_source=-1
	age_battle=-100.
	next_bird=clock+fauna.randf_range(11.5,17.4)
	labor_gap=-100.
	deferred=""
	chapter=""
	voice_dim=1.
	for i in actors.size():
		if actors[i].family not in ["","ui","panel"]:recycle(i)
	steps.clear()
	sources.clear()
	series.clear()
	last_skip.clear()
	# Administrative cooldowns refer to one match. Preserve shuffled takes
	# across retries, including each family's last sound and unused options.
	recent.clear()

func add_weather_pan():
	for name in ["shore","roof","gusts","grove"]:
		var id=AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(id,"Island_"+name)
		AudioServer.set_bus_send(id,&"Master")
		var pan=AudioEffectPanner.new()
		AudioServer.add_bus_effect(id,pan)
		backdrop[name]=pan

# Query the same 16 m vegetation clusters used for rendering. Count only
# standing trees close enough for their crowns to shelter the listener.
func nearby_canopy(w,p):
	var lo=Vector2i(((p-Vector2(4.,4.))/16.).floor())
	var hi=Vector2i(((p+Vector2(4.,4.))/16.).floor())
	var density=.0
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			var cell=str(Vector2i(x,y))
			for art in [w.oak,w.trees]:
				var key=cell+art.resource_path
				if !w.clusters.has(key):continue
				for tree in w.clusters[key]:
					var d=tree.p.distance_squared_to(p)
					if d>=16. or !tree.has("view_pose"):continue
					var size=tree.view_pose.basis.x.length()
					if size<.15:continue
					density+=minf(size,1.)*(1.-smoothstep(1.,16.,d))
					if density>=2.4:return 1.
	return smoothstep(.1,2.4,density)

func weather(g):
	if g.front or g.state=="menu" or g.booting or !is_instance_valid(g.world):return
	var centre=g.centre
	focus_gain=1.-smoothstep(27.,67.,g.distance)
	altitude_gain=1.-smoothstep(14.,55.,g.distance)
	# The wide field places the stereo image. It must not make water on
	# the far side of the island audible. Use a short ring for proximity.
	var ground=g.world.altitude(centre)
	var sea=.0
	var balance=.0
	var edge=.0
	for i in 12:
		var a=Vector2.from_angle(2.4*i)
		var d=1.2+float(i)*.97
		var h=g.world.altitude(centre+a*d)
		if h<-.004:
			var amount=maxf(.0,1.-d/13.)
			sea+=amount
			balance+=amount*pan_for(g,centre+a*d,1.)
		var probe=centre+Vector2.from_angle(TAU*i/12.)*(2.15 if i%2 else 3.95)
		var level=g.world.altitude(probe)
		edge+=(1.-smoothstep(-.17,-.004,level))*(.48 if i%2 else .16)
	var offshore=1.-smoothstep(-.18,.0,ground)
	var shore=smoothstep(.04,1.64,edge)*(1.-smoothstep(.77,2.6,ground))
	wet=maxf(offshore,.76*shore)*focus_gain
	if ground<.07:sea+=1.2
	coast_side=clampf(balance/maxf(.59,sea)*1.12,-.55,.55)
	var weight=.0
	var roofs=.0
	cover=.0
	for site in g.dwellings:
		if !is_instance_valid(site.node) or !site.node.visible:continue
		var near=1.-smoothstep(1.7,10.,site.p.distance_to(centre))
		cover=maxf(cover,near)
		if near>.01:
			weight+=near
			roofs+=near*pan_for(g,site.p,near)
	if g.expedition and g.village:
		for site in g.village.sites:
			if site.state!="ready":continue
			var near=1.-smoothstep(1.68,9.,site.p.distance_to(centre))
			cover=maxf(cover,near)
			if near>.01:
				weight+=near
				roofs+=near*pan_for(g,site.p,near)
	roof_side=clampf(roofs/maxf(.68,weight),-.44,.44)
	cover*=focus_gain
	# Forest gusts use climate.state.w. No wind floor on a calm day.
	# Nearby roofs, mature trees and the upwind slope shelter open ground.
	canopy=nearby_canopy(g.world,centre) if focus_gain>.001 else .0
	breeze=.0
	leaf_motion=.0
	var insects=sin(.32*clock)+.56*cos(.749*clock)
	critters=focus_gain*(1.-wet)*(.172+.812*smoothstep(-.86,.8,insects))
	if is_instance_valid(g.climate):
		var state=g.climate.state
		snowbank=state.z*focus_gain
		var gust=smoothstep(.56,.91,state.w)*focus_gain
		if gust>.0:
			var t=g.elapsed+g.step_bank
			var direction=Vector2.from_angle(.36+.24*sin(.095*t)+.11*sin(.274*t))
			var ridge=g.world.altitude(centre-direction*3.6)-maxf(.0,ground)
			var open_sky=(1.-smoothstep(.12,.67,cover))*(1.-smoothstep(.34,1.76,ridge))
			var pulse=smoothstep(-.41,.7,sin(.73*t)+.42*sin(1.71*t))
			breeze=gust*open_sky*(1.-smoothstep(.12,.81,canopy))*pulse
			leaf_motion=gust*open_sky*canopy*(1.-wet)*(.3+.7*pulse)
		# A low pressure wash belongs to the pool. Actual bubbles are
		# fired separately by the visible jets, including eruption lanes.
		if g.state=="play" and !g.front and g.distance<43.:
			var vent=g.world.VENT
			var near=1.-smoothstep(2.7,14.,vent.distance_to(centre))
			if near>.013:
				var heat=clampf(g.climate.erupt,.0,1.)
				follow("magma",vent,(.77+.23*heat)*near*(1.-smoothstep(17.,43.,g.distance)),310000)

func wildlife(g,point=null,seaward=false,token=0):
	if g.state!="play" or clock<next_bird:return false
	# Never build up a queue of missed calls through nights or battles.
	next_bird=clock+fauna.randf_range(3.2,7.3)
	if muted or vol<=.001 or effects<.01 or g.front or g.distance>35. or g.armed!="":return false
	if hot or action>.09 or clock-age_battle<7.8 or count>=5:return false
	if airs.x>.09 or airs.y>.127 or airs.z>.09 or airs.w>.22 or snowbank>.32:return false
	if lesson_blocked() or calls.playing or voice.playing or waiting_call!="" or deferred!="" or !chapter.is_empty():return false
	for cue in ["voice","cast","capture","horn","warn","point","tide","contact","panel_press","selection","notice"]:
		if clock-recent.get(cue,-100.)<4.2:return false
	# Follow the shore already sampled for the environmental mix. Finch
	# calls come from inland, with a little motion between visits.
	var coast=wet>.67 or (wet>.26 and fauna.randf()<smoothstep(.26,.67,wet))
	var side=signf(coast_side) if absf(coast_side)>.108 else (1. if fauna.randf()<.5 else -1.)
	var pan=fauna.randf_range(.33,.79)*(side if coast else -side)
	var level=fauna.randf_range(.157,.204) if coast else fauna.randf_range(.109,.151)
	var near=focus_gain*(1.-.33*cover)*(1.-.72*airs.w)
	if point!=null:
		near*=g.distance_gain(point)
		if near<.27 or !g.visible_at(point):return false
		coast=seaward
		pan=pan_for(g,point,near)
		level=fauna.randf_range(.128,.187)
	if !fx("tern" if coast else "finch",level,.2,near,pan,token):return false
	next_bird=clock+fauna.randf_range(21.,45.)
	return true

# Two music players share one level through a constant-power fade.
# A separate RNG keeps soundtrack choices out of gameplay and voice bags.
# The first eight ordinals are on disk in older playlists. Append only.
const THEMES=["score","score2","score3","score6","score7","score8","score9","score10","score4","score5"]
const SONG_FADE=5.
var music_rng=RandomNumberGenerator.new()
var set_list=[]
var song_bag=[]
var song=""
var song_in=""
var song_next
var song_progress=.0
var song_span=SONG_FADE
var song_master=.0
var song_plays=[]
var song_requested=true
var previous_theme=""
var playlist_slot=preload("res://safe_slot.gd").new()
var playlist_worker:Thread
var playlist_pending={}

func setup_music():
	music_rng.randomize()
	valley.prepare(self)
	story.prepare(self)
	for key in THEMES:
		if !ResourceLoader.exists("res://sound/"+key+".ogg"):continue
		var cue=get_clip(key)
		if cue and cue.get_length()>8.:
			cue.loop=false
			set_list.append(key)
	song_next=AudioStreamPlayer.new()
	add_child(song_next)
	if playlist_slot.write_enabled and !playlist_slot.diagnostic:
		for row in playlist_slot.scan("playlist"):
			if restore_playlist(row.get("data",{})):break

func restore_playlist(data):
	# A malformed or interrupted write never replaces a usable bag.
	if !(data is Dictionary) or data.size()!=1 or !(data.get("pool") is PackedByteArray):return false
	var packed=data.pool
	if packed.is_empty() or packed.size()>set_list.size():return false
	var restored=[]
	for index in packed:
		if index>=THEMES.size() or THEMES[index] not in set_list or THEMES[index] in restored:return false
		restored.append(THEMES[index])
	previous_theme=restored.pop_front()
	song_bag=restored
	return true

func playlist_data():
	var remaining=PackedByteArray([THEMES.find(previous_theme)])
	for key in song_bag:remaining.append(THEMES.find(key))
	return {"pool":remaining}

func playlist_commit(key):
	# Story pieces belong to their mission and never enter the bag.
	if story.owns(key):return
	# Save only anonymous numeric indexes. Neither the game's random
	# sequence nor a campaign save knows anything about music playback.
	song_bag.erase(key)
	previous_theme=key
	if playlist_slot.diagnostic or !playlist_slot.write_enabled:return
	playlist_pending=playlist_data()
	save_playlist()

func save_playlist(closing=false):
	# At most one low priority writer. Coalesce rapid menu re-entries and
	# finish the most recent request before releasing our mixer.
	if playlist_worker:
		if !closing and playlist_worker.is_alive():return
		playlist_worker.wait_to_finish()
		playlist_worker=null
	if playlist_pending.is_empty():return
	var payload=playlist_pending
	playlist_pending={}
	playlist_worker=Thread.new()
	var result=playlist_worker.start(playlist_slot.publish.bind("playlist",payload,{}),Thread.PRIORITY_LOW)
	if result!=OK:
		playlist_worker=null
		playlist_slot.publish("playlist",payload,{})
	elif closing:
		playlist_worker.wait_to_finish()
		playlist_worker=null

func score_clear():
	for p in [tracks.score,song_next]:
		p.stop()
		p.stream=null
		p.volume_linear=.0
	song=""
	song_in=""
	song_progress=.0
	song_master=.0
	song_requested=true

func music_reset():
	# Pause, mute and title visits never draw a theme. Keep only the
	# saved bag and last choice when leaving the board for the title.
	valley.clear_accents(self)
	var g=get_parent()
	if g.front or g.state=="menu":score_clear()
	else:song_requested=true
	story.restarted()

func score_choice():
	var own=story.choice(self,get_parent())
	if own!="":return own
	if set_list.is_empty():return ""
	if song_bag.is_empty():song_bag=set_list.duplicate()
	var available_keys=song_bag.duplicate()
	if available_keys.size()>1:available_keys.erase(previous_theme)
	return available_keys[music_rng.randi_range(0,available_keys.size()-1)]

func start_score(key):
	if key not in set_list and !story.owns(key):return false
	var player=tracks.score
	player.stop()
	player.stream=get_clip(key)
	player.volume_linear=.0
	song_master=.0
	song=key
	player.play()
	playlist_commit(key)
	return true

func blend_score(key,seconds):
	if key==song or (key not in set_list and !story.owns(key)) or song_in!="":return false
	song_in=key
	song_progress=.0
	song_span=maxf(.01,seconds)
	song_next.stream=get_clip(key)
	song_next.volume_linear=.0
	song_next.play()
	playlist_commit(key)
	song_plays.append([clock,key,song_span,.0])
	if song_plays.size()>24:song_plays.pop_front()
	if mix_debug:print("AUDIO_SCORE ",snapped(clock,.01)," index ",THEMES.find(key)," over ",snapped(song_span,.01))
	return true

func score_step(dt,g):
	if trace and Engine.get_process_frames()%30==0:print("SCORE ",song," at ",snappedf(tracks.score.get_playback_position() if tracks.score.playing else -1.,.1)," in ",song_in," vol ",snappedf(tracks.score.volume_linear,.001)," story ",snappedf(scene_music,.01)," duck ",snappedf(s45.duck_gain,.01)," mood ",story.on," ",snappedf(story.mood,.01)," layers ",snappedf(story.layers.volume_linear if story.layers else -1.,.001)," clock ",snappedf(clock,.1))
	if playlist_worker:save_playlist()
	if g.state=="menu" or g.front:
		if song!="" or tracks.score.stream!=null:score_clear()
		return
	if set_list.is_empty() or g.booting or tracks.chorus.playing:return
	var hold=muted or vol<=.001 or music<=.001 or (g.state=="pause" and !audition) or story.parked()
	var active=tracks.score
	if song!="" and active.stream_paused!=hold:active.stream_paused=hold
	if song_in!="" and song_next.stream_paused!=hold:song_next.stream_paused=hold
	if hold:return
	if song_in!="":
		# Use the audio cursor, so pausing or a slow frame can't truncate
		# the outgoing song. A restart during a fade finishes it promptly.
		var fraction=song_next.get_playback_position()/song_span
		if song_requested:fraction=maxf(fraction,song_progress+dt/.86)
		song_progress=clampf(fraction,song_progress,1.)
		if !active.playing or song_progress>=1.:
			tracks.score=song_next
			song_next=active
			song_next.stop()
			song_next.stream=null
			song_next.volume_linear=.0
			song=song_in
			song_in=""
			song_progress=.0
		return
	if g.state!="play":return
	if song_requested or song=="" or !active.playing:
		song_requested=false
		var key=score_choice()
		if song=="" or !active.playing or song_master<.00075:start_score(key)
		elif key!=song:blend_score(key,2.77)
		return
	var left=active.stream.get_length()-active.get_playback_position()
	if left<=SONG_FADE and set_list.size()>1:blend_score(score_choice(),left)

func score_levels():
	var position=smoothstep(.0,1.,song_progress)*PI*.5
	var step_back=s45.duck_gain
	tracks.score.volume_linear=song_master*story.mood*step_back*cos(position)*story.gain(song)
	if song_in!="":song_next.volume_linear=song_master*story.mood*step_back*sin(position)*story.gain(song_in)

func _ready():
	fauna.randomize()
	next_bird=clock+fauna.randf_range(11.5,17.4)
	mix_debug=OS.get_cmdline_user_args().has("soundlog")
	for i in range(-3,4):
		if i==0:channels.append(&"Master");continue
		var bus=AudioServer.bus_count
		AudioServer.add_bus()
		var id="Bearing"+str(i)
		AudioServer.set_bus_name(bus,id)
		AudioServer.set_bus_send(bus,&"Master")
		var pan=AudioEffectPanner.new()
		pan.pan=i*.214
		AudioServer.add_bus_effect(bus,pan)
		channels.append(StringName(id))
	far_bank()
	var limiter=AudioEffectHardLimiter.new()
	limiter.ceiling_db=-1.85
	limiter.release=.148
	AudioServer.add_bus_effect(0,limiter)
	if OS.get_cmdline_user_args().has("--test-run") and OS.get_cmdline_user_args().has("quiet_device"):
		# Measure the real game mixer clock with a silent monitor. This
		# is downstream of the tap. No changes to the OS mixer or devices.
		var silence=AudioEffectAmplify.new()
		silence.volume_db=-160.
		AudioServer.add_bus_effect(0,silence)
		print("QA live game clock: ",AudioServer.get_driver_name(),"  latency ",AudioServer.get_output_latency(),"  monitor ",silence.volume_db)
	for id in LIBRARY:
		var set0=[]
		for i in 3:
			var key="tv_"+id+str(i+1)
			get_clip(key)
			set0.append(key)
		pools[id]=set0
	pool_setup()
	add_weather_pan()
	for name in LOOP_STEMS+WEATHER_BEDS:
		var p=AudioStreamPlayer.new()
		add_child(p)
		if WEATHER_PAN.has(name):p.bus=StringName("Island_"+WEATHER_PAN[name])
		if name in ["score","drones","drums","chorus"]:
			p.stream=get_clip(name)
			p.volume_linear=.0
		else:drift.attach(self,name,p)
		tracks[name]=p
	voice=AudioStreamPlayer.new()
	add_child(voice)
	setup_lessons()
	setup_music()
# Far twin of the seven bearing buses. One shared low pass and a short open
# air tail, so a fight across the bay does not sound like a quiet near one.
var far_channels=[]
func far_bank():
	var field=AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(field,&"FarField")
	AudioServer.set_bus_send(field,&"Master")
	var top=AudioEffectLowPassFilter.new()
	top.cutoff_hz=4200.
	AudioServer.add_bus_effect(field,top)
	var air=AudioEffectReverb.new()
	air.room_size=.62
	air.damping=.86
	air.spread=.8
	air.hipass=.22
	air.dry=1.
	air.wet=.085
	AudioServer.add_bus_effect(field,air)
	for i in range(-3,4):
		var bus=AudioServer.bus_count
		AudioServer.add_bus()
		var id="FarBearing"+str(i)
		AudioServer.set_bus_name(bus,id)
		AudioServer.set_bus_send(bus,&"FarField")
		var pan=AudioEffectPanner.new()
		pan.pan=i*.19
		AudioServer.add_bus_effect(bus,pan)
		far_channels.append(StringName(id))
func get_clip(n):
	if !bank.has(n):bank[n]=load("res://sound/"+n+".ogg")
	return bank[n]
func _process(dt):
	clock+=dt
	var g=get_parent()
	update_panel(g)
	var title=g.front or g.state=="menu"
	if title and !title_silent:clear_ambience()
	title_silent=title
	var hear_land=!title and !g.booting
	if !hear_land:next_land=.0
	elif clock>=next_land:
		next_land=clock+.237
		weather(g)
	if clock>=next_cleanup:
		next_cleanup=clock+12.
		for key in sources.keys():
			if clock-sources[key]>60.:sources.erase(key)
		for key in steps.keys():
			if clock-steps[key].seen>10.:steps.erase(key)
	action=move_toward(action,1.0 if hot and g.state=="play" else 0.0,dt*.28)
	world_fade=.0 if title else move_toward(world_fade,.47 if g.state=="pause" else (.27 if g.state in ["won","lost"] else 1.),dt*2.7)
	var quiet=muted or vol<=.001
	master_gate=move_toward(master_gate,.0 if quiet else 1.,dt*35.)
	if is_silent!=(quiet and master_gate<=.0001):
		is_silent=quiet and master_gate<=.0001
		AudioServer.set_bus_mute(0,is_silent)
		if is_silent:clear_ambience()
	step_hold(dt)
	step_cast(g,dt,quiet)
	step_lessons(g,dt,quiet)
	if !quiet and talk>.001 and !lesson_blocked():
		deliver(g)
	elif !chapter.is_empty() or !deferred.is_empty():
		chapter=""
		deferred=""
	if is_silent or talk<=.001:
		waiting_call=""
		if voice.playing:voice.stop()
		if calls.playing:calls.stop()
	answer_squad(g,quiet)
	var speak=talk>.001 and (voice.playing or calls.playing or lesson_id!="")
	islands.step(self,dt,g,speak)
	var drizzle=.5+.5*sin(clock*.079-.631)
	# Follow the same envelope as the visible drops, including zoom and snow.
	# Rain during the flyby is quieter. Dry titles have music and UI only.
	var storm=smoothstep(.018,.96,clampf(airs.x,.0,1.))
	if title and (!g.front or g.booting):storm=.0
	var snow=airs.y
	var calm=1.-snowbank*.66
	var turn=1.-exp(-dt*3.4)
	backdrop.shore.pan=lerpf(backdrop.shore.pan,coast_side,turn)
	backdrop.roof.pan=lerpf(backdrop.roof.pan,roof_side,turn)
	# Opposing quiet layers leave space for the centre rain and spoken lines.
	backdrop.gusts.pan=lerpf(backdrop.gusts.pan,.145+.049*sin(clock*.167)-.317*roof_side,turn)
	backdrop.grove.pan=lerpf(backdrop.grove.pan,-.136-.37*coast_side,turn)
	var amp={"score":(.486-.134*action)*scene_music,"drums":.0,"drones":.0,"chorus":.0,
		"rain":(.236-.045*cover)*storm,"tv_rainbed1":(.178+.033*drizzle+.044*canopy)*storm,
		"tv_rainbed2":(.226+.022*(1.-drizzle))*storm*cover,
		"tv_rainbed3":.138*storm*wet,"caldera":.126*airs.z*focus_gain,
		"sd_surf1":.072*wet*(1.-.39*storm),"sd_woodland1":.049*(maxf(leaf_motion,.34*canopy*(1.-snowbank)) if s45.beds else leaf_motion)*calm,
		"sd_lull1":.044*breeze*(1.-snowbank),"sd_alpine1":.049*breeze*snowbank,
		"sd_sleet1":.245*minf(1.,snow)*snowbank*smoothstep(.087,.64,g.climate.state.w if is_instance_valid(g.climate) else .0),
		"sd_night1":.056*airs.w*critters*(1.-storm*.91)}
	# Bound the combined weather layer before master/effects and voice
	# ducking. Preserve its stereo balance when rain and roof overlap.
	if title:
		amp.rain=.115*storm
		amp.tv_rainbed1=.104*storm
	var bed_power=.0
	for key in drift.BEDS:
		if !title or FLYBY_RAIN.has(key):bed_power+=amp[key]*amp[key]
	var limit=lerpf(BED_LIMIT,RAIN_LIMIT,storm)
	var bed_gain=limit/sqrt(bed_power) if bed_power>limit*limit else 1.
	story.step(self,dt,g)
	score_step(dt,g)
	valley.step(self,dt,g,speak,amp)
	var master=vol*master_gate
	var quick=1.-exp(-dt*29.)
	for n in tracks:
		var score=n in ["score","drones","drums","chorus"]
		var player=tracks[n]
		var floor0=music if score else .87*effects*world_fade*scene_world
		var duck=(.39 if score else .69) if speak else 1.
		var target=amp[n]*master*floor0*duck
		var response=quick if quiet or floor0<=.001 else 1.-exp(-dt*(6.47 if speak else 1.94))
		if score and g.state=="menu" and n!="chorus":response=maxf(response,1.-exp(-dt*8.15))
		if !score:
			if title:
				if !FLYBY_RAIN.has(n):
					drift.silence(n,player)
					continue
				target=amp[n]*master*.87*effects
			elif !hear_land:target=.0
			target*=bed_gain
			if RAIN_PATHS.has(n) and speak:target*=.84
			if target<=.00015:response=maxf(response,1.-exp(-dt*12.))
			tracks[n]=drift.bed_step(self,n,player,dt,target,response)
			continue
		if n=="score":song_master=lerpf(song_master,float(target),response)
		else:player.volume_linear=lerpf(player.volume_linear,float(target),response)
	score_levels()
	story.levels(self,(.39 if speak else 1.)*s45.duck_gain)
	if intro_span>.0:
		# Playback position locates the breath, but some audio drivers
		# report large blocks. Advance the release on the frame clock.
		var elapsed=clock-intro_at if voice.playing else intro_span
		voice_dim=minf(voice_dim,.95*(1.-smoothstep(.0,intro_span,elapsed)))
		if cast_cut_voice and elapsed>=intro_span:
			voice.stop()
			cast_cut_voice=false
		if !voice.playing:intro_span=.0
	else:
		var fade=1.-exp(-dt*(19.8 if speech_target<.12 else 10.))
		voice_dim=lerpf(voice_dim,speech_target if clock>=speak_until else .95,fade)
	voice.volume_linear=master*talk*speech_max*voice_dim*hold_gain
	calls.volume_linear=master*talk*CALL_GAIN*cast_seek_fade*hold_gain
	if lesson_player and hold_gain<1.:lesson_player.volume_linear*=hold_gain
	for i in actors.size():
		var e=actors[i]
		if e.family=="":continue
		if e.fade:
			e.current=move_toward(e.current,.0,dt*7.)
			if e.current<=.0001:
				recycle(i)
				continue
		else:
			var amount=talk if e.spoken else effects
			e.current=lerpf(e.current,e.target*master*amount*priority(e.family,speak),quick)
		e.node.volume_linear=e.current
	s45.step(self,dt,g)
	update_moving(dt,master*effects*world_fade*hold_gain*(.64 if speak else 1.)*(1.-.44*lesson_amount),hear_land and g.state=="play")

func priority(family,speaking):
	if family=="selection":return .684 if is_teaching() else (.813 if speaking else 1.)
	if family in ["contact","airpass","tool","walk","bows","strain","labor","watchbow","tree","windlass","casting","spell_hit","help","restoring"] and clock<islands.room:
		return world_fade*(.273 if lesson_amount>.01 else (.391 if speaking else .627))
	# Pull the transient back slightly on the accented vowel. Bring the
	# debris and tail forward as soon as the release has landed.
	if cast_selected and family in HERO_FX:
		return lerpf(.623,.84,cast_handoff)*world_fade
	if lesson_amount>.01:
		var keep=.62 if family=="panel" else (.21 if family in ["strain","fall","crowd","vocal","break"] else .371)
		return world_fade*lerpf(1.,keep,lesson_amount)
	# Keep distant voices behind the measured syllable. The physical
	# impacts still use their own distance and transient mix.
	if cast_selected and speaking and (family=="strain" or family=="fall"):
		return lerpf(.31 if family=="strain" else .58,.66,cast_guide)*world_fade
	if family=="crowd":return (.31 if speaking else 1.)*world_fade
	if family=="blister":return (.39 if speaking or hot else 1.)*world_fade
	if family=="panel":return .72 if speaking else 1.
	if family in ["act_circle","act_lantern","act_eagle_lock"]:return (.217 if speaking or hot else (.462 if clock<islands.room else 1.))*world_fade
	if family.begins_with("act_") and clock<islands.room:return (.36 if speaking else .614)*world_fade
	if family=="minnow":return (.18 if speaking or hot else 1.)*world_fade
	if family in ["wolf_call","wolf_far"]:return (.42 if speaking else (.7 if hot else 1.))*world_fade
	if family in ["finch","tern"]:return (.23 if speaking or hot else 1.)*world_fade
	if family=="vocal":return .119 if speaking else 1.
	if family=="point":return .673 if speaking else .92
	if family in ["ui","warn","capture","horn"]:return 1.
	if family in ["safe","cold"]:return .67 if speaking else .9
	if waiting_call!="" and voice.playing and (family in HERO_FX or family in ["rock","thunder"]):
		return (.256 if speech in EVENTS else .412)*world_fade
	# A high bird whistle can mask the first syllable. Lower the call
	# while the shaman attacks, then let the wings and decay come forward.
	if family=="osprey" and speaking and cast_id=="osprey":
		return lerpf(.384,.73,smoothstep(.417,.816,clock-recent.get("cast",-2.)))*world_fade
	# The shield glint comes back after the first consonant. Keeping its
	# upper ring tucked away for the whole call obscured the protection cue.
	if family=="ward" and speaking and calls.playing and cast_id=="ward":
		return lerpf(.70,.985,smoothstep(.33,.79,clock-recent.get("cast",-2.)))*world_fade
	if family in HERO_FX:return (.73 if speaking else 1.)*world_fade
	var gain=.66 if speaking else 1.
	if count>8 and family in ["walk","rung","airpass","contact","strain","labor","tool","rigging","windlass","casting","restoring","help","spell_hit"]:gain*=.77
	if family in ["walk","rung","labor","tool","rigging"] and hot:gain*=.56
	return gain*world_fade

func pan_for(g,p,factor):
	if !g.visible_at(p):return .0
	return clampf(g.position2(p).x*2./maxf(1.,g.get_viewport().get_visible_rect().size.x)-1.,-1.,1.)*(.76+.24*factor)
func follow(name,p,level,source=0):
	if !live.has(name) or level<=.001 or muted or vol<=.001 or effects<=.001:return
	var g=get_parent()
	if g.front or g.state!="play" or g.booting:return
	var factor=g.distance_gain(p)
	if name in ["canvas","oars","bonfire"]:
		factor*=altitude_gain
		if name=="bonfire":
			factor*=1.-smoothstep(3.,11.,p.distance_to(g.centre))
	else:factor*=focus_gain
	if factor<.044:return
	var loop=live[name]
	var weight=clampf(level,.0,1.)*factor
	var keep=.87 if loop.owner==source else 1.
	if loop.fresh and weight<loop.weight*keep:return
	if loop.owner!=source and clock<loop.wait-.18 and weight<loop.next*.91:return
	loop.side=pan_for(g,p,factor)
	loop.owner=source
	loop.weight=weight
	loop.range=factor
	loop.fresh=true
func update_moving(dt,master,playing):
	var ease=1.-exp(-dt*8.6)
	for name in live:
		var layer=live[name]
		if layer.fresh:
			layer.wait=clock+(.361 if name in ["bonfire","magma"] or s45.LAYERS.has(name) else .123)
			layer.next=layer.weight
			layer.fresh=false
			layer.weight=.0
		if clock>layer.wait or !playing:layer.next=.0
		var target=master*FOLLOW_LEVEL.get(name,s45.LAYERS.get(name,.0))*layer.next
		if !layer.audible:
			if target<.003:continue
			layer.audible=true
			layer.pan.pan=layer.side*.63
		layer.volume=lerpf(layer.volume,target,1.-exp(-dt*(9.4 if target>layer.volume else 22.)))
		layer.node=drift.step(self,name,layer.node,dt,layer.volume)
		layer.pan.pan=lerpf(layer.pan.pan,layer.side*.63,ease)
		layer.filter.cutoff_hz=lerpf(layer.filter.cutoff_hz,1350.+layer.range*9240.,ease)
		if layer.volume<.001 and target<.0005:
			drift.silence(name,layer.node)
			layer.audible=false
			if mix_debug:stamp("release",name,"",layer.owner,.0,.0)

var recalled={}
func new_bag(options):
	var remaining=options.duplicate()
	for j in range(remaining.size()-1,0,-1):
		var k=talk_rng.randi_range(0,j)
		var t=remaining[j]
		remaining[j]=remaining[k]
		remaining[k]=t
	return remaining

func choice(n,excluded=""):
	if !pools.has(n):return n
	var options=pools[n]
	if !bags.has(n) or bags[n].is_empty() or (excluded!="" and bags[n].size()==1 and bags[n][0]==excluded):
		bags[n]=new_bag(options)
	var previous=recalled.get(n,[])
	var index=-1
	var best=-1
	# Avoid repeating any of the last three selections across shuffle
	# boundaries. When only old choices remain, prefer the oldest one.
	for j in range(bags[n].size()-1,-1,-1):
		var candidate=bags[n][j]
		if candidate==excluded:continue
		if n=="effort" and clock<recent.get(candidate,-100.):continue
		if options.size()>1 and candidate==last.get(n,""):continue
		var age=previous.find(candidate)
		if age<0:
			index=j
			break
		if age>best:
			index=j
			best=age
	if index<0:
		if n=="effort":return ""
		# A climb may exclude a seafaring or destination-specific reply.
		bags[n]=new_bag(options)
		for j in range(bags[n].size()-1,-1,-1):
			if bags[n][j]!=excluded and bags[n][j]!=last.get(n,""):
				index=j
				break
		if index<0:return ""
	var sound=bags[n].pop_at(index)
	last[n]=sound
	previous.erase(sound)
	previous.push_front(sound)
	while previous.size()>mini(3,maxi(1,options.size()-2)):previous.pop_back()
	recalled[n]=previous
	return sound
func remember(kind,key):
	clips_played[kind]=clips_played.get(kind,0)+1
	line_history.append([clock,kind,key])
	if line_history.size()>256:line_history.pop_front()
	if mix_debug:print("LINE ",snapped(clock,.01)," ",kind," ",key)
func finished_call():
	if !calls.playing:return true
	return calls.get_playback_position()>=calls.stream.get_length()-cast_tail

func deliver(g):
	if waiting_call!="":
		if g.state!="play" or clock-last_call_request>.37:waiting_call=""
		elif clock>=call_after and finished_call():
			var id=waiting_call
			waiting_call=""
			play_invocation(id)
	if !chapter.is_empty():
		# Don't finish an obsolete tutorial once the player has acted.
		if g.state!="play" or g.armed!="" or calls.playing or hot or clock>next_chapter+.68:
			chapter=""
		elif clock>=next_chapter and !voice.playing:
			var token=chapter
			chapter=""
			begin_phrase(token)
			voice.stream=get_clip(token)
			voice.volume_linear=vol*speech_max*talk*master_gate
			voice.play()
			if mix_debug:stamp("continuation",speech,token,0,1.,.0)
	if !deferred.is_empty():
		if g.state!="play" or clock>=deferred_until or muted:deferred=""
		elif !voice.playing and !calls.playing and waiting_call=="":
			var cue=deferred
			deferred=""
			say(cue,true)

func begin_phrase(token):
	cast_cut_voice=false
	phrase=token
	# Keep nearby squad shouts and battlefield reports slightly off the
	# centre line, leaving a clear direct path for the player's invocation.
	voice.bus=channels[2] if speech=="rush" or speech in EVENTS else &"Master"
	speech_target=.95
	voice_dim=.95
	speak_until=-100.
	intro_span=.0

# Keep the current walkthrough page across a player spell. No report or
# attack bark can interrupt it. World sounds stay present underneath.
var lesson_player
var lesson_tail
var lesson_id=""
var lesson_hold=-100.
var lesson_fade=-100.
var lesson_result=""
var lesson_amount=.0
const LESSON_LEVEL=.798

func setup_lessons():
	lesson_player=AudioStreamPlayer.new()
	lesson_tail=AudioStreamPlayer.new()
	add_child(lesson_player)
	add_child(lesson_tail)

func is_teaching():
	return lesson_id!="" and lesson_player!=null and (lesson_player.playing or lesson_player.stream_paused)

func lesson_blocked():
	return lesson_id!="" or clock<lesson_hold

func tutor(id):
	if scene_hold or deaf():return false
	var ending=get_parent().state=="won" and str(id).begins_with("won")
	if muted or vol<=.001 or talk<=.001 or !lesson_player:return false
	if !ending:
		if get_parent().state!="play" or is_teaching() or calls.playing or waiting_call!="":return false
		if voice.playing and speech not in INTRO:return false
	var token=str(id)
	if token.is_empty() or token.length()>64:return false
	for i in token.length():
		if !"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-".contains(token[i]):return false
	var key="c45_"+token
	if !bank.has(key) and !ResourceLoader.exists("res://sound/"+key+".ogg"):key="learn_"+token
	if !bank.has(key) and !ResourceLoader.exists("res://sound/"+key+".ogg"):return false
	var src=get_clip(key)
	if !src or src.get_length()<.05:return false
	if ending:
		if lesson_id.begins_with("won"):return false
		hush_chant()
		cast_guide=1.
		answer_until=-1.
		for e in actors:
			if e.family!="" and e.family not in ["panel","ui"]:e.fade=true
	if lesson_id!="":end_tutor()
	if voice.playing:
		intro_at=clock
		intro_span=.069 if ending else .092
		if ending:cast_cut_voice=true
	waiting_call=""
	chapter=""
	deferred=""
	lesson_result=""
	for e in actors:
		if e.family=="vocal":e.fade=true
	lesson_id=token
	lesson_player.stream=src
	lesson_player.stream_paused=false
	lesson_player.volume_linear=vol*master_gate*talk*LESSON_LEVEL*cast_guide
	lesson_player.play()
	if !lesson_player.playing:
		lesson_id=""
		return false
	remember("tutor",key)
	return true

func end_tutor():
	if lesson_id=="":return
	# Keep one short decaying tail, including an immediate manual skip.
	# Another page can begin without waiting for ordinary chatter to return.
	lesson_hold=clock+1.
	lesson_fade=clock
	lesson_id=""
	var previous=lesson_tail
	lesson_tail=lesson_player
	lesson_player=previous
	if lesson_tail.stream_paused:
		lesson_tail.stop()
		lesson_tail.stream=null
	lesson_player.stop()
	lesson_player.stream=null

func reset_lessons():
	for player in [lesson_player,lesson_tail]:
		if player:
			player.stop()
			player.stream=null
	lesson_id=""
	lesson_result=""
	lesson_hold=-100.
	lesson_fade=-100.
	lesson_amount=.0

func step_lessons(g,dt,quiet):
	if lesson_id!="":
		if quiet or talk<=.001 or g.state=="menu" or !is_teaching():end_tutor()
		else:
			var hold=g.state=="pause" or cast_guide<=.001
			# Photo mode can hide a lesson while units keep moving. Freeze
			# its line until the card has revalidated the active objective.
			if g.lesson and g.lesson.id==lesson_id and !g.lesson.available():hold=true
			if lesson_player.stream_paused!=hold:lesson_player.stream_paused=hold
			lesson_player.volume_linear=vol*master_gate*talk*LESSON_LEVEL*cast_guide
	if lesson_tail.stream!=null:
		var rest=1.-smoothstep(.0,.084,clock-lesson_fade)
		if rest<=.001 or !lesson_tail.playing:
			lesson_tail.stop()
			lesson_tail.stream=null
		else:lesson_tail.volume_linear=vol*master_gate*talk*LESSON_LEVEL*rest*cast_guide
	var speed=24. if lesson_id!="" else 3.92
	lesson_amount=lerpf(lesson_amount,1. if lesson_id!="" else .0,1.-exp(-speed*dt))
	if lesson_result!="" and !lesson_blocked():
		var marker=lesson_result
		lesson_result=""
		if g.state in ["won","lost"]:say(marker,true)

func say(n,force=false):
	if scene_hold or deaf():return false
	if n in ["ready","move","climb","rush"]:
		var g=get_parent()
		if g.leader and g.chosen.size()==1 and g.chosen[0]==g.leader:return false
	if lesson_blocked():
		if n in MARKERS and n not in INTRO:
			end_tutor()
			lesson_result=n
		return false
	if MageVoice.ELSE.has(n) and MageVoice.alone(get_parent()):n=MageVoice.ELSE[n]
	if n in MageVoice.VOICES and pools.get(n,[]).is_empty():return false
	var excluded=""
	if n=="touchdown":
		n="landed"
		excluded="say_landed2" # We're ashore
	elif n=="climb":
		n="move"
		excluded="say_move5" # To that ground
	if n=="train":n="guardian"
	if n=="slinger":n="archer"
	if SPY_ELSE.has(n) and !pools.has(n):n=SPY_ELSE[n]
	if n=="":return false
	var marker=n in MARKERS
	if marker:
		waiting_call=""
		hush_chant()
		voice.stop()
		deferred=""
		chapter=""
		if n in INTRO:recent.erase("spoken_"+n)
	if talk<=.001 or muted or vol<=.001:return false
	if !marker:
		if n not in EVENTS and CHANTS.has(get_parent().armed):return false
		if clock<recent.get("spoken_"+n,-500.)+SPEECH_GAP.get(n,MageVoice.GAP.get(n,9.)):return false
		if n in EVENTS and clock<recent.get("event",-500.)+4.4:return false
		var gap=clock-recent.get("voice",-500.)
		if voice.playing or calls.playing or waiting_call!="" or gap<(1.26 if force else 2.92):
			if n in EVENTS and force and speech not in EVENTS and speech not in ["victory","defeat","longwon","longlost"] and gap>.95:
				if deferred!=n:deferred_until=clock+1.85
				deferred=n
				chapter=""
			return false
		if n in JOBS and (hot or clock<labor_gap+20.):return false
		if n in FIELDS and clock<recent.get("squad",-500.)+5.25:return false
	var key=choice(n,excluded)
	var src=get_clip(key)
	if !src:return false
	speech=n
	chapter=""
	var token=key
	if n in INTRO:
		var stem="sd_"+key.trim_prefix("say_")
		token=stem+"a"
		src=get_clip(token)
		chapter=stem+"b"
		next_chapter=clock+maxf(2.287,src.get_length()+.44)
	begin_phrase(token)
	voice.stream=src
	speech_max=.553 if n in FIELDS else (.81 if marker else .672)
	if n=="rush":
		speech_max=.54
		answer_after=clock+src.get_length()+.18
		answer_until=answer_after+1.12
		answer_source=-1
	voice.volume_linear=vol*speech_max*talk*master_gate
	voice.play()
	recent.voice=clock
	if n in JOBS:labor_gap=clock
	if n in FIELDS:recent.squad=clock
	if n in EVENTS:recent.event=clock
	recent["spoken_"+n]=clock
	remember(n,key)
	return true

func set_cast_rate(rate):
	# A single bus compensates pitch for the optional time settings.
	# Ordinary casts go directly to Master, with no DSP or FFT delay.
	if is_equal_approx(rate,1.):
		if calls.bus!=&"Master":calls.bus=&"Master"
		if calls.pitch_scale!=1.:calls.pitch_scale=1.
		if cast_scaled and !cast_retiring.playing:
			AudioServer.set_bus_effect_enabled(cast_bus,0,false)
			cast_scaled=false
		return
	if !cast_scaled:
		AudioServer.set_bus_effect_enabled(cast_bus,0,true)
		cast_scaled=true
	# The other player can retain this speed across a handoff while the
	# shared pitch effect was last used at a different speed.
	if !is_equal_approx(cast_shifter.pitch_scale,1./rate):cast_shifter.pitch_scale=1./rate
	if !is_equal_approx(rate,calls.pitch_scale):calls.pitch_scale=rate
	if calls.bus!=&"ShamanTiming":calls.bus=&"ShamanTiming"

func clear_cast():
	calls.stop()
	calls.stream=null
	calls.stream_paused=false
	cast_retiring.stop()
	cast_retiring.stream=null
	set_cast_rate(1.)
	cast_selected=false
	cast_cut_voice=false
	cast_fade_time=.0
	cast_guide=1.
	cast_seek_fade=1.
	cast_handoff=.0

func hush_chant():
	if deaf():return
	# A cancelled windup cannot fire a delayed voice on the next step.
	waiting_call=""
	last_call_request=-100.
	call_after=-100.
	cast_selected=false
	cast_id=""
	cast_seek_fade=1.
	if !calls.playing or calls.stream_paused:
		calls.stop()
		calls.stream=null
		calls.stream_paused=false
		return
	var idle=cast_retiring
	cast_retiring=calls
	calls=idle
	calls.stop()
	calls.stream=null
	calls.stream_paused=false
	cast_fade_from=cast_retiring.volume_linear
	cast_fade_time=.084

func chant_now(id,variant,seek=.0):
	if scene_hold or deaf():return false
	# Gameplay chooses a deterministic clip, including when audio is muted.
	# This path cannot queue, pay for a spell, or select a different line.
	var key=Chants.clip(id,variant)
	if key=="" or !is_finite(float(seek)):return false
	hush_chant()
	if muted or vol<=.001 or talk<=.001:return false
	var src=get_clip(key)
	var pos=maxf(.0,float(seek))
	if !src or pos>=src.get_length()-.016:return false
	chapter=""
	deferred=""
	if voice.playing:
		cast_cut_voice=true
		intro_at=clock
		intro_span=.063
	for e in actors:
		if e.family=="vocal":e.fade=true
	cast_crest=Chants.ticks(id,variant)*.025
	cast_release=.001*Chants.VOICED_END[id][variant]+.078
	cast_tail=maxf(.0,src.get_length()-cast_release)
	cast_seek_fade=.0 if pos>.001 else 1.
	var g=get_parent()
	set_cast_rate(g.settings.speed)
	calls.stream=src
	calls.volume_linear=vol*CALL_GAIN*talk*master_gate*cast_seek_fade
	calls.play(pos)
	if !calls.playing:
		cast_seek_fade=1.
		return false
	cast_selected=true
	if g.state=="pause":calls.stream_paused=true
	recent.cast=clock-pos
	cast_id=id
	last["call_"+id]=key
	remember("call_"+id,key)
	return true

func step_cast(g,dt,quiet):
	if cast_fade_time>.0:
		cast_fade_time=maxf(.0,cast_fade_time-dt)
		cast_retiring.volume_linear=cast_fade_from*smoothstep(.0,.084,cast_fade_time)
		if cast_fade_time<=.0 or quiet or talk<=.001:
			cast_retiring.stop()
			cast_retiring.stream=null
			cast_fade_time=.0
	var hold=false
	if cast_selected:
		if quiet or talk<=.001 or g.state=="menu":
			hush_chant()
		elif !calls.playing and !calls.stream_paused:
			cast_selected=false
		else:
			set_cast_rate(g.settings.speed)
			if calls.stream_paused!=(g.state=="pause"):calls.stream_paused=g.state=="pause"
			var pos=calls.get_playback_position()
			cast_handoff=smoothstep(.044,.21,absf(pos-cast_crest))
			cast_seek_fade=move_toward(cast_seek_fade,1.,dt*27.)
			hold=pos<cast_release
	if !cast_selected and cast_scaled:set_cast_rate(1.)
	# Fade then hold an instruction. Continue on the same word after
	# the voice body rather than talking through it or losing the page.
	cast_guide=move_toward(cast_guide,.0 if hold else 1.,dt*(22. if hold else 8.))

func chant(id):
	if cast_selected or lesson_blocked():return false
	if !CHANTS.has(id) or talk<.01 or muted or vol<=.001:return false
	var gap=clock-recent.get("cast",-50.)
	if gap<1.6 or waiting_call!="":return false
	chapter=""
	if !finished_call():
		# Allow the end of one invocation to finish. Hold at most one recent
		# follow-up for a short device delay, never replay a backlog of spells.
		if gap>=1.64:
			waiting_call=id
			last_call_request=clock
			call_after=clock
		return false
	if voice.playing:
		# Prefer completing a short tail. Otherwise let the announcer recede
		# at a breath, once only. Never cut the file or raise a half-word later.
		var pos=voice.get_playback_position()
		if speech in INTRO:
			# An active player needs the spell immediately. Slide the current
			# instruction out toward its nearest quiet consonant or breath.
			intro_at=clock
			intro_span=.146
			for boundary in BREATHS.get(phrase,[]):
				if boundary>=pos+.052 and boundary<=pos+.184:
					intro_span=clampf(boundary-pos+.01,.092,.177)
					break
			return play_invocation(id)
		var tail=voice.stream.get_length()-pos
		var lag=.0
		if tail<=.312:
			lag=maxf(.0,tail-.034)
		else:
			var bridge=.0
			var search=.243 if speech in EVENTS else .182
			for seam in BREATHS.get(phrase,[]):
				if seam>pos and seam<pos+search:
					bridge=seam-pos
					break
			speak_until=clock+bridge
			speech_target=.168 if speech in EVENTS else (.42 if speech=="rush" else .033)
			lag=bridge+(.083 if speech in EVENTS else .117)
		if lag>.012:
			waiting_call=id
			last_call_request=clock
			call_after=clock+lag
			return true
	return play_invocation(id)

func play_invocation(id):
	if scene_hold:return false
	set_cast_rate(1.)
	var key=choice("call_"+id)
	var variant=CHANTS[id].find(key)
	var src=get_clip(key)
	if variant<0 or !src:return false
	cast_tail=maxf(.0,src.get_length()-.001*Chants.VOICED_END[id][variant]-.078)
	calls.stream=src
	calls.volume_linear=vol*CALL_GAIN*talk*master_gate
	calls.play()
	recent.cast=clock
	cast_id=id
	remember("call_"+id,key)
	return true

func rival_cast(id,p):
	if lesson_blocked():return false
	if talk<=.001 or muted or vol<=.001 or !CHANTS.has(id) or calls.playing or voice.playing or waiting_call!="":return false
	if clock-recent.get("cast",-50.)<3.21:return false
	var g=get_parent()
	if !g.visible_at(p) or !g.get_viewport().get_visible_rect().has_point(g.position2(p)):return false
	var factor=g.distance_gain(p)*focus_gain
	if factor<.17:return false
	return fx("call_"+id,.414,5.23,factor,pan_for(g,p,factor),-42)

func foot(u):
	if muted or vol<=.001 or effects<=.001 or u.role=="echo" or u.ship or u.air>0 or u.anim.current_animation!="Running":return
	if altitude_gain<.08:return
	var agent=u.id
	var drawn=get_parent().get("crowd")
	var phase:float=drawn.phase(u) if drawn else -1.
	if phase<.0:phase=u.anim.current_animation_position/maxf(.001,u.anim.current_animation_length)
	# Both imported Running clips plant each foot at 25/64 and 55/64.
	# Lead by one mix quantum and trigger on a crossing, never on a timer.
	var plant=0 if phase<.359375 or phase>=.828125 else 1
	var old=steps.get(agent)
	if !old:
		steps[agent]={"seen":clock,"plant":plant}
		return
	if clock-old.seen>.19:old.plant=plant
	old.seen=clock
	if old.plant==plant:return
	old.plant=plant
	foot_down(u)

# A boot meets the ground. The C++ army finds the moment by itself.
func foot_down(u):
	var agent=u.id
	var g=get_parent()
	var distance=g.distance_gain(u.p)
	if distance<.12:return
	var level=.176*(.23+.77*altitude_gain)*(1. if u.team==g.me else .7)
	# Continuous columns keep their heel rhythm a little further back.
	if series.has("walk") and series.walk.size()>=4 and clock-series.walk[-4]<2.46:
		level*=.64+.16*sin(.707*clock+agent*2.091)
	var sound="walk"
	if snowbank>.38:sound="trudge"
	elif g.world.altitude(u.p)<.187 or g.climate.state.w>.62:sound="paddle"
	elif s45.takes and g.world.altitude(u.p)<.40 and pools.has("step_sand"):sound="step_sand"
	spot(sound,u.p,level,.287,agent)

func order_attack(group_size):
	if MageVoice.alone(get_parent()):return say(MageVoice.sent(get_parent()))
	if group_size>=3 and clock>=last_charge+29. and say("rush"):
		last_charge=clock
		return true
	return say("move")

func in_company(g,team,p):
	# A lone figure can grunt. A group answer needs other combatants.
	var nearby=0
	for other in g.units:
		if other.team!=team or other.ship or other.hp<=.0 or other.role in ["hand","echo","mender"]:continue
		if other.p.distance_squared_to(p)<66.:
			nearby+=1
			if nearby>=3:return true
	return false

func answer_squad(g,quiet):
	if answer_until<.0:return
	# Cancel, never postpone a reply across pause, another phrase or a cast.
	if quiet or g.state!="play" or talk<=.001 or effects<=.001 or lesson_blocked() or speech!="rush" or cast_selected or calls.playing or waiting_call!="" or clock>answer_until:
		answer_until=-1.
		return
	if voice.playing:
		answer_after=maxf(answer_after,clock+.18)
		return
	if clock<answer_after or answer_source<0:return
	answer_until=-1.
	if clock-age_battle>2.65 or !in_company(g,0,answer_point):return
	if spot("charge",answer_point,.20 if s45.takes else .119,6.42,answer_source):
		next_fray=clock+13.8

func battle(u,p):
	var g=get_parent()
	if g.state!="play":return
	s45.blow(self,g,u,p)
	if g.distance_gain(p)<.14:return
	age_battle=clock
	if u.team==g.me and answer_until>=clock:
		answer_source=u.id
		answer_point=p
	elif clock>=next_charge_check and answer_until<.0:
		next_charge_check=clock+.38
		var can_ack=u.team==g.me and clock>=last_charge+29.
		if (can_ack or clock>=next_fray) and in_company(g,u.team,p):
			if can_ack and say("rush"):
				last_charge=clock
				answer_source=u.id
				answer_point=p
			elif clock>=next_fray and !lesson_blocked() and !calls.playing and !voice.playing and waiting_call=="":
				if spot("fray",p,.17 if s45.takes else .096,13.2,u.id):next_fray=clock+13.2
	if u.role=="guardian":spot("effort",u.p,.197,.64,u.id)

func stamp(action0,family,key,source,factor,pan):
	var e=[snapped(clock,.001),action0,family,key,source,snapped(factor,.01),snapped(pan,.01)]
	info.append(e)
	if info.size()>256:info.pop_front()
	print("AUDIO_EVENT ",e)

func denied(n,reason,source,range_factor,pan):
	if mix_debug:
		blocked[n]=1+blocked.get(n,0)
		var category=n+reason
		if clock-last_skip.get(category,-10.)>=1.8:
			last_skip[category]=clock
			stamp(reason,n,"",source,range_factor,pan)
	return false

# Builder contacts are animation events. A separate structural quota
# allows a joint or lashing to land with the last small tool strike.
const WORK_CUES={
	"hammer":["mallet",.396,.321],
	"cut":["chop",.265,.618],
	"beam":["frame",.428,.43],
	"lift":["lash",.381,.43],
	"finish":["joinery",.467,.476]
}
const SHAFT_CUES={"timber":"thunk","flesh":"pierce","stone":"skitter","shield":"deflect","soil":"furrow"}
var shaft_contact=false

func work_hit(p,id,kind,power=1.):
	if !WORK_CUES.has(kind) or power<=.0:return false
	var g=get_parent()
	if g.state!="play":return false
	var entry=WORK_CUES[kind]
	var source=maxi(1,int(id))
	var strength=clampf(float(power),.12,1.19)
	var fresh=clock-recent.get("tool",-100.)>2.
	if kind=="hammer":
		# Let the first nail read through a long approach. A crew settles
		# into a quieter rhythm once its presence has been established.
		if fresh:strength*=1.167
		elif series.has("tool") and series.tool.size()>=4 and clock-series.tool[-4]<3.65:
			strength*=.733+.051*sin(clock*1.94+source*1.547)
	elif kind in ["beam","finish"] and clock-recent.get("tool",-100.)<.084:
		strength*=.866
	var heard=spot(entry[0],p,entry[1]*strength,entry[2],source)
	if heard and kind!="cut":recent.work=clock
	return heard

func lava_burst(p,id,strength=1.):
	var g=get_parent()
	if g.state!="play" or g.front or strength<=.0:return false
	var light=clampf(float(strength),.13,1.)
	var close=1.-smoothstep(4.,15.,p.distance_to(g.centre))
	var level=(.111+.128*light)*close*(1.-smoothstep(18.,43.,g.distance))
	if level<.023:return false
	return spot("blister",p,level,.329,310000+int(id))

func fist(p,id,kind,target,hook):
	# This is called after the second reach test and immediately before
	# damage. A missed swing retains only its animation's air movement.
	var color="sx_hook" if hook else ""
	var strength=.454 if hook else .395
	if kind=="hearth" or (kind=="site" and target.kind in ["hearth","shrine","statue","spire","tidestone"]):
		color="sx_masonry"
	elif kind in ["tower","site","craft"]:
		color="sx_boards"
	elif kind=="unit" and target.ward:
		color="deflect"
		strength*=.71
	return spot("punch",p,strength,.18,id,color)

func wound(p,id,cause):
	# Never replace a quiet or rate-limited weapon with generic damage.
	if shaft_contact or cause=="punch":return denied("hit","material",id,.0,.0)
	var level=.302
	if cause in ["wave","tsunami","miasma"]:level=.158
	elif cause in ["tempest","meteor","shock","magic","caldera","quake","gale"]:level=.222
	return spot("hit",p,level,.291,id,"sx_stagger")

func spell_release(p,id,mending):
	if mending:return spot("salve",p,.246,.91,id,"sx_balm")
	return spot("sx_spark",p,.256,.34,id)

func spell_contact(p,id,mending):
	if mending:return spot("sx_mend",p,.288,.786,id)
	return spot("sx_burn",p,.309,.286,id)

func arrow_hit(p,id,material,level=.341):
	if !SHAFT_CUES.has(material):return false
	return spot(SHAFT_CUES[material],p,level,.161,id)

func hero(n,p,gain=.7,delay=.14):
	# A command still needs audible confirmation at the edge of the map.
	# Distant reverberation sits near centre. Close strikes take their bearing.
	if deaf():return spot(n,p,gain,delay)
	var g=get_parent()
	s45.release(self,n,p)
	var proximity=g.distance_gain(p)*focus_gain
	var side=pan_for(g,p,proximity)*(.44+.51*proximity)
	return fx(n,gain,delay,.72+.28*proximity,side,0,true)
func spot(n,p,gain=.7,delay=.14,source=0,timbre=""):
	var g=get_parent()
	if n=="hit" and shaft_contact:return denied(n,"material",source,.0,.0)
	s45.struck(self,n,p,gain,source)
	var field=FIELD_LIMIT.has(COMMON.get(n,n))
	if field or n in ["impact","zap","collapse","shatter"]:
		if g.state!="play" or g.front or g.booting:return false
		if muted or vol<=.001 or effects<.01:return denied(n,"silent",source,.0,.0)
	if n in ["board","land"] and source and g.fleet:
		var boat=g.fleet.get_craft(source)
		if boat and boat.air:n="basket" if n=="board" else "settle"
	var factor=g.distance_gain(p)
	if n in ["point","tide"]:
		# The score and next mark share one announcement. At the far
		# hearth a remote point should still register, close to centre.
		if n=="tide" and clock-recent.get("point",-1.)<.47:return denied(n,"turn",source,factor,.0)
		var side=pan_for(g,p,factor)*(.12+.88*factor)
		return fx(n,gain,delay,.72+.28*factor,side,source)
	if field:
		# Also listen at the edges. A nearby skirmish should recede gently
		# when panning away, without starving the action under the cursor.
		if n=="volley":timbre="sx_ballista"
		factor*=focus_gain*(.56+.44*altitude_gain)
		if factor<.074:return denied(n,"distant",source,factor,.0)
		var direction=.0
		if g.visible_at(p):
			var size=g.get_viewport().get_visible_rect().size.max(Vector2.ONE)
			var xy=g.position2(p)*2./size-Vector2.ONE
			factor*=1.-.73*smoothstep(.91,2.08,maxf(absf(xy.x),absf(xy.y)))
			direction=clampf(xy.x,-1.,1.)*(.76+.24*factor)
		else:factor*=.26
		if factor<.074:return denied(n,"distant",source,factor,.0)
		return fx(n,gain,delay,factor,direction,source,false,timbre)
	if n in FOREGROUND:
		factor*=focus_gain*(.56+.44*altitude_gain)
		if factor>.046 and !g.visible_at(p):factor*=.26
	elif n not in WORLD_ALERTS:
		factor*=focus_gain
	if factor<.04:return denied(n,"distant",source,factor,.0)
	if n=="zap":timbre="sx_tempest"
	if n=="impact" and !source:
		# Firestorm throws 23 rocks. Keep weight in the first audible
		# impact and let brief ember hits follow while its tail decays.
		if clock-recent.get("ember_run",-100.)<1.38:
			timbre="sx_cinder"
			delay=maxf(delay,.605)
		var played_one=fx(n,gain,delay,factor,pan_for(g,p,factor),source,false,timbre)
		if played_one:recent.ember_run=clock
		return played_one
	return fx(n,gain,delay,factor,pan_for(g,p,factor),source,false,timbre)

func field_accepts(times,family,n,take,proximity,since):
	# A fresh action can use an extra slot after a run of the same
	# weapon. Leave the last slots to sources near the camera.
	var slots=FIELD_LIMIT[family]
	if since>1.92:slots=maxi(14,slots)
	var used=times.size()
	if used>=8 and proximity<.43:
		slots=roundi(lerpf(8.,float(slots),smoothstep(.147,.43,proximity)))
	if used>=slots:return false
	if used>=6 and clock-times[-6]<.69 and family not in ["watchbow","windlass"]:return false
	if family=="contact" and used>6:
		# Crowd spacing follows pressure and distance. Keep different
		# materials readable instead of sounding a row of identical fists.
		var pressure=smoothstep(6.,13.,float(used))
		if since<.184+(.168+.123*(1.-proximity))*pressure:return false
		if n=="punch" and clock-recent.get(take,-200.)<.417+.284*pressure:return false
	return true

func fx(n,gain=.7,delay=.14,range_factor=1.0,pan=0.,source=0,player_spell=false,timbre=""):
	if scene_hold:return false
	if n in ["click","clickb","miss","error","hut"] and deaf():return false
	# The hit particle and damage response can also request a broad
	# contact. Keep those responses, but play the shaft itself only once.
	if n=="hit" and shaft_contact:return denied(n,"material",source,range_factor,pan)
	if n in ["click","clickb","miss","error"] and panel_outer==Engine.get_process_frames() and get_parent().state=="play":return false
	# A story scene brings its own first note. Nothing speaks over the quiet before it.
	if story.staged_result(get_parent()) and n in ["capture","rift"]:return false
	if n=="capture" and get_parent().state=="won":return finish_tone()
	elif n=="rift" and get_parent().state=="lost":n="cold"
	if n in ["safe","cold"] and clock==recent.get("point",-1.):
		# A final score gets one result cue in the very same simulation step.
		for e in actors:
			if e.family=="point" and e.start==clock:
				e.current=.0
				e.node.volume_linear=.0
				e.fade=true
	if n in ["clickb","clickc"]:n="click"
	var spoken=n.begins_with("call_")
	if range_factor<.04 or (talk if spoken else effects)<.01 or muted or vol<=.001:return denied(n,"silent",source,range_factor,pan)
	var family="panel" if n.begins_with("panel_") else ("vocal" if spoken else COMMON.get(n,n))
	var extra=s45.family(n) # new cue groups, each with its own room
	if extra!="":family=extra
	if n.begins_with("pick_"):family="selection"
	var gate="cast_"+n if player_spell else (n if family=="panel" else family)
	var since=clock-recent.get(gate,-200.)
	var wait=maxf(delay,s45.FAMILY[family][0] if s45.FAMILY.has(family) else COOLDOWN.get(family,.06))
	var group_limit=2 if family in ["selection","tool","rigging","finished","blister","rung","strain","break","tree","crowd","labor","boats","help","ui","fall","water","airpass","walk"] else 4
	var stamp_key=str(source)+"/"+family if source else ""
	var pause=maxf(.506 if family=="walk" else .264,wait*1.41)
	# Opposite feet land every 289 ms on descent. Keep a little headroom
	# for frame quantization, with a separate cap shared across towers.
	if family.begins_with("act_") or family in ["casting","spell_hit","windlass","restoring"]:group_limit=2
	if family=="wolf_fight":group_limit=3
	if family=="rung":pause=maxf(.245,wait)
	if family=="tool":pause=maxf(.741,wait)
	if family=="blister":pause=maxf(.612,wait)
	var personal=sources.get(stamp_key,-200.)+pause if source else -1.
	if since<wait:return denied(n,"family",source,range_factor,pan)
	if clock<personal:return denied(n,"source",source,range_factor,pan)
	var ceiling=17 if family in ["selection","ui","panel"] else 14
	if family in ["watchbow","act_structure_roof","thunder","rock"]:ceiling=16
	if n in FEATURED:ceiling=MAX_ONESHOTS
	elif extra in ["mg","moment","cry","stone45","bell45"]:ceiling=MAX_ONESHOTS-1
	if voices.get(family,0)>=group_limit or count>=ceiling or available.is_empty():
		return denied(n,"capacity",source,range_factor,pan)
	var bucket=null
	if (BURST_RATE.has(family) or s45.FAMILY.has(family)) and !player_spell:
		if !series.has(family):series[family]=[]
		var values=series[family]
		var rule=BURST_RATE[family] if BURST_RATE.has(family) else s45.FAMILY[family].slice(1)
		while !values.is_empty() and clock-values[0]>rule[1]:values.pop_front()
		if values.size()>=rule[0]:return denied(n,"burst",source,range_factor,pan)
		bucket=values
	var take=n if timbre=="" else timbre
	var field=null
	if FIELD_LIMIT.has(family):
		if !series.has("field"):series.field=[]
		field=series.field
		while !field.is_empty() and clock-field[0]>FIELD_WINDOW:field.pop_front()
		if !field_accepts(field,family,n,take,range_factor,since):return denied(n,"crowd",source,range_factor,pan)
	if !player_spell and !s45.room(self,family,range_factor):return denied(n,"crowd",source,range_factor,pan)
	var key=choice(take)
	if key=="":return denied(n,"recovery",source,range_factor,pan)
	var clip=get_clip(key)
	if !clip:return denied(n,"missing",source,range_factor,pan)
	if bucket!=null:bucket.append(clock)
	if field!=null:
		var pressure=smoothstep(5.,14.,float(field.size()))
		if family!="watchbow":gain*=1.-.31*pressure
		if family=="bows":gain*=1.-.141*pressure
		if n=="punch":recent[take]=clock
		field.append(clock)
	if n=="effort":recent[key]=clock+EFFORT_REST.get(key,3.4)
	if source:sources[stamp_key]=clock
	s45.sounded(n,range_factor)
	var i=available.pop_back()
	var e=actors[i]
	var p=e.node
	p.stream=clip
	if trace:print("FX ",key," as ",n," range ",snappedf(range_factor,.01)," at ",snappedf(clock,.01))
	var seat=roundi(clampf(pan,-1.,1.)*3.)+3
	p.bus=far_channels[seat] if s45.space and range_factor<.44 and !spoken and family not in ["ui","panel","selection","ui45","bell45"] and n not in WORLD_ALERTS else channels[seat]
	e.family=family
	e.key=key
	e.source=source
	e.start=clock
	e.spoken=spoken
	e.target=gain*range_factor*s45.blow_gain(family)
	# Keep UI presses and replies just behind the music. Do not trim the
	# ready notice, warnings, selections or world sounds.
	if n=="click" or (family=="panel" and n!="panel_ready"):e.target*=.80
	if n in ["rise","rift","shove","kinship","recall","trance"]:e.target*=1.16
	if n in ["heal","ward","purify"]:e.target*=1.081
	if n in ["hornets","osprey","stoop"]:e.target*=1.38
	if n in ["chop","carry","build"]:e.target*=1.24
	if settle<1. and family not in ["ui","panel","selection","ui45"]:e.target*=settle
	if n=="splinter":e.target*=.762
	if key=="tv_effort3":e.target*=.84
	e.current=e.target*master_gate*vol*(talk if spoken else effects)*priority(family,talk>.001 and (voice.playing or calls.playing))
	e.fade=false
	p.volume_linear=e.current
	p.pitch_scale=talk_rng.randf_range(.823,.882) if spoken else talk_rng.randf_range(.973,1.027)
	if family=="crowd" and !s45.takes:p.pitch_scale*=.93
	if n in s45.STEADY:p.pitch_scale=1.
	if family in ["tern","finch"] and source!=0:p.pitch_scale*=.914
	if family.begins_with("act_"):p.pitch_scale*=talk_rng.randf_range(.976,1.024)
	if family.begins_with("wolf_"):p.pitch_scale*=talk_rng.randf_range(.923,1.052)
	count+=1
	occupancy_peak=maxi(occupancy_peak,count)
	voices[family]=1+voices.get(family,0)
	recent[gate]=clock
	if player_spell:recent[family]=clock
	if mix_debug:
		if !takes.has(n):takes[n]=[]
		if takes[n].size()<15:takes[n].append(key)
		played[n]=1+played.get(n,0)
		stamp("play",family,key,source,range_factor,pan)
	p.play()
	return true

func _exit_tree():
	save_playlist(true)
	var result_bus=AudioServer.get_bus_index(&"IslandVictory")
	if result_bus>0:AudioServer.remove_bus(result_bus)
	var timing=AudioServer.get_bus_index(&"ShamanTiming")
	if timing>0:AudioServer.remove_bus(timing)
	for name in FOLLOW_LEVEL.keys()+s45.LAYERS.keys()+backdrop.keys():
		var bus=AudioServer.get_bus_index("Island_"+name)
		if bus>0:AudioServer.remove_bus(bus)
	for ch in channels+far_channels+[&"FarField"]:
		var bus=AudioServer.get_bus_index(ch)
		if bus>0:AudioServer.remove_bus(bus)
	if mix_debug:
		print("SOUNDS bank ",init_us," us  occupancy ",occupancy_peak," of ",MAX_ONESHOTS)
		print("SOUNDS total ",played)
		print("SOUNDS skipped ",blocked)
		print("SOUNDS variants ",takes)
