extends SubViewport
# The small map, shaded from the live height texture on the GPU. It redraws a
# few times a second at most, costs no CPU and follows every spell that moves
# the land. globe.refresh_chart() still feeds the build 44 map.
const CODE="""shader_type canvas_item;
uniform sampler2D field:filter_linear,repeat_enable;
uniform vec4 vent;
uniform vec4 country=vec4(0.);
uniform vec2 view=vec2(120.,88.);
float at(vec2 p){return textureLod(field,p/vec2(256.,128.)+.5+.5/vec2(512.,256.),0.).r;}
float hash(vec2 p){return fract(sin(dot(p,vec2(41.3,289.1)))*43758.5453);}
float grain(vec2 p){vec2 i=floor(p);vec2 f=fract(p);f=f*f*(3.-2.*f);return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);}
void fragment(){
	vec2 p=(UV-.5)*view;
	float h=at(p);
	vec2 e=vec2(.55,0.);
	vec2 g=vec2(at(p+e.xy)-at(p-e.xy),at(p+e.yx)-at(p-e.yx))/1.1;
	float n=grain(p*1.3)*.6+grain(p*3.1)*.4;
	vec3 land=mix(vec3(.80,.69,.46),vec3(.43,.55,.22),smoothstep(.16,.52,h+.12*(n-.5)));
	land=mix(land,vec3(.56,.57,.29),smoothstep(.7,1.5,h));
	land=mix(land,vec3(.52,.47,.40),smoothstep(1.55,2.5,h+.5*(n-.5)));
	land=mix(land,vec3(.80,.79,.75),smoothstep(3.1,4.4,h));
	land=mix(land,country.rgb*(.55+.95*dot(land,vec3(.3,.5,.2))),country.a);
	land*=.88+.24*n;
	float slope=length(g);
	land=mix(land,vec3(.40,.34,.27),smoothstep(.7,1.7,slope)*.75);
	float light=dot(normalize(vec3(-g*.95,1.)),normalize(vec3(-.55,-.68,.62)));
	land*=.50+1.12*clamp(light,0.,1.);
	float hot=1.-smoothstep(.5,2.1,distance(p,vent.xy));
	land=mix(land,vec3(1.35,.42,.10),hot*vent.z);
	vec3 sea=mix(vec3(.105,.36,.43),vec3(.045,.145,.225),smoothstep(-.05,-1.25,h));
	sea=mix(sea,vec3(.022,.072,.125),smoothstep(-1.1,-2.6,h));
	sea*=.93+.14*grain(p*vec2(.5,1.4));
	float foam=smoothstep(-.34,-.05,h)*(1.-smoothstep(.0,.14,h));
	vec3 c=mix(sea,land,smoothstep(-.03,.10,h));
	c=mix(c,vec3(.80,.90,.88),foam*.62);
	float shade0=at(p+vec2(-1.1,-1.35))-max(h,0.);
	c*=1.-.34*smoothstep(.35,1.6,shade0);
	COLOR=vec4(c,1.);
}"""
# Sand and steppe stay darker and less yellow than they are, or the gold tribe is lost on them.
# Sand, snow, ash and fallen leaves on the maps of a shared match. All other
# worlds keep the green land.
const COUNTRY={"desert":Color(.72,.54,.42,.84),"snow":Color(.86,.91,.97,.86),"volcano":Color(.38,.34,.33,.80),"autumn":Color(.72,.44,.20,.72),"steppe":Color(.54,.52,.33,.80)}
var world
var mat
var trees
var stamp=-1
var tick=0
class Specks extends Node2D:
	var spots=PackedVector2Array()
	func _draw():
		for p in spots:
			draw_circle(p+Vector2(1.4,1.7),3.7,Color(.05,.08,.03,.20))
			draw_circle(p,3.3,Color(.19,.31,.12,.40))
			draw_circle(p-Vector2(.8,1.),1.9,Color(.36,.49,.20,.36))
func _init():
	size=Vector2i(512,344)
	disable_3d=true
	transparent_bg=false
	render_target_update_mode=SubViewport.UPDATE_ONCE
	var face=ColorRect.new()
	face.size=Vector2(size)
	mat=ShaderMaterial.new()
	mat.shader=Shader.new()
	mat.shader.code=CODE
	face.material=mat
	add_child(face)
	trees=Specks.new()
	add_child(trees)
func follow(w):
	tick+=1
	if w!=world:
		world=w
		stamp=-1
		tick=0
		mat.set_shader_parameter("field",w.tex)
		mat.set_shader_parameter("view",w.view)
		mat.set_shader_parameter("country",COUNTRY.get(w.match_map.get("land",""),Color(0,0,0,0)) if w.match_map else Color(0,0,0,0))
		mat.set_shader_parameter("vent",Vector4(w.VENT.x,w.VENT.y,1.,0.))
	if tick%12!=1 and stamp>=0:return
	var count=w.props.size()
	if count!=stamp or tick%180==1:
		stamp=count
		var spots=PackedVector2Array()
		var last={}
		for o in w.props:
			if o.get("cleared",false):continue
			var p=(o.p/w.view+Vector2(.5,.5))*Vector2(size)
			var cell=Vector2i(p/13.)
			if last.has(cell):continue
			last[cell]=true
			spots.append(p)
		if spots!=trees.spots:
			trees.spots=spots
			trees.queue_redraw()
	render_target_update_mode=SubViewport.UPDATE_ONCE
