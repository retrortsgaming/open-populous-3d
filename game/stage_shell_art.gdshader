shader_type spatial;
render_mode diffuse_burley;
#include "res://land_air.gdshaderinc"
// The painted shell model with a lamp inside: warm from below, dark at the tip,
// its two painted windows and the doorway alight.
uniform sampler2D map : source_color,filter_linear_mipmap_anisotropic;
uniform float lit=0.;
uniform float foot=0.;
uniform float tall=1.;
// Middle and radius of each window, in the model's own space.
uniform vec4 glass[2];
varying vec3 at;
void vertex(){at=VERTEX;}
void fragment(){
	float h=clamp((at.y-foot)/tall,0.,1.);
	vec3 c=texture(map,UV).rgb;
	float pane=0.;
	for(int i=0;i<2;i++)pane=max(pane,1.-smoothstep(glass[i].w*.86,glass[i].w,distance(at,glass[i].xyz)));
	// The bars across it stay dark.
	pane*=smoothstep(.10,.32,c.g);
	// The back wall of the doorway lies deep inside. The back of the house has none.
	float room=(1.-smoothstep(.034,.040,abs(at.x)))*(1.-smoothstep(.085,.095,at.y))*(1.-smoothstep(.04,.09,at.z))*smoothstep(-.05,-.02,at.z);
	// Dark glass until somebody lives behind it.
	ALBEDO=c*mix(1.,.55,pane*(1.-lit));
	ROUGHNESS=mix(.5,.25,pane);
	SPECULAR=.4;
	EMISSION=lit*(vec3(1.,.42,.12)*c*.5*(1.-.6*h)+vec3(1.,.50,.12)*pane*1.7+vec3(1.,.42,.12)*room*.9)
		// The painted glass still holds a little of the evening.
		+vec3(1.,.55,.18)*c*pane*(1.-lit)*.35;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
