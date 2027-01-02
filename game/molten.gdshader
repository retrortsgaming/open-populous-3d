shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque, shadows_disabled;
uniform sampler2D currents : repeat_enable, filter_linear_mipmap;
// Seconds, eruption, night, surface cooling. The ages are negative
// while pressure collects beneath the crust and zero as it fractures.
uniform vec4 motion;
uniform vec4 pops[4];
uniform float stream=0.; // 1: a stream between banks, not the round lake of the crater
varying vec2 chart;
varying vec3 boil;
varying vec2 drift;

vec2 seed(vec2 xy){
	vec3 z=fract(xy.xyx*vec3(.1031,.1927,.1137));
	z+=dot(z,z.yzx+26.29);
	return fract((z.xx+z.yz)*z.zy);
}

// Two nearest fire cells. Heat stays in between moving crust fragments,
// with broader openings wherever the circulating rock pulls apart.
vec3 plates(vec2 q){
	vec2 i=floor(q);
	vec2 uv=fract(q);
	float d=4.;
	float second=4.;
	float tint=.0;
	for(int a=-1;a<=1;a++){
		for(int b=-1;b<=1;b++){
			vec2 delta=vec2(float(a),float(b));
			vec2 dot0=seed(i+delta);
			vec2 to=delta+.08+.84*dot0-uv;
			float k=dot(to,to);
			second=min(second,max(k,d));
			if(k<d){
				d=k;
				tint=dot0.x;
			}
		}
	}
	float radius=sqrt(d);
	return vec3(sqrt(second)-radius,tint,radius);
}

void vertex(){
	vec2 p=VERTEX.xz;
	float r=mix(length(p),.0,stream);
	float t=motion.x;
	chart=p;
	float edge=1.-smoothstep(1.69,2.38,r);
	vec4 pattern=textureLod(currents,p*.223+vec2(.014,-.011)*t,1.)-.5;
	float turn=.56*sin(p.y*2.22-.66*t)+.47*sin(p.x*3.1+.75*t);
	drift=p+vec2(.093*turn,.14*cos(2.14*p.x+turn-.67*t))+.147*pattern.rg;
	float lift=.036*turn+.078*pattern.g+.046*sin(3.9*p.x+t*1.52+2.6*p.y+turn);
	lift*=.63+.39*edge+.41*motion.y;
	vec2 current=vec2(.059*t,-.033*t);
	vec2 scab=drift+.25*(textureLod(currents,drift*.31+.41*current,1.).rg-.5);
	vec2 chips=vec2(scab.x*1.77+scab.y*.52,scab.y*2.38-scab.x*.46);
	chips*=1.-.36*stream;
	chips+=current+vec2(.031*sin(t*.73+p.y*5.),.047*cos(t*.85+p.x*4.4));
	lift+=.056*smoothstep(.04,.44,plates(chips).x)-.015;
	boil=vec3(.0);
	for(int i=0;i<4;i++){
		vec4 e=pops[i];
		float age=e.z;
		if(age<-.81||age>1.47||e.w<.004)continue;
		vec2 offset=p-e.xy;
		float dist=length(offset);
		float load=smoothstep(-.79,-.025,age);
		float grow=load*(1.-smoothstep(-.047,.098,age));
		float width=(.175+.227*e.w)*(.69+.31*load);
		float s=dist/width;
		float bubble=sqrt(max(.0,1.-s*s))*(1.-smoothstep(.78,1.08,s))*grow;
		float a=max(.0,age);
		float radius=.53*width+1.67*a/(1.+.66*a);
		float flash=smoothstep(-.09,.043,age)*(1.-smoothstep(.064,.57,a));
		float trough=(1.-smoothstep(.0,width+.56*a,dist))*flash;
		float ring=1.-smoothstep(.0,.101+.10*a,abs(dist-radius));
		ring*=smoothstep(-.072,.053,age)*(1.-smoothstep(.055,1.09,a));
		float crown=(.5+.5*cos(offset.x*38.+offset.y*15.3+6.*turn))*.58+.42;
		lift+=e.w*(.341*bubble-.125*trough+ring*(.073+.25*flash*crown));
		boil.x=max(boil.x,e.w*(bubble+.74*flash*(1.-smoothstep(.03,width,dist))));
		boil.y=max(boil.y,ring*e.w*(.62+crown*flash));
		boil.z=max(boil.z,e.w*smoothstep(.22,.44,a)*(1.-smoothstep(.48,1.42,a))*(1.-smoothstep(.0,width*1.48,dist)));
	}
	// The underside meets the local bowl, including sub-texel rim changes.
	lift*=1.-.62*stream;
	VERTEX.y+=lift+.024*motion.y-.0115*r*r-.62*smoothstep(2.20,2.57,r);
}

vec3 blackbody(float x){
	vec3 c=vec3(.48,.009,.001)*smoothstep(.08,.47,x);
	c=mix(c,vec3(1.87,.142,.006),smoothstep(.45,.72,x));
	c=mix(c,vec3(3.93,.89,.036),smoothstep(.69,.90,x));
	c=mix(c,vec3(6.6,3.94,.97),smoothstep(.89,1.115,x));
	return c;
}

void fragment(){
	float t=motion.x;
	float storm=motion.y;
	float night=motion.z;
	float cool=motion.w;
	vec2 p=chart;
	float r=mix(length(p),.6,stream);
	vec2 shift=vec2(.059*t,-.033*t);
	vec4 rope=texture(currents,drift*.31+shift*.41);
	vec4 grit=texture(currents,drift*1.16+shift*.82+rope.rg*.11);
	vec2 currents_uv=drift+(.25*rope.rg+.081*grit.ab-.165);
	vec2 q=vec2(currents_uv.x*1.77+currents_uv.y*.52,currents_uv.y*2.38-currents_uv.x*.46);
	q*=1.-.36*stream;
	q+=shift+vec2(.031*sin(t*.73+p.y*5.),.047*cos(t*.85+p.x*4.4));
	vec3 cell=plates(q);
	float swirl=sin(2.98*drift.x-2.52*drift.y+rope.g*5.+.88*t);
	float feed=.5+.5*sin(p.y*1.44+2.85*rope.g+p.x*2.32-.55*t+1.71*grit.b);
	float bank=smoothstep(1.28,2.16,r+.31*(rope.b-.5));
	float molten=smoothstep(.54,.91,.58*rope.r+.22*grit.a+.23*feed+.09*swirl);
	float edge=max(.0,cell.x+.087*(grit.g-.5)+.043*(rope.b-.5));
	float aa=clamp(fwidth(edge)*.66,.018,.112);
	float gap=.106+.164*molten+.044*storm+.026*swirl+.04*cell.y-.034*bank-.021*cool;
	gap=max(.034,gap);
	float channel=1.-smoothstep(gap-.018-aa,gap+.061+aa,edge);
	float core=1.-smoothstep(.0,.66*gap+aa,edge);
	float heat_halo=1.-smoothstep(.0,.17+gap,edge);
	float lace=abs(rope.a*.66+.34*grit.r-.511);
	float fissure=(1.-smoothstep(.001,.027+aa*.086,lace))*smoothstep(.43,.88,grit.b+molten*.41);
	float fleck=smoothstep(.51,.89,grit.g+.17*grit.a);
	float cover=.28+.38*cell.y+.52*grit.r+.34*rope.a;
	vec3 charred=mix(vec3(.008,.005,.006),vec3(.061,.047,.045),clamp(cover-.45,.0,1.));
	charred*=mix(.45,1.17,grit.g)*(1.-.63*night);
	float facet=clamp(.5+(dFdx(cell.z)-dFdy(cell.z))*2.7,.0,1.);
	charred*=.61+.84*facet;
	charred+=vec3(.094,.021,.005)*heat_halo*(.58+.42*cover);
	float thermal=.119+.073*heat_halo+.066*fleck+.079*molten;
	thermal+=channel*(.396+.073*feed)+.185*core+.33*fissure;
	thermal+=.113*storm-.036*cool-.042*bank+.043*swirl;
	thermal*=1.-.44*boil.z;
	// Along a stream wide rafts of crust drift, the heat shows between them.
	thermal-=.10*stream*(1.-core)+.05*stream;
	float head=boil.x*(.82+.24*grit.r);
	thermal=max(thermal,head*(1.09+.19*channel));
	thermal+=boil.y*.41+boil.x*.14*heat_halo;
	vec3 magma=blackbody(thermal)*(.97-.14*night+.04*storm);
	vec3 skin=charred*(1.-smoothstep(.25,.68,thermal));
	float glint=smoothstep(.81,.985,rope.b*.57+grit.r*.45);
	skin+=vec3(.114,.077,.046)*glint*(.48+.52*channel);
	ALBEDO=skin+magma;
}
