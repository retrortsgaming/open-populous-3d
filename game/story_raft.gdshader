shader_type spatial;
render_mode diffuse_burley;
#include "res://land_air.gdshaderinc"
// The raft under its own fire: black where it burns, red in the cracks, and
// wet along the logs where the sea comes over them. heart is the middle of the
// brushwood in the model's own metres.
uniform sampler2D map:source_color,filter_linear_mipmap_anisotropic;
uniform vec2 heart=vec2(.28,.0);
uniform float power=1.;
uniform float time=0.;
varying vec3 at;
float hash(vec2 p){vec3 z=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));z+=dot(z,z.yzx+33.33);return fract((z.x+z.y)*z.z);}
float noise(vec2 q){vec2 i=floor(q);vec2 f=fract(q);f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x),mix(hash(i+vec2(0.,1.)),hash(i+1.),f.x),f.y);}
void vertex(){at=VERTEX;}
void fragment(){
	vec3 c=texture(map,UV).rgb*.62;
	vec2 p=at.xz;
	float broad=noise(p*3.1);
	float fine=noise(p*17.+at.y*9.);
	float d=length((p-heart)*vec2(.92,1.08));
	float burnt=1.-smoothstep(.50,1.12,d+.40*(broad-.5));
	vec3 coal=vec3(.014,.011,.010)+.05*smoothstep(.6,.95,fine);
	c=mix(c,coal,burnt*.94);
	// Cracks with fire in them. They breathe, each log by itself.
	float crack=1.-smoothstep(.0,.13,abs(noise(p*vec2(6.,11.)+at.y*4.)-.5));
	float ember=burnt*(crack*.9+.75*smoothstep(.60,.86,fine))*(.65+.35*sin(time*2.1+broad*17.+fine*5.));
	float hot=1.-smoothstep(.15,.80,d);
	float wet=1.-smoothstep(.20,.33,at.y+.10*(broad-.5));
	c*=1.-.55*wet;
	ALBEDO=c;
	ROUGHNESS=mix(.92,.26,wet);
	SPECULAR=mix(.12,.5,wet);
	EMISSION=(vec3(1.9,.30,.025)*ember+vec3(1.6,.62,.10)*ember*ember*hot)*power*(1.-wet);
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
