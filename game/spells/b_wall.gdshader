shader_type spatial;
// The tsunami itself. An opaque swept surface with weight: a long back, a
// thick crest, a throwing lip and a hollow face. Solid water, not a film.
render_mode cull_disabled,skip_vertex_transform,specular_schlick_ggx,alpha_to_coverage;
#include "res://land_air.gdshaderinc"
global uniform float tide_radius;
uniform sampler2D field:filter_linear,repeat_enable;
uniform sampler2D foam_map:filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D ripple:filter_linear_mipmap_anisotropic,repeat_enable;
uniform vec2 start;
uniform vec2 dir;
uniform float breadth;
uniform float shore;
uniform float travel;
uniform float now;
uniform float life;
uniform float front;
uniform float tall=1.;
uniform float froth=0.;
uniform float hind=4.4;
uniform float seed;
uniform float lanes[11];
uniform vec3 star;
uniform float night=0.;
varying vec3 trace;
varying vec4 mood;
varying vec3 axis_dir;
varying float ground;
varying vec3 pos;
vec3 ball(vec2 p){
	vec2 ll=p/tide_radius;
	return vec3(sin(ll.x)*cos(ll.y),-sin(ll.y),cos(ll.x)*cos(ll.y));
}
float altitude(vec2 p){return textureLod(field,p/vec2(256.,128.)+.5+.5/vec2(512.,256.),0.).r;}
vec2 cubic(vec2 a,vec2 b,vec2 c,vec2 d,float k){
	float l=1.-k;
	return a*l*l*l+3.*l*k*(b*l+c*k)+d*k*k*k;
}
float lane(float x){
	float k=clamp(x/breadth*5.+5.,0.,9.999);
	int i=int(floor(k));
	return mix(lanes[i],lanes[i+1],smoothstep(0.,1.,fract(k)));
}
// x: height, y: how far the lip has thrown, z: setback, w: inland 0..1
vec4 state(float x){
	float u=abs(x)/breadth;
	float inland=smoothstep(-.4,3.6,front-shore);
	float near=smoothstep(-5.5,-.2,front-shore);
	float w1=sin(x*.83+seed+now*.9);
	float w2=sin(x*1.9-seed*2.-now*1.7);
	float h=mix(1.35,2.15,near);
	h=mix(h,.56,smoothstep(.0,3.8,front-shore));
	h*=1.+.05*w1+.035*w2+.02*sin(x*3.7+seed*5.+now*2.3);
	h*=smoothstep(-.1,1.05,now)*smoothstep(0.,1.25,life-now);
	// A long level crest that runs out into the sea at both shoulders.
	h*=1.-smoothstep(.74,1.25,u);
	h*=lane(x)*tall;
	float c=mix(.30,1.,near)*(1.-.35*inland);
	c*=.86+.18*w1+.08*w2;
	c*=1.-.7*smoothstep(.70,1.1,u);
	return vec4(h,clamp(c,0.,1.1),-1.7*u*u+.17*w1+.09*w2,inland);
}
vec2 profile(float v,vec4 m){
	float h=m.x;float c=m.y;
	vec2 peak=vec2(-.10*h,h);
	vec2 lip=vec2(h*(.10+.62*c),h*(1.-.46*c));
	vec2 root=vec2(-.02*h-.10*c*h,h*.42);
	vec2 foot=vec2(.36*h+.25,.05);
	vec2 hub=mix(lip,root,.80)+vec2(-.07*h*c,.17*h*c);
	vec2 low=root+vec2(-.06*h,.10*h);
	vec2 q;
	if(v<.40)q=cubic(vec2(-hind,-.22),vec2(-hind*.62,-.02),vec2(-.55-.30*h,h*.80),peak,v/.40);
	else if(v<.60)q=cubic(peak,vec2(.26*h,h*1.05),vec2(h*(.22+.62*c),h*(1.02-.14*c)),lip,(v-.40)/.20);
	else if(v<.70)q=cubic(lip,lip+vec2(-.13*h,.05*h*c),hub+(hub-low)*.9,hub,(v-.60)/.10);
	else if(v<.86)q=cubic(hub,low,vec2(-.02*h,.12*h),foot,(v-.70)/.16);
	else q=cubic(foot,foot+vec2(.25*h,-.0),vec2(foot.x+.7*h,.06),vec2(foot.x+1.1*h+.4,-.18),(v-.86)/.14);
	// A bore on land: the hollow fills up and becomes a rolling snout.
	float x=-6.5+8.6*v;
	float snout=exp2(-pow((x-.55)/.95,2.));
	float back=smoothstep(-6.5,.2,x)*(1.-smoothstep(.9,2.1,x));
	vec2 bore=vec2(x,h*(.34*back+.72*snout)-.12*(1.-smoothstep(0.,.06,v))-.2*smoothstep(.93,1.,v));
	return mix(q,bore,smoothstep(.35,.95,m.w));
}
vec3 local(float x,float v,out vec4 m){
	m=state(x);
	vec2 q=profile(v,m);
	float churn=textureLod(foam_map,vec2(x*.09+seed,v*.8-now*.23),2.).g-.5;
	float chop=textureLod(foam_map,vec2(x*.21-now*.05,v*1.7-now*.41),1.5).g-.5;
	float lipm=smoothstep(.42,.58,v)*(1.-smoothstep(.62,.70,v));
	float rough0=smoothstep(.25,.45,v)*(1.-smoothstep(.95,1.,v));
	q.y+=(churn*.20+chop*.13)*rough0*min(1.4,m.x)*(1.-.35*m.w);
	q.x+=churn*.35*lipm*m.x*.4;
	q.y-=abs(chop)*lipm*.55*m.x*.3;
	return vec3(x,q.y,q.x+m.z+front);
}
vec3 place(vec3 l){
	vec2 p=start+vec2(-dir.y,dir.x)*l.x+dir*l.z;
	float bed=max(0.,altitude(p));
	return ball(p)*(tide_radius+bed+l.y*(1.-smoothstep(1.4,2.8,bed)));
}
void vertex(){
	float x=VERTEX.x*breadth*1.26;
	float v=VERTEX.y;
	vec4 m;vec4 n;
	vec3 l=local(x,v,m);
	vec3 a=place(l);
	vec3 bx=place(local(x+.12,v,n))-place(local(x-.12,v,n));
	vec3 bv=place(local(x,min(1.,v+.012),n))-place(local(x,max(0.,v-.012),n));
	vec3 nrm=normalize(cross(bx,bv)+vec3(1e-6));
	vec2 chart=start+vec2(-dir.y,dir.x)*x+dir*l.z;
	vec3 up=ball(chart);
	vec3 east=normalize(vec3(up.z,0.,-up.x));
	vec3 south=cross(east,up);
	axis_dir=mat3(VIEW_MATRIX)*(east*dir.x+south*dir.y);
	ground=altitude(chart);
	trace=vec3(x,v,l.y);
	mood=vec4(m.x*(1.-smoothstep(1.4,2.8,ground)),m.y,l.z,m.w);
	pos=a;
	NORMAL=normalize(mat3(VIEW_MATRIX)*nrm);
	TANGENT=normalize(mat3(VIEW_MATRIX)*bx);
	BINORMAL=normalize(mat3(VIEW_MATRIX)*bv);
	VERTEX=(VIEW_MATRIX*vec4(a,1.)).xyz;
}
void fragment(){
	float x=trace.x;float v=trace.y;float h=mood.x;
	float t=now;
	vec3 n=normalize(NORMAL);
	if(!FRONT_FACING)n=n;
	if(dot(n,VIEW)<0.)n=-n;
	// Everything on the face is drawn upward into the lip.
	vec2 flow=vec2(x*.11+seed,v*1.5-t*.34);
	vec3 a=texture(foam_map,flow*vec2(1.,.55)).rgb;
	vec3 b=texture(foam_map,flow*vec2(2.3,1.15)+a.g*.05+vec2(0.,-t*.21)).rgb;
	vec3 c=texture(foam_map,flow*vec2(5.1,2.6)+vec2(.3,-t*.5)).rgb;
	vec4 rip=texture(ripple,vec2(x*.31,v*1.1-t*.27));
	vec4 rip2=texture(ripple,vec2(x*.83+.3,v*2.7-t*.51));
	vec2 bump=(rip.rg-.5)*.24+(rip2.rg-.5)*.30;
	bump+=vec2(b.b-.5,c.g-.5)*.12;
	bump*=1.-.62*smoothstep(.3,.9,mood.w);
	bump*=mix(.30,1.,smoothstep(.16,.44,v));
	n=normalize(n+TANGENT*bump.x+BINORMAL*bump.y);
	float bore=smoothstep(.3,.9,mood.w);
	float lip=smoothstep(.31,.43,v+.10*(b.g-.5)+.05*(a.b-.5))*(1.-smoothstep(.63,.70,v))*(1.-.85*bore);
	float under=smoothstep(.60,.70,v)*(1.-smoothstep(.80,.93,v));
	float base=smoothstep(.83,.90,v+.05*(c.g-.5));
	float back=1.-smoothstep(.30,.42,v);
	float rel=clamp(trace.z/max(.2,h),0.,1.);
	// Foam: a dense crest, stretched lace on the face, boil at the foot.
	float lace=max(a.r*.8,b.r*.75)+.25*c.r;
	float veins=smoothstep(.42,.95,lace+.30*a.b)*(.35+.65*smoothstep(.2,1.,rel));
	float white=lip*smoothstep(.0,.42,b.g*.55+c.g*.45+lip*.30);
	white=max(white,base*smoothstep(.12,.62,b.g*.5+c.g*.5+.12));
	white=max(white,veins*(.30+.35*a.b)*(1.-.5*back));
	// The back stays water: foam trails off the crest and is gone half way down.
	white*=smoothstep(.06,.34,v+.10*(b.g-.5));
	white=max(white,bore*.80*smoothstep(.30,.80,b.g*.45+c.g*.35+.30*smoothstep(.45,.8,v)));
	// Broken water all round the foot and down both shoulders, and foam
	// streaming off the crest over the back.
	float grain=b.g*.55+c.g*.45;
	float skirt=(1.-smoothstep(.02,.42,trace.z+.4*(grain-.5)))*(.10+.90*smoothstep(.40,.55,v));
	white=max(white,skirt*smoothstep(.22,.58,grain)*.92);
	float streak=smoothstep(.10,.40,v)*(1.-smoothstep(.44,.56,v));
	white=max(white,streak*streak*smoothstep(.36,.76,a.b*.45+b.g*.35+c.r*.35)*.7);
	white=max(white,smoothstep(.9,.3,h)*smoothstep(.40,.70,a.r*.6+b.r*.5)*(1.-bore)*.7);
	float spill=smoothstep(.55-froth,1.02-froth,rel+.42*(a.b-.5)+.25*(b.g-.5));
	white=max(white,spill*smoothstep(.36,.78,a.r*.45+b.r*.40+b.g*.30+froth)*(1.-.6*under));
	white*=mix(1.,.45+.55*smoothstep(.30,.72,grain),bore);
	white=clamp(white,0.,1.);
	vec3 deep=vec3(.002,.040,.062);
	vec3 mid=vec3(.005,.105,.125);
	vec3 thin=vec3(.018,.22,.20);
	vec3 silt=vec3(.060,.075,.052);
	vec3 water=mix(deep,mid,smoothstep(.05,.7,rel)*.8+.2*a.b);
	water=mix(water,thin,smoothstep(.62,1.02,rel)*.55*(1.-.7*under));
	// The long back takes the colour of the sea it rises from.
	water=mix(vec3(.008,.135,.175),water,smoothstep(.02,.30,v));
	water*=1.-.45*under*(1.-rel*.4);
	water=mix(water,silt,.62*bore*(1.-smoothstep(.5,.95,rel)));
	// Sun through the thin top of the crest.
	vec3 sun=normalize(mat3(VIEW_MATRIX)*star);
	float through=pow(clamp(dot(-VIEW,sun)*.5+.55,0.,1.),2.);
	float thinness=smoothstep(.58,.98,rel)*(1.-back*.6)*(1.-under*.55);
	vec3 pass=vec3(.012,.20,.165)*thinness*(.25+.95*through)*(1.-.85*night)*(.6+.8*b.b);
	vec3 foam=mix(vec3(.27,.40,.45),vec3(.74,.80,.82),smoothstep(.2,.8,c.g*.6+b.g*.4));
	foam*=mix(vec3(1.),vec3(.52,.56,.42),night);
	ALBEDO=mix(water,foam*mix(1.,.82,under),white);
	EMISSION=pass*(1.-white)*.85;
	ROUGHNESS=mix(mix(.40,.27,smoothstep(.1,.4,v))+.10*c.g,.9,white);
	SPECULAR=mix(.42,.12,white);
	AO=mix(1.,.62,under);
	NORMAL=n;
	// Torn edges, never a cut sheet.
	float hole=1.;
	float torn=b.g*.55+c.g*.45;
	hole*=smoothstep(.0,.10+.26*bore,v-(.16+.10*bore)*torn);
	// The back never climbs the land it came from.
	hole*=1.-step(.03,ground)*(1.-smoothstep(shore-2.4,shore-1.4,mood.z));
	hole*=1.-smoothstep(.93,1.,v+.10*(torn-.5));
	hole*=mix(1.,smoothstep(.16,.42,torn+.5*(1.-smoothstep(.55,.61,v))),smoothstep(.56,.60,v)*(1.-smoothstep(.60,.655,v)));
	hole*=smoothstep(.03,.26,h+.22*(torn-.5));
	ALPHA=hole;
	ALPHA_SCISSOR_THRESHOLD=.45;
	ALPHA_ANTIALIASING_EDGE=.3;
	ALPHA_TEXTURE_COORDINATE=vec2(x,v*8.)*256.;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
