extends Node3D
const Planet=preload("res://globe.gd")
const Boatyard=preload("res://boatyard.gd")
const Covert=preload("res://turncoat.gd")
const Village=preload("res://village.gd")
const Looks=preload("res://looks.gd")
const Footing=preload("res://footing.gd")
var BASE=Planet.DEFAULT_BASE
var RED=Planet.DEFAULT_RED
var GATES=Planet.DEFAULT_GATES
var BRIDGES=Planet.DEFAULT_BRIDGES
var active_crossings=Planet.DEFAULT_BRIDGES
const GOLD=Color("#ffce69")
const CYAN=Color("#6697fc")
const FIRE=Color("#ff5947")
const A=preload("res://catalogue.gd")
const MpSession=preload("res://mp/mp_session.gd")
const MpCommands=preload("res://mp/mp_commands.gd")
signal world_ready()
var mp_session
var mp_lobby
var mp_active:bool=false
var local_team:int=0
var mp_winner:int=-1
var team_mana:Array=[96.0,96.0]
var team_hp:Array=[480.0,480.0]
var team_leader:Array=[null,null]
var team_respawn:Array=[0.0,0.0]
var team_ready_time:Array=[A.fresh(),A.fresh()]
var team_training:Array=[[],[]]
var team_regen:Array=[0.0,0.0]
var team_limit:Array=[12,12]
var team_count:Array=[0,0]
var team_hold:Array=[0.0,0.0]
var team_ranked:Array=[0,0]
var team_lodges:Array=[[],[]]
var constructions:Array=[null,null]
var incantations:Array=[null,null]
var castings:Array=[null,null]
var page_index=0
var roster={}
var next_unit_id=1
var lab_sites=[]
var works        # buildings of test mode that are still going up
var rites
var casting
var keepout
var incantation
var omens
var bodies
var water
var aftermath
var wildlife
var flightlife
var lanterns
var rally
var covenant
var covert
var council
var homelife
var home_guard
var porter    # how anybody comes onto the field and leaves it (arrivals_gate.gd)
var worship
var tidepools
var expedition=false
var stage_index=-1
var trial_run=false
var atlas
var atlas_log
var mission
var village
var construction
var fleet
var craft=preload("res://craft.gd").new()
var combat
var dwellings=[]
var outposts
var tide
var twin # the other side of the Twin Gates, twin_rival.gd
var flights=[]
var flight_nodes={}
var next_shot=1
const GOAL=65.0
var install=preload("res://install.gd").new()
var store_id
var sky:WorldEnvironment
var lens_guard:Compositor
static func sky_looks()->Array:
	var out=[]
	for pair in [["grade","SKY_SCRIPT"],["cloudscape","SKY_FORM"],["wet_weather","SKY_WET"],["night_side","SKY_NIGHT"]]:
		if Looks.on(pair[0]):out.append(pair[1])
	return out
var sun:DirectionalLight3D
var cam=Camera3D.new()
var world
var climate
var scout
var basin
var map_seed=562
var repeat_seed=false
var testing=false
var free_play=false:
	set(on):
		free_play=on
		A.opened=on
var kept_wood=0
var lesson
var fx
var settings
var archive
var tick_count=0
var waypoints
var mixbus=preload("res://mix.gd").new()
var hud
# Openings, mid scenes and endings. See the top of cinema.gd.
const Cinema=preload("res://cinema.gd")
var cinema
var state="menu"
var flytime=0.
var front=false
var tracking=false
var bridge_mark=0
var board
var units=[]
var chosen=[]
var gates=[]
var lodges=[]
var leader
var mats={}
var prototypes={}
var paused_tweens=[]
var booting=false
var curtain=0.
var exit_requested=false
var clips={}
var crowd
var marks
var shake
var vignette
var sight
var centre=BASE+Vector2(3,-1)
var focus=centre
var distance=28.
var zoom=28.
var yaw=0.
var bearing=0.
var drag=null
var press_ally=0
var rotating=false
var pointed=null
var armed=""
var notice=""
var expiry=0.
var mana=96.0
var hp=480.
var elapsed=0.
var ranked=0
var hold=0.
var player_count=0
var next_wave=130.0
var wave=0
var dead=0
var respawn=0.
var ready_time=A.fresh()
var training=[]
var regen=0.
var limit=12
var step_bank=0.
var ai_timer=0.
var intro=0.
var home_node
var hit_time=0.
var home_flash=0.
var hostile=0.
var minimap=false
var report=""
var stats=false
var photo=false:
	set(active):
		if photo==active:return
		photo=active
		# F10 hides tactical markers, including visibility through other units.
		for material in mats.values():
			if material is ShaderMaterial and material.next_pass is ShaderMaterial and material.next_pass.shader==preload("res://hidden.gdshader"):
				material.next_pass.set_shader_parameter("tactical",!active)
var qa
var journal_hook:WeakRef
var pointer
var cursor=Vector2.ZERO
var clickmark=null
var marking=0.
var mute=false
var groups={}
var final_t=0.
var port
var constructing=false
var launch_clock=0

func show_load(phase):
	if port==null:return
	var caption="Setting sail"
	if phase>=.98:caption="Ready"
	elif phase>=.83:caption="Rallying the village"
	elif phase>=.67:caption="Raising the watchtowers"
	elif phase>=.48:caption="Shaping the islands"
	elif phase>=.12:caption="Gathering the fleet"
	elif phase>=.01 and archive and archive.restoring:caption="Reading your voyage"
	if phase<.0:caption=""
	port.show_stage(phase,caption)

func _ready():
	launch_clock=Time.get_ticks_msec()
	constructing=true
	shake=preload("res://tremor.gd").new(self)
	cinema=Cinema.new(self)
	get_tree().auto_accept_quit=false
	Engine.max_fps=90
	add_child(mixbus)
	settings=preload("res://settings.gd").new(self)
	archive=preload("res://archive.gd").new(self)
	atlas=preload("res://atlas.gd").new(self)
	atlas_log=preload("res://chronicle.gd").new(self)
	add_child(cam)
	cam.fov=46
	cam.near=.14
	cam.far=240
	store_id=install.find_game(settings.store)
	print("INSTALL ",store_id,"  GPU ",RenderingServer.get_video_adapter_name())
	var layer=CanvasLayer.new()
	add_child(layer)
	vignette=preload("res://vignette.gd").new()
	layer.add_child(vignette)
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud=preload("res://hud.gd").new()
	hud.game=self
	hud.stone=preload("res://stone_menu.gd").new(hud)
	layer.add_child(hud.stone)
	hud.stone.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lesson=preload("res://mentoring.gd").new(self)
	hud.add_child(lesson)
	lesson.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mp_session=MpSession.new(self)
	mp_lobby=preload("res://mp/mp_lobby_ui.gd").new(self)
	layer.add_child(mp_lobby)
	mp_lobby.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if port:
		await staged_match(true,true)
		if exit_requested:return
	else:new_match(true)
	constructing=false
	# reset_board holds drawing during construction. The synchronous
	# path has no staged_match() handoff to make the HUD visible again.
	if !port:hud.show()
	var cursor_layer=CanvasLayer.new()
	cursor_layer.layer=72
	add_child(cursor_layer)
	pointer=preload("res://pointer.gd").new(self)
	cursor_layer.add_child(pointer)
	pointer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if OS.get_cmdline_user_args().has("--smoke-test"):add_child(load("res://smoke.gd").new(self))
func asset(key):
	if !prototypes.has(key):prototypes[key]=load("res://models/"+key+".glb")
	return prototypes[key].instantiate()
func begin():
	if booting:return
	if store_id[0]=="" or install.check(store_id[1],store_id[0])=="":
		store_id=["",""]
		pick_dir()
		return
	mixbus.fx("click",.5)
	booting=true
	curtain=.0
	if front and !expedition:
		if port:
			show_load(.12)
			await get_tree().process_frame
			show_load(.69)
			await get_tree().process_frame
			if exit_requested:return
		front=false
		if !wildlife:wildlife=preload("res://forest_pack.gd").new(self)
		if !covenant:covenant=preload("res://covenant.gd").new(self)
		state="play"
		centre=BASE+Vector2(3,-1)
		focus=centre
		distance=26.
		zoom=25.
		bearing=0.
		yaw=0.
		camera_step(.1)
		# Quick play reuses the preview globe. Re-sample summer at game
		# time before allowing the first weather or scenery sound.
		mixbus.clear_ambience()
		climate.update(.0,true)
		archive.reset_timer(true)
		start_words()
		show_load(1.)
		show_load(-1.)
	elif port:
		await staged_match(false,false)
	else:new_match()
	booting=false
func new_match(preview=false):
	if !preview and (store_id[0]=="" or install.check(store_id[1],store_id[0])==""):
		store_id=["",""]
		pick_dir()
		return
	for stage in 5:build_stage(stage,preview)

var focus_shaders={}

func prepare_focus():
	var flags=OS.get_cmdline_user_args()
	var jobs=["canopy","landscape","team","timber","lookout_wood","bow_stave","canvas","scaffold"]
	var meter=flags.has("watch_frames")
	var start=Time.get_ticks_usec()
	var stack=Node3D.new()
	cam.add_child(stack)
	if water:water.balloons.prime(self,stack)
	if bodies:bodies.fragments.felling.swatch(self,stack)
	show_load(.814)
	var index=0
	for key in jobs:
		var swatch=sight.painter.preview(stack,key)
		if swatch==null:
			push_warning("Missing focus paint "+key)
			continue
		swatch.position.x=(index-3)*.25
		swatch.position.y=.2
		var soft=MeshInstance3D.new()
		soft.mesh=swatch.mesh
		soft.material_override=swatch.material_override
		stack.add_child(soft)
		soft.transparency=.4
		soft.position=swatch.position-Vector3.UP*.43
		soft.set_instance_shader_parameter("sight_cut",-.4)
		index+=1
	# Hardware skinning, the occluded next pass and partial alpha each
	# need their own draw variant. Submit the real rig behind the curtain.
	for variant in 3:
		var model=asset("guardrun")
		stack.add_child(model)
		model.position=Vector3((variant-1)*.52,-.17,-2.)
		model.scale=Vector3.ONE*.155
		var m=model.find_children("*","MeshInstance3D")[0]
		skin(m,"guard",0)
		if variant:
			var paint=sight.painter.make(m.material_override)
			if paint:
				m.material_override=paint[0]
				m.set_instance_shader_parameter("sight_cut",.43 if variant==1 else -.43)
		if variant!=1:m.transparency=.4
	preload("res://celebration.gd").prime(self,stack)
	if flightlife:flightlife.prime(stack)
	if lanterns:lanterns.prime(stack)
	if tidepools:tidepools.prime(stack)
	preload("res://shipwright.gd").prime(self,stack)
	preload("res://raising.gd").prime(self,stack)
	preload("res://boat_wake.gd").prime(self,stack)
	var ready=Time.get_ticks_usec()
	preload("res://prewarm.gd").fill(stack)
	await get_tree().process_frame
	stack.free()
	if flags.has("--test-run"):
		print("PREWARM ms ",(Time.get_ticks_usec()-ready)/1000)
	if meter:print("WATCH_PRIME all setup ",ready-start," render ",Time.get_ticks_usec()-ready)

func staged_match(preview,cold):
	var checkpoints=[.46,.51,.69,.79,.87,.96] if cold else [.03,.12,.52,.67,.81,.94]
	constructing=true
	booting=true
	mixbus.set_process(false)
	mixbus.begin_world_release()
	hud.hide()
	for i in 6:
		show_load(checkpoints[i])
		await get_tree().process_frame
		if i==0:
			while !mixbus.release_world_step(get_process_delta_time()):
				await get_tree().process_frame
				if exit_requested:return
			await get_tree().process_frame
		if exit_requested:return
		if i<5:build_stage(i,preview)
		if cold and i==3 and DisplayServer.get_name()!="headless":
			await prepare_focus()
			if exit_requested:return
	show_load(1.)
	await get_tree().process_frame
	if exit_requested:return
	hud.show()
	mixbus.set_process(true)
	show_load(-1.)
	constructing=false
	booting=false
	if cold:print("LANDFALL board ms ",Time.get_ticks_msec()-launch_clock)

func build_stage(stage,preview):
	match stage:
		0:reset_board(preview)
		1:make_globe()
		2:make_settlement()
		3:make_society()
		4:muster(preview)

func reset_board(preview):
	if cinema:cinema.close()
	if lesson:lesson.stop()
	celebration=null
	wildlife=null
	flightlife=null
	lanterns=null
	rally=null
	covenant=null
	covert=null
	council=null
	homelife=null
	home_guard=null
	porter=null
	worship=null
	tidepools=null
	victory_line=""
	result_wait=.0
	final_t=.0
	opened=false
	photo=false
	# The save reader owns the visibility fence during a staged restore.
	if hud:hud.visible=!constructing and !(archive and archive.layers_held)
	mission=null
	if preview:
		stage_index=-1
		trial_run=false
		expedition=false
	if stage_index>=0:
		expedition=true
		repeat_seed=true
		map_seed=atlas.seed_for(stage_index)
	for u in units:u.target=-1
	if is_instance_valid(board):
		board.process_mode=Node.PROCESS_MODE_DISABLED
		board.queue_free()
	shake.clear()
	vignette.reset()
	dwellings=[]
	village=null
	construction=null
	tide=null
	twin=null
	fleet=null
	combat=null
	if crowd:crowd.forget()
	crowd=null
	scout=null
	casting=null
	keepout=null
	incantation=null
	omens=null
	board=Node3D.new()
	add_child(board)
	state="play"
	bridge_mark=0
	testing=false
	free_play=false
	kept_wood=0
	front=preview
	tracking=false
	mixbus.reset_stage()
	for n in ["score","shore","rise","rift","storm","heal","capture","hit","hitb","hut","death","click","clickb","walk","walkb","warn","opening","victory","defeat","danger","one","both","fall","risevoice","move1","move2","move3","move4","ready","ready2","ready3","train","lost","bridge","hitc","walkc","clickc","riseb","riftb","stormb","healb","captureb","hutb","deathb","warnb","miss","missb","launch","launchb","drums","drones","meteor","meteorb","quake","quakeb","mist","mistb"]:mixbus.get_clip(n)
	if !repeat_seed:
		map_seed=562 if OS.get_cmdline_user_args().has("--test-run") else int(Time.get_ticks_usec()+Time.get_unix_time_from_system()*1000.)%900000+100000
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("seed="):map_seed=clampi(arg.trim_prefix("seed=").to_int(),1,999999)
	repeat_seed=false
	seed(map_seed+176)

func make_globe():
	sight=null
	world=Planet.new()
	world.layout=map_seed
	world.long_map=expedition
	world.configure_campaign(stage_index)
	BASE=world.BASE
	RED=world.RED
	GATES=world.GATES
	BRIDGES=world.BRIDGES
	active_crossings=[]
	for ford in world.profile.get("channels",[0,1]):active_crossings.append(BRIDGES[ford])
	board.add_child(world)
	map_seed=world.layout
	tick_count=0
	archive.reset_timer(true)
	seed(map_seed+176)
	print("MAP SEED ",map_seed)
	fx=preload("res://sparks.gd").new()
	fx.g=world
	board.add_child(fx)
	preload("res://rites.gd").prepare_visuals(fx.bead)
	sky=WorldEnvironment.new()
	var env=Environment.new()
	env.background_mode=Environment.BG_SKY
	env.sky=Sky.new()
	env.sky.process_mode=Sky.PROCESS_MODE_REALTIME
	var mat=ShaderMaterial.new()
	mat.shader=preload("res://shader_variant.gd").pick("res://sky.gdshader",sky_looks())
	world.bind_sky(mat)
	env.sky.sky_material=mat
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("#ccdeff")
	env.ambient_light_energy=.43
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure=.87
	env.glow_enabled=true
	env.glow_blend_mode=Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_hdr_luminance_cap=4.8
	env.glow_hdr_scale=1.48
	var glow_weights=[.0,.38,.55,.31,.16,.067,.0]
	for level in 7:env.set_glow_level(level,glow_weights[level])
	env.glow_intensity=.45
	env.glow_bloom=.026
	env.glow_hdr_threshold=1.22
	env.ssao_enabled=true
	env.ssao_radius=.66
	env.ssao_intensity=2.71
	env.ssao_power=1.42
	env.ssao_detail=.72
	env.ssao_light_affect=.244
	env.ssil_radius=1.63
	env.ssil_intensity=.689
	env.ssil_sharpness=.87
	env.ssil_normal_rejection=.92
	sky.environment=env
	board.add_child(sky)
	sun=DirectionalLight3D.new()
	board.add_child(sun)
	sun.look_at(Vector3(.46,-.46,-.86),Vector3.UP)
	sun.light_energy=1.28
	sun.light_color=Color("#ffe2ba")
	sun.shadow_enabled=true
	sun.directional_shadow_max_distance=78.
	sun.shadow_bias=.062
	sun.shadow_normal_bias=.85
	sun.directional_shadow_blend_splits=true
	sun.light_angular_distance=0.
	sun.shadow_blur=1.5
	if Looks.on("light_shape"):
		# A disc of .6 degrees softens the tips but costs .9 ms, so the sun stays a point.
		sun.shadow_blur=.6
		sun.shadow_bias=.045
		env.ssao_radius=.45
		env.ssao_intensity=3.1
		env.ssao_light_affect=.16
	settings.apply_scene()
	# Sight supplies the terrain focus when the first play or flyby camera
	# is placed. Keep the 3D lens independent of every CanvasLayer.
	cam.attributes=CameraAttributesPractical.new()
	if DisplayServer.get_name()!="headless" and !lens_guard:
		# Built now, put on the camera only while a scene plays (cinema.gd).
		lens_guard=Compositor.new()
		lens_guard.compositor_effects=[preload("res://clean_pixels.gd").new()]
	units=[]
	_front_stances.clear()
	page_index=0
	roster={}
	next_unit_id=1
	flights=[]
	flight_nodes={}
	next_shot=1
	lab_sites=[]
	works=null
	chosen=[]
	groups={}
	ready_time=A.fresh()
	training=[]
	lodges=[]
	gates=[]
	step_bank=0.
	paused_tweens.clear()
	hp=480.
	elapsed=0.
	hold=0.
	wave=0
	ranked=0
	dead=0
	regen=0.
	next_wave=130.
	ai_timer=1.
	respawn=0.
	mana=96.
	player_count=0
	limit=12
	mp_winner=-1
	team_mana=[96.0,96.0]
	team_hp=[480.0,480.0]
	team_leader=[null,null]
	team_respawn=[0.0,0.0]
	team_ready_time=[A.fresh(),A.fresh()]
	team_training=[[],[]]
	team_regen=[0.0,0.0]
	team_limit=[12,12]
	team_count=[0,0]
	team_hold=[0.0,0.0]
	team_ranked=[0,0]
	team_lodges=[[],[]]
	lodges=team_lodges[local_team] if mp_active else team_lodges[0]
	constructions=[null,null]
	incantations=[null,null]
	castings=[null,null]
	armed=""
	hostile=0.
	marking=0.
	home_flash=0.
	hit_time=0.
	drag=null
	rotating=false
	focus=get_home(local_team)+(Vector2(3,-1) if local_team==0 else Vector2(-3,1))
	centre=focus
	yaw=0.
	bearing=0.
	zoom=25.
	distance=26.
	camera_step(.01)

func make_settlement():
	outposts=preload("res://outposts.gd").new(self)
	home_node=building("house",BASE,1.41,0,.0)
	for p in [BASE+Vector2(-2.95,-.85),BASE+Vector2(1.05,3.2)]:
		var b=building("house",p,1.045,0,p.angle_to_point(BASE)*-1+PI/2)
		team_lodges[0].append({"p":p,"node":b,"time":0.0})
	for p in [RED,RED+Vector2(3,1),RED+Vector2(-2.7,-1.7)]:
		var rb=building("house",p,1.28 if p==RED else .82,1,.28)
		if p!=RED:team_lodges[1].append({"p":p,"node":rb,"time":0.0})
	lodges=team_lodges[local_team] if mp_active else team_lodges[0]
	var sanctuaries=GATES+[world.CROWN,world.REACH] if expedition else GATES
	for i in sanctuaries.size():
		var p=sanctuaries[i]
		var b=building("shrine",p,1.47,0,-.18)
		var orb=fx.beacon(GOLD)
		gates.append({"p":p,"name":["West","East","Crown","Reach"][i],"node":b,"orb":orb,"v":0.,"own":0,"fight":false})
		orb.position=gate_heart(gates[-1])
	world.decorate()

func make_society():
	climate=preload("res://climate.gd").new(self)
	board.add_child(climate)
	aftermath=preload("res://aftermath.gd").new(self)
	water=preload("res://water_motion.gd").new(self)
	climate.setup()
	scout=preload("res://scout.gd").new(self)
	basin=preload("res://basin.gd").new(self)
	board.add_child(basin)
	basin.setup()
	rites=preload("res://rites.gd").new(self)
	board.add_child(rites)
	bodies=preload("res://bodies.gd").new(self)
	board.add_child(bodies)
	if expedition:
		village=preload("res://village.gd").new(self)
		board.add_child(village)
		village.setup()
		fleet=preload("res://fleet.gd").new(self)
		board.add_child(fleet)
	combat=preload("res://combat.gd").new(self)
	crowd=preload("res://crowd.gd").new(self)
	waypoints=preload("res://waypoints.gd").new(self)
	council=preload("res://watchfire.gd").new(self)
	homelife=preload("res://homelife.gd").new(self)
	home_guard=preload("res://home_guard.gd").new(self)
	rally=preload("res://muster_flag.gd").new(self)
	porter=preload("res://arrivals_gate.gd").new(self)
	covert=preload("res://turncoat.gd").new(self)
	marks=preload("res://waymarks.gd").new(self)
	board.add_child(marks)
	marks.boot()
	castings=[preload("res://casting.gd").new(self,0),preload("res://casting.gd").new(self,1)]
	casting=castings[local_team if mp_active else 0]
	keepout=preload("res://keepout.gd").new(self)
	incantations=[preload("res://incantation.gd").new(self,0),preload("res://incantation.gd").new(self,1)]
	incantation=incantations[local_team if mp_active else 0]
	sight=preload("res://sight.gd").new()
	sight.begin(self)
	flightlife=preload("res://flightlife.gd").new(self)
	lanterns=preload("res://sky_lanterns.gd").new(self)
	tidepools=preload("res://tidepools.gd").new(self)
	constructions=[null,null] if expedition else [preload("res://construction.gd").new(self,0),preload("res://construction.gd").new(self,1)]
	construction=constructions[local_team if mp_active else 0]
	works=preload("res://lab_works.gd").new(self)
	if DisplayServer.get_name()!="headless":sight.painter.shaders=focus_shaders

func muster(preview):
	if stage_index>=0:
		mission=preload("res://voyage.gd").new(self,atlas.entry(stage_index))
		mission.deploy()
	elif mp_active:
		# Symmetric PvP starting forces for Blue (Team 0) and Red (Team 1).
		team_leader[0]=spawn(BASE+Vector2(1.95,-1.5),0,true)
		for j in 7:spawn(BASE+Vector2(2.4+(j%3)*.84,-.38+floor(j/3.)*.92),0)
		team_leader[1]=spawn(RED+Vector2(-1.95,1.5),1,true)
		for j in 7:spawn(RED+Vector2(-2.4-(j%3)*.84,.38-floor(j/3.)*.92),1)
		if expedition:
			for side in 2:
				for j in 3:
					spawn(village.piles[side]+Vector2(-1.3,1.05-j*1.04),side,false,"hand")
		leader=team_leader[local_team]
	else:
		leader=spawn(BASE+Vector2(1.95,-1.5),0,true)
		team_leader[0]=leader
		for j in 7:spawn(BASE+Vector2(2.4+(j%3)*.84,-.38+floor(j/3.)*.92),0)
		for i in 2:
			for j in 2+i:spawn(GATES[i]+Vector2(1.75+j*.35,-.65+j*.9),1)
		for j in 3:
			var ru=spawn(RED+Vector2(-1+j*1.,2.55),1,j==1)
			if j==1:team_leader[1]=ru
		if expedition:
			for side in 2:
				for j in 3:
					spawn(village.piles[side]+Vector2(-1.3,1.05-j*1.04),side,false,"hand")
	sync_local_aliases()
	if expedition:
		tide=preload("res://tide.gd").new(self)
	else:
		twin=preload("res://twin_rival.gd").new(self)
	omens=preload("res://omens.gd").new(self)
	board.add_child(omens)
	omens.setup()
	worship=preload("res://worship.gd").new(self)
	worship.setup()
	if mission:mission.begin()
	if !preview:
		wildlife=preload("res://forest_pack.gd").new(self)
		covenant=preload("res://covenant.gd").new(self)
	outposts.fixed_end=outposts.next
	select_army(false)
	intro=6.
	if !preview:scout.board()
	if preview:
		state="menu"
		chosen.clear()
		flytime=0.
		flyby(0.)
	elif !archive.restoring:start_words()
	print("START homes to gates ",world.path(BASE,GATES[0]).size()," ",world.path(BASE,GATES[1]).size()," red ",world.path(RED,GATES[0]).size()," ",world.path(RED,GATES[1]).size()," props ",world.props.size())
# A mid mission beat: threats, clocks and saves stand still, then the same
# battle goes on. Without the scene file the callback runs at once.
func scene(id,finished:Callable=Callable()):
	var rows=(id if id is Array else [id]).filter(Cinema.has)
	if state!="play" or !Cinema.allowed() or !Looks.on("story_scenes") or rows.is_empty():
		if finished.is_valid():finished.call()
		return false
	cinema.chain(rows,finished)
	return true

var opened=false
func start_words():
	if stage_index>=0 and !opened:
		opened=true
		var first="open_m%02d"%(stage_index+1)
		# Mission 1 tells the night of the storm itself, and it does so every time.
		if scene([first],start_words):return
	opened=false
	select_army(false)
	var flags=OS.get_cmdline_user_args()
	if lesson and (!flags.has("--test-run") or flags.has("teaching")):
		expiry=.0
		lesson.restart()
		return
	if mission:
		inform(mission.hint(),10.)
		return
	inform("Cast Upwell on the gold ripple to raise a road.",8.)
	if expedition:inform("Light the marked gate before the tide turns.",8.)
	mixbus.say("longintro" if expedition else "opening",true)
var overflight
func flyby(dt):
	flytime+=dt
	if overflight==null or !is_instance_valid(overflight.w) or overflight.w!=world or overflight.revision!=world.revision:
		overflight=preload("res://overflight.gd").new(self)
	overflight.place(sight,flytime,dt)
	sky.environment.sky.sky_material.set_shader_parameter("origin",cam.position)
	world.tick(dt)
func pick_dir():
	var picker=FileDialog.new()
	picker.access=FileDialog.ACCESS_FILESYSTEM
	picker.file_mode=FileDialog.FILE_MODE_OPEN_DIR
	picker.use_native_dialog=true
	picker.title="Find Populous: The Beginning (CD, GOG or Steam)"
	add_child(picker)
	if pointer:pointer.suspend(picker)
	picker.dir_selected.connect(func(dir):
		store_id=install.select_folder(dir,settings.store)
		if store_id[0]=="":inform("Select the installed CD, GOG or Steam game folder.",7.)
		picker.queue_free())
	picker.canceled.connect(picker.queue_free)
	picker.popup_centered_ratio(.66)
func skin(m:MeshInstance3D,kind,side):
	var key=kind+str(side)
	if !mats.has(key):
		var dye=ShaderMaterial.new()
		dye.shader=load("res://team.gdshader")
		dye.set_shader_parameter("red",side==1)
		dye.set_shader_parameter("structure",kind=="house")
		dye.set_shader_parameter("read",Looks.on("unit_read"))
		dye.set_shader_parameter("crowd",Looks.on("crowd_life") and kind!="keeper")
		if kind=="house":dye.set_shader_parameter("lived",Looks.on("lived_in"))
		dye.set_shader_parameter("tall",.80 if kind=="keeper" else .52)
		if kind!="house":
			var occluded=ShaderMaterial.new()
			occluded.shader=load("res://hidden.gdshader")
			occluded.set_shader_parameter("color",FIRE if side==1 else (GOLD if kind=="keeper" else CYAN))
			occluded.set_shader_parameter("tactical",!photo)
			occluded.set_shader_parameter("thin",Looks.on("unit_read"))
			dye.next_pass=occluded
		dye.set_shader_parameter("dye",m.get_active_material(0).albedo_texture)
		mats[key]=dye
	m.material_override=mats[key]
# The light of a gate burns in the middle of its ring, not loose in the air above it.
func gate_heart(gate)->Vector3:
	if !is_instance_valid(gate.node):return world.spot(gate.p,1.15)
	return gate.node.transform*Vector3(.0,.79+.018*sin(elapsed*2.4),-.335)

func building(kind,p,size,side,angle,reserve=true):
	var large=kind=="house" and (p==BASE or p==RED)
	var node=asset("longhouse" if large else kind)
	board.add_child(node)
	var m=node.get_child(0)
	m.position.y=-m.get_aabb().position.y-.13
	if large:
		m.scale=Vector3(1.13,1.31,1.13)
		m.position.y=-m.get_aabb().position.y*1.31-.093
		var material=ShaderMaterial.new()
		material.shader=load("res://landscape.gdshader")
		material.set_shader_parameter("map",m.get_active_material(0).albedo_texture)
		material.set_shader_parameter("hull",true)
		material.set_shader_parameter("detail",1)
		material.set_shader_parameter("lived",Looks.on("lived_in"))
		material.set_shader_parameter("red",side==1)
		mats["hall"+str(side)]=material
		m.material_override=material
	elif kind=="house":skin(m,kind,side)
	node.transform=Transform3D(world.frame(p).rotated(world.up(p),angle).scaled(Vector3.ONE*size),world.spot(p))
	if kind=="house":preload("res://interiors.gd").furnish(self,node,"hearth" if large else "lodge")
	if reserve:world.block(p,size*.91)
	if reserve and kind=="house" and (!expedition or dwellings.size()>=6):
		outposts.register(node,p,"house",size,angle,side)
	if reserve and kind=="house" and dwellings.size()<6:
		dwellings.append({"p":p,"team":side,"node":node,"scale":size,"angle":angle})
	if kind=="house":
		var sites=PackedVector2Array()
		for o in world.occupied:
			if !(o[0] in GATES) and sites.size()<20:sites.append(o[0])
		var count=sites.size()
		sites.resize(20)
		world.sea_mat.set_shader_parameter("sites",sites)
		world.sea_mat.set_shader_parameter("site_count",count)
	return node
func spawn(point,team,hero=false,role="guardian"):
	var p=world.nearest(point)
	if p==null:return null
	var root=Node3D.new()
	board.add_child(root)
	var kind="keeper" if hero else "guard"
	var model=asset(kind+"run")
	root.add_child(model)
	model.scale=Vector3.ONE*(.46 if hero else .299)
	var halo=marks.unit(root)
	if Looks.on("unit_read") and role!="echo":Footing.under(root,world,.37 if hero else .25)
	var mesh=model.find_children("*","MeshInstance3D")[0]
	skin(mesh,kind,team)
	if role=="echo":
		mesh.material_override=mesh.material_override.duplicate()
		mesh.material_override.set_shader_parameter("echo",true)
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var player=model.get_node("AnimationPlayer")
	var lib=player.get_animation_library("")
	if !clips.has(kind):
		var walk=lib.get_animation("Running")
		walk.loop_mode=Animation.LOOP_LINEAR
		for pose in ["idle","cast"]:
			var extra=asset(kind+pose)
			var anim=extra.get_node("AnimationPlayer")
			var clip=anim.get_animation(anim.get_animation_list()[0]).duplicate()
			if pose=="idle":clip.loop_mode=Animation.LOOP_PINGPONG
			for i in clip.get_track_count():
				if clip.track_get_type(i)==Animation.TYPE_POSITION_3D and str(clip.track_get_path(i)).ends_with("Hips"):
					for k in clip.track_get_key_count(i):
						var val=clip.track_get_key_value(i,k)
						clip.track_set_key_value(i,k,Vector3(0,val.y,0))
			lib.add_animation(pose,clip)
			extra.free()
		preload("res://stride.gd").prepare(lib,hero,model)
		clips[kind]=lib
	elif !lib.has_animation("idle"):
		for pose in ["idle","cast"]:lib.add_animation(pose,clips[kind].get_animation(pose))
	player.speed_scale=settings.speed
	player.play("idle")
	var maxhp=190. if hero else (65. if (mp_active or team==0) else 59.)
	if role=="echo":
		maxhp=42.
		model.scale=Vector3.ONE*.278
	var u={"halo":halo,"node":root,"model":model,"anim":player,"p":p,"hp":maxhp,"max":maxhp,"team":team,"hero":hero,"yaw":.2 if team==0 else -1.,"route":PackedVector2Array(),"goal":p,"index":0,"cd":.15+.025*posmod(next_unit_id*19+map_seed*3,35),"cast":0.,"time":0.,"moving":false,"speed":0.,"raid":false,"delay":0.,"target":-1,"flash":0.,"rev":world.revision,"order":false,"stun":0.}
	u.trance=0
	u.panic=0
	u.home_phase=0
	u.home_goal=p
	u.kneel=0
	u.vow=0
	u.lit=.0
	u.id=next_unit_id
	if hero:
		u.spell_facing=u.yaw
		u.spell_left=.0
	next_unit_id+=1
	roster[u.id]=u
	u.body=mesh
	if Looks.on("crowd_life") and !hero and role!="echo":
		# From the stable id: the same person after a save, a fall or a boat.
		mesh.set_instance_shader_parameter("person",fposmod(u.id*.61803399,1.))
	u.role="navigator" if hero else role
	Covert.fresh_unit(u)
	u.ship=0
	u.gust=Vector2.ZERO
	u.chain={}
	u.air=.0
	bodies.prime(u)
	u.ward=false
	u.veil=false
	u.reveal=0.
	u.rally=0.
	u.clean=0.
	if expedition:
		village.setup_unit(u)
	combat.stats(u)
	units.append(u)
	if covert:covert.enlist(u)
	if role!="echo" and team in [0,1]:
		team_count[team]+=1
		if team==(local_team if mp_active else 0):player_count=team_count[team]
	place_unit(u)
	return u
# Only immutable placement values live here, never a soldier, animation or
# node. A changed position, yaw, terrain height or external pose invalidates
# the entry immediately. Boarding and recovering soldiers retain their rigs.
var _front_stances:Dictionary={}
func place_unit(u:Dictionary,ground:float=NAN):
	if u.ship or u.ragdoll or u.garrison:return
	if combat.army and combat.army.place(u,ground,tick_count):return
	var p:Vector2=u.p
	if is_nan(ground):ground=world.altitude(p)
	var actor_yaw:float=u.yaw
	var resting:bool=!u.moving and u.has("front") and u.flight_height==.0
	if resting:
		var previous=_front_stances.get(u.id)
		if previous and previous[0]==p and previous[1]==actor_yaw and previous[2]==ground and previous[3]==u.node.transform:return
	var basis:Basis=world.frame(p)
	var radius:float=world.R+maxf(.0,ground)+(.012+u.flight_height)
	var pose:=Transform3D(basis.rotated(basis.y,actor_yaw),basis.y*radius)
	u.node.transform=pose
	if resting:_front_stances[u.id]=[p,actor_yaw,ground,pose]
# --- Multiplayer & Symmetric Team Helpers ------------------------------------
func get_home(side:int)->Vector2:
	return RED if side==1 else BASE

func get_mana(side:int)->float:
	if !mp_active and side==0:return mana
	return team_mana[side]

func set_mana(side:int,val:float)->void:
	team_mana[side]=val
	if side==(local_team if mp_active else 0):mana=val

func get_hp(side:int)->float:
	if side==0:return hp
	if expedition and village:return village.red_health
	return team_hp[1]

func set_hp(side:int,val:float)->void:
	team_hp[side]=val
	if side==0:hp=val
	elif expedition and village:village.red_health=val

func get_leader(side:int):
	if !mp_active and side==0:return leader
	return team_leader[side]

func get_respawn(side:int)->float:
	if !mp_active and side==0:return respawn
	return team_respawn[side]

func get_ready_time(side:int)->Dictionary:
	if !mp_active and side==0:return ready_time
	return team_ready_time[side]

func get_training(side:int)->Array:
	if !mp_active and side==0:return training
	return team_training[side]

func get_limit(side:int)->int:
	if !mp_active and side==0:return limit
	return team_limit[side]

func get_unit_count(side:int)->int:
	if !mp_active and side==0:return player_count
	return team_count[side]

func get_incantation(side:int):
	if incantations.size()>side and incantations[side]!=null:return incantations[side]
	return incantation

func get_casting(side:int):
	if castings.size()>side and castings[side]!=null:return castings[side]
	return casting

func sync_local_aliases()->void:
	var me:int=local_team if mp_active else 0
	if !mp_active:
		team_mana[0]=mana
		team_hp[0]=hp
		team_leader[0]=leader
		team_respawn[0]=respawn
		team_ready_time[0]=ready_time
		team_training[0]=training
		team_limit[0]=limit
		team_count[0]=player_count
		team_hold[0]=hold
		team_ranked[0]=ranked
		return
	mana=team_mana[me]
	leader=team_leader[me]
	respawn=team_respawn[me]
	ready_time=team_ready_time[me]
	training=team_training[me]
	limit=team_limit[me]
	player_count=team_count[me]
	hold=team_hold[me]
	ranked=team_ranked[me]
	lodges=team_lodges[me]
	if castings.size()>me and castings[me]!=null:casting=castings[me]
	if incantations.size()>me and incantations[me]!=null:incantation=incantations[me]
	if constructions.size()>me:construction=constructions[me]

func mp_start_match(is_long:bool,seed_val:int,my_team:int)->void:
	if mp_lobby:mp_lobby.close_lobby()
	mp_active=true
	local_team=my_team
	expedition=is_long
	stage_index=-1
	repeat_seed=true
	map_seed=seed_val
	if port:
		await staged_match(false,false)
	else:
		new_match(false)
	if state=="play":
		focus=get_home(local_team)+(Vector2(3,-1) if local_team==0 else Vector2(-3,1))
		centre=focus
		zoom=25.
		distance=26.
		camera_step(.1)
		inform(("Blue Tribe" if local_team==0 else "Red Tribe")+"   /   Multiplayer match started!",5.)
	world_ready.emit()

func mp_toggle_pause_synced(side:int)->void:
	if !mp_active or !mp_session:return
	mp_session._synced_paused=!mp_session._synced_paused
	var who="Blue" if side==0 else "Red"
	inform((who+" paused the match.") if mp_session._synced_paused else (who+" resumed the match."),3.)

func mp_leave_match()->void:
	if mp_session:mp_session.disconnect_session()
	mp_active=false
	local_team=0
	return_to_title()

func _try_spy_direct(s,p)->bool:
	if !mp_active or !mp_session:return covert.direct(s,p)
	var crew=covert.band()
	if crew.is_empty():return false
	var pair=covert.aim(s,p)
	if pair.is_empty():return false
	mp_session.submit_command({"t":"spy_order","u":MpCommands.ids_of(chosen,local_team),"kind":pair[0],"tid":pair[1].id})
	return crew.size()==chosen.size()

func _try_watch_direct(s)->bool:
	if !mp_active or !mp_session:return combat.watch.direct(s)
	if chosen.is_empty():return false
	var t=combat.watch.pick(s)
	if t==null:return false
	if t.team<0:
		if t.gate>=0:send(gates[t.gate].p);return true
		return false
	if t.team==local_team and expedition:
		if !chosen.any(func(u):return u.role=="slinger"):return false
		mp_session.submit_command({"t":"watch_garrison","u":MpCommands.ids_of(chosen,local_team),"tower":t.id})
		return true
	if t.team==1-local_team:
		mp_session.submit_command({"t":"watch_garrison","u":MpCommands.ids_of(chosen,local_team),"tower":t.id})
		return true
	return false

func _try_wolf_direct(s)->bool:
	if !mp_active or !mp_session:return combat.direct_wolf(s)
	var wolf=combat.wolf_at(s)
	if !wolf:return false
	mp_session.submit_command({"t":"attack_wolf","u":MpCommands.ids_of(chosen,local_team),"wolf":wolf.id})
	return true

func select_army(talk=true,everyone=false):
	if rally:rally.blur()
	if scout:scout.deselect()
	if village:village.selected=0
	combat.watch.focused=0
	if fleet:fleet.deselect()
	var me=local_team if mp_active else 0
	chosen=units.filter(func(u):return u.team==me and u.hp>0 and !u.ship and !u.garrison and !u.reserved_watch and u.role!="echo" and (everyone or u.role not in ["hand","turncoat"]) and !(mission and mission.is_guest(u)))
	if talk and !chosen.is_empty():mixbus.pick("group",chosen.size(),true)
func inform(s,t=3.):
	notice=s
	expiry=t
func reject(s):
	inform(s,2.6)
	mixbus.fx("miss",.48,.33)
func order(u,p,manual=false)->bool:
	if u.drown>0. or u.garrison or u.home_phase or u.panic:return false
	if u.reserved_watch and p.distance_squared_to(u.goal)>.001:combat.watch.crew.cancel(u)
	var route=world.path(rally.departure(u) if rally else u.p,p)
	u.rev=world.revision
	if route.is_empty():
		u.order=false
		u.route=route
		u.index=0
		return false
	if covenant and u.role=="mender":covenant.interrupt(u)
	u.goal=p
	u.route=route
	u.index=0
	if manual and u.delay>.0:combat.stop_attack(u)
	if u==leader and casting and casting.id!="" and !p.is_equal_approx(casting.goal):casting.clear(false)
	u.order=manual
	if manual:u.erase("stay")
	if u.role=="turncoat" and covert:covert.rerouted(u,p)
	return true
# At the command boundary only. Simulation decisions and raw screen
# coordinates are deliberately not replayed as separate orders.
func trace_intent(op,p=null,id="",flag=false,target=0):
	if !journal_hook:return
	var journal=journal_hook.get_ref()
	if journal:journal.capture(self,op,p,id,flag,target)
func builders():
	if rally:rally.blur()
	if scout and expedition:scout.deselect()
	trace_intent("builders")
	if village:village.selected=0
	combat.watch.focused=0
	if !expedition:return
	if fleet:fleet.deselect()
	chosen=village.work_group(true,local_team)
	if chosen.is_empty():
		reject("No builders available on land." if village.hand_count[local_team] else "Train a builder with Alt + 2.")
		return
	mixbus.pick("group",chosen.size(),true)
	inform("Builders   /   Right-click timber, a site or a damaged building.",3.7)
func halt():
	if scout and scout.hold():return
	if mp_active and mp_session:
		if fleet and fleet.current:
			mp_session.submit_command({"t":"halt","craft":fleet.current})
			return
		var ids=MpCommands.ids_of(chosen,local_team)
		if !ids.is_empty():mp_session.submit_command({"t":"halt","u":ids})
		return
	trace_intent("halt")
	if village:village.selected=0
	if fleet and fleet.halt():return
	if leader in chosen:
		casting.clear()
		if incantation:incantation.interrupt()
	for u in chosen:
		if u.ship or u.garrison:continue
		if covenant and u.role=="mender":covenant.interrupt(u)
		if covert and u.role=="turncoat":covert.drop(u)
		waypoints.cancel(u)
		combat.unpin(u)
		if expedition:
			if fleet:fleet.release(u)
			if u.role=="hand":
				village.clear_job(u)
				u.auto_work=false
		u.index=0
		u.route=PackedVector2Array()
		u.order=false
		combat.stop_attack(u)
		u.goal=u.p
		u.speed=0.
		# Told to stay here: nobody wanders off to work or runs home to help.
		u.stay=u.p
		if u.has("front") and mission and mission.get("front"):mission.front.player_order(u)
	mixbus.fx("click",.28)
	inform("Holding here",1.3)
func foe_at(p,side=-1):
	var me=side if side>=0 else (local_team if mp_active else 0)
	var enemy=1-me
	var foe=null
	var kind="unit"
	var close=.68
	for o in units:
		if o.team!=enemy or o.ship or o.garrison or o.veil or o.untouchable or o.p.distance_to(p)>close:continue
		foe=o
		close=o.p.distance_to(p)
	if foe==null and fleet:
		foe=fleet.near_enemy(p,me,1.05,false)
		kind="craft"
	if foe==null:
		foe=combat.watch.near(p)
		if foe and int(foe.red)!=enemy:foe=null
		kind="tower"
	if foe==null and village:
		foe=village.nearby(p,enemy,.29)
		kind="site"
	if foe==null and !expedition and mp_active and p.distance_to(get_home(enemy))<1.45 and get_hp(enemy)>0.:
		foe=combat.hearth_red if enemy==1 else combat.hearth
		kind="hearth"
	return [kind,foe] if foe else []
func mark_foe(p,side=-1,unit_group=null):
	var pair=foe_at(p,side)
	return combat.direct(pair[0],pair[1],unit_group,side) if pair else false
func toggle_free_play():
	if !testing:return
	if free_play:
		end_free_play()
		inform("Unlock all off   /   Test tools still active",2.4)
	else:
		free_play=true
		mana=150.
		hp=480.
		ready_time=A.fresh()
		if village:
			kept_wood=village.wood[0]
			village.wood[0]=maxi(village.CAP,village.wood[0])
			village.shield_home()
		inform("All unlocked   /   Hearth protected   /   Free spells and construction",2.9)
	mixbus.fx("click",.32)
	hud.queue_redraw()

func end_free_play():
	if free_play and village:
		village.wood[0]=kept_wood
	free_play=false
	kept_wood=0

func send_to_settler(p):
	# Settlers behind the stakes of a sea cell have to be broken out first.
	if !chosen.is_empty() and worship and worship.cells.near(p)!=null and worship.send(p,false):return
	send(p,false,true)

func send(p,forced=false,meet=false):
	if scout and scout.selected:
		scout.dispatch(p)
		return
	if mp_active and mp_session:
		if !meet and fleet and fleet.current and chosen.is_empty():
			mp_session.submit_command({"t":"ferry_move","craft":fleet.current,"p":p})
			return
		var ids=MpCommands.ids_of(chosen,local_team)
		if ids.is_empty():
			reject("Drag over your people or click Army first.")
			return
		mp_session.submit_command({"t":"send","u":ids,"p":p,"f":forced,"m":meet})
		return
	trace_intent("send_settler" if meet else "send",p,"",forced)
	if basin.close(p):inform("The oracle relays spells 3, 7 and 9. Space returns home.");return
	if leader in chosen:casting.clear()
	if !meet and !chosen.is_empty() and worship and worship.send(p,forced):return
	if !meet and !forced and !chosen.is_empty() and mission and mission.has_method("send") and mission.send(p):return
	if !meet and fleet and fleet.intent(p):return
	if chosen.is_empty():
		reject("Drag over your people or click Army first.")
		return
	var at_gate=false
	for gate in gates:
		if !meet and p.distance_to(gate.p)<2.7:
			p=gate.p
			at_gate=true
			break
	if !at_gate and !forced and !meet:
		if (village and village.work_order(p)) or mark_foe(p):return
	if !at_gate and world.altitude(p)<.1:
		reject("Deep water. Use Upwell to raise a path.")
		return
	var accepted=0
	var anchor=p if at_gate or meet else waypoints.stance(p)
	var marker=p
	for i in chosen.size():
		var u=chosen[i]
		if u.ship:continue
		if mission and mission.is_guest(u):continue
		if fleet and fleet.keep_passage(u,p):continue
		waypoints.cancel(u)
		combat.unpin(u)
		if expedition:
			if fleet:fleet.release(u)
			if u.role=="hand":
				village.clear_job(u)
				u.auto_work=false
		var radial=Vector2.from_angle(2.4*i)*(1.85+minf(1.59,.094*i) if at_gate else .52*sqrt(i))
		var goal=p+radial
		if !at_gate:goal=anchor if i==0 else waypoints.stance(goal)
		var direct=forced or u.role in ["hand","turncoat"]
		if order(u,goal,direct) or (goal!=anchor and order(u,anchor,direct)):
			accepted+=1
			if u.has("front") and mission and mission.get("front"):mission.front.player_order(u)
			if !at_gate and chosen.size()==1:marker=u.goal
			if expedition:u.anchor=u.goal
	if accepted==0:
		reject("No land route yet. Raise the seabed across the gap.")
		return
	clickmark=marker
	marking=1.25
	mixbus.say("move")
	mixbus.pick("move")
	inform(("Meeting settlers" if meet else ("Moving" if forced else ("Securing the sun gate" if at_gate else "Attack move")))+"    /    "+str(accepted)+" moving",1.6)
func distance_gain(p):
	# A big fight asks this dozens of times a tick for one and the same view.
	if ear_tick!=tick_count or ear_at!=centre:
		ear_tick=tick_count
		ear_at=centre
		ear=world.spot(centre)
	return clampf(1.-(world.spot(p)-ear).length()/maxf(19.,distance*1.1),0.,1.)
var ear=Vector3.ZERO
var ear_at=Vector2.INF
var ear_tick=-1
func cancel_target():
	armed=""
	expiry=0.
func deck(page):
	trace_intent("deck",null,"",false,page)
	if page not in A.order(expedition):return
	cancel_target()
	page_index=page
	mixbus.fx("click",.3)
func can_arm(id,side=-1):
	var me=side if side>=0 else (local_team if mp_active else 0)
	if !A.ACTIONS.has(id):return "Unknown order."
	if id=="campfire":return "" if !chosen.is_empty() or side>=0 else "Select a group to keep watch."
	var item=A.ACTIONS[id]
	if stage_index>=0:
		var lock=atlas.why(id)
		if lock!="" and !(worship and worship.gifted(id)):return lock
	if worship:
		var hush=worship.why(id,me)
		if hush!="":return hush
	if item.kind=="boat" and fleet==null:return "No harbour available."
	if item.kind=="lab":
		if !testing or mp_active:return "Enable testing with Alt + P."
		if id=="tower" and Village.standing_lookouts(self,me)>=Village.LOOKOUT_LIMIT:return Village.LOOKOUT_FULL
		return ""
	if !A.allowed(id):return "Switched off in rules.cfg."
	if id in A.TOWN and !expedition and !(free_play and id in A.VILLAGE_ALL):return "Choose The Long Tide for settlement orders."
	if id=="work" and village.work_group(me!=local_team,me).is_empty():return "No builders available on land." if village.hand_count[me] else "Train a builder with Alt + 2."
	var lead=get_leader(me)
	var resp=get_respawn(me)
	var inc=get_incantation(me)
	if item.kind=="spell" and (resp>0 or lead==null or lead.hp<=0):return "Your navigator is returning."
	if item.kind=="spell" and lead.home_phase:return "Your navigator is returning home."
	if item.kind=="spell" and inc and inc.active():return "Wait for the current spell to land."
	if item.kind=="spell" and (lead.ship or lead.transport):return "Land your navigator before casting."
	if item.kind=="spell" and (lead.ragdoll or lead.air>.0 or lead.stun>.0 or lead.garrison or lead.debark>0. or lead.drown>0.):return "Wait for your navigator to recover."
	var held=item.kind=="spell" and worship!=null and worship.held(id,me)
	if !testing and !held and get_mana(me)<light_cost(id,me):return "You need "+str(light_cost(id,me))+" light."
	if !testing and !held and get_ready_time(me)[id]>0:return "Still recharging."
	if item.kind=="train":
		var q=get_training(me)
		var cnt=get_unit_count(me)
		var lim=get_limit(me)
		var rescue=expedition and id=="hand" and village.hand_count[me]==0 and !q.any(func(job):return job.role=="hand")
		if cnt+q.size()+int(resp>0)>=96:return "Your company is at full strength."
		if !rescue and cnt+q.size()+int(resp>0)>=(96 if testing else lim):return "No free beds. Expand your village."
		if q.size()>=5:return "The hearth queue is full."
	if expedition:return village.requirement(id,me)
	return ""
func light_cost(id,side=0)->int:
	return Boatyard.light(self,id,side)
func charge(id,side=-1):
	var me=side if side>=0 else (local_team if mp_active else 0)
	if lesson and lesson.active and me==0:lesson.did(id)
	if testing:return
	var item=A.ACTIONS[id]
	if worship:worship.stores.last=""
	if item.kind=="spell" and worship and worship.held(id,me):
		worship.stores.last=worship.stores.take(me,id)
		return
	get_ready_time(me)[id]=item.cool
	set_mana(me,get_mana(me)-light_cost(id,me))
	if expedition:village.wood[me]-=item.get("wood",0)
func refund(id,side=-1):
	if mp_active and side<0 and mp_session:
		mp_session.submit_command({"t":"refund","id":id})
		return
	var me=side if side>=0 else (local_team if mp_active else 0)
	trace_intent("refund",null,id)
	var q=get_training(me)
	for j in range(q.size()-1,-1,-1):
		var job=q[j]
		if job.role!=id:continue
		q.remove_at(j)
		var prev=get_mana(me)
		set_mana(me,minf(150.,prev+job.light))
		if expedition:village.wood[me]+=job.wood
		if me==local_team:
			inform("%s cancelled   /   %d light returned"%[A.ACTIONS[id].title,roundi(get_mana(me)-prev)]+("   /   %d timber"%job.wood if job.wood else ""))
			mixbus.fx("click",.46)
		return
	if me==local_team:reject("No "+A.ACTIONS[id].title.to_lower()+" queued.")
func arm(id):
	trace_intent("arm",null,id)
	if armed==id:
		cancel_target()
		return
	var why=can_arm(id)
	if why!="":
		reject(why)
		return
	var item=A.ACTIONS[id]
	armed=""
	if item.kind=="train":
		if mp_active and mp_session:
			mp_session.submit_command({"t":"train","id":id,"prod":rally.source_id(id,local_team) if rally else 0})
			return
		charge(id)
		training.append({"role":id,"producer":rally.source_id(id),"left":.075 if testing else item.duration,"light":0 if testing else item.light,"wood":item.get("wood",0) if expedition and !testing else 0})
		mixbus.fx("click",.55)
		inform(item.title+" training   /   "+str(training.size())+" in queue")
		return
	if item.kind=="order":
		if mp_active and mp_session:
			mp_session.submit_command({"t":"work_call"})
			return
		if scout:scout.deselect()
		village.selected=0
		village.call_to_work()
		return
	if id=="slack":
		# There is nothing to aim. The sea chooses the ground.
		armed=""
		if mp_active and mp_session:
			mp_session.submit_command({"t":"cast","id":"slack"})
			return
		if leader.ship:reject("Bring your navigator ashore first.")
		else:apply_cast(id,leader.p)
		return
	armed=id
	mixbus.fx("click",.45)
	expiry=0.

func reason(p,id,side=-1):
	var me=side if side>=0 else (local_team if mp_active else 0)
	if p==null:return "Aim at the world."
	var why=can_arm(id,me)
	if why!="":return why
	var item=A.ACTIONS[id]
	if id=="campfire":return council.reason(p) if council else "Choose a place after landing."
	if item.kind in ["build","lab","boat"] and !(expedition and item.kind=="build") and omens.reserved(p,item.radius):return "Leave room around the settlers."
	if item.kind=="lab" or (testing and id=="lodge" and !expedition):
		if !world.edits.is_empty():return "Wait for the earth to settle."
		if world.altitude(p)<.29:return "Choose a dry building site."
		if !world.build_ground(p,id):return "Choose level ground under the whole tower." if id=="tower" else "Find flatter ground."
		for pair in world.occupied:
			if p.distance_to(pair[0])<item.radius+pair[1]+.07:return "Leave room around existing buildings."
		for u in units:
			if !u.ship and u.p.distance_to(p)<item.radius+.23:return "Choose a site clear of people."
		return ""
	var lead=get_leader(me)
	var cast_obj=get_casting(me)
	if item.kind=="spell":
		if !testing and basin.close(p):
			return "" if item.get("relay",false) else "The oracle relays Skyfire, Firestorm and Miasma."
		if !testing and lead and p.distance_to(lead.p)>item.range+cast_obj.MAX_WALK:return "Out of reach. Bring your navigator closer."
		return spell_site(p,id,me)
	elif item.kind=="boat":return fleet.reason(p,id,me)
	elif expedition:return village.reason(p,id,me)
	elif id=="lodge":
		if !world.edits.is_empty():return "Wait for the earth to settle."
		if p.distance_to(get_home(me))>11.:return "Build within 11 steps of your hearth."
		if world.altitude(p)<.52:return "Build on dry level land."
		if !world.build_ground(p,id):return "Find flatter ground."
		for b in world.occupied:
			if p.distance_to(b[0])<b[1]+1.5:return "Leave room around other buildings."
		for u in units:
			if !u.ship and p.distance_to(u.p)<1.15:return "Clear your followers from the site."
		for b in world.props:
			if b.p.distance_to(p)<1.3:return "Find a clearing."
		var cons=constructions[me] if constructions.size()>me else construction
		if cons:return cons.preview(p)
	return ""

# A target can disappear, sink, or become occupied during the chant.
# Repeat the world checks at launch without billing the cast a second time.
func spell_site(p,id,side=-1):
	var me=side if side>=0 else (local_team if mp_active else 0)
	if mission and mission.has_method("forbids"):
		var no=mission.forbids(id,p)
		if no!="":return no
	if basin.close(p) and A.ACTIONS[id].get("relay",false):return ""
	if id in A.OMENS:return omens.valid(id,p,me)
	if id in A.RITES:return rites.valid(id,p,me)
	return keepout.why(id,p,me) if keepout.shapes(id) else ""

func place_lab(p,id,angle,restoring=false):
	if !restoring and !world.build_ground(p,id):return false
	if id=="tower" and !restoring and Village.standing_lookouts(self,0)>=Village.LOOKOUT_LIMIT:return false
	var item=A.ACTIONS[id]
	if id=="tower":climate.lookout(p)
	else:
		var art=climate.draw_asset(item.model,p,item.scale,angle)
		outposts.register(art,p,{"longhouse":"hall","fence":"stockade"}.get(id,id),item.scale,angle,0,id!="fence",true)
		if id!="fence":world.block(p,item.radius)
	lab_sites.append({"p":p,"id":id,"angle":angle})
	world.revision+=1
	return true

func invoke(p):
	trace_intent("invoke",p,armed)
	var id=armed
	if id=="":return
	if mp_active and mp_session:
		var cmd={"t":"cast","id":id,"p":p}
		if id=="campfire":cmd["u"]=MpCommands.ids_of(chosen,local_team)
		mp_session.submit_command(cmd)
		armed=""
		return
	if p!=null and id=="upwell":
		for ford in active_crossings:
			if ford.distance_to(p)<keepout.RIPPLE:p=ford
	var why=reason(p,id)
	if why!="":
		if mission and mission.has_method("turned_away"):mission.turned_away(id,p)
		reject(why)
		return
	var item=A.ACTIONS[id]
	if item.kind=="spell":
		if casting.distant(id,p):
			casting.begin(id,p)
			return
		casting.clear()
	armed=""
	apply_cast(id,p)
# Platforms render above the ground. Use the actual actor height for the
# flash, while the radius and HP stay entirely on the simulation clock.
func effect_height(u,at):
	if u.garrison:
		return .28+maxf(.0,u.node.position.length()-world.spot(at).length())
	return .28+bodies.target_height(u,at)

func bloom(p,side=0):
	var radius=A.ACTIONS.bloom.radius
	var neo=fx.kit!=null and fx.kit.cast("bloom",p,Vector2.RIGHT,side)
	for u in units:
		if u.ship or u.team!=side:continue
		var at=bodies.target_point(u)
		if at.distance_squared_to(p)>radius*radius:continue
		u.hp=minf(u.max,u.hp+58.)
		if !neo:fx.casting.grace(fx,u,Color("65ffa4"),1)
	fx.hushed=neo
	fx.ritual(p,3,radius)
	if side==0:mixbus.hero("heal",p)
	else:mixbus.spot("heal",p,.67,.34)
	fx.burst(p,Color("#80ffbc"),.81,10)
	fx.hushed=false

func aim_ritual(u,p,id="",travel=.0):
	# A turn is part of the cast windup. Hold the final heading long enough
	# to finish even a full 180-degree pivot on the fixed simulation clock.
	u.spell_facing=PI/2-(p-u.p).angle() if p.distance_to(u.p)>.2 else u.yaw
	u.spell_left=.31
	if id!="":fx.casting.release(fx,u,p,id,travel)

func apply_cast(id,p,side=-1):
	var me=side if side>=0 else (local_team if mp_active else 0)
	if id=="campfire":
		if council:council.post(p)
		return
	var item=A.ACTIONS[id]
	if item.kind=="lab":
		if !world.build_ground(p,id) or id=="tower" and Village.standing_lookouts(self,me)>=Village.LOOKOUT_LIMIT:
			if me==local_team:reject(Village.LOOKOUT_FULL if world.build_ground(p,id) else "Find flatter ground.")
			return
		works.begin(p,id,yaw)
		if scout:scout.deselect()
		mixbus.fx("hut")
		inform(item.title+" goes up",1.3)
		return
	if item.kind=="boat":
		if fleet.launch(p,id,me):
			if scout and me==local_team:scout.deselect()
			charge(id,me)
		return
	if !expedition and id=="lodge":
		var cons=constructions[me] if constructions.size()>me else construction
		if cons and cons.place(p,item.duration,testing):
			if scout and me==local_team:scout.deselect()
			charge(id,me)
		return
	if expedition and item.kind in ["build","upgrade"]:
		if village.place(p,id,me):
			if scout and me==local_team:scout.deselect()
			charge(id,me)
			if me==local_team:
				combat.watch.focused=0
				if fleet:fleet.deselect()
		return
	if item.kind=="spell":get_incantation(me).begin(id,p)
	else:charge(id,me)

func resolve_spell(id,p,origin,side=0):
	if mission and mission.spell_landed(id,p)==true:return
	fx.hushed=fx.kit!=null and fx.kit.takes(id)
	_resolve_spell(id,p,origin,side)
	fx.hushed=false

func _resolve_spell(id,p,origin,side=0):
	var item=A.ACTIONS[id]
	var enemy=1-side
	if basin.has_method("muster") and basin.close(p):basin.muster()
	if id=="slack":
		worship.slack.begin(side)
		return
	if id in A.OMENS:
		omens.cast(id,p,side)
		return
	if id in A.RITES or id=="miasma":
		rites.cast(id,p,origin,side)
		return
	match id:
		"upwell","undertow":
			var raise_land=id=="upwell"
			var bridge=world.reshape(p,raise_land,origin)
			shake.hit("bridge" if bridge!=null else id,p)
			aftermath.mark(p,"wash",2.32,p-origin,.70 if raise_land else .96)
			if bridge!=null:climate.spray(p,bridge)
			else:
				fx.kit.cast(id,p,p-origin,side,null,{"bridge":false})
				fx.ritual(p,0 if raise_land else 1,item.radius)
			fx.burst(p,GOLD if raise_land else CYAN,1.55)
			if side==local_team:
				mixbus.hero("rise" if raise_land else "rift",p)
				if raise_land and !mixbus.calls.playing:mixbus.say("risevoice")
				inform("The seabed rises" if raise_land else "The tide rushes in",1.45)
		"skyfire":
			if !climate.strike(p):fx.thunder(p)
			climate.flash=.91
			climate.thunderlight(p)
			aftermath.mark(p,"lightning",1.82,p-origin)
			shake.hit("skyfire",p)
			bodies.blast(p,1.48,54.,Vector2.ZERO,side,false,true,null,"skyfire")
			if basin.close(p):basin.strike(p,item.radius,56.)
			fx.ritual(p,2,item.radius)
			if side==local_team:mixbus.hero("storm",p,.85)
			if wildlife:wildlife.blast(p,item.radius,56.,4.4,"skyfire",.9)
			for u in units.duplicate():
				if u.ship or u.team!=enemy:continue
				var at=bodies.target_point(u)
				if at.distance_to(p)<item.radius:
					u.stun=1.6
					bodies.burst(u,p,4.35,1.16,.71,"skyfire")
					hurt(u,56.,false,(at-p).normalized(),"shock")
			if side==local_team:inform("Skyfire   /   Lightning strike",1.7)
		"bloom":
			bloom(p,side)
			if side==local_team:inform("Bloom   /   Healing wave",1.7)
		"firestorm":
			climate.firestorm(p,side)
			if side==local_team:
				mixbus.hero("meteor",p,.81)
				inform("Firestorm   /   Falling embers",2.)
		"earthquake":
			var tear=world.fracture(p,(p-origin).angle())
			world.fault_glow=.0 if fx.hushed else 1.
			fx.kit.cast(id,p,tear)
			climate.quake(p,origin,side)
			shake.hit("quake",p,1.,p-origin)
			if side==local_team:
				mixbus.hero("quake",p,.79)
				inform("Earthquake   /   Molten fault",2.)

func by_id(id):
	return roster.get(id)
func fade_echo(u):
	u.hp=0.
	roster.erase(u.id)
	waypoints.cancel(u)
	units.erase(u)
	u.target=-1
	u.halo.visible=false
	fx.burst(u.p,Color("ffcc75"),.74,9)
	var t=board.create_tween()
	t.tween_property(u.model,"scale",Vector3.ONE*.005,.26)
	t.tween_callback(u.node.queue_free)

func contact(p,cause,velocity,weight,h=.0):
	if !rites or !rites.get("contacts"):return false
	return rites.contacts.hit(p,cause,velocity,weight,h)
func hurt(u,amount,pierce=false,velocity=Vector2.ZERO,cause="impact"):
	if u.hp<=0 or state!="play" or u.ship:return
	if worship and worship.slack.on and (u.hero or worship.slack.frozen(u)):return
	u.hp-=amount*(.5 if u.ward and !pierce else 1.)
	if mission and mission.is_guide(u) and u.drown<=.0:u.hp=maxf(1.,u.hp)
	if covenant and amount>0.:covenant.interrupt(u)
	if u.kneel and worship:worship.hurt(u)
	u.flash=.18
	if u.ward and fx.kit:fx.kit.struck(bodies.target_point(u))
	var at=bodies.target_point(u)
	var gain=distance_gain(at)
	if cause in ["wave","tsunami"]:shake.hit("wash",at)
	if u.drown<=.0:
		if u.hp>.0 and !u.ragdoll and !u.ship and combat.has_method("flinch"):combat.flinch(u,amount,velocity,cause)
		mixbus.wound(at,u.id,cause)
		if gain>.12:
			var height=effect_height(u,at)
			var teeth=wildlife.jaws if cause=="bite" and wildlife else null
			if teeth!=null:fx.nip(teeth,-velocity)
			elif !contact(at,cause,velocity,.92,height) and u.air<=.0:fx.burst(at,FIRE if u.team==0 else GOLD,.268,4,height)
	if u.hp>0:
		if covert and amount>0. and u.role=="turncoat":covert.wounded(u)
		return
	if u.role=="echo":fade_echo(u);return
	if u.garrison or u.reserved_watch:combat.watch.crew.casualty(u)
	if expedition:
		village.disengage(u)
		if fleet:fleet.release(u)
	roster.erase(u.id)
	u.target=-1
	dead+=int(u.get("home_team",u.team)==1-local_team)
	var home_side=u.get("home_team",u.team)
	if home_side in [0,1] and !u.get("mustered",false):
		team_count[home_side]=maxi(0,team_count[home_side]-1)
		if home_side==(local_team if mp_active else 0):player_count=team_count[home_side]
	chosen.erase(u)
	waypoints.cancel(u)
	units.erase(u)
	u.halo.visible=false
	if u.home_phase:
		u.home_phase=0
		omens.view.return_scale(u)
	if u.hero:
		var side=u.team
		if mp_active or side==0:
			var c_obj=get_casting(side)
			if c_obj:c_obj.clear(false)
			var inc_obj=get_incantation(side)
			if inc_obj:inc_obj.interrupt()
			team_respawn[side]=14.
			if side==(local_team if mp_active else 0):
				respawn=14.
				mixbus.say("fall",true)
				if armed!="" and A.ACTIONS[armed].kind=="spell":cancel_target()
				if worship:worship.fell(u)
				else:inform("Navigator returning in 14 seconds. Protect the hearth!",5.)
			elif worship:worship.fell(u)
		elif worship:worship.fell(u)
	mixbus.spot("fallen",at,.34,.51,u.id)
	if rally and u.get("egress"):rally.cancel(u,true)
	bodies.kill(u,velocity,cause)
	Footing.release(u.node)
func choose_target(u):
	if u.role in ["echo","hand"]:return null
	var enemy=null
	var vision=5.1 if u.hero else 3.65
	var reach=vision
	for o in units:
		if o.team==u.team or o.ship or o.garrison or o.hp<=0:continue
		var d=o.p.distance_to(u.p)
		if o.veil and d>1.45:continue
		if o.role=="echo" and d<vision:return o
		if d<reach:
			enemy=o
			reach=d
	return enemy
# Flying objects have no scene references in the simulation. A restored
# or paused shot appears at the same point on the same arc.
func shoot(u,target):
	u.foe_type="unit" if target else "hearth"
	combat.start(u,target if target else combat.hearth)
func release(u):
	combat.strike(u)
func bolt(p,q,c,target,damage,h,kind="bolt"):
	return combat.arrows.standalone(p,q,c,target,damage,h,kind)
func add_flight(f):
	f.serial=next_shot
	next_shot+=1
	flights.append(f)
func aim_meteor(f):
	for t in climate.towers:
		if t.p.distance_to(f.q)<.86:
			f.h=t.height
			f.q=t.p
			break
	f.to=world.spot(f.q,f.h)
	f.from=f.to+world.frame(f.q)*Vector3(.187,1.,.04).normalized()*13.8
func step_flights(dt):
	for i in range(flights.size()-1,-1,-1):
		var f=flights[i]
		f.age+=dt
		if f.age<0:continue
		if f.kind=="fissure":
			flights.remove_at(i)
			climate.fissure(f.q)
			continue
		if f.kind=="rock" and !f.has("from"):aim_meteor(f)
		if f.has("arm"):combat.arrows.step(f)
		if f.age<f.duration:continue
		if flight_nodes.has(f.serial):
			if f.kind=="rock":fx.casting.touchdown(fx,flight_nodes[f.serial],f)
			flight_nodes[f.serial].queue_free()
			flight_nodes.erase(f.serial)
		flights.remove_at(i)
		if f.kind=="rock":
			climate.impact(f.q,f.h,f.get("side",0))
			continue
		combat.arrows.landed(f)
func draw_flights():
	for f in flights:
		if f.age<0. or !f.has("from"):continue
		if f.kind!="rock":
			combat.arrows.draw(f)
			continue
		var group=flight_nodes.get(f.serial)
		if group==null:
			group=Node3D.new()
			board.add_child(group)
			flight_nodes[f.serial]=group
			group.basis=Basis(Quaternion(Vector3.UP,(f.from-f.to).normalized()))
			if fx.kit.takes("firestorm"):fx.kit.script_of("firestorm").meteor(fx.kit,f)
			else:fx.casting.rock(fx,group,f.serial)
		var t=clampf((f.age+minf(.024,step_bank))/f.duration,.0,1.)
		group.position=f.from.lerp(f.to,t)
		fx.casting.rock_pose(group,t,f.serial)
func step_unit(u:Dictionary,dt:float):
	# One in seven on diagnostics only. A prime interval samples both phases
	# of a staggered formation without charging every actor for profiling.
	var probe:int=Time.get_ticks_usec() if combat.profile_enabled and (tick_count+u.id)%7==0 else 0
	if u.reveal!=.0:u.reveal=maxf(0.,u.reveal-dt)
	if u.rally!=.0:u.rally=maxf(0.,u.rally-dt)
	if u.clean!=.0:u.clean=maxf(0.,u.clean-dt)
	var haste:float=1.38 if u.rally>0. else 1.
	if u.cd!=.0:u.cd=maxf(0,u.cd-dt*haste)
	if u.cast!=.0:u.cast=maxf(0,u.cast-dt)
	if u.hero and u.get("spell_left",.0)>.0:
		u.spell_left=maxf(.0,minf(u.cast,u.spell_left-dt))
	if u.stun!=.0:u.stun=maxf(0,u.stun-dt)
	if u.flash!=.0:u.flash=maxf(0,u.flash-dt)
	if u.panic:u.panic-=1
	if u.ship or u.garrison or (u.air>.0 and bodies.flying(u,dt)):return
	if rally and u.get("egress") and rally.walk_out(u,dt):return
	if expedition and u.debark>0.:
		fleet.art.land_step(u,dt)
		return
	# A stationary fighter needs one height sample for both immersion
	# and placement. Any actual displacement requires a fresh sample.
	var initial:Vector2=u.p
	var ground:float=world.altitude(initial)
	if bodies.submerged(u,dt,ground) or u.ragdoll:return
	if u.home_phase:return
	if worship and worship.slack.on and worship.slack.frozen(u):
		if u.anim.current_animation=="Running":combat.idle(u,.3)
		place_unit(u,ground)
		return
	if probe:probe=_sim_bucket("u_entry",probe)
	if u.stun>0 and u.delay>0:combat.stop_attack(u)
	if u.delay>0:
		u.delay-=dt
		if u.delay<=.00001:
			u.delay=.0
			combat.strike(u)
	if !world.passable(u.p) and u.get("yard",-9)<tick_count-1:combat.ashore(u,dt,ground)
	if u.rev!=world.revision:
		u.rev=world.revision
		if u.index<u.route.size():order(u,u.goal,u.order)
	if u.role=="mender" and covenant and covenant.hold(u,dt):return
	if probe:probe=_sim_bucket("u_terrain",probe)
	var enemy=null if u.panic>0 or u.kneel else combat.targets(u,dt)
	if probe:probe=_sim_bucket("u_choose",probe)
	var fighting:bool=enemy!=null
	var moving:bool=!fighting and u.cast<=.04 and u.stun<=0 and u.index<u.route.size()
	var heading:float=u.yaw
	var previous:Vector2=u.p
	if fighting:hostile=4.5
	if moving:
		var step:Vector2=u.route[u.index]
		var diff:=step-previous
		if diff.length()>.02:heading=PI/2-diff.angle()
		u.speed=move_toward(u.speed,(1.48 if u.panic else (1.10 if u.team==0 else .99))*haste,dt*6.8)
		if mission and !u.has("front") and mission.is_guide(u):u.speed=minf(u.speed,mission.escort_speed())
		var next_pos:Vector2=combat.pass_step(u,step,dt*u.speed)
		u.p=next_pos
		if previous.distance_squared_to(next_pos)>.000002:heading=PI/2-(next_pos-previous).angle()
		if climate.state.z>.32:world.foot(u)
		if u.route[u.index].distance_to(next_pos)<.025:
			u.index+=1
			if u.index>=u.route.size():u.order=false
		if mixbus.has_method("foot"):mixbus.foot(u)
		elif u.team==0:mixbus.spot("walk",u.p,.095,1.44,u.id)
	elif fighting and u.stun<=0:
		heading=combat.facing(u,enemy)
		if u.cd<=0 and u.cast<=0 and abs(angle_difference(u.yaw,heading))<.22:
			combat.start(u,enemy)
	if !moving and u.speed!=.0:u.speed=0.
	if u.hero and u.get("spell_left",.0)>.0:heading=u.spell_facing
	if u.stun<=0 and u.yaw!=heading:u.yaw=rotate_toward(u.yaw,heading,dt*12.5)
	if probe:probe=_sim_bucket("u_drive",probe)
	if u.cast<=.05:combat.travel_pose(u,moving,fighting,previous,dt)
	if u.moving!=moving:u.moving=moving
	if probe:probe=_sim_bucket("u_pose",probe)
	if !moving and u.delay<=0.:
		combat.separate(u,dt)
	if council and u.chain.has("fire"):council.pose(u,dt)
	if u.kneel and worship:worship.vigils.hold(u,dt)
	if probe:probe=_sim_bucket("u_avoid",probe)
	place_unit(u,ground if initial==u.p else NAN)
	if probe:combat.sampled("u_place",probe)
func capture(dt):
	var owned=0
	var owned_red=0
	var army=combat.army
	if army:army.sync()
	for gate in gates:
		var people=0
		var foes=0
		if army:
			var there:Vector2=army.people(gate.p)
			people=int(there.x)
			foes=int(there.y)
		else:for u in units:
			if u.p.distance_to(gate.p)<3.95 and !u.untouchable and !u.ship and !u.ragdoll and !u.garrison and !u.panic and !u.home_phase and u.role!="echo" and u.air<=.0 and u.debark<=.0 and u.hp>0. and u.drown<=.0:
				if u.team==0:people+=2 if u.hero else 1
				else:foes+=2 if u.hero else 1
		gate.fight=people>0 and foes>0
		if foes==0 and people>0:gate.v=minf(1.,gate.v+dt*minf(4,people)*.033)
		elif people==0 and foes>0:gate.v=maxf(-1.,gate.v-dt*minf(4 if mp_active else 3,foes)*(.033 if mp_active else .028))
		var prev=gate.own
		if gate.v==1.:gate.own=1
		if gate.v==-1.:gate.own=-1
		if (gate.own==1 and gate.v<=0) or (gate.own==-1 and gate.v>=0):gate.own=0
		if prev!=gate.own or gate.own==(1-2*local_team):mixbus.gate_state(gate.p,prev,gate.own,people,foes)
		if gate.own==1:owned+=1
		elif gate.own==-1:owned_red+=1
		var mine_own=1-2*local_team
		var my_here=people if local_team==0 else foes
		var foe_here=foes if local_team==0 else people
		if gate.own==mine_own:
			if foe_here>0 and my_here==0 and !gate.get("alert",false):
				mixbus.say("watch",true)
				inform(gate.name+" gate under attack. Send defenders!",3.)
				gate.alert=true
			if foe_here==0:gate.alert=false
		var col=CYAN if gate.own==1 else (FIRE if gate.own==-1 else GOLD)
		gate.orb.position=gate_heart(gate)
		if prev!=gate.own:
			gate.orb.material_override=fx.gate_light(col)
			fx.burst(gate.p,col,1.5)
			if gate.own!=0:fx.ritual(gate.p,4,3.8)
	team_ranked[0]=owned
	team_ranked[1]=owned_red
	if expedition:
		ranked=team_ranked[local_team if mp_active else 0]
		return
	var my_owned=team_ranked[local_team if mp_active else 0]
	if ranked!=my_owned:
		if my_owned>ranked:
			mixbus.say("both" if my_owned==2 else "one",true)
			inform("Hold both sun gates for 65 seconds." if my_owned==2 else "One gate lit. Capture the second.",4.)
		else:
			mixbus.say("lost",true)
			inform("A sun gate went dark!",3.5)
		ranked=my_owned
	team_hold[0]=team_hold[0]+dt if owned==2 else 0.
	team_hold[1]=team_hold[1]+dt if owned_red==2 else 0.
	hold=team_hold[local_team if mp_active else 0]
func completed_lodges(side=-1):
	var me=side if side>=0 else (local_team if mp_active else 0)
	if expedition:return village.completed_lodges[me]
	var ready=0
	var list=team_lodges[me] if team_lodges.size()>me else lodges
	for l in list:
		if l.time<=.0:ready+=1
	return ready
func light_income(side=-1):
	var me=side if side>=0 else (local_team if mp_active else 0)
	var cnt=get_unit_count(me)
	var rnk=team_ranked[me] if mp_active else ranked
	return tide.income(cnt,village.completed_lodges[me],rnk) if expedition and tide else .44+.045*cnt+.105*completed_lodges(me)+.3*rnk
# Private performance counters. Keep timings outside game state and exclude
# the reporting overhead from the following bucket. Disabled during play.
func _sim_bucket(label:String,began:int)->int:
	combat.sampled(label,began)
	return Time.get_ticks_usec()

func sim(dt):
	var perf_stamp:int=Time.get_ticks_usec() if combat.profile_enabled else 0
	tick_count+=1
	elapsed+=dt
	if climate:climate.sim_step(dt)
	ai_timer-=dt
	intro-=dt
	marking-=dt
	home_flash-=dt
	hostile-=dt
	mixbus.hot=hostile>0 or home_flash>0
	world.tick(dt)
	if scout:scout.step(dt)
	aftermath.step(dt)
	if perf_stamp:perf_stamp=_sim_bucket("s_world",perf_stamp)
	if mp_active:
		for c_obj in castings:
			if c_obj:c_obj.step()
	else:
		casting.step()
	rites.step(dt)
	omens.step(dt)
	water.step(dt)
	if perf_stamp:perf_stamp=_sim_bucket("s_spells",perf_stamp)
	step_flights(dt)
	if perf_stamp:perf_stamp=_sim_bucket("s_flights",perf_stamp)
	if mp_active:
		for side in 2:
			var rt=team_ready_time[side]
			for i in rt:rt[i]=maxf(0.,rt[i]-dt)
			team_mana[side]=minf(150.,team_mana[side]+(worship.income(side,dt*light_income(side),team_mana[side]) if worship else dt*light_income(side)))
			if team_respawn[side]>0:
				team_respawn[side]-=dt
				if team_respawn[side]<=0:
					var spawn_off=Vector2(1.97,-1.7) if side==0 else Vector2(-1.97,1.7)
					team_leader[side]=spawn(get_home(side)+spawn_off,side,true)
					if !porter.home_door(team_leader[side]):fx.burst(team_leader[side].p,CYAN if side==0 else FIRE,1.4)
					if worship:worship.returned(team_leader[side])
					if side==local_team:
						mixbus.say("returning",true)
						inform("Navigator returned   /   H to select",3.)
			var q=team_training[side]
			if !q.is_empty():
				q[0].left-=dt
				if q[0].left<=0:
					var job=q.pop_front()
					recruit(job.role,job.get("producer",0),side)
	else:
		for i in ready_time:ready_time[i]=maxf(0.,ready_time[i]-dt)
		mana=minf(150.,mana+(worship.income(0,dt*light_income(),mana) if worship else dt*light_income()))
		if expedition and tide:tide.rival.credit(dt)
		if respawn>0:
			if testing:respawn=.01
			respawn-=dt
			if respawn<=0:
				leader=spawn(BASE+Vector2(1.97,-1.7),0,true)
				team_leader[0]=leader
				if !porter.home_door(leader):fx.burst(leader.p,CYAN,1.4)
				if worship:worship.returned(leader)
				mixbus.say("returning",true)
				inform("Navigator returned   /   H to select",3.)
		if !training.is_empty():
			training[0].left-=dt
			if training[0].left<=0:
				var job=training.pop_front()
				recruit(job.role,job.get("producer",0),0)
	if perf_stamp:perf_stamp=_sim_bucket("s_economy",perf_stamp)
	if worship and worship.slack.on:pass
	elif expedition:
		village.step(dt)
		if fleet:fleet.step(dt)
		porter.step()
		if covert:covert.step()
		if fleet and tick_count%40==0:Boatyard.mend(self)
		if mission:mission.step(dt)
		elif tide:tide.step(dt)
	elif mp_active:
		for side in 2:
			team_limit[side]=4+4*completed_lodges(side)
			team_regen[side]+=dt
			if team_regen[side]>maxf(17.,36.-2.*completed_lodges(side)):
				team_regen[side]=0.
				if team_count[side]+team_training[side].size()+int(team_respawn[side]>0)<mini(96,team_limit[side]):recruit("guardian",0,side)
			if constructions[side]:constructions[side].step(dt)
	else:
		regen+=dt
		if regen>maxf(17.,36.-2.*completed_lodges()):
			regen=0.
			if player_count+training.size()+int(respawn>0)<mini(96,limit):recruit()
		if construction:construction.step(dt)
		if twin:twin.step(dt)
	if perf_stamp:perf_stamp=_sim_bucket("s_mission",perf_stamp)
	if waypoints.active>0:waypoints.step(dt)
	if council:council.step()
	if worship:worship.step(dt)
	if homelife:homelife.step(dt)
	if home_guard:home_guard.step()
	if perf_stamp:perf_stamp=_sim_bucket("s_orders",perf_stamp)
	combat.advance(dt)
	if perf_stamp:perf_stamp=_sim_bucket("s_army",perf_stamp)
	if wildlife:wildlife.step()
	if perf_stamp:perf_stamp=_sim_bucket("s_wolves",perf_stamp)
	climate.defend(dt)
	if perf_stamp:perf_stamp=_sim_bucket("s_towers",perf_stamp)
	basin.step(dt)
	if !works.rows.is_empty() or !works.leaving.is_empty():works.step(dt)
	outposts.sync()
	outposts.step(dt)
	if perf_stamp:perf_stamp=_sim_bucket("s_outposts",perf_stamp)
	bodies.step(dt)
	if perf_stamp:perf_stamp=_sim_bucket("s_bodies",perf_stamp)
	capture(dt)
	if perf_stamp:perf_stamp=_sim_bucket("s_gates",perf_stamp)
	if mp_active:
		for inc_obj in incantations:
			if inc_obj:inc_obj.step()
	elif incantation:incantation.step()
	if flightlife:flightlife.step()
	if perf_stamp:perf_stamp=_sim_bucket("s_birds",perf_stamp)
	if covenant:covenant.step()
	if perf_stamp:perf_stamp=_sim_bucket("s_priests",perf_stamp)
	sync_local_aliases()
	if testing and !mp_active:
		hp=480.
		mana=150.
		if free_play and village:village.wood[0]=maxi(village.CAP,village.wood[0])
	elif expedition:
		if mission:mission.resolve(dt)
		elif tide:tide.resolve(dt)
		elif hp<=0 or village.red_health<=0:
			mp_winner=0 if hp>0 else 1
			finish(mp_winner==local_team)
	elif mp_active:
		if hp<=0:
			mp_winner=1
			finish(1==local_team)
		elif team_hp[1]<=0:
			mp_winner=0
			finish(0==local_team)
		elif team_hold[0]>=GOAL:
			mp_winner=0
			finish(0==local_team)
		elif team_hold[1]>=GOAL:
			mp_winner=1
			finish(1==local_team)
	elif hp<=0 or hold>=GOAL:finish(hp>0)
	if perf_stamp:combat.sampled("s_end",perf_stamp)
func recruit(role="guardian",producer=0,side=0):
	var u=rally.recruit(role,producer,side)
	if u!=null:
		if mission:mission.recruit_ready(u)
		if side==(local_team if mp_active else 0):
			mixbus.say(role)
			mixbus.welcome(u.p,role)
var result_wait=.0
var celebration
var victory_line=""
var victory_due=.0
func ending_alpha():
	if cinema and cinema.active():return .0
	if state not in ["won","lost"] or result_wait<=.0:return 1.
	return smoothstep(result_wait,result_wait+(1.1 if cinema and cinema.holding else .4),final_t)

# Which story ends this match. A chapter without its own scene still gets a
# real one, never a bare panel.
func ending_scenes(won)->Array:
	if !Cinema.allowed() or !Looks.on("story_scenes"):return []
	if !won:return ["lose"].filter(Cinema.has)
	var ids=[]
	if stage_index>=0:
		ids=["end_m%02d"%(stage_index+1)]
		if stage_index+1==atlas.count():ids.append("finale")
	else:ids=["end_long" if expedition else "end_twin"]
	# A match settled in slack water ends in the ring.
	if stage_index<0 and worship and worship.slack.s.get("won",-1)==0:ids=["end_slack"]
	ids=ids.filter(Cinema.has)
	return ids if !ids.is_empty() else ["end_any"].filter(Cinema.has)

func finish(won):
	if cinema:cinema.close()
	var story=ending_scenes(won)
	if lesson:lesson.stop()
	if rally and !expedition and hp<=.0:rally.lost(1)
	if mission:atlas_log.finish(stage_index,won)
	photo=false
	hud.visible=true
	state="won" if won else "lost"
	final_t=0.
	result_wait=1.53 if hp<=.0 or (mp_active and team_hp[1]<=.0) or (expedition and village and village.red_health<=.0) else .0
	mixbus.hot=false
	if won:
		victory_line="wontide" if expedition else "wontwin"
		if mission:victory_line="wonv%d"%(stage_index+1)
		victory_due=result_wait+.92
	elif story.is_empty():mixbus.say("longlost" if expedition else "defeat",true)
	if story.is_empty():mixbus.fx("capture" if won else "rift")
	armed=""
	chosen.clear()
	drag=null
	rotating=false
	focus=tide.final_focus if expedition and tide else (GATES[1] if won else get_home(local_team if mp_active else 0))
	zoom=20.
	board.process_mode=Node.PROCESS_MODE_DISABLED
	celebration=preload("res://celebration.gd").new(self,result_wait) if won and story.is_empty() else null
	if !story.is_empty():
		# The scene carries the voice, the music and the meaning. The card
		# waits for its last picture, or for the player to skip there.
		celebration=null
		victory_line=""
		cinema.chain(story,func():
			result_wait=final_t+.35,result_wait)
		result_wait=INF
	if celebration:result_wait+=celebration.GLIDE
	if fx.has_method("finish"):fx.finish()
	print("RESULT ",state," ",elapsed," kills ",dead," hp ",hp)
# From the field, put the port up before rebuilding the moving title
# scene. The synchronous menu() path is also used during save rollback.
func return_to_title():
	if booting or exit_requested:return
	if mp_active and mp_session:mp_session.disconnect_session()
	if stage_index>=0:atlas.leave()
	if lesson:lesson.stop()
	if port==null:
		menu()
		return
	booting=true
	state="menu"
	expedition=false
	armed=""
	expiry=.0
	await staged_match(true,false)

func menu():
	if stage_index>=0:atlas.leave()
	if lesson:lesson.stop()
	state="menu"
	expedition=false
	armed=""
	mixbus.voice.stop()
	mixbus.hot=false
	if is_instance_valid(board):
		board.process_mode=Node.PROCESS_MODE_DISABLED
		board.queue_free()
	for u in units:u.target=-1
	units.clear()
	chosen.clear()
	groups.clear()
	expiry=0.
	new_match(true)
func pause_game():
	if mp_active and mp_session:
		mp_session.request_toggle_pause()
		return
	photo=false
	hud.visible=true
	if state=="play":
		state="pause"
		for tw in get_tree().get_processed_tweens():
			if tw.is_running():
				tw.pause()
				paused_tweens.append(tw)
	elif state=="pause":
		state="play"
		archive.resume_accessories()
		for tw in paused_tweens:
			if tw.is_valid():tw.play()
		paused_tweens.clear()
	else:return
	drag=null
	rotating=false
	board.process_mode=Node.PROCESS_MODE_DISABLED if state=="pause" else Node.PROCESS_MODE_INHERIT
	mixbus.fx("click",.36)
func camera_step(dt):
	var k=1.-exp(-dt*9.)
	if state=="play" and dt>0.:
		var delta=Input.get_vector("ui_left","ui_right","ui_up","ui_down")
		if !Input.is_key_pressed(KEY_CTRL):delta+=Vector2(float(Input.is_key_pressed(KEY_D))-float(Input.is_key_pressed(KEY_A)),float(Input.is_key_pressed(KEY_S))-float(Input.is_key_pressed(KEY_W)))
		bearing+=(float(Input.is_key_pressed(KEY_Q))-float(Input.is_key_pressed(KEY_E)))*dt*1.94
		if delta.length()>.1:tracking=false
		focus+=delta.limit_length().rotated(-yaw)*dt*minf(30.,distance*.66)*settings.pan
	focus.y=clampf(focus.y,-world.latitude_cap,world.latitude_cap)
	if focus.x>world.span*.5:focus.x-=world.span;centre.x-=world.span
	if focus.x< -world.span*.5:focus.x+=world.span;centre.x+=world.span
	centre=centre.lerp(focus,k)
	distance=lerpf(distance,zoom,k)
	yaw=lerp_angle(yaw,bearing,k)
	var b=world.frame(centre).rotated(world.up(centre),yaw)
	var angle=lerpf(1.105,.035,smoothstep(15.,73.,distance))
	angle+=.165*smoothstep(23.,36.,distance)*(1.-smoothstep(41.,55.,distance))
	if sight:sight.place(centre,b,angle,distance,dt)
	else:
		var pivot=world.up(centre)*(world.R+maxf(.85,world.altitude(centre)+.246))
		cam.position=pivot+(b.y*cos(angle)+b.z*sin(angle))*distance
		cam.look_at(pivot,-b.z)
	shake.apply(dt)
	sky.environment.sky.sky_material.set_shader_parameter("origin",cam.position)
func position2(p,h=0.):
	return cam.unproject_position(world.spot(p,h))
func visible_at(p):
	return world.up(p).dot(cam.position)>world.R-.1 and !cam.is_position_behind(world.spot(p))
# The battle runs on fixed 25 ms ticks. After a hitch the missing ticks are
# paid back over the next frames, two at a time, instead of all in one frame
# that would then be late itself. A PC that is slow for another reason gets
# more, as long as the army takes under 40% of a frame, so game time keeps up
# with real time. Up to a quarter second of any one stall is made good (it was
# a tenth).
var tick_cost=3.
var frame_pace=.0167
# True in a frame without a battle step. Decoration that may come one frame
# later waits for such a frame, so that no frame has to carry everything.
var calm=true
var evening=false
var sky_debt=.0
var sky_waits=false
var land_waits=false
var soil_waits=false
# Safety net: 0 while the picture keeps its pace, up to 1 while it does not.
# Only decoration listens (sparks, smoke cards, idle panels, trodden grass).
var strain=.0
var strain_seconds=.0
var pace_goal=.0167
var cores=-1
func watch_pace(dt:float):
	if tick_count%40==0:
		# A slower screen or a chosen frame limit is not lateness.
		pace_goal=.0167
		if Engine.max_fps>0:pace_goal=maxf(pace_goal,1./Engine.max_fps)
		if DisplayServer.window_get_vsync_mode()!=DisplayServer.VSYNC_DISABLED:
			var hertz:=DisplayServer.screen_get_refresh_rate()
			if hertz>20.:pace_goal=maxf(pace_goal,1./hertz)
		var want:=3 if Looks.on("fast_cores") else 0
		if combat.army and want!=cores:
			cores=want
			combat.army.cores(want)
	if !Looks.on("steady_floor"):strain=.0
	elif frame_pace>pace_goal+.0009:strain=minf(1.,strain+dt*2.)
	elif frame_pace<pace_goal+.0004:strain=maxf(.0,strain-dt*.5)
	if strain>.0:strain_seconds+=dt
	if fx.kit and fx.kit.thrift>.0:fx.kit.thrift=1.-.4*strain

func run_ticks(dt:float):
	if mp_active and mp_session:
		mp_session.tick_drive(dt)
		return
	var rate:float=settings.speed
	frame_pace=lerpf(frame_pace,minf(dt,.1),.12)
	watch_pace(dt)
	step_bank=minf(step_bank+minf(dt,.25)*rate,.4*maxf(1.,rate))
	var most:=maxi(ceili(rate*2.),floori(frame_pace*400./maxf(.2,tick_cost)))
	# One late frame does not make the next one late as well: a backlog of one
	# or two ticks is paid back one tick a frame.
	evening=Looks.on("even_frames")
	world.lazy=evening
	if evening and step_bank<.025*(ceilf(rate)+2.):most=mini(most,ceili(rate))
	var before:int=tick_count
	while step_bank>=.025 and most>0 and state=="play":
		most-=1
		step_bank-=.025
		var began:=Time.get_ticks_usec()
		sim(.025)
		tick_cost=lerpf(tick_cost,minf(40.,(Time.get_ticks_usec()-began)*.001),.05)
	calm=tick_count==before
	if world.stale:
		land_waits=!calm and !land_waits and state=="play"
		if !land_waits:world.dress()
	# Show everyone on their way between the last two ticks.
	if state=="play" and combat.army and Looks.on("smooth_walk"):combat.army.glide(clampf(step_bank*40.,.0,1.))

func _process(dt):
	if mp_session:mp_session.poll()
	if constructing or exit_requested:return
	var watch=qa.timing if qa else null
	if watch:watch.mark("before_main")
	if settings:settings.tick(dt)
	if archive and archive.frame(dt):return
	if watch:watch.mark("archive")
	expiry-=dt
	cursor=qa.pointer if qa and qa.pointer!=null else get_viewport().get_mouse_position()
	if booting:
		hud.queue_redraw()
		return
	if state=="menu" and front and !exit_requested:
		flyby(dt)
	if state=="play" and cinema.active():
		if crowd:crowd.release_all()
		# The battle is held between two ticks. Only the stage moves.
		cinema.step(dt)
		vignette.paint(self)
		if lanterns:lanterns.render()
		if council:council.render(dt)
		world.reflect_fleet(self,lanterns.signs.vessel if lanterns and lanterns.signs else null)
		hud.queue_redraw()
		return
	if state=="play" and cinema.outro:cinema.step(dt)
	if state=="play":
		# Behind the balloon the battle moves first and the camera after it, or
		# it would look at where the balloon was one frame ago.
		var glide:bool=tracking and scout!=null and scout.selected
		if glide:
			run_ticks(dt)
			focus=scout.follow_point(dt)
		else:
			if scout:scout.trail=null
		if glide:pass
		elif tracking and fleet and fleet.selected():focus=fleet.selected().p
		elif tracking and !chosen.is_empty():focus=chosen[0].p
		camera_step(dt)
		pointed=surface(cursor)
		if armed=="kinship":pointed=hud.recruit_point(cursor,pointed)
		if armed=="upgrade":pointed=hud.project_point(cursor,pointed)
		if watch:watch.mark("camera")
		if !glide:run_ticks(dt)
	elif state in ["won","lost"]:
		final_t+=dt
		if cinema.on_stage():cinema.step(dt)
		elif celebration:
			celebration.step(final_t,dt)
			if victory_line!="" and final_t>=victory_due:
				if final_t>victory_due+4. or mixbus.tutor(victory_line):victory_line=""
		else:camera_step(dt)
		rites.settle(final_t)
		if covenant:covenant.settle(final_t)
		combat.arrows.settle(final_t)
		aftermath.render(final_t)
		if !cinema.on_stage():climate.final_lamps(dt,final_t)
		if final_t<.95:marks.tick(dt)
		if final_t<5.68:
			step_bank+=minf(dt,.1)
			while step_bank>=.025:
				step_bank-=.025
				bodies.step(.025)
				water.step(.025)
			bodies.render()
			# In a scene the sea runs on the clock of the scene. Set back to the battle clock it
			# stood still for these seconds and then jumped, in every ending.
			if !cinema.on_stage():water.render(elapsed)
	# Resolve orders and completed story goals before the next spoken line.
	if lesson and lesson.active:lesson.step(dt)
	vignette.paint(self)
	if watch:watch.mark("simulation")
	if state=="play" and evening:
		# Weather, sun and lamps read the battle clock, which stands still
		# between two ticks. They are never more than one frame late.
		sky_debt+=dt*settings.speed
		sky_waits=!calm and !sky_waits
		if !sky_waits:
			climate.update(sky_debt)
			sky_debt=.0
	elif state=="menu" or state=="play":climate.update(dt*settings.speed if state=="play" else dt)
	if state=="play" and scout and climate and !front:climate.fly_scout()
	if watch:watch.mark("weather")
	if flightlife and state in ["menu","play","won","lost"]:flightlife.render()
	if lanterns and state in ["menu","play","won","lost"]:lanterns.render()
	if tidepools and (state=="play" or (state=="menu" and front)):tidepools.render()
	if wildlife and state=="play":wildlife.render(dt)
	if council and state in ["play","won","lost"]:council.render(dt)
	if worship and state in ["play","won","lost"]:worship.render(dt)
	if homelife and state in ["play","won","lost"]:homelife.render(dt)
	if watch:watch.mark("climate")
	if state=="play":
		basin.render(elapsed)
		# Painting scorched ground costs milliseconds. Beside a battle step it
		# waits for the next picture.
		soil_waits=evening and !calm and aftermath.dirty and !soil_waits
		if !soil_waits:aftermath.render()
		rites.render()
		omens.render()
		if watch:watch.mark("magic")
		bodies.render()
		if watch:watch.mark("falls")
		draw_flights()
		combat.watch.render()
		if fleet:fleet.art.render(dt)
		if watch:watch.mark("actors")
		marks.tick(dt)
		if covenant:covenant.render()
		if covert:covert.render(dt)
		if watch:watch.mark("waymarks")
		if mission:mission.render(dt)
		if porter:porter.render(dt)
	if crowd:crowd.frame(dt)
	if watch:watch.mark("crowd")
	if state in ["menu","play","won","lost"]:world.reflect_fleet(self,lanterns.signs.vessel if lanterns and lanterns.signs else null)
	if watch:watch.mark("ocean")
	hud.refresh(dt)
func surface(s):
	if armed in ["skyfire","firestorm"]:
		var roof=climate.aim(s)
		if roof!=null:return roof
	var ground=world.pick(cam,s)
	if ground==null:return null
	if armed=="upwell":
		for ford in active_crossings:
			if ground.distance_to(ford)<1.9:return ford
	if armed=="echo" and world.altitude(ground)>.18 and can_arm(armed)=="" and rites.valid(armed,ground)!="":
		# Nudge the preview as well as the actual cast into a visible gap.
		for j in 17:
			var q=ground+Vector2.from_angle(2.4*j)*(.23+.04*j)
			if rites.valid(armed,q)!="":continue
			var front=world.pick(cam,position2(q))
			if front!=null and q.distance_squared_to(front)<.053:return q
	return ground
# A person is clicked on the body: soles, hips, crown and shoulders as they are
# on the screen right now, with a few pixels to spare around all of it. The one
# whose body lies closest to the pointer wins, so a crowd stays selectable.
const TAP_SLIP=14. # a hand slips this far while it clicks
const TAP_FLICK=30. # and this far in a quick one
const TAP_QUICK=190
var press_at=0
func tappable(u):
	var me=local_team if mp_active else 0
	return u.team==me and u.hp>.0 and !u.ship and !u.garrison and u.role!="echo" and !(mission and mission.is_guest(u)) and visible_at(u.p)

func body_line(u)->Array:
	var up:Vector3=world.up(u.p)
	var foot:Vector3=world.spot(u.p)
	if is_instance_valid(u.node) and u.node.visible and u.node.position.distance_squared_to(foot)<9.:foot=u.node.position
	var tall=.86 if u.hero else .56
	var a:Vector2=cam.unproject_position(foot+up*.04)
	var b:Vector2=cam.unproject_position(foot+up*tall)
	var waist:Vector3=foot+up*tall*.5
	return [a,b,maxf(2.,cam.unproject_position(waist).distance_to(cam.unproject_position(waist+cam.global_basis.x*tall*.3)))]

# 0 is the middle of the body, 1 its outline. INF is out of reach.
func tap_distance(u,s)->float:
	var body=body_line(u)
	var d=Geometry2D.get_closest_point_to_segment(s,body[0],body[1]).distance_to(s)
	return d/body[2] if d<=maxf(20.,body[2]+10.) else INF

func pick_ally(s,within=INF):
	var nearest=within
	var id=0
	for u in units:
		if !tappable(u):continue
		var d=tap_distance(u,s)
		if d<nearest:
			nearest=d
			id=u.id
	return id

func boxed(u,rect:Rect2)->bool:
	var body=body_line(u)
	# From the feet to just over the head: a corner on somebody's hair is enough.
	for k in 6:
		if rect.has_point(body[0].lerp(body[1],k*.22)):return true
	return false

func start_selection(s):
	drag=s
	press_at=Time.get_ticks_msec()
	# Tap what was under the pointer when it went down. A running
	# fighter or a camera kick can move a full hit radius by release.
	press_ally=pick_ally(s)
	# A tower takes the clicks beside a person, never those on the body.
	if press_ally and expedition and combat.watch.pick(s) and tap_distance(by_id(press_ally),s)>1.15:press_ally=0

func choose_box(a,b,append,held=0):
	var gap=a.distance_to(b)
	var box=gap>TAP_SLIP
	if box and held:
		# A quick click on somebody is still a click when the hand slips. So is a
		# tiny frame that would catch nobody.
		if gap<TAP_FLICK and Time.get_ticks_msec()-press_at<TAP_QUICK:box=false
		elif gap<44.:
			var tiny=Rect2(a,b-a).abs()
			if !units.any(func(u):return tappable(u) and boxed(u,tiny)):box=false
	var best=null
	if !box and held:
		best=by_id(held)
		if !best or best.team!=(local_team if mp_active else 0) or (mission and mission.is_guest(best)) or best.hp<=.0 or best.ship or best.garrison or best.role=="echo" or !visible_at(best.p):return
	if !box and !best and !append and hud.offer_settler(b):return
	if rally:rally.blur()
	if scout:scout.deselect()
	if village:village.selected=0
	if expedition and !append and !box and !best and combat.watch.select_at(b):return
	combat.watch.focused=0
	if fleet:fleet.deselect()
	if !append:chosen.clear()
	if box:
		var rect=Rect2(a,b-a).abs()
		for u in units:
			if !tappable(u) or chosen.has(u):continue
			if boxed(u,rect):chosen.append(u)
		# Nobody on foot in the frame, but a balloon: then that is what was meant.
		var craft=fleet.boxed(rect) if fleet and chosen.is_empty() else null
		if craft:
			fleet.select(craft)
			return
	elif !best:
		best=by_id(pick_ally(b))
	if best!=null:
		if append and chosen.has(best):chosen.erase(best)
		else:chosen.append(best)
	if !chosen.is_empty():
		var selection_kind="group" if chosen.size()>1 or box else ("leader" if chosen[0]==leader else "unit")
		if !append or best or box:mixbus.pick(selection_kind,chosen.size(),true)
	elif village and !box:
		var p=surface(b)
		var site=hud.pick_site(b,p)
		village.selected=site.id if site else 0
		if site:mixbus.pick("site")
	elif !expedition and !append and !box:rally.focus_home(b)
func watch_basin():
	trace_intent("basin")
	if basin.has_method("muster"):basin.muster()
	tracking=false
	armed=""
	focus=world.BASIN+Vector2(-1.,1.)
	bearing=0.
	zoom=36.
	inform("Oracle Basin    /    Support blue with 3, 7 or 9    /    Space   Home",5.)
func watch_scout():
	if scout:scout.follow()
func go_home():
	if scout:scout.deselect()
	tracking=false
	focus=get_home(local_team if mp_active else 0)
	bearing=0.
	zoom=25.
func _input(e):
	if pointer:pointer.notice(e)
	if !is_instance_valid(hud) or booting or exit_requested:return
	if mp_lobby and mp_lobby.is_open():
		if e is InputEventKey and e.pressed and !e.echo and e.keycode==KEY_ESCAPE:
			mp_lobby.close_lobby()
			get_viewport().set_input_as_handled()
		return
	if mp_active and mp_lobby and mp_lobby.is_chat_focused():
		if e is InputEventKey and e.pressed and !e.echo and e.keycode==KEY_ESCAPE:
			mp_lobby.toggle_game_chat()
			get_viewport().set_input_as_handled()
		return
	if mp_active and state=="play" and mp_lobby and e is InputEventKey and e.pressed and !e.echo and e.keycode in [KEY_ENTER,KEY_KP_ENTER] and !e.alt_pressed:
		mp_lobby.toggle_game_chat()
		get_viewport().set_input_as_handled()
		return
	if mission and mission.tale.voice and mission.tale.voice.event(e):
		get_viewport().set_input_as_handled()
		return
	if lesson and lesson.event(e):
		get_viewport().set_input_as_handled()
		return
	if state in ["won","lost"] and e is InputEventKey and e.pressed and !e.echo and e.keycode==KEY_F10:
		photo=!photo
		hud.visible=!photo
		get_viewport().set_input_as_handled()
		return
	if state in ["won","lost"] and photo and e is InputEventKey and e.pressed and !e.echo and e.keycode==KEY_ESCAPE:
		photo=false
		hud.visible=true
		get_viewport().set_input_as_handled()
		return
	if cinema and cinema.event(e):
		get_viewport().set_input_as_handled()
		return
	if ending_alpha()<.8:
		if e is InputEventKey and e.pressed and !e.echo and e.keycode in [KEY_ESCAPE,KEY_ENTER,KEY_SPACE]:
			result_wait=.0
			if celebration:celebration.skip()
		get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.pressed and !e.echo:
		if e.keycode==KEY_F11 or (e.keycode==KEY_ENTER and e.alt_pressed):
			settings.toggle("fullscreen")
			return
		if state=="menu" and e.keycode==KEY_P and e.alt_pressed and !e.ctrl_pressed and !e.meta_pressed and !e.shift_pressed:
			if hud.campaign.toggle_practice():get_viewport().set_input_as_handled()
			return
		if hud.has_method("menu_key") and hud.menu_key(e):return
		if e.keycode==KEY_P and e.alt_pressed and state in ["play","pause"]:
			if mp_active:
				inform("Test mode is disabled in Multiplayer.",2.5)
				return
			if testing:end_free_play()
			testing=!testing
			armed=""
			if testing:
				if mission:
					trial_run=true
					if lesson:lesson.stop()
				if village:village.shield_home()
				mana=150.
				ready_time=A.fresh()
				if respawn>0:respawn=.01
			if trial_run and atlas.practice_picker():inform("Practice run. Turn off practice at the main menu with Alt + P.",5.)
			elif trial_run:inform("Practice run. Restart this mission to save or earn the next level.",5.)
			else:inform("Test mode   /   Infinite light, quick builds, free aim" if testing else "Standard rules restored",4.)
			return
		if e.keycode>=KEY_F4 and e.keycode<=KEY_F9 and testing and state=="play":
			arm(A.LAB[e.keycode-KEY_F4])
			return
		if e.keycode==KEY_F10 and state=="play":photo=!photo;hud.visible=!photo;return
		if e.keycode==KEY_F3:stats=!stats
		if e.ctrl_pressed and e.keycode in [KEY_S,KEY_L]:
			if mp_active:
				inform("Save/Load is disabled in Multiplayer.",2.5)
				return
			if e.keycode==KEY_S:archive.save()
			else:archive.restore()
			return
		if e.keycode==KEY_M:settings.toggle("sound")
		if state=="menu" and e.keycode in [KEY_T,KEY_L] and !e.ctrl_pressed and !e.alt_pressed and !e.meta_pressed:
			expedition=e.keycode==KEY_L
			begin()
			return
		if state=="menu" and e.keycode==KEY_V and !e.ctrl_pressed and !e.alt_pressed and !e.meta_pressed:
			if mp_lobby:mp_lobby.open_lobby()
			return
		if e.keycode==KEY_R and state=="pause":
			if mp_active:return
			if mission:atlas.launch(stage_index)
			else:
				repeat_seed=true
				begin()
			return
		if e.keycode==KEY_P and state=="pause":pause_game();return
		if e.keycode==KEY_ESCAPE:
			if photo:hud.visible=true;photo=false;return
			if armed!="":
				trace_intent("cancel")
				armed=""
			elif casting and casting.id!="" and state=="play":
				trace_intent("abort")
				if mp_active and mp_session:mp_session.submit_command({"t":"abort_cast"})
				else:casting.abort()
			elif state=="play" and scout and scout.selected:scout.deselect()
			elif state=="play" and rally and rally.selected():rally.blur()
			else:pause_game()
			return
		if state!="play":return
		if e.ctrl_pressed and !e.alt_pressed and !e.shift_pressed and (e.keycode==KEY_A or e.physical_keycode==KEY_A):
			drag=null
			cancel_target()
			select_army(true,true)
			get_viewport().set_input_as_handled()
			return
		if e.keycode>=KEY_1 and e.keycode<=KEY_9:
			var page=4 if e.ctrl_pressed and e.shift_pressed else (1 if e.ctrl_pressed else (2 if e.shift_pressed else (3 if e.alt_pressed else 0)))
			var row=A.items(page,expedition)
			var slot=int(e.keycode-KEY_1)
			if slot<row.size():
				page_index=page
				arm(row[slot])
			return
		match e.keycode:
			KEY_F2:deck(A.advance(page_index,expedition))
			KEY_N:climate.cycle()
			KEY_J:watch_scout()
			KEY_G:watch_basin()
			KEY_V:
				tracking=false
				focus=world.VENT
				bearing=-.4
				zoom=15.
				inform("Caldera   /   N   Weather     Space   Home",4.)
			KEY_I:
				tracking=false
				focus=world.ISLET
				bearing=0.
				zoom=21.
				inform("The outlying shrine   /   Space   Home",4.)
			KEY_P:
				if mp_active and mp_session:mp_session.request_toggle_pause()
				else:pause_game()
			KEY_F:select_army()
			KEY_SPACE:go_home()
			KEY_R:
				if mission and mission.has_method("press_button") and !mission.button().is_empty():mission.press_button()
			KEY_K:builders()
			KEY_BACKSPACE:halt()
			KEY_Y:
				if mission:mission.visit()
				elif tide:tide.visit()
			KEY_DELETE:
				if village and hud.orders.can_cancel_site():
					if mp_active and mp_session:mp_session.submit_command({"t":"cancel_site","site":village.selected})
					else:village.cancel_site()
				elif fleet and fleet.raising:fleet.raising.cancel()
			KEY_O:
				combat.watch.focused=0
				if fleet:
					fleet.cycle()
					if scout and fleet.selected():scout.deselect()
			KEY_U:
				if combat.watch.selected():
					var wt=combat.watch.selected()
					if mp_active and mp_session:mp_session.submit_command({"t":"watch_release","tower":wt.id})
					else:combat.watch.release(wt)
				elif fleet:
					if mp_active and mp_session and fleet.current:mp_session.submit_command({"t":"ferry_move","craft":fleet.current,"unload":true})
					else:fleet.unload()
			KEY_H:
				if respawn>0 or leader==null:return
				if rally:rally.blur()
				if scout:scout.deselect()
				tracking=false
				combat.watch.focused=0
				if village:village.selected=0
				if respawn<=0 and fleet and leader.ship:
					fleet.select(fleet.get_craft(leader.ship))
					focus=leader.p
					zoom=19.
				elif respawn<=0 and !leader.ship:
					if fleet:fleet.deselect()
					chosen=[leader]
					focus=leader.p
					zoom=minf(zoom,22.)
					mixbus.pick("leader",1,true)
			KEY_TAB:
				tracking=false
				zoom=25. if zoom>55. else 122.
				focus=get_home(local_team if mp_active else 0) if zoom<55. else Vector2(0,0)
			KEY_T:
				if scout and scout.selected and !tracking:scout.follow()
				else:tracking=!tracking
			KEY_B:
				tracking=false
				var channels=world.profile.get("channels",[0,1])
				if channels.is_empty():
					inform("No marked crossings here. Press Y to find the objective.",3.)
					return
				var crossing=int(channels[bridge_mark%channels.size()])
				focus=BRIDGES[crossing]
				bearing=-.55 if crossing==0 else -PI*.5
				bridge_mark+=1
				zoom=14.
			KEY_Z,KEY_X,KEY_C:
				if e.ctrl_pressed:
					groups[e.keycode]=chosen.duplicate()
					if !chosen.is_empty():mixbus.pick("group",chosen.size())
				elif groups.has(e.keycode):
					if rally:rally.blur()
					if scout:scout.deselect()
					combat.watch.focused=0
					if fleet:fleet.deselect()
					if village:village.selected=0
					var me_grp=local_team if mp_active else 0
					chosen=groups[e.keycode].filter(func(u):return u.hp>0 and u.team==me_grp and !u.ship and !u.garrison and !u.reserved_watch)
					if chosen.is_empty() and fleet and fleet.take_over(groups[e.keycode]):return
					if !chosen.is_empty():mixbus.pick("group",chosen.size(),true)
	if e is InputEventMouseMotion and rotating and state=="play":
		bearing-=e.relative.x*.008
		focus-=Vector2(0,e.relative.y).rotated(-yaw)*distance*.0012
	if !(e is InputEventMouseButton):return
	var b=e.button_index
	var s=e.position
	if b==MOUSE_BUTTON_MIDDLE and e.pressed:tracking=false
	if b==MOUSE_BUTTON_MIDDLE:rotating=e.pressed and state=="play";return
	if !e.pressed:
		if hud.has_method("release_button"):hud.release_button(s,b)
		if b==MOUSE_BUTTON_LEFT and drag!=null and state=="play":
			choose_box(drag,s,e.shift_pressed,press_ally)
			press_ally=0
			drag=null
		return
	if !photo and hud.press(s,b,e.shift_pressed,e.ctrl_pressed,e.alt_pressed):return
	if state!="play":return
	var p=surface(s)
	if b==MOUSE_BUTTON_RIGHT:
		for gate in gates:
			if visible_at(gate.p) and (position2(gate.p,1.45).distance_to(s)<maxf(21,1450./distance) or position2(gate.p,3.2).distance_to(s)<38):p=gate.p
	if b==MOUSE_BUTTON_WHEEL_UP or b==MOUSE_BUTTON_WHEEL_DOWN:
		var zoom_in=(b==MOUSE_BUTTON_WHEEL_UP)!=settings.invert
		zoom=clampf(zoom*(.866 if zoom_in else 1.154),7.8,130.)
		if p!=null and zoom_in and p.distance_to(focus)<75:focus=focus.lerp(p,.12)
	elif b==MOUSE_BUTTON_RIGHT:
		if armed!="":
			trace_intent("cancel")
			cancel_target()
			return
		if scout and scout.selected:
			if !scout.dispatch(p):reject("Choose a destination on the world.")
			return
		if rally and rally.selected():
			if mp_active and mp_session:
				var rsite=rally.current()
				if rsite:mp_session.submit_command({"t":"rally","prod":rsite.id,"p":p,"clear":rally.is_reset(s,p)})
			else:rally.right(s,p)
			return
		if fleet and fleet.current and chosen.is_empty() and !e.shift_pressed and fleet.right_on_self(s):return
		if village and !chosen.is_empty():village.selected=0
		var stone=worship.at_screen(s) if worship and !chosen.is_empty() and !e.shift_pressed and !e.ctrl_pressed and !e.alt_pressed else null
		if stone:
			send(stone.p)
			return
		if !chosen.is_empty() and !e.shift_pressed and (e.ctrl_pressed or e.alt_pressed) and p!=null:
			if mp_active and mp_session:mp_session.submit_command({"t":"waypoint","u":MpCommands.ids_of(chosen,local_team),"p":p,"patrol":e.alt_pressed})
			else:waypoints.command(p,e.alt_pressed)
		elif !e.shift_pressed and covert and expedition and p!=null and _try_spy_direct(s,p):return
		elif !e.shift_pressed and _try_watch_direct(s):return
		elif !e.shift_pressed and !e.ctrl_pressed and !e.alt_pressed and !chosen.is_empty() and _try_wolf_direct(s):return
		elif !e.shift_pressed and !e.ctrl_pressed and !e.alt_pressed and !chosen.is_empty() and hud.offer_settler(s,true):return
		elif fleet and !chosen.is_empty() and !e.shift_pressed:
			var ferry=fleet.at_screen(s,false)
			if ferry:
				trace_intent("ferry",null,"",false,ferry.id)
				var me_ferry=local_team if mp_active else 0
				if ferry.team==me_ferry:
					if mp_active and mp_session:mp_session.submit_command({"t":"ferry_board","craft":ferry.id,"u":MpCommands.ids_of(chosen,me_ferry)})
					else:fleet.request(ferry,chosen.duplicate())
				else:
					if mp_active and mp_session:mp_session.submit_command({"t":"send","u":MpCommands.ids_of(chosen,me_ferry),"p":ferry.p,"f":false,"m":false})
					else:mark_foe(ferry.p)
				return
			p=hud.project_point(s,p)
			if p!=null:send(p,false)
		elif p!=null:send(p,e.shift_pressed)
	elif b==MOUSE_BUTTON_LEFT:
		if armed=="upgrade":p=hud.project_point(s,p)
		if armed=="kinship":p=hud.recruit_point(s,p)
		# A click right on a person means that person, whatever stands around.
		var direct=pick_ally(s,1.) if armed=="" else 0
		if armed!="":invoke(p)
		elif direct and !(mission and mission.click(s,p)):
			# Twice on the same one calls the army. A new face is a new choice.
			if e.double_click and chosen.size()==1 and chosen[0].id==direct:select_army()
			else:start_selection(s)
		elif direct:return
		elif fleet and fleet.select_at(s,p):
			if rally:rally.blur()
			if scout:scout.deselect()
			return
		elif mission and mission.click(s,p):return
		elif scout and scout.at_screen(s):scout.select()
		elif e.double_click and !pick_ally(s):select_army()
		else:start_selection(s)

func _notification(what):
	if what==NOTIFICATION_WM_CLOSE_REQUEST:
		if !exit_requested and !booting and !constructing and is_instance_valid(hud) and hud.book and hud.book.protect("exit"):return
		close_game()
func close_game():
	if exit_requested:return
	if stage_index>=0 and atlas_log:atlas_log.before_leave()
	exit_requested=true
	if archive:archive.close()
	if settings:settings.flush()
	mixbus.set_process(false)
	for a in mixbus.get_children():
		if a is AudioStreamPlayer:a.stop()
	await get_tree().create_timer(.19,true,false,true).timeout
	OS.delay_msec(130)
	get_tree().quit()
func _exit_tree():
	for u in units:u.target=-1
