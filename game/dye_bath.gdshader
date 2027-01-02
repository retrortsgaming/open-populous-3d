shader_type spatial;
render_mode diffuse_burley;
#include "res://land_air.gdshaderinc"
// Dye standing in a vat: rings from the paddle, a wet sheen that takes the
// colour of the sky, a dark rim where it is deep in the shade of the staves and
// a little froth. UV is the round bath, UV2.x says which dye.
global uniform vec4 forest_weather;
global uniform vec4 bounce;
global uniform vec4 amber_edge;
global uniform vec4 sun_color;
uniform vec4 climate;
varying float which;
float hash(vec2 p){
	vec3 z=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	z+=dot(z,z.yzx+33.33);
	return fract((z.x+z.y)*z.z);
}
float noise(vec2 q){
	vec2 i=floor(q);vec2 f=fract(q);f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x),mix(hash(i+vec2(0.,1.)),hash(i+1.),f.x),f.y);
}
float height(vec2 p,float t,float seed){
	float a=length(p-vec2(.34,.18));
	float b=length(p+vec2(.41,.27));
	float h=.55*sin(a*21.-t*2.3+seed)*exp(-a*1.7);
	h+=.40*sin(b*27.-t*1.7+seed*2.)*exp(-b*2.1);
	return h+.5*noise(p*5.+vec2(t*.21,-t*.17)+seed);
}
void vertex(){which=floor(UV2.x*3.);}
void fragment(){
	vec2 p=UV*2.-1.;
	float r=length(p);
	float t=forest_weather.x;
	float seed=which*4.7;
	vec3 deep=which<.5?vec3(.006,.030,.150):(which<1.5?vec3(.150,.008,.006):vec3(.055,.010,.110));
	vec3 pale=which<.5?vec3(.055,.260,.780):(which<1.5?vec3(.720,.075,.030):vec3(.400,.110,.620));
	float h=height(p,t,seed);
	vec2 e=vec2(.03,.0);
	vec2 slope=vec2(height(p+e,t,seed)-h,height(p+e.yx,t,seed)-h)/e.x;
	// Slow clouds of pigment, drawn out by the last turn of the paddle.
	float turn=r*2.6+seed;
	vec2 q=mat2(vec2(cos(turn),sin(turn)),vec2(-sin(turn),cos(turn)))*p;
	float cloud=noise(q*2.7+seed)*.62+noise(q*6.3-seed)*.38;
	float rim=smoothstep(.60,1.,r);
	vec3 c=mix(deep,pale,clamp(.30+.62*cloud+.10*h,.0,1.));
	c*=1.-.80*rim*rim;
	float froth=smoothstep(.60,.74,noise(p*13.+vec2(t*.05,seed)))*smoothstep(.70,.86,r)*(1.-smoothstep(.93,.99,r));
	c=mix(c,mix(pale,vec3(.80,.76,.70),.55),froth*.42);
	// The model stands upright, so its own axes turn the slope into view space.
	vec3 n=normalize(NORMAL-.055*(1.-.6*froth)*(slope.x*normalize((VIEW_MATRIX*vec4(MODEL_MATRIX[0].xyz,.0)).xyz)-slope.y*normalize((VIEW_MATRIX*vec4(MODEL_MATRIX[2].xyz,.0)).xyz)));
	float ice=climate.z*smoothstep(.62,.95,r+.25*(noise(p*7.+seed)-.5));
	c=mix(c,mix(c,vec3(.52,.60,.72),.75),ice*.72);
	NORMAL=n;
	ALBEDO=c;
	ROUGHNESS=mix(.13,.5,max(froth,ice));
	SPECULAR=.55;
	float glance=pow(1.-clamp(dot(n,VIEW),.0,1.),3.);
	float glint=pow(max(.0,dot(reflect(-VIEW,n),normalize(amber_edge.xyz+vec3(.0001)))),70.)*step(.01,length(amber_edge.xyz));
	EMISSION=c*bounce.rgb*.12+bounce.rgb*vec3(.55,.66,.80)*(.05+.42*glance)*(1.-.6*rim)*(1.-.5*ice)+sun_color.rgb*glint*.55*(1.-rim);
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
