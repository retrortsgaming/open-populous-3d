shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://land_air.gdshaderinc"
uniform sampler2D map:source_color,filter_linear_mipmap_anisotropic;
uniform vec4 climate;
global uniform vec4 bounce;
global uniform vec4 amber_edge;
#include "res://sun_scatter.gdshaderinc"
uniform bool red=false;
uniform vec3 banner=vec3(0.);
uniform float time;
uniform float rich=1.;
// Build 45: folds travel from the luff to the leech, the sun shines through.
uniform bool alive=false;
instance uniform float reef=0.;
// 1: rolled up along its rope and tied. 0: open. Between them ties, drop, snap and wind
// follow each other, so one even count from 1 to 0 is the whole unfurling (sailcloth.gd).
instance uniform float furl=0.;
varying float packed;  // 1 on the roll, 0 on cloth that hangs
varying vec2 wrap;     // along the rope 0..1, and the angle round the roll
varying float skin;    // 1 on the boat itself, where its flat sail has been cut out
varying float bound;   // 1 while the ties hold
varying vec3 local;
varying float upward;
varying float air;
varying float grainphase;
varying vec2 drift;

float grit(vec2 p) {
	vec3 z=fract(p.xyx*vec3(.1031,.1030,.0973));
	z+=dot(z,z.yzx+33.33);
	return fract((z.x+z.y)*z.z);
}
float fibre(vec2 q){
	vec2 i=floor(q);vec2 f=fract(q);f=f*f*(3.-2.*f);
	return mix(mix(grit(i),grit(i+vec2(1.,0.)),f.x),mix(grit(i+vec2(0.,1.)),grit(i+1.),f.x),f.y);
}
// Distance inward from head, tack and clew in unscaled model coordinates.
vec3 panel(vec2 p){
	float luff=p.x+.528-(p.y+.269)*.232;
	float foot=p.y+.269-(p.x+.528)*.047;
	float leech=.600-(p.x+.322)*.77-p.y;
	return vec3(luff*.973,foot,leech*.792);
}
float shape(vec2 p,float breeze){
	vec3 d=max(vec3(.0),panel(p));
	float stretch=clamp(23.1*d.x*d.y*d.z,0.,1.);
	return stretch*(.098+.016*sin(p.y*6.+breeze)+.009*sin(p.x*11.+p.y*9.+breeze*1.41));
}
const vec3 HULL=vec3(1.94,1.71,2.50);
const vec2 HEAD=vec2(-.3257,.6029);
const vec2 CLEW=vec2(.7298,-.2099);
const vec2 TACK=vec2(-.528,-.269);
const float TIES[6]={.09,.25,.41,.57,.73,.88};
// How far the wind pushes the open sail out at p.
float swell(vec2 p,float phase,vec3 centre,float reefed){
	float billow=shape(p,phase)*(1.-.59*reefed);
	if(alive){
		vec3 rim0=max(vec3(.0),panel(p));
		float loose=clamp(9.*min(rim0.y,rim0.z)*rim0.x,.0,1.)*(1.-reefed);
		float run=p.x*10.5+p.y*4.2-time*(2.7+1.4*climate.w);
		float gust=.62+.38*sin(time*.81+dot(centre,vec3(.418,-.194,.266)));
		billow=billow*mix(.80,1.16,gust)+loose*gust*(.024*sin(run)+.009*sin(run*2.3+1.7));
	}
	return billow;
}
float headroom(vec2 p){
	return .034*smoothstep(-.34,-.235,p.y)*(1.-smoothstep(-.24,.47,p.y))*smoothstep(-.607,-.47,p.x)*(1.-smoothstep(.62,.85,p.x));
}
// The cloth at row s along the rope and t of its way down, while it is rolled up or
// dropping. In the measures of a boat at full size, so a roll is round.
vec3 rolled(float s,float t,float k,float phase,vec3 centre,float reefed,float raise,out float on,out float phi,out float tied){
	vec2 top=mix(HEAD,CLEW,s);
	vec2 low=mix(TACK,CLEW,s);
	vec2 p=mix(top,low,t);
	float len=1.542*(1.-s);
	const vec3 d=vec3(-.2545,-.9671,.0);
	// The knots go one after the other, from the end the crew can reach.
	tied=1.-smoothstep(.0,.09,k-.10*(1.-s));
	float fall=clamp((k-.13-.07*abs(s-.25))/.45,.0,1.);
	float u=pow(fall,1.8);
	float left=max(1.-u,.0001);
	on=step(u,t)*step(u,.9995);
	float q=clamp((t-u)/left,.0,1.);
	float pinch=0.;
	for(int i=0;i<6;i++){float x=(s-TIES[i])/.0135;pinch+=exp(-x*x);}
	float belly=abs(sin(PI*(s-.09)/.16));
	float R=(.146*sqrt(1.-s)+.030)*(.46+.54*smoothstep(.0,.10,s))*(1.+.13*sin(s*23.+1.)*sin(s*9.));
	R*=1.-(.36*pinch-.07*belly)*tied+.14*(1.-tied);
	float rho=R*sqrt(left)+.003;
	phi=q*TAU*2.35*sqrt(left);
	float crumple=1.+.10*sin(phi*3.+s*46.+2.2*sin(s*21.))*(1.-.6*pinch)+.05*sin(phi*5.-s*77.);
	float r=rho*(1.-.55*q)*crumple;
	// Slack cloth: upright folds, and a wave that runs through it.
	float slack=smoothstep(.15,.33,k)*(1.-smoothstep(.60,.97,k));
	float hang=clamp(t/max(u,.001),.0,1.);
	float foot=1.-.85*smoothstep(.93,1.,t);
	float sway=slack*len*.052*sin(min(t,u)*5.-k*26.+s*6.)*sqrt(hang)*foot;
	float fold=slack*len*sqrt(hang)*.030*sin(s*62.+3.*sin(t*3.+k*9.))*foot;
	// Then the wind takes it: past its shape, and back.
	float f=clamp((k-.58)/.42,.0,1.);
	float fill=1.-exp(-5.2*f)*cos(9.5*f)*(1.-f);
	vec3 at=vec3(p*HULL.xy,sway+fold+swell(p,phase,centre,reefed)*fill*(.91+.1*sin(phase*.68))*HULL.z);
	at.y+=(headroom(p)*fill+raise)*HULL.y;
	if(on>.5){
		vec3 c=vec3(mix(top,low,u)*HULL.xy,rho*(1.-exp(-u*30.))+sway);
		c+=d*(.40*R*left*(.4+.6*tied)+.05*(1.-tied)*left*sin(PI*s));
		at=c-vec3(.0,.0,r*cos(phi))+d*r*sin(phi);
	}
	return at;
}
void vertex(){
	local=VERTEX;
	vec3 centre=MODEL_MATRIX[3].xyz;
	float phase=time*(1.36+.7*climate.w)+dot(centre,vec3(.015,.021,.036));
	grainphase=phase;
	packed=0.;
	skin=step(.5,UV2.y)*step(UV2.x,.5);
	bound=0.;
	wrap=vec2(.0);
	float tension=.91+.1*sin(phase*.68);
	float pressure=1.-.59*reef;
	float billow=swell(local.xy,phase,centre,reef);
	float fill=1.;
	if(UV2.x>1.5&&furl>.0){
		float k=1.-furl;
		float raise=.449*reef*(1.-COLOR.a);
		float s=UV2.x-2.;
		float t=UV2.y;
		float on;float phi;float tied;float a;float b;float c;
		vec3 at=rolled(s,t,k,phase,centre,reef,raise,on,phi,tied);
		// Its own slope, from two neighbours on the same side of the crease.
		float e=t>.99?-.004:.004;
		float g=s>.95?-.005:.005;
		vec3 x=(rolled(s+g,t,k,phase,centre,reef,raise,a,b,c)-at)/g;
		vec3 y=(rolled(s,t+e,k,phase,centre,reef,raise,a,b,c)-at)/e;
		vec3 n=cross(y,x);
		// The last of it goes over into the plain normal of the open sail without a step.
		if(dot(n,n)>.0000001)NORMAL=normalize(mix(NORMAL,normalize(n*HULL),smoothstep(.0,.12,furl)));
		packed=on;
		bound=tied;
		wrap=vec2(s,phi);
		VERTEX=at/HULL;
		float f=clamp((k-.58)/.42,.0,1.);
		fill=1.-exp(-5.2*f)*cos(9.5*f)*(1.-f);
		billow*=fill*(1.-on);
		fill*=1.-on;
	}else{
		// Haul the foot of the sail up along the mast to shorten it.
		// Alpha stores the same hoist weight on every LOD, including shadow geometry.
		VERTEX.y+=.449*reef*(1.-COLOR.a);
		if(local.y>-.34){
			VERTEX.z+=tension*billow;
			// Give the deck crew headroom, with a fair curve at either end of the boom.
			VERTEX.y+=headroom(local.xy);
		}
	}
	drift=vec2(shape(local.xy+vec2(.01,0.),phase)*pressure*fill-billow,shape(local.xy+vec2(0.,.01),phase)*pressure*fill-billow)*tension*100.;
	if(alive){
		float run=local.x*10.5+local.y*4.2-time*(2.7+1.4*climate.w);
		drift+=vec2(10.5,4.2)*.017*cos(run)*(1.-reef)*fill;
	}
	air=billow;
	upward=dot(normalize(centre),normalize(MODEL_NORMAL_MATRIX*NORMAL));
}
float line(float d,float w,float aa){return 1.-smoothstep(w-aa,w+aa,abs(d));}
float sunmark(vec2 mark,float aa){
	float r=length(mark);
	float a=atan(mark.y,mark.x+.00001);
	float teeth=cos(10.*a);
	float corona=smoothstep(.86-aa*2.,.86+aa*2.,teeth+(.905-r)*2.34)
				 *smoothstep(.638-aa,.638+aa,r)*(1.-smoothstep(.926-aa,.926+aa,r));
	float sun=max(corona,max(line(r-.504,.062,aa),line(r,.318,aa)));
	float wave=0.;
	for(int j=0;j<3;j++){
		float row=float(j);
		float y=mark.y+.194+.212*row-.065*sin(mark.x*5.45+row*.43);
		float taper=.941-.219*row;
		wave=max(wave,line(y,.058,aa)*(1.-smoothstep(taper-aa,taper+aa,abs(mark.x))));
	}
	return max(wave,sun*smoothstep(-.02-aa,-.02+aa,mark.y));
}
void fragment(){
	vec3 base=texture(map,UV).rgb*COLOR.rgb;
	vec2 p=local.xy;
	vec3 d=panel(p);
	float hem=min(d.x,min(d.y,d.z));
	// Scraps of painted sail along mast, boom and yard are rope here.
	if(skin>.5)base=mix(base,vec3(.434,.162,.05),smoothstep(.0,.05,base.b-max(base.r,base.g))*step(-.07,hem));
	float aa=max(.00025,.52*max(fwidth(p.x),fwidth(p.y)));
	vec2 timber=vec2(local.x+.37*local.z,local.y*9.);
	float tonal=fibre(timber*8.15);
	float dry=fibre(timber*19.4);
	vec3 c=base*(.63+.46*tonal+.249*dry);
	ROUGHNESS=.79;
	SPECULAR=.19;
	float edge=smoothstep(.012,.115,base.b-max(base.r,base.g));
	float sail=max(edge,smoothstep(.031-aa,.045+aa,hem)*.98)*smoothstep(-.012-aa,.006+aa,hem)*(1.-skin);
	// The woven sheet (sailcloth.gd) is cloth up to its very edge.
	float woven=step(1.5,UV2.x);
	sail=max(sail,woven);
	vec2 qc=p+vec2(.149,-.039);
	vec2 fabric=mat2(vec2(.975,.224),vec2(-.224,.975))*qc;
	float mottled=fibre(fabric*10.);
	float blot=fibre(fabric*29.);
	float warp=fibre(fabric*vec2(246.,28.));
	float weft=fibre(fabric*vec2(21.,212.));
	float minute=fibre(fabric*378.);
	float detail=1.-smoothstep(.0012,.0052,aa);
	float small=1.-smoothstep(.003,.012,aa);
	float rough=(warp+weft-1.)*.43+(minute-.5)*.49;
	float shade=1.+(.5-mottled)*.21+(.5-blot)*.259+rough*detail;
	// Strips cut on a bias. Fold ridges converge on the lashings.
	float s=(p.x+.528-.232*(p.y+.269))/.177;
	float t=fract(s);
	float strip_dye=grit(vec2(floor(s),2.));
	float roll=sin(6.283*t-1.6)+.28*sin(12.566*t+1.);
	float bend=sin(grainphase*1.9-p.x*9.5+3.1*p.y);
	float diag=sin((p.y+.76*p.x)*36.+2.*mottled+bend*.78);
	float gathered=sin(41.*p.y+6.*p.x+sin(25.*p.x)*.46+.76*bend);
	float crumpled=.5+.5*sin(wrap.y*4.+wrap.x*58.+2.*mottled+1.4*sin(wrap.x*23.));
	float crease=(.19*roll+.13*diag+.16*gathered*(1.-smoothstep(.048,.36,hem)))*small;
	float seam=line(min(t,1.-t)*.177,.0032,aa)*small;
	float rim=line(hem-.032,.008,aa);
	float stitches=(line(hem-.049,.0024,aa)+line((t-.05)*.177,.0016,aa))*smoothstep(-.25,.25,cos(286.*fabric.y+fabric.x*27.))*small;
	float wear=smoothstep(.154,.41,.38*blot+.33*warp+.29*mottled-.318)*.24*detail;
	vec3 dye=red?vec3(.516,.047,.022):vec3(.016,.099,.46);
	vec3 faded=red?vec3(.76,.241,.077):vec3(.11,.384,.683);
	if(banner.g>.0001){dye=banner;faded=banner*.84+vec3(.096,.128,.156);}
	if(alive && banner.g<=.0001){dye=red?vec3(.90,.034,.012):vec3(.012,.135,.86);faded=red?vec3(.98,.20,.06):vec3(.07,.36,.98);}
	vec3 cloth=mix(dye,faded,.07+.22*strip_dye+.126*air+wear+.046*bend);
	vec3 flax=mix(vec3(.66,.34,.087),vec3(.999,.815,.45),.34+.42*blot+.13*weft);
	float inset=smoothstep(.054,.081,hem);
	vec2 point=(p-vec2(-.114,.029))*vec2(5.1,4.78);
	float crest=sunmark(point+vec2(.012*(warp-.5),.02*(weft-.5))*detail,aa*6.5);
	crest*=inset*(.93-.21*wear)*(1.-packed);
	// A faded linen applique. Keep the team's colour dominant at strategy scale.
	cloth=mix(cloth,flax,clamp(.65*rim+.58*stitches+.91*crest,0.,1.));
	cloth*=mix(.53,1.,smoothstep(.012,.042,hem));
	cloth*=shade*max(.31,1.+rich*crease+.33*air-.385*seam);
	// Rolled cloth: dark between its folds, and three turns of rope at every tie.
	cloth=mix(cloth,mix(dye,faded,.10+.30*crumpled)*shade*(.62+.50*crumpled),packed);
	float knot=0.;
	if(packed>.5&&bound>.0){
		float near0=1.;
		for(int i=0;i<6;i++){float x=wrap.x-TIES[i];if(abs(x)<abs(near0))near0=x;}
		float half0=.0105*bound;
		knot=(1.-smoothstep(half0*.8,half0,abs(near0)))*step(.0005,half0);
		cloth*=1.-.45*(1.-smoothstep(half0,half0*2.4,abs(near0)))*bound;
		cloth=mix(cloth,flax*(.50+.42*abs(cos((near0/.0105+.12*sin(wrap.y))*4.7))),knot);
	}
	c=mix(c,cloth,max(sail,packed));
	sail=max(sail,packed);
	vec3 N=FRONT_FACING?NORMAL:-NORMAL;
	// It has no inside: the side one sees is the side that is lit.
	if(woven>.5&&dot(N,VIEW)<.0)N=-N;
	if(sail>.05){
		vec2 change=drift+vec2(.181*cos(6.283*t),.148*diag+.167*gathered)*rich*small;
		vec3 sheet=normalize(mat3(VIEW_MATRIX)*MODEL_NORMAL_MATRIX*vec3(-change,1.));
		if(dot(sheet,VIEW)<0.)sheet=-sheet;
		vec3 wound=normalize(N+.30*(1.-knot)*normalize(cross(N,mat3(VIEW_MATRIX)*MODEL_NORMAL_MATRIX*vec3(.79,-.61,.0)))*cos(wrap.y*4.+wrap.x*58.+2.*mottled+1.4*sin(wrap.x*23.)));
		// Cloth on its way down has folds of its own, that the wind smooths out.
		NORMAL=normalize(mix(mix(N,sheet,.85*sail*(1.-.75*step(.001,furl)*smoothstep(.0,.35,furl))),wound,packed));
		ROUGHNESS=.94;
		SPECULAR=.073;
	} else { NORMAL=N; }
	float snow=smoothstep(.38,.93,upward+.34*(tonal-.5))*climate.z;
	ALBEDO=mix(c*(1.-climate.w*.27),vec3(.57,.641,.731),snow);
	EMISSION=(ALBEDO*.158+.008)*bounce.rgb*(.17+.55*sail*(1.-.5*packed)+.7*air);
	if(alive){
		// Weave lets the light through, seams and lashings stay dark.
		BACKLIGHT=sail*c*(1.-.8*packed)*(1.-.75*seam)*(1.-.5*rim)*vec3(1.,.86,.74)*(1.-snow);
		EMISSION+=sail*c*(.045+.10*climate.x)*(1.-.6*seam*(1.-packed));
	}
	float shoulder=1.-clamp(dot(NORMAL,VIEW),0.,1.);
	EMISSION+=sun_wrap(NORMAL,VIEW,ALBEDO,amber_edge,sail*(1.-.9*packed),.88);
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
