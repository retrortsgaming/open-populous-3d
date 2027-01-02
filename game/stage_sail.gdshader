shader_type spatial;
render_mode cull_disabled,diffuse_burley,specular_disabled;
#include "res://land_air.gdshaderinc"
// Two brothers' old sail, cut down and sewn. x runs from the pole to the
// loose end, y from the top to the hem. wind 0 hangs in folds, 1 flies.
uniform vec2 size=vec2(3.,1.35);
uniform float wind=1.;
uniform float roll=0.;      // 1 = rolled up at the pole side, 0 = open
uniform float flat_=0.;     // 1 = lying on stones
uniform float sun=0.;       // light coming through the weave
uniform float wet=0.;
uniform sampler2D map:source_color,filter_linear_mipmap_anisotropic,repeat_disable;   // painted, 3 x 1.35 m
varying float fold0;
varying float hid;
float hash(vec2 p){vec3 z=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));z+=dot(z,z.yzx+33.33);return fract((z.x+z.y)*z.z);}
float noise(vec2 q){vec2 i=floor(q);vec2 f=fract(q);f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x),mix(hash(i+vec2(0.,1.)),hash(i+1.),f.x),f.y);}
void vertex(){
	float x=UV.x;
	float loose=smoothstep(0.,.35,x)*(.45+.55*x);
	float a=x*8.4-TIME*4.6;
	float r=(sin(a)*.115+sin(a*1.71+UV.y*2.6)*.05+sin(a*.43+UV.y*1.7)*.07)*loose*wind*(1.-flat_);
	VERTEX.z+=r*size.x*.45;
	VERTEX.y+=(-.05*x+.02*sin(a*.9))*loose*wind*size.y*(1.-flat_);
	float sag=(1.-wind)*(1.-flat_);
	float pleat=sin(x*31.+UV.y*1.2)*.5+sin(x*17.)*.5;
	VERTEX.z+=pleat*.085*sag*x;
	float x0=-size.x*.5;
	VERTEX.x=mix(VERTEX.x,x0+x*size.x*.17,sag);
	VERTEX.y-=sag*x*size.y*.62*(1.-.25*UV.y);
	float lump=(noise(UV*vec2(5.,3.))-.5)*.05+(noise(UV*vec2(13.,7.))-.5)*.022;
	VERTEX.z+=lump*flat_;
	// Unrolling: everything past the front is wound onto one roll.
	float front=(1.-roll)*1.04;
	float past=max(0.,x-front);
	float turn=past*46.;
	float rr=.05+.035*roll-.012*past;
	hid=past;
	if(roll>.001&&past>0.){
		VERTEX.x=x0+front*size.x+sin(turn)*rr;
		VERTEX.z=(1.-cos(turn))*rr;
	}
	fold0=r*5.+pleat*sag*.6+lump*6.*flat_;
}
void fragment(){
	vec2 at=vec2(UV.x,1.-(1.-UV.y)*size.y/1.35);     // cut from the top, the hem stays
	vec3 col=texture(map,at).rgb;
	float sewn=smoothstep(.02,.16,max(col.r-col.b*.55,col.g-col.b*.72));
	// The folds are made in the vertex stage, so the light needs their slope.
	vec3 slope=normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	if(dot(slope,VERTEX)>0.)slope=-slope;
	NORMAL=normalize(mix(normalize(NORMAL)*(dot(NORMAL,VERTEX)>0.?-1.:1.),slope,.7));
	ALBEDO=col*(1.+clamp(fold0,-1.,1.)*.16)*(1.-.35*wet);
	ROUGHNESS=mix(.95,.6,wet);
	EMISSION=mix(col*1.8,col*.34,sewn)*sun;
	BACKLIGHT=col*.5;
	if(hid>.05)discard;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
