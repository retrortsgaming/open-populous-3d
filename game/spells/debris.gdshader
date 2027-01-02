shader_type spatial;
// Stones, clods, splinters, leaves and petals. Thrown, one bounce, rest, sink.
//   MODEL_MATRIX[0] velocity   [1] sizes   [2] landing second, drag, spin   [3] start point
//   INSTANCE_CUSTOM birth, life, seed, kind    COLOR tint, a = heat seconds
// kind 0 thrown stone/clod, 1 leaf or petal, 2 straight flight that ends on landing (meteor),
//      4 carried round by a whirlwind
//      3 riser: comes out of the soil at the start point, [0] is its final offset, tilts, sinks at the end
render_mode cull_back, skip_vertex_transform, diffuse_burley, specular_schlick_ggx;
#include "res://land_air.gdshaderinc"
uniform float clock;
uniform vec3 wind;
varying vec3 paint;
varying float heat;
varying vec3 local;
varying float glossy;
varying float turf;
mat3 spin(vec3 axis,float a){
	float c=cos(a);float s=sin(a);vec3 k=axis*(1.-c);
	return mat3(vec3(k.x*axis.x+c,k.x*axis.y+axis.z*s,k.x*axis.z-axis.y*s),
		vec3(k.y*axis.x-axis.z*s,k.y*axis.y+c,k.y*axis.z+axis.x*s),
		vec3(k.z*axis.x+axis.y*s,k.z*axis.y-axis.x*s,k.z*axis.z+c));
}
float h1(float n){return fract(sin(n*91.345)*47453.5453);}
void vertex(){
	float age=clock-INSTANCE_CUSTOM.x;
	float life=INSTANCE_CUSTOM.y;
	float seed=INSTANCE_CUSTOM.z;
	float kind=floor(INSTANCE_CUSTOM.w+.5);
	vec3 size=MODEL_MATRIX[1].xyz;
	vec3 law=MODEL_MATRIX[2].xyz;
	vec3 at=MODEL_MATRIX[3].xyz;
	vec3 vel=MODEL_MATRIX[0].xyz;
	vec3 up=normalize(at);
	local=VERTEX;
	paint=COLOR.rgb*(.72+.5*h1(seed*17.+floor(VERTEX.x*3.7)+floor(VERTEX.y*4.1)*3.));
	heat=COLOR.a>0.?exp(-age/COLOR.a*1.5):0.;
	glossy=kind;
	turf=COLOR.a<0.?1.:0.;
	vec3 axis=normalize(vec3(h1(seed)-.5,h1(seed+1.)-.5,h1(seed+2.)-.5)+vec3(.001));
	float turn=seed*40.;
	float grow=1.;
	bool alive=age>=0. && age<life;
	if(kind<.5){
		float T=law.x;
		float f=min(age,T);
		vec3 g=-up*9.2;
		vec3 away=vel-up*dot(vel,up);
		vec3 q=vel*f+.5*g*f*f;
		if(age>T){
			// One damped hop carries on in the same heading.
			float hop=clamp((age-T)/.34,0.,1.);
			q+=away*.13*(1.-(1.-hop)*(1.-hop))+up*4.*hop*(1.-hop)*min(.32,length(vel)*.035);
			turn+=law.z*(T+.24*(1.-(1.-hop)*(1.-hop)));
		}else turn+=law.z*f;
		at+=q;
		float sink=smoothstep(life-3.,life,age);
		at-=up*sink*max(size.x,max(size.y,size.z))*1.3;
		grow=smoothstep(0.,.05,age+.02);
	}else if(kind<1.5){
		float drag=max(.2,law.y);
		float T=law.x;
		float f=min(age,T);
		float run=(1.-exp(-drag*f))/drag;
		float lag=(f-run)/drag;
		float swing=sin(f*5.3+seed*31.)*.16*min(1.,f);
		at+=vel*run-up*1.9*lag+wind*drag*lag*1.3+cross(up,axis)*swing;
		turn+=law.z*f;
		axis=normalize(axis+up*sin(f*3.+seed*9.)*.5);
		grow=smoothstep(0.,.1,age)*(1.-smoothstep(life-1.2,life,age));
	}else if(kind>3.5){
		// Caught in the whirlwind: [0] is radius, turn and climb, law.x the widening.
		vec3 east=normalize(cross(vec3(0.,1.,.001),up));
		vec3 south=cross(up,east);
		float way=seed*44.+vel.y*age;
		at+=(east*cos(way)+south*sin(way))*(vel.x+law.x*age*age)+up*(vel.z*age*(1.-.18*age));
		turn+=law.z*age;
		grow=smoothstep(0.,.15,age)*(1.-smoothstep(life-.5,life,age));
		glossy=0.;
	}else if(kind<2.5){
		alive=age>=0. && age<law.x;
		at+=vel*age;
		turn+=law.z*age;
	}else{
		// Plates and boulders pushed up through the turf.
		float r=clamp((age-law.x)/max(.08,law.y),0.,1.);
		float e=1.-pow(1.-r,3.);
		e+=.10*sin(r*9.4)*(1.-r);
		at+=vel*e-up*(1.-e)*max(size.y,size.x)*1.05;
		at-=up*smoothstep(life-6.,life,age)*max(size.y,size.x)*1.5;
		vec3 out0=length(vel)>.0001?normalize(vel-up*dot(vel,up)+axis*.001):axis;
		axis=normalize(cross(up,out0));
		turn=law.z*e;
		alive=alive && r>0.;
	}
	if(!alive){
		VERTEX=vec3(0.,0.,10.);
		POSITION=vec4(0.,0.,-2.,1.);
		NORMAL=vec3(0.,0.,1.);
	}else{
		vec3 east=normalize(cross(vec3(0.,1.,.001),up));
		mat3 base=mat3(east,up,cross(east,up));
		mat3 pose=spin(axis,turn);
		if(kind>2.5 && kind<3.5)pose=pose*base*spin(vec3(0.,1.,0.),seed*40.);
		vec3 s=size*grow;
		vec3 v=pose*(VERTEX*s);
		vec3 n=pose*normalize(NORMAL/max(size,vec3(.001)));
		VERTEX=(VIEW_MATRIX*vec4(at+v,1.)).xyz;
		NORMAL=normalize((VIEW_MATRIX*vec4(n,0.)).xyz);
		POSITION=PROJECTION_MATRIX*vec4(VERTEX,1.);
	}
}
void fragment(){
	float cut=.5+.5*sin(local.x*7.+3.*sin(local.y*5.)+local.z*6.);
	vec3 body=paint*(.82+.3*cut);
	// A torn plate keeps its grass on top and shows layers below.
	body*=1.-turf*.28*step(.5,fract(local.y*7.+.3*cut));
	body=mix(body,mix(vec3(.080,.125,.024),vec3(.165,.150,.045),fract(paint.r*37.))*(.5+.7*cut),turf*smoothstep(.20,.30,local.y+.16*(cut-.5)));
	ALBEDO=body*(1.-.75*heat);
	ROUGHNESS=glossy>2.5?.72:.9;
	SPECULAR=.25;
	float ember=heat*heat*smoothstep(.25,.95,cut+.4*heat);
	EMISSION=mix(vec3(1.7,.13,.008),vec3(4.2,1.5,.2),ember)*heat*(.22+ember);
	if(glossy>.5 && glossy<1.5)BACKLIGHT=paint*.55;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
