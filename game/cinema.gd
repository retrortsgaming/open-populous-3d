extends RefCounted
# STORY SCENES. The director every opening, mid scene and ending is built on.
#
# A scene is one file, game/scenes/<id>.gd:
#
#     extends RefCounted
#     static func run(c):
#         var bay=c.shore(c.g.BASE)                    # flat sand by open water
#         await c.light("dusk",0)                      # secs 0 = at once
#         var bill=c.actor("elder",0,bay.p)
#         c.cam({"p":bill,"yaw":bay.yaw,"d":9},{"d":4},6)   # not awaited: runs along
#         await c.say("m01_end_1")                     # voice + subtitle, waits for both
#         await c.walk(bill,bay.p+bay.sea*1.2)
#         c.pose(bill,"kneel")
#         c.lanterns(300,{"p":bay.p,"r":9})
#         await c.wait(8)
#
# Ids: open_m01.. end_m01.. mid_mXX_<name> end_twin end_long finale lose.
# main.gd plays open_/end_ by itself. A mid scene: g.scene("mid_m04_camp",func(): ...)
#
# RULES. Await what must finish, leave the rest running. Never loop without
# `while c.running():`. Never touch g's armies, clocks or global rand: use c.rng.
# Skip replays the rest of the script instantly, so end states always hold: give
# every scene a real final picture. After an ending that picture stays alive
# (lanterns, water, slow drift) behind the result card, whose text sits on the
# left third: compose the last shot with the subject right, {"side":.35}.
#
# SHOTS are Dictionaries, all keys optional, inherited from the shot before:
#   p     Vector2 map point, an actor, or a boat (actors and boats are followed)
#   h     look height above it (people are .6 tall)    d   distance   fov  34
#   yaw   0 looks north, camera south. c.behind(dir) = camera behind a subject
#         facing dir, c.front(actor) = camera facing them
#   pitch degrees above the horizon    roll degrees    side/rise -1..1 = where
#         on the screen the subject sits (.35 = right third)
#   await c.cam(from,to,secs,ease)  from null = where the lens is now
#         ease: "inout" "soft" "in" "out" "linear"
#   await c.orbit(p,yaw0,yaw1,secs,extra)   await c.crane(p,pitch0,pitch1,secs,extra)
#   c.cut(shot)        c.hand(.0-1)  handheld breath    c.open_yaw(p,want,d) clear side
#   c.focus(target,secs,blur)   pull focus: actor, Vector2, Vector3 or null = look point
#   c.light(mood,secs,extra)    "day" "gold" "dusk" "blue" "night" "dawn" "storm"
#         "snow" "winter" "ash" "first" (light) "late" (sun) "thaw" "snow_night"
#         "wet_night", extra {"night":.7,"exposure":1.1}
#   c.fill(0..1)  soft light beside the lens, 0 for silhouettes
#   c.fade(to,secs,color)   c.bars(on)   c.title(text,under,secs)
# PEOPLE  c.actor(role,team,p,{"face":dir}) roles in cinema_cast.gd ROLES
#   await c.walk(a,p,run)  await c.follow(a,[p1,p2])  c.face(a,target)  c.look(a,target)
#   c.pose(a,"kneel",secs)  poses in cinema_cast.gd POSES   c.also(a,"wave") layers one
#   await c.embrace(a,b)    c.crowd(n,p,r,{...})  await c.gather(list,p,r)
#   c.give(a,size,lit) puts a lantern in their hands   c.release(a) lets it rise
#   a lamp row with row.red=true is a red lantern, c.lanterns(n,{"red":true}) many
#   c.kindle(a_or_lamp,secs)  c.douse(a_or_lamp)  the flame itself
# THINGS  c.lanterns(n,{...})  c.lamp(p,h,size,lit)  c.fire(p)  c.glow(target,...)
#   await c.arc(from,to,color,secs)  a beam between two beacons
#   c.boat(p,dir)  await c.sail(boat,p,secs)  c.board(a,boat,seat)  c.prop(kind,p,size,angle)
#   c.shore(near) c.meadow(near) find a good stage      c.click(secs) the player acts
#   c.clear(p,r) moves armies and bushes out of the picture until the scene ends
#   c.card("One sentence of what changed.",["Who","is home"])  words of the result page
# SOUND   c.music(id,gain,fade)  c.sound(id,p,gain)   c.hush(fade)
#   Without c.music the game's own score plays on, softer. c.hush = real silence.
#   files: sound/c45_<id>.ogg first, then sound/<id>.ogg. Missing = silent.
#   A bank name without a number ("lantern_go") picks one of its takes.
#   Kindle, douse, release, lanterns, embrace, fire, landing boats and a cheering
#   crowd already sound by themselves. c.place("amb_shore_night",.14) lays one
#   quiet bed under the scene, c.place("") lets it go.
#   Music goes on by itself for as long as the scene runs (it is laid over its own
#   end). No scene is ever without music for more than three seconds, and no other
#   voice, shout or battle noise of the game is heard while a scene plays.
#   One voice at a time: c.say waits for the one before. Never put words into c.sound.
# TASK    c.task("v2a")   the last shot of every opening: the order of the mission is
#         spoken and stands on the picture ("YOUR TASK  Build a lodge ..."). The game
#         does not say it again. c.task("v3g",false) = only the words, for a mid scene.
#         c.next("next_2")  the last shot of a mission's ending: where we go now.
#         A scene is over two seconds after its last words. Nothing just goes on.
# WORDS   res://scenes/lines.json [{"id","speaker","text"}]. In editor tests
#   c.say(id,speaker,text) also works.

const Cast=preload("res://cinema_cast.gd")
const View=preload("res://cinema_view.gd")
const Paper=preload("res://sky_lanterns.gd")
const Looks=preload("res://looks.gd")
const Ground=preload("res://stage_ground.gd")
const Way=preload("res://stage_way.gd")
const Clear=preload("res://clear_sky.gd")
const FOLDER="res://scenes/"
const BASE={"h":.36,"yaw":.0,"pitch":12.,"d":6.,"fov":34.,"roll":.0,"side":.0,"rise":.0}
# night dry frost rain sunset vent spring
const MOODS={
	"day":[.0,.0,.0,.0,.0,.0,.3],"gold":[.0,.12,.0,.0,.62,.0,.1],"dusk":[.12,.0,.0,.0,1.,.0,.0],
	"blue":[.64,.0,.0,.0,.55,.0,.0],"night":[1.,.0,.0,.0,.0,.0,.0],"dawn":[.3,.0,.0,.0,.92,.0,.2],
	"storm":[.34,.0,.0,1.,.1,.0,.0],"snow":[.14,.0,1.,1.,.12,.0,.0],"winter":[.0,.0,1.,.0,.25,.0,.0],"ash":[.24,.4,.0,.0,.7,1.,.0],
	"first":[.42,.0,.0,.0,.78,.0,.0],"late":[.0,.06,.0,.0,.84,.0,.0],"thaw":[.0,.0,.3,.0,.34,.0,.4],
	"snow_night":[.86,.0,1.,.8,.0,.0,.0],"wet_night":[.9,.0,.0,.3,.0,.0,.0]}
const EXPOSURE={"night":1.,"blue":.98,"dusk":.9,"dawn":.94,"first":.96,"snow_night":.96}
const HERO_LIMIT=96
const LIGHTS=6
const HOLD_TO_SKIP=.75

signal beat
var g
var w
var id=""
var t=.0
var done
var fast=false
var dead=true
var playing=false
var holding=false
var frozen=false
var stage:Node3D
var layer:CanvasLayer
var view_ui
var rng=RandomNumberGenerator.new()
var poses={}
var roles={}
var said=[]
var delay=.0
var pending=[]
var lines={}
var skipping=.0
var card_text=[]
var card_new=false
var paused_tweens=[]
# lens
var view={}
var move={}
var lens_token=0
var hand_now=.35
var hand_goal=.35
var focus_to=null
var focus_from=6.
var focus_t0=.0
var focus_secs=.0
var focus_depth=6.
var blur=.07
var blur_from=.07
var blur_to=.07
var drift=.0
# air
var mood=[.0,.0,.0,.0,.0,.0,.0]
var mood_a=[]
var mood_b=[]
var mood_t0=.0
var mood_secs=.0
var expose=.87
var expose_a=.87
var expose_b=.87
var kept={}
# cast
var actors=[]
var boats=[]
var fires=[]
var swarms=[]
var lamps=[]
var hero_mm
var hero_red
var hero_flame
var pool=[]
var glows=[]
var hidden_units=[]
var hidden_props=[]
var hidden_brush=[]
var way_next=.0
var sky_at=Vector3.ZERO
var paints={}
var libs={}
var streams=[]
var voice
var song
var song_goal=.0
var song_rate=.5
var song_old
var voice_until=.0
var talks=[]        # [from, to, id] of everything said in this scene
var order_at=-1.    # when the task or the next place stood on the picture
var told=""         # the order this opening has already spoken
const FX=.5         # every effect of a scene stays well under words and music
const BED=.7
var silent=false

func _init(game):
	g=game

static func has(scene_id):
	return ResourceLoader.exists(FOLDER+scene_id+".gd")

# Automated battles never stop for a story. They opt in with "scenes".
static func allowed():
	var args=OS.get_cmdline_user_args()
	return !args.has("--test-run") or args.has("scenes") or args.has("mode=cinema_trial")

func active()->bool:
	return playing

func on_stage()->bool:
	return playing or holding

func running()->bool:
	return playing and !dead and !fast

# --- running a scene --------------------------------------------------------

func play(scene_id:String,finished:Callable=Callable(),wait_before:float=.0):
	chain([scene_id],finished,wait_before)

func chain(ids:Array,finished:Callable=Callable(),wait_before:float=.0):
	close()
	pending=ids.filter(func(x):return has(x))
	if pending.is_empty():
		if finished.is_valid():finished.call()
		return
	done=finished
	delay=wait_before
	id=pending[0]
	w=g.world
	playing=true
	dead=false
	fast=false
	frozen=g.state=="play"
	t=.0
	skipping=.0
	voice_until=.0
	talks=[]
	order_at=-1.
	told=""
	silent=false
	card_text=[]
	card_new=true
	said=[]
	rng.seed=hash(id)+g.map_seed
	read_lines()
	open_stage()
	if frozen:
		for tw in g.get_tree().get_processed_tweens():
			if tw.is_running() and tw.is_valid():
				tw.pause()
				paused_tweens.append(tw)
		g.board.process_mode=Node.PROCESS_MODE_DISABLED
	g.armed=""
	if g.marks:g.marks.glow.drop()
	g.drag=null
	g.rotating=false
	g.hud.visible=false
	if g.pointer:g.pointer.visible=false
	begin_next.call_deferred()

func begin_next():
	if dead:return
	while delay>.0 and !fast and !dead:await beat
	while !pending.is_empty() and !dead:
		id=pending.pop_front()
		var script=load(FOLDER+id+".gd")
		if script==null:continue
		print("SCENE begin ",id," at ",snappedf(t,.01))
		# A blink between the battle and the stage. A scene that starts from the
		# player's own view instead declares `const SEAMLESS=true`.
		var blink=!script.get_script_constant_map().has("SEAMLESS") and !fast
		if blink:
			view_ui.fade(1.,.4)
			await wait(.45)
			if dead:return
			view_ui.fade(.0,.9)
		level_leaders()
		loose_lights()
		await script.run(self)
		if dead:return
		print("SCENE end ",id," at ",snappedf(t,.01)," skipped ",fast)
		if !pending.is_empty():
			if fast:
				# A skip ends this scene, not the one behind it.
				view_ui.hush()
				view_ui.fade(1.,.0)
				if voice:voice.stop()
				await beat
				if dead:return
				fast=false
			else:
				fade(1.,.6)
				await wait(.65)
				if dead:return
			sweep()
			fade(.0,.9)
	if !dead:await finish_scene()

# A leader stands half again as tall as her people so that a player finds her in
# a fight. On the stage nobody needs that: there she is a little taller, no more.
var tall_ones=[]
func level_leaders():
	if !tall_ones.is_empty():return
	for u in g.units:
		if !u.get("hero",false) or !is_instance_valid(u.model) or absf(u.model.scale.x-.46)>.01:continue
		tall_ones.append([u.model,u.model.scale])
		u.model.scale=Vector3.ONE*.335

# The glowing stone over the islet's temple and the song light of the mission 9
# map mean something in play. In a picture they are balls of light in the air.
# The air fog mixes in older frames. Over a cut from day to night that shows as a
# flash of the old light, so for five frames after a cut it keeps none of them.
var air_kept=-1.
var air_wait=0
func clear_air():
	var air=g.sky.environment if g.sky else null
	if air==null:return
	if air_kept<.0:air_kept=air.volumetric_fog_temporal_reprojection_amount
	if fresh_cut:
		air_wait=5
		air.volumetric_fog_temporal_reprojection_amount=.0
	elif air_wait>0:
		air_wait-=1
		if air_wait==0:air.volumetric_fog_temporal_reprojection_amount=air_kept

var loose=[]
func loose_lights():
	if !loose.is_empty():return
	var list=[g.climate.relic] if g.climate else []
	if is_instance_valid(g.board):
		for o in g.board.get_children():
			if o.name in ["SongHaze","SongHeart","SongLight"]:list.append(o)
	for o in list:
		if !is_instance_valid(o) or !o.visible:continue
		loose.append(o)
		o.visible=false

func ending()->bool:
	return !frozen

func finish_scene():
	var cut=fast
	fast=false
	view_ui.hush()
	# The order leaves with the scene; the page or the panel takes over.
	view_ui.duty_life=minf(view_ui.duty_life,view_ui.duty_age+.7)
	view_ui.title_life=minf(view_ui.title_life,view_ui.title_age+.5)
	view_ui.held=.0
	view_ui.hint=.0
	if voice and cut:voice.stop()
	if ending():
		if cut:
			view_ui.fade(1.,.0)
			view_ui.fade(.0,.7)
			# Let the final picture settle before the lid opens.
			for a in actors:a.snap_pose()
		view_ui.bars_goal=.0
		playing=false
		holding=true
		g.hud.visible=!g.photo
		if g.pointer:g.pointer.visible=true
		var call0=done
		done=Callable()
		if call0.is_valid():call0.call()
		return
	# Back to the exact battle, through one short blink. No army, prop or
	# weather change is ever seen popping into place.
	view_ui.fade(1.,.05 if cut else .45)
	await wait(.06 if cut else .5)
	if dead:return
	var after=done
	var bar=view_ui
	var over=layer
	layer=null
	close()
	bar.c=self
	bar.shade=1.
	bar.fade(.0,.55)
	bar.bars_goal=.0
	bar.words=""
	bar.title=""
	outro=bar
	outro_layer=over
	if after.is_valid():after.call()

var outro
var outro_layer

func skip():
	if playing and !fast:
		fast=true
		skipping=.0
		beat.emit()

func let_go(s,secs:float):
	if !is_instance_valid(s):return
	if !s.playing or !g.is_inside_tree():
		s.queue_free()
		return
	var tw=g.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(s,"volume_linear",.0,secs)
	tw.tween_callback(s.queue_free)

# A stone does not start talking the moment a scene has ended.
var closed_at=-99.

func close():
	if playing or holding:closed_at=g.elapsed
	if stage==null and layer==null:
		playing=false
		holding=false
		dead=true
		return
	var was=frozen
	dead=true
	playing=false
	holding=false
	fast=true
	beat.emit()
	restore_air()
	Way.close(self)
	Ground.back(self)
	for u in tall_ones:
		if is_instance_valid(u[0]):u[0].scale=u[1]
	tall_ones=[]
	if air_kept>=.0 and g.sky and g.sky.environment:g.sky.environment.volumetric_fog_temporal_reprojection_amount=air_kept
	for o in loose:
		if is_instance_valid(o):o.visible=true
	loose=[]
	for u in hidden_units:
		if is_instance_valid(u[0]):u[0].visible=u[1]
	hidden_units=[]
	if is_instance_valid(w):
		for o in hidden_props:
			o.erase("staged")
			w.position_prop(o)
		if is_instance_valid(w.groves):
			for o in hidden_brush:
				o.erase("staged")
				w.groves.seat(o)
	hidden_props=[]
	hidden_brush=[]
	for f in fires:
		if f.view and is_instance_valid(f.view.node):f.view.node.queue_free()
	if is_instance_valid(stage):stage.queue_free()
	if is_instance_valid(layer):layer.queue_free()
	stage=null
	layer=null
	# The music leaves in one breath, it is never cut off in the middle of a note.
	for s in streams:let_go(s,.7)
	let_go(voice,.08)
	for s in [song,song_old]:let_go(s,1.6)
	streams=[]
	last_cue={}
	place_name=""
	place_player=null
	place_goal=.0
	voice=null
	song=null
	song_old=null
	actors=[]
	boats=[]
	fires=[]
	swarms=[]
	lamps=[]
	glows=[]
	pool=[]
	paints={}
	libs={}
	poses={}
	roles={}
	done=Callable()
	g.mixbus.scene_music=1.
	g.mixbus.scene_world=1.
	g.mixbus.scene_hold=false
	if g.pointer:g.pointer.visible=true
	if was and is_instance_valid(g.board):
		g.board.process_mode=Node.PROCESS_MODE_DISABLED if g.state=="pause" else Node.PROCESS_MODE_INHERIT
		for tw in paused_tweens:
			if tw.is_valid():tw.play()
	g.hud.visible=!g.photo
	paused_tweens=[]
	fast=false

func open_stage():
	stage=Node3D.new()
	stage.name="StoryStage"
	stage.process_mode=Node.PROCESS_MODE_ALWAYS
	g.board.add_child(stage)
	if is_instance_valid(outro_layer):outro_layer.queue_free()
	outro=null
	layer=CanvasLayer.new()
	layer.name="StoryLayer"
	layer.layer=6
	g.add_child(layer)
	# A result card is drawn by the ordinary HUD, above the dissolves of an
	# ending but below its own bars, which are gone by then.
	view_ui=View.new(self)
	layer.add_child(view_ui)
	view_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view_ui.bars_goal=1.
	view_ui.hint=4.5
	voice=AudioStreamPlayer.new()
	g.add_child(voice)
	kept={"state":g.climate.state,"dusk":g.climate.dusk,"erupt":g.climate.erupt,"spring":g.climate.spring,
		"flash":g.climate.flash,"haze":g.climate.haze,"rng":g.climate.rng.state,"centre":g.centre,"distance":g.distance,"yaw":g.yaw,
		"exposure":g.sky.environment.tonemap_exposure,"fov":g.cam.fov,"near":g.cam.near,"focus":g.focus,"cam":g.cam.transform}
	var s=g.climate.state
	mood=[s.x,s.y,s.z,s.w,g.climate.dusk,g.climate.erupt,g.climate.spring]
	mood_a=mood.duplicate()
	mood_b=mood.duplicate()
	mood_secs=.0
	expose=kept.exposure
	expose_a=expose
	expose_b=expose
	hand_now=.35
	hand_goal=.35
	drift=.0
	focus_to=null
	focus_secs=.0
	blur=.05
	blur_from=.05
	blur_to=.05
	# Begin exactly where the player's own camera is.
	var up=w.up(g.centre)
	var pivot=w.spot(g.centre,.246)
	var line=g.cam.position-pivot
	view={"p":g.centre,"base":maxf(.0,w.altitude(g.centre)),"h":.246,"yaw":g.yaw,
		"pitch":rad_to_deg(asin(clampf(line.normalized().dot(up),-1.,1.))),"d":line.length(),"fov":g.cam.fov,"roll":.0,"side":.0,"rise":.0}
	move={}
	way_next=.0
	sky_at=Vector3.ZERO
	Way.open(self)
	hero_mm=light_pool(HERO_LIMIT)
	hero_red=null
	fill_now=1.
	fill_goal=1.
	filler=OmniLight3D.new()
	filler.omni_attenuation=.35
	filler.light_specular=.0
	filler.shadow_enabled=false
	stage.add_child(filler)
	for i in LIGHTS:
		var lamp0=OmniLight3D.new()
		lamp0.light_color=Color("ffab52")
		lamp0.omni_range=3.1
		lamp0.omni_attenuation=1.25
		lamp0.light_specular=.25
		lamp0.shadow_enabled=false
		lamp0.visible=false
		stage.add_child(lamp0)
		pool.append(lamp0)

# People are never black cut-outs: a soft light travels beside the lens.
# c.fill(0) switches it off for a true silhouette.
var filler
var fill_now=1.
var fill_goal=1.
func fill(amount:float=1.):
	fill_goal=amount

func restore_air():
	if kept.is_empty() or !is_instance_valid(g.climate):return
	var cl=g.climate
	cl.scene_mood=null
	g.sky.environment.tonemap_exposure=kept.exposure
	g.cam.fov=kept.fov
	g.cam.near=kept.near
	var attr=g.cam.attributes
	if attr is CameraAttributesPractical:attr.dof_blur_far_enabled=false
	_clean_lens(g.cam,null)
	if !frozen:
		kept={}
		return
	cl.state=kept.state
	cl.dusk=kept.dusk
	cl.erupt=kept.erupt
	cl.spring=kept.spring
	cl.flash=kept.flash
	cl.haze=kept.haze
	cl.rng.state=kept.rng
	g.centre=kept.centre
	g.distance=kept.distance
	g.yaw=kept.yaw
	g.focus=kept.focus
	cl.update(.0,true)
	# After an opening the battle has not had a moment of its own yet: what was
	# kept is the bare board, and its season would come up before the viewer's
	# eyes. The hour of the mission is there while the picture is still black.
	if g.elapsed>.0:
		cl.state=kept.state
		cl.dusk=kept.dusk
	w.sea_mat.set_shader_parameter("clock",w.phase)
	g.camera_step(.0)
	kept={}

# Between two chained scenes the first cast leaves behind the curtain.
func sweep():
	Ground.back(self)
	for a in actors:
		a.token+=1
		a.moving=false
		a.node.queue_free()
	for b in boats:b.node.queue_free()
	for f in fires:
		if f.view:f.view.node.queue_free()
	for s in swarms:
		for n in s.nodes:n.queue_free()
	actors=[]
	boats=[]
	fires=[]
	swarms=[]
	lamps=[]

func event(e)->bool:
	if !playing:return false
	if e is InputEventKey:
		if e.keycode in [KEY_F3,KEY_F10,KEY_F11,KEY_M]:return false
		if e.pressed and !e.echo and e.keycode==KEY_ESCAPE:skip()
		elif e.keycode==KEY_SPACE:
			skipping=maxf(skipping,.001) if e.pressed else .0
			view_ui.hint=maxf(view_ui.hint,2.4)
		elif asking and e.pressed and e.keycode in [KEY_ENTER,KEY_KP_ENTER]:clicked=true
		elif e.pressed:view_ui.hint=maxf(view_ui.hint,2.4)
	elif e is InputEventMouseButton and e.pressed:
		if asking and e.button_index==MOUSE_BUTTON_LEFT:clicked=true
		else:view_ui.hint=maxf(view_ui.hint,2.4)
	return true

# --- clock ------------------------------------------------------------------

# One long frame (a shader met for the first time, a slow disk) holds the
# picture, it never skips a piece of the scene: story time moves at most a
# tenth of a second a frame. Scenes read c.lapse, not the engine's delta.
var lapse=.0
func step(dt:float):
	dt=minf(dt,.1)
	lapse=dt
	if outro:
		if is_instance_valid(outro):
			outro.step(dt)
			if outro.shade<=.0 and outro.bars<=.0:
				outro_layer.queue_free()
				outro=null
		else:outro=null
	if !on_stage() or dead:return
	if delay>.0 and !fast:
		delay-=dt
		view_ui.step(dt)
		g.camera_step(dt)
		beat.emit()
		return
	t+=dt
	# An opening starts while the board is still being laid: whatever shows
	# the panel after us, the picture keeps the whole screen.
	if playing and g.hud.visible:g.hud.visible=false
	if skipping>.0:
		skipping+=dt
		if skipping>=HOLD_TO_SKIP:skip()
	view_ui.held=skipping/HOLD_TO_SKIP
	# Behind the result card nobody freezes in mid-step: whoever is on the way
	# arrives, sits up or lies down, and then stands.
	if on_stage():beat.emit()
	if dead or !on_stage():return
	for b in boats:b.step(dt)
	for a in actors:a.step(dt)
	# The lens moves first: fires and weather are drawn for where it stands now.
	# The other way round every cut opened with one frame without its fires.
	lens(dt)
	air(dt)
	burn(dt)
	audio(dt)
	view_ui.step(dt)

func wait(secs:float):
	var end=t+secs
	while t<end:
		if dead:return
		if fast:
			t=end
			return
		await beat

# The player's own hand in a scene: true when they click (or press Enter)
# within the limit, false when it passes. The mouse is free while waiting.
var clicked=false
var asking=false
func click(limit:float=8.)->bool:
	if dead or fast:return false
	clicked=false
	asking=true
	if g.pointer:g.pointer.visible=true
	var end=t+limit
	while t<end and !fast and !dead and !clicked:await beat
	asking=false
	if playing and g.pointer:g.pointer.visible=false
	return clicked

func until(test:Callable,limit:float=30.):
	var end=t+limit
	while t<end and !fast and !dead and !test.call():await beat

# --- camera -----------------------------------------------------------------

func resolve(shot:Dictionary)->Dictionary:
	var row=BASE.duplicate()
	row.merge(shot,true)
	var at=row.get("p",g.centre)
	if at is Dictionary:at=point_of(at)
	if at is Object:
		row.p=at.p
		row.base=at.node.position.length()-w.R
	elif at is Vector3:
		row.p=w.coords(at)
		row.base=at.length()-w.R
	elif !row.has("base") or shot.has("_live"):
		row.p=at
		row.base=maxf(.0,w.altitude(at))
	return row

func blend(a:Dictionary,b:Dictionary,k:float)->Dictionary:
	var row={}
	var delta:Vector2=b.p-a.p
	delta.x=wrapf(delta.x,-w.span*.5,w.span*.5)
	row.p=a.p+delta*k
	for key in ["base","h","pitch","fov","roll","side","rise"]:row[key]=lerpf(a[key],b[key],k)
	row.near=a.get("near",false) or b.get("near",false)
	row.yaw=lerpf(a.yaw,b.yaw,k)
	row.d=exp(lerpf(log(maxf(.05,a.d)),log(maxf(.05,b.d)),k))
	return row

# No curve comes to a full stop: a lens that rests at both ends looks fixed.
static func eased(kind,k:float)->float:
	k=clampf(k,.0,1.)
	return lerpf(k,curve(kind,k),.62)

static func curve(kind,k:float)->float:
	k=clampf(k,.0,1.)
	match kind:
		"linear":return k
		"in":return k*k*(1.6-.6*k)
		"out":return 1.-(1.-k)*(1.-k)*(1.6-.6*(1.-k))
		"soft":return k*k*k*(k*(k*6.-15.)+10.)
	return k*k*(3.-2.*k)

func inherit(from,to)->Dictionary:
	var row=from.duplicate()
	if to.has("p"):row.erase("base")
	row.merge(to,true)
	return row

func cam(from,to,secs:float=4.,ease:String="inout"):
	if dead:return
	var a=view.duplicate() if from==null else inherit(view_keys(),from)
	var b=inherit(a,to)
	if !to.has("p") and (from==null or !from.has("p")) and !move.is_empty() and (move.b.p is Object or move.b.p is Dictionary):b.p=move.b.p
	# The short way round, unless the scene spells out a longer orbit.
	# (Two finished shots, from one eye to another, never mean the long way: that
	# swung the lens once round the losing fire when north lay between the two.)
	if from==null or !from.has("yaw") or !to.has("yaw") or from.get("p") is Vector3 and to.get("p") is Vector3:
		var ay=a.get("yaw",.0)
		b.yaw=ay+angle_difference(ay,b.get("yaw",.0))
	# The lens never stands still. A move too small to be seen gets a
	# slow arc and a step back of its own, on the side it was already going to.
	enliven(a,b,secs)
	move={"a":a,"b":b,"t0":t,"secs":secs,"ease":ease}
	if from!=null:
		fresh_cut=true
		var first=resolve(a)
		pull=pull_for(first)
		open_sight(first,resolve(b))
		# Who is handed a lantern on a cut has been holding it all along.
		for row in lamps:
			if row.get("made",-1.)!=t:continue
			if !row.has("who"):
				# So has one that stands or hangs, unless the scene gave it a strength of its own.
				if row.power<=.0:row.power=row.goal
				continue
			row.power=row.goal
			if row.who.layers.has("hold"):row.who.layers.hold.w=row.who.layers.hold.goal
	Way.plan(self,resolve(a),resolve(b),from!=null)
	drift=.0
	await wait(secs)

# How far a move goes, in degrees of view: turning, climbing, and coming or going
# as one would see it. LIVELY of them every second is what an eye calls moving.
const LIVELY=1.7
static func travel(a:Dictionary,b:Dictionary)->float:
	var s=absf(b.yaw-a.yaw)*57.3*cos(deg_to_rad(clampf(a.pitch,.0,80.)))+absf(b.pitch-a.pitch)
	s+=absf(log(maxf(.05,b.d)/maxf(.05,a.d)))*42.
	return s

func enliven(a:Dictionary,b:Dictionary,secs:float):
	var x=resolve(a)
	var y=resolve(b)
	var gone=travel(x,y)+y.p.distance_to(x.p)/maxf(1.,x.d)*50.
	var want=LIVELY*clampf(secs,1.,14.)
	if gone>=want:return
	var more=want-gone
	var way=signf(y.yaw-x.yaw) if absf(y.yaw-x.yaw)>.002 else (1. if int(t*7.)%2 else -1.)
	b.yaw=b.get("yaw",x.yaw)+way*deg_to_rad(more*.62)
	b.d=b.get("d",x.d)*exp(more*.38/42.*(1. if y.d>=x.d*.98 else -1.))

func eye_of(shot:Dictionary)->Vector3:
	var up:Vector3=w.up(shot.p)
	var b:Basis=w.frame(shot.p).rotated(up,shot.yaw)
	var a=deg_to_rad(shot.pitch)
	return up*(w.R+shot.base+shot.h)+(b.y*sin(a)+b.z*cos(a))*(shot.d+pull)+up*minf(.5,pull*.07)

# --- How near the lens may come ----------------------------------------------
# No close-ups. The bodies are made to be seen
# from a hill. A grown man standing never fills more than FILL of the picture
# between the bars, and even an empty picture is at least VISTA high: the lens steps
# back on its own line. Nothing a scene says can switch this off, "near" no longer
# means anything.
const FILL=.15
const VISTA=3.4
const BARS=.744
const TALL=.56 # a man, .299 of his model
var pull=.0
var pull_goal=.0
var climb=.0
var climb_goal=.0
var pull_rate=.0
var climb_rate=.0
var fresh_cut=false
var next_look=.0
var near_edge=.0
var far_edge=.0
func room(fov:float,height:float,fill:float)->float:
	return height/(2.*tan(deg_to_rad(fov)*.5)*BARS*fill)

func pull_for(shot:Dictionary)->float:
	var up:Vector3=w.up(shot.p)
	var b:Basis=w.frame(shot.p).rotated(up,shot.yaw)
	var a=deg_to_rad(shot.pitch)
	var back:Vector3=b.y*sin(a)+b.z*cos(a)
	var target:Vector3=up*(w.R+shot.base+shot.h)
	var tall=tan(deg_to_rad(shot.fov)*.5)
	var ratio=1.78
	if g.cam.get_viewport():
		var dims=g.cam.get_viewport().get_visible_rect().size
		ratio=dims.x/maxf(1.,dims.y)
	var side0:Vector3=up.cross(back).normalized()
	var lift0:Vector3=back.cross(side0)
	var fill=FILL
	# Even without anybody there a picture is at least this high.
	var need=maxf(.0,room(shot.fov,VISTA,1.)-shot.d)
	for turn in 3:
		var eye=target+back*(shot.d+need)
		var more=.0
		for who in actors:
			if who.hidden or !is_instance_valid(who.node) or who.node.position==Vector3.ZERO:continue
			var own_size=who.size/.299
			var v:Vector3=who.node.position+who.node.position.normalized()*.3*own_size-eye
			var deep=-v.dot(back)
			if deep<-need or absf(v.dot(lift0))>tall*maxf(deep,.0)+.25:continue
			# Who is about to walk into the picture counts a little already, so the
			# lens is on its way before they arrive and never jumps.
			var edge=tall*ratio*maxf(deep,.0)+.12
			var counts=1.-smoothstep(edge,edge*1.35+.5,absf(v.dot(side0)))
			if counts<=.0:continue
			more=maxf(more,(room(shot.fov,TALL*maxf(.80,own_size),fill)-deep)*counts)
		if more<=.01:break
		need+=more
	return minf(need,26.)

# From one value to another without a jerk at either end: x where it is, y how fast
# it goes. secs is about how long the way takes.
static func glide(now:float,rate:float,goal:float,secs:float,most:float,dt:float)->Vector2:
	var steps=maxi(1,ceili(dt/.02))
	var d=dt/steps
	var k=2./secs
	for i in steps:
		rate+=(k*k*(goal-now)-2.*k*rate)*d
		rate=clampf(rate,-most,most)
		now+=rate*d
	return Vector2(now,rate)

# Farther back the ground, a house or a hillside can be in the way: climb until
# the line to the subject is free.
func climb_for(eye:Vector3,target:Vector3)->float:
	var up=eye.normalized()
	# The two people nearest the middle of the picture are seen down to their knees.
	var knees=[]
	var ahead=(target-eye).normalized()
	for who in actors:
		if who.hidden or who.boat!=null or !is_instance_valid(who.node):continue
		var q:Vector3=who.spot(.16)
		var aside=(q-eye).normalized().dot(ahead)
		if aside>.86:knees.append([aside,q])
	knees.sort_custom(func(a,b):return a[0]>b[0])
	knees=knees.slice(0,2)
	for i in 14:
		var from=eye+up*i*.16
		var free=true
		for k in range(0,12):
			var q=from.lerp(target,k/13.)
			var at=w.coords(q)
			var high=q.length()-w.R-w.altitude(at)
			if high<(.16 if k<8 else .02):
				free=false
				break
			if k>8 or high>1.9:continue
			for o in w.occupied:
				if o[1]>.5 and o[0].distance_squared_to(at)<o[1]*o[1]*.8:
					free=false
					break
			if !free:break
		if free and i<8:
			for row in knees:
				for k in range(2,11):
					var q=from.lerp(row[1],k/11.)
					if q.length()-w.R-w.altitude(w.coords(q))<.03:
						free=false
						break
				if !free:break
		if free:return i*.16
	return .0

# Nobody is cut off at the knees by the lower bar: the lens bows a little, as far
# as the heads at the top allow. Who is nearly out of the picture may leave it.
var dip=.0
var dip_rate=.0
func dip_for(eye:Vector3,basis0:Basis,tall:float,ratio:float)->float:
	var need=.0
	var top=-1.
	for who in actors:
		if who.hidden or who.boat!=null or !is_instance_valid(who.node):continue
		var feet:Vector3=basis0.transposed()*(who.spot(-.01)-eye)
		var head:Vector3=basis0.transposed()*(who.spot(.6)-eye)
		if feet.z>-.4 or head.z>-.4 or absf(feet.x)>-feet.z*tall*ratio*.97:continue
		var y0=feet.y/(-feet.z*tall)
		var y1=head.y/(-head.z*tall)
		if y1<-BARS:continue
		top=maxf(top,y1)
		var short=-BARS+.06-y0
		if short>.0:need=maxf(need,short*(1.-smoothstep(.48,.66,short)))
	return clampf(need,.0,maxf(.0,BARS-.05-top))

# The nearest and the farthest person in the picture stay sharp.
func sharp_edges(eye:Vector3,basis0:Basis,fov:float,ratio:float)->Array:
	var near=INF
	var far=.0
	var tall=tan(deg_to_rad(fov)*.5)
	for who in actors:
		if who.hidden or !is_instance_valid(who.node):continue
		var v:Vector3=basis0.transposed()*(who.spot(.3)-eye)
		if v.z>-.3 or absf(v.x)>-v.z*tall*ratio or absf(v.y)>-v.z*tall:continue
		near=minf(near,-v.z)
		far=maxf(far,-v.z)
	return [near,far]

# On a cut, extras who would stand with their back in the lens step out of
# the picture until the next cut. The one the shot is about never does.
var stepped_out=[]
func open_sight(a:Dictionary,b:Dictionary):
	for who in stepped_out:
		if is_instance_valid(who.node) and who.hidden:who.set_visible(true)
	stepped_out=[]
	for k in [.0,.35,.7,1.]:
		var shot=blend(a,b,k)
		var eye=eye_of(shot)
		var aim:Vector3=w.up(shot.p)*(w.R+shot.base+shot.h)
		var line=aim-eye
		var long=line.length()
		line/=maxf(.01,long)
		for who in actors:
			if who.hidden or who.star or who.boat!=null or who.p.distance_to(shot.p)<.62:continue
			var to=who.spot(.4)-eye
			var deep=to.dot(line)
			if deep<-.3 or deep>long-.45:continue
			var off=(to-line*deep).length()
			if off<.3+.06*deep or deep<1.5 and off<.62+.3*maxf(.0,deep):
				who.set_visible(false)
				stepped_out.append(who)

func view_keys()->Dictionary:
	var row=view.duplicate()
	row.side=.0
	row.rise=.0
	row.roll=.0
	row.near=false
	return row

func cut(shot:Dictionary):
	cam(shot,{},.0)

func orbit(p,yaw0:float,yaw1:float,secs:float,extra:Dictionary={}):
	var a=extra.duplicate()
	a.p=p
	a.yaw=yaw0
	await cam(a,{"yaw":yaw1},secs,extra.get("ease","inout"))

func crane(p,pitch0:float,pitch1:float,secs:float,extra:Dictionary={}):
	var a=extra.duplicate()
	a.p=p
	a.pitch=pitch0
	await cam(a,{"pitch":pitch1,"d":extra.get("to_d",extra.get("d",view.d)),"h":extra.get("to_h",extra.get("h",view.h))},secs,extra.get("ease","inout"))

func hand(amount:float):
	hand_goal=amount

func focus(target=null,secs:float=1.2,amount:float=-1.):
	focus_to=target
	focus_from=focus_depth
	focus_t0=t
	focus_secs=secs
	blur_from=blur
	if amount>=.0:blur_to=amount

func point_of(target,h:float=.44):
	if target==null:return null
	if target is Vector3:return target
	if target is Vector2:return w.spot(target,h)
	if target is Dictionary:return target.get("now",target.get("at"))
	if target is Object and is_instance_valid(target.node):return target.spot(h)
	return null

func behind(dir:Vector2)->float:
	return atan2(-dir.x,-dir.y)

func front(actor,side:float=.0)->float:
	return actor.yaw+side if is_nan(actor.goal_yaw) else actor.goal_yaw+side

func dir_yaw(dir:Vector2)->float:
	return atan2(dir.x,dir.y)

func lens(dt:float):
	if !move.is_empty():
		var k=1. if move.secs<=.0 else eased(move.ease,(t-move.t0)/move.secs)
		view=blend(resolve(move.a),resolve(move.b),k)
		# A line that is still being spoken after the move has ended: glide on.
		var late=t-move.t0-move.secs
		if late>.0 and !holding:
			var g0=late*late/(late+1.6)
			var way=signf(move.b.yaw-move.a.yaw) if absf(move.b.yaw-move.a.yaw)>.002 else 1.
			view.yaw+=way*deg_to_rad(LIVELY*.7*g0)
			view.d*=exp(minf(g0,14.)*.006)
	if holding:
		# The world keeps breathing behind the story card.
		drift+=dt*smoothstep(-.004,.05,drift)*.02
		view.yaw+=.45*sin(drift/.45)
	var up:Vector3=w.up(view.p)
	var b:Basis=w.frame(view.p).rotated(up,view.yaw)
	var a=deg_to_rad(view.pitch)
	var target:Vector3=up*(w.R+view.base+view.h)
	pull_goal=pull_for(view)
	if fresh_cut:
		pull=pull_goal
		pull_rate=.0
	else:
		var out0=glide(pull,pull_rate,pull_goal,.95 if pull_goal>pull else 2.4,2.6,dt)
		pull=out0.x
		pull_rate=out0.y
	var far0:float=view.d+pull
	var eye:Vector3=target+(b.y*sin(a)+b.z*cos(a))*far0
	# Every step back is also a small step up.
	eye+=up*minf(.5,pull*.07)
	if fresh_cut or t>=next_look:
		next_look=t+.12
		climb_goal=climb_for(eye,target)
	if fresh_cut:
		climb=climb_goal
		climb_rate=.0
	else:
		var out1=glide(climb,climb_rate,climb_goal,1.2,.9,dt)
		climb=out1.x
		climb_rate=out1.y
	eye+=up*climb
	var floor0:float=w.R+maxf(.0,w.altitude(w.coords(eye)))+.24
	var gap:float=floor0-eye.length()
	var push:float=.5*(gap+sqrt(gap*gap+.012))
	eye=eye.normalized()*(eye.length()+push)
	hand_now=lerpf(hand_now,hand_goal,1.-exp(-dt*1.6))
	var cam0:Camera3D=g.cam
	cam0.near=.06
	cam0.fov=view.fov
	cam0.position=eye
	cam0.look_at(target,up)
	var dims=cam0.get_viewport().get_visible_rect().size
	var tall=tan(deg_to_rad(view.fov)*.5)
	if view.side!=.0:cam0.rotate_object_local(Vector3.UP,atan(view.side*dims.x/maxf(1.,dims.y)*tall))
	if view.rise!=.0:cam0.rotate_object_local(Vector3.RIGHT,-atan(view.rise*tall))
	var dip_goal=dip_for(eye,cam0.basis,tall,dims.x/maxf(1.,dims.y))
	if fresh_cut:
		dip=dip_goal
		dip_rate=.0
	else:
		var out2=glide(dip,dip_rate,dip_goal,1.6,.22,dt)
		dip=out2.x
		dip_rate=out2.y
	if dip>.0005:cam0.rotate_object_local(Vector3.RIGHT,-atan(dip*tall))
	var sway=hand_now*.0052*(view.fov/34.)
	cam0.rotate_object_local(Vector3.UP,sway*(sin(t*.71)+.6*sin(t*1.63+1.3)+.22*sin(t*3.7)))
	cam0.rotate_object_local(Vector3.RIGHT,sway*(.8*sin(t*.93+2.1)+.5*sin(t*1.9)+.2*sin(t*4.3+.6)))
	cam0.rotate_object_local(Vector3.BACK,deg_to_rad(view.roll)+sway*.5*sin(t*.57+.8))
	var fk=1. if focus_secs<=.0 else smoothstep(.0,1.,(t-focus_t0)/focus_secs)
	var spot=point_of(focus_to) if focus_to!=null else target
	if spot==null:spot=target
	var depth=maxf(.4,(spot-eye).dot(-cam0.basis.z))
	focus_depth=lerpf(focus_from,depth,fk) if fk<1. else depth
	blur=lerpf(blur_from,blur_to,fk)
	var edges=sharp_edges(eye,cam0.basis,view.fov,dims.x/maxf(1.,dims.y))
	# Miniature lens: a sharp band around the subject and everybody beside it, what
	# stands close to the glass and what lies far behind goes soft. A scene asks for
	# more of it with a larger blur.
	var deep_blur=clampf(blur/.06,.0,1.)
	var close0=focus_depth*.80
	var away0=focus_depth*lerpf(1.9,1.3,deep_blur)+.35
	if edges[0]>.9:close0=minf(close0,edges[0]-.12)
	if edges[1]<focus_depth*2.:away0=maxf(away0,edges[1]+.25)
	var ease=1. if fresh_cut else 1.-exp(-dt*3.)
	near_edge=lerpf(near_edge,close0,ease)
	far_edge=lerpf(far_edge,away0,ease)
	var attr=cam0.attributes
	if attr is CameraAttributesPractical:
		var soft=g.settings.video.quality!="Low"
		attr.dof_blur_far_enabled=soft
		attr.dof_blur_near_enabled=soft
		_clean_lens(cam0,g.lens_guard if soft else null)
		if soft:
			attr.dof_blur_amount=lerpf(.085,.135,deep_blur)
			attr.dof_blur_far_distance=far_edge
			attr.dof_blur_far_transition=far_edge*lerpf(1.8,1.2,deep_blur)+1.
			attr.dof_blur_near_distance=maxf(.1,near_edge)
			attr.dof_blur_near_transition=maxf(.1,near_edge*.27)
	Way.sky(self,fresh_cut)
	clear_air()
	fresh_cut=false
	fill_now=lerpf(fill_now,fill_goal,1.-exp(-dt*1.5))
	var warm=clampf(mood[4]*.8+.25,.0,1.)*(1.-mood[0]*.75)
	filler.light_color=Color(.62,.74,1.).lerp(Color(1.,.84,.66),warm)
	filler.omni_range=minf(26.,far0*1.9+2.5)
	filler.light_energy=fill_now*lerpf(.62,.22,mood[0])*(1.-smoothstep(11.,22.,far0))
	filler.position=target+(eye-target)*.82+cam0.basis.x*far0*.34+cam0.basis.y*far0*.24
	g.centre=view.p
	g.distance=maxf(1.,far0)
	g.yaw=view.yaw
	g.sky.environment.sky.sky_material.set_shader_parameter("origin",cam0.position)
	if g.sight:
		g.sight.last=view.p
		g.sight.previous_distance=far0
		Way.watch(self,dt,far0)

# The side of a place from which nothing stands between lens and subject.
func open_yaw(p,want:float=.0,d:float=6.,pitch:float=12.)->float:
	var at:Vector2=p.p if p is Object else p
	var best=INF
	var picked=want
	for k in 15:
		var turn=(k+1)/2*.24*(1. if k%2 else -1.)
		var yaw=want+turn
		var dir=Vector2(sin(yaw),cos(yaw))
		var cost=absf(turn)*.5
		var base0=w.altitude(at)+.4
		for i in range(1,9):
			var q=at+dir*d*cos(deg_to_rad(pitch))*i/8.
			var ray=base0+d*sin(deg_to_rad(pitch))*i/8.
			cost+=2.*maxf(.0,w.altitude(q)+.25-ray)
			for block in w.occupied:
				if block[0].distance_squared_to(q)<pow(block[1]+.35,2.) and block[0].distance_squared_to(at)>.3:cost+=.9
			for o in props_near(q,.8):
				if !o.small:cost+=.5
		if cost<best:
			best=cost
			picked=yaw
	return picked

func props_near(p:Vector2,r:float)->Array:
	var out=[]
	if !g.sight:return out
	var cell=Vector2i((p*.25).floor())
	for x in range(-1,2):
		for y in range(-1,2):
			for i in g.sight.cells.get(cell+Vector2i(x,y),[]):
				var o=w.props[i]
				if !o.get("cleared",false) and o.p.distance_squared_to(p)<r*r:out.append(o)
	return out

# --- finding a stage --------------------------------------------------------

# {"p","sea","side","yaw","edge","berth","open"}: sand with the widest water in front of it. yaw is
# the camera behind people who look out to sea.
func shore(near:Vector2,reach:float=34.)->Dictionary:
	var best=-INF
	var out={"p":near,"sea":Vector2(0,-1),"yaw":.0,"open":.0}
	for ring in range(0,int(reach/1.2)):
		for k in 22:
			var p=near+Vector2.from_angle(k*TAU/22.+ring*.37)*(2.+ring*1.2)
			if absf(p.y)>w.latitude_cap-3.:continue
			var h=w.altitude(p)
			if h<.1 or h>.6 or !w.passable(p):continue
			var rough=.0
			for q in [Vector2(1,0),Vector2(0,1),Vector2(-1,0),Vector2(0,-1)]:rough=maxf(rough,absf(w.altitude(p+q*.9)-h))
			if rough>.6:continue
			var room=.0
			for block in w.occupied:
				room=maxf(room,1.-smoothstep(.0,1.6,block[0].distance_to(p)-block[1]))
			for j in 12:
				var dir=Vector2.from_angle(j*TAU/12.)
				if w.altitude(p+dir*2.6)>-.05:continue
				var wide=.0
				for spread in [-.5,-.25,.0,.25,.5]:
					for d in [3.4,5.,7.,9.5,12.,15.]:
						if w.altitude(p+dir.rotated(spread)*d)<-.05:wide+=1.
						else:break
				var land=.0
				for d in [.8,1.6,2.4,3.4]:
					for s in [-.5,.0,.5]:
						var q=p-dir.rotated(s)*d
						var e=w.altitude(q)
						land+=.34 if e>.08 and w.passable(q) else -.8
						# A bluff behind the sand hides the people on it.
						land-=2.4*maxf(.0,absf(e-h)-.1-.04*d)
				# Lanterns belong against the darker north, away from the moon.
				var score=wide*.34+land*.7-ring*.07-rough*3.-room*3.+.3*absf(dir.x)
				if score>best:
					best=score
					out={"p":p,"sea":dir,"yaw":behind(dir),"open":wide/30.}
	# Where a keel first floats, and where wet sand begins.
	out.edge=out.p
	for i in 40:
		out.edge=out.p+out.sea*i*.1
		if w.altitude(out.edge)<.05:break
	out.berth=out.edge
	for i in 40:
		out.berth=out.edge+out.sea*i*.1
		if w.altitude(out.berth)<-.26:break
	out.side=Vector2(-out.sea.y,out.sea.x)
	return out

# A level clearing for n people near a point.
func meadow(near:Vector2,r:float=2.4,reach:float=14.)->Vector2:
	var best=-INF
	var out=near
	for ring in int(reach/.9):
		for k in (1 if ring==0 else 16):
			var p=near+Vector2.from_angle(k*TAU/16.+ring*.4)*ring*.9
			if !w.passable(p):continue
			var h=w.altitude(p)
			var cost=ring*.12
			for j in 10:
				var q=p+Vector2.from_angle(j*TAU/10.)*r*(.55 if j%2 else 1.)
				cost+=absf(w.altitude(q)-h)*1.4
				if !w.passable(q):cost+=.7
			for o in props_near(p,r):cost+=.05 if o.small else .4
			for block in w.occupied:cost+=2.5*(1.-smoothstep(.0,3.2,block[0].distance_to(p)-block[1]-r*.6))
			if -cost>best:
				best=-cost
				out=p
	return out

func clear(p:Vector2,r:float,bushes:bool=true):
	for u in g.units:
		if !is_instance_valid(u.node) or u.p.distance_to(p)>r or !u.node.visible:continue
		hidden_units.append([u.node,true])
		u.node.visible=false
		if is_instance_valid(u.halo) and u.halo is Node3D:
			hidden_units.append([u.halo,u.halo.visible])
			u.halo.visible=false
	if !bushes:return
	# Every prop, not only those that can hide a unit: flowers of build 44 may be
	# waist-high bushes now, and people stood inside them.
	for o in w.props:
		if o.p.distance_squared_to(p)>r*r or o.has("staged") or o.get("cleared",false):continue
		o.staged=true
		hidden_props.append(o)
		o.mm.set_instance_transform(o.id,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*.0001),w.up(o.p)*(w.R-2.)))
	# The undergrowth between the trees is a list of its own, and it is waist-high too.
	if is_instance_valid(w.groves):
		for o in w.groves.brush:
			if o.has("staged") or !o.has("mm") or o.p.distance_squared_to(p)>r*r:continue
			o.staged=true
			hidden_brush.append(o)
			o.mm.set_instance_transform(o.id,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*.0001),w.up(o.p)*(w.R-2.)))

# --- air --------------------------------------------------------------------

func light(kind,secs:float=3.,extra:Dictionary={}):
	if dead:return
	mood_a=mood.duplicate()
	mood_b=(MOODS.get(kind,mood) if kind is String else kind).duplicate()
	var names=["night","dry","frost","rain","sunset","vent","spring"]
	for key in extra:
		if key in names:mood_b[names.find(key)]=extra[key]
	expose_a=expose
	expose_b=extra.get("exposure",EXPOSURE.get(kind,.87) if kind is String else expose)
	mood_t0=t
	mood_secs=secs
	if secs<=.0:
		mood=mood_b.duplicate()
		expose=expose_b
	await wait(secs)

func exposure(value:float,secs:float=1.5):
	light(mood_b.duplicate(),secs,{"exposure":value})

func air(dt:float):
	var k=1. if mood_secs<=.0 else smoothstep(.0,1.,(t-mood_t0)/mood_secs)
	for i in 7:mood[i]=lerpf(mood_a[i],mood_b[i],k)
	expose=lerpf(expose_a,expose_b,k)
	g.sky.environment.tonemap_exposure=expose
	var cl=g.climate
	cl.scene_mood=mood
	cl.state=Vector4(mood[0],mood[1],mood[2],mood[3])
	cl.dusk=mood[4]
	cl.erupt=mood[5]
	cl.spring=mood[6]
	# Pictures may use a later hour. The battle's own clock never moves.
	var kept_time=g.elapsed
	g.elapsed=kept_time+t
	cl.update(dt)
	cl.falling(dt)
	g.elapsed=kept_time
	Way.ground(self)
	w.sea_mat.set_shader_parameter("clock",w.phase+t)
	for m in paints.values():m.set_shader_parameter("climate",cl.state)
	for f in fires:
		g.council.show(f,t)
		seat_fire(f)
		# A dying fire must also look like one, not only shine less.
		var body=maxf(.001,smoothstep(-.04,.5,f.power)) if f.power>.004 else .001
		if body<.999:
			for part in [f.view.fire,f.view.motes,f.view.halo]:part.scale*=body
			f.view.plume.set_instance_shader_parameter("density",.78*body)
		f.view.light.light_energy*=f.power*lerpf(1.1,.62,mood[0])
		Way.burn(self,f,dt)

# --- people -----------------------------------------------------------------

func library(rig:String)->AnimationLibrary:
	if !libs.has(rig):
		var lib=AnimationLibrary.new()
		var stock=preload("res://people.gd").clips(g,rig)
		if stock:
			for key in stock.get_animation_list():lib.add_animation(key,stock.get_animation(key))
		libs[rig]=lib
	return libs[rig]

func cloth(mesh:MeshInstance3D,rig:String,side:int,shade,number:int)->Material:
	if shade is String:shade=Cast.CLOTHS[number%Cast.CLOTHS.size()]
	var key=rig+str(side)+str(shade)
	if !paints.has(key):
		var dye=ShaderMaterial.new()
		dye.shader=preload("res://team.gdshader")
		dye.set_shader_parameter("red",side==1)
		dye.set_shader_parameter("dye",mesh.get_active_material(0).albedo_texture)
		if shade is Color:dye.set_shader_parameter("banner",Vector3(shade.r,shade.g,shade.b))
		paints[key]=dye
	return paints[key]

func cast_role(name0:String,row:Dictionary):
	roles[name0]=row

func actor(role:String,team:int,p:Vector2,extra:Dictionary={}):
	var row=roles.get(role,Cast.ROLES.get(role,Cast.ROLES.person)).duplicate()
	for key in ["cloth","size","stoop","pace","kit"]:
		if extra.has(key):row[key]=extra[key]
	p=Ground.foothold(w,p)
	var a=Cast.new(self,role,team,p,row,actors.size())
	actors.append(a)
	if extra.has("yaw"):a.yaw=extra.yaw
	if extra.has("face"):face(a,extra.face,true)
	if extra.has("pose"):
		a.set_pose(extra.pose,.0)
		a.snap_pose()
	if extra.get("lantern",false):give(a)
	a.place()
	return a

func dismiss(a,secs:float=.0):
	if secs>.0:await wait(secs)
	if a in actors:
		a.token+=1
		a.moving=false
		drop_lamp(a)
		a.node.queue_free()
		actors.erase(a)

func pose(a,kind:String,secs:float=.7,weight:float=1.):
	if kind=="cheer" and a is Array and a.size()>=5:effect("crowd_joy",a[a.size()/2],.62,6.)
	for who in (a if a is Array else [a]):who.set_pose(kind,secs*(1. if !(a is Array) else rng.randf_range(.75,1.5)),weight)

func also(a,kind:String,secs:float=.7,weight:float=1.):
	for who in (a if a is Array else [a]):who.add_pose(kind,secs,weight)

func heading(a,target)->float:
	var dir=target
	if target is Object:dir=target.p-a.p
	elif target is Vector2 and target.length()>1.01:dir=target-a.p
	elif target is Vector3:dir=w.coords(target)-a.p
	if dir.length_squared()<.0001:return a.yaw
	return atan2(dir.x,dir.y)

# target: an actor, a map point, or a unit direction such as bay.sea
func face(a,target,now:bool=false):
	for who in (a if a is Array else [a]):
		if target is Object and who==target:continue
		var yaw=heading(who,target)
		if now or fast:
			who.yaw=yaw
			who.goal_yaw=NAN
		else:who.goal_yaw=yaw

func look(a,target=null):
	for who in (a if a is Array else [a]):
		if target==null:who.watch=.0
		else:
			who.watch=1.
			who.gaze=target

# on: only a corner of a longer way. Nobody stops at a corner.
func walk(a,p:Vector2,run:bool=false,speed:float=.0,on:bool=false):
	if dead:return
	p=Ground.foothold(w,p)
	a.token+=1
	var mine=a.token
	a.boat=null
	a.lift=.0
	var scale0=a.size/.299 if a.role!="navigator" else 1.05
	# No two people go at the same speed, so their steps never fall together.
	var pace=(1.12 if run else .47)*a.pace*sqrt(scale0)*(1.+.075*sin(a.serial*2.4)) if speed<=.0 else speed
	a.moving=true
	# First up, then off: nobody slides away on their knees.
	while a.rising() and !dead and !fast and a.token==mine:await beat
	if dead or a.token!=mine:return
	# Short legs in a hurry run, they don't walk like a wound-up toy.
	run=run or a.hurries(pace)
	var now=.0
	if a.going_at>=.0 and t-a.going_at<.12:now=a.going
	a.going_at=-1.
	# Not a lambda: that keeps the speed of its first moment, and nobody ever ran.
	a.go(a.step_kind(now) if run else "stroll")
	a.anim.speed_scale=a.tempo(now,a.clip=="Running")
	while !dead and a.token==mine:
		if fast:
			a.yaw=heading(a,p) if a.p.distance_to(p)>.05 else a.yaw
			a.p=p
			break
		var d:Vector2=p-a.p
		var left=d.length()
		if left<(.09 if on else .012):break
		var dt=lapse
		# Ease out of the first step and into the last.
		now=move_toward(now,pace*clampf(left/.24,.85 if on else .3,1.),dt*2.4)
		# A run ends in a few steps, not in a run on the spot.
		a.go(a.step_kind(now) if run else "stroll")
		a.anim.speed_scale=a.tempo(now,a.clip=="Running")
		if left>.06:a.goal_yaw=atan2(d.x,d.y)
		a.p=a.p.move_toward(p,now*dt)
		await beat
	if a.token==mine:
		if on and !dead and !fast:
			a.going=now
			a.going_at=t
			return
		a.moving=false
		a.anim.speed_scale=1.
		a.go("idle")

func follow(a,points:Array,run:bool=false):
	for i in points.size():
		if dead:return
		await walk(a,points[i],run,.0,i<points.size()-1)

func walk_all(pairs:Array,run:bool=false):
	for pair in pairs:walk(pair[0],pair[1],run)
	await until(func():return pairs.all(func(q):return !q[0].moving),40.)

func ring(n:int,p:Vector2,r:float,a0:float=.0,a1:float=TAU)->Array:
	var out=[]
	for i in n:
		var a=lerpf(a0,a1,(i+.5)/n)
		out.append(p+Vector2.from_angle(a)*r*rng.randf_range(.94,1.08))
	return out

func gather(list:Array,p:Vector2,r:float,run:bool=false,a0:float=.0,a1:float=TAU):
	var marks=ring(list.size(),p,r,a0,a1)
	var pairs=[]
	# Everyone takes the free place nearest to them, so paths never cross.
	for who in list:
		var best=INF
		var pick=0
		for i in marks.size():
			var d=marks[i].distance_squared_to(who.p)
			if d<best:
				best=d
				pick=i
		pairs.append([who,marks[pick]])
		marks.remove_at(pick)
	await walk_all(pairs,run)
	face(list,p)

func embrace(a,b):
	if dead:return
	var mid=(a.p+b.p)*.5
	var dir=(b.p-a.p).normalized()
	if dir.length_squared()<.5:dir=Vector2.RIGHT
	var gap=.079*(a.size+b.size)/.6
	await walk_all([[a,mid-dir*gap],[b,mid+dir*gap]])
	face(a,b)
	face(b,a)
	pose(a,"embrace",1.1)
	pose(b,"embrace",1.4)
	effect("hug",a,.55,.5)
	await wait(1.5)

# extra: roles [..], face target, pose, lantern true or a fraction, gap, arc [a0,a1], team
func crowd(n:int,p:Vector2,r:float,extra:Dictionary={})->Array:
	var out=[]
	var kinds=extra.get("roles",["villager","woman","villager","child","woman","villager","elder","villager","child","mother"])
	var gap=extra.get("gap",.46)
	var arc=extra.get("arc",[.0,TAU])
	if n>=8 and place_name=="":place("amb_crowd_shore",.13)
	var inner=extra.get("inner",.0)
	var tries=0
	while out.size()<n and tries<n*26:
		tries+=1
		var a=lerpf(arc[0],arc[1],rng.randf())
		var q=p+Vector2.from_angle(a)*lerpf(inner,r,sqrt(rng.randf()))
		if w.altitude(q)<.05 or !w.passable(q) or Ground.steep(w,q):continue
		var free=true
		for who in actors:
			if who.p.distance_squared_to(q)<gap*gap:
				free=false
				break
		if !free:continue
		var one={"face":extra.get("face",p),"lantern":rng.randf()<float(extra.get("lantern",.0))}
		if extra.has("pose"):one.pose=extra.pose
		var who=actor(kinds[out.size()%kinds.size()],extra.get("team",0),q,one)
		who.yaw+=rng.randf_range(-.22,.22)
		out.append(who)
	return out

# --- lanterns, fire, light --------------------------------------------------

# red: the lanterns of the other shore, made of the other village's cloth.
func light_pool(count:int,red:bool=false)->MultiMesh:
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	mm.mesh=bright_red() if red else bright()
	mm.instance_count=count
	mm.visible_instance_count=0
	var obj=MultiMeshInstance3D.new()
	obj.multimesh=mm
	obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var radius=w.R+40.
	obj.custom_aabb=AABB(-Vector3.ONE*radius,Vector3.ONE*radius*2.)
	stage.add_child(obj)
	return mm

# The shipped lantern, with a flame that haze does not turn into a square.
# Without a flame it is an object like any other: thick mulberry paper over bent
# cane, lit by whatever is near. Nothing shows through it. With a flame it is
# exactly the light it always was.
const WASHI="""	float glow=clamp(heat*3.,0.,1.);
	vec3 dry=vec3(.60,.47,.30);
	float hoop=abs(fract(y*7.+.5)-.5);
	dry*=(.80+.20*smoothstep(.0,.30,meridian))*(.86+.14*smoothstep(.0,.30,hoop))*(1.+close0*(crease*1.6+.05*pulp));
	dry*=mix(.74,1.,smoothstep(.0,.45,y));
	float cane=max(line_at(meridian,.030,aa*4.),line_at(hoop,.050,aa*7.)*.8);
	dry=mix(dry,vec3(.20,.105,.045),.82*cane*step(0.,y));
	dry=mix(dry,vec3(.30,.075,.03),.85*clamp(ink,0.,1.));
	dry=mix(vec3(.13,.065,.03),dry,paper*(1.-.8*cuff));
	if(y<.0)dry=vec3(.12,.07,.035);
	ALBEDO=dry*(1.-glow);
	ROUGHNESS=.95;
	EMISSION=colour*glow;"""
static var bright_mesh
static func bright()->Mesh:
	if bright_mesh:return bright_mesh
	bright_mesh=Paper.geometry().duplicate()
	for i in bright_mesh.get_surface_count():
		var m=bright_mesh.surface_get_material(i)
		if !(m is ShaderMaterial):continue
		m=m.duplicate()
		var clear0=Shader.new()
		clear0.code=m.shader.code.replace("blend_add;","blend_add, fog_disabled;").replace("unshaded, cull_back, depth_draw_never, blend_mix;","diffuse_burley, specular_disabled, cull_back, depth_draw_always, blend_mix;").replace("	ALBEDO=colour;",WASHI).replace("	ALPHA=lamp.z*mix(.98,.864,paper*facing);","	ALPHA=lamp.z*mix(1.,mix(.98,.864,paper*facing),clamp(heat*3.,0.,1.));")
		m.shader=clear0
		# Scenes have a lens of their own; the melt of the playing lens stays out.
		m.set_shader_parameter("lens",Vector3(.0,1.,.0))
		bright_mesh.surface_set_material(i,m)
	return bright_mesh

static var red_mesh
static func bright_red()->Mesh:
	if red_mesh:return red_mesh
	red_mesh=bright().duplicate()
	for i in red_mesh.get_surface_count():
		var m=red_mesh.surface_get_material(i)
		if !(m is ShaderMaterial):continue
		m=m.duplicate()
		var dyed=Shader.new()
		dyed.code=crimson(m.shader.code)
		m.shader=dyed
		red_mesh.surface_set_material(i,m)
	return red_mesh

# The same paper and flame, dyed. Only the light through the paper changes.
static func crimson(code:String)->String:
	for pair in [["vec3 dry=vec3(.60,.47,.30);","vec3 dry=vec3(.46,.085,.065);"],["	EMISSION=colour*glow;","	EMISSION=colour*vec3(.92,.2,.3)*glow;"],
		["	ALBEDO=c*heat*min(1.,lit);","	ALBEDO=c*vec3(.92,.2,.3)*heat*min(1.,lit);"],
		["	ALBEDO=c*rim*power;","	ALBEDO=c*vec3(1.,.3,.36)*rim*power;"]]:code=code.replace(pair[0],pair[1])
	return code

# lit false: a paper lantern still waiting for its flame. See c.kindle.
func give(a,scale0:float=.36,lit:bool=true):
	drop_lamp(a)
	# About a quarter of a grown person at most, or the lamp hides the face behind it.
	scale0=minf(scale0,.29)
	var row={"who":a,"p":a.p,"size":scale0,"power":.0,"goal":1.,"lit":1. if lit else .0,"flame":1. if lit else .0,"rate":1.,"seed":rng.randf(),"born":-1.,"made":t}
	lamps.append(row)
	if a.layers.is_empty():a.set_pose("hold",.6)
	return row

func carries(a)->bool:
	return lamps.any(func(q):return is_same(q.get("who"),a))

func drop_lamp(a):
	for i in range(lamps.size()-1,-1,-1):
		if lamps[i].get("who")==a:lamps.remove_at(i)

func lamp(p:Vector2,h:float=.0,scale0:float=.5,lit:bool=true):
	var row={"at":w.spot(p,h+.23*scale0),"p":p,"size":scale0,"power":.0,"goal":1.,"lit":1. if lit else .0,"flame":1. if lit else .0,"rate":1.,"seed":rng.randf(),"born":-1.,"made":t}
	lamps.append(row)
	return row

# Put a flame to a lantern, or take it away. target: an actor or c.lamp().
func kindle(target,secs:float=1.2,to:float=1.):
	for row in lamps:
		if !(is_same(row.get("who"),target) if target is Object else is_same(row,target)):continue
		if to>.0 and row.flame<=.0:effect("lamp_light",row.p,.5,1.2)
		elif to<=.0 and row.flame>.0:effect("lamp_out",row.p,.5,.2)
		row.flame=to
		row.rate=1./maxf(.02,secs)
		if fast:row.lit=to

func douse(target,secs:float=.35):
	kindle(target,secs,.0)

# The lantern leaves the hands: arms lift with it, then slowly fall.
func release(a,speed:float=1.):
	for who in (a if a is Array else [a]):
		for row in lamps:
			if row.get("who")!=who or row.born>=.0:continue
			_let_go(who,row,speed,rng.randf_range(.0,1.4) if a is Array else .0)

func _let_go(who,row,speed,late):
	if late>.0:await wait(late)
	if dead:return
	who.set_pose("raise",.95)
	await wait(1.05)
	if dead:return
	# It leaves from where the hands held it, turned as they held it (see the lamps in render).
	var hold0=who.node.basis.y.normalized()
	row.at=who.hand_point()+hold0*(.19*row.size)+who.node.basis.z.normalized()*.035
	var flat0=w.frame(w.coords(row.at))
	var front0=who.node.basis.z.normalized()
	row.spin=atan2(front0.dot(flat0.x),front0.dot(flat0.z))
	row.free=true
	row.born=t
	row.speed=speed
	effect("lantern_go",who.p,.42,1.1)
	row.erase("who")
	who.gaze=row
	who.watch=.0
	await wait(1.7)
	if !dead:who.set_pose("look_up",2.2)

# n lanterns rising by themselves. extra: p, r, over (seconds of launches),
# from ("land","sea","any"), size, lift (climb speed), wind Vector2, points [Vector2..],
# early (seconds they have been leaving before the cut: over+.5 and nobody sees one begin),
# free [Vector2, metres] nothing starts there
func lanterns(n:int,extra:Dictionary={}):
	if dead:return null
	var p:Vector2=extra.get("p",view.p)
	var r:float=extra.get("r",10.)
	var over:float=extra.get("over",12.)
	var kind:String=extra.get("from","any")
	var points=extra.get("points",[])
	var paper=MultiMesh.new()
	var flame=MultiMesh.new()
	var mirror=MultiMesh.new()
	var parts=meshes()
	var nodes=[]
	var mats=[]
	for i in 3:
		var mm=[paper,flame,mirror][i]
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_custom_data=true
		mm.mesh=parts[mini(i,1)]
		mm.instance_count=n
		var obj=MultiMeshInstance3D.new()
		obj.multimesh=mm
		obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		obj.custom_aabb=AABB(-Vector3.ONE*(w.R+60.),Vector3.ONE*(w.R+60.)*2.)
		var mat=ShaderMaterial.new()
		mat.shader=[preload("res://cinema_paper.gdshader"),preload("res://cinema_glow.gdshader"),preload("res://cinema_mirror.gdshader")][i]
		if extra.get("red",false) and i<2:mat.shader=dyed_shader(mat.shader)
		mat.set_shader_parameter("age",-20.)
		mat.set_shader_parameter("lift",extra.get("lift",1.))
		mat.set_shader_parameter("breeze",extra.get("wind",Vector2(.26,.07)))
		if i==2:
			mat.set_shader_parameter("radius",w.R)
			mat.set_shader_parameter("field",w.tex)
		obj.material_override=mat
		stage.add_child(obj)
		nodes.append(obj)
		mats.append(mat)
	var placed=0
	var tries=0
	var rows=[]
	# Free air over every start, and no wind below the crowns (clear_sky.gd).
	var air=Clear.columns(g,p if points.is_empty() else points[0],r+7. if points.is_empty() else 18.,stage)
	while placed<n:
		tries+=1
		var q:Vector2=points[placed%points.size()]+Vector2(rng.randf_range(-.4,.4),rng.randf_range(-.4,.4)) if !points.is_empty() else p+Vector2.from_angle(rng.randf()*TAU)*r*sqrt(rng.randf())
		var h=w.altitude(q)
		if tries<n*30 and (kind=="land" and h<.05 or kind=="sea" and h>-.04):continue
		if tries<n*30 and extra.has("free") and q.distance_to(extra.free[0])<float(extra.free[1]):continue
		var order=clampf((float(placed)+rng.randf())/n,.0,1.)
		var row=Color(over*order,rng.randf(),float(extra.get("size",.66))*rng.randf_range(.82,1.16),rng.randf())
		q=Clear.start(w,air,q,row.b,func(at0):return (w.altitude(at0)>.05)==(h>.05))
		h=w.altitude(q)
		var pose0=Transform3D(w.frame(q),w.spot(q,.34 if h>.0 else .16))
		pose0.basis.y*=1.+Clear.hold(w,air,q,pose0.origin.length()-w.R)
		rows.append([q,row,pose0])
		placed+=1
	if extra.has("thin") and !Ground.wild:rows=_thin(rows,float(extra.thin),extra.get("lens",[]),extra)
	n=rows.size()
	for mm in [paper,flame,mirror]:
		mm.instance_count=n
		for i in n:
			mm.set_instance_transform(i,rows[i][2])
			mm.set_instance_custom_data(i,rows[i][1])
	var swarm={"nodes":nodes,"mats":mats,"born":t-float(extra.get("early",.0)),"n":n,"gain":1.,"goal":1.,"rows":rows,"lift":float(extra.get("lift",1.)),"wind":extra.get("wind",Vector2(.26,.07))}
	swarms.append(swarm)
	_rise_sound(mini(9,ceili(n*.4)),p if points.is_empty() else points[0],over)
	return swarm

# A share of them stays at home: half of it from under the lens, the
# others always from where the sky is fullest. The rest fly as they would have.
# With a "sky" (eye, aim, fov, age) fullest is meant as the lens sees it then.
func _thin(rows:Array,share:float,lens:Array,extra:Dictionary={})->Array:
	var out=roundi(rows.size()*share)
	var close=[]
	for row in rows:
		var d=INF
		for q in lens:d=minf(d,q.distance_to(row[0]))
		if d<5.:close.append([d,row])
	close.sort_custom(func(a,b):return a[0]<b[0])
	var gone={}
	# Every other one, so that a few still pass right by.
	for i in range(0,close.size(),2):
		if gone.size()*2>=out:break
		gone[close[i][1][1]]=true
	if extra.has("sky"):_thin_seen(rows,gone,out,extra)
	var cells={}
	for row in rows:
		if gone.has(row[1]):continue
		var key=Vector3i(floori(row[0].x/2.2),floori(row[0].y/2.2),floori(row[1].r/3.5))
		if !cells.has(key):cells[key]=[]
		cells[key].append(row)
	while gone.size()<out:
		var full=null
		for key in cells:
			if full==null or cells[key].size()>cells[full].size():full=key
		gone[cells[full].pop_back()[1]]=true
	return rows.filter(func(row):return !gone.has(row[1]))

func _thin_seen(rows:Array,gone:Dictionary,out:int,extra:Dictionary):
	var sky:Dictionary=extra.sky
	var look=Transform3D(Basis.IDENTITY,sky.eye).looking_at(sky.aim,w.up(w.coords(sky.eye))).affine_inverse()
	var zoom=1./tan(deg_to_rad(float(sky.fov))*.5)
	var wind:Vector2=extra.get("wind",Vector2(.26,.07))
	var seen=[]
	var spots=PackedVector2Array()
	for row in rows:
		var up=float(sky.age)-row[1].r
		if gone.has(row[1]) or up<-1.2:continue
		# The same flight as cinema_rise.gdshaderinc, without its small sway.
		var v:Vector3=look*Clear.risen(row[2],row[1],float(extra.get("lift",1.)),wind,float(sky.age))
		if v.z>-1.:continue
		var q=Vector2(v.x,v.y)*zoom/-v.z
		if absf(q.x)>1.8 or absf(q.y)>1.02:continue
		seen.append(row[1])
		spots.append(q)
	var crowd=PackedFloat32Array()
	crowd.resize(seen.size())
	for i in seen.size():
		for j in i:
			var near=exp(-spots[i].distance_squared_to(spots[j])*60.)
			crowd[i]+=near
			crowd[j]+=near
	while gone.size()<out and !seen.is_empty():
		var full=0
		for i in seen.size():
			if crowd[i]>crowd[full]:full=i
		if crowd[full]<=.0:break
		gone[seen[full]]=true
		crowd[full]=-INF
		for i in seen.size():crowd[i]-=exp(-spots[i].distance_squared_to(spots[full])*60.)

# A few of the many are close enough to hear. They leave unevenly.
func _rise_sound(n:int,p:Vector2,over:float):
	var dice=g.mixbus.s45.rng
	for i in n:
		await wait(over/n*dice.randf_range(.45,1.25))
		if dead or fast:return
		effect("lantern_go",p,dice.randf_range(.26,.44),.35)

static var shells=[]
static var red_shaders={}
static func dyed_shader(source:Shader)->Shader:
	if !red_shaders.has(source):
		var s=Shader.new()
		s.code=crimson(source.code)
		red_shaders[source]=s
	return red_shaders[source]

static func meshes()->Array:
	if !shells.is_empty():return shells
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile=[Vector2(.0,.092),Vector2(.09,.108),Vector2(.32,.15),Vector2(.6,.166),Vector2(.84,.15),Vector2(.95,.1),Vector2(1.,.004)]
	var sides=14
	for i in profile.size():
		var slope=profile[mini(i+1,profile.size()-1)]-profile[maxi(i-1,0)]
		for j in sides+1:
			var out=Vector3(cos(TAU*j/sides),.0,sin(TAU*j/sides))
			st.set_normal((out*.498*slope.x-Vector3.UP*slope.y).normalized())
			st.set_uv(Vector2(float(j)/sides,profile[i].x))
			st.add_vertex(out*profile[i].y+Vector3.UP*(.498*profile[i].x-.233))
	for i in range(1,profile.size()):
		for j in range(1,sides+1):
			var k=i*(sides+1)+j
			var m=k-sides-1
			for v in [m-1,m,k,m-1,k,k-1]:st.add_index(v)
	var quad=SurfaceTool.new()
	quad.begin(Mesh.PRIMITIVE_TRIANGLES)
	for uv in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
		quad.set_uv(uv)
		quad.add_vertex(Vector3(uv.x,uv.y,.0))
	for v in [0,1,2,0,2,3]:quad.add_index(v)
	shells=[st.commit(),quad.commit()]
	return shells

# A watch fire is made to be seen from above. Beside people a hearth is as wide
# as one of them is long and a third more, its flames up to the chest.
# across = from stone to stone in metres, 0 = as the game draws its own.
const HEARTH=.737
# The ring is drawn smaller than in a battle, about the spot where it lies NOW.
# The ground under it can still settle after the fire was laid (a spell's last
# wave, a level place for a ruin): with the first height kept, the ring hung in
# the air by a part of that.
func seat_fire(row):
	if !row.has("holder") or !is_instance_valid(row.view.node):return
	# Scenes level their own ground without telling the board's fires.
	var high=w.altitude(row.p)
	if absf(high-row.get("high",high))>.002:g.council.fit(row)
	row.high=high
	var xf:Transform3D=row.view.node.transform
	if row.get("seat")==xf:return
	row.seat=xf
	row.holder.transform=xf*Transform3D(Basis.from_scale(Vector3.ONE*row.shrink),Vector3.ZERO)*xf.affine_inverse()

func fire(p:Vector2,power:float=1.,across:float=HEARTH):
	if dead:return null
	var row={"p":p,"lit":roundi(t*40.)-10,"token":rng.randi()%97,"view":null,"revision":-1,"power":power}
	g.council.make_view(row)
	row.high=w.altitude(p)
	if across>.0:
		var o:Node3D=row.view.node
		var pit:MeshInstance3D=row.view.pit
		var k=across/(pit.mesh.get_aabb().size.x*pit.basis.get_scale().x)
		var xf:Transform3D=o.transform
		var holder=Node3D.new()
		stage.add_child(holder)
		o.reparent(holder,false)
		row.holder=holder
		row.shrink=k
		seat_fire(row)
		# The flames give up less than the stones: .82 of what they were, not .72.
		if across==HEARTH and k<.93:
			var hot=Node3D.new()
			hot.scale=Vector3.ONE*1.14
			o.add_child(hot)
			for id in ["fire","motes","plume","halo"]:row.view[id].reparent(hot,false)
	fires.append(row)
	if t>.8:effect("torch_set",p,.5,.4)
	return row

# A quiet light for a face or a doorway. Returns {"node","energy"}.
func glow(target,energy:float=.8,color:Color=Color("ffb066"),h:float=.7,reach:float=3.4,secs:float=1.5):
	if dead:return null
	var node=OmniLight3D.new()
	node.light_color=color
	node.omni_range=reach
	node.omni_attenuation=1.3
	node.light_specular=.2
	node.light_energy=.0
	stage.add_child(node)
	var row={"node":node,"target":target,"h":h,"energy":energy,"now":.0,"rate":1./maxf(.05,secs)}
	glows.append(row)
	return row

# A line of light thrown from one place to another, for beacons that answer.
# half true stops in the middle of the sky, so two can meet there.
func arc(from:Vector2,to:Vector2,color:Color,secs:float=3.,rise:float=6.,half:bool=false):
	if dead:return
	effect("mg_light_tail",from,.5,1.)
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var d:Vector2=to-from
	d.x=wrapf(d.x,-w.span*.5,w.span*.5)
	var h0:float=maxf(.0,w.altitude(from))+2.2
	var h1:float=maxf(.0,w.altitude(to))+2.2
	var pts=[]
	for i in 73:
		var k=i/72.*(.5 if half else 1.)
		var q=from+d*k
		pts.append(w.up(q)*(w.R+lerpf(h0,h1,k)+rise*4.*k*(1.-k)))
	for i in 73:
		var tangent=(pts[mini(i+1,72)]-pts[maxi(i-1,0)]).normalized()
		for side in [-1.,1.]:
			st.set_normal(tangent)
			st.set_uv(Vector2(i/72.,side))
			st.add_vertex(pts[i])
	var o=MeshInstance3D.new()
	o.mesh=st.commit()
	o.extra_cull_margin=60.
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m=ShaderMaterial.new()
	m.shader=preload("res://cinema_arc.gdshader")
	m.set_shader_parameter("tint",color)
	o.material_override=m
	stage.add_child(o)
	var t0=t
	while !dead and t<t0+secs and !fast:
		m.set_shader_parameter("grown",eased("inout",(t-t0)/secs))
		await beat
	if !dead:m.set_shader_parameter("grown",1.05)

func burn(dt:float):
	for s in swarms:
		s.gain=move_toward(s.gain,s.goal,dt*.4)
		for m in s.mats:
			m.set_shader_parameter("age",t-s.born)
			m.set_shader_parameter("gain",s.gain)
	for row in glows:
		row.now=move_toward(row.now,row.energy,dt*row.rate)
		row.node.light_energy=row.now*Way.share(self,row)
		var at=point_of(row.target,row.h)
		if at!=null:row.node.position=at
	var shown=0
	var reds=0
	var near=[]
	for row in lamps:
		row.power=move_toward(row.power,row.goal,dt*1.2)
		row.lit=move_toward(row.lit,row.flame,dt*row.rate)
		var f=t*1.21+row.seed*61.
		var at:Vector3
		var axis:Basis
		if row.has("who"):
			var who=row.who
			if !is_instance_valid(who.node) or who.hidden:continue
			var up=who.node.basis.y.normalized()
			at=who.hand_point()+up*(.19*row.size)+who.node.basis.z.normalized()*.035
			axis=who.node.basis.orthonormalized()
		else:
			at=row.at
			axis=w.frame(w.coords(at))
			if row.has("spin"):axis=axis.rotated(axis.y.normalized(),row.spin)
			if row.born>=.0:
				if !row.has("hold"):
					Clear.leave(self,row)
					at=row.at
				var up=t-row.born
				var rate=(.42+.16*row.seed)*row.speed
				var climb=rate*(up-1.7*(1.-exp(-up/1.7)))
				var open0=maxf(.0,up-Clear.later(row.hold,rate,1.7))
				var side=Vector2(.2,.05)*(open0-2.4*(1.-exp(-open0/2.4)))+smoothstep(.5,5.,open0)*Vector2(.24*sin(up*.4+f),.24*cos(up*.35+f))*.5
				at+=axis.y*climb+axis.x*side.x+axis.z*side.y+row.bend*smoothstep(.0,.75,climb)
				if climb>42.:continue
			elif row.get("float",false):
				var q=w.coords(at)
				at=w.up(q)*(w.R+.16*row.size+.03*sin(f*1.1))
		if row.power<=.002 or shown>=HERO_LIMIT:continue
		var sway=.05*sin(f)+.03*sin(f*1.73)
		axis=axis.rotated(axis.z.normalized(),sway*(1. if row.born>=.0 else .4)).rotated(axis.y.normalized(),row.seed*6.+sin(f*.3)*.2)
		# A fresh wick jumps, catches, then settles.
		var heat=(.93+.05*sin(f*3.2)+.035*sin(f*5.4))*row.lit*(1.-.45*absf(sin(t*23.+row.seed))*(1.-absf(2.*row.lit-1.)))
		row.now=at
		var pool0=hero_mm
		var slot=shown
		if row.get("red",false):
			if hero_red==null:hero_red=light_pool(HERO_LIMIT,true)
			pool0=hero_red
			slot=reds
			if reds>=HERO_LIMIT:continue
			reds+=1
		else:shown+=1
		pool0.set_instance_transform(slot,Transform3D(axis.scaled(Vector3.ONE*row.size),at))
		pool0.set_instance_custom_data(slot,Color(f,.35+.6*row.seed,minf(1.,row.power),heat*row.power))
		near.append([at.distance_squared_to(g.cam.position)+(.0 if row.born<.0 else 9.)-(1000. if row.get("first",false) else .0),at,row.power*heat*sqrt(row.size/.4),row.get("red",false)])
	if hero_mm.visible_instance_count!=shown:hero_mm.visible_instance_count=shown
	if hero_red and hero_red.visible_instance_count!=reds:hero_red.visible_instance_count=reds
	near.sort_custom(func(a,b):return a[0]<b[0])
	for i in pool.size():
		var on=i<near.size()
		pool[i].visible=on
		if on:
			pool[i].position=near[i][1]
			pool[i].light_color=Color("ff5a4a") if near[i][3] else Color("ffab52")
			pool[i].light_energy=near[i][2]*(.17+.17*mood[0])

# --- boats and things -------------------------------------------------------

class Boat:
	var c
	var node
	var hull
	var sheet
	var p=Vector2.ZERO
	var heading=.0
	var speed=.0
	var span=1.94
	var lamp
	var token=0
	var list0=.0
	func spot(h=.45):return node.position+node.basis.y.normalized()*h
	func step(_dt):
		var b=c.w.frame(p).rotated(c.w.up(p),heading)
		var wave=c.g.water.hull(p,b,span,c.g.elapsed+c.t)
		var turn=wave.basis.rotated(wave.basis.x,sin(c.t*1.1+list0)*.022)
		node.transform=Transform3D(turn,wave.origin)
		# Its top stays at the bow rope: a small lamp hangs higher, a big one lower.
		if lamp:lamp.at=node.transform*Vector3(1.47*span/1.94,.99*span/1.94-.53*lamp.size,.0)

# dir is the way the bow points. extra: sail (0 furled..1), lantern, size, red
func boat(p:Vector2,dir:Vector2=Vector2.RIGHT,extra:Dictionary={}):
	if dead:return null
	var b=Boat.new()
	b.c=self
	b.p=p
	b.heading=-dir.angle()
	b.list0=rng.randf()*6.
	b.node=Node3D.new()
	b.node.name="StoryBoat"
	stage.add_child(b.node)
	var art=g.climate.draw_asset("skiff",p,1.,.0,extra.get("red",false),.098)
	art.reparent(b.node,false)
	b.span=1.94*extra.get("size",1.)
	art.transform=Transform3D(Basis.IDENTITY.scaled(Vector3(1.94,1.71,2.5)*extra.get("size",1.)),Vector3.ZERO)
	b.hull=art
	b.sheet=art.get_child(0)
	Sailcloth.show(b.sheet,extra.get("sail",1.))
	if g.fleet:
		g.fleet.art.prepare()
		# As big as the boat it steers, or it hangs in the air behind a small one.
		var oar=g.craft.spawn(b.node,"blade_oar",Vector3(-1.39,.31,-.02)*extra.get("size",1.))
		oar.scale=Vector3.ONE*extra.get("size",1.)
	boats.append(b)
	b.step(.0)
	if extra.get("lantern",true):
		# As tall as a seated rower's head and shoulders, no more.
		b.lamp=lamp(p,.0,.42)
		# It burned before the picture opened: no lantern grows on a bow while we look.
		b.lamp.power=1.
	return b

# On the hull's own three seats, middle first. y is their top.
const SEATS=[Vector3(.15,.193,.0),Vector3(.97,.21,.0),Vector3(-.76,.206,.0),Vector3(.15,.193,.17),Vector3(.97,.21,-.14),Vector3(-.76,.206,.16)]
const BILGE=.12
func board(a,b,seat:int=0,kind:String="bench"):
	a.token+=1
	a.moving=false
	a.go("idle")
	a.boat=b
	a.seat=SEATS[seat%SEATS.size()]*(b.span/1.94)
	# How high somebody sits, and where the legs go, is measured on the hull.
	a.perch=Cast.Perch.on(b.node,a.seat,b.hull.find_children("*","MeshInstance3D",true,false))
	a.perch.boat=b
	a.perch.ways=[.0,PI]
	a.laid={}
	a.seat.y=BILGE*b.span/1.94
	a.yaw=.0
	a.goal_yaw=NAN
	a.set_pose(kind,.0)
	a.snap_pose()

# On a bench, a doorstep or a table's plank on land: o is what they sit on, its
# x runs along the wood, top = about how high that is in o. They sit where they
# stand now and look one way or the other over its edge.
func sit(a,o:Node3D,top:float,kind:String="bench",secs:float=.0):
	var there:Vector3=o.global_transform.affine_inverse()*w.spot(a.p)
	a.perch=Cast.Perch.on(o,Vector3(there.x,top,there.z),o.find_children("*","MeshInstance3D",true,false),func(q):return w.spot(w.coords(q)))
	a.perch.boat=null
	var ahead=w.coords(o.global_transform*(there+Vector3(0,0,.2)))-w.coords(o.global_transform*there)
	var yaw=atan2(ahead.x,ahead.y)
	a.perch.ways=[yaw,yaw+PI]
	a.laid={}
	a.lift=.0
	a.set_pose(kind,secs)
	if secs<=.0:a.snap_pose()

func ashore(a,p:Vector2):
	a.boat=null
	a.p=p
	a.set_pose("stand",.6)

func sail(b,to:Vector2,secs:float=8.,ease:String="inout"):
	if dead:return
	b.token+=1
	var mine=b.token
	var from:Vector2=b.p
	var t0=t
	var goal=-(to-from).angle()
	while !dead and !fast and b.token==mine and t<t0+secs:
		var k=eased(ease,(t-t0)/secs)
		b.p=from.lerp(to,k)
		b.heading=lerp_angle(b.heading,goal,1.-exp(-lapse*1.1))
		await beat
	if b.token==mine and !dead:
		b.p=to
		if fast:b.heading=goal
		elif w.altitude(to)>-.3:effect("boat_ground",b.p,.55,1.)

const Sailcloth=preload("res://sailcloth.gd")
func hulls()->Array:
	return boats.map(func(b):return b.hull)

# Any model of the game (house longhouse shrine lantern stones oak tree
# tidestone stockade mooring) as scenery, without a gameplay building.
func prop(kind:String,p:Vector2,size:float=1.,angle:float=.0):
	if dead:return null
	var o=g.asset(kind)
	stage.add_child(o)
	var m=o.find_children("*","MeshInstance3D",true,false)[0]
	var key=kind+"false"
	if g.climate.materials.has(key):m.material_override=g.climate.materials[key]
	elif g.mats.has(kind+"0"):m.material_override=g.mats[kind+"0"]
	m.position.y=-m.get_aabb().position.y-.08
	o.transform=Transform3D(w.frame(p).rotated(w.up(p),angle).scaled(Vector3.ONE*size),w.spot(p))
	return o

# --- words and sound --------------------------------------------------------

func text_scale()->float:
	return 1.

func read_lines():
	if !lines.is_empty():return
	var files=[FOLDER+"lines.json"]
	for path in files:
		if !FileAccess.file_exists(path):continue
		var data=JSON.parse_string(FileAccess.get_file_as_string(path))
		if data is Array:
			for row in data:
				if row is Dictionary and row.has("id"):lines[row.id]=row

const Score=preload("res://score_director.gd")
# Only a spoken line may reach the lessons: "tide" as an effect once made the
# teacher talk over the actors.
func clip_of(line_id:String,spoken:bool=false):
	for path in ["res://sound/c45_"+line_id+".ogg","res://sound/"+line_id+".ogg","res://sound/learn_"+line_id+".ogg" if spoken else "","res://sound/"+Score.file(line_id)+".ogg"]:
		if path!="" and ResourceLoader.exists(path):return load(path)
	return null

const QUIET_NAMES=["george","narrator",""]
func say(line_id:String,speaker:String="",text0:String="",gap:float=.35):
	if dead or fast:return
	var row=lines.get(line_id,{})
	var words=row.get("text",text0) if text0=="" or row.has("text") else text0
	var who=row.get("speaker",speaker)
	if str(who).to_lower() in QUIET_NAMES:who=""
	while voice_until>t and !fast and !dead:await beat
	if dead or fast:return
	var clip=clip_of(line_id,true)
	var span=maxf(1.7,str(words).length()/15.5+1.)
	if clip and voice:
		voice.stream=clip
		voice.volume_linear=voice_level()
		voice.play()
		span=clip.get_length()
	elif words=="":print("SCENE missing line ",line_id)
	voice_until=t+span
	talks.append([snappedf(t,.01),snappedf(t+span,.01),line_id])
	view_ui.speak(str(who),str(words),span+.15)
	await wait(span+gap)

# The order of the mission, on the picture and in words.
func task(line_id:String,spoken:bool=true,text0:String=""):
	if dead:return
	var order=text0 if text0!="" else preload("res://voyage_lines.gd").POINTER.get(line_id,"")
	if fast:return
	order_at=t
	view_ui.order("YOUR TASK",order,9. if spoken else 5.)
	if spoken:
		var row=preload("res://voyage_lines.gd").COPY.get(line_id,["",""])
		var who=preload("res://story_director.gd").words(line_id)
		keep_order(line_id)
		await say(line_id,str(who[0]),str(row[1]))
		# Skipped halfway: then the game says it itself.
		if !fast:told=line_id
	else:await wait(3.)

# The task stays on the screen as long as the voice is still giving it.
func keep_order(line_id:String):
	await until(func():return talks.any(func(x):return x[2]==line_id),2.)
	if !dead and voice_until>t:view_ui.duty_life=maxf(view_ui.duty_life,voice_until-order_at+1.5)

# The end of a mission: one sentence that says where we go now, and its name.
func next(line_id:String,text0:String=""):
	if dead or fast:return
	order_at=t
	var names=preload("res://voyage_lines.gd").CHAPTERS
	var k=g.stage_index+1
	if k>0 and k<names.size():view_ui.order("NEXT",names[k][0],8.)
	await say(line_id,"",text0)

func voice_level()->float:
	var m=g.mixbus
	return .0 if m.muted else m.vol*m.talk*.92

# The words on the result page: one sentence of what changed, and who is home.
func card(changed:String,saved:Array=[]):
	card_text=[changed,saved]
	card_new=true

func title(text0:String,under:String="",secs:float=5.):
	if !dead:view_ui.headline(text0,under,secs)

func fade(to:float,secs:float=1.,color:Color=Color.BLACK):
	if !dead:view_ui.fade(to,.0 if fast else secs,color)

func bars(on:bool=true):
	if !dead:view_ui.bars_goal=1. if on else .0

func music(name0:String,gain:float=.8,secs:float=2.5):
	if dead:return
	var clip=clip_of(name0)
	if clip==null:
		print("SCENE missing music ",name0)
		return
	silent=false
	if is_instance_valid(song_old):song_old.queue_free()
	song_old=song
	song=AudioStreamPlayer.new()
	g.add_child(song)
	song.stream=clip
	song.volume_linear=.0
	song.play()
	song_goal=gain
	song_name=name0
	song_rate=1./maxf(.05,secs)

# A piece that is shorter than its scene is laid over its own end.
var song_name=""
func renew():
	if !playing or silent or !is_instance_valid(song) or !song.playing:return
	if song_name=="mu_lose":return # its closing chord is the end of the scene
	var whole=song.stream.get_length()
	if whole<9. or song.get_playback_position()<whole-3.4:return
	var gain=song_goal
	music(song_name,gain,2.6)

func hush(secs:float=2.):
	silent=true
	song_goal=.0
	song_rate=1./maxf(.05,secs)

func sound(name0:String,p=null,gain:float=.8):
	if dead or fast:return
	var clip=clip_of(name0)
	if clip==null and g.mixbus.pools.has(name0) and !g.mixbus.pools[name0].is_empty():
		# A bank name picks one of its takes, without touching the scene's or the battle's dice.
		var list=g.mixbus.pools[name0]
		clip=g.mixbus.get_clip(list[g.mixbus.s45.rng.randi()%list.size()])
	if clip==null:
		print("SCENE missing sound ",name0)
		return
	var player=AudioStreamPlayer.new()
	g.add_child(player)
	player.stream=clip
	var near=1.
	if p!=null:
		var at=point_of(p)
		near=clampf(1.25-at.distance_to(g.cam.position)/34.,.12,1.)
	var m=g.mixbus
	# A song is a voice: never halved like a noise, never pushed down by its own words.
	var sung=name0.begins_with("song") or name0.begins_with("mu_song")
	var full=.0 if m.muted else m.vol*m.effects*gain*near*(1. if sung else FX)
	if sung or name0.begins_with("shout") or name0=="horn_cut1":player.volume_linear=full
	else:
		player.volume_linear=full*under
		player.set_meta("full",full)
	player.play()
	player.finished.connect(player.queue_free)
	streams.append(player)

# The things people do in a scene make their own small sound: a flame taking,
# a lantern leaving the hands, a hug, a crowd that is glad. Silent when the
# scene is skipped, and never the same kind twice inside its gap.
# Words come first: thunder and waves step back while somebody speaks.
var under=1.
var last_cue={}
func effect(kind:String,p=null,gain:float=.7,gap:float=.3):
	if dead or fast or t<last_cue.get(kind,-99.)+gap or !Looks.on("snd_scene"):return
	last_cue[kind]=t
	sound(kind,p,gain)

# One quiet bed under a scene, faded in and out. "" lets it go. A crowd brings its own.
var place_name=""
var place_player
var place_goal=.0
var place_rate=.5
func place(kind:String,gain:float=.14,secs:float=3.):
	place_name=kind
	place_rate=1./maxf(.05,secs)
	if kind=="" or !Looks.on("snd_scene"):
		place_goal=.0
		return
	var clip=clip_of(kind+"1")
	if dead or clip==null:return
	# The sea of the last shot dies away under the new bed; cut dead one hears the edge.
	if is_instance_valid(place_player):
		var old=place_player
		var fade_out=old.create_tween()
		fade_out.tween_property(old,"volume_linear",.0,.8)
		fade_out.tween_callback(old.queue_free)
	place_player=AudioStreamPlayer.new()
	g.add_child(place_player)
	place_player.stream=clip.duplicate()
	if "loop" in place_player.stream:place_player.stream.loop=true
	place_player.volume_linear=.0
	place_player.play()
	streams.append(place_player)
	place_goal=gain

func audio(dt:float):
	var m=g.mixbus
	if is_instance_valid(place_player):
		var bed=.0 if m.muted else m.vol*m.effects*place_goal*BED*(.45 if voice_until>t else 1.)
		place_player.volume_linear=move_toward(place_player.volume_linear,bed,dt*place_rate*maxf(.05,place_goal))
	# The battle's playlist and field noise step back while people speak.
	var talking=1. if voice_until>t else .0
	var tune=is_instance_valid(song) and song.playing
	m.scene_music=move_toward(m.scene_music,.0 if tune or silent and playing else (.8 if playing else .65),dt*.5)
	# Only the rain of the scene's own weather is left of the world.
	m.scene_hold=playing
	m.scene_world=move_toward(m.scene_world,.3 if playing else .45,dt*.9)
	under=move_toward(under,.4 if talking>.0 else 1.,dt*(4. if talking>.0 else 1.2))
	for s in streams:
		if is_instance_valid(s) and s.has_meta("full"):s.volume_linear=s.get_meta("full")*under
	renew()
	if is_instance_valid(voice):voice.volume_linear=voice_level()
	var level=.0 if m.muted else m.vol*m.music
	if is_instance_valid(song):
		var goal=song_goal*(1.-.34*talking)*level
		song.volume_linear=move_toward(song.volume_linear,goal,dt*maxf(song_rate,.35)*maxf(.15,song_goal))
	if is_instance_valid(song_old):
		song_old.volume_linear=move_toward(song_old.volume_linear,.0,dt*.4)
		if song_old.volume_linear<=.0:
			song_old.queue_free()
			song_old=null
	streams=streams.filter(func(s):return is_instance_valid(s))

# The step that repairs a broken pixel before the lens blurs it.
static func _clean_lens(cam:Camera3D,guard:Compositor):
	if !cam or cam.compositor==guard:return
	cam.compositor=guard
	print("SCENE clean lens ",guard!=null)
