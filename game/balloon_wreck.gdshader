shader_type spatial;
render_mode cull_disabled;
#include "res://land_air.gdshaderinc"
global uniform float tide_radius;
global uniform vec4 bounce;
global uniform vec4 amber_edge;
uniform sampler2D map:source_color,filter_linear_mipmap_anisotropic;
uniform sampler2D field:filter_nearest,repeat_enable;
uniform vec4 climate;
uniform bool red=false;
uniform vec3 banner=vec3(0.);
uniform vec4 fit;
uniform vec4 cuts[14];
// Three columns of each rigid transform with translation in W. The last
// vector carries time since release, fall progress, variation and lens cut.
uniform vec4 motion[56];
uniform float age;
uniform float veil;
varying vec3 local;
varying float top;
varying float cover;
varying float flare;
varying float cloth;
float hash(vec2 p){
	vec3 z=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	z+=dot(z,z.yzx+33.33);
	return fract((z.x+z.y)*z.z);
}
float noise(vec2 q){
	vec2 i=floor(q);vec2 f=fract(q);f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x),mix(hash(i+vec2(0.,1.)),hash(i+1.),f.x),f.y);
}

float torn_ground(vec3 u){
	// Sample the same exposed half-metre triangles as the standing feet.
	vec2 p=vec2(atan(u.x,u.z),-asin(clamp(u.y,-1.,1.)))*(2.*tide_radius);
	vec2 texel=vec2(1./512.,1./256.);
	vec2 uv=(floor(p)+.5)*texel+.5;
	vec2 f=fract(p);
	float a=max(.0,textureLod(field,uv,.0).r);
	float b=max(.0,textureLod(field,uv+vec2(texel.x,.0),.0).r);
	float c=max(.0,textureLod(field,uv+vec2(.0,texel.y),.0).r);
	float d=max(.0,textureLod(field,uv+texel,.0).r);
	if(f.x+f.y<=1.)return a+(b-a)*f.x+(c-a)*f.y;
	return d+(b-d)*(1.-f.y)+(c-d)*(1.-f.x);
}
void vertex(){
	int id=int(UV2.x+.5);
	int k=id*4;
	vec4 cut=cuts[id];
	vec4 x=motion[k];
	vec4 y=motion[k+1];
	vec4 z=motion[k+2];
	vec4 live=motion[k+3];
	mat3 turn=mat3(x.xyz,y.xyz,z.xyz);
	vec3 at=vec3(x.w,y.w,z.w);
	local=VERTEX;
	vec3 p=(VERTEX+vec3(.0,fit.w,.0))*fit.xyz-cut.xyz;
	vec3 n=normalize(NORMAL/fit.xyz);
	float t=live.x;
	float landed=smoothstep(.71,1.,live.y);
	float flutter=smoothstep(.0,.17,t)*(1.-landed);
	cover=max(veil,mix(live.w,1.,veil));
	flare=.0;
	cloth=.0;
	if(id>=6){
		// Slip the stitches at the crown first. The skin bellies briefly
		// then collapses across its own radial axis as the air escapes.
		cloth=1.;
		vec3 outwards=vec3(sin(cut.w),.0,cos(cut.w));
		vec3 across=vec3(outwards.z,.0,-outwards.x);
		float u=dot(p,across);
		float r=dot(p,outwards);
		float h=p.y;
		float collapse=smoothstep(.015,.48,t+.087*h*smoothstep(.0,.09,t));
		float pinch=1.-collapse*mix(.68,.945,landed);
		float curve=4.51*h-11.*t+live.z*1.52;
		float flutes=23.*u+3.46*h+live.z*3.4+4.3*t*(1.-landed);
		float A=.167*flutter;
		float B=.049*collapse*(1.-.49*landed);
		float fold=A*sin(curve)+B*cos(flutes);
		float dy=A*4.51*cos(curve)-B*3.46*sin(flutes);
		float du=-23.*B*sin(flutes);
		// Compress and wrinkle the thread, carrying the normals through
		// the deformation so that soft folds catch the same sunlight.
		float lengthwise=1.-.235*collapse-.138*landed;
		p=across*u+vec3(.0,h*lengthwise,.0)+outwards*(r*pinch+fold);
		float nr=dot(n,outwards)/pinch;
		n=normalize(across*(dot(n,across)-nr*du)+vec3(.0,(n.y-nr*dy)/lengthwise,.0)+outwards*nr);
		float puff=smoothstep(.0,.078,age)*(1.-smoothstep(.078,.173,age));
		p.xz*=1.+puff*.053;
		p+=outwards*(puff*(.051+.048*h));
		flare=(1.-smoothstep(.0,.38,age))*(1.-smoothstep(-.1,.42,local.y));
	}else if(id>0 && id<5){
		// Allow each torn stay to whip along its length, rather than
		// leaving a rigid bar hanging from the basket.
		float curve=p.y*6.04-t*12.7+live.z*2.7;
		p.xz*=1.-.86*landed;
		p.xz+=vec2(.136*sin(curve),.093*cos(curve))*flutter;
		p.y*=1.-.076*flutter;
	}else if(id==5){
		flare=1.36*(1.-smoothstep(.083,.71,age));
	}
	p=turn*p+at;
	n=turn*n;
	vec3 world=(MODEL_MATRIX*vec4(p,1.)).xyz;
	vec3 up=normalize(world);
	// Flexible cloth and rigging can drape along a hillside. Rigid
	// pieces roll on their supports instead of melting into the slope.
	if(id!=0 && id!=5 && t>.0 && (live.y>.41 || age>.29)){
		float bank=torn_ground(up);
		if(bank>.005){
			float clearance=.012+.024*climate.z*smoothstep(.04,.55,bank);
			float push=bank+clearance+tide_radius-length(world);
			if(push>.0){
				vec3 vertical=transpose(mat3(MODEL_MATRIX))*up;
				p+=vertical*push;
				n=normalize(n+vertical*sign(dot(n,vertical))*min(.52,push*1.6));
			}
		}
	}
	VERTEX=p;
	NORMAL=n;
	top=dot(up,normalize(MODEL_NORMAL_MATRIX*n));
}
void fragment(){
	if(cover>.00001){
		// Same coverage threshold as sight_coverage.gd in the handoff.
		vec2 pixel=floor(FRAGCOORD.xy);
		vec2 tile=floor(pixel/3.);
		vec3 seed=fract(tile.xyx*.1031);
		seed+=dot(seed,seed.yzx+33.33);
		float mask=fract(52.982*fract(dot(pixel,vec2(.06711056,.00583715)))+.49*fract((seed.x+seed.y)*seed.z));
		if(mask<cover)discard;
	}
	if(!FRONT_FACING)NORMAL=-NORMAL;
	vec3 albedo=texture(map,UV).rgb;
	vec3 c=albedo;
	if(red || banner.g>.0001){
		float dye=smoothstep(.03,.13,albedo.b-albedo.r);
		c=mix(c,(red?vec3(.65,.029,.012):banner*.8)*(.28+albedo.b),dye);
	}
	float grain=dot(albedo,vec3(.27,.58,.15));
	vec2 q=vec2(local.x+.63*local.z,local.y+.31*local.z);
	float a=noise(q*22.2);
	float b=noise(q*76.5);
	float d=noise(q*245.);
	float fleck=a*.41+b*.31+d*.28;
	float grain2=noise(vec2(atan(local.x,local.z)*113.,local.y*19.));
	c*=.47+fleck*.93+.27*grain2;
	float earth=1.-smoothstep(-.49,-.18,local.y+.13*(a-.5));
	c*=mix(vec3(1.),vec3(.54,.44,.28),earth*.75);
	float a0=atan(local.x,local.z);
	if(local.y>-.36 && albedo.b>albedo.r){
		float crest=sin(a0*6.+1.8*sin(local.y*8.4));
		c=mix(c,vec3(.004,.012,.056),smoothstep(.23,.44,crest)*.87);
		c+=vec3(.038,.063,.17)*smoothstep(.12,.79,local.y)*(.24+a);
		float stitch=1.-smoothstep(.009,.021,abs(fract(local.y*3.2)-.5));
		c=mix(c,vec3(.41,.236,.065),stitch*.86);
	}
	c*=.51+.91*fleck;
	float dust=smoothstep(.12,.77,top+.45*(grain-.31))*climate.z;
	if(!FRONT_FACING && cloth>.5)c*=vec3(.56,.51,.51);
	ALBEDO=mix(c*(1.-climate.w*.24),vec3(.58,.65,.79)*(.73+.34*grain),dust);
	ROUGHNESS=mix(.88,.52,climate.w);
	// Soft daylight returned from the sky and ground. No extra light pass.
	float shoulder=1.-clamp(dot(NORMAL,VIEW),0.,1.);
	float scatter=shoulder*shoulder*(.72+.28*shoulder)+.096;
	EMISSION+=(.013+ALBEDO*.184)*bounce.rgb*scatter;
	float sunward=max(0.,dot(NORMAL,amber_edge.xyz)+amber_edge.w);
	EMISSION+=vec3(.103,.047,.012)*(shoulder*shoulder*sunward);
	SPECULAR=.13;
	EMISSION+=flare*vec3(2.4,.51,.069)*(.35+fleck)*smoothstep(.0,.052,age);
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
