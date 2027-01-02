shader_type spatial;
// Coral reefs of the shared maps, seen through clear water. The sea is one solid skin
// and is drawn first, so what lies below it is laid ON it: this shader reads how far
// away the sea is here and how it looks, takes the way of the light through the water
// from that, and leaves foam and glitter of the sea on top. What comes out of the
// water is drawn where it is.
render_mode blend_mix, depth_draw_always, cull_disabled, shadows_disabled, diffuse_burley, specular_schlick_ggx, fog_disabled;
global uniform float tide_radius;
global uniform vec4 bounce;
#include "res://tidefield.gdshaderinc"
uniform sampler2D field:filter_linear,repeat_enable;
uniform sampler2D currents:filter_linear_mipmap,repeat_enable;
uniform sampler2D map_ocean:filter_linear_mipmap,repeat_enable;
uniform sampler2D sea_picture:hint_screen_texture,filter_nearest,repeat_disable;
uniform sampler2D sea_depth:hint_depth_texture,filter_nearest,repeat_disable;
uniform vec4 climate;
uniform vec3 thirst=vec3(1.05,.46,.42); // light lost with each metre of water
uniform float haze=.42;                 // how fast the water itself covers what lies in it
varying vec3 place;
varying float level;
varying float soft;
varying flat float mark;
varying vec2 chart;
vec2 lonlat(vec3 u){return vec2(atan(u.x,u.z),-asin(clamp(u.y,-1.,1.)))*tide_radius;}
float bed_at(vec2 m){return textureLod(field,m/vec2(256.,128.)+.5+.5/vec2(512.,256.),0.).r;}
void vertex(){
	// UV2: how far a fan bends, and what it is (0 plain, 1 furrows, 2 rock).
	// COLOR.a: the edge of the rock, gone at 0. INSTANCE_CUSTOM: x brightness, z dice.
	mark=UV2.y;
	vec3 w=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	vec3 u=normalize(w);
	vec3 east=normalize(vec3(u.z,.0,-u.x)+vec3(.00001));
	vec3 south=cross(east,u);
	float deep=clamp(tide_radius-length(w),0.,1.);
	float a=tide_time*1.35+dot(w,vec3(1.1,.7,.9));
	w+=(east*sin(a)+south*cos(a*.83))*.07*UV2.x;
	// The moving skin of the sea bends the picture, more the deeper it lies.
	vec2 bent=vec2(sin(tide_time*1.7+dot(w,vec3(2.3,1.1,-1.9))),cos(tide_time*1.4+dot(w,vec3(-1.6,2.1,1.7))));
	w+=(east*bent.x+south*bent.y)*.040*deep;
	place=w;
	// The height of the sea where the ray from the eye goes in.
	vec3 look=normalize(w-CAMERA_POSITION_WORLD);
	vec3 gate=normalize(w-look*max(0.,tide_radius-length(w))/max(.16,-dot(look,u)));
	level=tide_radius+tide_field(gate,bed_at(lonlat(gate))).x;
	soft=COLOR.a;
	chart=lonlat(u);
	COLOR.rgb*=INSTANCE_CUSTOM.x*mix(vec3(1.07,.98,.93),vec3(.93,1.01,1.08),INSTANCE_CUSTOM.z);
	VERTEX=(inverse(MODEL_MATRIX)*vec4(w,1.)).xyz;
}
void fragment(){
	vec3 ray=place-CAMERA_POSITION_WORLD;
	float far=length(ray);
	vec3 look=ray/far;
	vec4 v=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,textureLod(sea_depth,SCREEN_UV,0.).x,1.);
	float front=length(v.xyz/v.w);
	float grain=min(.12,1.3*fwidth(front));
	float way=far-front;
	vec3 sea=textureLod(sea_picture,SCREEN_UV,0.).rgb;
	vec3 ink=COLOR.rgb;
	ROUGHNESS=.8;
	SPECULAR=.12;
	ALPHA=1.;
	DEPTH=FRAGCOORD.z;
	if(!FRONT_FACING)NORMAL=-NORMAL;
	if(way>.0){
		// Not the sea but something that stands in front of it.
		vec3 gate=CAMERA_POSITION_WORLD+look*front;
		// A hull stands steep and ends a hand above the sea; the sea itself lies flat.
		float over=length(gate)-level;
		if(over>.022+.0007*far||over<-.06-.0025*far)discard;
		if(abs(dot(normalize(cross(dFdx(gate),dFdy(gate))),gate))<.80*tide_radius)discard;
		// All pieces leave the water a hair above it, the nearer one a little in front.
		vec4 clip=PROJECTION_MATRIX*(VIEW_MATRIX*vec4(gate-look*(.006+grain+.014*exp(-way*1.4)),1.));
		DEPTH=clip.z/clip.w;
		// The water round about, bright spots counting little. Foam and glitter are what is
		// brighter than that, in any light; a warm sky in the waves is not foam.
		vec2 wide=vec2(PROJECTION_MATRIX[0][0],PROJECTION_MATRIX[1][1])*(.17/max(front,1.));
		vec3 body=vec3(0.);
		float sum=0.;
		for(int i=0;i<4;i++){
			vec2 to=i==0?vec2(.9,.4):(i==1?vec2(-.4,.9):(i==2?vec2(-.9,-.4):vec2(.4,-.9)));
			vec3 s=min(textureLod(sea_picture,SCREEN_UV+to*wide,0.).rgb,vec3(4.));
			float k=1./(.03+dot(s,vec3(.3,.5,.2)));
			body+=s*k;
			sum+=k;
		}
		body/=sum;
		float grey=dot(body,vec3(.3,.5,.2));
		float white=smoothstep(.45,2.1,(dot(sea,vec3(.3,.5,.2))-grey)/(grey+.05));
		white=.85*max(white,smoothstep(.45,1.1,body.r));
		if(mark>.5&&mark<1.5){
			// Winding furrows of a brain coral.
			float f=UV.x*46.+2.8*sin(UV.y*21.+1.3*sin(UV.x*15.))+1.6*sin(UV.y*43.+UV.x*13.);
			float line=smoothstep(-.55,.35,sin(f));
			ink*=mix(1.,mix(.70,1.07,line),1.-smoothstep(.7,2.2,fwidth(f)));
		}
		// Straight from above the way is short; even there it has to look like water.
		float steep=clamp(-dot(look,gate)/tide_radius,.0,1.);
		float path=way*(.38+1.62*steep)+.06+.46*smoothstep(.45,.85,steep);
		vec4 slow=texture(currents,chart*.137+vec2(.0023,-.0031)*tide_time);
		vec2 bend=.05*(slow.rb-.5);
		float net=.5*texture(map_ocean,chart*.171+bend+vec2(.007,-.013)*tide_time).a+.5*texture(map_ocean,chart.yx*.204-bend+vec2(-.010,.017)*tide_time).a;
		net=smoothstep(.50,.90,net)*(1.-climate.w)*(1.-climate.x);
		// The rock is only a soft shade under the corals.
		float seen=exp(-path*(mark>1.5?.42:haze))*soft*(1.-white)*(1.-.45*climate.w)*(1.-.30*climate.x)*(1.-.30*climate.z);
		seen*=(.88+.24*slow.g)*(1.-smoothstep(48.,62.,far));
		// Over the deep the water is dark, and so is all that lies in it.
		ink*=mix(.42,1.12,smoothstep(.0,.30,body.g));
		ALBEDO=ink*exp(-path*thirst)*seen*(1.+1.5*net*(.35+.65*max(0.,dot(NORMAL,normalize((VIEW_MATRIX*vec4(place,0.)).xyz)))));
		EMISSION=sea*(1.-seen)+seen*(.6*max(sea-body,vec3(0.))+ink*bounce.rgb*.10);
	}else{
		if(soft<.5)discard;
		// Wet and dark in the air.
		ALBEDO=ink*.85;
		ROUGHNESS=.42;
		SPECULAR=.4;
	}
}
