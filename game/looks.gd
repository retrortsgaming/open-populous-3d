extends RefCounted
# Build 45 visual switchboard. Every new look has an id and keeps its build 44
# path, so one line turns it back without touching code or rebuilding.
#   looks.cfg beside the player (or in the user folder):
#     [looks]
#     terrain=false
# Tests may pass look_off=terrain,water or look_only=water or look_off=all.
# Add a row here with each new look: id -> [title, what changed, when].
# when is "live" (changes at once), "world" (with the next world, the default)
# or "restart" (read once when the game starts). Settings > Looks lists every row by itself.
const ROWS={
	"grade":["Colour script","Every hour gets a warm key, a cool shadow and its own sky; one small tone curve per state"],
	"light_shape":["Shaped light","Sun shadows crisp at the foot, fires fade under daylight, lightning lights the land from its side"],
	"lens":["Close lens","Only what nearly touches the camera goes soft"],
	"swell":["Sea with scale","Long swell, chop and ripples, calm lanes, colour by depth, one clear path of light"],
	"sea_moods":["Storm, night and ice","Dark night water, storm crests in lines with streaks, plates of ice at the winter shore"],
	"night_side":["The planet from outside","A real night side with a warm edge, home lights, a thin cloud shell and a sunlit rim of air"],
	"wet_weather":["Rain you believe","Fine slanted drops in gusts, wet ground with puddles and rings, far land lost in rain, no stars through cloud"],
	"low_mist":["Low mist","Mist in hollows, groves and over cold water; far haze takes the colour of its own horizon"],
	"cloudscape":["Clouds with form","Smaller flat-based clouds with curled edges, lit from the sun side, at half resolution"],
	"ground_material":["Ground you could walk on","Short grass, dry grass and bare soil with ragged edges, tufts and stones, worn ways"],
	"grass_far":["Grass at command distance","Grass clumps and flowers beyond the near blades, in two rings that move with the wind"],
	"wet_sand":["A real waterline","Dry, damp and mirror-wet sand, lace foam that runs up and drains, dark tide line on cliffs"],
	"rock_strata":["Rock with bones","Tilted beds with sharp upper edges, cool cavities and warm ledges"],
	"groves":["A forest, not a scatter","Leafy crowns, firs on the heights, palms by the shore, bushes in the shade"],
	"winter_ground":["Snow as a material","Snow by slope and wind, bare rock ribs, blue shadow, sparkle, drifts"],
	"spell_kit":["Spell kit","Shared smoke, debris, light pool and ground marks. Off = every spell of build 44"],
	"look_upwell":["Upwell","The sea floor breaks the surface with spray, runoff and wet boulders"],
	"look_undertow":["Undertow","The sea folds in and turns a real whirlpool, with foam and wreckage"],
	"undertow_sea":["Undertow stirs the sea","Swell rings run far out from the whirlpool, with ripples, broken crests, spray at the coast and rocking boats. Off: the whirlpool from before, in a calm sea.","live"],
	"look_skyfire":["Skyfire","One heavy stroke, return stroke, dust, and a glowing black star in the ground"],
	"look_bloom":["Heal","Shoots and flowers break the soil, and stay for a minute and a half"],
	"look_gale":["Gale","A wall of dust and leaves comes first, then a leaning column of torn earth"],
	"look_tornado":["Tornado","The gale has a real inside: dark core, torn sheath, rolling foot, thrown debris, in the colour of its ground. Off: the dust cards from before"],
	"look_ward":["Shield","A shell of ivory plates that shows where it is struck"],
	"look_firestorm":["Firestorm","Burning stones with smoke trails, craters, embers and black smoke"],
	"look_earthquake":["Earthquake","The ground tears open in tilted plates, behind a curtain of dust"],
	"look_miasma":["Poison Cloud","Heavy olive fog that creeps over dying grass"],
	"look_shove":["Shockwave","A dust front that fans out and sweeps the ground"],
	"look_kinship":["Call Settlers","A warm wave of lamp light from hand to heart"],
	"story_score":["The score","A piece for each mission, battle music in three strengths, an ending for every result. Off: the ten shuffled tracks alone.","restart"],
	"snd_takes":["New recorded takes","New recordings of the alarm and the horn, of hits, swings, steps, falls and quiet spells","restart"],
	"snd_beds":["Places sound different","Own beds for wind, snow, rain and fire, for the village, the harbour and the night shore","restart"],
	"snd_battle":["The crowd of a battle","A crowd bed follows the real fighting, single blows thin out, a few moments stand forward","restart"],
	"snd_magic":["Layered magic","Every spell gathers, travels, lands and settles","restart"],
	"snd_space":["Far sounds are far","Distant effects lose their top and gain a little open air","restart"],
	"snd_scene":["Scenes you can hear","Story scenes sound with flames and rising lanterns, with hugs, landing boats and glad crowds"],
	"build_holo":["Where to build","A fine green outline and grid show free ground. Off: a soft glow."],
	"panel":["Carved interface","Walnut, gold and cloth panels, relief icons, clearer spell states, tracker, story card and notes. Off returns the yellow build 44 panel.","live"],
	"rail_wood":["Left panel: Wood","The dark wood panel of the first build 45. Off, the left panel is the yellow one of build 44.","live"],
	"panel_map":["Shaded minimap","Relief, forest, shallows and foam on the small map, with a view wedge and attack ring.","live"],
	"panel_bars":["Battle marks","Health bars with a damage tail, fewer bars in crowds, gate plates and the selection rings."],
	"ui_menus":["Stone and gold menus","Slate panels, gold frames and parchment.","live"],
	"ui_book":["Campaign keepsakes","Every finished chapter leaves an object.","live"],
	"ui_result":["Chronicle pages","Defeats, and wins without a scene, get a page.","live"],
	"ui_loading":["Chapter on the loading screen","Names the chapter you sail to, and why.","live"],
	"ui_motion":["Menu motion","Pages open with a short, soft movement.","live"],
	"unit_read":["People read first","Brighter equal team dyes, warm skin, sky and sun rim, soft contact shadow, thinner see-through outline","restart"],
	"own_bodies":["Women and children","Bodies of their own instead of a smaller man. Without their models he still stands in.","restart"],
	"crowd_life":["No clones","Cloth and skin tone differ from person to person","restart"],
	"priest_light":["Heals and bolts in their place","Green heals, attack bolts in the colour of their side, no green flood over a fight","restart"],
	"living_fire":["Living fire and smoke","Torn flame tongues, wind-bent smoke with body, embers"],
	"lived_in":["Villages that work","Hearth smoke, soot, mud, worn thatch and lit windows","restart"],
	"boats_built":["Boats are built and launched","A skiff grows from its keel, then slides into the water. Off: it fades in.","restart"],
	"cloth_life":["Cloth with weight","Travelling folds and sunlight through flags and sails"],
	"clash_dust":["Dust of a clash","Low dust behind the feet where people really fight; none on water, little in rain"],
	"snow_rings":["Song on the snow in mission 9","The sound rings lie on the ground, the mist is thinner and cooler, and arrows at the edge show the mouths outside the picture","live"],
	"song_fog":["Light in the fog in mission 9","Near things are clear, far ones pale and blue, and a warm light stands where he sings","live"],
	"lamp_sign":["Lantern sign in mission 9","A small lantern over the brother with the lamp, and dots over the families, so nobody loses them among the trees","live"],
	"hud_cache":["Panels redraw on change","Drawings are kept between changes: side rail, map, banner and notes. Off redraws all of it every frame.","restart"],
	"ground_tiles":["Ground in tiles","The planet is drawn in tiles, so only the part in view costs time. Same picture."],
	"leaf_detail":["Distant leaves","Trees and ferns use fewer triangles far away, where the difference is under a pixel."],
	"leaf_shadow":["Lighter crown shadows","A coarser set of leaves throws the shadow. The picture of the trees and ferns themselves is untouched."],
	"crowd_draw":["Instanced army","Fighters drawn as baked crowds, a few draws for everybody."],
	"crowd_fall":["Falling with the army","The thrown, dying and rising stay in the instanced army, without a skeleton each. Same motion. Needs the C++ army."],
	"hit_sparks":["Blows that spark","Hot sparks from melee and arrow hits, never thinner than a pixel"],
	"look_tsunami":["Tsunami","A solid wall of water with a throwing lip, foam run-up, driftwood, drained pools."],
	"look_caldera":["Volcano","Raw rock cone, crusting lava tongues, ash column with lightning, rubble skirt."],
	"look_tempest":["Tempest","A storm shelf joined to a darkened sky, hanging rain, six forked strokes, wet ground."],
	"look_veil":["Hiding Mist","A lit bank of mist with a clear edge and dew, instead of light hoops."],
	"look_recall":["Homeward","Travellers rise as small flames, and cross the sky to the hearth."],
	"look_hornets":["Hornets","One dark swarm body that leaves the hand, splits and wraps."],
	"look_purify":["Purify","A falling drop, a ring of clear water, flowers and a short sunlit rain."],
	"look_terrace":["Flatten Land","Pressed soil with a cut rim, dust and rolling clods."],
	"look_rally":["Rally","A banner of light and a drum beat of dust, with a pressed ring."],
	"look_echo":["Decoy","A shadow gathers and fills with pale light; it leaves as falling leaves of light."],
	"look_trance":["Trance","Grass laid in a spiral, violet threads, moths of light round each captive."],
	"look_osprey":["Osprey","Larger bird with slow heavy wing beats, dust and feathers on each strike."],
	"story_scenes":["Story scenes","Scenes are staged in the game world: openings, mid scenes, and endings instead of the old victory fly-in"],
	"cloud_sea":["A sea of cloud","Mission 6: low cloud round the summit, which opens a third at a time while the stone wakes","live"],
	"lookout_beam":["Lookout lamps","Mission 6: beams of light swing over the road, and go dark with a crew that was won over","live"],
	"frozen_inlet":["A river of ice","Mission 7: the raid walks across plates of ice, with floes and blown snow, instead of a bank of earth","live"],
	"story_card":["Story card","The result shows what changed for the people, and leads to the next chapter instead of the old Victory box"],
	"swift_marks":["Health bars in one draw","The C++ army lays out all health bars together. Same look, less work for the processor.","live"],
	"even_frames":["Even frames","Decoration waits for frames without a battle step: panels, weather, grass traces and the like.","live"],
	"steady_floor":["Lighter when it is late","Only while the picture falls under 60 a second: fewer new spell sparks and smoke cards, and panels and trodden grass redraw less often.","live"],
	"fast_cores":["Fast processor cores","The game asks Windows for the fast cores, on processors that have both kinds. Nothing in the picture changes.","live"],
	"smooth_walk":["Smooth walking","People move on every frame, not only on the 40 battle steps a second. Needs the C++ army."],
	"shore_grave":["The pilot's stones","Mission 5: the empty grave is a ring of beach stones, round a low bed of earth"],
	"furled_sails":["Sails that roll up","A boat at rest carries its sail as a tied roll of cloth. It drops, unrolls and fills with wind"],
	"calm_snow":["Calm snowfall","Snow comes down slowly, sways and drifts in soft gusts"],
	"shore_timber":["Mast on the shoulder","Mission 5: the pilot carries the spar on his shoulder, on the way to Reach"],
}
# These looks start off, and that part of the picture stays build 44.
# See them with look_only=a,b, look_on=a,b or look_on=all, or a row in looks.cfg.
# cloudscape: costs .16 to .31 ms more. low_mist: hardly visible at night.
# clash_dust: hardly seen at battle distance, costs .17 to .2 ms.
# steady_floor: thins sparks and smoke of spells under load.
# The world and its people look as in build 44. All speed work below stays on.
# These spells keep the look of build 44: Caldera, Quake, Rally, Hornets,
# Tsunami, Miasma and Kinship. The other sixteen are new.
const UNSEEN=["rail_wood","grade","light_shape","lens","swell","sea_moods","night_side","wet_weather","ground_material","grass_far","wet_sand",
	"rock_strata","groves","winter_ground","unit_read","crowd_life","priest_light","living_fire","lived_in","cloth_life","hit_sparks",
	"snow_rings","shore_grave","shore_timber","steady_floor","cloud_sea","lookout_beam","low_mist","cloudscape","leaf_shadow","clash_dust",
	"look_caldera","look_earthquake","look_rally","look_hornets","look_tsunami","look_miasma","look_kinship"]
static var table={}
static var ready=false
# Held while the Looks page compares: live looks answer as in build 44.
static var peek=false
static var revision=0

static func boot():
	ready=true
	# A choice made on the Looks page is written to the user folder, so it is
	# read last and stays.
	table=defaults()
	overlay(table,"user://looks.cfg")
	var args=OS.get_cmdline_user_args()
	if !args.has("--test-run"):return
	for v in args:
		if v.begins_with("look_on="):
			for id in v.substr(8).split(","):
				if id=="all":
					for k in table:table[k]=true
				elif table.has(id):table[id]=true
		elif v.begins_with("look_off="):
			for id in v.substr(9).split(","):
				if id=="all":
					for k in table:table[k]=false
				elif table.has(id):table[id]=false
		elif v.begins_with("look_only="):
			var keep=v.substr(10).split(",")
			for k in table:table[k]=k in keep

# What a player gets who never chose anything: this build, then the file
# beside the player.
static func defaults()->Dictionary:
	var rows={}
	for id in ROWS:rows[id]=id not in UNSEEN
	overlay(rows,OS.get_executable_path().get_base_dir().path_join("looks.cfg"))
	return rows

static func overlay(rows:Dictionary,path:String):
	var cfg=ConfigFile.new()
	if cfg.load(path)!=OK or !cfg.has_section("looks"):return
	for id in cfg.get_section_keys("looks"):
		if rows.has(id):rows[id]=bool(cfg.get_value("looks",id))

# Two looks also decide how boats are built and which trees grow. While a match
# with other people runs they are on for everybody (rules.gd).
static var pinned=[]

static func on(id:String)->bool:
	if !ready:boot()
	if id in pinned:return true
	if peek and when(id)=="live":return false
	return table.get(id,false)

static func when(id:String)->String:
	var row=ROWS.get(id,[])
	return row[2] if row.size()>2 else "world"

static func snapshot()->Dictionary:
	if !ready:boot()
	return table.duplicate()

static func save(id:String,value:bool):
	save_all({id:value})

# One write for the whole page. Only what differs from the defaults is kept, so
# a later build can still change the rest; rows of older files that say the same
# as the defaults go with the next Apply. Returns false if the file could not
# be written; the choices still hold for this session.
static func save_all(rows:Dictionary)->bool:
	if !ready:boot()
	var cfg=ConfigFile.new()
	cfg.load("user://looks.cfg")
	var usual=defaults()
	var changed=false
	var dirty=false
	for id in rows:
		if !table.has(id):continue
		changed=changed or table[id]!=bool(rows[id])
		table[id]=bool(rows[id])
		var kept=cfg.get_value("looks",id) if cfg.has_section_key("looks",id) else null
		if table[id]==usual[id]:
			if kept==null:continue
			cfg.erase_section_key("looks",id)
		else:
			if kept is bool and kept==table[id]:continue
			cfg.set_value("looks",id,table[id])
		dirty=true
	if changed:revision+=1
	return !dirty or cfg.save("user://looks.cfg")==OK or !changed
