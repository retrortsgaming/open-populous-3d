// The light of building: where the piece in hand may stand, drawn on the ground
// like a projection. build_glow.gd sends the distance from the edge of the free
// places in metres, so every line here has the same width on screen at any zoom.
// The ring at the pointer is drawn here too, by the same pen.
uniform sampler2D plots_old:filter_linear,repeat_disable,hint_default_black; // the picture that goes
uniform sampler2D plots_new:filter_linear,repeat_disable,hint_default_black; // and the one that comes
uniform vec4 plots_at=vec4(0.);     // the corner of each on the map
uniform float plots_span=256.;
uniform float plots_blend=1.;
uniform float plots_level=0.;
uniform vec3 plots_front=vec3(0.,0.,99.); // it opens from here, so many metres wide by now
uniform vec2 plots_hand=vec2(0.);   // the pointer
uniform vec4 plots_ring=vec4(0.);   // the piece in hand: place, radius, strength
uniform float plots_yes=1.;         // it may stand there
uniform float plots_wet=0.;         // a boat: the light may lie on the water
vec2 plot_near(vec2 at){
	at.x-=plots_span*round(at.x/plots_span);
	return at;
}
// Red: metres from the edge, more than zero inside. Green: how strong the line is,
// a small hole has a faint one. Close to the edge a smooth curve through the quarter
// metres, four looks for sixteen cells; elsewhere one look is enough.
vec2 plot_edge(sampler2D plots,vec2 at,float near){
	vec2 v=textureLod(plots,(at*4.+.5)/256.,0.).rg;
	if(abs(v.r)>near)return v;
	vec2 q=at*4.;
	vec2 i=floor(q),f=q-i,e=1.-f;
	vec2 w0=e*e*e/6.,w1=(4.-6.*f*f+3.*f*f*f)/6.,w3=f*f*f/6.;
	vec2 g0=w0+w1,g1=1.-g0;
	vec2 a=(i-.5+w1/g0)/256.,b=(i+1.5+w3/g1)/256.;
	v.r=g0.y*(g0.x*textureLod(plots,a,0.).r+g1.x*textureLod(plots,vec2(b.x,a.y),0.).r)
		+g1.y*(g0.x*textureLod(plots,vec2(a.x,b.y),0.).r+g1.x*textureLod(plots,b,0.).r);
	return v;
}
float plot_pen(float far,float half_width){return 1.-smoothstep(half_width-.6,half_width+.6,abs(far));}
// The glass over the ground, rgb and cover of the ink on it, and the light it gives.
// metre: how much ground one pixel covers where it is looked at from straight above.
void plot_light(vec2 m,float h,vec3 ground,float tall,float depth,float metre,float night,float eve,float snow,out vec4 coat,out vec3 shine,out vec3 glass){
	vec2 at=m-plots_at.zw;
	at.x-=plots_span*round((at.x-32.)/plots_span);
	// Slopes on screen are taken before any branch.
	vec2 ax=dFdx(at),ay=dFdy(at);
	float wide=max(1.,tall/1080.); // pixels of a 1080 line picture
	// Ground seen almost along its surface, and the jump behind a ridge, would tear
	// every line: there the light goes out.
	float lean=sqrt(dot(ax,ax)+dot(ay,ay))/metre;
	float clear=1.-smoothstep(6.,11.,lean);
	float grey=dot(ground,vec3(.30,.59,.11));
	float pale=smoothstep(.20,.52,grey); // sand and snow
	// Any green glass over snow in blue shade turns to mint, so snow stays snow and
	// only the lines are drawn on it.
	float white=snow*smoothstep(.05,.18,grey);
	pale=max(pale,white);
	float line=0.,wash=0.,weave=0.,shade=0.;
	// The ring of the piece in hand. Near it the outline of the land steps back.
	vec2 e=plot_near(m-plots_ring.xy);
	float r=length(e);
	vec2 way=e/max(r,.001);
	float over=plots_ring.w*(1.-smoothstep(plots_ring.z*1.04,plots_ring.z*1.04+.5,r));
	if(plots_level>.001&&clear>.001){
		float near=.30+4.*lean*metre;
		vec2 v=plot_edge(plots_new,at,near);
		if(plots_blend<.999){
			vec2 at0=m-plots_at.xy;
			at0.x-=plots_span*round((at0.x-32.)/plots_span);
			v=mix(plot_edge(plots_old,at0,near),v,plots_blend);
		}
		float d=v.r-(1.-plots_level)*.45;
		float unit=clamp(length(vec2(dFdx(d),dFdy(d))),metre*.6,metre*lean)*wide;
		float s=d/unit;
		if(s>-12.){
			vec2 hand=plot_near(m-plots_hand);
			float inside=smoothstep(-.4,1.2,s);
			float from=length(plot_near(m-plots_front.xy));
			float open=smoothstep(.0,1.4,plots_front.z-from);
			float crest=exp2(-2.2*abs(plots_front.z-from-.7))*(1.-smoothstep(12.,26.,plots_front.z));
			// A slow bright front crosses the land.
			float wave=fract(m.x*.03125+m.y*.046875-clock*.075);
			wave=smoothstep(.45,.94,wave)*(1.-smoothstep(.94,1.,wave));
			float close=exp2(-dot(hand,hand)*.030);
			float power=plots_level*clear*open*mix(.74,1.,close)*(1.-.40*smoothstep(26.,64.,depth));
			float bold=mix(.34,1.,v.g)*(1.-.74*over);
			line=plot_pen(s-1.,mix(.85,1.3,pale))*(.86+.34*wave+.6*crest)*bold;
			wash=(exp2(-max(d,0.)*2.1)*.80*mix(.5,1.,v.g)+.26+.16*close+.12*wave+.5*crest)*inside*(1.-white);
			shade=exp2(-abs(s-1.)*.42)*.8*bold;
			// The pattern stays fine and is gone before it could flicker.
			// Diamonds, as on the carved panel.
			vec2 g=vec2(at.x+at.y,at.x-at.y);
			vec2 u=vec2(length(vec2(ax.x+ax.y,ay.x+ay.y)),length(vec2(ax.x-ax.y,ay.x-ay.y)));
			float coarse=max(u.x,u.y);
			vec2 f=abs(fract(g-.5)-.5);
			vec2 l=1.-smoothstep(vec2(.1),vec2(1.2),f/(u*wide));
			vec2 k=f/(u*wide);
			float knot=1.-smoothstep(2.0,3.2,max(k.x,k.y));
			float fine=1.-smoothstep(.05,.13,coarse);
			weave=max(max(l.x,l.y)*.42,knot)*fine;
			wash+=.16*(1.-fine)*inside*(1.-white);
			weave*=inside*(.34+.42*close+.75*wave+.8*crest)*smoothstep(1.,5.,s)*(1.-.45*over);
			// Under a red ring there is no green.
			float bare=1.-over*(1.-plots_yes);
			weave*=bare;wash*=bare;
			line*=power;wash*=power;weave*=power;shade*=power;
		}
	}
	float dry=mix(smoothstep(.02,.10,h),mix(.62,1.,smoothstep(-.05,.10,h)),plots_wet);
	line*=dry;wash*=dry;weave*=dry;shade*=dry;
	vec3 bright=mix(vec3(.300,.880,.100),vec3(.560,1.,.230),clamp(line,0.,1.));
	vec3 deep=mix(vec3(.120,.420,.036),vec3(.050,.205,.000),pale);
	float ink=clamp(line*mix(.86,1.,pale)+weave*mix(mix(.42,.95,pale),1.5,white)+wash*mix(.21,.06,pale),0.,.94);
	coat=vec4(deep,ink);
	shine=bright*(line*.50+weave*.17+wash*.034)*mix(vec3(1.),vec3(.16,.13,.0),pale);
	if(plots_ring.w>.001){
		float s=(r-plots_ring.z)/(clamp(length(vec2(dot(ax,way),dot(ay,way))),metre*.6,metre*lean)*wide);
		if(s<24.){
			float ring=plot_pen(s,mix(1.45,1.75,pale));
			// Four small diamonds on it, like the one under the pointer. They are
			// measured in pixels, so no slope can stretch them.
			vec2 c=e-(abs(e.x)>abs(e.y)?vec2(sign(e.x),0.):vec2(0.,sign(e.y)))*plots_ring.z;
			float turn=ax.x*ay.y-ay.x*ax.y;
			turn=(turn<0.?-1.:1.)/max(abs(turn),1e-9);
			float stud=(abs(c.x*ay.y-ay.x*c.y)+abs(ax.x*c.y-ax.y*c.x))*abs(turn)/wide;
			float size=clamp(.10/(metre*wide),4.5,8.);
			stud=1.-smoothstep(size-.8,size+.6,stud);
			float disc=(1.-smoothstep(-1.,1.,s))*(.10+.32*smoothstep(plots_ring.z*.55,plots_ring.z,r))*(1.-.75*white);
			float held=plots_ring.w*clear;
			float mark=max(ring,stud)*held;
			disc*=held;
			vec3 tone=mix(vec3(1.,.190,.060),vec3(.620,1.,.250),plots_yes);
			vec3 root=mix(vec3(.420,.040,.014),vec3(.050,.230,.002),plots_yes);
			float all=max(mark*.95,disc*.55);
			coat.rgb=mix(coat.rgb,root,all);
			coat.a=max(coat.a*(1.-disc*.6),all);
			shine=mix(shine,tone*(mark*.98+disc*.12)*mix(1.,.15,pale),clamp(mark+disc,0.,1.));
			shade=max(shade,exp2(-abs(s)*.36)*held);
		}
	}
	shine*=mix(1.,.30,night)*mix(1.,.86,eve);
	// Sand is bright: there the light is a warm green glass. On snow only the lines
	// take the blue out of what is under them.
	glass=(1.-.34*shade)*mix(vec3(1.),vec3(.76,1.,.12),min(wash,.50+.10*wash)*pale*(1.-white)*vec3(.60,.60,.62));
	glass*=1.-vec3(.05,.0,.86)*white*min(1.,weave*5.+line);
}
