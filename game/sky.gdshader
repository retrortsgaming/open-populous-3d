shader_type sky;
// Build 45 passages: SKY_SCRIPT = colour script, SKY_FORM = shaped clouds
// in a half resolution pass, SKY_WET = overcast hides the stars,
// SKY_NIGHT = calmer space around the planet. Without them this is 44.
#ifdef SKY_FORM
render_mode use_half_res_pass;
#endif
global uniform float tide_radius;
uniform vec3 origin;
// Story scenes: the place whose clouds are drawn while the lens is on its way.
uniform vec3 anchor=vec3(0.);
uniform vec3 disc;
// Maps of a match: how much of the sun or moon is up (orb), and how far it is the moon.
uniform float orb=1.;
uniform float moonlit=0.;
uniform vec4 climate;
uniform float dusk;
uniform float eruption;
// Shared maps: the smoke of a burning mountain over the whole land.
uniform float smoke=0.;
// A golden evening on some maps of a match, 0 everywhere else.
uniform float gilt=0.;
uniform float hours;
global uniform vec4 bounce;
uniform sampler2D currents : repeat_enable,filter_linear_mipmap;
uniform sampler3D cumulus : repeat_enable,filter_linear;
uniform vec3 tone_zenith;
uniform vec3 tone_mid;
uniform vec3 tone_horizon;
uniform vec3 tone_away;
uniform vec3 tone_cloud;
uniform vec3 tone_belly;
uniform vec3 tone_key;

vec4 pattern(vec2 uv) {return textureLod(currents,uv,0.);}
vec3 seeds(vec2 p) {
	vec3 z=fract(p.xyx*vec3(.1031,.1030,.0973));
	z+=dot(z,z.yzx+33.33);
	return fract((z.xxy+z.yxx)*z.zyx);
}
vec3 sparkle(vec2 p,float cut) {
	vec2 cell=floor(p);
	vec3 r=seeds(cell);
	vec2 gap=fract(p)-(.16+.68*r.xy);
	float r2=dot(gap,gap);
	float energy=smoothstep(cut,1.,r.z);
	float weight=exp(-r2*(128.-74.*energy));
	float glow=.057*exp(-r2*13.);
	return (weight+.85*glow)*energy*mix(vec3(.48,.82,1.42),vec3(1.38,1.02,.64),r.x*r.x);
}
// Triaxial stars avoid a seam and preserve small round points above both poles.
vec3 stars(vec3 v) {
	vec3 wt=abs(v);
	wt*=wt;wt*=wt;
	wt/=dot(wt,vec3(1.));
	vec3 first=sparkle(v.xy*194.+1.2,.988)*wt.z+sparkle(v.yz*194.+31.5,.988)*wt.x+sparkle(v.zx*194.+2.,.988)*wt.y;
	vec3 tiny=.349*(sparkle(v.xy*349.+.34,.943)*wt.z+sparkle(v.yz*349.+.53,.943)*wt.x+sparkle(v.zx*349.+.71,.943)*wt.y);
	return first+tiny;
}
// Build 45: every deep-space object is one of its kind, and drawn
// flat towards the lens. plate() measures on the picture plane, so nothing is
// pulled long at the edge of the picture. From out here the lens looks at the
// middle of the world, which is all it has to know.
vec3 lens_axis() {return -origin/max(.001,length(origin));}
vec2 plate(vec3 v,vec3 centre,out vec3 right,out vec3 top) {
	vec3 axis=lens_axis();
	float a=dot(v,axis);
	float b=dot(centre,axis);
	right=vec3(1.,0.,0.);
	top=vec3(0.,1.,0.);
	if(a<.25||b<.25)return vec2(99.);
	right=cross(centre,vec3(0.,1.,0.));
	right=normalize(right-axis*dot(right,axis));
	top=cross(right,axis);
	vec3 gap=v/a-centre/b;
	return vec2(dot(gap,right),dot(gap,top));
}
vec2 turned(vec2 q,float angle) {
	float c=cos(angle);
	float s=sin(angle);
	return vec2(c*q.x+s*q.y,c*q.y-s*q.x);
}
float square(float x) {return x*x;}
// The great spiral: tilted like a plate on a table, never like a needle.
// Two main arms and their branches, dust on their inner side, rose knots of
// young stars along them and a warm round heart.
vec3 great_spiral(vec2 p) {
	vec2 q=turned(p,.46);
	vec2 bulge=q*vec2(1.,1.28);
	q.y/=.64;
	float r=length(q);
	if(r>1.3)return vec3(0.);
	vec4 wide=pattern(q*.31+vec2(.13,.42));
	vec4 mid=pattern(q*.83+vec2(.61,.07));
	vec4 fine=pattern(q*2.3+vec2(.27,.71));
	float wind=atan(q.y,q.x+1e-5)+2.55*log(.09+r);
	float ragged=1.5*(wide.r-.5)+1.1*(mid.b-.5);
	float phase=2.*wind+ragged;
	float arm=pow(.5+.5*cos(phase),1.7);
	float branch=pow(.5+.5*cos(2.*phase+2.2+2.*(mid.r-.5)),2.6)*smoothstep(.34,.72,r);
	float lane=pow(.5+.5*cos(phase-1.05+.9*(fine.r-.5)),5.);
	float disc0=exp(-2.55*r)*(1.-smoothstep(.70,1.22,r+.30*(wide.b-.5)));
	float grainy=.42+.72*mid.b+.55*fine.b;
	float light=disc0*(.16+1.55*arm+.52*branch)*grainy;
	light*=1.-.72*lane*smoothstep(.07,.24,r);
	light*=1.-.42*smoothstep(.54,.78,fine.a)*smoothstep(.12,.4,r);
	vec3 tint=mix(vec3(1.,.74,.44),vec3(.40,.58,1.),smoothstep(.08,.52,r+.16*(wide.g-.5)));
	vec3 col=tint*light*.98;
	float knots=square(smoothstep(.50,.94,fine.r*.60+mid.a*.48))*arm*arm*smoothstep(.16,.30,r)*(1.-smoothstep(.78,1.02,r));
	col+=vec3(1.,.27,.45)*knots*disc0*3.6;
	col+=sparkle(q*27.,.80)*arm*disc0*.85;
	float h=dot(bulge,bulge);
	col+=vec3(1.,.80,.52)*(.95*exp(-h*150.)+.44*exp(-h*30.))+vec3(1.,.60,.30)*.13*exp(-h*9.);
	return col;
}
// Far on the other side: seen from straight above, small and blue, a short bar
// of old stars and two loose arms that nearly close to a ring.
vec3 barred_ring(vec2 p) {
	vec2 q=turned(p,-.7);
	float r=length(q*vec2(1.,1.1));
	if(r>1.2)return vec3(0.);
	vec4 mid=pattern(q*.71+vec2(.44,.18));
	vec4 fine=pattern(q*1.9+vec2(.09,.33));
	float bar=exp(-q.x*q.x*9.-q.y*q.y*95.);
	float ring=exp(-square((r-.56-.07*(mid.r-.5))*8.5));
	float open=.5+.5*cos(atan(q.y,q.x+1e-5)-5.4*r+.6);
	float outer=pow(open,2.)*exp(-square((r-.78)*4.6))*.42;
	float light=(ring*(.45+.55*open)+outer)*(.30+.80*fine.b+.6*mid.a);
	vec3 col=mix(vec3(.30,.62,.95),vec3(.62,.50,1.),mid.g)*light*.60;
	col+=vec3(.95,.24,.55)*smoothstep(.62,.80,fine.r)*ring*.34;
	col+=vec3(1.,.72,.42)*(.42*bar+.55*exp(-r*r*120.)+.10*exp(-r*r*8.));
	return col*(1.-smoothstep(.9,1.2,r));
}
// A cloud of rose and teal gas with dark folds and a few new stars inside.
vec3 soft_nebula(vec2 p) {
	float far=length(p*vec2(.86,1.));
	if(far>1.5)return vec3(0.);
	vec4 slow=pattern(p*.085+vec2(.37,.58));
	vec4 body=pattern(p*.19+vec2(.12,.83));
	vec4 fold=pattern(turned(p,.8)*.37+vec2(.55,.21));
	vec4 silk=pattern(turned(p,2.1)*.81+vec2(.81,.47));
	float mass=.50*body.b+.31*fold.b+.19*silk.b;
	float shape=1.-smoothstep(.16,1.34,far+.62*(slow.b-.5)+.62*(body.r-.5)+.20*(fold.r-.5));
	float gas=shape*shape*smoothstep(.24,.78,mass);
	float rift=smoothstep(.47,.70,.55*fold.r+.27*silk.a+.18*body.a)*smoothstep(.1,.5,far+.3*slow.r);
	float side=smoothstep(-.62,.66,p.x+.7*p.y+1.1*(slow.g-.5));
	vec3 tint=mix(vec3(.95,.20,.42),vec3(.10,.58,.72),side);
	tint=mix(tint,vec3(1.,.62,.34),.72*exp(-dot(p,p)*4.2));
	vec3 col=tint*gas*(1.-.62*rift)*.60;
	col+=mix(vec3(1.,.55,.62),vec3(.55,.92,1.),side)*pow(gas,2.2)*.34*(.6+.8*silk.b);
	col+=sparkle(p*8.5+3.7,.90)*shape*1.05;
	return col;
}
// A round old galaxy, very far: no arms, only its glow.
vec3 round_galaxy(vec2 p) {
	vec2 q=turned(p,.5)*vec2(1.,1.13);
	float r=length(q);
	if(r>1.4)return vec3(0.);
	float glow=.85*exp(-r*11.)+.26*exp(-r*4.4);
	return mix(vec3(1.,.86,.66),vec3(1.,.66,.40),smoothstep(.0,.5,r))*glow*(1.-smoothstep(.7,1.4,r));
}
// A ball of old stars, thick in the middle and single at the rim.
vec3 star_ball(vec2 p) {
	float r=length(p);
	if(r>1.3)return vec3(0.);
	float fall=exp(-r*r*3.4)*(1.-smoothstep(.95,1.3,r));
	vec3 many=sparkle(p*15.+.7,mix(.05,.86,smoothstep(.0,.9,r)))+.62*sparkle(turned(p,.7)*25.+5.3,mix(.0,.72,smoothstep(.0,.8,r)));
	return many*(.42+1.7*fall)*(1.-smoothstep(.75,1.3,r))+vec3(1.,.80,.56)*(.17*exp(-r*r*9.)+.10*exp(-r*r*42.));
}
// The breath of one dying star: a small teal bubble with a copper hem.
vec3 star_bubble(vec2 p) {
	vec2 q=turned(p,.9)*vec2(1.,1.2);
	float r=length(q);
	if(r>1.6)return vec3(0.);
	vec4 silk=pattern(q*.45+vec2(.3,.66));
	float edge=r+.16*(silk.r-.5);
	vec3 col=vec3(.12,.62,.60)*exp(-square((edge-.55)*4.2))*.42;
	col+=vec3(.95,.34,.16)*exp(-square((edge-.78)*6.5))*.34*(.5+silk.b);
	col+=vec3(.10,.26,.42)*exp(-r*r*3.)*.34;
	col+=vec3(.85,.95,1.)*exp(-r*r*620.)*.9;
	return col;
}
float bowl(vec2 p,vec2 light,float wobble) {
	float r=length(p)+wobble;
	if(r>1.41)return 0.;
	float side=dot(p,light);
	float lip=1.-smoothstep(.0,.245,abs(r-1.));
	float floor0=1.-smoothstep(.57,1.01,r);
	return .161*lip-.145*floor0-.58*side*floor0+.28*side*lip;
}
vec3 globe_colour(vec2 uv,vec3 daylight,int body) {
	float r2=dot(uv,uv);
	float limb=sqrt(max(0.,1.-r2));
	vec3 n=vec3(uv,limb);
	float key=dot(n,daylight);
	vec2 rock=uv+vec2(limb*.26,limb*.39);
	vec4 atlas=pattern(rock*.18);
	vec4 eddies=pattern(rock*.62);
	vec3 paint;
	if(body==0) {
		float mare=smoothstep(.35,.68,atlas.b+.19*eddies.r);
		float pits=pattern(rock*.83).a;
		float drift=.146*(eddies.b-.5);
		float crater=bowl((uv-vec2(-.359,.333))/.198,daylight.xy,drift);
		crater+=bowl((uv-vec2(-.208,-.562))/.133,daylight.xy,drift);
		crater+=bowl((uv-vec2(.416,.414))/.289,daylight.xy,drift);
		crater+=bowl((uv-vec2(-.612,-.167))/.093,daylight.xy,drift);
		crater+=bowl((uv-vec2(-.548,-.317))/.056,daylight.xy,drift);
		crater+=bowl((uv-vec2(.181,-.034))/.097,daylight.xy,drift);
		paint=mix(vec3(.24,.24,.29),vec3(.65,.627,.547),mare);
		paint*=.64+.30*atlas.r+.27*eddies.b+.16*pits+crater;
	} else if(body==3) {
		float ridge=abs(uv.y+.31*uv.x-.08+.66*(atlas.r-.5)+.182*(eddies.a-.5));
		float dust=smoothstep(.15,.691,atlas.b+.26*(eddies.r-.58));
		paint=mix(vec3(.183,.042,.016),vec3(.624,.272,.114),dust);
		paint*=.62+.36*smoothstep(.004,.108,ridge);
		paint=mix(paint,vec3(.728,.564,.492),smoothstep(.651,.927,abs(uv.y)+.24*(atlas.r-.5)));
	} else {
		paint=mix(vec3(.033,.13,.284),vec3(.29,.64,.78),smoothstep(.31,.59,atlas.b+.26*(eddies.r-.58)));
	}
	float limb_light=pow(max(0.,1.-limb),2.)*smoothstep(-.05,.72,key);
	return paint*(.047+1.37*max(0.,key))+.17*vec3(.53,.71,1.)*limb_light;
}
// Where the light of the far sun comes from, measured on the plate of a planet.
// It stands a little in front of them, so each shows a broad day side.
const vec3 FAR_SUN=vec3(.282272,.447281,-.848683);
vec3 sun_on(vec3 centre,vec3 right,vec3 top,float front) {
	vec3 way=FAR_SUN-centre*dot(FAR_SUN,centre);
	vec2 flat0=vec2(dot(way,right),dot(way,top));
	return normalize(vec3(flat0/max(.001,length(flat0)),front));
}
vec3 far_sun(vec3 v,vec3 skybody) {
	vec3 right;
	vec3 top;
	vec2 delta=plate(v,FAR_SUN,right,top);
	float r=length(delta);
	if(r>.48)return skybody;
	float rays=.71+.091*sin(atan(delta.y,delta.x+.00001)*11.+.8);
	vec3 light=vec3(1.59,.66,.17)*(exp(-r*24.)*.57+exp(-r*62.)*1.52)*rays;
	light+=vec3(.64,.22,.07)*exp(-r*10.)*.24;
	light+=vec3(8.,5.9,3.8)*(1.-smoothstep(.0175,.0195,r));
	return skybody+light*(1.-smoothstep(.36,.48,r));
}
// How thick the rings are at a distance from the middle of their planet. Four
// belts of their own brightness, the wide dark gap between the two great ones,
// a hairline near the outer hem. aa is the width of a pixel in the same measure.
float belts(float r,float aa) {
	float lo=aa+.012;
	float c0=smoothstep(1.22-lo,1.24+lo,r)*(1.-smoothstep(1.50-lo,1.52+lo,r))*.27;
	float b0=smoothstep(1.52-lo,1.54+lo,r)*(1.-smoothstep(1.93-lo,1.945+lo,r))*.93;
	float a0=smoothstep(2.045-lo,2.06+lo,r)*(1.-smoothstep(2.31-lo,2.33+lo,r))*.66;
	a0*=1.-.75*(1.-smoothstep(.006,.016+aa,abs(r-2.235)))*(1.-smoothstep(.02,.06,aa));
	float f0=.16*(1.-smoothstep(.008,.02+aa,abs(r-2.42)))*(1.-smoothstep(.03,.09,aa));
	float grooves=pattern(vec2(r*1.9,.37)).b*.62+pattern(vec2(r*5.3,.81)).r*.38;
	return (c0+b0+a0)*mix(1.,.55+.85*grooves,1.-smoothstep(.03,.12,aa))+f0;
}
vec3 ringed_planet(vec2 uv,vec3 sun0,float px,vec3 behind) {
	float r2=dot(uv,uv);
	if(r2>6.8)return behind;
	// The axis leans to the right and towards us: rings like a wide open brim.
	const vec3 pole=vec3(.3936,.8433,.3660);
	float r=sqrt(r2);
	float limb=sqrt(max(0.,1.-r2));
	vec3 out0=behind;
	// The ball.
	float cover=1.-smoothstep(1.-px,1.+px,r);
	if(cover>0.) {
		vec3 n=vec3(uv/max(1.,r),limb);
		float lat=dot(n,pole);
		vec3 side=normalize(cross(pole,vec3(0.,0.,1.)));
		vec2 face=vec2(dot(n,side),dot(n,cross(side,pole)));
		vec4 eddy=pattern(vec2(atan(face.x,face.y+1e-5)*.16,lat*.9));
		float y=lat+.022*(eddy.r-.5)*(1.-abs(lat));
		float broad=pattern(vec2(.21,y*.29+.13)).b;
		float narrow=pattern(vec2(.63,y*1.15+.4)).r;
		float hair=pattern(vec2(.11,y*3.1)).b;
		float tone=smoothstep(.36,.62,.56*broad+.30*narrow+.14*hair);
		vec3 paint=mix(vec3(.60,.35,.14),vec3(.95,.78,.49),tone);
		paint=mix(paint,vec3(1.,.90,.70),.42*exp(-square((y-.08)*7.5)));
		paint=mix(paint,vec3(.50,.40,.27),.62*smoothstep(.62,.98,abs(y)));
		paint*=.93+.14*eddy.b;
		float key=dot(n,sun0);
		// Air on the edge of day: it goes over softly and turns warm there.
		float day=smoothstep(-.20,.62,key);
		vec3 light=mix(vec3(.62,.30,.16),vec3(1.10,1.05,.98),smoothstep(-.05,.45,key))*day;
		// The shadow of the rings lies across the ball in the same belts.
		float lift=dot(sun0,pole);
		float walk=-dot(n,pole)/(abs(lift)>.02?lift:.02);
		if(walk>0.) {
			float hit=length(n+sun0*walk);
			light*=1.-.70*min(1.,1.15*belts(hit,.05));
		}
		vec3 ball=paint*(light*(.44+.56*pow(limb,.55))*.74+vec3(.012,.014,.026));
		ball+=vec3(.40,.34,.25)*pow(1.-limb,4.)*day*.30;
		out0=mix(out0,ball,cover);
	}
	// The rings: one flat sheet, in front of the ball below and behind it above.
	float z=-dot(uv,pole.xy)/pole.z;
	vec3 at=vec3(uv,z);
	float ring=length(at);
	if(ring>1.15&&ring<2.6) {
		vec2 slope=(uv-pole.xy*(z/pole.z))/ring;
		float aa=px*length(slope);
		float thick=belts(ring,aa);
		float front=z>0.?1.:1.-cover;
		// The ball throws its shadow on the sheet behind it.
		float along=dot(at,sun0);
		float off=length(at-sun0*along);
		float dark=along<0.?1.-smoothstep(.95,1.06,off):0.;
		vec3 ice=mix(vec3(.74,.60,.42),vec3(.98,.89,.72),smoothstep(1.45,1.80,ring)*(1.-.45*smoothstep(1.98,2.10,ring)));
		out0=mix(out0,ice*.66*(1.-.93*dark),min(1.,thick)*front);
	}
	return out0;
}
vec3 satellites(vec3 v,float pixel,vec3 skybody) {
	vec3 right;
	vec3 top;
	const vec3 moon=vec3(0.9317,0.3488,-0.1019);
	if(dot(v,moon)>.992) {
		const float size=.048;
		vec2 uv=plate(v,moon,right,top)/size;
		float radius=length(uv);
		if(radius<1.05)skybody=mix(skybody,globe_colour(uv,sun_on(moon,right,top,.42),0),1.-smoothstep(1.-pixel/size,1.+pixel/size,radius));
	}
	const vec3 blue=vec3(0.4139,0.2886,-0.8634);
	if(dot(v,blue)>.999) {
		const float size=.0135;
		vec2 uv=plate(v,blue,right,top)/size;
		float radius=length(uv);
		if(radius<1.1)skybody=mix(skybody,globe_colour(uv,sun_on(blue,right,top,.42),2),1.-smoothstep(1.-pixel/size,1.+pixel/size,radius));
	}
	const vec3 ringed=vec3(0.9071,0.1956,-0.3728);
	if(dot(v,ringed)>.988) {
		const float size=.0325;
		skybody=ringed_planet(plate(v,ringed,right,top)/size,sun_on(ringed,right,top,.55),1.2*pixel/size,skybody);
	}
	return skybody;
}
// Additional world-fixed objects become visible when the camera travels
// around the globe. Each is evaluated in a narrow cone, with its own
// tangent frame and sunlight projected onto that frame.
vec3 far_world(vec3 v,vec3 object,float size,int kind,vec3 background) {
	if(dot(v,object)<.996)return background;
	vec3 right0;
	vec3 north0;
	vec2 uv=plate(v,object,right0,north0)/size;
	float r=length(uv);
	if(r>1.26)return background;
	vec3 lamp=sun_on(object,right0,north0,-dot(FAR_SUN,object)+.25);
	vec3 pigment=globe_colour(uv,lamp,kind);
	float rim=clamp(dot(uv,lamp.xy)+.16,0.,1.);
	vec3 halo=(kind==3?vec3(.201,.071,.036):vec3(.062,.177,.394));
	float soft=1.-smoothstep(.0,.11,abs(r-1.));
	return mix(background,pigment,1.-smoothstep(.966,1.034,r))+halo*rim*soft;
}
vec3 space(vec3 v,vec3 starlight,float pixel) {
	vec3 base=vec3(.0018,.004,.013)+starlight;
	// Two dust lanes drift gently around a world-fixed ecliptic.
	vec2 dust_uv=vec2(v.x*.49+v.z*.74,v.y*.72-v.z*.24);
	vec4 cloud=pattern(dust_uv);
	vec4 grain=pattern(dust_uv*4.6);
	float lane=dot(v,vec3(.215,.78,.589))+.096*(cloud.b-.5);
	float fog=exp(-abs(lane)*8.2);
	float vein=exp(-abs(lane+.062-.083*cloud.r)*57.);
	vec3 material=mix(vec3(.058,.071,.213),vec3(.235,.103,.071),smoothstep(.25,.78,cloud.g));
#ifdef SKY_NIGHT
	material*=.42;
#endif
	base+=material*pow(max(.0,.48*cloud.b+.34*grain.b+.27*grain.a),2.)*fog*(1.-.73*vein);
	base+=vec3(.76,.88,1.)*fog*min(starlight,vec3(.45));
	// A fixed distant sky. Camera panning moves each object across the window.
	// One of each kind, well apart, and beside the panel when a mission begins.
	vec3 right;
	vec3 top;
	if(dot(v,vec3(0.7946,0.6016,-0.0812))>.9755)base+=great_spiral(plate(v,vec3(0.7946,0.6016,-0.0812),right,top)/.1550)*.80;
	if(dot(v,vec3(0.3598,0.7132,-0.6016))>.9657)base+=soft_nebula(plate(v,vec3(0.3598,0.7132,-0.6016),right,top)/.1250)*.70;
	if(dot(v,vec3(0.6656,0.1752,-0.7254))>.9980)base+=round_galaxy(plate(v,vec3(0.6656,0.1752,-0.7254),right,top)/.0400)*.75;
	if(dot(v,vec3(-0.0543,0.4544,-0.8892))>.9960)base+=star_ball(plate(v,vec3(-0.0543,0.4544,-0.8892),right,top)/.0620)*.80;
	if(dot(v,vec3(-0.1322,0.8065,0.5763))>.9979)base+=star_bubble(plate(v,vec3(-0.1322,0.8065,0.5763),right,top)/.0360)*.58;
	if(dot(v,vec3(-0.7505,0.3502,0.5604))>.9935)base+=barred_ring(plate(v,vec3(-0.7505,0.3502,0.5604),right,top)/.0850)*.70;
	base=far_sun(v,base);
	base=satellites(v,pixel,base);
	base=far_world(v,vec3(-.789904,.327623,-.518377),.041,3,base);
	base=far_world(v,vec3(-.412818,-.102723,.905003),.028,2,base);
	base=far_world(v,vec3(.748410,-.375976,.546374),.023,3,base);
	base=far_world(v,vec3(-.867240,-.377063,-.325143),.015,2,base);
	return base;
}

// The volume contains high-sun optical depth. Two short samples towards
// the moving sun restore local self-shadow, especially at first light.
// Never wrap a probe leaving the top back underneath a cloud.
float cloud_shadow(vec3 p) {
	p.z=min(p.z,.998);
	return textureLod(cumulus,p,.0).r;
}

#ifdef SKY_FORM
// four banks round the world instead of three, and wider open sky.
const float BANKS=1.3333333;
#endif
// The same view as from the anchor: turned the shortest way, so that a lens that
// passes over a pole of the world does not spin the clouds round.
vec3 anchored(vec3 v,vec3 up){
	vec3 both=up+anchor;
	return v-both*(dot(both,v)/max(.01,1.+dot(up,anchor)))+2.*anchor*dot(up,v);
}
// Follow the curved cloud layer from the observer's apparent horizon.
vec4 traverse(vec3 direction,vec3 up,float elevation,float solar) {
	vec3 sun=disc;
	if(dot(anchor,anchor)>.5){
		sun=anchored(disc,up);
		direction=anchored(direction,up);
		up=anchor;
	}
	vec3 east=normalize(vec3(up.z,.0,-up.x)+vec3(.0001));
	vec3 north=cross(up,east);
	vec2 ground=vec2(dot(direction,east),dot(direction,north));
	vec2 horizon=ground*inversesqrt(max(.009,dot(ground,ground)));
	float e=clamp(elevation,.0,1.);
	float tangent=sqrt(max(0.,1.-e*e));
	float sphere=49.;
	float b=sphere*e;
	float base=3.12;
#ifdef SKY_FORM
	// A thinner layer: wide clouds on a flat floor, and finer steps through them.
	float top=5.2;
#else
	float top=6.28;
#endif
	float a=sqrt(b*b+base*(2.*sphere+base))-b;
	float z=sqrt(b*b+top*(2.*sphere+top))-b;
	vec2 long_lat=vec2(atan(up.x,up.z+.000001)*.47746483,asin(clamp(up.y,-1.,1.))*.47746483);
	vec2 wind=vec2(-.00186,-.00094)*hours;
	vec2 source=long_lat+wind+vec2(.286,.148);
	vec2 dir=horizon*(tangent/21.4);
	// Interpolate the exact two sphere intersections with their endpoint
	// slopes. Error stays below 0.001 volume texel across the horizon.
	float span=z-a;
	float scale=span/(top-base);
	float m0=scale*(a+b)/(sphere+base);
	float m1=scale*(z+b)/(sphere+top);
	// A grazing ray crosses over twice as many voxels as an overhead
	// ray. Keep the march spacing continuous in world coordinates.
#ifdef SKY_FORM
	float taps=clamp(10.*span,24.,48.);
#else
	float taps=clamp(5.64*span,18.,44.);
#endif
	float tau=1.;
	float key=0.;
	float altitude=0.;
	float warm=0.;
	vec3 face=vec3(.0);
	float mass=.0;
	// Longitude loses its footprint looking at either world pole. Blend
	// to a tangent patch before a cloud can pinch into radial streaks.
	vec2 azimuth=vec2(atan(direction.x,direction.z+.000001),asin(clamp(direction.y,-1.,1.)))/TAU;
	float cap=smoothstep(.736,.966,abs(direction.y));
	vec2 polar=direction.xz/TAU+vec2(.197,.635);
	vec4 small=vec4(.0);
	vec4 eddy=vec4(.0);
	if(cap<1.){
		small=textureLod(currents,azimuth*24.+wind*2.,1.02+.71*cap);
		eddy=pattern(azimuth*5.+wind);
	}
	if(cap>.0){
		small=mix(small,textureLod(currents,polar*24.+wind*2.,1.02),cap);
		eddy=mix(eddy,pattern(polar*5.+wind),cap);
	}
	float billow=(.54*small.a+.31*small.b+.45*eddy.a-.62);
	// Keep the chart periodic at the date line. Vary growth across banks
	// at a broader scale than the fine erosion of their sunlit contours.
	vec4 weather=textureLod(currents,(source+dir*(a+z)*.5)*.66666667,2.4);
	float cell=smoothstep(.16,.81,weather.b+.23*(weather.r-.5));
	float thinning=.115+.099*(1.-climate.w)+.152*billow+.085*(.5-cell);
#ifdef SKY_FORM
	// Whole districts stay blue in fair weather.
	thinning+=(1.-climate.w)*(.14+.52*(1.-smoothstep(.38,.58,weather.b+.23*(weather.r-.5))));
#endif
	float threshold=max(.001,thinning-.105);
	float squash=.53-.62*cell+.12*climate.w;
	// Thin patches become wisps. Denser banks retain their tall crowns.
	float extinction=(1.74+.61*cell+.63*climate.w);
	// Narrow the interval continuously around the 48-slice field in clear weather.
	float empty_cap=smoothstep(.118,.152,thinning);
	float first=.050*empty_cap;
	float pitch=(1.-.093*empty_cap)/taps;
	float step_size=span*pitch;
	vec2 front=source+dir*(a+span*first);
	vec2 jump=dir*step_size;
#ifdef SKY_FORM
	// No offset at all: a texture's contours drew wood grain on every shaded
	// face, and a pixel dither left a hatch along the rims.
	float jitter=.5;
#else
	float jitter=clamp(.5+.81*(small.r-.5)+.28*(eddy.b-.5),.001,.999);
#endif
#ifdef SKY_FORM
	// Half the bend: more of it folds a wide bank over itself in a hook.
	front+=vec2(.0085,.0105)*(eddy.rg-.5)+.0017*(small.ab-.5);
	front+=vec2(.021,.0175)*(weather.rg-.5);
#else
	front+=vec2(.017,.021)*(eddy.rg-.5)+.0034*(small.ab-.5);
	front+=vec2(.042,.035)*(weather.rg-.5);
#endif
	vec2 shear=vec2(.014,.007)*sin(.034*hours)+vec2(.036,.012)*climate.w;
	for(int j=0;j<48;j++){
		// A partial last cell keeps optical depth continuous when the
		// projected ray length passes an integer number of steps.
		if(float(j)>=taps)break;
		float width=min(1.,taps-float(j));
		float index=float(j)+jitter*width;
		float t=first+index*pitch;
		float ht=t+((m0-1.)+(2.-m0-m1)*t)*t*(1.-t);
		ht+=squash*ht*(1.-ht);
		vec2 uv=front+index*jump+shear*ht;
#ifdef SKY_FORM
		uv*=BANKS;
#endif
		vec2 voxel=textureLod(cumulus,vec3(uv,ht),.0).rg;
		if(voxel.r<=threshold)continue;
		float d=smoothstep(threshold,.924,voxel.r);
		float alpha=1.-exp(-d*step_size*width*extinction);
		float contribution=tau*alpha;
		key+=contribution*voxel.g;
		altitude+=contribution*ht;
		warm+=contribution*smoothstep(.58,.98,voxel.g);
		// Track the visible face, discounting the far side of the bank.
		float weight=contribution*tau;
		face+=vec3(uv,ht)*weight;
		mass+=weight;
		tau*=1.-alpha;
		if(tau<.016)break;
	}
	float cover=1.-tau;
	if(cover<.0001)return vec4(.0);
	face/=mass;
	vec2 toward=vec2(dot(sun,east),dot(sun,north));
	float rise=clamp(dot(up,sun)+.32*dot(toward,horizon),.084,1.);
	vec3 beam=vec3(toward/21.4,rise/(top-base));
#ifdef SKY_FORM
	beam.xy*=BANKS;
#endif
	float occlusion=.61*cloud_shadow(face+.46*beam)+.39*cloud_shadow(face+1.18*beam);
	float reach=1.-occlusion;
	float wet=max(climate.z*.36,climate.w);
	float day=1.-climate.x;
	float forward=.14/(.14+solar*solar);
	// A cool diffuse underside, neutral body and warm edge keep the
	// silhouette legible against pale haze and against the deep upper sky.
	vec3 floor_light=mix(vec3(.041,.085,.179),vec3(.158,.157,.177),climate.y);
	vec3 sun_light=vec3(1.09,1.085,1.025);
	floor_light=mix(floor_light,vec3(.011,.028,.058),wet);
	sun_light=mix(sun_light,vec3(.218,.293,.386),wet);
	floor_light=mix(floor_light,vec3(.083,.041,.119),dusk);
	sun_light=mix(sun_light,vec3(.872,.263,.14),dusk);
	floor_light=mix(floor_light,vec3(.170,.112,.066),gilt);
	sun_light=mix(sun_light,vec3(1.12,.80,.43),gilt);
	floor_light=mix(floor_light,vec3(.002,.006,.02),climate.x);
	sun_light=mix(sun_light,vec3(.036,.061,.118),climate.x);
	floor_light=mix(floor_light,vec3(.083,.022,.024),eruption);
	sun_light=mix(sun_light,vec3(.883,.176,.041),eruption);
	floor_light=mix(floor_light,vec3(.030,.025,.027)*mix(.25,1.,day),smoke);
	sun_light=mix(sun_light,vec3(.300,.215,.170)*mix(.25,1.,day),smoke);

#if defined(SKY_FORM) && defined(SKY_SCRIPT)
	// The colour script lights the clouds: fill below, key above.
	floor_light=tone_belly*.62;
	sun_light=tone_cloud*1.05;
#endif
#ifdef SKY_FORM
	float body=(.66+.56*reach)*key+.155*altitude+.073*reach*cover;
#else
	float body=(.91+.26*reach)*key+.155*altitude+.073*reach*cover;
#endif
	body*=1.+.21*billow+.16*(cell-.5);
	vec3 light=floor_light*cover+sun_light*body;
	// Forward scattering peaks in the thinner fringes, falling off
	// toward the transparent edge and inside dense cloud.
	float lip=cover*tau*4.;
	float rim=mix(.071+.327*forward,.085+.43*forward,wet)*lip*(.36+.64*reach);
	rim+=warm*(.158+.27*reach+.32*forward);
	vec3 edge=mix(vec3(1.18,1.054,.842),vec3(1.42,.596,.219),dusk);
	edge=mix(edge,vec3(.278,.438,.554),wet);
	edge=mix(edge,vec3(1.42,.451,.114),eruption);
	edge=mix(edge,vec3(1.10,.500,.210),smoke);
#if defined(SKY_FORM) && defined(SKY_SCRIPT)
	edge=mix(tone_cloud,tone_key,.5)*1.15;
#endif
	light+=rim*mix(vec3(.043,.075,.153),edge,day);
	return vec4(light,cover)*mix(.65,1.,smoothstep(.04,.44,cell+.16*climate.w));
}

// A high sheet of stretched ice, travelling more slowly than cumulus.
// Project the unit direction onto a tilted plane to keep a continuous
// field across world longitude. The fine octave is filtered at distance.
float cirrus(vec3 dir,float wet) {
	vec2 jet=vec2(dot(dir,vec3(.721,.0,-.693)),dot(dir,vec3(.206,.954,.214)));
	vec2 drift=vec2(-.00092,.00018)*hours;
	vec4 tide=pattern(jet*.242+drift+vec2(.34,.21));
	vec2 curl=.091*(tide.rg-.5);
	vec4 vane=textureLod(currents,jet*vec2(.236,1.08)+curl+drift,.65);
	vec4 strand=textureLod(currents,jet*vec2(.52,2.34)+1.62*curl+drift*1.72,1.65);
	float filaments=.49*vane.b+.22*strand.b+.18*vane.g+.11*strand.a;
	float veil=smoothstep(.384,.746,filaments);
	float openings=smoothstep(.24,.74,tide.b+.13*(vane.r-.5));
	return veil*mix(openings,.56+.44*openings,wet);
}

#ifdef SKY_FORM
// Fewer, better steps. Soft round masses stand on a flat base. The same
// volume, read finer, eats their rim only: curls outside, calm inside.
float mass_at(vec3 q,float cut,float crown){
	float body=textureLod(cumulus,vec3(q.xy,clamp(q.z,.02,.985)),.0).r;
	return body*smoothstep(.0,.10,q.z)*(1.-smoothstep(crown*.5,crown,q.z))-cut;
}
vec4 billows(vec3 direction,vec3 up,float elevation,float solar){
	vec3 sun=disc;
	if(dot(anchor,anchor)>.5){
		sun=anchored(disc,up);
		direction=anchored(direction,up);
		up=anchor;
	}
	vec3 east=normalize(vec3(up.z,.0,-up.x)+vec3(.0001));
	vec3 north=cross(up,east);
	vec2 ground=vec2(dot(direction,east),dot(direction,north));
	vec2 horizon=ground*inversesqrt(max(.009,dot(ground,ground)));
	float e=clamp(elevation,.0,1.);
	if(e<.004)return vec4(.0);
	float tangent=sqrt(max(0.,1.-e*e));
	float sphere=49.;
	float b=sphere*e;
	float base=3.3;
	float top=6.1;
	float a=sqrt(b*b+base*(2.*sphere+base))-b;
	float z=sqrt(b*b+top*(2.*sphere+top))-b;
	float span=z-a;
	vec2 long_lat=vec2(atan(up.x,up.z+.000001)*.47746483,asin(clamp(up.y,-1.,1.))*.47746483);
	vec2 wind=vec2(-.00186,-.00094)*hours;
	vec2 source=long_lat+wind+vec2(.286,.148);
	vec2 dir=horizon*(tangent/21.4);
	// Five periods round the world instead of three: smaller clouds.
	const float GRAIN=1.6666667;
	float wet=climate.w;
	float taps=clamp(6.+3.*span,12.,22.);
	// Even steps: a texture in the start of the march drew marble veins.
	const float grain=.5;
	float tau=1.;
	vec2 toward=vec2(dot(sun,east),dot(sun,north));
	float rise=clamp(dot(up,sun),.12,1.);
	vec3 beam=normalize(vec3(toward,rise*1.35))*vec3(.052*GRAIN,.052*GRAIN,.17);
	float forward=.10/(.10+solar*solar);
	float lit=.0;
	float depth=.0;
	// Only the underside of a closed deck is modelled, so one look at the
	// weather per ray and one probe towards the light are enough.
	vec4 zone=textureLod(currents,(source+dir*(a+.35*span))*.66666667,3.);
	float region=zone.b+.30*(zone.r-.5);
	float cell=smoothstep(.36,.70,region);
	float crown=mix(.45,1.,max(cell,wet));
	float cut=mix(.45-.22*cell+.6*(1.-smoothstep(.38,.52,region)),-.07,smoothstep(.1,.8,wet));
	for(int j=0;j<22;j++){
		if(float(j)>=taps)break;
		float width=min(1.,taps-float(j));
		float t=(float(j)+grain*width)/taps;
		float ray=a+span*t;
		// Exact height over the curved base, scaled to the slab.
		float ht=(sqrt(ray*ray+2.*ray*b+sphere*sphere)-sphere-base)/(top-base);
		vec3 q=vec3((source+dir*ray)*GRAIN+vec2(.031,.012)*ht,ht);
		float d=mass_at(q,cut,crown);
		if(d<=.0)continue;
		float alpha=1.-exp(-smoothstep(.0,.5,d)*span*width/taps*(3.2+1.2*wet));
		float shade=2.3*max(.0,mass_at(q+beam*1.8,cut,crown));
		float light=exp(-2.2*shade)*(1.-.4*exp(-6.*d));
		// Bases rest in the fill colour, crowns stand in the key.
		light*=mix(.35,1.,smoothstep(.02,.5,ht));
		float weight=tau*alpha;
		lit+=weight*light;
		depth+=weight*smoothstep(.0,.7,ht);
		tau*=1.-alpha;
		if(tau<.02){tau=.0;break;}
	}
	float cover=1.-tau;
	if(cover<.0005)return vec4(.0);
	lit/=cover;depth/=cover;
#ifdef SKY_SCRIPT
	vec3 key=tone_cloud;
	vec3 belly=tone_belly;
#else
	vec3 key=mix(mix(vec3(1.05,1.03,.98),vec3(1.05,.42,.2),dusk),vec3(.26,.32,.38),wet);
	key=mix(mix(key,vec3(.04,.065,.12),climate.x),vec3(.5,.1,.03),eruption);
	vec3 belly=mix(mix(vec3(.24,.36,.55),vec3(.16,.09,.22),dusk),vec3(.06,.09,.13),wet);
	belly=mix(mix(belly,vec3(.007,.016,.042),climate.x),vec3(.05,.014,.012),eruption);
#endif
	vec3 colour=mix(belly*(.85+.35*depth),key,smoothstep(.0,mix(.85,1.5,wet),lit));
	// Under rain the deck shows its own weight: broad darker and lighter bellies.
	vec4 folds=textureLod(currents,(source+dir*a)*1.3333333,2.5);
	colour*=mix(1.,.84+.32*smoothstep(.28,.72,.6*folds.b+.4*folds.r),wet);
	// Silver edge where the cloud thins towards the light.
	float lip=smoothstep(.0,.6,cover)*tau*2.2;
	colour+=key*(.10+1.4*forward)*lip*(1.-.7*wet)*(1.-.55*climate.x);
	// Lava underlights only the clouds close to the horizon.
	colour+=vec3(.32,.055,.008)*eruption*(1.-depth)*(1.-smoothstep(.05,.42,elevation));
	cover*=smoothstep(.012,.10,elevation);
	return vec4(colour*cover,cover);
}
// Soft combed patches of ice, never lines.
float veil45(vec3 dir){
	vec2 jet=vec2(dot(dir,vec3(.721,.0,-.693)),dot(dir,vec3(.206,.954,.214)));
	vec2 drift=vec2(-.00092,.00018)*hours;
	vec4 tide=textureLod(currents,jet*.31+drift+vec2(.34,.21),1.5);
	vec4 comb=textureLod(currents,jet*vec2(.62,1.02)+.12*(tide.rg-.5)+drift,2.1);
	return smoothstep(.42,.80,.6*comb.b+.4*comb.g)*smoothstep(.40,.72,tide.b);
}
#endif

// A full moon with its grey seas, and a cool ring of light round it.
vec3 moonlight(vec3 dir,float solar){
	vec3 side=normalize(cross(disc,vec3(.0,1.,.0))+vec3(.0001));
	vec2 p=vec2(dot(dir,side),dot(dir,cross(side,disc)))/.0335;
	float r=length(p);
	float seas=exp(-dot(p-vec2(-.32,.34),p-vec2(-.32,.34))*7.)+.9*exp(-dot(p-vec2(.25,.38),p-vec2(.25,.38))*13.)
		+.8*exp(-dot(p-vec2(-.5,-.12),p-vec2(-.5,-.12))*9.)+.6*exp(-dot(p-vec2(.38,-.05),p-vec2(.38,-.05))*16.);
	seas*=.75+.5*textureLod(currents,p*.31+.2,0.).r;
	vec3 face=vec3(1.62,1.68,1.74)*(1.-.52*clamp(seas,.0,1.))*(1.-.16*r*r);
	float ring=.0016/(.0016+solar*solar);
	return face*(1.-smoothstep(.93,1.01,r))+vec3(.20,.28,.46)*ring*.55+vec3(.030,.044,.085)*exp(-solar*3.4);
}
vec3 sky_colour(vec3 dir,vec3 up,float elev,vec3 starlight,float loft,vec4 half_clouds) {
	float h=clamp(elev,0.,1.);
	float wet=climate.w;
	float cold=climate.z;
	float night=climate.x;
	float day=1.-night;
	float sunny=day*(1.-wet)*(1.-cold*.78)*(1.-loft);
	float solar=length(dir-disc);
	float radius2=solar*solar;
	// Broad, two-sided molecular light and peaked forward aerosol
	// scattering use the same moving light as the sea and terrain.
	float mu=dot(dir,disc);
	float rayleigh=.866+.188*mu*mu;
	float aerosol=.078/(.078+radius2);
	float aureole=.0049/(.0049+radius2);
	float afterglow=.62/(.62+radius2);
	float low=exp(-h*(9.6-.61*dusk));
	float high=.71*smoothstep(.013,.388,h)+.29*smoothstep(.16,.78,h);

	vec3 horizon=mix(vec3(.393,.613,.877),vec3(.702,.586,.403),climate.y);
	vec3 mid=mix(vec3(.051,.262,.652),vec3(.101,.287,.607),climate.y);
	vec3 zenith=mix(vec3(.006,.057,.27),vec3(.024,.107,.323),climate.y);
	horizon=mix(horizon,vec3(.606,.716,.91),cold);
	mid=mix(mid,vec3(.269,.425,.681),cold);
	zenith=mix(zenith,vec3(.062,.166,.386),cold);
	horizon=mix(horizon,vec3(.184,.254,.336),wet);
	mid=mix(mid,vec3(.043,.085,.134),wet);
	zenith=mix(zenith,vec3(.014,.028,.058),wet);
	// At sunset the warm sector is centred on the sun. The opposite
	// horizon retains a cool violet shadow instead of turning solid orange.
	horizon=mix(horizon,mix(vec3(.422,.141,.231),vec3(1.42,.394,.084),afterglow),dusk);
	mid=mix(mid,mix(vec3(.113,.079,.236),vec3(.318,.096,.155),afterglow),dusk);
	zenith=mix(zenith,vec3(.044,.041,.157),dusk);
	horizon=mix(horizon,vec3(1.02,.60,.21),gilt);
	mid=mix(mid,vec3(.58,.40,.17),gilt);
	zenith=mix(zenith,vec3(.13,.17,.21),gilt);
	horizon=mix(horizon,vec3(.027,.057,.127),night);
	mid=mix(mid,vec3(.009,.021,.063),night);
	zenith=mix(zenith,vec3(.001,.004,.018),night);
	horizon=mix(horizon,vec3(1.331,.148,.019),eruption*.95);
	mid=mix(mid,vec3(.313,.056,.043),eruption);
	zenith=mix(zenith,vec3(.065,.017,.024),eruption);
	float smoky=smoke*(1.-.86*night);
	horizon=mix(horizon,vec3(.640,.270,.105),smoky);
	mid=mix(mid,vec3(.165,.118,.104),smoky);
	zenith=mix(zenith,vec3(.040,.034,.037),smoky);
#ifdef SKY_SCRIPT
	// One row of the colour script. Only the sector around a low sun
	// takes the warm horizon; the opposite side keeps the cool one.
	horizon=mix(tone_away,tone_horizon,mix(1.,afterglow*1.12,max(dusk,eruption)));
	mid=mix(tone_mid,mix(tone_zenith,tone_horizon,.42),dusk*afterglow*afterglow*.55);
	zenith=tone_zenith;
	low=exp(-h*mix(8.2,6.4,dusk));
	mid*=1.06;
#endif
	vec3 skybase=mix(mix(mid,zenith,high),horizon,low)*rayleigh;
#ifdef SKY_WET
	starlight*=1.-smoothstep(.12,.62,wet);
	sunny*=1.-smoothstep(.1,.7,wet);
#endif
#ifdef SKY_FORM
	// Stars go out behind a cloud well before it is solid.
	starlight*=pow(1.-clamp(half_clouds.w,.0,1.),3.);
#endif
	starlight*=1.-.95*smoke;
	skybase+=starlight*night*smoothstep(.025,.245,h)*.82;

	vec3 warmth=mix(vec3(1.04,.846,.572),vec3(1.43,.492,.093),dusk);
	float lit=sunny*orb*(1.-moonlit);
	skybase+=lit*warmth*aerosol*(.107+.162*dusk+.112*low);
	vec4 clouds=vec4(.0);
	float veil=.0;
#ifdef SKY_FORM
	if(loft<.999){
		clouds=half_clouds*(1.-loft);
		veil=veil45(dir)*.55*(1.-loft);
	}
#else
	if(loft<.999){
		clouds=traverse(dir,up,elev,solar)*(1.-loft);
		veil=cirrus(dir,wet)*(1.-loft);
	}
#endif
	vec3 ice=mix(vec3(.735,.851,1.),vec3(1.113,.455,.259),dusk);
	ice=mix(ice,vec3(.139,.21,.286),wet);
	ice=mix(ice,vec3(.676,.214,.095),eruption);
	ice=mix(ice,vec3(.260,.170,.130),smoke);
	ice=mix(ice,vec3(.029,.053,.108),night);
#ifdef SKY_SCRIPT
	ice=mix(tone_cloud,tone_horizon,.35);
#endif
	skybase=mix(skybase,ice,veil*(.131+.088*high+.379*wet));
	float haze=.48*exp(-h*12.);
#ifdef SKY_FORM
	haze=.62*exp(-h*15.);
#endif
	float through=1.-clouds.w*(1.-haze);
	vec3 amb=skybase*through+clouds.rgb*(1.-haze);
	// Tight sun core, warm penumbra and an outer halo. Dense cloud hides
	// the disc but scatters a little warm light across the nearest face.
	float window=through*(1.-.49*veil);
	float disk=1.-smoothstep(.0308,.0339,solar);
	vec3 core=mix(vec3(5.26,4.87,3.54),vec3(5.36,3.26,1.174),dusk);
	amb+=lit*window*window*disk*core;
	amb+=lit*(.148+.852*window)*(1.54*aureole+.038*aerosol)*warmth;
	if(moonlit>.001&&solar<.9)amb+=moonlight(dir,solar)*moonlit*orb*window*window*(1.-loft)*(1.-.8*wet);
	float mist=bounce.w*low*(.104+.082*clouds.w);
#ifdef SKY_SCRIPT
	return mix(amb,horizon,mist);
#else
	return mix(amb,vec3(1.084,.492,.289),mist);
#endif
}
void sky(){
	vec3 dir=EYEDIR;
	float dist=max(tide_radius+.001335,length(origin));
	float rho=(tide_radius+.000335)/dist;
	vec3 up=origin/dist;
	float arc=clamp(dot(up,dir),-1.,1.);
	float height=arc*rho+sqrt(max(.0,(1.-rho*rho)*(1.-arc*arc)));
	float edge=max(.0,length(cross(dir,origin))-tide_radius-.000335);
	// As the observer escapes the cloud layer, its locally vertical
	// billows cannot be projected behind the limb of the whole globe.
	float sky_distance=dist+(40.743665-tide_radius);
	float loft=smoothstep(56.,84.,sky_distance);
	float air=(1.-smoothstep(63.,111.,sky_distance));
	air*=1.-smoothstep(mix(16.,4.,loft),mix(32.,17.,loft),edge);
	vec3 col=vec3(.0);
	vec4 half_clouds=vec4(.0);
#ifdef SKY_FORM
	if(AT_HALF_RES_PASS){
		vec4 made=vec4(.0);
		// Nothing is drawn where the planet itself stands in the way.
		bool hidden=arc<.0&&length(cross(dir,origin))<tide_radius-.4;
		if(air>.0&&loft<.999&&!hidden){
			// Fair weather has round banks, rain a closed deck.
			float deck=smoothstep(.25,.75,climate.w);
			if(deck<.999)made=traverse(dir,up,height,length(dir-disc));
			if(deck>.001)made=mix(made,billows(dir,up,height,length(dir-disc)),deck);
		}
		COLOR=made.rgb;
		ALPHA=made.a;
	}else{
	if(!AT_CUBEMAP_PASS)half_clouds=HALF_RES_COLOR;
#endif
	if(AT_CUBEMAP_PASS){
		// Avoid rendering the detailed surface rays again for every
		// irradiance face. The game has its own ambient colour source.
#ifdef SKY_SCRIPT
		// Reflections and distant haze read this: horizon by direction.
		float lift=clamp(dot(up,dir),.0,1.);
		float turn=.62/(.62+dot(dir-disc,dir-disc));
		vec3 rim=mix(tone_away,tone_horizon,mix(1.,turn,max(dusk,eruption)));
		col=mix(vec3(.006,.011,.036),mix(mix(tone_mid,tone_zenith,smoothstep(.1,.8,lift)),rim,exp(-lift*6.)),air);
#else
		col=mix(vec3(.006,.011,.036),mix(vec3(.212,.364,.595),vec3(.009,.022,.065),climate.x),air);
#endif
	}else{
		vec3 points=vec3(0.);
		if(climate.x>.001||air<.999)points=stars(dir);
		// One pixel of a picture with a lens of 46 degrees, for clean thin edges.
		float pixel=.849*SCREEN_UV.y/max(1.,FRAGCOORD.y);
		if(air<1.)col=space(dir,points,pixel);
		if(air>.0)col=mix(col,sky_colour(dir,up,height,points,loft,half_clouds),air);
#ifdef SKY_SCRIPT
		vec3 halo=tone_horizon*mix(.26,.10,max(climate.w,eruption));
#else
		vec3 halo=vec3(.12,.18,.23)*(1.-climate.x*.82);
#endif
#ifdef SKY_NIGHT
		// The rim of air is thick towards the sun and nearly gone behind it.
		vec3 limb_n=origin-dir*dot(origin,dir);
		limb_n/=max(.001,length(limb_n));
		float sunward=smoothstep(-.35,.95,dot(limb_n,disc));
		float gone=1.-air;
		vec3 rim=halo*exp(-edge*.85);
		vec3 rim2=(vec3(.10,.26,.62)*exp(-edge*.42)+vec3(.55,.80,1.10)*exp(-edge*2.6))*(.06+1.05*sunward);
		rim2+=vec3(1.1,.42,.12)*exp(-edge*1.5)*pow(sunward,6.)*.5*climate.x;
		col+=mix(rim,rim2,gone);
#else
		col+=halo*exp(-edge*.85);
#endif
	}
	COLOR=max(col,vec3(.0001));
#ifdef SKY_FORM
	}
#endif
}
