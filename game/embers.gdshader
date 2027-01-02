shader_type spatial;
render_mode unshaded,blend_add,depth_draw_never,cull_disabled,shadows_disabled;
uniform float time;
uniform float power=1.;
uniform int kind;
// Rain before the lens of a story scene.
uniform float glass=0.;
// Snow hangs in the world, not on the lens: how far the air has passed by, how
// high its middle is over the sea, and the radius of the planet.
uniform vec2 sky_at;
uniform float sky_high;
uniform float globe=40.;
uniform bool hasty=false; // the snowfall of the first builds
#ifdef FINE_RAIN
uniform vec3 tone=vec3(.5,.6,.7);
uniform float slant=2.6;
#endif
varying vec4 light;
varying vec3 surf;
float h(float p){return fract(sin(p*213.31)*12391.247);}
// Even chance for thousands of flakes. The sine above runs out of digits there, and
// whole handfuls of flakes would hang in one spot.
float lot(float p){
	p=fract(p*.1031);
	p*=p+33.33;
	p*=p+p;
	return fract(p);
}
void vertex(){
	surf=VERTEX;
	float i=float(INSTANCE_ID)+1.;
	float a=h(i+20.1);
	float b=h(i+10.2);
	float c=h(i+.9);
	vec3 origin=vec3(0.);
	vec3 dim=vec3(0.);
	float t=0.;
	light=vec4(0.);
	if(kind==1){
		// climate.gd flake() says the same for the tests.
		float rise;
		vec2 m;
		float small=.48+.92*a;
		if(hasty){
			rise=mod(17.-b*22.-time*(2.9+1.1*h(i+5.5))-sky_high,22.);
			m=vec2((a-.5)*36.+time*.41+sin(time*1.72+i)*.42,(c-.5)*36.+sin(time*1.13+i*2.)*.25)-sky_at;
		}else{
			// It floats down: the small ones slower, all of them swaying at a pace of
			// their own, and a soft wind that comes and goes carries the light ones further.
			a=lot(i+20.1);
			b=lot(i*1.37+10.2);
			c=lot(i*2.11+.9);
			float slow=.45+.35*a;
			small=.66+1.06*a*a;
			rise=mod(17.-b*22.-time*(.50+.42*a+.10*c)-.10*sin(time*slow*1.3+i*3.)-sky_high,22.);
			vec2 wind=vec2(.22*time+.50*sin(.29*time)+.16*sin(.71*time+1.),.35*sin(.23*time+2.))*(1.2-.45*a);
			m=vec2((a-.5)*36.+sin(time*slow+i)*.34+sin(time*slow*.43+i*1.7)*.30,(c-.5)*36.+cos(time*slow*.81+i*2.)*.30)+wind-sky_at;
		}
		m=mod(m+18.,36.)-18.;
		float s=max(length(m),.0001);
		float up=globe+sky_high+rise-5.;
		origin=vec3(m.x/s*sin(s/globe)*up,cos(s/globe)*up-globe-sky_high,m.y/s*sin(s/globe)*up);
		dim=vec3(.036)*small;
		vec2 rim=smoothstep(vec2(18.),vec2(15.),abs(m));
		light=vec4(.71,.84,1.,.77*power*smoothstep(22.,20.5,rise)*smoothstep(0.,6.2,rise)*rim.x*rim.y);
	}else if(kind==0){
		t=fract(time*1.07+b);
		origin=vec3((a-.5)*36.+1.8*t,17.-t*22.,(c-.5)*36.);
		dim=vec3(.011,.38,.011)*(.48+.92*a);
		light=vec4(.71,.84,1.,.29*power*smoothstep(0.,.07,t)*(1.-smoothstep(.72,1.,t)));
		VERTEX.x-=VERTEX.y*3.4;
#ifdef FINE_RAIN
		// Thin long drops leaning on the wind, coming down in gusts.
		t=fract(time*(1.21+.34*c)+b);
		origin=vec3((a-.5)*38.+slant*(t-.5)*2.2,17.-t*22.,(c-.5)*38.);
		dim=vec3(.0052,.66,.0052)*(.62+.70*a);
		float sheet=.5+.5*sin(origin.x*.19+origin.z*.13-time*1.7)*sin(origin.z*.11-time*.63);
		light=vec4(tone,.42*power*(.22+.78*sheet)*smoothstep(0.,.07,t)*(1.-smoothstep(.86,1.,t)));
		VERTEX=surf;
		VERTEX.x-=VERTEX.y*slant*9.;
#endif
		if(glass>.5){
			// More of them, thin, never wider than a hair on the picture. What
			// falls right before the glass is not there at all.
			origin.xz*=.8;
			dim.y*=.72;
			float away=length((MODELVIEW_MATRIX*vec4(origin,1.)).xyz);
			float was=dim.x;
			dim.xz=min(dim.xz,vec2(away*.0013));
			// Thinner, but leaning on the wind as before.
			VERTEX.x=surf.x+(VERTEX.x-surf.x)*was/dim.x;
			light.a*=.5*smoothstep(1.6,4.6,away);
		}
	}else if(kind==2){
		t=fract(time*(.31+.47*b)+c);
		float u=a*TAU;
		float range=t*(.35+4.12*b)*(.38+power*.78);
		origin=vec3(cos(u)*range,(.87+power*7.7)*(1.-pow(2.*t-1.,2.))*(.38+.64*c),sin(u)*range);
		dim=vec3(.05,.13,.06)*(.3+b)*(.17+power*.98);
		light=vec4(4.,.23+.98*(1.-t),.06,1.-smoothstep(.57,.97,t));
	}else if(kind==3){
		t=fract(time*(1.3+b*.77)+a);
		float f=c*TAU+2.2*t;
		origin=vec3(sin(f)*b*.13+.038*t*t,.42*t,cos(f)*.078);
		dim=vec3(.112,.43,.115)*(1.-t)*(.54+.75*c);
		light=vec4(3.26,.205+(1.-t)*.73,.024,power*.56);
	}else if(kind==4){
		t=fract(time*(.34+.1*b)+a);
		origin=vec3(t*.5+sin(7.*t+i)*.15*t,t*2.7,c*.23*t);
		dim=vec3((.1+.44*t)*(.44+.6*b));
		light=vec4(.76,.76,.76,.118*(1.-t)*power);
	}else if(kind==6){
		t=fract(time*(1.3+b*.47)+a);
		float side=c>.5?1.:-1.;
		origin=vec3(side*(.15+.78*b+t*.91),t*(1.-t)*(2.08+3.23*c+side*.66),a*.84-.43-t*.63);
		dim=vec3(.049,.086,.049)*(.65+.88*b)*(1.-t*.71);
		light=vec4(.8,.96,1.,power*(1.-t*t));
	}else if(kind==9){
		t=fract(time*.67+c);
		origin=vec3((a-.5)*.1+(b>.5?1.:-1.)*(.09+.37*t),.072+.035*a,.21-t*1.4);
		dim=vec3(.039,.032,.136)*(.49+.85*a);
		light=vec4(.64,.83,1.,.51*(1.-t));
	}else if(kind==8){
		t=fract(time*(.31+.12*b)+c);
		float theta=TAU*a+t*.43;
		vec2 f=vec2(cos(theta),sin(theta))*(.36+b*3.13);
		origin=vec3(f.x,.06+t*.85,f.y);
		dim=vec3(1.,.51,1.)*(.46+.74*b)*sin(PI*t);
		light=vec4(.18,.42,.056,.108*power);
	}else if(kind==10){
		t=fract(time*(.21+.12*a)+c);
		float theta=TAU*a+.73*t+.07*time;
		vec2 f=vec2(cos(theta),sin(theta))*(.36+b*3.86);
		origin=vec3(f.x,.14+t*1.13,f.y);
		dim=vec3(1.,.51,1.)*(.46+.76*b)*sin(PI*t);
		light=vec4(.45,.64,.78,.073*power);
	}else if(kind==11){
		t=fract((time-1.6)*(.56+c*.23)+a);
		float theta=TAU*a;
		float range=(.15+b*4.82)*t;
		origin=vec3(cos(theta)*range,1.+t*(1.-t)*(9.+c*17.),sin(theta)*range);
		dim=vec3(.066,.14,.07)*(.47+b);
		light=vec4(3.2,.19+.95*(1.-t),.05,power*smoothstep(1.59,1.98,time)*(1.-smoothstep(.76,.97,t)));
	}else if(kind==13){
		t=fract(time*.97+c);
		float theta=a*TAU+time*5.1;
		float d=.45+1.79*t+b*.61;
		origin=vec3(cos(theta)*d,.15+3.47*t*t,sin(theta)*d);
		dim=vec3(.33,.145,.32)*(.64+.92*b)*sin(PI*t);
		light=vec4(.61,.71,.67,.26*power);
		if(i>110.){
			dim=vec3(.094,.047,.06)*(.39+.53*b);
			light=vec4(.89,.71,.47,power*.94*sin(PI*t));
		}
	}else if(kind==7){
		t=fract(time*(1.74+.92*a)+c);
		origin=vec3((b-.5)*t*.55,t*3.4,(a-.5)*t*.49);
		dim=vec3(.053,.21,.057)*(.37+b)*(1.-t*.81);
		light=vec4(2.42,.19+.398*a,.018,power*(1.-t*t)*.78);
	}else{
		t=fract(time*(.51+.56*c)+a);
		// Fine glowing dust that wanders up and cools, never thinner than a pixel.
		float reach=(1.+1.1*t);
		origin=vec3((b-.5)*.24*reach+.07*sin(t*8.3+i)*t+t*.18,.07+t*(.70+.62*a),(c-.5)*.24*reach+.06*cos(t*7.1+i*2.)*t);
		float size=max(.001,length(MODEL_MATRIX[1].xyz));
		float far=length(CAMERA_POSITION_WORLD-MODEL_MATRIX[3].xyz);
		dim=max(vec3(.0085,.0165,.0085)*(.55+.9*b),vec3(far*.00085/size));
		light=vec4(mix(vec3(3.9,1.75,.48),vec3(2.5,.34,.05),t),power*(1.-t*t)*smoothstep(.0,.08,t));
	}
	VERTEX=VERTEX*dim+origin;
}
void fragment(){
	ALBEDO=light.rgb;
	float edge=pow(clamp(abs(dot(normalize(NORMAL),VIEW)),.001,1.),2.);
	float fade=smoothstep(.7,2.7,length(VERTEX));
#ifdef FINE_RAIN
	fade=smoothstep(3.4,9.,length(VERTEX));
#endif
	// Near the glass and over sharp ground a snowflake is a hard white disc.
	if(kind==1)fade=smoothstep(4.,9.,length(VERTEX));
	float shell=kind==3||kind==5||kind==7||kind==11?smoothstep(.0,.43,edge):1.;
	ALPHA=light.a*fade*shell*(kind==4||kind==8||kind==10||kind==12||kind==13?edge:1.);
}
