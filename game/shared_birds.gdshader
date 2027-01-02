shader_type spatial;
// The birds of the shared maps. A whole flock flies here, on the graphics card: round
// and round above its place, down to a tree or to the ground, a rest, and up again.
// The game only says when the round began (shared_fauna.gd). The bending of the wings
// is that of flightlife.gdshader.
// They are solid and leave depth behind like everything else, so a bird close to the
// lens is out of focus. Right in front of it a pattern of fixed pixels thins it out.
render_mode cull_disabled, shadows_disabled, diffuse_burley, specular_disabled, skip_vertex_transform;
#include "res://land_air.gdshaderinc"
global uniform vec4 bounce;
global uniform vec4 amber_edge;
global uniform float tide_radius;
uniform bool macaw=false;
uniform float now=0.;
uniform float beat=15.;     // strokes, in radians a second
uniform vec3 coat=vec3(1.); // another dress for the same bird
uniform float dyed=0.;
instance uniform vec4 ring=vec4(0.,49.,0.,4.);   // middle of the round, how wide
instance uniform vec4 clockwork=vec4(0.,60.,1.,4.); // when it began, how long, do they land, how high
instance uniform vec4 habit=vec4(1.,3.2,1.,0.);  // way round, metres a second, how loose, soaring

varying float cover;
varying float wing;

vec2 turn_pair(vec2 v,float angle){
	float c=cos(angle),s=sin(angle);
	return vec2(c*v.x-s*v.y,s*v.x+c*v.y);
}
// 0 in the air, 1 on the perch.
float down_at(float t,float late){
	float l=mod(t-clockwork.x-late,clockwork.y);
	return clockwork.z*smoothstep(clockwork.y*.56,clockwork.y*.56+3.6,l)*(1.-smoothstep(clockwork.y-1.9,clockwork.y,l));
}
vec3 fly(float t,vec4 who,vec3 perch){
	vec3 c=normalize(ring.xyz);
	vec3 east=normalize(vec3(c.z,.0,-c.x)+vec3(.00001));
	vec3 south=cross(east,c);
	float a=habit.x*habit.y*t/ring.w-habit.x*(who.x-.5)*1.7*habit.z+who.w*6.28*habit.w;
	float r=ring.w*(1.+.16*sin(t*.19+who.w*3.))+(who.y-.5)*2.6*habit.z+.35*sin(t*.63+who.x*17.);
	vec2 at=vec2(cos(a),sin(a)*.82)*r+vec2(sin(t*.071),cos(t*.057))*ring.w*.35;
	float h=length(ring.xyz)+clockwork.w+.9*sin(t*.33+who.x*2.)+(fract(who.x*7.3)-.5)*1.5*habit.z+.18*sin(t*1.3+who.y*21.);
	vec3 pos=normalize(c*tide_radius+east*at.x+south*at.y)*h;
	float b=down_at(t,who.x*1.3)*step(.5,who.z);
	pos=mix(pos,perch,b);
	return pos+normalize(pos)*1.1*b*(1.-b);
}

void vertex(){
	vec4 who=INSTANCE_CUSTOM;
	vec3 perch=MODEL_MATRIX[3].xyz;
	vec3 at=fly(now,who,perch);
	vec3 ahead=fly(now+.05,who,perch);
	vec3 behind=fly(now-.05,who,perch);
	float sit=down_at(now,who.x*1.3)*step(.5,who.z);
	vec3 way=ahead-behind;
	vec3 sky=normalize(at);
	vec3 fwd=normalize(way+MODEL_MATRIX[2].xyz*.03*smoothstep(.9,1.,sit)+vec3(.00001));
	float climb=dot(fwd,sky);
	fwd=normalize(fwd-sky*climb*mix(.35,.98,smoothstep(.75,1.,sit)));
	vec3 side=normalize(cross(sky,fwd));
	vec3 bend_in=ahead+behind-2.*at;
	float turned=clamp(dot(bend_in,side)*95.,-.62,.62)*(1.-sit);
	vec3 top=cross(fwd,side);
	mat3 body=mat3(side,top,fwd);
	{float c=cos(turned),s=sin(turned);body=mat3(side*c-top*s,top*c+side*s,fwd);}
	float gust=sin(now*.8+who.x*11.)+.6*sin(now*1.7+who.y*7.);
	float effort=mix(mix(.10,.72,smoothstep(-.25,.8,gust+climb*3.)),.06+.25*smoothstep(.9,1.4,gust),habit.w);
	effort=mix(effort,.98,4.*sit*(1.-sit)*(1.-.5*habit.w));
	effort*=1.-smoothstep(.93,1.,sit);
	float tuck=smoothstep(.93,1.,sit);
	float phase=now*beat*(1.+.08*who.y)+who.x*40.;
	float variety=who.w;
	cover=1.;
	float part=UV.y;
	wing=0.;
	vec3 p=VERTEX;
	vec3 n=NORMAL;
	float stroke=sin(phase);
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
		float arm=opening+effort*(.79*stroke+.093);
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
	vec3 tint=COLOR.rgb;
	if(macaw && UV.x>.5){
		float green=smoothstep(.58,.8,variety)*smoothstep(.04,.44,tint.r-tint.b);
		tint=mix(tint,vec3(.039+.46*tint.g,.78*tint.r,.26+.29*tint.g),green);
	}
	float plain=dot(tint,vec3(.3,.55,.15));
	tint=mix(tint,coat*(.35+.75*plain),dyed);
	COLOR.rgb=pow(max(tint,vec3(.001)),vec3(2.2));
	// On the ground they look about and peck.
	float peck=tuck*(.12+.5*smoothstep(.55,.95,sin(now*1.1+who.y*30.)))*step(.5,fract(who.x*9.));
	p.yz=turn_pair(p.yz,-peck);
	n.yz=turn_pair(n.yz,-peck);
	float size=length(MODEL_MATRIX[0].xyz);
	vec3 spot=at+body*p*size;
	cover=smoothstep(.8,1.7,distance(CAMERA_POSITION_WORLD,at));
	VERTEX=(VIEW_MATRIX*vec4(spot,1.)).xyz;
	NORMAL=normalize(mat3(VIEW_MATRIX)*(body*n));
}

void fragment(){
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
