shader_type spatial;
render_mode diffuse_burley;
#include "res://land_air.gdshaderinc"
// The coat on the hill. Its straw-yellow turf takes the green of the slope,
// and the baked rim goes over into it. edge is where the rim begins.
uniform sampler2D map:source_color,filter_linear_mipmap_anisotropic;
uniform vec4 climate;
uniform vec3 turf=vec3(.105,.150,.030);
global uniform vec4 bounce;
varying vec3 at;
float hash(vec2 p){vec3 z=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));z+=dot(z,z.yzx+33.33);return fract((z.x+z.y)*z.z);}
float noise(vec2 q){vec2 i=floor(q);vec2 f=fract(q);f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x),mix(hash(i+vec2(0.,1.)),hash(i+1.),f.x),f.y);}
void vertex(){at=VERTEX;}
void fragment(){
	vec3 c=texture(map,UV).rgb;
	float light=dot(c,vec3(.3,.6,.1));
	float a=noise(at.xz*5.);
	float b=noise(at.xz*31.);
	vec3 green=mix(turf*.62,turf*1.45,clamp(light*2.1+.35*(b-.5)+.3*(a-.5),0.,1.));
	float grass=smoothstep(.035,.10,c.g-c.b)*smoothstep(-.10,.03,c.g-c.r);
	float r=length(at.xz/vec2(1.16,.77));
	float rim=smoothstep(.87,.97,r+.05*(a-.5))*(1.-smoothstep(.30,.42,at.y));
	c=mix(c,green,max(grass*.93,rim));
	ALBEDO=c*(1.-.24*climate.w);
	ROUGHNESS=.92;
	SPECULAR=.15;
	EMISSION=ALBEDO*bounce.rgb*.05;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
