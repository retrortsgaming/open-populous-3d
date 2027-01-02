shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;
global uniform float tide_radius;
uniform sampler2D field:filter_linear,repeat_enable;
uniform sampler2D curl_tex:filter_linear_mipmap,repeat_enable;
uniform sampler2D depth_map:hint_depth_texture,filter_nearest,repeat_disable;
uniform vec2 anchor;
uniform vec2 forward_axis;
uniform vec4 climate;
uniform vec3 sun;
uniform float breadth;
uniform float variant;
uniform float phase_time;
uniform float left;
uniform float density=1.;
uniform float soil=0.; // build 45: torn earth in the column, 0 = build 44
uniform bool red=false;
vec3 normal_at(vec2 p){
	vec2 ll=p/tide_radius;
	return vec3(sin(ll.x)*cos(ll.y),-sin(ll.y),cos(ll.x)*cos(ll.y));
}
float altitude(vec2 p){
	return textureLod(field,p/vec2(256.,128.)+.5+.5/vec2(512.,256.),0.).r;
}
vec2 crosswise(vec2 d){return vec2(-d.y,d.x);}
float smooth_depth(vec2 uv,vec3 p,mat4 ip,float soft){
	float d=textureLod(depth_map,uv,.0).x;
	vec4 projected=ip*vec4(uv*2.-1.,d,1.);
	return smoothstep(.0,soft,p.z-projected.z/max(.000001,projected.w));
}
vec3 sky_tint(float lit){
	vec3 day=mix(vec3(.66,.805,.89),vec3(1.05,1.,.845),lit);
	day=mix(day,vec3(.476,.618,.71),.63*climate.w);
	return mix(day,vec3(.139,.225,.36),climate.x);
}
#include "wind_shape.gdshaderinc"
varying vec3 ribbon;
varying vec3 away;
varying vec3 up;
varying vec3 spot;
varying vec3 colorant;
varying float strength;
void vertex(){
	float turn=VERTEX.x;
	float h=VERTEX.y;
	float i=VERTEX.z;
	float t=phase_time;
	bool floor_zone=i<.5;
	float remaining=1.-smoothstep(.0,1.21,left);
	float growth=wind_growth(t);
	float ground=altitude(anchor);
	float a=turn*TAU;
	vec2 radius=wind_radial(turn,h,t);
	vec3 normal=normal_at(anchor);
	vec3 east=vec3(cos(anchor.x/tide_radius),.0,-sin(anchor.x/tide_radius));
	vec3 south=cross(east,normal);
	vec3 side=normalize(radius.x*east+radius.y*south);
	up=normal;
	if(floor_zone){
		float skirt=h*breadth*(.97-.173*smoothstep(1.34,2.77,t));
		vec2 q=anchor+radius*skirt;
		ground=altitude(q);
		float elevation=.061+.064*sin(a*3.-t*5.2)*h+.137*sin(h*PI);
		strength=smoothstep(.0,.39,t)*smoothstep(.0,.86,left)*(.86+.14*growth);
		up=normal_at(q);
		spot=up*(tide_radius+max(.0,ground)+elevation);
	}else{
		// During decay the foot lifts first, leaving a shredded dust cap.
		float y=wind_height(h,i,t)+.065+.162*h*sin(a*3.-t*3.27);
		y+=remaining*(1.12-.273*h);
		float girth=wind_width(h,i,t)+remaining*.46;
		vec2 delta=girth*radius+wind_center(h,t);
		spot=wind_spot(delta,h,y);
		strength=smoothstep(.036,.797,t)*smoothstep(.0,.972,left);
		ground=mix(altitude(anchor+delta),ground,smoothstep(.0,.26,h));
	}
	float shore=smoothstep(-.127,.37,ground);
	float green=shore*smoothstep(.04,.68,ground)*(1.-climate.y);
	vec3 dirt=mix(vec3(.224,.493,.586),vec3(.633,.413,.215),shore);
	dirt=mix(dirt,vec3(.354,.273,.148),green*.81);
	dirt=mix(dirt,vec3(.526,.684,.817),climate.z);
	colorant=mix(dirt,vec3(.473,.507,.521),smoothstep(.0,.78,h)*(floor_zone?.046:.83));
	away=side;
	ribbon=vec3(turn,h,i);
	VERTEX=spot-MODEL_MATRIX[3].xyz;
}
void fragment(){
	float f=ribbon.x;
	float h=ribbon.y;
	float i=ribbon.z;
	float t=phase_time;
	bool ground=i<.5;
	// Follow rising air in the rotating frame. Both angular coordinates
	// are integer-periodic across the back seam of each cylinder.
	float spin=f-wind_turns(t,ground?2.36:i);
	float lift=h+t*(ground?.437:-.156);
	float lean=.065*sin(2.*TAU*spin+4.33*h+variant)+.029*cos(3.*TAU*spin+9.36*h+t);
	float shear=.624*h*h+.111*sin(7.*h+1.97*t+variant);
	float u=spin+shear*.77+lean*.52;
	float v=spin+lift*(ground?-.93:2.73)+.39*h*h+lean;
	vec2 flow=vec2(u,v);
	vec2 weather=vec2(spin+shear*.41+variant,lift*.79+i*.331);
	float patch=texture(curl_tex,weather).r;
	float thread=texture(curl_tex,flow+.163*patch+variant).r;
	float ridge=texture(curl_tex,flow*2.+t*vec2(.058,-.12)+.079*thread).r;
	float grain=texture(curl_tex,flow*vec2(3.,4.)+t*.13+.173*ridge).r;
	float belt=smoothstep(.237,.773,.619*thread+.27*ridge+.18*patch-.037);
	float broad=smoothstep(.136,.764,patch);
	float band=.5+.5*cos(TAU*(2.*v+.39*patch+.197*thread+.21*i));
	float flute=smoothstep(.147,.958,band);
	float cloud=.256+.619*belt+.16*grain+.39*flute;
	float cover=cloud*(.279+.936*broad)*(.507+.748*flute);
	// Build 46: a solid body of dust. The torn strips stay as its skin.
	cover=mix(cover,(.60+.28*belt)*(.72+.36*broad)*(.92+.12*flute),.88*soil);
	float night=climate.x;
	float rim_light=flute*flute*smoothstep(.21,.89,thread+.37*ridge);
	vec3 normal=normalize(away);
	vec3 axis=normalize(up);
	vec3 eye=normalize(CAMERA_POSITION_WORLD-spot);
	float edge=.0;
	float glow=.0;
	if(ground){
		float skirt=smoothstep(.0,.132,h)*(1.-smoothstep(.21,.949,h));
		float grit=smoothstep(.42,.84,.57*thread+.41*ridge+.29*grain);
		edge=skirt*(.53+.17*grit);
		normal=axis;
		glow=.039*grit;
	}else{
		float side=abs(dot(normal,eye))/max(.159,length(eye-axis*dot(eye,axis)));
		float rim=smoothstep(.0,.81,side*(.57+ridge));
		float base=smoothstep(.0,.067+.119*(1.-smoothstep(.0,1.11,left)),h);
		float top=1.-smoothstep(.414+.155*patch,.975,h);
		float taper=1.47-.348*i;
		edge=rim*base*top*taper*mix(1.,smoothstep(.02,.50,side),soil);
		// A deeper moving column inside the sunlit outer curls.
		cover+=.137*(1.-smoothstep(1.,2.1,i))*(.31+.69*broad);
		normal=normalize(normal+axis*.322);
		glow=.023*smoothstep(.47,.86,thread+.31*grain)*flute;
	}
	float lit=clamp(.49+.48*dot(normal,sun),.0,1.);
	float shade=(.179+.77*lit)*(.458+.64*thread+.273*flute);
	float falloff=ground?1.:.557+.182*i;
	vec3 dust=colorant*sky_tint(lit)*shade*falloff;
	float silver=(.067+.185*rim_light)*(.343+.657*lit)*smoothstep(1.25,2.73,i);
	dust+=silver*mix(vec3(.673,.826,.918),vec3(.921,.818,.643),lit)*(1.-night);
	float shine=(.26+.74*lit)*(.72+.56*rim_light)*night;
	vec3 moving=red?vec3(.32,.147,.089):vec3(.093,.235,.364);
	dust+=mix(vec3(.073,.123,.179),moving,rim_light)*shine*(ground?.61:1.)*(1.-.8*soil);
	dust*=.831+.279*thread+.144*rim_light;
	dust+=mix(vec3(.61,.915,.973),vec3(.94,.478,.189),red?1.:0.)*glow;
	float soft=smooth_depth(SCREEN_UV,VERTEX,INV_PROJECTION_MATRIX,ground?.142:.336);
	float zoom=smoothstep(.33,1.84,length(VERTEX));
	float dig=soil*(1.-.45*h);
	dust=mix(dust,dust*mix(vec3(.80,.62,.42),vec3(.62,.60,.62),night),dig);
	dust*=1.-soil*.16*(1.-flute)*(1.-thread);
	ALBEDO=dust;
	ALPHA=clamp(edge*cover*soft*zoom*strength*density*(1.+.75*dig),.0,mix(.786,.94,soil));
}
