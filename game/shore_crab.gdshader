shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://land_air.gdshaderinc"

// Motion is a skin on the supplied mesh. No secondary shell, eye or
// claw geometry is drawn. All time inputs freeze with the game clock.
uniform sampler2D shell_atlas:source_color,filter_linear_mipmap_anisotropic;
uniform sampler2D shell_normal : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D shell_rough : hint_default_white, filter_linear_mipmap_anisotropic;
global uniform vec4 bounce;
uniform vec4 hip[8];
uniform vec4 crook[8];
uniform vec4 sole[8];
uniform vec4 grip[2];
uniform vec4 claw_joint[2];
uniform vec4 claw_axis[2];
uniform vec4 stalk[2];
uniform vec4 floor_lift[16];
uniform vec4 gesture[8];
varying float eye;
varying float tone;
varying float dome;

vec3 pivot(vec3 p, vec3 axis, float angle){
	float s=sin(angle);
	float c=cos(angle);
	return p*c+cross(axis,p)*s+axis*dot(axis,p)*(1.-c);
}
vec3 follow(vec3 axis,float scale0,vec3 p){
	vec3 turning=cross(axis,p);
	return p+turning+cross(axis,turning)*scale0;
}
void vertex(){
	vec4 action=gesture[INSTANCE_ID];
	float gait=INSTANCE_CUSTOM.x;
	float step_size=INSTANCE_CUSTOM.y;
	float t=INSTANCE_CUSTOM.z*6.28318531;
	tone=INSTANCE_CUSTOM.w;
	float zone=UV2.x*16.;
	int joint=clamp(int(floor(zone)),0,15);
	float weight=clamp((fract(zone)-.1)*1.25,0.,1.);
	float curl=clamp(UV2.y,0.,1.);
	eye=0.;
	dome=0.;
	vec3 start=VERTEX;
	float handed=sign(dot(cross(NORMAL,TANGENT),BINORMAL));
	float pace=abs(action.w);
	float sway=.0033*sin(6.28318531*gait)*pace;
	float breath=.0024*sin(t)+.00085*sin(2.*t-.7);
	float rise=.0036*pace*(1.-cos(gait*12.5663706))+.0049*abs(action.x);
	vec3 lift=vec3(sway,breath+rise,0.);
	VERTEX+=lift;
	if(joint>0 && joint<=8){
		// Each alternating group of feet cancels lateral travel. During the
		// return stroke the toe clears the sand and lands at zero lift.
		int leg=joint-1;
		vec3 root=hip[leg].xyz;
		vec3 knee=crook[leg].xyz;
		vec3 toe=sole[leg].xyz;
		float at=fract(gait+sole[leg].w);
		float stroke=.25-at+smoothstep(.5,1.,at);
		float arc=max(0.,-sin(at*6.28318531));
		vec4 land=floor_lift[2*INSTANCE_ID+leg/4];
		float height=land[leg%4]+(.019+.008*pace)*arc*arc;
		vec3 delta=vec3(step_size*stroke,height,0.)-lift;
		vec3 footfall=toe+delta;
		vec3 upper=knee-root;
		vec3 lower=toe-knee;
		vec3 rail=footfall-root;
		float span=max(.00001,length(rail));
		vec3 aim=rail/span;
		float d1=crook[leg].w;
		float d2=hip[leg].w;
		float reach=clamp(span,abs(d1-d2)+.0002,(d1+d2)*.9994);
		float slide0=(d1*d1-d2*d2+reach*reach)/max(.00001,2.*reach);
		float bent=sqrt(max(.0,d1*d1-slide0*slide0));
		vec3 n=normalize(upper-aim*dot(upper,aim)+vec3(0.,.000001,0.));
		vec3 bend=root+aim*(slide0+.5*(span-reach))+n*bent;
		vec3 old_top=upper/max(d1,.00001);
		vec3 old_bottom=lower/max(d2,.00001);
		vec3 top=normalize(bend-root);
		vec3 bottom=normalize(footfall-bend);
		vec3 first=cross(old_top,top);
		vec3 second=cross(old_bottom,bottom);
		float k1=1./max(.001,1.+dot(old_top,top));
		float k2=1./max(.001,1.+dot(old_bottom,bottom));
		vec3 p1=root+follow(first,k1,start-root);
		vec3 p2=footfall+follow(second,k2,start-toe);
		VERTEX+=weight*(mix(p1,p2,curl)-start);
		NORMAL=normalize(mix(NORMAL,mix(follow(first,k1,NORMAL),follow(second,k2,NORMAL),curl),weight));
	}else if(joint==9 || joint==10){
		int k=joint-9;
		float side=k==0?-1.:1.;
		float show=max(0.,side*action.x);
		float rest=max(.0,-side*action.x);
		float high=.054*sin(t+side*.97)+.289*show+.063*rest+.03*pace;
		float spread=(.083*sin(t+side*1.77)+.137*show-.253*show*action.y)*curl;
		vec3 axis=claw_axis[k].xyz;
		vec3 wrist=claw_joint[k].xyz;
		vec3 elbow=grip[k].xyz;
		vec3 palm=wrist+pivot(start-wrist,axis,spread);
		vec3 up=vec3(1.,0.,0.);
		vec3 away=elbow+pivot(palm-elbow,up,high);
		VERTEX+=weight*(away-start);
		NORMAL=normalize(mix(NORMAL,pivot(pivot(NORMAL,axis,spread),up,high),weight));
	}else if(joint==11 || joint==12){
		int k=joint-11;
		vec3 root=stalk[k].xyz;
		float tilt=weight*(.118*sin(2.*t+float(k))+.28*action.z+.081*action.w);
		vec3 axis=vec3(.0,.0,1.);
		VERTEX+=pivot(start-root,axis,tilt)-(start-root);
		NORMAL=pivot(NORMAL,axis,tilt);
		eye=curl;
	}else{
		dome=smoothstep(.04,.115,start.y);
	}
	TANGENT=normalize(TANGENT-NORMAL*dot(TANGENT,NORMAL));
	BINORMAL=cross(NORMAL,TANGENT)*handed;
}
void fragment(){
	vec3 shell=texture(shell_atlas,UV).rgb;
	vec3 glaze=mix(vec3(.884,.781,.726),vec3(1.09,1.061,.955),tone);
	ALBEDO=shell*mix(glaze,vec3(1.),eye);
	float rough=texture(shell_rough,UV).g;
	ROUGHNESS=mix(clamp(.31+.43*rough-.147*dome,.264,.739),.178,eye);
	SPECULAR=.312+.147*dome+.263*eye;
	EMISSION=ALBEDO*bounce.rgb*.064;
	NORMAL_MAP=texture(shell_normal,UV).rgb;
	NORMAL_MAP_DEPTH=.573;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
