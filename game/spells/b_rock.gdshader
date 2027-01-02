shader_type spatial;
// Thrown rock, clods, driftwood. One bounce at a landing time found when cast.
render_mode cull_disabled,skip_vertex_transform,specular_schlick_ggx;
#include "res://land_air.gdshaderinc"
global uniform float tide_radius;
uniform float now;
uniform sampler2D field:filter_linear,repeat_enable;
uniform float gain=1.;
uniform vec3 stretch=vec3(1.);
varying flat vec4 tone;
varying flat float hot;
varying vec3 at;
vec3 ball(vec2 p){
	vec2 ll=p/tide_radius;
	return vec3(sin(ll.x)*cos(ll.y),-sin(ll.y),cos(ll.x)*cos(ll.y));
}
void vertex(){
	vec3 p=MODEL_MATRIX[0].xyz;
	vec3 v=MODEL_MATRIX[1].xyz;
	vec3 s=MODEL_MATRIX[2].xyz;
	vec3 o=MODEL_MATRIX[3].xyz;
	float age=now-o.x;
	float u=age/max(o.y,.001);
	vec4 k=INSTANCE_CUSTOM;
	if(u<=0. || u>=1. || gain<.002){
		VERTEX=vec3(0.,0.,1.);
	}else{
		float land=s.y;
		float t=min(age,land);
		float g=o.z;
		vec2 q=p.xz+v.xz*t;
		float h=p.y+v.y*t-.5*g*t*t;
		// A short hop and roll, then rest.
		float after=clamp((age-land)/.45,0.,1.);
		if(age>land){
			q+=v.xz*.16*after*(2.-after);
			h+=max(0.,4.*after*(1.-after))*min(.5,abs(v.y-g*land)*.05);
		}
		// The ground may have been lifted since the throw was worked out.
		if(age>land-.1){
			float bed=textureLod(field,q/vec2(256.,128.)+.5+.5/vec2(512.,256.),0.).r;
			h=max(h,max(0.,bed)+s.x*.16);
		}
		float sink=smoothstep(.86,1.,u);
		h-=sink*s.x*1.3;
		float a=s.z*(t+.28*after)+k.x*50.;
		vec3 ax=normalize(vec3(sin(k.x*91.),cos(k.x*57.),sin(k.x*23.+1.)));
		vec3 m=VERTEX*stretch*s.x*(.75+.5*fract(k.x*17.));
		float c=cos(a);float sn=sin(a);
		vec3 r=m*c+cross(ax,m)*sn+ax*dot(ax,m)*(1.-c);
		vec3 up=ball(q);
		vec3 east=normalize(vec3(up.z,0.,-up.x));
		vec3 south=cross(east,up);
		vec3 world=up*(tide_radius+h+r.y)+east*r.x+south*r.z;
		at=m;
		VERTEX=(VIEW_MATRIX*vec4(world,1.)).xyz;
		tone=vec4(COLOR.rgb*(.7+.6*fract(k.x*31.)),1.);
		hot=COLOR.a*exp(-age*k.y);
	}
	NORMAL=vec3(0.,0.,1.);
}
void fragment(){
	vec3 n=normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	if(dot(n,VIEW)<0.)n=-n;
	NORMAL=n;
	float grit=.75+.5*fract(sin(dot(floor(at*31.),vec3(12.9,78.2,37.7)))*43758.5);
	ALBEDO=tone.rgb*grit;
	ROUGHNESS=.92;
	SPECULAR=.25;
	EMISSION=mix(vec3(1.5,.1,.005),vec3(4.2,1.3,.14),clamp(hot,0.,1.))*hot*(.35+.9*grit*(1.-abs(n.z)*.5));
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
