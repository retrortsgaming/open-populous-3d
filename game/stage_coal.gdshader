shader_type spatial;
render_mode diffuse_burley,specular_disabled;
#include "res://land_air.gdshaderinc"
// A coal that is still alive: black crust, fire in the cracks, breathing.
uniform float heat=1.;
varying vec3 at;
float hash(vec3 p){p=fract(p*vec3(.1031,.1030,.0973));p+=dot(p,p.yzx+33.33);return fract((p.x+p.y)*p.z);}
float noise(vec3 q){vec3 i=floor(q);vec3 f=fract(q);f=f*f*(3.-2.*f);
	return mix(mix(mix(hash(i),hash(i+vec3(1,0,0)),f.x),mix(hash(i+vec3(0,1,0)),hash(i+vec3(1,1,0)),f.x),f.y),
		mix(mix(hash(i+vec3(0,0,1)),hash(i+vec3(1,0,1)),f.x),mix(hash(i+vec3(0,1,1)),hash(i+vec3(1,1,1)),f.x),f.y),f.z);}
void vertex(){at=VERTEX;}
void fragment(){
	float n=noise(at*1.15+3.)*.68+noise(at*2.7)*.32;
	float crack=1.-smoothstep(.0,.10,abs(n-.5));
	float breath=.78+.22*sin(TIME*1.7+n*9.);
	ALBEDO=mix(vec3(.030,.022,.020),vec3(.12,.10,.095),smoothstep(.6,.8,n));
	ROUGHNESS=.95;
	EMISSION=(vec3(1.,.21,.025)*(.34+1.5*crack)+vec3(1.,.62,.20)*crack*crack*.8)*breath*heat;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
