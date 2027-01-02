shader_type spatial;
render_mode diffuse_burley;
#include "res://land_air.gdshaderinc"
uniform float lit=0.;
float hash(vec2 p){vec3 z=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));z+=dot(z,z.yzx+33.33);return fract((z.x+z.y)*z.z);}
float noise(vec2 q){vec2 i=floor(q);vec2 f=fract(q);f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x),mix(hash(i+vec2(0.,1.)),hash(i+1.),f.x),f.y);}
void fragment(){
	float turn=fract(UV.y*3.6-UV.x);
	float n=noise(vec2(UV.x*40.,UV.y*22.));
	vec3 c=mix(vec3(.72,.56,.42),vec3(.86,.76,.62),turn);
	float band=smoothstep(.35,.5,turn+.2*n)*(1.-smoothstep(.62,.8,turn));
	c=mix(c,vec3(.50,.23,.13),band*(.45+.4*n));
	c*=.62+.38*smoothstep(0.,.12,min(turn,1.-turn));
	ALBEDO=c;
	ROUGHNESS=.42;
	SPECULAR=.45;
	EMISSION=vec3(1.,.42,.12)*c*lit*(.30+.35*(1.-band))*(1.-.6*UV.y);
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
