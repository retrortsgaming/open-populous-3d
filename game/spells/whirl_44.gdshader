shader_type spatial;
// Undertow: a hollow of dark water with three foam arms. Drawn on the sea surface, depth by parallax.
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled, specular_schlick_ggx;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float age=0.;
uniform float power=1.;
uniform float turn=0.;
uniform float froth=1.;
uniform float night=0.; // moonlight is violet: foam answers with sea green
global uniform float tide_radius;
varying vec3 ray;
float sq(float v){return v*v;}
void vertex(){
	VERTEX.y-=dot(VERTEX.xz,VERTEX.xz)/(2.*tide_radius);
	vec3 eye=(inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD,1.)).xyz;
	ray=(VERTEX-eye);
	// Swell crests must not stand up through the hollow.
	VERTEX-=normalize(ray)*.42;
}
void fragment(){
	vec2 p=UV*2.-1.;
	vec3 d=normalize(ray);
	// March the funnel profile: the water surface sinks toward the middle.
	vec2 q=p;
	float h=0.;
	for(int i=0;i<7;i++){
		float r=length(q);
		float want=-.42*(1.-smoothstep(.02,.62,r));
		h=mix(h,want,.7);
		q=p+d.xz/max(.18,-d.y)*(-h);
	}
	float r=length(q);
	if(length(p)>1.)discard;
	float a=atan(q.y,q.x);
	float s=a+3.1*log(max(.03,r))-turn;
	float n=texture(grain,vec2(s*.159*2.,r*.8-age*.05)).r;
	float m=texture(grain,q*1.1+vec2(cos(turn*.2),sin(turn*.2))*.2).r;
	float arm=pow(.5+.5*cos(s*3.+1.5*(n-.5)),5.);
	float fine=smoothstep(.52,.78,n+.18*arm);
	float foam=clamp(arm*(.35+.95*n)+fine*.45,0.,1.)*smoothstep(.05,.22,r)*(1.-smoothstep(.72,1.,r));
	float rim=exp(-sq((r-.80-.05*(m-.5))/.09))*smoothstep(.34,.72,n);
	foam=clamp((foam*.86+rim*.55)*froth,0.,1.);
	float hole=1.-smoothstep(.02,.44,r);
	vec3 deep=mix(vec3(.010,.115,.150),vec3(.002,.018,.030),hole);
	ALBEDO=mix(deep,mix(vec3(.80,.89,.91),vec3(.46,.84,.76),night),foam);
	float slope=smoothstep(.0,.3,r)*(1.-smoothstep(.35,.75,r));
	vec2 out0=normalize(q+vec2(.0001));
	vec3 nrm=normalize(vec3(-out0.x*slope*.9+(n-.5)*.5,1.,-out0.y*slope*.9+(m-.5)*.5));
	NORMAL=normalize((VIEW_MATRIX*MODEL_MATRIX*vec4(nrm,0.)).xyz);
	ROUGHNESS=mix(.12,.8,foam);
	SPECULAR=.6;
	float edge=1.-smoothstep(.62,.98,length(p)+.30*(m-.5)+.16*(n-.5));
	ALPHA=clamp((.35+.65*(1.-smoothstep(.45,.9,r))+foam)*edge,0.,1.)*power;
}
