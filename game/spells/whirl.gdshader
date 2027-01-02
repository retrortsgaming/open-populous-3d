shader_type spatial;
// Undertow: a hollow of turning water with three foam arms. Drawn on the sea surface; the
// eye's ray is followed down to the first wall of the hollow it meets, so foam runs in clean
// spirals to the middle and the near lip hides what lies behind it.
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled, specular_schlick_ggx;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform float age=0.;
uniform float power=1.;
uniform float turn=0.;
uniform float froth=1.;
uniform float night=0.; // moonlight is violet: foam answers with sea green
uniform float sag=0.;   // the sea around sinks towards the hollow (tidefield.gdshaderinc)
uniform float reach=4.3;
global uniform float tide_radius;
varying vec3 ray;
const float DEEP=.40;
const float LIP=.64;
float sq(float v){return v*v;}
float hollow(float r){return DEEP*(1.-smoothstep(.0,LIP,r));}
void vertex(){
	float rr=dot(VERTEX.xz,VERTEX.xz);
	VERTEX.y-=rr/(2.*tide_radius)+sag*exp(-rr/(reach*reach));
	vec3 eye=(inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD,1.)).xyz;
	ray=(VERTEX-eye);
	// Swell crests must not stand up through the hollow.
	VERTEX-=normalize(ray)*.42;
}
void fragment(){
	vec2 p=UV*2.-1.;
	float out_r=length(p);
	float px=max(length(dFdx(p)),length(dFdy(p)));
	if(out_r>1.)discard;
	// The disc is drawn nearer than it lies. A bow, a swimmer or a bank that stands out of the
	// water stays in front of it all the same.
	vec4 back=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,textureLod(depth_map,SCREEN_UV,0.).r,1.);
	float stands=length((INV_VIEW_MATRIX*vec4(back.xyz/back.w,1.)).xyz)-tide_radius+sag*exp(-.88*out_r*out_r);
	float shown=1.-smoothstep(.15,.23,stands);
	if(shown<.004)discard;
	vec3 d=normalize(ray);
	vec2 go=d.xz/max(.14,-d.y);
	// First crossing of the ray with the wall, then three steps of false position.
	float s0=0.;
	float g0=-hollow(out_r);
	float s1=0.;
	float g1=g0;
	if(g0<-.0005){
		for(int i=1;i<=14;i++){
			s1=DEEP*float(i)/14.;
			g1=s1-hollow(length(p+go*s1));
			if(g1>=0.)break;
			s0=s1;
			g0=g1;
		}
		for(int i=0;i<3;i++){
			float mid=mix(s0,s1,clamp(-g0/max(1e-5,g1-g0),0.,1.));
			float gm=mid-hollow(length(p+go*mid));
			if(gm<0.){s0=mid;g0=gm;}else{s1=mid;g1=gm;}
		}
		s1=mix(s0,s1,clamp(-g0/max(1e-5,g1-g0),0.,1.));
	}
	vec2 q=p+go*s1;
	float r=length(q);
	float a=atan(q.y,q.x);
	float in_r=log(max(.035,r));
	float s=a+3.1*in_r-turn;
	float fine_lod=log2(clamp(px/max(.05,r)*float(textureSize(grain,0).x)*.6,1.,256.));
	// Threads of foam along the spiral, sliding inwards. Whole numbers of them go round.
	float n=textureLod(grain,vec2(s*.1591549*3.,in_r*.42+age*.13),fine_lod).r;
	float n2=textureLod(grain,vec2(s*.1591549*8.+.31,in_r*.60+age*.19),fine_lod+1.4).r;
	float m=textureLod(grain,p*1.1+vec2(cos(turn*.2),sin(turn*.2))*.2,log2(clamp(px*float(textureSize(grain,0).x)*1.1,1.,256.))).r;
	float thread=.56*n+.44*n2;
	float arm=pow(.5+.5*cos(s*3.+1.7*(n-.5)),3.5);
	float line=smoothstep(.50,.66,thread+.10*arm);
	float foam=arm*(.10+.80*smoothstep(.40,.66,thread))+line*.50;
	foam*=smoothstep(.05,.24,r)*(1.-smoothstep(.74,1.,r));
	float rim=exp(-sq((r-.80-.05*(m-.5))/.10))*smoothstep(.40,.62,thread);
	foam=clamp((foam*.90+rim*.60)*froth,0.,1.);
	float hole=1.-smoothstep(.02,.46,r);
	vec3 deep=mix(vec3(.010,.120,.158),vec3(.002,.018,.030),hole);
	// Light gets through the thin edge of the turning water.
	deep+=vec3(.004,.070,.075)*smoothstep(.40,.62,r)*(1.-smoothstep(.66,.9,r))*(1.-.8*night);
	ALBEDO=mix(deep,mix(vec3(.68,.79,.82),vec3(.42,.78,.71),night)*(1.-.55*hole),foam);
	float u=clamp(r/LIP,0.,1.);
	float steep=DEEP*6.*u*(1.-u)/LIP;
	vec2 out0=q/max(.001,r);
	vec2 side=vec2(-out0.y,out0.x);
	vec3 nrm=vec3(-out0.x*steep,1.,-out0.y*steep);
	nrm.xz+=(side*.8+out0*.35)*(thread-.5)*1.1*smoothstep(.04,.2,r);
	NORMAL=normalize((VIEW_MATRIX*MODEL_MATRIX*vec4(normalize(nrm),0.)).xyz);
	ROUGHNESS=mix(.20,.92,foam);
	SPECULAR=mix(.45,.08,foam);
	float edge=1.-smoothstep(.62,.98,out_r+.30*(m-.5)+.16*(thread-.5));
	ALPHA=clamp((.35+.65*(1.-smoothstep(.45,.9,r))+foam)*edge,0.,1.)*power*shown;
}
