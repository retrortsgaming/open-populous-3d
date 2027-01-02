shader_type spatial;
render_mode cull_disabled,diffuse_burley;
#include "res://land_air.gdshaderinc"
// The skiff as a wreck. COLOR.r is the way down from the gunwale, COLOR.g the
// outer planking, COLOR.b shade. The strake is paint that has been out in the
// weather for years: it follows the planks, flakes off along them and is gone
// where she scraped. burn chars her and eats the upper planks to a ragged line.
uniform sampler2D map:source_color,filter_linear_mipmap_anisotropic;
uniform vec3 paint=vec3(.05,.16,.42);
uniform float burn=0.;
uniform float time=0.;
global uniform vec4 bounce;
varying vec3 at;
float hash(vec2 p){vec3 z=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));z+=dot(z,z.yzx+33.33);return fract((z.x+z.y)*z.z);}
float noise(vec2 q){vec2 i=floor(q);vec2 f=fract(q);f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x),mix(hash(i+vec2(0.,1.)),hash(i+1.),f.x),f.y);}
void vertex(){at=VERTEX;}
void fragment(){
	vec3 wood=texture(map,UV).rgb;
	float down=COLOR.r;
	vec2 q=vec2(at.x*7.+at.z*2.,at.y*26.);
	float grain=noise(q*vec2(1.6,3.1));
	float broad=noise(vec2(at.x*5.3,at.y*9.+at.z*4.)+3.);
	float fine=noise(q*vec2(6.,9.));
	float light=dot(wood,vec3(.3,.6,.1));
	// Orange varnish and black tar have gone to grey and brown.
	vec3 grey=mix(vec3(.060,.043,.031),vec3(.235,.185,.135),clamp(.20+.55*grain+light*.9,0.,1.));
	vec3 c=mix(mix(wood,vec3(light),.45)*vec3(.86,.74,.60)+.012,grey,.62+.25*broad);
	c*=.74+.45*fine;
	// Seams between the strakes.
	float row=fract(down*7.5+.05*broad);
	c*=1.-.45*smoothstep(.90,.99,row)*step(.03,down);
	float band=smoothstep(.10,.13,down+.03*(broad-.5))*(1.-smoothstep(.36,.42,down+.07*(broad-.5)));
	float held=smoothstep(.36,.58,.52*broad+.30*grain+.34*fine)*band*COLOR.g;
	vec3 old=mix(paint,vec3(dot(paint,vec3(.3,.6,.1)))+.05,.18)*(.62+.75*fine)*(.8+.5*grain);
	c=mix(c,old,held*.88);
	// Damp and green where she lies in the earth.
	c=mix(c,vec3(.060,.070,.026)*(.6+fine),smoothstep(.62,.95,down+.25*(broad-.5))*.72*(1.-burn));
	float eaten=.60*noise(vec2(at.x*8.+at.z*3.,1.))+.34*noise(vec2(at.x*23.,at.z*9.+4.))+.14*fine;
	float edge=down-(burn*1.25-.42)*eaten;
	if(burn>.02&&edge<0.)discard;
	vec3 coal=vec3(.011,.009,.008)+.030*smoothstep(.55,.9,fine)*vec3(1.,.94,.9);
	float black=clamp(burn*1.8-.35*down+.4*(broad-.5),0.,1.);
	c=mix(c,coal,black);
	c*=mix(.30,1.,COLOR.b);
	ALBEDO=c;
	ROUGHNESS=.93;
	SPECULAR=.12;
	float glow=(1.-smoothstep(.0,.055,edge))*smoothstep(.05,.3,burn)*(1.-smoothstep(.86,.99,burn));
	EMISSION=c*bounce.rgb*.05+vec3(2.1,.42,.05)*glow*(.6+.4*sin(time*3.+at.x*9.));
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
