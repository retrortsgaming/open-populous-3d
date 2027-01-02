shader_type spatial;
render_mode cull_disabled;
#include "res://land_air.gdshaderinc"
// Straw laid in courses. UV.x runs round the roof, UV.y down one course.
uniform vec3 tone : source_color=vec3(.46,.33,.16);
uniform float frost=0.;
varying vec3 q;
float h1(float x){return fract(sin(x*91.17)*4375.85);}
float n1(float x){float i=floor(x),f=fract(x);f=f*f*(3.-2.*f);return mix(h1(i),h1(i+1.),f);}
void vertex(){q=VERTEX;}
void fragment(){
	float x=UV.x*TAU*14.;
	float straw=n1(x*9.+3.*n1(UV.y*4.+x))*.6+n1(x*23.+UV.y*2.)*.4;
	float bunch=n1(x*1.3+floor(UV2.x*9.)*7.);
	vec3 c=tone*(.42+.7*straw)*(.7+.5*bunch);
	// The end of every course catches light, the start lies in its shadow.
	c*=.5+.72*smoothstep(.0,.75,UV.y);
	c=mix(c,vec3(.16,.17,.09),.4*smoothstep(.55,.9,n1(x*.6+UV2.x*5.)));
	if(!FRONT_FACING)c*=.35;
	ALBEDO=mix(c,vec3(.8,.85,.92),frost*smoothstep(.2,.8,straw+UV.y*.3));
	ROUGHNESS=1.;
	SPECULAR=.1;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
