shader_type spatial;
render_mode diffuse_burley,specular_disabled,cull_disabled;
#include "res://land_air.gdshaderinc"
// A second skin over a model: only where it looks up, a finger thick, with a
// soft broken edge.
uniform float deep=.012;
uniform float least=.5;
uniform vec3 sky=vec3(0.,1.,0.);
varying float on;
varying vec3 at;
float hash(vec3 p){p=fract(p*vec3(.1031,.1030,.0973));p+=dot(p,p.yzx+33.33);return fract((p.x+p.y)*p.z);}
float noise(vec3 q){vec3 i=floor(q);vec3 f=fract(q);f=f*f*(3.-2.*f);
	return mix(mix(mix(hash(i),hash(i+vec3(1,0,0)),f.x),mix(hash(i+vec3(0,1,0)),hash(i+vec3(1,1,0)),f.x),f.y),
		mix(mix(hash(i+vec3(0,0,1)),hash(i+vec3(1,0,1)),f.x),mix(hash(i+vec3(0,1,1)),hash(i+vec3(1,1,1)),f.x),f.y),f.z);}
void vertex(){
	vec3 n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	on=dot(n,sky);
	vec3 world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	at=world;
	world+=sky*deep*smoothstep(least-.15,least+.35,on)*(.6+.8*noise(world*22.));
	VERTEX=(inverse(MODEL_MATRIX)*vec4(world,1.)).xyz;
}
void fragment(){
	float edge=on+(noise(at*31.)-.5)*.5+(noise(at*90.)-.5)*.2;
	if(edge<least)discard;
	float k=smoothstep(least,least+.2,edge);
	ALBEDO=mix(vec3(.44,.52,.66),vec3(.80,.86,.95),k);
	NORMAL=normalize(mix(NORMAL,(VIEW_MATRIX*vec4(sky,0.)).xyz,.5));
	ROUGHNESS=.9;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
