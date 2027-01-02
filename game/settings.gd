extends RefCounted

const Bank=preload("res://safe_slot.gd")
const ScreenOptions=preload("res://screen_options.gd")
const Wire=preload("res://net/wire.gd")
const RATES=[1.,1.25,1.5,.75]
const SWITCHES=["music","sound","effects","voice","shake","fullscreen","autosave"]
const TRACKS=["sound","music","effects","voice"]
const DEFAULT_VOLUME={"sound":1.,"music":.75,"effects":1.,"voice":1.}
# A slider runs evenly for the ear, a gain does not: half way sounds half as
# loud. The bend puts the music level the game was mixed for at exactly 85 %.
const BEND=40./51.
const BOUNDS={"pan":[.5,2.],"brightness":[.7,1.3],"sound_gain":[.0,1.],"music_gain":[.0,1.],"effects_gain":[.0,1.],"voice_gain":[.0,1.]}
var g
const MEADOWS=["Off","Brush","Blades","Wildflower"]
var meadow="Wildflower"
var speed=1.
var autosave=true
var previous={}
var store=Bank.new()
var dirty=false
var timer=.0
var warning=""
var invert=false
# Reduce motion: fades stay, but shake, slides and sweeps are left out.
var calm=false
var pan=1.
var levels=DEFAULT_VOLUME.duplicate()
var video
# The name in a room with other players. Empty until the player gives one.
var player_name=""
var fullscreen:bool:
	get:
		return video.full_now()

func _init(game):
	g=game
	video=ScreenOptions.new(g,store.diagnostic)
	var seen=0
	for row in store.scan("settings"):
		seen=maxi(seen,row.get("sequence",0))
		if !row.has("data") or !valid(row.data):continue
		apply(row.data)
		previous={"sequence":row.sequence,"which":row.which,"seen":seen,"ticket":row.ticket}
		return
	video.restore({})

func choices(key,for_fullscreen=null):
	if key=="resolution":return video.resolutions(fullscreen if for_fullscreen==null else for_fullscreen)
	if key=="meadow":return MEADOWS.duplicate()
	if key=="quality":return ScreenOptions.QUALITIES.duplicate()
	if key in SWITCHES or key in ["vsync","invert","calm"]:return [false,true]
	if key=="speed":return [.75,1.,1.25,1.5]
	if BOUNDS.has(key):
		var steps=[]
		var pair=BOUNDS[key]
		for i in range(roundi(pair[0]*20.),roundi(pair[1]*20.)+1):steps.append(float(i)/20.)
		return steps
	return []

func fit_resolution(name,for_fullscreen):
	return video.fit(name,for_fullscreen)

func snapshot():
	return {"speed":speed,"autosave":autosave,"sound":!g.mixbus.muted,
		"voice":g.mixbus.talk>.01,"music":g.mixbus.music>.01,"effects":g.mixbus.effects>.01,
		"sound_gain":.0 if g.mixbus.muted else levels.sound,"voice_gain":g.mixbus.talk,"music_gain":g.mixbus.music,"effects_gain":g.mixbus.effects,
		"shake":g.shake.strength>.001,"fullscreen":fullscreen,"resolution":video.selected(),
		"meadow":meadow,"quality":video.quality,"vsync":video.vsync,"brightness":video.brightness,"invert":invert,"calm":calm,"pan":pan}

static func in_range(v,lo,hi):
	return typeof(v) in [TYPE_FLOAT,TYPE_INT] and is_finite(float(v)) and v>=lo and v<=hi

# Fields added after the earlier audio and input switches remain optional
# when reading old save banks. Never act on malformed display strings.
func valid(data):
	if !(data is Dictionary) or typeof(data.get("speed")) not in [TYPE_FLOAT,TYPE_INT] or data.speed not in RATES:return false
	for key in SWITCHES:
		if typeof(data.get(key))!=TYPE_BOOL:return false
	for key in ["vsync","invert","calm"]:
		if data.has(key) and typeof(data[key])!=TYPE_BOOL:return false
	if data.has("meadow") and data.meadow not in MEADOWS:return false
	if data.has("quality") and data.quality not in ScreenOptions.QUALITIES:return false
	for key in ["resolution","display_size","window_resolution"]:
		if data.has(key) and ScreenOptions.parse(data[key])==Vector2i.ZERO:return false
	for key in BOUNDS:
		if data.has(key) and !in_range(data[key],BOUNDS[key][0],BOUNDS[key][1]):return false
	if data.has("volumes"):
		if !(data.volumes is Dictionary) or data.volumes.size()!=TRACKS.size()-1:return false
		for track in TRACKS:
			if track!="sound" and !audible(data.volumes.get(track)):return false
	return !data.has("master_volume") or audible(data.master_volume)

static func audible(v):
	return in_range(v,.0,1.) and v>.01

static func gain_at(place):
	return clampf(place*(1.-BEND+BEND*place),0.,1.)

static func place_of(gain):
	return clampf((sqrt((1.-BEND)*(1.-BEND)+4.*BEND*gain)-1.+BEND)/(2.*BEND),0.,1.)

# Where the slider of one track stands, from 0 to 1. A silent track is at 0.
func place(track):
	return place_of(snapshot()[track+"_gain"])

func set_place(track,to):
	commit({track:to>.0,track+"_gain":gain_at(to)},false)

func mix(data):
	for track in TRACKS:
		var gain=float(data.get(track+"_gain",levels[track]))
		if !data[track] or gain<=.01:gain=.0
		else:levels[track]=gain
		match track:
			"sound":
				g.mixbus.muted=gain==.0
				g.mixbus.vol=g.mixbus.FULL*levels.sound
			"voice":g.mixbus.talk=gain
			"music":g.mixbus.music=gain
			"effects":g.mixbus.effects=gain
	g.shake.strength=1. if data.shake else 0.
	meadow=data.get("meadow","Wildflower")
	speed=float(data.speed)
	autosave=data.autosave
	pan=float(data.get("pan",1.))
	invert=data.get("invert",false)
	calm=data.get("calm",false)

func apply(data):
	if !valid(data):return false
	levels=DEFAULT_VOLUME.merged(data.get("volumes",{}),true)
	levels.sound=float(data.get("master_volume",1.))
	mix(data)
	var name0=data.get("player_name","")
	player_name=name0 if name0 is String and Wire.name_fault(name0)=="" else ""
	video.restore(data)
	return true

func apply_scene():
	video.apply_scene()

func redraw():
	if is_instance_valid(g.hud):g.hud.queue_redraw()

func invalid(message="Check the selected settings."):
	warning=message
	return false

func commit(draft:Dictionary,write_now=true):
	var base=snapshot()
	var data=base.duplicate()
	for key in draft:
		if !base.has(key):return invalid()
		data[key]=draft[key]
	if !valid(data):return invalid()
	if !choices("resolution",data.fullscreen).has(data.resolution):
		# A mode switch may reduce the usable client area. Only adjust
		# a value inherited from the current display, never arbitrary input.
		if data.fullscreen==base.fullscreen or data.resolution!=base.resolution:
			return invalid("That resolution is unavailable on this display.")
		data.resolution=fit_resolution(data.resolution,data.fullscreen)
	for track in TRACKS:
		var key=track+"_gain"
		# A slider owns an edited gain. The speaker beside it and the M key
		# restore the last audible level instead of resetting the channel.
		if data[key]!=base[key]:data[track]=data[key]>.01
		elif data[track]!=base[track]:data[key]=levels[track] if data[track] else .0
		if !data[track]:data[key]=.0
	warning=""
	if data!=base:
		mix(data)
		video.install(data)
		if base.speed!=speed:
			for u in g.units:u.anim.speed_scale=speed
			if g.basin and g.basin.made:
				for u in g.basin.troops:u.anim.speed_scale=u.anim.get_meta("base_rate",1.)*speed
		if base.autosave!=autosave and g.archive:g.archive.reset_timer()
		dirty=store.write_enabled
		timer=.42
		redraw()
	if write_now and dirty:return flush()
	return true

func rename(text:String):
	if text==player_name:return
	player_name=text
	dirty=store.write_enabled
	flush()

func toggle(key):
	if key=="fullscreen":
		video.switch_mode()
		redraw()
		return
	if key=="speed":
		if g.shared:return
		commit({"speed":RATES[(RATES.find(speed)+1)%RATES.size()]},false)
	elif key in SWITCHES or key in ["vsync","invert","calm"]:
		var patch={}
		patch[key]=!snapshot()[key]
		commit(patch,false)

func value(key):
	if key=="speed":return str(speed).trim_suffix(".0")+"x"
	var current=snapshot().get(key)
	if typeof(current)==TYPE_STRING:return current
	if key.ends_with("_gain"):return str(roundi(place_of(current)*100.))+"%"
	if BOUNDS.has(key):return str(roundi(current*100.))+"%"
	return "On" if current else "Off"

func tick(dt):
	video.tick(dt)
	if !dirty or is_inf(timer):return
	timer-=dt
	if timer<=.0:flush()

func flush():
	if !dirty:return true
	var data=snapshot()
	video.persist(data)
	# The master level has its own field, so older builds still read the file.
	data.volumes=levels.duplicate()
	data.volumes.erase("sound")
	data.master_volume=levels.sound
	if player_name!="":data.player_name=player_name
	var result=store.publish("settings",data,previous)
	warning=result.get("error","")
	if !warning.is_empty():
		# Keep the choices for this session. A later Apply can retry.
		if g.archive:g.archive.notice("Settings in memory only. "+warning)
		timer=INF
		return false
	dirty=false
	previous=result
	return true
