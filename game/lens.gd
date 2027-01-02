extends RefCounted

# The blur of the lens measures the depth of what is in the picture. Glass,
# paper and fire are drawn see-through and leave no depth behind, so the blur
# took them for the ground far behind them and a lantern right in front of the
# eye stayed as sharp as a stamp. stamp() gives such a thing a last pass that
# paints nothing and only writes where it is.
#
# SHARP is the whole list of what may do without, with the reason why.
# Every see-through material or model that leaves no depth is either stamped
# or named here.
# A shader inside a script is file:CONST, a material made in code file.gd:name.
const LAST=120
# gale_funnel has its own pass for that, gale_lens.gdshader.
const STAMPED=["flame_tongue","sky_lanterns:PAPER","gale_funnel"]
const SHARP={
	"light: glows, beams, sparks and embers have no edge that could look sharp":[
		"beacon","bolt","bolt_thread","celebration","cinema_arc","cinema_glow","cinema_mirror","crossing_light","ember","embers","filament",
		"flying_coal","funnel","glint","hearth_pool","invocation","land_coat","omen_motes","palm_arc","pressure_front","renewal","ritual","salve",
		"shimmer","sky_lanterns:FIRE","stage_lights","stage_seam","stage_spark","stage_window","stone_glow","storm_beam","storm_stone","storm_sun","story_lampfan",
		"tempest_channel","tempest_glow","vent_fury","vigil_beam","vigil_glow","vigil_mote","vow",
		"covenant.gd:silk","end_twin.gd:m","oracle.gd:skin","sparks.gd:m","stage_home.gd:m","valley.gd:soft"],
	"smoke, dust, mist and spray are soft already":[
		"boat_wake","breaker","clash_dust","cloud_mist","cloud_sea","launch_drops","launch_foam","orbit_clouds","osprey_wake","plume","puff",
		"shore_mist","smoke_column","spell_haze","spindrift","splinter_wave","stage_ash","stage_foam","stage_smoke","stage_veil","storm",
		"story_cloudsea","story_foam","storm_cloud","storm_spray"],
	"flat on the ground or the water: the blur of what they lie on is their own":[
		"boat_collar","contact","fish_school","mid_m10_split:WATER","open_m02:SEA","foot_soil","footing","ring","ring_pick","stage_furrow","stage_print","stage_scorch","storm_path","storm_shade",
		"tidepools:WASH","underwater","vigil_ring","wolf_trace","stagecraft.gd:m"],
	"powers: light, rain, swarms, thin plates of horn that nearly vanish":[
		"b_bolt","b_bow","b_flag","b_ghost","b_ground","b_home","b_moth","b_puff","b_rain","b_shaft","b_spark","b_swarm","b_wash",
		"cards","coil","hornets","storm_rain","shell","trails","whirl","whirl_44"],
	"a sign for the player: his people behind a hill must stay readable":["hidden"],
	"the standing sea: its own blur would take along the people seen through it":["slack_wall"],
	"drawn once behind the loading curtain, never seen":[
		"prewarm.gd:bead","prewarm.gd:silk","prewarm.gd:halo","prewarm.gd:haze","prewarm.gd:wet"],
}

static func why(id:String)->String:
	for reason in SHARP:
		if id in SHARP[reason]:return reason
	return ""

static var made={}

# body: the part of the picture that counts as the thing itself, in the words
# of its own shader. Thin edges stay out, they show what is behind them.
# sink: 0 to 1, how far a thing that thins out has let go. Its depth then slides
# back behind the focus, so its blur ebbs away instead of ending in one frame.
static func stamp(mat:ShaderMaterial,body:String,sink:="")->ShaderMaterial:
	var key=[mat.shader,body,sink]
	if !made.has(key):
		var code:String=mat.shader.code
		var cut=code.rfind("}")
		var slide=""
		if sink!="":slide="\tvec4 back=PROJECTION_MATRIX*vec4(VERTEX*exp2(3.5*("+sink+")),1.);\n\tDEPTH=back.z/back.w;\n"
		var shader=Shader.new()
		shader.code=code.substr(0,cut).replace("depth_draw_never","depth_draw_always")+"\n\tif(!("+body+"))discard;\n"+slide+"\tALBEDO=vec3(0.);\n\tALPHA=0.;\n}\n"
		made[key]=shader
	var pass0=ShaderMaterial.new()
	pass0.shader=made[key]
	pass0.render_priority=LAST
	for row in mat.shader.get_shader_uniform_list():
		var value=mat.get_shader_parameter(row.name)
		if value!=null:pass0.set_shader_parameter(row.name,value)
	mat.next_pass=pass0
	return mat
