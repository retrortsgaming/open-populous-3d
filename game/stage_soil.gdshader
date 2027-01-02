shader_type spatial;
render_mode cull_disabled,specular_disabled;
#include "res://land_air.gdshaderinc"
// Earth somebody dug and heaped up again: the crumbs of the land's own path
// texture, darker in the middle, and at the rim it runs out in single clods.
uniform sampler2D map_riverpath : repeat_enable,filter_linear_mipmap_anisotropic;
uniform vec2 size=vec2(1.);
uniform vec2 half_size=vec2(.5);
uniform vec3 deep : source_color=vec3(.36,.28,.20);
uniform vec3 dry : source_color=vec3(.66,.54,.36);
void fragment(){
	vec2 m=(UV-.5)*size;
	vec4 grit=texture(map_riverpath,m*1.15+.31);
	vec4 crumb=texture(map_riverpath,m.yx*2.7+.67);
	float e=1.-dot(m/half_size,m/half_size);
	float clod=.55*crumb.b+.45*grit.g;
	// Crumbs, not a line: the thinner it lies the fewer are left.
	if(e<.42*(1.-clod)+.30*(crumb.g-.5))discard;
	float thick=smoothstep(.05,.62,e+.3*(grit.b-.5));
	vec3 c=mix(dry,deep,thick)*(.62+.70*mix(crumb.b,grit.b,.5));
	c=mix(c,c*vec3(1.14,1.10,1.04),smoothstep(.55,.8,grit.a));
	ALBEDO=c;
	ROUGHNESS=1.;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
