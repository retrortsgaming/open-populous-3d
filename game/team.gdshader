shader_type spatial;
#include "res://land_air.gdshaderinc"
uniform sampler2D dye: source_color,filter_linear_mipmap_anisotropic;
uniform bool red=false;
uniform vec3 banner=vec3(0.);
uniform bool structure=false;
uniform bool echo=false;
uniform vec4 climate;
uniform bool look_night=false;
// Build 45: people read first. Off keeps every line of the 44 path.
uniform bool read=false;
uniform bool crowd=false;
uniform float tall=.52;
instance uniform float person : instance_index(5)=0.;
// 1 wears the banner, 0 the colour of the side. In between somebody who has just been freed.
instance uniform float pale : instance_index(6)=1.;
global uniform vec4 bounce;
global uniform vec4 amber_edge;
#include "res://sun_scatter.gdshaderinc"
#include "res://unit_look.gdshaderinc"
#include "res://home_look.gdshaderinc"
uniform float time;
varying float height;
varying vec3 up_view;
varying vec3 local;
varying float top;
void vertex(){
	local=VERTEX;
	if(read && !structure){
		height=unit_height(MODEL_MATRIX,VERTEX,tall);
		up_view=unit_up(VIEW_MATRIX,MODEL_MATRIX);
	}
	top=dot(normalize((MODEL_MATRIX*vec4(VERTEX,1.)).xyz),normalize(MODEL_NORMAL_MATRIX*NORMAL));
}
void fragment(){
	vec3 a=texture(dye,UV).rgb;
	float mask=smoothstep(.015,.09,min(a.g,a.b)-a.r);
	vec3 col=red?vec3(1.04,.073,.028):vec3(.018,.079,.68);
	if(banner.g>.001)col=mix(col,banner,pale);
	ALBEDO=mix(mix(a,vec3(dot(a,vec3(.3,.55,.15))),.36)*.73,col*(max(a.g,a.b)+.13),mask*.94);
	float bump=dot(a,vec3(.3,.55,.15))*.0023;
	if(structure){
		float wear=fract(sin(dot(floor(UV*700.),vec2(23.7,77.04)))*255.62);
		float angle=atan(local.x,local.z);
		float blade=fract(sin(floor(angle*134.)+floor(local.y*21.)*.167)*783.19);
		wear=mix(.5,wear,1.-smoothstep(.23,1.11,length(fwidth(UV))*700.));
		float sheaf=sin(angle*113.+.71*sin(5.*angle+2.*local.y)+sin(local.y*9.));
		blade=mix(.5,blade,1.-smoothstep(.26,1.36,fwidth(angle)*134.));
		blade+=.23*sheaf*(1.-smoothstep(.35,2.4,fwidth(angle)*113.));
		float luma=dot(a,vec3(.31,.52,.17));
		float roof=smoothstep(-.3,-.08,local.y)*(1.-mask);
		bump+=.014*roof*blade+.0016*wear;
		float ripple=sin(angle*4.+sin(local.y*14.)+local.y*7.);
		ALBEDO=mix(ALBEDO,vec3(.43,.335,.203)*(.77+.27*wear),smoothstep(.07,.17,luma)*(1.-roof)*.55*(1.-mask));
		ALBEDO=mix(ALBEDO,col*.55,smoothstep(.69,.78,ripple)*(1.-roof)*(1.-mask)*smoothstep(-.73,-.6,local.y)*.86);
		ALBEDO*=.69+.38*wear+(.39*blade-.089)*roof;
		ALBEDO+=vec3(.095,.044,.007)*roof*blade;
		ALBEDO=mix(ALBEDO,vec3(.62,.67,.76)*(.78+.18*wear),climate.z*smoothstep(.16,.73,top+.14*wear));
	}
	vec3 indoors=vec3(0.);
	if(structure && lived){
		float roof=smoothstep(-.3,-.08,local.y)*(1.-mask);
		// The two painted windows of the cottage atlas.
		vec2 w1=step(vec2(.508,.155),UV)*step(UV,vec2(.5535,.185));
		vec2 w2=step(vec2(.819,.465),UV)*step(UV,vec2(.866,.494));
		float pane=max(w1.x*w1.y,w2.x*w2.y)*smoothstep(-.012,.004,a.b-a.r);
		home_weather(ALBEDO,indoors,local,-.73,.865,vec3(.0,.90,.0),roof,pane,climate.x,time);
	}
	NORMAL=surface_relief(NORMAL,VERTEX,bump);
	EMISSION=col*mask*(.033+climate.x*.113);
	EMISSION+=indoors;
	// Seen from outside, a hut is never a black hole in its own lamp light.
	if(look_night && structure)EMISSION+=ALBEDO*vec3(.24,.26,.36)*climate.x*smoothstep(72.,96.,length(VERTEX));
	if(!structure)EMISSION+=a*climate.x*.14;
	if(banner.g>.001){
		ALBEDO=mix(ALBEDO,banner*(.43+.75*a.b),mask*pale);
		// People wear cloth, whatever its colour: it takes day and night from
		// the light below like the blue and the red of the two tribes.
		if(structure || !read)EMISSION+=mask*banner*.26*pale;
	}
	if(echo){
		float edge=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),1.8);
		vec3 warm=red?vec3(1.,.21,.096):vec3(1.,.62,.17);
		ALBEDO=mix(ALBEDO,warm,.53);
		EMISSION+=warm*(.22+edge*.68);
	}
	// Soft daylight returned from the sky and ground. No extra light pass.
	if(read && !structure && !echo){
		vec3 cloth=red?UNIT_RED:UNIT_BLUE;
		if(banner.g>.001)cloth=mix(cloth,banner*vec3(1.,.86,1.),pale);
		unit_shade(ALBEDO,EMISSION,a,cloth,mask,NORMAL,VIEW,normalize(up_view),-VERTEX.z,height,bounce,amber_edge,crowd?person:-1.);
		// Cloth keeps its own hue in shadow and by moonlight.
		EMISSION+=cloth*mask*(.022+climate.x*.085);
	}else{
	float shoulder=1.-clamp(dot(NORMAL,VIEW),0.,1.);
	float scatter=shoulder*shoulder*(.72+.28*shoulder)+.096;
	EMISSION+=(.013+ALBEDO*.184)*bounce.rgb*scatter;
	EMISSION+=sun_wrap(NORMAL,VIEW,ALBEDO,amber_edge,mask*.23,structure?.69:1.04);
	}
	ROUGHNESS=mix(structure?.88:.657+.18*mask,structure?.55:.405+.18*mask,climate.w);
	SPECULAR=structure?.191:.286-.082*mask;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
