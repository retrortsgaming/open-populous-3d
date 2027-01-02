shader_type spatial;
render_mode cull_disabled;
#include "res://land_air.gdshaderinc"
// Hand smoothed clay, soot under the eaves, mud where the rain hits.
uniform vec3 tone : source_color=vec3(.56,.40,.27);
uniform float tall=.86;
varying vec3 q;
float h2(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float n2(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
	return mix(mix(h2(i),h2(i+vec2(1,0)),f.x),mix(h2(i+vec2(0,1)),h2(i+vec2(1,1)),f.x),f.y);}
void vertex(){q=VERTEX;}
void fragment(){
	vec2 p=vec2(atan(q.x,q.z)*1.2,q.y);
	float big=n2(p*vec2(3.,4.)),mid=n2(p*vec2(11.,17.)),fine=n2(p*vec2(47.,61.));
	float hand=n2(p*vec2(6.,26.)+big*2.);
	vec3 c=tone*(.66+.3*big+.2*hand+.12*fine);
	c=mix(c,vec3(.17,.105,.06),(1.-smoothstep(.0,.26,q.y+.1*mid))*.72);
	c=mix(c,vec3(.12,.085,.06),smoothstep(tall-.2,tall,q.y+.06*mid)*.5);
	// A few cracks where the clay dried too fast.
	float crack=abs(n2(p*vec2(7.,5.)+3.7)-.5);
	c*=1.-.42*(1.-smoothstep(.004,.02,crack))*step(.52,big);
	ALBEDO=c;
	ROUGHNESS=.94;
	SPECULAR=.18;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
