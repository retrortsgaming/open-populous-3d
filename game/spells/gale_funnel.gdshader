shader_type spatial;
// A gale with a real inside. One closed hull, seen from its back faces, so the
// lens may stand in it. Every pixel walks its ray through empty air in long
// strides and through dust in short ones, and stops at whatever stands there.
render_mode unshaded,cull_front,depth_draw_never,depth_test_disabled,shadows_disabled,fog_disabled;
global uniform float tide_radius;
uniform sampler3D air:repeat_enable,filter_linear;
uniform sampler2D field:filter_linear,repeat_enable;
uniform sampler2D depth_map:hint_depth_texture,filter_nearest,repeat_disable;
#include "gale_shape.gdshaderinc"
uniform mat3 turf;            // east, up, south at the foot
uniform float lift;           // from the middle of the planet to the foot
uniform vec2 anchor;
uniform float rise=.3;        // highest and lowest ground within reach of the skirt
uniform vec4 stage;           // foot dust, funnel let down, core gone, rest gone
uniform vec2 front;           // the wall that breaks outward: where, how strong
uniform float skirt=4.6;
uniform float girth=6.2;      // the hull
uniform vec3 core_tone;
uniform vec3 rim_tone;
uniform vec3 foot_tone;
uniform float wet=0.;
uniform vec3 sun_dir=vec3(0.,1.,0.);
uniform vec3 sun_col=vec3(1.);
uniform vec3 sky_col=vec3(.4,.5,.6);
uniform float night=0.;
uniform float dusk=0.;
uniform vec4 haze=vec4(0.);     // the air between, reckoned to the dust itself and not to the far wall of the hull
uniform float thick=1.;
uniform float stride=1.;
uniform int most=44;
varying vec3 world;
varying flat vec3 eye;
varying flat vec3 fill;
varying flat vec3 sun;        // in the own frame
varying flat vec4 beat;       // two ages of the drift and their shares
varying flat vec3 slip_a;
varying flat vec3 slip_b;
const float BEAT=1.7;
vec3 jump(float n){return fract(vec3(.754877,.569840,.438579)*n);}
void vertex(){
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	mat3 back=transpose(turf);
	// Dust answers the blue of the sky with its own warmth.
	fill=mix(sky_col,dot(sky_col,vec3(.25,.60,.15))*vec3(1.08,1.,.88),.62);
	eye=back*(CAMERA_POSITION_WORLD-turf[1]*lift);
	sun=back*sun_dir;
	// The air winds up at another speed at every height. Before it is wound into
	// threads it starts anew, unseen, while a second copy half a beat away is shown.
	float n=age/BEAT+token;
	float a=fract(n);
	float b=fract(n+.5);
	float k=1.-abs(2.*a-1.);
	k=k*k*(3.-2.*k);
	beat=vec4(a*BEAT,b*BEAT,k,1./sqrt(k*k+(1.-k)*(1.-k)));
	slip_a=jump(floor(n));
	slip_b=jump(floor(n+.5)+17.);
}
vec2 turned(vec2 v,float a){float c=cos(a);float s=sin(a);return vec2(c*v.x-s*v.y,s*v.x+c*v.y);}
// Round billows and torn middle sizes, carried round and up.
vec4 blown(vec2 v,float h,float spin){
	vec3 pa=vec3(turned(v,-spin*beat.x),h*.80-1.5*beat.x)*.285+slip_a;
	vec3 pb=vec3(turned(v,-spin*beat.y),h*.80-1.5*beat.y)*.285+slip_b;
	vec4 n=mix(textureLod(air,pb,0.),textureLod(air,pa,0.),beat.z);
	return .5+(n-.5)*beat.w;
}
float shore(vec2 q){
	vec2 p=anchor+q/vec2(squeeze,1.);
	return max(0.,textureLod(field,p/vec2(256.,128.)+.5+.5/vec2(512.,256.),0.).r);
}
float hash(vec2 p){return fract(52.9829189*fract(dot(p,vec2(.06711056,.00583715))));}
void fragment(){
	vec3 ray=transpose(turf)*normalize(world-CAMERA_POSITION_WORLD);
	// The part of the ray inside the hull.
	vec2 e2=eye.xz;
	float qa=max(1e-6,dot(ray.xz,ray.xz));
	float qb=dot(e2,ray.xz);
	float qc=dot(e2,e2)-girth*girth;
	float disc=qb*qb-qa*qc;
	bool go=disc>0.;
	disc=sqrt(max(disc,0.));
	float t0=max(.8,(-qb-disc)/qa);
	float t1=(-qb+disc)/qa;
	float iy=1./(abs(ray.y)<1e-5?1e-5:ray.y);
	float ya=(-2.6-eye.y)*iy;
	float yb=(TALL+.4-eye.y)*iy;
	t0=max(t0,min(ya,yb));
	t1=min(t1,max(ya,yb));
	// What stands in the way, and the sea.
	float raw=textureLod(depth_map,SCREEN_UV,0.).r;
	vec4 solid=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,raw,1.);
	float wall=raw<=0.?1e5:length(solid.xyz/max(solid.w,1e-7));
	vec3 o=eye+vec3(0.,lift,0.);
	float sb=dot(o,ray);
	float sd=sb*sb-dot(o,o)+(tide_radius+.03)*(tide_radius+.03);
	if(sd>0.&&-sb-sqrt(sd)>0.)wall=min(wall,-sb-sqrt(sd));
	bool grounded=wall<t1;
	// What stands behind the hull does not count as an outline.
	float edge=clamp(wall,0.,max(t1,0.));
	t1=min(t1,wall);
	go=go&&t1>t0;
	float tau_left=1.;
	vec3 sum=vec3(0.);
	// Four neighbours share the work: each looks a quarter of a stride further than
	// the next, and at the end they take the mean. Fine steps, and no grain left.
	vec2 odd=mod(floor(FRAGCOORD.xy),2.);
	float dither=(odd.x*2.+odd.y*3.-odd.x*odd.y*4.+.25+.5*hash(floor(FRAGCOORD.xy*.5)))*.25;
	vec2 sway=normalize(sun.xz+vec2(1e-4));
	float low=max(.25,length(sun.xz));
	float toward=max(0.,dot(ray,sun));
	float silver=.35*toward*toward*toward*toward;
	float slab=1.55+rise;
	float t=t0;
	for(int i=0;i<most;i++){
		if(!go||t>=t1||tau_left<.02)break;
		vec3 p=eye+ray*t;
		float far2=dot(p.xz,p.xz);
		float h=p.y+far2/(2.*(lift+max(0.,p.y)));
		float shrink=lift/(lift+max(0.,h));
		vec2 c=gale_axis(h);
		float rim=gale_rim(h)*gale_rope(h,stage.z);
		float r=length(p.xz*shrink-c);
		// How far to the next dust, at least.
		float gap=(r-rim*1.42-.06)*.80;
		gap=min(gap,max(h-slab,sqrt(far2)-skirt-.55));
		if(gap>.03){
			t+=max(gap,.09);
			continue;
		}
		float dt=clamp(.20*rim,.15,.46)*stride;
		float at=t+dt*dither;
		t+=dt;
		if(at>t1){
			dt=max(.0,t1-t+dt);
			at=t1-dt*(1.-dither);
		}
		p=eye+ray*at;
		far2=dot(p.xz,p.xz);
		h=p.y+far2/(2.*(lift+max(0.,p.y)));
		shrink=lift/(lift+max(0.,h));
		vec2 q=p.xz*shrink;
		c=gale_axis(h);
		float rope=gale_rope(h,stage.z);
		rim=gale_rim(h)*rope;
		float core=gale_core(h)*rope;
		vec2 v=q-c;
		r=length(v);
		vec4 n=blown(v,h,gale_spin(h));
		float round_it=atan(v.y,v.x)/TAU;
		// Threads that lie along the turn and climb.
		float thread=textureLod(air,vec3(round_it-.80*age+.19*h,h*.30+round_it-.55*age,r*.30+token),0.).g;
		// Two folds and a weaker third, wound up the column like a rope.
		float wind=round_it*TAU-4.6*age+.62*h+(n.b-.5)*2.4+token;
		float fold=.72*sin(2.*wind)+.28*sin(wind+1.3);
		float grit=n.a-.5;
		float e=(n.r-.5)*1.05+(thread-.5)*.46+(n.g-.5)*.34+grit*.24+fold*.24;
		float u=h/TALL;
		// Birth from above and from below. The crown frays into the sky.
		float down=TALL*(1.-stage.y);
		float body=smoothstep(down-1.3,down+.3,h+(n.r-.5)*2.2);
		float climb=stage.y*3.4;
		body=max(body,(1.-smoothstep(climb,climb+1.3,h))*smoothstep(0.,.2,stage.y));
		body*=1.-smoothstep(.68-.30*stage.z,1.-.12*stage.z,u+(n.r-.5)*.36+(thread-.5)*.12);
		// The crown opens: thinner and lighter toward its end.
		float open=smoothstep(.55,.95,u);
		// Death: first thin, then torn along its threads, a little earlier near the ground.
		float tear=stage.w*1.68-.38-.20*u;
		float held=smoothstep(tear-.10,tear+.36,thread*.55+n.r*.45);
		float rest=smoothstep(stage.w*1.25-.25,stage.w*1.25,n.r*.7+thread*.3)*(1.-stage.w*stage.w);
		float dc=(1.-smoothstep(.58,1.08,r/(core*(1.+e*.46))))*body*held*(1.-stage.w);
		float ks=r/(rim*(1.+e*.62));
		float ds=(1.-smoothstep(.58,1.,ks))*(.14+1.35*smoothstep(.26,.74,n.r*.50+thread*.34+.08+fold*.18+grit*.16))*body*rest*held;
		float dw=smoothstep(.56,.84,thread*.62+n.r*.38)*(1.-smoothstep(.95,1.40,r/rim))*smoothstep(.5,2.,h)*body*rest*held;
		float sc=dc*6.4/core*(.70+.60*n.r)*(1.-.72*open);
		float so=ds*2.5/rim+dw*.6/rim;
		// At the ground: a rolling collar, a flat skirt flung outward, the breaking wall.
		float sf=0.;
		if(h<slab){
			float hg=h-(shore(q)+tide_radius-lift);
			float rf=length(q-c*.5);
			float breath=.35+.65*stage.x;
			vec2 roll=vec2((rf-1.25*breath-1.1*stage.w)/(1.22*breath+.7*stage.w),(hg-.28)/((.86+.42*stage.y)*(1.-.5*stage.w)));
			float collar=1.-length(roll)+(n.r-.5)*1.05+fold*.20+(thread-.5)*.62+(n.g-.5)*.40+grit*.42;
			sf=smoothstep(.02,.72,collar)*mix(3.1,2.3,wet)*stage.x;
			float reach=skirt*mix(.40,1.,stage.x)*(.86+.34*(n.b-.5)+.14*fold);
			float sheet=exp(-max(0.,hg)*4.2)*(1.-smoothstep(.45,1.,rf/reach));
			sf+=sheet*(.12+1.6*smoothstep(.40,.84,thread*.55+n.r*.30+n.g*.15))*1.15*stage.x;
			float band=(rf-front.x)/(.42+.13*front.x);
			float wave=1.-abs(band)*.75-hg/(.95+.6*n.r)+(n.r-.5)*1.3+(n.g-.5)*.5+grit*.4;
			sf+=smoothstep(.0,.8,wave)*1.25*front.y;
			// No flat lid where the ground layers end.
			sf*=rest*smoothstep(-.12,.05,hg)*(1.-smoothstep(slab-.75,slab-.05,h));
		}
		float sigma=(sc+so+sf)*thick*smoothstep(.8,4.2,at);
		if(sigma<.004)continue;
		// How much dust lies between here and the sun, reckoned on round sections
		// that fade like a bell: then the sum along the way has a closed form.
		vec2 m=v*(1.-.55*e);
		float along=dot(m,sway);
		float off=dot(m,m)-along*along;
		float outer=exp(-off/(rim*rim*.62))*smoothstep(1.2,-1.2,along/rim);
		float inner=exp(-off/(core*core*.80))*smoothstep(1.3,-1.3,along/core);
		float shade=exp(-(outer*1.0+inner*2.1)*body/low*.66-sf*.10);
		// And the billow itself: a lump is bright where the sun meets it.
		float beyond=textureLod(air,vec3(turned(v+sway*.34,-gale_spin(h)*(beat.z>.5?beat.x:beat.y)),(h+.30*sun.y)*.80-1.5*(beat.z>.5?beat.x:beat.y))*.285+(beat.z>.5?slip_a:slip_b),0.).r;
		float lump=clamp(.5+(n.r-beyond)*2.6,0.,1.);
		float share=sc/(sc+so+sf);
		vec3 ink=mix(mix(rim_tone,foot_tone,sf/(sc+so+sf)),core_tone,sqrt(share));
		// Deep grooves between the strands.
		ink*=(.50+.52*thread+.34*n.g+.30*grit)*mix(.50,1.14,smoothstep(-.75,.55,fold+(n.g-.5)*.7));
		float hollow=mix(1.,.58,share)*(.42+.70*smoothstep(.22,.74,n.r));
		vec3 lit=sun_col*shade*(.22+1.25*lump)*(1.+silver*(1.-share)*2.)+fill*hollow*(.72+.28*u+.45*open);
		// Moonlight on dust is cool and never less than a grey one can read.
		lit=mix(lit,(lit*1.5+vec3(.020,.026,.040)*hollow)*vec3(.82,1.,1.30),night);
		// At dusk the sun side burns and all the rest is a dark shape before the sky.
		float side=clamp(shade*1.25-.12,0.,1.)*(1.-share*.8);
		lit*=mix(vec3(1.),mix(vec3(.36,.37,.52),vec3(.66,.72,.86),side),dusk);
		lit*=1.-.16*wet*(1.-share);
		float a=1.-exp(-sigma*dt);
		sum+=tau_left*a*ink*lit;
		tau_left*=1.-a;
	}
	// The ground right under it lies in its shade.
	float mass=1.-tau_left;
	if(go&&grounded&&tau_left>.05){
		vec3 p=eye+ray*wall;
		float rf=length(p.xz-gale_axis(.6)*.5);
		float dim=.56*(1.-smoothstep(.2,3.4,rf))*stage.x*(1.-stage.w)*(1.-.6*wet)*(1.-smoothstep(1.2,2.4,p.y));
		mass+=tau_left*dim;
	}
	// The mean of the four, but never across the outline of somebody in the dust.
	vec4 air4=vec4(sum,mass);
	vec4 slope=dFdxFine(air4);
	if(abs(dFdxFine(edge))<.35)air4+=slope*(.5-odd.x);
	slope=dFdyFine(air4);
	if(abs(dFdyFine(edge))<.35)air4+=slope*(.5-odd.y);
	mass=clamp(air4.a,0.,1.);
	// Never quite shut: people and roofs inside stay visible.
	ALPHA=mass*.975;
	ALBEDO=mix(max(air4.rgb,vec3(0.))/max(mass,1e-4),haze.rgb,1.-exp(-length(eye)*haze.a));
	if(ALPHA<.004)discard;
}
