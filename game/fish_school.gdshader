shader_type spatial;
// Fish seen from above, as soft shapes just under the skin of the sea. Every school
// goes round its own place; the graphics card moves them, the game gives the clock.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform;
global uniform float tide_radius;
#include "res://tidefield.gdshaderinc"
uniform sampler2D field:filter_linear,repeat_enable;
uniform vec4 climate;
varying vec4 ink;
varying vec2 skin;
void vertex(){
	// VERTEX: one fish, +X its nose. UV: across and along the body. UV2: its place in the school.
	vec3 c=normalize(MODEL_MATRIX[3].xyz);
	vec3 east=normalize(vec3(c.z,.0,-c.x)+vec3(.00001));
	vec3 south=cross(east,c);
	float seed=INSTANCE_CUSTOM.x;
	float wide=INSTANCE_CUSTOM.y;
	float way=seed>.5?1.:-1.;
	float t=tide_time;
	float own=UV2.x*3.7+UV2.y*5.1;
	// Small darts and rests, then on again.
	float s=t*.62+.45*sin(t*.37+seed*20.)+.16*sin(t*1.9+own);
	float a=way*(s/wide-UV2.x/wide)+seed*6.28;
	float r=wide*(1.+.22*sin(a*2.+seed*9.))+UV2.y+.10*sin(t*1.3+own*2.);
	vec2 at=vec2(cos(a),sin(a)*.8)*r;
	vec2 dir=normalize(vec2(-sin(a),cos(a)*.8)*way);
	float tail=smoothstep(.1,-.5,VERTEX.x);
	float size=INSTANCE_CUSTOM.z*(.82+.36*fract(own));
	vec2 b=VERTEX.xz*size;
	b.y+=sin(t*7.5+own*3.-VERTEX.x*5.)*.10*tail*size;
	at+=dir*b.x+vec2(-dir.y,dir.x)*b.y;
	vec3 u=normalize(c*tide_radius+east*at.x+south*at.y);
	vec2 ll=vec2(atan(u.x,u.z),-asin(clamp(u.y,-1.,1.)));
	float bed=textureLod(field,ll*tide_radius/vec2(256.,128.)+.5+.5/vec2(512.,256.),0.).r;
	vec3 w=u*(tide_radius+tide_field(u,bed).x+.03);
	float far=distance(CAMERA_POSITION_WORLD,w);
	ink=COLOR;
	ink.a*=smoothstep(.17,.34,-bed)*(1.-smoothstep(52.,74.,far))*mix(1.,.35,climate.x)*mix(1.,.6,climate.w);
	ink.rgb*=mix(1.,.3,climate.x);
	skin=UV;
	VERTEX=(VIEW_MATRIX*vec4(w,1.)).xyz;
}
void fragment(){
	ALBEDO=ink.rgb*(1.+.5*smoothstep(.5,.0,abs(skin.x)));
	ALPHA=ink.a*(1.-smoothstep(.55,1.,abs(skin.x))*.8);
}
