shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;
global uniform float tide_radius;
uniform sampler2D field:filter_linear,repeat_enable;
uniform sampler2D curl_tex:filter_linear_mipmap,repeat_enable;
uniform sampler2D depth_map:hint_depth_texture,filter_nearest,repeat_disable;
uniform vec2 anchor;
uniform vec2 forward_axis;
uniform vec4 climate;
uniform vec3 sun;
uniform float breadth;
uniform float variant;
uniform float phase_time;
uniform float left;
uniform float density=1.;
uniform bool red=false;
vec3 normal_at(vec2 p){
	vec2 ll=p/tide_radius;
	return vec3(sin(ll.x)*cos(ll.y),-sin(ll.y),cos(ll.x)*cos(ll.y));
}
float altitude(vec2 p){
	return textureLod(field,p/vec2(256.,128.)+.5+.5/vec2(512.,256.),0.).r;
}
vec2 crosswise(vec2 d){return vec2(-d.y,d.x);}
float smooth_depth(vec2 uv,vec3 p,mat4 ip,float soft){
	float d=textureLod(depth_map,uv,.0).x;
	vec4 projected=ip*vec4(uv*2.-1.,d,1.);
	return smoothstep(.0,soft,p.z-projected.z/max(.000001,projected.w));
}
vec3 sky_tint(float lit){
	vec3 day=mix(vec3(.66,.805,.89),vec3(1.05,1.,.845),lit);
	day=mix(day,vec3(.476,.618,.71),.63*climate.w);
	return mix(day,vec3(.139,.225,.36),climate.x);
}
#include "wind_shape.gdshaderinc"
#include "tidefield.gdshaderinc"
#include "wave_shape.gdshaderinc"
uniform bool water=false;
uniform vec3 disc;
uniform float dusk;
uniform int blocked=0;
varying vec4 tint;
varying vec2 shape;
varying vec2 fleck;
float salt(float a){
	vec3 z=fract(vec3(a)*vec3(.1231,.1153,.1637));
	z+=dot(z,z.zyx+37.89);
	return fract((z.x+z.y)*z.z);
}
void vertex(){
	float id=VERTEX.z+1.;
	float u=VERTEX.x*2.-1.;
	float v=VERTEX.y;
	float t=phase_time;
	float a=salt(id+.53);
	float b=salt(id+211.64);
	float c=salt(47.84+id);
	float e=salt(331.17+id);
	float f=salt(127.998+id);
	float opacity=.0;
	fleck=vec2(.0,id);
	vec3 dye=vec3(1.);
	vec3 point;
	float wind=phase_time+variant;
	vec2 right=crosswise(forward_axis);
	if(water){
		// Even coverage across the ridge. Jitter within the distribution,
		// independent of particle height and lifespan.
		float side=2.*fract(.618033989*id+.061*(a-.5))-1.;
		float width=side*breadth;
		float envelope=smoothstep(.15,.83,t)*smoothstep(.0,1.37,left);
		float side_factor=1.-smoothstep(.617,1.,abs(side));
		float base=altitude(anchor+right*width);
		int lane=clamp(int(round(side*5.))+5,0,10);
		float open=(blocked&(1<<lane))!=0?.0:1.;
		vec4 motion=roll(width,t,base);
		vec2 lip=curl_point(motion);
		float advance=motion.z;
		float forward;
		float altitude0;
		vec3 offset=vec3(.0);
		float k=.0;
		if(id<=199.){
			// A coherent fan of falling foam shears away from the curling
			// lip. Strands narrow, fragment and disappear as they plunge.
			k=fract(e+t*(.99+.721*c));
			float progress=.334*k*k+v*(.112+.296*b+.197*k);
			float bud=smoothstep(.25,.78,.5+.5*sin(width*3.1+t*2.99+variant));
			bool tuft=e<.47;
			vec2 crest=crest_point(motion,tuft?.312+.211*a:.294+.69*a);
			float curve=progress*progress;
			float tear=.143*sin(t*4.74+width*3.1+v*1.47+f*TAU);
			float spread=.076+.253*c;
			width+=.63*(f-.5)*progress+tear*progress;
			// A strip turning edge-on must dissolve before the quad folds
			// into a thin, bright triangle. Scatter across its moving spine.
			vec3 sheet_side=INV_VIEW_MATRIX[0].xyz+INV_VIEW_MATRIX[1].xyz*(f-.5)*.51;
			offset=sheet_side*u*spread*(.651+.49*v);
			float plunge=.152*sin(t*5.63+side*3.36*breadth+e*TAU)-.247*v;
			forward=crest.x-.042+progress*(.73+.676*b)+.162*tear-.75*curve;
			altitude0=crest.y+.101-(crest.y+.33)*curve-.24*progress*motion.y+plunge;
			opacity=(.398+.459*motion.y)*(.58+.42*f)*sin(k*PI);
			if(tuft){
				spread=(.13+.237*b)*(.567+.641*k);
				float spout=.119+.17*bud+.29*f;
				float climb=.167*k+v*(.14+.26*f);
				altitude0=crest.y-.077+spout*sin(k*PI)-climb*climb*2.24-.15*v;
				forward=crest.x+.128+.447*k+.337*climb;
				offset=sheet_side*u*spread;
				opacity=(.347+.51*bud)*sin(k*PI);
			}
			fleck.x=2.;
		}else if(id<=255.){
			// Low turbulent rush follows the plunging wall.
			k=fract(c+t*(1.12+.929*b));
			forward=lip.x-.41+.59*k;
			altitude0=lip.y*(.856-.63*k*k)+.21*sin(k*PI)+.061;
			float spread=(.216+.34*f)*(.66+.81*k)*side_factor;
			offset=(INV_VIEW_MATRIX[0].xyz*u+INV_VIEW_MATRIX[1].xyz*((v-.5)*1.7+.24*u))*spread;
			opacity=(.229+.327*b)*sin(k*PI)*(.61+.39*motion.y);
			fleck.x=1.;
		}else if(id<=395.){
			// Reuse part of the old mist budget for short fans kicked up
			// along the foot. Each strip spans an arc of the same jet.
			float hit=smoothstep(-1.38,-.072,reach)*(1.-smoothstep(.172,2.19,reach));
			float shoal=smoothstep(-.436,.033,base)*(1.-smoothstep(.136,.764,base));
			float burst=max(hit,.763*shoal);
			k=fract(e+t*(1.572+.716*c));
			float age=.836*k;
			float speed=.627+.628*b;
			float lateral=(a-.5)*(.817+1.09*c);
			float crest=.188+.216*f+(.207+.398*b)*burst;
			forward=.037+.342*c+age*(speed-.336*age);
			width+=lateral*age;
			altitude0=.051+4.*crest*age*(1.-age);
			vec3 top=normalize(MODEL_MATRIX[3].xyz);
			vec3 across=normalize(vec3(top.z,.0,-top.x)+vec3(.00001));
			vec3 along=cross(across,top);
			vec2 thrust=forward_axis*(speed-.672*age)+right*lateral;
			vec3 velocity=across*thrust.x+along*thrust.y+top*(4.*crest*(1.-2.*age));
			vec3 rib=cross(INV_VIEW_MATRIX[2].xyz,velocity);
			float spread=(.037+.083*e)*(.53+.47*sin(v*PI))*(1.-.41*k);
			// Keep one tangent for the entire strip. Bending the two sides
			// separately turns a jet inside out when the view crosses its arc.
			offset=velocity*((v-.5)*.328*k)+rib*inversesqrt(dot(rib,rib)+.128)*u*spread;
			opacity=(.372+.452*burst+.176*motion.y)*sin(k*PI);
			fleck.x=3.;
		}else if(id<=574.){
			// The wind tears thin mist off the back of the crest while
			// the front curls forward. Fade each droplet before recycling.
			k=fract(e+t*(1.06+.71*c));
			float birth=t-k*(.12+.293*f);
			float top=roll(width,birth,base).x;
			float release=.22+.53*c;
			forward=release-(1.14+.92*e)*k-.56*b*k*k;
			width+=(f-.5)*k*.72;
			altitude0=top+.068+(.39+.72*a)*k-.924*k*k+.074*sin(t*6.33+width*4.32);
			float spread=(.141+.359*f)*(.47+1.062*k)*side_factor;
			vec3 mist_wind=INV_VIEW_MATRIX[0].xyz*u+INV_VIEW_MATRIX[1].xyz*((v-.5)*1.271+u*.67*(e-.5));
			offset=mist_wind*spread;
			opacity=(.171+.276*b)*sin(k*PI);
			fleck.x=1.;
		}else{
			k=fract(f+t*(1.9+.351*c));
			float k0=clamp(k-v*(.016+.039*c),.0,1.);
			altitude0=motion.x+.693*(.31+b)*sin(k0*PI)-1.09*k0*k0;
			forward=.17-1.973*e*k0;
			width+=u*(.009+.011*b)*(.29+.71*sin(v*PI))+(.5-c)*.89*k0;
			opacity=.746*sin(k*PI);
		}
		float slope=altitude(anchor+right*(width+.64))-altitude(anchor+right*(width-.64));
		float drift=clamp(-slope*.53,-.42,.42)+side*.47;
		float bore=smoothstep(.193,.817,motion.w);
		if(fleck.x>2.5){
			// The root stays in the foam. Let surviving jets retreat with
			// the head once the push has run its final distance inland.
			float spent=1.-smoothstep(.0,1.34,left);
			forward+=bore*(.336-.93*spent);
			altitude0+=bore*(.239-.186*spent);
		}else{
			forward=mix(forward,.416+.671*forward,bore);
			altitude0=mix(altitude0,.331+.677*altitude0+.229*e,bore);
		}
		vec2 chart=anchor+forward_axis*(forward+advance)+right*(width+drift*motion.w);
		vec3 normal=normal_at(chart);
		float bed=altitude(chart);
		float ground=mix(max(.0,base),max(.0,bed),.49+.44*motion.w);
		ground+=swell(normal,bed)*mix(.97,.56,smoothstep(.04,1.3,altitude0));
		point=normal*(tide_radius+ground+.062+altitude0)+offset;
		opacity*=side_factor*open*envelope;
		dye=mix(vec3(.498,.76,.811),vec3(.869,1.014,1.147),c)*sky_tint(.791);
		float facing=clamp(.489-.51*dot(normalize(CAMERA_POSITION_WORLD-point),disc),.0,1.);
		float gleam=(.057+.63*facing*facing)*(.283+.894*c)*(1.-climate.w)*(1.-climate.x);
		dye+=mix(vec3(1.,.876,.617),vec3(1.,.442,.101),dusk)*gleam;
		if(id<=199.)opacity*=.72;
		opacity*=1.-(fleck.x>2.5?.163:.627)*smoothstep(.19,.85,motion.w);
		opacity*=1.-.841*smoothstep(1.57,2.64,bed)*bore;
	}else{
		// Near-ground maelstrom. None of these strips are planar sprites.
		// The tuft, its wake and the loose debris share the same wind.
		bool intake=id<=64.;
		bool wisp=id>64.&&id<=162.;
		bool solid=id>162.;
		bool twig=id>235.;
		float lifetime=.481+b*.412;
		float active=fract(t*lifetime+f);
		float cursor=clamp(active-(solid?.0:v*(intake?.195:.147)),.0,1.);
		float layer=1.43+1.69*c;
		float turn=a+wind_turns(t,layer)+.079*sin(7.*cursor+3.46*f);
		if(!solid)turn-=v*(intake?.117+.093*e:.113+.097*e);
		float h=.0;
		float r=.0;
		float y=.0;
		float gain=.0;
		float w=.0;
		float age=12.74*t+7.61*c;
		float envelope=smoothstep(.03,.59,t)*smoothstep(.078,.984,left);
		float scatter=.73+.446*sin(7.21*t+a*TAU+15.37*cursor);
		if(intake){
			// Air flows inward and lifts dust where it meets the foot.
			r=(.71+.28*e)*breadth*(1.-smoothstep(.0,1.31,cursor))+.19;
			h=.099*cursor*cursor;
			y=.061+.217*c+.451*cursor*cursor+.061*scatter;
			w=(.076+.224*b)*(.29+.71*sin(v*PI));
			gain=.281+.218*e;
			fleck.x=-1.;
		}else if(wisp){
			// Thin torn wisps travel beyond the edge of the wide cloud.
			h=cursor*(.35+.681*b);
			r=wind_width(h,layer,t)+(.09+.516*e)+.437*(1.-smoothstep(.0,.32,h));
			y=wind_height(h,layer,t)+.031;
			w=(.083+.187*e)*(.617+.65*h)*(.31+.69*sin(v*PI));
			gain=.15+.2*c;
			fleck.x=-1.;
		}else{
			// Individual strips of bark and leaves rise then flutter down.
			float arch=sin(PI*cursor);
			h=arch*(.247+.451*b);
			r=(.437+1.017*e)*(1.-.39*arch)+1.86*h*h+.69*cursor*cursor;
			y=.05+wind_height(h,layer,t)+.057*scatter;
			w=twig?.017+.026*b:.04+.046*c;
			gain=.982;
			fleck.x=twig?-3.:-2.;
		}
		vec2 swirl=wind_radial(turn,h,t);
		vec2 drift=wind_center(h,t);
		vec2 delta=swirl*r+drift;
		float surface=altitude(anchor+delta);
		float dry=smoothstep(-.17,.296,surface);
		vec3 n=normal_at(anchor);
		vec3 east=vec3(cos(anchor.x/tide_radius),.0,-sin(anchor.x/tide_radius));
		vec3 south=cross(east,n);
		vec3 radial=east*swirl.x+south*swirl.y;
		vec3 blade=cross(radial,n);
		float phase=sin(age+variant);
		vec3 tip=(radial*(.71-.431*h)+n*(.53+.27*phase))*u*w;
		if(solid){
			vec3 stiff=normalize(blade*sin(age*.69)+n*cos(age*.69)+radial*.381);
			vec3 axis=normalize(cross(stiff,radial)+vec3(1e-8));
			vec3 across=radial*cos(age)+axis*phase;
			float chord=twig?.163+.296*b:.149+.144*a;
			float profile=twig?.27+.29*(1.-v)+.42*sin(v*PI):.031+.969*sin(v*PI);
			tip=stiff*(v-.5)*chord+across*u*w*profile;
			if(!twig)tip+=n*w*(.49*abs(u)+.738*sin(v*PI));
			else tip+=axis*w*(.72*v*sin(7.*v+3.1*e)+.62*u*(v-.5));
			gain*=.37+.63*smoothstep(-.07,.26,altitude(anchor));
		}
		point=wind_spot(delta,h,y)+tip;
		vec3 dust=mix(vec3(.284,.614,.767),vec3(.749,.513,.269),dry);
		vec3 wood=mix(vec3(.127,.224,.036),vec3(.417,.173,.046),twig?1.:e*.49);
		wood=mix(wood,vec3(.663,.456,.177),climate.y*.67);
		dye=mix(dust,wood,solid?1.:.0);
		if(wisp)dye=mix(dye,vec3(.767,.811,.873),.3*smoothstep(.0,.58,h));
		dye=mix(dye,vec3(.78,.89,.93),climate.z*(solid?.36:.87));
		float lit=clamp(.467+.39*dot(sun,radial),.0,1.);
		dye*=sky_tint(lit)*(.55+.35*scatter+.34*lit);
		dye+=climate.x*mix(vec3(.061,.098,.139),vec3(.08,.063,.029),twig?1.:0.)*(.65+.35*phase);
		float soft=smoothstep(.0,.227,active)*(1.-smoothstep(.627,1.,active));
		opacity=soft*envelope*gain;

	}
	tint=vec4(dye,opacity);
	shape=vec2(u,v);
	VERTEX=point-MODEL_MATRIX[3].xyz;
}
void fragment(){
	float lateral=1.-smoothstep(.09,1.,abs(shape.x));
	float tip=sin(shape.y*PI);
	float thick=texture(curl_tex,shape*vec2(.144,.411)+phase_time*.041).r;
	float soft=smooth_depth(SCREEN_UV,VERTEX,INV_PROJECTION_MATRIX,.14);
	float coverage=lateral*(.36+.64*tip)*(.74+.52*thick);
	vec3 plane=normalize(cross(dFdx(VERTEX),dFdy(VERTEX))+vec3(1e-12));
	float facing=abs(dot(plane,normalize(VERTEX)));
	if(fleck.x>.5){
		vec2 domain=shape*vec2(.43,.551)+fleck.y*.467;
		float n=texture(curl_tex,domain+phase_time*vec2(.117,-.607)).r;
		float p=texture(curl_tex,domain*1.813+.217*n+phase_time*vec2(.266,-.761)).r;
		float jet=1.-smoothstep(.067,.864,abs(shape.x)+.417*(n-.5));
		float fan=sin(shape.y*PI)*jet;
		coverage=fan*smoothstep(.183,.876,.47*n+.63*p);
		if(fleck.x>2.5){
			float thread=1.-smoothstep(.044,.841,abs(shape.x)+.224*(n-.5));
			coverage=thread*tip*smoothstep(.193,.747,.63*n+.47*p);
		}else if(fleck.x>1.5){
			float speck=texture(curl_tex,domain*vec2(4.23,2.4)+.43*p+phase_time*vec2(.17,-2.36)).r;
			float falloff=smoothstep(.0,.32,shape.y)*(1.-smoothstep(.38,1.,shape.y));
			coverage=jet*falloff*smoothstep(.31,.91,.32*n+.41*p+.52*speck);
		}
	}
	float footprint=max(fwidth(shape.y)*1.48,fwidth(shape.x));
	if(water){
		coverage*=mix(1.,smoothstep(.017,.251,facing),fleck.x>1.5?.92:.52);
		if(fleck.x>1.5)coverage*=1.-smoothstep(.128,.42,footprint);
	}else if(fleck.x< -1.5){
		// Solid chips and pointed leaves stay visible against a bright sky.
		coverage=(1.-smoothstep(.61,1.,abs(shape.x)))*(.61+.39*tip);
		if(fleck.x< -2.5)coverage*=1.-smoothstep(.383,.5,abs(shape.y-.5));
	}else{
		vec2 flow=vec2(shape.x*.47,shape.y*.207)+fleck.y*.119;
		float shred=texture(curl_tex,flow+phase_time*vec2(.043,.16)).r;
		float torn=texture(curl_tex,flow*vec2(1.7,3.8)+phase_time*vec2(-.087,.39)+.119*shred).r;
		float wind=smoothstep(.287,.834,.53*shred+.57*torn+.079*thick);
		coverage=lateral*tip*(.079+.921*wind)*smoothstep(.039,.289,facing);
	}
	ALBEDO=tint.rgb;
	ALPHA=clamp(tint.a*soft*coverage*density,.0,.962);
}
