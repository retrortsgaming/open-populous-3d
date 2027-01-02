#include "res://land_air.gdshaderinc"
uniform vec4 climate;
global uniform vec4 bounce;
global uniform vec4 amber_edge;
varying vec3 local;
varying vec4 state;
varying float upward;
float hash2(vec2 p){
	vec3 z=fract(p.xyx*vec3(.1031,.1030,.0973));
	z+=dot(z,z.yzx+33.33);
	return fract((z.x+z.y)*z.z);
}
float fibre(vec2 q){
	vec2 i=floor(q);vec2 f=fract(q);f=f*f*(3.-2.*f);
	return mix(mix(hash2(i),hash2(i+vec2(1.,0.)),f.x),mix(hash2(i+vec2(0.,1.)),hash2(i+1.),f.x),f.y);
}
void vertex(){
	local=VERTEX;
	state=INSTANCE_CUSTOM;
	upward=dot(normalize(MODEL_MATRIX[3].xyz),normalize(MODEL_NORMAL_MATRIX*NORMAL));
}
void fragment(){
	vec2 p=local.xy+local.z*vec2(.67,.47)+state.x*.03;
	float grain=fibre(p*vec2(61.,6.));
	float wear=fibre(p*48.);
#ifdef FOREGROUND
	// Still solid while it fades, so the near blur of the lens sees it.
	if(fract(52.982*fract(dot(floor(FRAGCOORD.xy),vec2(.06711056,.00583715))))>state.a)discard;
#else
	if(state.a<.999 && hash2(floor(p*87.))>state.a){discard;}
#endif
	vec3 c=COLOR.rgb;
	float band=state.y;
	float wet=step(.994,state.b);
	float hot=state.b*(1.-wet);
	if(band<.04){
		// Dark ridged bark, pale growth rings only on the split.
		float ridges=sin(dot(local.xz,vec2(34.,56.))+3.*grain);
		c*=.77+.47*grain+.26*wear+.12*ridges;
		if(abs(local.y)>.492){
			float rings=.5+.5*sin(length(local.xz-vec2(.02,.16))*49.+3.*wear);
			c=mix(c,vec3(.39,.17,.047),.76)*(.63+.27*rings);
		}
	}else if(band<.2){
		// split wood, banding rope and cut ends
		c*=.77+.43*grain+.2*wear;
		if(abs(local.y)>.47){
			float rings=sin(95.*length(local.xz)+2.*wear)*.5+.5;
			c=mix(c,vec3(.52,.265,.091),.81)*(.69+.26*rings);
		}
		if(band>.19){
			float radius=length((local.xz+vec2(.0,.738))*vec2(1.59,1.));
			float plank=abs(fract(3.35*atan(local.x,local.z+.738)-.138)-.5);
			c*=.59+.47*smoothstep(.018,.054,plank);
			c=mix(c,vec3(.078,.029,.008),smoothstep(1.095,1.14,radius)*.81);
			if(abs(radius-1.11)<.017)c*=1.53;
		}else if(band>.16){
			float rim=smoothstep(.32,.43,abs(local.x));
			c=mix(c,vec3(.62,.254,.036)*(.69+.26*wear),rim*.86);
		}else if(state.x>.52 && abs(abs(local.y)-.32)<.038)c=mix(c,vec3(.37,.21,.091),.76)*(.85+.26*sin(local.y*480.));
	}else if(band<.4){
		// adobe and the lime edge exposed at a break
		c*=.58+.22*wear+.34*fibre(p*10.)+.27*grain;
		if(band>.34){
			vec3 tint=band>.366?vec3(.421,.041,.018):vec3(.016,.039,.216);
			float paint=(1.-smoothstep(.082,.137,abs(local.x+.474*local.y+.018*wear)))*smoothstep(.12,.34,abs(local.z));
			c=mix(c,tint*(.813+.31*wear),paint*.91);
			c*=1.-.44*smoothstep(.39,.481,abs(local.y));
		}else if(abs(local.z)>.44 && abs(local.y-.19)<.062)c=mix(c,c*.38,.7);
	}else if(band<.465){
		// Bronze weathering clings to the recessed groove of the bell.
		float seam=1.-smoothstep(.007,.044,abs(abs(local.z)-.294));
		float oxide=smoothstep(.22,.74,.71*wear+.31*grain);
		c=mix(c*(.6+.53*grain+.31*wear),vec3(.039,.185,.126),oxide*.73);
		c=mix(c,vec3(.56,.325,.104),seam*.47);
	}else if(band<.6){
		// Sun-bleached rushes run from the crown toward the ragged eave.
		float x=local.x/(.674-.637*local.y)+.018*grain;
		float rush=fibre(vec2(143.*x+7.*state.x,local.y*13.+grain));
		float lay=local.y+.028*grain+.017*wear;
		float rows=sin(lay*19.+.31*wear);
		c*=.41+.38*grain+.11*rows+.32*wear+.52*rush;
		float cord=1.-smoothstep(.004,.016,abs(abs(lay)-.217));
		c*=1.-cord*(.27+.29*grain);
		float eave=smoothstep(.331,.364,-local.y+.036*grain)*(1.-smoothstep(.398,.457,-local.y));
		vec3 trim=band>.533?vec3(.55,.056,.025):vec3(.016,.053,.29);
		if(band<.57)c=mix(c,trim*(.66+.37*wear),eave*.83);
	}else if(band<.7){
		// Woven sail or balloon envelope with dyed edging.
		float seam=smoothstep(.381,.437,abs(local.y-.008)+wear*.033);
		c*=.77+.22*wear+.13*grain+.07*sin(local.x*39.);
		c=mix(c,vec3(.73,.414,.108),seam*.92);
	}else{
		// palm fronds or foliage
		float blade=abs(UV.y-.5);
		float leaf=sin(131.*(UV.x-.27*blade));
		c*=.65+.17*leaf+.18*grain+.26*wear;
		c*=mix(.48,1.14,smoothstep(.03,.93,UV.x));
		c*=1.+.23*(1.-smoothstep(.006,.036,blade));
		if(UV.x<-.01)c=vec3(.113,.059,.022)*(.67+.55*wear);
	}
	float snow=climate.z*smoothstep(.22,.85,upward)*(.52+.3*wear);
	float metal=step(.4,band)*(1.-step(.465,band));
	float ash=hot*smoothstep(.17,.61,.58*wear+.23*grain+.17*abs(local.y));
	c=mix(c,vec3(.037,.013,.008)*(.53+.81*wear),ash);
	ALBEDO=mix(c*(1.-.39*wet-.22*climate.w),vec3(.67,.73,.85),snow*(1.-hot));
	ROUGHNESS=.88-.38*wet-metal*.34;
	METALLIC=metal*.58;
	float glow_edge=smoothstep(.31,.491,abs(local.y)+.11*grain)*smoothstep(.49,.718,wear+.27*grain);
	EMISSION=(.008+ALBEDO*.089)*bounce.rgb+vec3(3.14,.47,.029)*glow_edge*hot;
	float shoulder=1.-clamp(dot(NORMAL,VIEW),0.,1.);
	float sunward=max(0.,dot(NORMAL,amber_edge.xyz)+amber_edge.w);
	EMISSION+=vec3(.103,.047,.012)*(shoulder*shoulder*sunward);
	SPECULAR=.13+.17*wet+.14*metal;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
