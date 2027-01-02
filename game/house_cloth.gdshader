shader_type spatial;
// The flag beside an expanded lodge and the washing in front of the houses.
// One material for all of them. UV2.x says what it is: 0 to 3 the flag of that
// tribe, 4 and 5 undyed washing, from 8 on washing of that tribe, UV2.y its length.
render_mode cull_disabled, diffuse_burley, skip_vertex_transform;
global uniform vec4 bounce;
global uniform vec4 amber_edge;
uniform vec4 climate;
#include "res://sun_scatter.gdshaderinc"
#include "res://cloth_air.gdshaderinc"
#include "res://land_air.gdshaderinc"
// The same place and colours as in craft.gd (annex, FLAGS).
const vec3 PIN=vec3(.76,1.855,.2);
const float LONG=.57;
const float TALL=.30; // half the height, for one of length
const vec3 TONES[6]={vec3(.0130,.0666,.3050),vec3(.4678,.0369,.0144),vec3(.0168,.2918,.0685),vec3(.7084,.3515,.0232),
	vec3(.896,.776,.527),vec3(.745,.479,.188)};
const vec3 DYED[4]={vec3(.050,.238,1.),vec3(1.,.102,.040),vec3(.045,.479,.130),vec3(.888,.451,.034)};
varying vec2 at;
varying flat float kind;
varying float lift;
vec3 washing(vec2 q,float long0,float seed,float t){
	// Two pegs at the corners and one between, folds run down from them.
	float fold=cos(12.566*q.x+.7*sin(3.*q.y+seed));
	float gust=.5+.5*sin(t*.61+seed*.3);
	float swing=(.55+.45*forest_weather.y)*(.16*gust+.05*sin(t*1.9+seed+q.x*1.7)+.035*gust*sin(t*3.7+q.x*5.-q.y*3.+seed));
	float z=.013*(.30+.70*q.y)*fold+long0*q.y*q.y*swing;
	float y=-long0*q.y-.007*(1.-cos(12.566*q.x))*(1.-q.y)+.008*q.y*cos(6.28*q.x+seed);
	return vec3(.0,y,z);
}
void vertex(){
	at=UV;
	kind=UV2.x;
	vec3 foot=MODEL_MATRIX[3].xyz;
	vec3 up=normalize(MODEL_MATRIX[1].xyz);
	float size=length(MODEL_MATRIX[1].xyz);
	float seed=fract(dot(foot,vec3(3.71,5.37,4.53)));
	vec3 world;
	vec3 n;
	if(kind<3.5){
		vec3 wind=cloth_wind(normalize(foot));
		wind=normalize(wind-up*dot(wind,up));
		vec3 across=cross(up,wind);
		vec2 gust=cloth_gust(foot,seed);
		float narrow=TALL*(1.-.10*UV.x);
		vec3 p=cloth_fly(UV.x,UV.y,narrow,gust,climate.w,seed);
		vec3 ds=cloth_fly(UV.x+.01,UV.y,narrow,gust,climate.w,seed)-p;
		vec3 dv=cloth_fly(UV.x,UV.y+.03,narrow,gust,climate.w,seed)-p;
		vec3 m=cross(ds,dv);
		float unit=LONG*size;
		world=(MODEL_MATRIX*vec4(PIN,1.)).xyz+wind*(.030*size+p.x*unit)+across*p.y*unit+up*(p.z-TALL)*unit;
		n=normalize(wind*m.x+across*m.y+up*m.z);
	}else{
		float t=forest_weather.x;
		float own=seed*40.+kind*2.1;
		vec3 p=washing(UV,UV2.y,own,t);
		vec3 du=washing(UV+vec2(.02,.0),UV2.y,own,t)-p+vec3(.0038,.0,.0);
		vec3 dv=washing(UV+vec2(.0,.02),UV2.y,own,t)-p;
		world=(MODEL_MATRIX*vec4(VERTEX+p,1.)).xyz;
		n=normalize(mat3(MODEL_MATRIX)*cross(du,dv));
	}
	lift=abs(dot(n,up));
	VERTEX=(VIEW_MATRIX*vec4(world,1.)).xyz;
	NORMAL=normalize(mat3(VIEW_MATRIX)*n);
}
float speck(float x){return fract(sin(x*12.9898)*43758.5453);}
// The sign of each tribe, below zero inside: waves, a flame, a leaf, the sun.
float emblem(vec2 q,int who){
	if(who==0){
		float y=q.y-.12*sin(q.x*7.);
		return max(min(abs(y-.21),abs(y+.21))-.095,abs(q.x)-.56);
	}
	if(who==1){
		float h=clamp((q.y+.56)/1.16,.0,1.);
		float d=abs(q.x+.13*sin(q.y*4.2)*h)-.98*sqrt(h)*(1.-h);
		return max(d,abs(q.y-.02)-.58);
	}
	if(who==2){
		vec2 p=vec2(q.x+q.y,q.y-q.x)*.7071;
		float d=length(vec2(p.x,abs(p.y)+.34))-.68;
		return max(d,.045-abs(p.y));
	}
	float r=length(q);
	float rays=max(abs(r-.50)-.12,(.1-cos(8.*atan(q.y,q.x+.00001)))*.12);
	return min(r-.27,rays);
}
void fragment(){
	vec3 c;
	float edge;
	float fine=1.-smoothstep(.002,.009,max(fwidth(at.x),fwidth(at.y)*.3));
	if(kind<3.5){
		int who=int(kind+.5);
		float s=at.x;
		float v=at.y;
		float end=1.-.20*(1.-abs(v));
		// Loose threads where the tail wears in the wind.
		float thread=speck(floor(v*38.));
		if(end-s<.022*thread*fine)discard;
		float tail=(end-s)*2.7;
		edge=min(1.-abs(v),tail);
		float aa=max(.006,fwidth(v)*.8);
		float hem=1.-smoothstep(.085-aa,.085+aa,edge);
		float band=1.-smoothstep(.016,.016+aa*.35,abs(s-.115));
		float sleeve=1.-smoothstep(.045,.045+aa*.35,s);
		float stitch=(1.-smoothstep(.008,.022,abs(edge-.125)))*step(.0,sin(s*190.+v*60.))*fine*.35;
		c=TONES[who];
		float dark=max(max(hem,band),sleeve);
		vec2 q=vec2((s-.44)/TALL,v)*1.18;
		float d=emblem(q,who);
		float soft=max(.012,fwidth(q.y)*.8);
		float sign0=1.-smoothstep(-soft,soft,d);
		c=mix(c,vec3(.93,.73,.35),max(.90*sign0,stitch));
		c*=1.-.48*dark;
		c*=.97+.05*sin(s*330.)*sin(v*150.)*fine;
	}else{
		int which=int(kind-3.5);
		int side=which%4;
		c=which>=4?DYED[side]:TONES[4+min(which,1)];
		edge=min(min(at.x,1.-at.x)*.19,(1.-at.y)*.27);
		c*=1.-.22*(1.-smoothstep(.007,.011,edge))*fine;
		c*=.97+.05*sin(at.x*210.)*sin(at.y*260.)*fine;
	}
	// The side one sees is the side that is lit.
	vec3 n=dot(NORMAL,VIEW)<.0?-NORMAL:NORMAL;
	NORMAL=n;
	float snow=climate.z*max(.75*smoothstep(.35,.80,lift),.42*(1.-smoothstep(.02,.16,kind<3.5?1.-at.y:at.y)));
	c*=1.-.25*climate.w*(1.-climate.z);
	ALBEDO=mix(c,vec3(.57,.641,.731),snow);
	// The weave lets a low sun through.
	BACKLIGHT=c*.32*(1.-snow);
	ROUGHNESS=.90;
	SPECULAR=.10;
	EMISSION=ALBEDO*bounce.rgb*.06+c*.05*climate.x;
	EMISSION+=sun_wrap(n,VIEW,ALBEDO,amber_edge,.7*(1.-snow),.5)*.22;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
