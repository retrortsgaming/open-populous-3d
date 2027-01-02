shader_type spatial;
render_mode diffuse_burley;
#include "res://land_air.gdshaderinc"
// Washing on the racks of a dye house. The folds are real, they were hung in a
// cloth solver. Only the loose ends move: UV2.x tells the rack, UV2.y the cloth.
// The breeze follows the simulation clock of the forest, so a paused match
// holds still.
global uniform vec4 forest_weather;
global uniform vec4 bounce;
global uniform vec4 amber_edge;
uniform sampler2D map:source_color,filter_linear_mipmap_anisotropic;
uniform vec4 climate;
#include "res://sun_scatter.gdshaderinc"
const float BAR=1.03;
varying float top;
varying float hang;
void vertex(){
	hang=max(.0,BAR-VERTEX.y);
	// Away from the hut, so no gust pushes the cloth into its roof.
	vec3 out_dir=UV2.x<.5?vec3(-1.,.0,.0):vec3(.0,.0,-1.);
	vec3 along=-out_dir.zyx;
	float seat=dot(MODEL_MATRIX[3].xyz,vec3(.71,.37,.53))+UV2.y*17.;
	float t=forest_weather.x;
	float place=dot(VERTEX,along);
	float gust=.55+.45*sin(t*.61+seat*.3);
	float swell=sin(t*2.1+place*9.+seat)*gust+.38*sin(t*3.9-hang*7.+place*15.);
	float loose=hang*hang*(.085+.085*forest_weather.y);
	VERTEX+=out_dir*loose*(swell+.35)+along*loose*.3*sin(t*1.7+seat);
	NORMAL=normalize(NORMAL-along*sign(dot(NORMAL,out_dir))*loose*2.2*cos(t*2.1+place*9.+seat));
	vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	top=dot(normalize(p),normalize(MODEL_NORMAL_MATRIX*NORMAL));
}
void fragment(){
	vec3 c=texture(map,UV).rgb;
	float light=dot(c,vec3(.3,.55,.15));
	float snow=smoothstep(.30,.72,top+.5*(light-.12))*climate.z;
	// Rain soaks the cloth, frost stiffens it and leaves a pale edge below.
	snow=max(snow,.55*climate.z*smoothstep(.985,1.,abs(UV.y*2.-1.)));
	c*=1.-climate.w*.26;
	ALBEDO=mix(c,vec3(.60,.67,.79)*(.78+.3*light),snow);
	NORMAL=surface_relief(NORMAL,VERTEX,.010*light*(1.-snow));
	ROUGHNESS=mix(.86,.42,climate.w*.7);
	SPECULAR=.16;
	BACKLIGHT=c*.30*(1.-snow);
	EMISSION=(.010+ALBEDO*.17)*bounce.rgb*(.35+.65*(1.-clamp(dot(NORMAL,VIEW),.0,1.)));
	EMISSION+=sun_wrap(NORMAL,VIEW,ALBEDO,amber_edge,.55*(1.-snow),.5);
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
