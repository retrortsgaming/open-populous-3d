shader_type spatial;
render_mode cull_back,diffuse_burley,specular_schlick_ggx;
#include "res://land_air.gdshaderinc"
// The frozen inlet of mission 7: one sheet over the raised bank, floes with
// dark water between them along the rim, blown snow on top.
// UV = across, along (world steps). UV2.x = how much of it is dry land.
uniform float front=99.;   // the frost runs out from the shore to here
uniform float crack=0.;    // 0 whole, 1 open water again
uniform float seed=0.;
varying float dry;
float hash(ivec2 c){
	uint n=(uint(c.x)*1597334677u)^(uint(c.y)*3812015801u);
	n=(n^(n>>15u))*2246822519u;
	n=n^(n>>13u);
	return float(n&65535u)/65535.;
}
float noise(vec2 p){
	ivec2 i=ivec2(floor(p));vec2 f=fract(p);f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+ivec2(1,0)),f.x),mix(hash(i+ivec2(0,1)),hash(i+ivec2(1,1)),f.x),f.y);
}
// Distance to the nearest seam between plates, and the plate's own number.
vec2 plates(vec2 p){
	ivec2 b=ivec2(floor(p));vec2 f=fract(p);
	float one=9.;float two=9.;float id=0.;
	for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){
		ivec2 o=ivec2(x,y);
		vec2 r=vec2(o)+vec2(hash(b+o),hash(b+o+ivec2(71,113)))*.86+.07-f;
		float d=length(r);
		if(d<one){two=one;one=d;id=hash(b+o+ivec2(19,7));}
		else if(d<two)two=d;
	}
	return vec2(two-one,id);
}
void vertex(){dry=UV2.x;}
void fragment(){
	vec2 q=UV+seed;
	float big=noise(q*.55);
	float fine=noise(q*2.3+4.);
	vec2 big_plate=plates(q*.62+.22*vec2(big,fine));
	vec2 small_plate=plates(q*1.7+.15*fine);
	// Rim: seams open into gaps, then the last floes stop.
	float side=abs(UV.x)+.9*(big-.5);
	float out_there=max(smoothstep(1.7,3.7,side),smoothstep(4.8,7.6,UV.y+1.4*(fine-.5)));
	float gap=mix(-.03,.40,out_there)+crack*.95;
	float seam=min(big_plate.x,small_plate.x+.10+.5*(1.-out_there));
	if(seam<gap*(1.-dry*.9) || small_plate.y<out_there*1.4-.36)discard;
	if(UV.y+1.6*(big-.5)+.5*fine>front)discard;
	if(dry+.35*(fine-.5)>.62)discard;
	float drift=smoothstep(.42,.72,noise(q*vec2(.5,1.7)+9.)*.62+fine*.38);
	drift=max(drift,smoothstep(.12,.5,dry));
	vec3 deep=vec3(.20,.42,.53);
	vec3 pale=vec3(.46,.67,.76);
	vec3 ice=mix(deep,pale,.35+.45*big+.25*(big_plate.y-.5));
	float line=1.-smoothstep(.0,.05+fwidth(big_plate.x),big_plate.x);
	float hair=1.-smoothstep(.0,.03+fwidth(small_plate.x),small_plate.x);
	ice=mix(ice,vec3(.74,.86,.92),max(line*.7,hair*.35));
	// A white lip where a floe ends.
	// Under it the wet blue side of the plate, so it has some thickness.
	float brink=seam-gap;
	float side_wall=(1.-smoothstep(.035,.055,brink))*out_there;
	float lip=(1.-smoothstep(.08,.17,brink))*out_there*(1.-side_wall);
	vec3 snow=vec3(.74,.80,.87);
	ALBEDO=mix(mix(ice,snow,drift*.88),vec3(.82,.89,.94),lip*.6);
	ALBEDO=mix(ALBEDO,vec3(.07,.19,.27),side_wall*.85);
	ROUGHNESS=mix(.16,.82,max(drift,lip));
	SPECULAR=.55;
	vec3 n=normalize(NORMAL);
	vec2 bump=vec2(noise(q*3.1+.2)-noise(q*3.1),noise(q*3.1+vec2(0.,.2))-noise(q*3.1))*mix(.25,.8,drift);
	NORMAL=normalize(n+TANGENT*bump.x+BINORMAL*bump.y);
	EMISSION=ice*.035*(1.-drift);
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
