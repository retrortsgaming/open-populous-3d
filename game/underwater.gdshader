shader_type spatial;
// The part of a thing that stands below the surface of the sea, drawn once more
// as a soft tinted picture ON the water: the sea itself stays as it is, pixel
// for pixel, wherever nothing stands in it. The depth handed out is that of the
// surface in front of the piece, so hills, decks and the thing itself hide it.
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled, specular_disabled;
// One layer only: boards, bearers and posts behind each other never add up.
stencil_mode read, write, compare_not_equal, 2;
global uniform float tide_radius;
#include "res://tidefield.gdshaderinc"
uniform sampler2D field:filter_linear,repeat_enable;
uniform sampler2D currents:filter_linear_mipmap,repeat_enable;
uniform sampler2D map:source_color,filter_linear_mipmap;
uniform vec4 climate;
uniform float strength=.80;
uniform float reach=.15;
// Hulls lie so flat in the water that lifting them would leave nothing to see.
uniform float raise=.20;
uniform float edge=.27;
// A hull is gone before its keel is reached, so the keel never draws a line.
uniform float draught=100.;
varying vec3 place;
varying float surface;
varying float bed;
void vertex(){
	vec3 w=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	vec3 u=normalize(w);
	vec2 ll=vec2(atan(u.x,u.z),-asin(clamp(u.y,-1.,1.)));
	bed=textureLod(field,ll*tide_radius/vec2(256.,128.)+.5+.5/vec2(512.,256.),0.).r;
	surface=tide_radius+swell(u,bed);
	// Water lifts what lies in it and lets it sway. Both grow evenly with the
	// depth, so a post stays in one piece where it meets the surface.
	float y=length(w)-surface;
	vec3 east=normalize(vec3(u.z,.0,-u.x)+vec3(.00001));
	vec3 south=cross(east,u);
	vec2 sway=vec2(sin(tide_time*1.9+dot(w,vec3(1.7,.9,1.3))),cos(tide_time*1.5+dot(w,vec3(-1.1,1.6,.8))));
	w+=(-raise*u+.055*(east*sway.x+south*sway.y))*y;
	place=w;
	// A drowned soldier of the drawn crowd fades, above the water and below it.
	COLOR.a*=1.-INSTANCE_CUSTOM.z;
	VERTEX=(inverse(MODEL_MATRIX)*vec4(w,1.)).xyz;
}
void fragment(){
	float far=length(place);
	float down=surface-far;
	if(down<-.03 || down>reach*3.4)discard;
	vec3 u=place/far;
	vec3 look=normalize(place-CAMERA_POSITION_WORLD);
	float steep=max(.10,-dot(look,u));
	// The way the light takes through the water, and where it leaves it.
	// A hand's breadth above the reckoned line goes along, behind the thing itself:
	// between two points of its net the real surface lies a little higher.
	float way=down/steep;
	vec3 leave=place-look*(way+.005+.004/steep);
	vec4 clip=PROJECTION_MATRIX*(VIEW_MATRIX*vec4(leave,1.));
	DEPTH=clip.z/clip.w;
	float murk=max(.0,mix(down,way,.35))/reach;
	float ripple=texture(currents,place.xz*.31+place.yy*.23+vec2(.031,-.024)*tide_time).g;
	float seen=exp(-murk)*(1.-smoothstep(2.2,3.4,down/reach));
	seen*=.78+.44*ripple;
	// No cut edges down there: what turns away from the eye melts into the water.
	seen*=smoothstep(-.02,edge,abs(dot(NORMAL,VIEW)));
	seen*=1.-smoothstep(.0,draught,down);
	// The bottom of a hull (drawn from both sides) stays in the shade it lies in.
	if(!FRONT_FACING)NORMAL=-NORMAL;
	// What stands in the sand ends at the sand.
	seen*=smoothstep(-.02,.03,(surface-tide_radius)-down-min(bed,.0)*.8)*(1.-smoothstep(-.03,.04,bed));
	seen*=(1.-.75*climate.z)*(1.-.45*climate.w);
	// What nobody can see must not keep its place from the piece behind it.
	if(seen<.03)discard;
	ALPHA=clamp(strength*seen*COLOR.a,.0,.85);
	vec3 paint=texture(map,UV).rgb*COLOR.rgb;
	// Red goes first, then the water's own jade comes in between.
	ALBEDO=paint*exp(-murk*vec3(1.05,.30,.26))*vec3(.86,1.,1.)+vec3(.006,.105,.125)*(1.-exp(-murk*.95));
	ROUGHNESS=1.;
}
