shader_type spatial;
render_mode cull_disabled,specular_disabled;
#include "res://land_air.gdshaderinc"
// A boy's coat laid out flat: body, two sleeves, a collar, four buttons, one
// of them the wrong one.
float hash(vec2 p){vec3 z=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));z+=dot(z,z.yzx+33.33);return fract((z.x+z.y)*z.z);}
float noise(vec2 q){vec2 i=floor(q);vec2 f=fract(q);f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x),mix(hash(i+vec2(0.,1.)),hash(i+1.),f.x),f.y);}
float box(vec2 p,vec2 b){vec2 d=abs(p)-b;return length(max(d,0.))+min(max(d.x,d.y),0.);}
void fragment(){
	vec2 p=(UV-.5)*1.06;
	vec2 q=vec2(abs(p.x),p.y);
	float body=box(q-vec2(0.,.06),vec2(.165+.045*smoothstep(-.2,.4,p.y),.30))-.02;
	vec2 s=q-vec2(.30,-.10);
	s=mat2(vec2(cos(.30),-sin(.30)),vec2(sin(.30),cos(.30)))*s;
	float arm=box(s,vec2(.175,.055+.012*s.x))-.015;
	float d=min(body,arm);
	d+=(noise(p*26.)-.5)*.012;
	if(d>.0)discard;
	float neck=length((p-vec2(0.,-.26))*vec2(1.,1.5));
	if(neck<.055)discard;
	float knit=.5+.5*sin(p.x*520.)*sin(p.y*480.);
	vec3 c=mix(vec3(.24,.075,.045),vec3(.34,.13,.07),noise(p*9.))*(.8+.3*knit);
	c=mix(c,vec3(.42,.30,.20),.38*noise(p*4.+3.));
	c*=(.55+.45*smoothstep(0.,.03,-d))*vec3(1.35,1.15,1.1);
	c*=1.-.55*(1.-smoothstep(.0,.007,abs(p.x-.012)))*step(-.2,p.y);
	c=mix(c,vec3(.17,.06,.04),1.-smoothstep(.0,.022,abs(neck-.075)));
	for(int i=0;i<4;i++){
		vec2 b=p-vec2(.04,-.13+.125*float(i));
		float r=i==2?.050:.020;
		vec3 bone=i==2?vec3(.98,.93,.78):vec3(.09,.06,.045);
		float on=1.-smoothstep(r-.003,r,length(b));
		float hole=i==2?1.-smoothstep(.005,.008,length(vec2(abs(b.x)-.015,b.y))):1.-smoothstep(.003,.005,abs(length(b)-.007));
		c=mix(c,bone*(1.-.6*hole),on);
	}
	ALBEDO=c;
	ROUGHNESS=1.;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
