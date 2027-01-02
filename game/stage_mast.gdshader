shader_type spatial;
render_mode diffuse_burley;
#include "res://land_air.gdshaderinc"
uniform float burnt=0.;
varying vec3 l;
float hash(vec2 p){vec3 z=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));z+=dot(z,z.yzx+33.33);return fract((z.x+z.y)*z.z);}
float noise(vec2 q){vec2 i=floor(q);vec2 f=fract(q);f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x),mix(hash(i+vec2(0.,1.)),hash(i+1.),f.x),f.y);}
void vertex(){l=VERTEX;}
void fragment(){
	float a=atan(l.x,l.z);
	float grain=noise(vec2(a*9.,l.y*1.6))*.55+noise(vec2(a*31.,l.y*4.))*.45;
	vec3 c=mix(vec3(.15,.095,.055),vec3(.40,.29,.18),grain);
	c*=1.-.55*smoothstep(.74,.8,noise(vec2(a*14.,l.y*.9)+4.));
	c=mix(c,vec3(.10,.22,.42)*(.7+.5*grain),step(.32,fract(l.y*.5+.2))*step(fract(l.y*.5+.2),.44)*.75);
	float ch=smoothstep(.25,.6,noise(vec2(a*3.,l.y*2.4))+.35);
	vec3 coal=vec3(.018,.016,.016)*(.6+1.2*noise(vec2(a*12.,l.y*16.)));
	c=mix(c,coal,burnt*ch);
	EMISSION=vec3(1.,.2,.03)*burnt*ch*smoothstep(.80,.92,noise(vec2(a*7.,l.y*9.)))*(.5+.3*sin(TIME*1.7+l.y*9.));
	ALBEDO=c;
	ROUGHNESS=.88;
	SPECULAR=.2;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
