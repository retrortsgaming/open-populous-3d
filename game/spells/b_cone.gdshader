shader_type spatial;
// A raw volcano over the lifted ground: gullied ash rock, a lit crater and
// tongues of lava that run down, crust over and stay as black rope.
render_mode cull_disabled,skip_vertex_transform,specular_schlick_ggx,alpha_to_coverage;
#include "res://land_air.gdshaderinc"
global uniform float tide_radius;
uniform sampler2D field:filter_linear,repeat_enable;
uniform sampler2D foam_map:filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D rock_map:filter_linear_mipmap_anisotropic,repeat_enable;
uniform vec2 anchor;
uniform float now;      // seconds since the ground broke
uniform float seed;
uniform float pulse=0.; // brightness of the last blast
uniform float gain=1.;
varying vec2 chart;
varying vec2 pol;
varying float lift;
varying float ht;
varying vec3 wpos;
const float SPAN=5.5;
vec3 ball(vec2 p){
	vec2 ll=p/tide_radius;
	return vec3(sin(ll.x)*cos(ll.y),-sin(ll.y),cos(ll.x)*cos(ll.y));
}
float altitude(vec2 p){return textureLod(field,p/vec2(256.,128.)+.5+.5/vec2(512.,256.),0.).r;}
float gully(vec2 p,float r,float ang){
	float w=textureLod(rock_map,p*.055+seed,1.).r;
	float w2=textureLod(rock_map,p*.17+seed*.7,1.).r;
	float ribs=sin(ang*9.+w*5.+seed*6.)*.5+.5;
	return (w-.45)*.55+(w2-.5)*.32+(ribs-.5)*.34*smoothstep(.9,2.2,r)*(1.-smoothstep(3.4,4.8,r));
}
float height_at(vec2 p){
	vec2 d=p-anchor;
	float r=length(d);
	float ang=atan(d.y,d.x);
	float grow=smoothstep(0.,1.15,now);
	float base=max(0.,altitude(p));
	float g=gully(p,r,ang);
	float body=1.-smoothstep(3.1,5.1,r);
	// The rim stands above the walkable slope, the bowl falls inside it.
	float ragged=.30*sin(ang*3.+seed*9.)+.22*sin(ang*7.-seed*4.);
	float rim=exp2(-pow((r-1.55)/.55,2.))*(1.15+ragged);
	float bowl=-(1.-smoothstep(.25,1.35,r))*.55;
	return base+grow*(g*body+rim+bowl)+.05*body-.10*smoothstep(4.6,5.5,r);
}
void vertex(){
	float ang=VERTEX.x*TAU;
	float r=pow(VERTEX.y,1.12)*SPAN;
	vec2 d=vec2(cos(ang),sin(ang));
	chart=anchor+d*r;
	pol=vec2(ang,r);
	float h=height_at(chart);
	ht=h;
	lift=h-max(0.,altitude(chart));
	vec3 up=ball(chart);
	vec3 east=normalize(vec3(up.z,0.,-up.x));
	vec3 south=cross(east,up);
	float e=.11;
	float gx=(height_at(chart+vec2(e,0.))-height_at(chart-vec2(e,0.)))/(2.*e);
	float gz=(height_at(chart+vec2(0.,e))-height_at(chart-vec2(0.,e)))/(2.*e);
	NORMAL=normalize(mat3(VIEW_MATRIX)*normalize(up-east*gx-south*gz));
	TANGENT=normalize(mat3(VIEW_MATRIX)*east);
	BINORMAL=normalize(mat3(VIEW_MATRIX)*south);
	wpos=up*(tide_radius+h);
	VERTEX=(VIEW_MATRIX*vec4(wpos,1.)).xyz;
}
float tongue(vec2 p,float r,float ang,out float along){
	float best=0.;along=0.;
	for(int i=0;i<5;i++){
		float k=float(i);
		float a0=seed*6.28+k*1.257+.5*sin(k*7.3+seed*20.);
		float wander=.30*sin(r*1.5+k*2.1)+.16*sin(r*3.3-k+seed*8.);
		float da=abs(mod(ang-a0-wander+PI,TAU)-PI)*max(.7,r);
		float reach=2.9+1.7*fract(sin(k*12.98+seed*78.)*437.5);
		float head=.8+(now-.7-k*.22)*1.25;
		head=min(head,reach);
		float w=mix(.20,.40,smoothstep(1.2,3.6,r))*(1.+.35*sin(r*4.+k*3.));
		w*=1.+.8*exp2(-pow((r-head+.2)/.30,2.));
		float m=(1.-smoothstep(w*.62,w,da))*(1.-smoothstep(head-.1,head+.12,r))*smoothstep(.75,1.15,r);
		if(m>best){best=m;along=head-r;}
	}
	return best;
}
void fragment(){
	float r=pol.y;
	vec2 d=chart-anchor;
	vec2 rad=d/max(.05,r);
	vec3 n=normalize(NORMAL);
	vec3 k1=texture(rock_map,chart*.13+seed).rgb;
	vec3 k2=texture(rock_map,chart*.37+seed*.3).rgb;
	vec3 k3=texture(rock_map,chart*1.05).rgb;
	float e=.012;
	vec2 slope=vec2(texture(rock_map,chart*.37+seed*.3+vec2(e,0.)).r-k2.r,texture(rock_map,chart*.37+seed*.3+vec2(0.,e)).r-k2.r);
	slope+=.6*vec2(texture(rock_map,chart*1.05+vec2(e,0.)).r-k3.r,texture(rock_map,chart*1.05+vec2(0.,e)).r-k3.r);
	float along;
	float lava=tongue(chart,r,pol.x,along);
	lava*=smoothstep(.25,.55,lava+.35*(k2.r-.4));
	n=normalize(n-(TANGENT*slope.x+BINORMAL*slope.y)*2.6*(1.-.5*lava));
	float cav=smoothstep(.15,.75,k1.r*.5+k2.r*.35+k3.r*.15);
	vec3 rock=mix(vec3(.016,.014,.015),vec3(.105,.088,.078),cav);
	rock=mix(rock,vec3(.16,.085,.052),.55*smoothstep(.5,.8,k1.b)*smoothstep(3.6,1.6,r));
	rock=mix(rock,vec3(.185,.172,.160),.55*smoothstep(.55,.9,n.y*.5+.5)*smoothstep(3.,9.,now)*smoothstep(.4,.7,k2.b));
	vec3 hot=vec3(0.);
	// Crust: plates drift down with the flow, bright only in the seams.
	float cool=clamp((along*.55+max(0.,now-5.)*.16),0.,1.);
	float run=max(0.,8.*(1.-exp(-now*.10)));
	vec2 fl=vec2(pol.x*max(1.,r)*.42,r*.34-run*.30);
	vec3 crust=texture(rock_map,fl).rgb;
	vec3 fine=texture(rock_map,fl*2.7+.3).rgb;
	float plate=smoothstep(.10+.28*cool,.62,crust.r*.55+fine.r*.25+.30*cool);
	float seam=clamp(crust.g+.45*fine.g,0.,1.);
	float alive=exp(-max(0.,now-4.5)*.045);
	float heat=lava*mix(1.,seam*.95+.06,plate*smoothstep(.0,.35,cool+.12))*alive;
	heat*=1.-.55*cool;
	rock=mix(rock,mix(vec3(.012,.010,.012),vec3(.055,.045,.045),fine.r),lava);
	// The crater: a boiling eye and a glowing inner wall.
	float eye0=(1.-smoothstep(.55,.98,r+.18*(k1.r-.5)))*smoothstep(.5,1.2,now);
	float boil=texture(rock_map,d*.30+vec2(.03,-.02)*now).g+.6*texture(rock_map,d*.55-vec2(.05,.03)*now).g;
	float live2=exp(-max(0.,now-6.)*.030);
	heat=max(heat,eye0*(.42+.8*boil)*live2);
	float wall=(1.-smoothstep(.8,1.65,r))*(1.-eye0)*smoothstep(.4,1.2,now);
	hot+=vec3(.62,.075,.006)*wall*(.15+.95*k2.r)*live2*(.7+.8*pulse);
	// Cracks breathe in the flank while it is young.
	float veins=smoothstep(.55,.95,k1.g)*(1.-smoothstep(1.4,4.2,r))*exp(-max(0.,now-2.)*.16)*smoothstep(.3,1.,now);
	heat=max(heat,veins*.34*(1.-lava));
	heat*=1.+.5*pulse;
	vec3 fire=mix(vec3(1.15,.045,.003),vec3(3.3,.62,.035),smoothstep(.12,.55,heat));
	fire=mix(fire,vec3(5.2,2.5,.42),smoothstep(.62,1.15,heat));
	hot+=fire*smoothstep(.03,.30,heat);
	ALBEDO=rock;
	EMISSION=hot*gain;
	ROUGHNESS=mix(.95,.55,lava*(1.-cool*.4));
	SPECULAR=.32;
	AO=mix(.45,1.,cav);
	NORMAL=n;
	float torn=k1.r*.5+k2.b*.5;
	float a=1.-smoothstep(4.05,4.95,r+(torn-.5)*1.7);
	a*=smoothstep(.02,.25,now)*step(.5,gain+torn-.0);
	ALPHA=max(a,lava);
	ALPHA_SCISSOR_THRESHOLD=.45;
	ALPHA_ANTIALIASING_EDGE=.3;
	ALPHA_TEXTURE_COORDINATE=chart*256.;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
