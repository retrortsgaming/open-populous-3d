extends Node3D
const Planet=preload("res://globe.gd")
const Boatyard=preload("res://boatyard.gd")
const Covert=preload("res://turncoat.gd")
const Village=preload("res://village.gd")
const Looks=preload("res://looks.gd")
const Rules=preload("res://rules.gd")
const Footing=preload("res://footing.gd")
# Every tribe by row, and the tribe an order or a part of a step is about right
# now. See tribes.gd: BASE, mana, hp, leader and the like are its values.
var row=0
var tribes=preload("res://tribes.gd").new(self)
var me:
	get:return link.row if shared and link and link.row>=0 else 0
var BASE:
	get:return tribes.now.home
	set(v):tribes.now.home=v
var RED=Planet.DEFAULT_RED
var GATES=Planet.DEFAULT_GATES
var BRIDGES=Planet.DEFAULT_BRIDGES
var active_crossings=Planet.DEFAULT_BRIDGES
const GOLD=Color("#ffce69")
const CYAN=Color("#6697fc")
const FIRE=Color("#ff5947")
const A=preload("res://catalogue.gd")
var page_index=0
var roster={}
var next_unit_id=1
var lab_sites=[]
var works        # buildings of test mode that are still going up
var rites
var casting:
	get:return tribes.now.casting
	set(v):tribes.now.casting=v
var keepout
var incantation:
	get:return tribes.now.incantation
	set(v):tribes.now.incantation=v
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
var home_guard:
	get:return tribes.now.home_guard
	set(v):tribes.now.home_guard=v
var porter    # how anybody comes onto the field and leaves it (arrivals_gate.gd)
var worship
var tidepools
var fauna     # birds, fish and corals of a shared map (net/shared_fauna.gd)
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
var leader:
	get:return tribes.now.leader
	set(v):tribes.now.leader=v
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
var press_craft=0   # the boat or balloon under the button when it went down
var hush=false      # an order from a route is carried out: no words, marks or clicks
var called=[-1,-1000] # the group number called last, and when
var rotating=false
var pointed=null
var armed=""
var notice=""
var notice_at=null    # where the thing the line tells of happens (tribes.gd tell)
var expiry=0.
var mana:
	get:return tribes.now.mana
	set(v):tribes.now.mana=v
var hp:
	get:return tribes.now.hp
	set(v):tribes.now.hp=v
var elapsed=0.
var ranked:
	get:return tribes.now.ranked
	set(v):tribes.now.ranked=v
var hold=0.
var player_count:
	get:return tribes.now.player_count
	set(v):tribes.now.player_count=v
var next_wave=130.0
var wave=0
var dead:
	get:return tribes.now.dead
	set(v):tribes.now.dead=v
var respawn:
	get:return tribes.now.respawn
	set(v):tribes.now.respawn=v
var ready_time:
	get:return tribes.now.ready_time
	set(v):tribes.now.ready_time=v
var training:
	get:return tribes.now.training
	set(v):tribes.now.training=v
var regen:
	get:return tribes.now.regen
	set(v):tribes.now.regen=v
var limit:
	get:return tribes.now.limit
	set(v):tribes.now.limit=v
var step_bank=0.
var mage
var ai_timer=0.
var intro=0.
var home_node:
	get:return tribes.now.home_node
	set(v):tribes.now.home_node=v
var hit_time=0.
var home_flash:
	get:return tribes.now.home_flash
	set(v):tribes.now.home_flash=v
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
var orders=preload("res://net/orders.gd").new(self)
const Later=preload("res://later.gd")
var later=Later.new(self)
var bots # the computer players of a shared match, net/bots.gd
var link          # net/match_link.gd while a match with other players is being made or played
var shared_map="" # its map, see net/shared_maps.gd; "" is a map of the free match
var shared=false  # this world is played together: nobody may stop, save or bend it
var sharing=false # the next board is built for such a match
var match_sides=[] # the alliance of every row in it
var lobby         # net/lobby.gd: name, code, room, waiting and result of such a match
var pointer
var cursor=Vector2.ZERO
var clickmark=null
var marking=0.
var mute=false
var groups={}
var vips={}              # number key -> which of Navigator and Mage belong to it, whoever that is now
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
	var lobby_layer=CanvasLayer.new()
	lobby_layer.layer=70
	add_child(lobby_layer)
	lobby=preload("res://net/lobby.gd").new(self)
	lobby_layer.add_child(lobby)
	lobby.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pointer=preload("res://pointer.gd").new(self)
	cursor_layer.add_child(pointer)
	pointer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if OS.get_cmdline_user_args().has("--smoke-test"):add_child(load("res://smoke.gd").new(self))
func asset(key):
	if !prototypes.has(key):prototypes[key]=load("res://models/"+key+".glb")
	return prototypes[key].instantiate()
func begin():
	if booting:return
	if shared and !sharing:
		repeat_seed=false
		return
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
	else:
		new_match()
		if worship and state=="play":worship.render(.0)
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
	# The stones, homes and way signs are built when they are first drawn. Left to
	# the first picture of the match that stood still for a quarter of a second.
	if worship and is_instance_valid(cam):worship.render(.0)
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
	porter=null
	worship=null
	tidepools=null
	fauna=null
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
	if sharing:tribes.fresh(maxi(2,Planet.SharedMaps.find(shared_map).get("homes",[]).size()),match_sides)
	else:tribes.fresh()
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
	mage=null
	if crowd:crowd.forget()
	crowd=null
	scout=null
	keepout=null
	omens=null
	board=Node3D.new()
	add_child(board)
	state="play"
	bridge_mark=0
	testing=false
	free_play=false
	kept_wood=0
	restore_speed()
	shared=sharing
	sharing=false
	if shared:
		own_speed=settings.speed
		settings.speed=1.
	if !shared:Rules.release()
	orders.fresh()
	roads={}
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
	if shared and shared_map!="":world.configure_shared(shared_map,map_seed)
	for t in tribes.list:t.home=world.homes[t.row]
	RED=world.RED
	GATES=world.GATES
	BRIDGES=world.BRIDGES
	active_crossings=[]
	# A shared map has no channel to bridge: no gold ripple, no ring on the chart.
	for ford in (world.profile.get("channels",[0,1]) if world.match_map.is_empty() else []):active_crossings.append(BRIDGES[ford])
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
	vips={}
	later.id=""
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
	armed=""
	hostile=0.
	marking=0.
	home_flash=0.
	hit_time=0.
	drag=null
	rotating=false
	focus=BASE+Vector2(3,-1)
	centre=focus
	yaw=0.
	bearing=0.
	zoom=25.
	distance=26.
	camera_step(.01)

# Where the village of a tribe stands on a shared map, null everywhere else.
func town_of(row:int):
	return null if world.match_map.is_empty() else world.SharedMaps.village(world.match_map,row)

# A place in the yard of a tribe, given as an offset of the free map.
func near_home(row:int,off:Vector2)->Vector2:
	return world.homes[row]+off if world.match_map.is_empty() else world.SharedMaps.spot(world.match_map,row,off)

func make_settlement():
	outposts=preload("res://outposts.gd").new(self)
	if town_of(0):make_villages()
	else:
		home_node=building("house",BASE,1.41,0,.0)
		for p in [BASE+Vector2(-2.95,-.85),BASE+Vector2(1.05,3.2)]:
			var b=building("house",p,1.045,0,p.angle_to_point(BASE)*-1+PI/2)
			lodges.append({"p":p,"node":b,"time":0.0})
		for p in [RED,RED+Vector2(3,1),RED+Vector2(-2.7,-1.7)]:
			building("house",p,1.28 if p==RED else .82,1,.28)
	var sanctuaries=GATES+[world.CROWN,world.REACH] if expedition and world.match_map.is_empty() else GATES
	var titles=world.match_map.get("gate_names",["West","East","Crown","Reach"])
	for i in sanctuaries.size():
		var p=sanctuaries[i]
		var b=building("shrine",p,1.47,0,-.18)
		var orb=fx.beacon(GOLD)
		gates.append({"p":p,"name":titles[i],"node":b,"orb":orb,"v":0.,"own":0,"fight":false})
		if shared:gates[-1].merge({"row":-1,"side":0,"w":.0})
		orb.position=gate_heart(gates[-1])
	world.decorate()

# Every tribe of a shared map begins with its hearth alone, turned with its land.
# All else is built during the match.
func make_villages():
	for t in tribes.list:t.home_node=building("house",t.home,1.41,t.row,tribes.bearing(t.row,.0))
	home_node=tribes.list[0].home_node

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
	mage=preload("res://mage.gd").new(self)
	crowd=preload("res://crowd.gd").new(self)
	waypoints=preload("res://waypoints.gd").new(self)
	council=preload("res://watchfire.gd").new(self)
	homelife=preload("res://homelife.gd").new(self)
	for t in tribes.list:t.home_guard=preload("res://home_guard.gd").new(self)
	rally=preload("res://muster_flag.gd").new(self)
	porter=preload("res://arrivals_gate.gd").new(self)
	covert=preload("res://turncoat.gd").new(self)
	marks=preload("res://waymarks.gd").new(self)
	board.add_child(marks)
	marks.boot()
	for t in tribes.list:t.casting=preload("res://casting.gd").new(self)
	keepout=preload("res://keepout.gd").new(self)
	for t in tribes.list:t.incantation=preload("res://incantation.gd").new(self)
	sight=preload("res://sight.gd").new()
	sight.begin(self)
	flightlife=preload("res://flightlife.gd").new(self)
	lanterns=preload("res://sky_lanterns.gd").new(self)
	tidepools=preload("res://tidepools.gd").new(self)
	if !world.match_map.is_empty():fauna=preload("res://net/shared_fauna.gd").new(self)
	construction=null if expedition else preload("res://construction.gd").new(self)
	works=preload("res://lab_works.gd").new(self)
	if DisplayServer.get_name()!="headless":sight.painter.shaders=focus_shaders

func muster(preview):
	if stage_index>=0:
		mission=preload("res://voyage.gd").new(self,atlas.entry(stage_index))
		mission.deploy()
	elif town_of(0):muster_tribes()
	else:
		leader=spawn(BASE+Vector2(1.95,-1.5),0,true)
		for j in 7:spawn(BASE+Vector2(2.4+(j%3)*.84,-.38+floor(j/3.)*.92),0)
		for i in 2:
			for j in 2+i:spawn(GATES[i]+Vector2(1.75+j*.35,-.65+j*.9),1)
		for j in 3:spawn(RED+Vector2(-1+j*1.,2.55),1,j==1)
		if expedition:
			for side in 2:
				for j in 3:
					spawn(village.piles[side]+Vector2(-1.3,1.05-j*1.04),side,false,"hand")
	if shared:tide=preload("res://net/shared_tide.gd").new(self)
	elif expedition:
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
	if shared:
		# One balloon for one tribe would not be fair. It stays at home.
		scout=null
		climate.balloon.hide()
	if !preview and scout:scout.board()
	if preview:
		state="menu"
		chosen.clear()
		flytime=0.
		flyby(0.)
	elif !archive.restoring:start_words()
	if shared:
		# Everybody begins at the own hearth with the own people in hand.
		tribes.act(me)
		select_army(false)
		focus=near_home(me,Vector2(3,-1))
		centre=focus
		camera_step(.01)
	print("START homes to gates ",world.path(BASE,GATES[0]).size()," ",world.path(BASE,GATES[1]).size()," red ",world.path(RED,GATES[0]).size()," ",world.path(RED,GATES[1]).size()," props ",world.props.size())
# The same people at every hearth: a Navigator and four builders by the timber pile.
func muster_tribes():
	for t in tribes.list:
		var spot=func(q):return tribes.place(t.row,q)
		t.leader=spawn(spot.call(Planet.SharedMaps.NAVIGATOR),t.row,true)
		for q in Planet.SharedMaps.HANDS:spawn(spot.call(q),t.row,false,"hand")

# A mid mission beat: threats, clocks and saves stand still, then the same
# battle goes on. Without the scene file the callback runs at once.
func scene(id,finished:Callable=Callable()):
	var rows=(id if id is Array else [id]).filter(Cinema.has)
	if state!="play" or shared or !Cinema.allowed() or !Looks.on("story_scenes") or rows.is_empty():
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
	if lesson and !shared and (!flags.has("--test-run") or flags.has("teaching")):
		expiry=.0
		lesson.restart()
		return
	if mission:
		inform(mission.hint(),10.)
		return
	if shared:
		# No marked gate and no tide here: the goal of this mode, and none of the old openings.
		tribes.tell(me,tribes.goal(),12.)
		return
	inform("Cast Upwell on the gold ripple to raise a road.",8.)
	if expedition:inform("Capture the marked gate and hold it to score.",8.)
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
		if side>1:dye.set_shader_parameter("banner",tribes.BANNER[side])
		dye.set_shader_parameter("structure",kind=="house")
		dye.set_shader_parameter("read",Looks.on("unit_read"))
		dye.set_shader_parameter("crowd",Looks.on("crowd_life") and kind!="keeper")
		if kind=="house":dye.set_shader_parameter("lived",Looks.on("lived_in"))
		dye.set_shader_parameter("tall",.80 if kind=="keeper" else .52)
		if kind!="house":
			var occluded=ShaderMaterial.new()
			occluded.shader=load("res://hidden.gdshader")
			occluded.set_shader_parameter("color",tribes.color(side) if side>1 else (FIRE if side==1 else (GOLD if kind=="keeper" and !shared else CYAN)))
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
	var large=kind=="house" and tribes.at_home(p)>=0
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
		if side>1:material.set_shader_parameter("banner",tribes.BANNER[side])
		mats["hall"+str(side)]=material
		m.material_override=material
	elif kind=="house":skin(m,kind,side)
	else:preload("res://land_coat.gd").over(m.get_active_material(0))
	node.transform=Transform3D(world.frame(p).rotated(world.up(p),angle).scaled(Vector3.ONE*size),world.spot(p))
	if kind=="house":preload("res://interiors.gd").furnish(self,node,"hearth" if large else "lodge")
	if reserve:world.block(p,size*.91)
	if reserve and kind=="house" and (!expedition or dwellings.size()>=tribes.n*3):
		outposts.register(node,p,"house",size,angle,side)
	if reserve and kind=="house" and dwellings.size()<tribes.n*3:
		dwellings.append({"p":p,"team":side,"node":node,"scale":size,"angle":angle})
	if kind=="house":
		var sites=PackedVector2Array()
		for o in world.occupied:
			if !(o[0] in GATES) and sites.size()<20:sites.append(o[0])
		var count=sites.size()
		sites.resize(20)
		world.sea_mat.set_shader_parameter("sites",sites)
		world.sea_mat.set_shader_parameter("site_count",count)
		world.tread_yards()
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
	var maxhp=190. if hero else (65. if tribes.led(team) else 59.)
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
	if tribes.led(team) and role!="echo":tribes.tribe(team).player_count+=1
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
func select_army(talk=true,everyone=false):
	if rally:rally.blur()
	if scout:scout.deselect()
	if village:village.selected=0
	combat.watch.focused=0
	if fleet:fleet.deselect()
	chosen=units.filter(func(u):return u.team==row and u.hp>0 and !u.ship and !u.garrison and !u.reserved_watch and u.role!="echo" and (everyone or u.role not in ["hand","turncoat"]) and !(mission and mission.is_guest(u)))
	answered()
	if talk and !chosen.is_empty():mixbus.pick("group",chosen.size(),true)
func inform(s,t=3.):
	if hush or shared and row!=me:return
	notice=s
	notice_at=null
	expiry=t
func reject(s):
	inform(s,2.6)
	mixbus.fx("miss",.48,.33)
# The ground settled: everybody on the way looks for the road again. In a match with
# others that can be two hundred people at once. There they wait in line, a few in
# each step, and walk on along the old road until it is their turn.
const ROADS=10
var roads={}
func reroute(u):
	if shared:roads[u.id]=true
	else:order(u,u.goal,u.order)
func find_roads():
	var n=0
	for id in roads.keys():
		if n>=ROADS:return
		roads.erase(id)
		var u=by_id(id)
		if u==null or u.hp<=.0 or u.index>=u.route.size():continue
		order(u,u.goal,u.order)
		n+=1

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
	if !roads.is_empty():roads.erase(u.id)
	u.goal=p
	u.route=route
	u.index=0
	if manual and u.delay>.0:combat.stop_attack(u)
	if u==leader and casting and casting.id!="" and !p.is_equal_approx(casting.goal):casting.clear(false)
	u.order=manual
	if manual:
		u.erase("stay")
		if u.role=="hand":u.idle=0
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
	chosen=village.work_group(true)
	if chosen.is_empty():
		reject(tribes.BEATEN if shared and tribes.now.out>=.0 else "No builders available on land." if village.hand_count[row] else "Train a builder. Open Train and press Alt + 2.")
		return
	mixbus.pick("group",chosen.size(),true)
	inform("Builders   /   Right-click timber, a site or a damaged building.",3.7)
func halt():
	if scout and scout.hold():return
	if orders.hold("halt"):return
	trace_intent("halt")
	if village:village.selected=0
	if fleet and fleet.halt() and chosen.is_empty():return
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
func foe_at(p):
	var foe=null
	var kind="unit"
	var close=.68
	for o in units:
		if !tribes.is_enemy(row,o.team) or o.ship or o.garrison or o.veil or o.untouchable or o.p.distance_to(p)>close:continue
		foe=o
		close=o.p.distance_to(p)
	if foe==null and fleet:
		foe=fleet.near_enemy(p,row,1.05,false)
		kind="craft"
	if foe==null:
		foe=combat.watch.near(p,row)
		kind="tower"
	if foe==null and village:
		foe=village.nearby(p,row,.29,true)
		kind="site"
	return [kind,foe] if foe else []
# The enemy the pointer is on, as the eye sees it: the figure, the boat, the balloon,
# the lookout or the house itself, not the ground behind it. People come first and
# count before everything else that stands there, a gate too.
func foe_under(s,p)->Array:
	if s==null or front or state!="play":return foe_at(p) if p!=null else []
	var near=1.45
	var who=null
	for o in units:
		if !tribes.is_enemy(me,o.team) or o.hp<=.0 or o.ship or o.garrison or o.veil or o.untouchable or o.get("home_phase",0) or !visible_at(o.p):continue
		var d=tap_distance(o,s)
		if d<near:
			near=d
			who=o
	if who:return ["unit",who]
	var c=fleet.at_screen(s,false) if fleet else null
	if c and tribes.is_enemy(me,c.team):return ["craft",c]
	var t=combat.watch.pick(s)
	if t and tribes.is_enemy(me,t.team):return ["tower",t]
	# One of ours or a stone under the pointer: that is meant, not the ground behind it.
	if c or t or worship and worship.at_screen(s):return []
	for gate in gates:
		if visible_at(gate.p) and (position2(gate.p,1.45).distance_to(s)<maxf(21.,1450./distance) or position2(gate.p,3.2).distance_to(s)<38.):return []
	if village and p!=null:
		var house=hud.pick_site(s,p)
		if house and house.state!="ruin" and tribes.is_enemy(me,house.team) and !combat.protected_hearth(house):return ["site",house]
	if p==null:return []
	var pair=foe_at(p)
	return [] if pair.is_empty() or pair[0]=="site" and combat.protected_hearth(pair[1]) else pair

# Is anybody selected who can fight that one?
func can_strike(pair)->bool:
	if pair.is_empty():return false
	if fleet and fleet.picked().any(func(c):return !fleet.basket.crew(c).is_empty()):return true
	var kind=pair[0]
	var mark=combat.resolve(kind,pair[1].id)
	if mark==null:return false
	for u in chosen:
		if tribes.is_ally(mark.team,u.team) or !combat.fighter(u,u.team==me):continue
		if kind=="unit" and mark.veil and mark.p.distance_squared_to(u.p)>2.1025:continue
		if kind=="craft" and u.attack_style=="guardian" and mark.air and mark.alt>world.altitude(u.p)+.783:continue
		return true
	return false

func strike_under(s,p)->bool:
	if chosen.is_empty() and !(fleet and fleet.current):return false
	if covert and expedition and !chosen.is_empty() and p!=null and covert.pointer_kind(s,p)!="":return false
	var pair=foe_under(s,p)
	if pair.is_empty() or !can_strike(pair):return false
	return orders.attack(pair[0],pair[1].id)

func mark_foe(p):
	var pair=foe_at(p)
	return combat.direct(pair[0],pair[1]) if pair else false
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
	if !(scout and scout.selected) and orders.hold("send_settler",p):return
	# Settlers behind the stakes of a sea cell have to be broken out first.
	if !chosen.is_empty() and worship and worship.cells.near(p)!=null and worship.send(p,false):return
	send(p,false,true)

const NOBODY="Drag over your people or click Army first."
# The line has done its work as soon as somebody is selected.
func answered():
	if notice==NOBODY and !chosen.is_empty():expiry=minf(expiry,.0)
func send(p,forced=false,meet=false):
	if scout and scout.selected:
		scout.dispatch(p)
		return
	if orders.hold("send_settler" if meet else "send",p,"",forced):return
	trace_intent("send_settler" if meet else "send",p,"",forced)
	if basin.close(p):inform("The oracle relays Skyfire, Firestorm and Poison Cloud. Space returns home.");return
	var craft=fleet.squad.duplicate() if fleet and !chosen.is_empty() else []
	if craft.is_empty():return _send(p,forced,meet)
	# People and craft together. The people walk, fight or board as they always do,
	# then the craft go to the same place.
	fleet.deselect()
	var at_sea=!meet and world.altitude(p)<.1 and !gates.any(func(gate):return p.distance_to(gate.p)<2.7) and foe_at(p).is_empty() and !fleet.items.any(func(c):return c.team==row and c.p.distance_to(p)<1.18)
	if !at_sea:_send(p,forced,meet)
	var boarded=!fleet.squad.is_empty()
	fleet.gather(craft+fleet.squad)
	if !boarded:fleet.sail_out(p,at_sea,!forced)

func _send(p,forced=false,meet=false):
	if leader in chosen:casting.clear()
	if !meet and !chosen.is_empty() and worship and worship.send(p,forced):return
	if !meet and !forced and !chosen.is_empty() and mission and mission.has_method("send") and mission.send(p):return
	if !meet and fleet and fleet.intent(p):return
	if chosen.is_empty():
		reject(NOBODY)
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
	inform(("Meeting settlers" if meet else ("Moving" if forced else ("Moving to the gate" if at_gate else "Attack move")))+"    /    "+str(accepted)+" moving",1.6)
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
func can_arm(id):
	if !A.ACTIONS.has(id):return "Unknown order."
	if shared and tribes.now.out>=.0:return tribes.BEATEN
	if id=="campfire":return "" if !chosen.is_empty() else "Select a group to keep watch."
	var item=A.ACTIONS[id]
	if stage_index>=0:
		var lock=atlas.why(id)
		if lock!="" and !(worship and worship.gifted(id)):return lock
	if worship:
		var hush=worship.why(id)
		if hush!="":return hush
	if item.kind=="boat" and fleet==null:return "No harbour available."
	if id=="mage" and mage.why(row)!="":return mage.why(row)
	if item.kind=="lab":
		if !testing:return "Enable testing with Alt + P."
		if id=="tower" and Village.standing_lookouts(self,row)>=Village.LOOKOUT_LIMIT:return Village.LOOKOUT_FULL
		return ""
	if shared and id=="kinship":return "There are no free settlers in this match."
	if !A.allowed(id):return "Not in a match with other players." if shared else "Switched off in rules.cfg."
	if id in A.TOWN and !expedition and !(free_play and id in A.VILLAGE_ALL):return "Choose The Long Tide for settlement orders."
	if id=="work" and village.work_group().is_empty():return "No builders available on land." if village.hand_count[row] else "Train a builder. Open Train and press Alt + 2."
	if item.kind=="spell" and (respawn>0 or leader==null or leader.hp<=0):return "Your Navigator is back in %d s."%maxi(1,ceili(respawn))
	var held=item.kind=="spell" and worship!=null and worship.held(id)
	if !testing and !held and mana<light_cost(id):return "You need "+str(light_cost(id))+" light."
	if !testing and !held and ready_time[id]>0:return "Still recharging."
	# What holds her for a moment comes last: the player's click is kept until then.
	if item.kind=="spell" and Later.why(leader,incantation)!="":return Later.why(leader,incantation)
	if item.kind=="train":
		var rescue=expedition and id=="hand" and village.hand_count[row]==0 and !training.any(func(job):return job.role=="hand")
		if player_count+training.size()+int(respawn>0)>=96:return "Your company is at full strength."
		if !rescue and player_count+training.size()+int(respawn>0)>=(96 if testing else limit):return "No free beds. Expand your village."
		if training.size()>=5:return "The hearth queue is full."
	if expedition:return village.requirement(id)
	return ""
# The same for the eye: as long as she lives her magic is never switched off. A moment
# in which she cannot cast only delays the click, see later.gd.
func shows(id)->String:
	var why=can_arm(id)
	return "" if why!="" and later.soon(id,why) else why
func light_cost(id,side=row)->int:
	return Boatyard.light(self,id,side)
func charge(id):
	if lesson and lesson.active:lesson.did(id)
	if testing:return
	var item=A.ACTIONS[id]
	if worship:worship.stores.last=""
	if item.kind=="spell" and worship and worship.held(id):
		worship.stores.last=worship.stores.take(row,id)
		return
	ready_time[id]=item.cool
	mana-=light_cost(id)
	if expedition:village.wood[row]-=item.get("wood",0)
func refund(id):
	if orders.hold("refund",null,id):return
	trace_intent("refund",null,id)
	for j in range(training.size()-1,-1,-1):
		var job=training[j]
		if job.role!=id:continue
		training.remove_at(j)
		var prev=mana
		mana=minf(150.,mana+job.light)
		if expedition:village.wood[row]+=job.wood
		inform("%s cancelled   /   %d light returned"%[A.ACTIONS[id].title,roundi(mana-prev)]+("   /   %d timber"%job.wood if job.wood else ""))
		mixbus.fx("click",.46)
		return
	reject("No "+A.ACTIONS[id].title.to_lower()+" queued.")
func arm(id):
	if armed!=id and orders.open() and A.ACTIONS.has(id) and orders.instant(id) and can_arm(id)=="":
		# Nothing to aim at. Aiming itself stays with the player.
		armed=""
		if A.ACTIONS[id].kind=="order":
			if scout:scout.deselect()
			village.selected=0
		orders.hold("arm",null,id)
		return
	trace_intent("arm",null,id)
	if armed==id:
		cancel_target()
		return
	var why=can_arm(id)
	if why!="" and !later.soon(id,why):
		reject(why)
		if id=="mage" and why==mage.why(row):mixbus.say("mage_wait")
		return
	# The ebb needs no place: the click itself is kept.
	if why!="" and id=="slack":
		later.keep(id,leader.p,why)
		return
	var item=A.ACTIONS[id]
	armed=""
	if item.kind=="train":
		charge(id)
		training.append({"role":id,"producer":rally.source_id(id),"left":.075 if testing else item.duration,"light":0 if testing else item.light,"wood":item.get("wood",0) if expedition and !testing else 0})
		mixbus.fx("click",.55)
		inform(item.title+" training   /   "+str(training.size())+" in queue")
		return
	if item.kind=="order":
		if scout:scout.deselect()
		village.selected=0
		village.call_to_work()
		return
	if id=="slack":
		# There is nothing to aim. The sea chooses the ground.
		armed=""
		if leader.ship:reject("Bring your navigator ashore first.")
		else:apply_cast(id,leader.p)
		return
	armed=id
	mixbus.fx("click",.45)
	expiry=0.

func reason(p,id):
	if p==null:return "Aim at the world."
	var why=can_arm(id)
	# Held for a moment only: a bad target still says at once what is wrong with it.
	if why!="" and !(A.ACTIONS.has(id) and A.ACTIONS[id].kind=="spell" and why==Later.why(leader,incantation)):return why
	var item=A.ACTIONS[id]
	if id=="campfire":return council.reason(p) if council else "Choose a place after landing."
	if item.kind in ["build","lab","boat"] and !(expedition and item.kind=="build") and omens.reserved(p,item.radius):return "Leave room around the settlers."
	if item.kind=="lab" or (testing and id=="lodge" and !expedition):
		if !world.edits.is_empty():return "Wait for the earth to settle."
		if world.altitude(p)<.29:return "Choose a dry building site."
		if !world.plot_ground(p,id):return "Choose level ground under the whole tower." if id=="tower" else "Find flatter ground."
		for pair in world.occupied:
			if p.distance_to(pair[0])<item.radius+pair[1]+.07:return "Leave room around existing buildings."
		for u in units:
			if !u.ship and u.p.distance_to(p)<item.radius+.23:return "Choose a site clear of people."
		return ""
	if item.kind=="spell":
		if !testing and basin.close(p):
			return why if item.get("relay",false) else "The oracle relays Skyfire, Firestorm and Poison Cloud."
		# From a boat or a balloon the craft itself goes closer, see casting.gd.
		if !testing and p.distance_to(leader.p)>item.range+casting.MAX_WALK:return "Out of reach. Bring your navigator closer."
		var no=spell_site(p,id)
		return no if no!="" else why
	elif item.kind=="boat":return fleet.reason(p,id)
	elif expedition:return village.reason(p,id)
	elif id=="lodge":
		if !world.edits.is_empty():return "Wait for the earth to settle."
		if p.distance_to(BASE)>11.:return "Build within 11 steps of your hearth."
		if world.altitude(p)<.52:return "Build on dry level land."
		if !world.plot_ground(p,id):return "Find flatter ground."
		for b in world.occupied:
			if p.distance_to(b[0])<b[1]+1.5:return "Leave room around other buildings."
		for u in units:
			if !u.ship and p.distance_to(u.p)<1.15:return "Clear your followers from the site."
		for b in world.props:
			if !b.get("cleared",false) and b.p.distance_to(p)<1.3:return "Find a clearing."
		if construction:return construction.preview(p)
	return ""

# A target can disappear, sink, or become occupied during the chant.
# Repeat the world checks at launch without billing the cast a second time.
func spell_site(p,id):
	if mission and mission.has_method("forbids"):
		var no=mission.forbids(id,p)
		if no!="":return no
	if basin.close(p) and A.ACTIONS[id].get("relay",false):return ""
	if id in A.OMENS:return omens.valid(id,p)
	if id in A.RITES:return rites.valid(id,p,row)
	return keepout.why(id,p,row) if keepout.shapes(id) else ""

func place_lab(p,id,angle,restoring=false):
	if !restoring and !world.build_ground(p,id):return false
	if id=="tower" and !restoring and Village.standing_lookouts(self,row)>=Village.LOOKOUT_LIMIT:return false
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
	if !orders.open():trace_intent("invoke",p,armed)
	var id=armed
	if id=="":return
	if p!=null and id=="upwell":
		for ford in active_crossings:
			if ford.distance_to(p)<keepout.RIPPLE:p=ford
	var why=reason(p,id)
	if why!="" and p!=null and later.keep(id,p,why):return
	if why!="":
		if orders.open():trace_intent("invoke",p,armed)
		if mission and mission.has_method("turned_away"):mission.turned_away(id,p)
		reject(why)
		return
	if orders.hold("invoke",p,id):
		armed=""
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

func bloom(p,side=row):
	var radius=A.ACTIONS.bloom.radius
	var neo=fx.kit!=null and fx.kit.cast("bloom",p,Vector2.RIGHT,side)
	for u in units:
		if u.ship or !tribes.is_ally(u.team,side):continue
		var at=bodies.target_point(u)
		if at.distance_squared_to(p)>radius*radius:continue
		u.hp=minf(u.max,u.hp+58.)
		if !neo:fx.casting.grace(fx,u,Color("65ffa4"),1)
	fx.hushed=neo
	fx.ritual(p,3,radius)
	if side==me:mixbus.hero("heal",p)
	else:mixbus.spot("heal",p,.67,.34)
	fx.burst(p,Color("#80ffbc"),.81,10)
	fx.hushed=false

func aim_ritual(u,p,id="",travel=.0):
	# A turn is part of the cast windup. Hold the final heading long enough
	# to finish even a full 180-degree pivot on the fixed simulation clock.
	u.spell_facing=PI/2-(p-u.p).angle() if p.distance_to(u.p)>.2 else u.yaw
	u.spell_left=.31
	if id!="":fx.casting.release(fx,u,p,id,travel)

func apply_cast(id,p):
	if id=="campfire":
		if council:council.post(p)
		return
	var item=A.ACTIONS[id]
	if item.kind=="lab":
		if !world.plot_ground(p,id) or id=="tower" and Village.standing_lookouts(self,row)>=Village.LOOKOUT_LIMIT:
			reject(Village.LOOKOUT_FULL if world.plot_ground(p,id) else "Find flatter ground.")
			return
		world.prepare_plot(p,id)
		works.begin(p,id,yaw)
		if scout:scout.deselect()
		mixbus.fx("hut")
		inform(item.title+" goes up",1.3)
		return
	if item.kind=="boat":
		if fleet.launch(p,id):
			if scout:scout.deselect()
			charge(id)
		return
	if !expedition and id=="lodge":
		if construction.place(p,item.duration,testing):
			if scout:scout.deselect()
			charge(id)
		return
	if expedition and item.kind in ["build","upgrade"]:
		if village.place(p,id):
			if scout:scout.deselect()
			charge(id)
			combat.watch.focused=0
			if fleet:fleet.deselect()
		return
	if item.kind=="spell":incantation.begin(id,p)
	else:charge(id)

func resolve_spell(id,p,origin):
	if mission and mission.spell_landed(id,p)==true:return
	fx.hushed=fx.kit!=null and fx.kit.takes(id)
	_resolve_spell(id,p,origin)
	fx.hushed=false

func _resolve_spell(id,p,origin):
	var item=A.ACTIONS[id]
	if basin.has_method("muster") and basin.close(p):basin.muster()
	if id=="slack":
		worship.slack.begin(row)
		return
	if id in A.OMENS:
		omens.cast(id,p)
		return
	if id in A.RITES or id=="miasma":
		rites.cast(id,p,origin,row)
		return
	match id:
		"upwell","undertow":
			var raise_land=id=="upwell"
			var bridge=world.reshape(p,raise_land,origin)
			shake.hit("bridge" if bridge!=null else id,p)
			aftermath.mark(p,"wash",2.32,p-origin,.70 if raise_land else .96)
			if bridge!=null:climate.spray(p,bridge)
			else:
				fx.kit.cast(id,p,p-origin,row,null,{"bridge":false})
				fx.ritual(p,0 if raise_land else 1,item.radius)
			fx.burst(p,GOLD if raise_land else CYAN,1.55)
			var sunk=0 if raise_land or !fleet else fleet.engulf(p,item.radius)
			mixbus.hero("rise" if raise_land else "rift",p)
			if raise_land and !mixbus.calls.playing:mixbus.say("risevoice")
			inform("New land rises. You can walk on it" if raise_land else ("The land sinks into the sea" if !sunk else "Undertow   /   %d %s sunk"%[sunk,"boat" if sunk==1 else "boats"]),1.45 if !sunk else 2.4)
		"skyfire":
			if !climate.strike(p):fx.thunder(p)
			climate.flash=.91
			climate.thunderlight(p)
			aftermath.mark(p,"lightning",1.82,p-origin)
			shake.hit("skyfire",p)
			bodies.blast(p,1.48,54.,Vector2.ZERO,row,false,true,null,"skyfire")
			if basin.close(p):basin.strike(p,item.radius,56.)
			fx.ritual(p,2,item.radius)
			mixbus.hero("storm",p,.85)
			if wildlife:wildlife.blast(p,item.radius,56.,4.4,"skyfire",.9)
			for u in units.duplicate():
				if u.ship or !tribes.is_enemy(row,u.team):continue
				var at=bodies.target_point(u)
				if at.distance_to(p)<item.radius:
					u.stun=1.6
					bodies.burst(u,p,4.35,1.16,.71,"skyfire")
					hurt(u,56.,false,(at-p).normalized(),"shock")
			inform("Skyfire   /   Lightning hurts and stuns enemies",1.7)
		"bloom":
			bloom(p)
			inform("Heal   /   Up to 58 health back",1.7)
		"firestorm":
			climate.firestorm(p,row)
			mixbus.hero("meteor",p,.81)
			inform("Firestorm   /   Burning stones for 4 s",2.)
		"earthquake":
			var tear=world.fracture(p,(p-origin).angle())
			world.fault_glow=.0 if fx.hushed else 1.
			fx.kit.cast(id,p,tear)
			climate.quake(p,row)
			shake.hit("quake",p,1.,p-origin)
			mixbus.hero("quake",p,.79)
			inform("Earthquake   /   Hurts and stuns enemies",2.)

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
			elif !contact(at,cause,velocity,.92,height) and u.air<=.0:fx.burst(at,FIRE if tribes.here(u.team) else GOLD,.268,4,height)
	if u.hp>0:
		if covert and amount>0. and u.role=="turncoat":covert.wounded(u)
		return
	if covert and u.role=="turncoat":covert.fallen(u)
	if u.role=="echo":fade_echo(u);return
	if u.garrison or u.reserved_watch:combat.watch.crew.casualty(u)
	if expedition:
		village.disengage(u)
		if fleet:fleet.release(u)
	roster.erase(u.id)
	u.target=-1
	tribes.fell(u)
	chosen.erase(u)
	waypoints.cancel(u)
	units.erase(u)
	u.halo.visible=false
	if u.home_phase:
		u.home_phase=0
		omens.view.return_scale(u)
	if u.hero and tribes.led(u.team):
		var was=row
		tribes.act(u.team)
		casting.clear(false)
		if incantation:incantation.interrupt()
		respawn=away_time(u.team)
		mixbus.say("fall",true)
		if row==me and armed!="" and A.ACTIONS[armed].kind=="spell":cancel_target()
		if worship:worship.fell(u)
		else:inform("Navigator returning in 14 seconds. Protect the hearth!",5.)
		tribes.act(was)
	elif u.hero and worship:worship.fell(u)
	mixbus.spot("fallen",at,.34,.51,u.id)
	if rally and u.get("egress"):rally.cancel(u,true)
	bodies.kill(u,velocity,cause)
	Footing.release(u.node)
# How long a fallen Navigator stays away. Ours and those of other players are back
# after 14 seconds, a computer that fights against people waits two minutes.
func away_time(team)->float:
	if shared and bots and bots.leads(team):
		for t in tribes.list:
			if t.out<.0 and !bots.leads(t.row) and tribes.is_enemy(t.row,team):return A.RIVAL_RETURN
	return 14.
func choose_target(u):
	if u.role in ["echo","hand"]:return null
	var enemy=null
	var vision=5.1 if u.hero else 3.65
	var reach=vision
	for o in units:
		if tribes.is_ally(o.team,u.team) or o.ship or o.garrison or o.hp<=0:continue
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
		if f.kind=="fireball":
			mage.look.drop(f.serial)
			mage.land(f)
			continue
		combat.arrows.landed(f)
func draw_flights():
	for f in flights:
		if f.age<0. or !f.has("from"):continue
		if f.kind=="fireball":
			mage.look.draw(f)
			continue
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
		if u.index<u.route.size():reroute(u)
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
		u.speed=move_toward(u.speed,(1.48 if u.panic else (1.10 if shared or u.team==0 else .99))*haste,dt*6.8)
		if mission and !u.has("front") and mission.is_guide(u):u.speed=minf(u.speed,mission.escort_speed())
		var next_pos:Vector2=combat.pass_step(u,step,dt*u.speed)
		u.p=next_pos
		if previous.distance_squared_to(next_pos)>.000002:heading=PI/2-(next_pos-previous).angle()
		if climate.state.z>.32:world.foot(u)
		if u.route[u.index].distance_to(next_pos)<.025:
			u.index+=1
			if u.index>=u.route.size():u.order=false
		if mixbus.has_method("foot"):mixbus.foot(u)
		elif u.team==me:mixbus.spot("walk",u.p,.095,1.44,u.id)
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
# The gates of a shared match. row: who holds it, side: whose alliance the ring
# is filling for, w: how far, 0 to 1. Allies fill it together and never empty
# it for each other. The strongest tribe of the alliance there becomes the
# owner; an ally who comes later does not take it over. own and v are what the
# player at this PC sees, no rule reads them.
func capture_shared(dt):
	var weight=[]
	for gate in gates:weight.append([0,0,0,0])
	for u in units:
		if u.team<0 or u.untouchable or u.ship or u.ragdoll or u.garrison or u.panic or u.home_phase or u.role=="echo" or u.air>.0 or u.debark>.0 or u.hp<=0. or u.drown>.0:continue
		for i in gates.size():
			if u.p.distance_to(gates[i].p)<3.95:
				weight[i][u.team]+=2 if u.hero else 1
				break
	for t in tribes.list:t.ranked=0
	var turned=[]
	for i in gates.size():
		var gate=gates[i]
		var sides={}
		var first=-1
		for r in tribes.n:
			if !weight[i][r]:continue
			sides[tribes.side[r]]=sides.get(tribes.side[r],0)+weight[i][r]
			if first<0 or weight[i][r]>weight[i][first]:first=r
		gate.fight=sides.size()>1
		var prev=gate.row
		if sides.size()==1:
			var side=tribes.side[first]
			var step=dt*minf(4,sides[side])*.033
			if gate.w<=.0:gate.side=side
			if gate.side==side:
				gate.w=minf(1.,gate.w+step)
				if gate.w==1. and gate.row<0:gate.row=first
			else:
				gate.w=maxf(.0,gate.w-step)
				if gate.w==.0:
					gate.row=-1
					gate.side=side
		if gate.row>=0:tribes.list[gate.row].ranked+=1
		turned.append(prev)
	tribes.Edge.recount(self)
	for i in gates.size():show_gate(gates[i],turned[i],weight[i])

func show_gate(gate,prev,weight):
	var ours=gate.side==tribes.side[me]
	var was=gate.own
	gate.v=gate.w if ours else -gate.w
	gate.own=0 if gate.row<0 else (1 if ours else -1)
	var here=0
	var foes=0
	for r in tribes.n:
		if tribes.is_ally(r,me):here+=weight[r]
		else:foes+=weight[r]
	if was!=gate.own or gate.own==1:mixbus.gate_state(gate.p,was,gate.own,here,foes)
	if gate.row==me and foes>0 and here==0 and !gate.get("alert",false):
		tribes.say(me,"watch",true)
		tribes.tell(me,gate.name+" gate under attack. Send defenders!",3.)
		gate.alert=true
	if foes==0:gate.alert=false
	gate.orb.position=gate_heart(gate)
	if prev==gate.row:return
	var col=tribes.color(gate.row)
	gate.orb.material_override=fx.gate_light(col)
	fx.burst(gate.p,col,1.5)
	if gate.row>=0:fx.ritual(gate.p,4,3.8)
	var news=tribes.Edge.news(self,gate,prev) if tribes.alive(me) else ""
	if news!="":tribes.tell(me,news,6.,gate.p)

func capture(dt):
	if shared:
		capture_shared(dt)
		return
	var owned=0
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
		elif people==0 and foes>0:gate.v=maxf(-1.,gate.v-dt*minf(3,foes)*.028)
		var prev=gate.own
		if gate.v==1.:gate.own=1
		if gate.v==-1.:gate.own=-1
		if (gate.own==1 and gate.v<=0) or (gate.own==-1 and gate.v>=0):gate.own=0
		if prev!=gate.own or gate.own==1:mixbus.gate_state(gate.p,prev,gate.own,people,foes)
		if gate.own==1:
			owned+=1
			if foes>0 and people==0 and !gate.get("alert",false):
				mixbus.say("watch",true)
				inform(gate.name+" gate under attack. Send defenders!",3.)
				gate.alert=true
			if foes==0:gate.alert=false
		var col=CYAN if gate.own==1 else (FIRE if gate.own==-1 else GOLD)
		gate.orb.position=gate_heart(gate)
		if prev!=gate.own:
			gate.orb.material_override=fx.gate_light(col)
			fx.burst(gate.p,col,1.5)
			if gate.own!=0:fx.ritual(gate.p,4,3.8)
			if gate.own==1 and expedition and !mission:inform("%s gate is yours   /   It gives you Light for spells. To score, hold the marked gate with two people for the last 26s."%gate.name,4.5)
	if expedition:
		ranked=owned
		return
	if ranked!=owned:
		if owned>ranked:
			mixbus.say("both" if owned==2 else "one",true)
			inform("Both gates are yours. Hold them for 65 seconds to win." if owned==2 else "1 gate is yours. Capture the second one.",4.)
		else:
			mixbus.say("lost",true)
			inform("You lost a gate. Take it back!",3.5)
		ranked=owned
	if ranked==2:hold+=dt
	else:hold=0.
func completed_lodges():
	if expedition:return village.completed_lodges[row]
	var ready=0
	for l in lodges:
		if l.time<=.0:ready+=1
	return ready
func light_income():
	return tide.income(player_count,village.completed_lodges[row],ranked) if expedition and tide else .44+.045*player_count+.105*completed_lodges()+.3*ranked
# Private performance counters. Keep timings outside game state and exclude
# the reporting overhead from the following bucket. Disabled during play.
func _sim_bucket(label:String,began:int)->int:
	combat.sampled(label,began)
	return Time.get_ticks_usec()

func sim(dt):
	if shared:tribes.act(0)
	_step(dt)
	if shared:tribes.act(me)

func _step(dt):
	orders.step()
	var perf_stamp:int=Time.get_ticks_usec() if combat.profile_enabled else 0
	tick_count+=1
	elapsed+=dt
	ai_timer-=dt
	intro-=dt
	marking-=dt
	for t in tribes.list:t.home_flash-=dt
	hostile-=dt
	if shared and tick_count%20==0:tribes.watch_allies()
	mixbus.hot=hostile>0 or tribes.tribe(me).home_flash>0
	world.tick(dt)
	if scout:scout.step(dt)
	aftermath.step(dt)
	if perf_stamp:perf_stamp=_sim_bucket("s_world",perf_stamp)
	for r in tribes.n:
		if tribes.turn(r):casting.step()
	tribes.act(0)
	rites.step(dt)
	omens.step(dt)
	water.step(dt)
	if perf_stamp:perf_stamp=_sim_bucket("s_spells",perf_stamp)
	step_flights(dt)
	if perf_stamp:perf_stamp=_sim_bucket("s_flights",perf_stamp)
	if shared:
		for r in tribes.n:
			if tribes.turn(r):household(dt)
		tribes.act(0)
	else:household(dt)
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
	for r in tribes.n:
		if tribes.led(r) and tribes.turn(r) and home_guard:home_guard.step()
	tribes.act(0)
	if perf_stamp:perf_stamp=_sim_bucket("s_orders",perf_stamp)
	if !roads.is_empty():find_roads()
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
	mage.step()
	if perf_stamp:perf_stamp=_sim_bucket("s_bodies",perf_stamp)
	capture(dt)
	if perf_stamp:perf_stamp=_sim_bucket("s_gates",perf_stamp)
	for r in tribes.n:
		if tribes.turn(r) and incantation:incantation.step()
	tribes.act(0)
	if flightlife:flightlife.step()
	if perf_stamp:perf_stamp=_sim_bucket("s_birds",perf_stamp)
	if covenant:covenant.step()
	if perf_stamp:perf_stamp=_sim_bucket("s_priests",perf_stamp)
	if testing:
		hp=480.
		mana=150.
		if free_play and village:village.wood[0]=maxi(village.CAP,village.wood[0])
	elif expedition:
		if mission:mission.resolve(dt)
		elif tide:tide.resolve(dt)
		elif hp<=0 or village.red_health<=0:finish(hp>0)
	elif hp<=0 or hold>=GOAL:finish(hp>0)
	if perf_stamp:combat.sampled("s_end",perf_stamp)
	orders.stepping=false
# Light, the Navigator's return and the training queue of the tribe in g.row.
func household(dt):
	for i in ready_time:ready_time[i]=maxf(0.,ready_time[i]-dt)
	mana=minf(150.,mana+(worship.income(row,dt*light_income(),mana) if worship else dt*light_income()))
	if expedition and tide and tide.rival:tide.rival.credit(dt)
	if respawn>0:
		if testing:respawn=.01
		respawn-=dt
		if respawn<=0:
			leader=spawn(tribes.place(row,Vector2(1.97,-1.7)),row,true)
			if !porter.home_door(leader):fx.burst(leader.p,tribes.glow(row,[CYAN,FIRE]),1.4)
			if worship:worship.returned(leader)
			mixbus.say("returning",true)
			inform("Navigator returned   /   H to select",3.)
	if !training.is_empty():
		training[0].left-=dt*tribes.pace(row)
		if training[0].left<=0:
			var job=training.pop_front()
			recruit(job.role,job.get("producer",0))

func recruit(role="guardian",producer=0):
	var u=rally.recruit(role,producer)
	if u!=null:
		if mission:mission.recruit_ready(u)
		mixbus.say("mage_ready" if role=="mage" else role)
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
	if shared and lobby:lobby.decided(won)
	if cinema:cinema.close()
	var story=[] if shared else ending_scenes(won)
	if lesson:lesson.stop()
	if rally and !expedition and hp<=.0:rally.lost(1)
	if mission:atlas_log.finish(stage_index,won)
	photo=false
	hud.visible=true
	state="won" if won else "lost"
	final_t=0.
	result_wait=1.53 if hp<=.0 or (expedition and village and village.red_health<=.0) or shared else .0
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
	focus=tribes.list[me].home if shared else (tide.final_focus if expedition and tide else (GATES[1] if won else BASE))
	zoom=20.
	board.process_mode=Node.PROCESS_MODE_DISABLED
	celebration=load("res://triumph.gd" if shared else "res://celebration.gd").new(self,result_wait) if won and story.is_empty() else null
	# The music and the picture tell it, no voice.
	if celebration and shared:victory_line=""
	if !story.is_empty():
		# The scene carries the voice, the music and the meaning. The card
		# waits for its last picture, or for the player to skip there.
		celebration=null
		victory_line=""
		cinema.chain(story,func():
			result_wait=final_t+.35,result_wait)
		result_wait=INF
	if celebration:result_wait+=celebration.length()
	if fx.has_method("finish"):fx.finish()
	print("RESULT ",state," ",elapsed," kills ",dead," hp ",hp)
# From the field, put the port up before rebuilding the moving title
# scene. The synchronous menu() path is also used during save rollback.
func return_to_title():
	if booting or exit_requested:return
	leave_match()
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

func leave_match():
	restore_speed()
	if shared and link and !(lobby and lobby.staying):link.leave()

# A shared match always runs at normal speed, pictures included.
var own_speed=.0
func restore_speed():
	if own_speed>.0:settings.speed=own_speed
	own_speed=.0

# A match with other people: the seed and the rules come from the host, and
# every PC builds the whole world anew before the first step.
func begin_shared(with,setup:Dictionary):
	if booting:return
	link=with
	if stage_index>=0:atlas.leave()
	stage_index=-1
	shared_map=setup.get("map","") if !Planet.SharedMaps.find(setup.get("map","")).is_empty() else ""
	expedition=setup.get("map","")=="long" or shared_map!=""
	Rules.impose(setup.get("rules",{}))
	match_sides=setup.get("alliances",[]).slice(0,4)
	map_seed=int(setup.seed)
	bots=preload("res://net/bots.gd").new(self,setup)
	repeat_seed=true
	sharing=true
	front=false
	await begin()
	if !shared:
		# No world was built, the original game is missing for example.
		sharing=false
		Rules.release()
		link.leave()
		return
	link.loaded(orders.Mark.text(self))

func menu():
	leave_match()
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
	vips.clear()
	expiry=0.
	new_match(true)
func pause_game():
	photo=false
	hud.visible=true
	if shared and state in ["play","pause"]:
		# The menu opens over a world that goes on.
		state="pause" if state=="play" else "play"
		drag=null
		rotating=false
		mixbus.fx("click",.36)
		return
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
	if state=="play" and dt>0. and !(lobby and lobby.covering()):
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
	var rate:float=1. if shared else settings.speed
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
		if shared and !link.can_step(tick_count):
			step_bank=minf(step_bank,.1)
			break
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

# A picture that took longer than half a second is written down with what was going on,
# so a report of a stutter can be looked up in the log.
var last_frame=0
var slow_frames=0
func note_slow():
	var now=Time.get_ticks_msec()
	var took=now-last_frame
	if last_frame>0 and took>500 and !booting and slow_frames<60:
		slow_frames+=1
		print("SLOW ",took," ms at ",now," state ",state," room ",lobby.view if lobby else ""," memory MB ",OS.get_static_memory_usage()>>20," video MB ",int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))>>20," compiled ",Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)+Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS))
	last_frame=now

func _process(dt):
	note_slow()
	if link:link.pump(dt)
	# In a match with other people the open menu does not stop the world.
	var covered:bool=shared and state=="pause"
	if covered:state="play"
	_frame(dt)
	if covered and state=="play":state="pause"

func _frame(dt):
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
		elif tracking and fleet and fleet.selected():focus=fleet.art.place(fleet.selected())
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
	if state=="play":
		later.frame()
		if fleet:fleet.fold()
	vignette.paint(self)
	if watch:watch.mark("simulation")
	if state=="play" and evening:
		# The light follows the camera and may never be late. Materials and
		# boats read the battle clock, which stands still between two ticks.
		# They are never more than one frame late.
		climate.light(dt*settings.speed)
		sky_debt+=dt*settings.speed
		sky_waits=!calm and !sky_waits
		if !sky_waits:
			climate.things(sky_debt)
			sky_debt=.0
		else:climate.hold_light()
	elif state=="menu" or state=="play":climate.update(dt*settings.speed if state=="play" else dt)
	if climate and (state=="menu" or state=="play" or state in ["won","lost"] and !cinema.on_stage()):climate.falling(dt*settings.speed if state=="play" else dt,dt)
	if state=="play" and scout and climate and !front:climate.fly_scout()
	if watch:watch.mark("weather")
	if flightlife and state in ["menu","play","won","lost"]:flightlife.render()
	if lanterns and state in ["menu","play","won","lost"]:lanterns.render()
	if tidepools and (state=="play" or (state=="menu" and front)):tidepools.render()
	if fauna and state in ["play","won","lost"]:fauna.render()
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
		mage.look.render()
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
	if armed=="echo" and world.altitude(ground)>.18 and can_arm(armed)=="" and rites.valid(armed,ground,row)!="":
		# Nudge the preview as well as the actual cast into a visible gap.
		for j in 17:
			var q=ground+Vector2.from_angle(2.4*j)*(.23+.04*j)
			if rites.valid(armed,q,row)!="":continue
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
	press_craft=0
	# Tap what was under the pointer when it went down. A running
	# fighter or a camera kick can move a full hit radius by release.
	press_ally=pick_ally(s)
	# A tower takes the clicks beside a person, never those on the body.
	if press_ally and expedition and combat.watch.pick(s) and tap_distance(by_id(press_ally),s)>1.15:press_ally=0

func choose_box(a,b,append,held=0,craft=0):
	var gap=a.distance_to(b)
	var box=gap>TAP_SLIP
	if box and craft:
		# The button went down on a boat or a balloon, and she is selected already.
		if gap<TAP_FLICK and Time.get_ticks_msec()-press_at<TAP_QUICK or gap<44.:return
	if craft and !box:return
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
		if !best or best.team!=me or (mission and mission.is_guest(best)) or best.hp<=.0 or best.ship or best.garrison or best.role=="echo" or !visible_at(best.p):return
	if !box and !best and !append and hud.offer_settler(b):return
	if rally:rally.blur()
	if scout:scout.deselect()
	if village:village.selected=0
	if expedition and !append and !box and !best and combat.watch.select_at(b):return
	combat.watch.focused=0
	if !append:
		chosen.clear()
		if fleet:fleet.deselect()
	if box:
		var rect=Rect2(a,b-a).abs()
		var caught=units.filter(func(u):return tappable(u) and boxed(u,rect))
		# Like the Army button: with a fighter in the frame the builders and spies stay
		# at their work. Shift adds everybody on purpose. A story that ferries a whole
		# people across counts on all of them.
		if !append and !(mission and fleet and fleet.passage.ledger()) and caught.any(func(u):return u.role not in ["hand","turncoat"]):
			caught=caught.filter(func(u):return u.role not in ["hand","turncoat"])
		for u in caught:
			if !chosen.has(u):chosen.append(u)
		# Boats and balloons the frame touches come along, alone or beside the people.
		if fleet:
			var ids=fleet.framed(rect)
			if !ids.is_empty():
				fleet.gather(fleet.squad+ids)
				if chosen.is_empty():mixbus.pick("balloon" if fleet.selected().air else "boat")
		if chosen.is_empty() and (!fleet or !fleet.current) and !append and scout and scout.boxed(rect):
			scout.select()
			return
	elif !best:
		best=by_id(pick_ally(b))
	if best!=null:
		if append and chosen.has(best):chosen.erase(best)
		else:chosen.append(best)
	answered()
	if !chosen.is_empty():
		var selection_kind="group" if chosen.size()>1 or box else ("leader" if chosen[0]==leader else "unit")
		if !append or best or box:mixbus.pick(selection_kind,chosen.size(),true)
	elif village and !box and !(append and fleet and fleet.current):
		var p=surface(b)
		var site=hud.pick_site(b,p)
		village.selected=site.id if site else 0
		if site:mixbus.pick("site")
	elif !expedition and !append and !box:rally.focus_home(b)
# --- groups on the number keys ------------------------------------------------------
# A group remembers people and craft. It is known on this PC only. Whoever fell is
# left out, and whoever went aboard is found in his boat or balloon. The Navigator and
# the Mage come back after they fell: the group knows them by what they are, so the new
# one has the number of the old one.
const VIPS=["navigator","mage"]
func has_group(key)->bool:
	return groups.has(key) or vips.has(key) or fleet!=null and fleet.teams.has(key)

func group_people(key)->Array:
	var out=groups.get(key,[]).filter(func(u):return u.hp>.0 and u.team==me and roster.has(u.id))
	for role in vips.get(key,[]):
		var u=vip(role)
		if u!=null and !out.any(func(o):return o.id==u.id):out.append(u)
	return out

func vip(role):
	var u=leader if role=="navigator" else mage.alive(me)
	return u if u!=null and u.hp>.0 and u.team==me and roster.has(u.id) else null

# Who of these two is selected now, aboard one of the selected craft too.
func vips_here()->Array:
	var out=[]
	for role in VIPS:
		var u=vip(role)
		if u!=null and (chosen.any(func(o):return o.id==u.id) or u.ship and fleet and u.ship in fleet.squad):out.append(role)
	return out

func keep_vips(key,more=[]):
	var list=vips_here()
	for role in more:if !(role in list):list.append(role)
	if list.is_empty():vips.erase(key)
	else:vips[key]=list

# A group with nobody in it but one who comes back: when.
func vip_wait(key)->String:
	var list=vips.get(key,[])
	if "navigator" in list and respawn>.0:return "Your Navigator is back in %d s."%ceili(respawn)
	if "mage" in list:
		if mage.training(me):return "Your Mage is in training."
		return mage.why(me) if mage.why(me)!="" else "Train a new Mage, he takes this number again."
	return ""

func save_group(key):
	var craft=fleet.squad.duplicate() if fleet else []
	if chosen.is_empty() and craft.is_empty():
		if key>=KEY_1 and key<=KEY_9:inform("Select somebody first. Then Ctrl + %d saves them as group %d."%[key-KEY_0,key-KEY_0],3.)
		return
	groups[key]=chosen.duplicate()
	keep_vips(key)
	if fleet:
		if craft.is_empty():fleet.teams.erase(key)
		else:fleet.teams[key]=craft
	mixbus.pick("group",chosen.size()+craft.size())
	_group_words(key,"saved")

func join_group(key):
	if chosen.is_empty() and !(fleet and fleet.current):
		inform("Select somebody first. Then Shift + Ctrl + %d adds them to group %d."%[key-KEY_0,key-KEY_0],3.)
		return
	var people=group_people(key)
	var known={}
	for u in people:known[u.id]=true
	for u in chosen:
		if !known.has(u.id):people.append(u)
	groups[key]=people
	keep_vips(key,vips.get(key,[]))
	if fleet:
		var ids=fleet.teams.get(key,[]).filter(func(id):return fleet.registry.has(id))
		for id in fleet.squad:
			if !(id in ids):ids.append(id)
		if !ids.is_empty():fleet.teams[key]=ids
	mixbus.pick("group",chosen.size())
	_group_words(key,"now has more")

func _group_words(key,what):
	if key<KEY_1 or key>KEY_9:return
	var n=group_people(key).size()
	var m=fleet.teams.get(key,[]).size() if fleet else 0
	var words=[]
	if n:words.append("1 person" if n==1 else "%d people"%n)
	if m:words.append("1 craft" if m==1 else "%d craft"%m)
	inform("Group %d %s   /   %s   /   %d calls it, twice goes there"%[key-KEY_0,what,", ".join(words),key-KEY_0],3.)

func call_group(key):
	var people=group_people(key)
	var ids=fleet.teams.get(key,[]).filter(func(id):return fleet.registry.has(id)) if fleet else []
	if fleet:
		for id in fleet.carriers(people):
			if !(id in ids):ids.append(id)
	var posted=!people.is_empty()
	people=people.filter(func(u):return !u.ship and !u.garrison and !u.reserved_watch)
	if people.is_empty() and ids.is_empty() and posted:
		# All of them stand in lookouts: nobody is selected then.
		combat.watch.focused=0
		chosen=[]
		if fleet:fleet.deselect()
		if key>=KEY_1 and key<=KEY_9:inform("Group %d is on watch. Select the lookout, U calls the archer down."%(key-KEY_0),3.)
		return
	if people.is_empty() and ids.is_empty() and vip_wait(key)!="":
		inform(("Group %d    /    "%(key-KEY_0) if key>=KEY_1 and key<=KEY_9 else "")+vip_wait(key),3.)
		return
	if people.is_empty() and ids.is_empty():
		if key>=KEY_1 and key<=KEY_9:inform("Group %d is empty. Select people or craft and press Ctrl + %d."%[key-KEY_0,key-KEY_0],3.)
		return
	var now=Time.get_ticks_msec()
	var twice=called[0]==key and now-called[1]<420
	called=[key,now]
	if rally:rally.blur()
	if scout:scout.deselect()
	combat.watch.focused=0
	if village:village.selected=0
	armed=""
	chosen=people
	if fleet:fleet.gather(ids)
	if !people.is_empty():mixbus.pick("group",people.size(),true)
	else:mixbus.pick("balloon" if fleet.selected().air else "boat")
	if !twice:return
	# The second press goes there: to whoever stands nearest the middle of them all.
	var spots=people.map(func(u):return u.p)
	if fleet:for c in fleet.picked():spots.append(c.p)
	var middle=Vector2.ZERO
	for p in spots:middle+=p/spots.size()
	var best=spots[0]
	for p in spots:if p.distance_squared_to(middle)<best.distance_squared_to(middle):best=p
	tracking=false
	focus=best
	zoom=minf(zoom,25.)

# The number of the first group somebody belongs to, for all that are selected:
# {"u": person -> number, "c": craft -> number}.
func group_numbers()->Dictionary:
	var out={"u":{},"c":{}}
	for n in range(9,0,-1):
		for u in group_people(KEY_0+n):
			if u.hp>.0:out.u[u.id]=n
		if fleet:for id in fleet.teams.get(KEY_0+n,[]):out.c[id]=n
	return out

# --- Shift + right-click: one more point of the route ---------------------------------
# What there is to do at that point: an enemy, a craft to board, or work.
func act_at(p)->Array:
	for gate in gates:
		if p.distance_to(gate.p)<2.7:return ["",0]
	if fleet and !chosen.is_empty():
		for c in fleet.items:
			if c.team==row and c.p.distance_to(p)<1.18:return ["board",c.id]
	if !chosen.is_empty():
		if worship and (worship.vigils.near(p,.75)!=null or worship.cells.near(p)!=null):return ["task",0]
		if village and village.work_preview(p) not in ["","invalid"]:return ["task",0]
	var foe=foe_at(p)
	if !foe.is_empty() and !(foe[0]=="site" and combat.protected_hearth(foe[1])):return [foe[0],foe[1].id]
	return ["",0]

func add_point(s,p):
	var act=["",0]
	var t=combat.watch.pick(s)
	var wolf=combat.wolf_at(s)
	var craft=fleet.at_screen(s,false) if fleet else null
	var stone=worship.at_screen(s) if worship and !chosen.is_empty() else null
	if stone:
		act=["task",0]
		p=stone.p
	elif t and tribes.is_enemy(row,t.team):
		act=["tower",t.id]
		p=t.p
	elif wolf and !craft:
		act=["wolf",wolf.id]
		p=wolf.p
	elif craft and craft.team!=me and tribes.is_enemy(row,craft.team):
		act=["craft",craft.id]
		p=craft.p
	elif craft and craft.team==me and !chosen.is_empty():
		act=["board",craft.id]
		p=craft.p
	else:
		p=hud.project_point(s,p)
		if p==null:return
		act=act_at(p)
	waypoints.command(p,false,act[0],act[1])

func watch_basin():
	trace_intent("basin")
	if shared:inform("The Oracle Basin is closed in this match.",3.);return
	if basin.has_method("muster"):basin.muster()
	tracking=false
	armed=""
	focus=world.BASIN+Vector2(-1.,1.)
	bearing=0.
	zoom=36.
	inform("Oracle Basin    /    Support blue with Skyfire, Firestorm or Poison Cloud    /    Space   Home",5.)
func watch_scout():
	if scout:scout.follow()
	elif shared:inform("The battle scout stays at home in this match.",3.)
func look_at_place(p):
	if scout:scout.deselect()
	tracking=false
	focus=p
	zoom=minf(zoom,20.)
	hud.tips.lead(p)
func go_home():
	if scout:scout.deselect()
	tracking=false
	focus=BASE
	bearing=0.
	zoom=25.
const PICK_FIRST=NOBODY
func _input(e):
	orders.live=true
	_command(e)
	orders.live=false
	# Done: nobody needs to read it any longer.
	if expiry>.0 and notice==PICK_FIRST and (!chosen.is_empty() or fleet and fleet.current):expiry=.0
	if orders.prompt and !shared:orders.flush()

# Keys that would stop, save, load, restart or bend a match with other people.
func barred(e)->bool:
	return (e.keycode==KEY_P and e.alt_pressed) or (e.ctrl_pressed and e.keycode in [KEY_S,KEY_L]) or (e.keycode==KEY_R and state=="pause")

func _command(e):
	if pointer:pointer.notice(e)
	if lobby and !exit_requested and lobby.event(e):
		get_viewport().set_input_as_handled()
		return
	if !is_instance_valid(hud) or booting or exit_requested:return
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
		if shared and barred(e):
			inform("Not in a match with other players.",2.6)
			get_viewport().set_input_as_handled()
			return
		if e.keycode==KEY_P and e.alt_pressed and state in ["play","pause"]:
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
			if e.keycode==KEY_S:archive.save()
			else:archive.restore()
			return
		if e.keycode==KEY_M:settings.toggle("sound")
		if state=="menu" and e.keycode in [KEY_T,KEY_L] and !e.ctrl_pressed and !e.alt_pressed and !e.meta_pressed:
			expedition=e.keycode==KEY_L
			begin()
			return
		if e.keycode==KEY_R and state=="pause":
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
				if !orders.hold("abort"):
					trace_intent("abort")
					casting.abort()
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
		var slot=A.digit(e)
		if slot>=0:
			var page=A.key_page(e,page_index)
			if page<0:
				if !e.ctrl_pressed:call_group(KEY_1+slot)
				elif e.shift_pressed:join_group(KEY_1+slot)
				else:save_group(KEY_1+slot)
				get_viewport().set_input_as_handled()
				return
			var row=A.items(page,expedition)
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
				inform("Volcano   /   N   Weather     Space   Home",4.)
			KEY_I:
				tracking=false
				focus=world.ISLET
				bearing=0.
				zoom=21.
				inform("The outlying shrine   /   Space   Home",4.)
			KEY_P:pause_game()
			KEY_F:select_army()
			KEY_SPACE:go_home()
			KEY_R:
				if mission and mission.has_method("press_button") and !mission.button().is_empty() and !orders.hold("press"):mission.press_button()
			KEY_K:builders()
			KEY_BACKSPACE:halt()
			KEY_Y:
				if mission:mission.visit()
				elif tide:tide.visit()
			KEY_DELETE:
				if village and hud.orders.can_cancel_site():village.cancel_site()
				elif fleet and fleet.raising:fleet.raising.cancel()
			KEY_O:
				combat.watch.focused=0
				if fleet:
					fleet.cycle()
					if scout and fleet.selected():scout.deselect()
			KEY_U:
				if combat.watch.selected():combat.watch.release(combat.watch.selected(),e.shift_pressed)
				elif fleet:fleet.unload()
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
				focus=BASE if zoom<55. else Vector2(0,0)
			KEY_T:
				if scout and scout.selected and !tracking:scout.follow()
				else:tracking=!tracking
			KEY_B:
				if shared:
					inform("No marked crossings on this map.   /   Y   Next gate",3.)
					return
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
				if e.ctrl_pressed:save_group(e.keycode)
				elif has_group(e.keycode):call_group(e.keycode)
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
			choose_box(drag,s,e.shift_pressed,press_ally,press_craft)
			press_ally=0
			press_craft=0
			drag=null
		return
	if !photo and hud.press(s,b,e.shift_pressed,e.ctrl_pressed,e.alt_pressed):return
	if state!="play":return
	var p=surface(s)
	# An enemy under the pointer comes before the gate he stands at.
	var ground0=p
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
			rally.right(s,p)
			return
		# Shift: one more point of the route. Ctrl: go there and do not stop to fight.
		var forced=e.ctrl_pressed and !e.alt_pressed and !e.shift_pressed
		if e.shift_pressed and !e.alt_pressed and (!chosen.is_empty() or fleet and fleet.current):
			if p!=null:add_point(s,p)
			return
		if !forced and !e.alt_pressed and !e.shift_pressed and strike_under(s,ground0):return
		if fleet and fleet.current and chosen.is_empty() and !forced and fleet.right_on_self(s):return
		if village and !chosen.is_empty():village.selected=0
		var stone=worship.at_screen(s) if worship and !chosen.is_empty() and !forced and !e.alt_pressed else null
		if stone:
			send(stone.p)
			return
		if !chosen.is_empty() and e.alt_pressed and p!=null:waypoints.command(p,true)
		elif !forced and covert and expedition and p!=null and covert.direct(s,p):return
		elif !forced and combat.watch.direct(s):return
		elif !forced and !e.alt_pressed and !chosen.is_empty() and combat.direct_wolf(s):return
		elif !forced and !e.alt_pressed and !chosen.is_empty() and hud.offer_settler(s,true):return
		elif fleet and !chosen.is_empty() and !forced:
			var ferry=fleet.at_screen(s,false)
			if ferry:
				if orders.hold("ferry",null,"",false,ferry.id):return
				trace_intent("ferry",null,"",false,ferry.id)
				if ferry.team==me:fleet.request(ferry,chosen.duplicate())
				else:mark_foe(ferry.p)
				return
			p=hud.project_point(s,p)
			if p!=null:send(p,false)
		elif p!=null:send(p,forced)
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
		elif fleet and fleet.at_screen(s):
			if rally:rally.blur()
			if scout:scout.deselect()
			var craft=fleet.at_screen(s)
			if e.double_click:fleet.select_kind(craft)
			elif e.shift_pressed:fleet.toggle(craft)
			else:fleet.select(craft)
			# A frame may begin here as well.
			start_selection(s)
			press_ally=0
			press_craft=craft.id
			return
		elif mission and mission.click(s,p):return
		elif scout and scout.at_screen(s):scout.select()
		elif e.double_click and !pick_ally(s):select_army()
		else:start_selection(s)

func _notification(what):
	if what==NOTIFICATION_WM_CLOSE_REQUEST:
		if !exit_requested and lobby and lobby.hold_exit():return
		if !exit_requested and !booting and !constructing and is_instance_valid(hud) and hud.book and hud.book.protect("exit"):return
		close_game()
func close_game():
	if exit_requested:return
	if lobby:lobby.closing()
	leave_match()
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
