shader_type spatial;
#include "res://land_air.gdshaderinc"
// What stands inside a house, and its floor (interiors.gd). One paint for all.
// UV2.x is the light of the fire and the lamp of this room, worked out once when
// the room was built. UV2.y is what burns by itself: embers, the panes of a lamp.
uniform sampler2D map:source_color,filter_linear_mipmap_anisotropic;
uniform vec4 climate;
global uniform vec4 bounce;
varying float beat;
void vertex(){
	float own=dot(MODEL_MATRIX[3].xyz,vec3(1.7,2.3,3.1));
	beat=.90+.07*sin(TIME*5.3+own)+.05*sin(TIME*11.9+2.*own);
}
void fragment(){
	vec3 paint=texture(map,UV).rgb*COLOR.rgb;
	ALBEDO=paint;
	ROUGHNESS=.92;
	SPECULAR=.12;
	// A roof keeps most of the sky out. No snow, no rain in here.
	AO=.62;
	AO_LIGHT_AFFECT=.25;
	vec3 fire=vec3(1.,.47,.15);
	float dark=climate.x;
	EMISSION=paint*bounce.rgb*.09+paint*fire*UV2.x*beat*mix(.62,1.55,dark);
	float hot=smoothstep(.03,.30,dot(paint,vec3(.45,.45,.1)));
	EMISSION+=UV2.y*beat*mix(vec3(.55,.09,.008),vec3(1.9,.78,.17),hot)*mix(.8,1.35,dark);
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
