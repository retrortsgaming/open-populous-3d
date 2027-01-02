shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
#include "res://land_air.gdshaderinc"
global uniform vec4 bounce;
global uniform vec4 amber_edge;
uniform bool macaw = false;

varying float cover;
varying float wing;

vec2 turn_pair(vec2 v,float angle){
	float c=cos(angle),s=sin(angle);
	return vec2(c*v.x-s*v.y,s*v.x+c*v.y);
}

void vertex(){
	// The phase comes from the game clock, never TIME. Stopping or
	// restoring the simulation also stops or restores the wing strokes.
	float phase=INSTANCE_CUSTOM.x;
	float effort=INSTANCE_CUSTOM.y;
	float tuck=INSTANCE_CUSTOM.z;
	float variety=INSTANCE_CUSTOM.w;
	float part=UV.y;
	wing=0.;
	cover=COLOR.a;
	vec3 p=VERTEX;
	vec3 n=NORMAL;
	float beat=sin(phase);
	if(part>.5 && part<1.5){
		wing=1.;
		float side=sign(p.x);
		float root=.029;
		float wrist=macaw ? .142 : .205;
		float u=max(.0,abs(p.x)-root);
		float v=max(.0,u-wrist);
		float joint=smoothstep(wrist-.026,wrist+.026,u);
		float reach=smoothstep(.0,macaw ? .34 : .44,u);
		float feather=smoothstep(.035,.156,-p.z);
		float recovery=smoothstep(-.17,.93,cos(phase));
		float opening=.079+.009*sin(phase);
		float arm=opening+effort*(.79*beat+.093);
		float outer=-.132+effort*(.98*sin(phase-.61)-.13*recovery);
		float sweep=.027+.061*effort*recovery;
		// In the recovery stroke the wrist folds aft, the hand trails the
		// elbow, and the long outer feathers flex as the air unloads.
		float wrist_back=sweep+.33*effort*recovery+.068*feather*effort*cos(phase-.46);
		arm=mix(arm,.096,tuck);
		outer=mix(outer,-.18,tuck);
		sweep=mix(sweep,.97,tuck);
		wrist_back=mix(wrist_back,1.52,tuck);
		float h=(p.y-.022)*(1.-.53*tuck);
		float line=(p.z-.016)*(1.-.49*tuck);
		// Keep the span continuous across the joint. The chord rotates at
		// the local wrist angle rather than shearing off the wing.
		vec3 bone=vec3(min(u,wrist),0.,0.);
		vec3 tip=vec3(v,0.,0.);
		bone.xy=turn_pair(bone.xy,arm);
		tip.xy=turn_pair(tip.xy,outer);
		bone.xz=turn_pair(bone.xz,-sweep);
		tip.xz=turn_pair(tip.xz,-wrist_back);
		float a=mix(arm,outer,joint);
		float b=mix(sweep,wrist_back,joint);
		vec3 chord=vec3(0.,h,line);
		chord.xy=turn_pair(chord.xy,a);
		chord.xz=turn_pair(chord.xz,-b);
		p=bone+tip+chord;
		p.x=side*max(.007,p.x+root);
		p.y+=.022+.022*feather*reach*effort*cos(phase-.76);
		p.z+=.016;
		n.x*=side;
		n.xy=turn_pair(n.xy,a);
		n.xz=turn_pair(n.xz,-b);
		n.x*=side;
	}else if(part>1.5 && part<2.5){
		p.x*=1.+.26*tuck+.115*effort;
		float tilt=.142*effort*sin(phase-.94)+.29*tuck;
		p.yz=turn_pair(p.yz-vec2(.01,-.085),-tilt)+vec2(.01,-.085);
		n.yz=turn_pair(n.yz,-tilt);
	}else if(part>2.5){
		p.yz=turn_pair(p.yz-vec2(-.033,-.027),-tuck*.94)+vec2(-.033,-.027);
		n.yz=turn_pair(n.yz,-tuck*.94);
	}
	// Some members of each forest family have a green mantle. Preserve
	// the blue flight feathers, bright facial skin, black pupil and beak.
	vec3 tint=COLOR.rgb;
	if(macaw && UV.x>.5){
		float green=smoothstep(.58,.8,variety)*smoothstep(.04,.44,tint.r-tint.b);
		tint=mix(tint,vec3(.039+.46*tint.g,.78*tint.r,.26+.29*tint.g),green);
	}
	COLOR.rgb=pow(max(tint,vec3(.001)),vec3(2.2));
	VERTEX=p;
	NORMAL=normalize(n);
}

void fragment(){
	// Remain opaque and depth-tested. A tiny stationary coverage pattern
	// is used only while fading an entrance, a storm or a close camera.
	if(cover<.001)discard;
	if(cover<.999 && fract(52.982*fract(dot(floor(FRAGCOORD.xy),vec2(.06711056,.00583715))))>cover)discard;
	vec3 ink=COLOR.rgb;
	if(!FRONT_FACING && wing>.5)ink=mix(ink,macaw ? vec3(.76,.19,.09) : vec3(.78,.83,.88),.38);
	float rim=1.-clamp(dot(NORMAL,VIEW),.0,1.);
	float sunward=max(.0,dot(NORMAL,amber_edge.xyz)+amber_edge.w);
	ALBEDO=ink;
	ROUGHNESS=.88;
	EMISSION=ink*bounce.rgb*(.091+.13*rim*rim)+vec3(.16,.075,.025)*rim*rim*sunward;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
