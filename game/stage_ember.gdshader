shader_type spatial;
render_mode diffuse_burley,specular_disabled;
#include "res://land_air.gdshaderinc"
// One coal of a line drawn with embers (stage_drawing.gd): a broken lump with a
// black crust, fire in its cracks and a little ash on top. No two are equally
// hot, and the heat wanders along the line.
// custom: x place along the drawing, y how hot, z seed, w share of the snow under it
uniform float drawn=0.;
uniform float gain=1.;
uniform vec4 climate;
varying flat vec4 d;
varying vec3 at;
varying vec3 sky;
float hash(vec3 p){p=fract(p*vec3(.1031,.1030,.0973));p+=dot(p,p.yzx+33.33);return fract((p.x+p.y)*p.z);}
float noise(vec3 q){vec3 i=floor(q);vec3 f=fract(q);f=f*f*(3.-2.*f);
	return mix(mix(mix(hash(i),hash(i+vec3(1,0,0)),f.x),mix(hash(i+vec3(0,1,0)),hash(i+vec3(1,1,0)),f.x),f.y),
		mix(mix(hash(i+vec3(0,0,1)),hash(i+vec3(1,0,1)),f.x),mix(hash(i+vec3(0,1,1)),hash(i+vec3(1,1,1)),f.x),f.y),f.z);}
void vertex(){
	d=INSTANCE_CUSTOM;
	at=VERTEX;
	float on=smoothstep(d.x-.0012,d.x+.0012,drawn);
	vec3 p=(MODEL_MATRIX*vec4(VERTEX*on,1.)).xyz;
	vec3 up=normalize(p);
	p+=up*.033*climate.z*d.w;
	sky=mat3(VIEW_MATRIX)*up;
	VERTEX=(inverse(MODEL_MATRIX)*vec4(p,1.)).xyz;
}
void fragment(){
	float fresh=1.-smoothstep(.0,.055,drawn-d.x);
	float wander=noise(vec3(d.x*46.,TIME*.33,3.7))*.65+noise(vec3(d.x*160.,TIME*.8,9.1))*.35;
	float heat=clamp(.05+wander*.82+(d.y-.5)*.62+fresh*.42,.04,1.3);
	float n=noise(at*2.1+d.z*37.)*.62+noise(at*5.3+d.z*11.)*.38;
	float grain=noise(at*13.+d.z*5.);
	float faces=dot(NORMAL,sky);
	// Fire shows in cracks and from below. What looks up is crust under ash.
	float crack=1.-smoothstep(.015,.055+.075*heat,abs(n-.5)+.05*(grain-.5));
	float below=smoothstep(.60,-.25,faces+(n-.5)*.7);
	float open=smoothstep(.72,.40,n)*smoothstep(.45,1.15,heat);
	float glow=clamp(max(crack,max(below*.80,open*.72)),0.,1.);
	float ash=smoothstep(.20,.90,faces)*smoothstep(.30,.68,grain*.6+n*.4);
	ALBEDO=mix(vec3(.020,.016,.015),vec3(.25,.235,.22),ash*(1.-.55*clamp(heat,0.,1.)))*(1.-.6*glow);
	ROUGHNESS=.95;
	vec3 fire=mix(vec3(.55,.032,.003),vec3(1.,.20,.018),smoothstep(.10,.60,heat*glow));
	fire=mix(fire,vec3(1.,.47,.085),smoothstep(.72,1.25,heat*glow));
	EMISSION=fire*glow*(.55+1.45*heat)*(.72+.42*grain)*gain+vec3(.24,.022,.002)*heat*gain;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
