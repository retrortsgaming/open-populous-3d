shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
global uniform float tide_radius;
global uniform vec4 forest_weather;
#include "res://tidefield.gdshaderinc"
#include "res://grass_color.gdshaderinc"
#include "res://ground_tools.gdshaderinc"
uniform sampler2D crowns : repeat_enable,filter_linear;
uniform vec4 hull_core[12];
uniform vec4 hull_axis[12];
uniform vec4 hull_frame[12];
uniform vec3 hull_dye[12];
uniform int hull_count=0;
uniform sampler2D grain_table : repeat_enable,filter_linear;
uniform sampler2D overcast : repeat_enable,filter_linear_mipmap;
uniform sampler2D currents : repeat_enable,filter_linear_mipmap;
uniform sampler2D map_escarpment : repeat_enable,filter_linear_mipmap;
uniform sampler2D map_scree : repeat_enable,filter_linear_mipmap;
uniform sampler2D map_riverpath : repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D map_grassland : repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D map_seabed : repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D map_ocean : repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D field : filter_linear,repeat_enable;
uniform vec4 villages=vec4(-32.,15.15,30.,-20.5);
uniform vec4 landmarks=vec4(-40.,3.,92.,0.);
uniform float domain=1.;
uniform float reflection_curve=.0118;
uniform vec3 turf_tint=vec3(1.);
// Shared maps: what covers the country. Sand, ash, fallen leaves, heather.
uniform vec4 land_dress=vec4(0.);
uniform sampler2D old_road : repeat_enable,filter_linear,hint_default_white; // caravan roads of a shared desert map (net/old_roads.gd)
uniform bool old_roads=false;
uniform float clock;
uniform int meadow_kind=0;
uniform sampler2D trample : filter_linear,repeat_disable,hint_default_black;
uniform sampler2D tracks:filter_nearest, repeat_disable;
uniform sampler2D aftermath_map : repeat_enable,filter_linear,hint_default_black;
uniform bool aftermath_live=false;
// What feet, fires and wind did to the ground (snow_lay.gd): ways, warmth, drifts.
uniform sampler2D lay_map : filter_linear,repeat_disable,hint_default_black;
uniform bool lay_live=false;
uniform float lay_body=0.; // heaps have a shape of their own only for a camera that is close
uniform float print_now=0.;
uniform vec4 aftermath_fade;
uniform vec3 sunlight;
uniform vec3 turf_sun;
uniform float dusk;
global uniform vec4 bounce;
uniform vec4 fault_axis;
uniform float heat;
uniform vec4 bridge_axis;
uniform float formed=-50.;
uniform float vapour;
uniform vec4 magma;
uniform vec2 marsh;
uniform vec4 climate;
uniform float eruption;
uniform float crater_lift=0.; // a higher mountain, shared maps "lift"
uniform float spring;
// A story scene on a rocky top: turf within this place (x, y, .45 x radius).
uniform vec3 lawn=vec3(0.,0.,-99.);
#ifdef SEA_SWELL
// The sky this water mirrors, sent by climate.gd from the colour script.
uniform vec3 sea_horizon=vec3(.45,.68,.88);
uniform vec3 sea_away=vec3(.40,.62,.82);
uniform vec3 sea_zenith=vec3(.03,.13,.38);
uniform vec3 sea_cloud=vec3(.9,.9,.9);
uniform vec3 sea_glint=vec3(1.);
uniform float sea_level=.8;
#endif
#ifdef NIGHT_SIDE
uniform sampler2D night_lights : repeat_enable,filter_linear,hint_default_black;
uniform float outside=0.;
#endif
#ifdef WET_LAND
uniform float soak=0.;
uniform vec3 wet_sky=vec3(.24,.30,.34);
#endif
#ifdef PLOT_GLAZE
// The soft green of before (look build_holo off): the picture that goes, the one
// that comes, and the corner of each on the map.
uniform sampler2D plots_old:filter_linear,repeat_disable,hint_default_black;
uniform sampler2D plots_new:filter_linear,repeat_disable,hint_default_black;
uniform vec4 plots_at=vec4(0.);
uniform float plots_span=256.;
uniform float plots_blend=1.;
uniform float plots_level=0.;
float plot_light(sampler2D plots,vec2 at){
	at.x-=plots_span*round((at.x-32.)/plots_span);
	vec2 uv=(at*4.+.5)/256.;
	// Four looks a little apart take the steps out of the quarter metres.
	vec2 e=vec2(.42,.17)/256.;
	return .25*(texture(plots,uv+e).r+texture(plots,uv-e).r+texture(plots,uv+vec2(-e.y,e.x)).r+texture(plots,uv+vec2(e.y,-e.x)).r);
}
#else
#include "res://build_light.gdshaderinc"
#endif
uniform vec2 sites[20];
uniform int site_count=0;
// In a shared match: where the way from each site leads.
uniform vec2 yards[20];
uniform bool yard_ways=false;
varying vec2 stir_there; // tidefield.gdshaderinc, stir_near_by()
varying vec3 rise;
varying float displacement;
varying vec2 coastline;
varying vec3 p;
varying float slope;
float height(vec2 uv){return textureLod(field,uv,0.0).r;}
float noise(vec2 q){
	// Evaluate the legacy cubic interpolant with a single filtered lookup.
	vec2 f=fract(q);
	return textureLod(grain_table,(floor(q)+f*f*(3.-2.*f)+.5)/1024.,0.).r;
}
// The same water ray is used for the sun, the wind-lit sky, actual
// displaced terrain and live skiff poses. No mirrored viewport or readback.
vec4 banks(vec2 m,vec3 normal,vec3 east,vec3 south,vec3 ray,float wobble){
	vec2 stride=vec2(dot(east,ray)/max(.33,length(normal.xz)),dot(south,ray));
	float climb=max(.048,dot(ray,normal));
	vec2 base=(m+.25)/vec2(256.,128.)+.5;
	vec2 direction=stride/vec2(256.,128.);
	float profile=-4.;
	float hit=.0;
	float woods=.0;
	float elev=.0;
	float reach=.41+.28*wobble;
	for(int i=0;i<6;i++){
		vec2 project=base+direction*reach;
		float y=textureLod(field,project,.0).r;
		float foliage=textureLod(crowns,project,.0).r;
		float peak=y+foliage*2.7;
		float altitude=climb*reach+reflection_curve*reach*reach;
		float body=peak-altitude;
		if(body>profile){
			hit=reach;
			profile=body;
			woods=foliage;
			elev=y;
		}
		if(body>.21||altitude>5.57)break;
		reach=reach*1.512+.375;
	}
	float cover=smoothstep(-.046,.145,profile);
	float green=smoothstep(.285,.78,elev+woods);
	vec3 stone=mix(vec3(.228,.165,.084),vec3(.039,.061,.018),green);
	stone=mix(stone,vec3(.169,.121,.092),smoothstep(1.63,2.7,elev));
	stone=mix(stone,vec3(.011,.026,.008),smoothstep(.028,.24,woods));
	stone=mix(stone,stone*vec3(1.66,1.02,.52),climate.y*.87);
	stone=mix(stone,vec3(.231,.311,.413)*(.97-.53*woods),climate.z);
	stone*=mix(vec3(1.),vec3(1.,.51,.19),dusk)*(.89+.31*wobble);
	stone*=1.-.75*climate.x-.18*climate.w;
	return vec4(stone,cover*(1.-smoothstep(6.,14.,hit)));
}
vec4 keel(vec3 point,vec3 ray,vec4 centre,vec4 beam,vec4 rig,vec3 dye,float hdist,float ripple0,float combing){
	vec3 delta=point-centre.xyz;
	if(dot(delta,delta)>38.)return vec4(.0);
	float opacity=length(rig.xyz);
	vec3 up=rig.xyz/max(.0001,opacity);
	vec3 side=normalize(cross(beam.xyz,up));
	vec3 forward=cross(up,side);
	vec3 p0=vec3(dot(delta,forward),dot(delta,up),dot(delta,side));
	vec3 line=vec3(dot(ray,forward),dot(ray,up),dot(ray,side));
	// From here on in the lines of the model: its carved head leads and looks to -x.
	p0.xz=vec2(.108*centre.w,.0)-p0.xz;
	line.xz=-line.xz;
	// Intersect the convex hull before testing the fabric plane.
	float k=max(.0,(.084*abs(beam.w)-p0.y)/max(.08,line.y));
	vec2 plane=(p0.xz+line.xz*k)/centre.w;
	float beam_ratio=max(.0001,length(beam.xyz));
	float belly=length(plane*vec2(1.19,6.17/beam_ratio));
	float shadow=1.-smoothstep(.76,1.1,belly);
	float sunlit=1.-smoothstep(.01,.162,abs(belly-.82));
	vec3 wood=mix(vec3(.018,.007,.003),vec3(.256,.108,.024),sunlit*.31);
	vec3 tint=wood;
	float alpha=shadow;
	if(abs(line.z)>.03){
		float t=-p0.z/line.z;
		vec2 p2=(p0.xy+t*line.xy)/vec2(centre.w,abs(beam.w));
		if(t>.0&&t<5.2){
			float over=abs(p2.x);
			float curve=smoothstep(.47,.882,over);
			float bottom=-.066+.301*curve;
			float top=.167+.115*curve;
			float board=(1.-smoothstep(.779,.941,over))*smoothstep(bottom-.041,bottom+.036,p2.y)*(1.-smoothstep(top-.019,top+.026,p2.y));
			float gunwale=1.-smoothstep(.004,.045,abs(p2.y-top+.042));
			vec3 dark=mix(wood,vec3(.35,.133,.026),gunwale*.581);
			tint=mix(tint,dark,board);
			alpha=max(alpha,board);
			vec2 local=p2-vec2(.0,.55135);
			// Haul the reflected foot with the mesh when a crew boards.
			float px=clamp((local.x-.079)/.695,-1.,1.);
			float yard=rig.w*(.294-.174*px*px-.036*px*px*px*px);
			float folded=local.y-yard*(1.-smoothstep(-.245,.678,local.y));
			local.y-=yard*(1.-smoothstep(-.245,.678,folded));
			float luff=local.x+.528-(local.y+.269)*.232;
			float foot=local.y+.269-(local.x+.528)*.047;
			float rim=.600-(local.x+.322)*.77-local.y;
			float hem=min(luff,min(foot,rim));
			float cloth=smoothstep(-.032,.038,hem);
			vec3 blue=beam.w>.0?vec3(.025,.092,.369):vec3(.414,.034,.018);
			if(dye.g>.0001)blue=dye*.42;
			float mark=length((local-vec2(-.114,.029))*vec2(5.1,4.78));
			float silk=(1.-smoothstep(.01,.051,hem))*.58;
			float curve0=1.-smoothstep(.07,.38,abs(mark-.417));
			silk+=.52*curve0;
			blue=mix(blue,vec3(.516,.305,.092),min(1.,silk));
			tint=mix(tint,blue,cloth);
			alpha=max(alpha,cloth);
		}
	}
	// Follow the cross-section of the actual skiff as it pitches. A pair
	// of fixed ellipses left both ends of a tipped hull floating free.
	vec3 rim_coord=p0/vec3(centre.w,abs(beam.w),centre.w*beam_ratio);
	if(abs(rim_coord.x)<1.16 && abs(rim_coord.z)<.274 && rim_coord.y>-.098 && rim_coord.y<.234){
		// Shape fitted to cuts through the hull from the keel to the rail.
		float cut=clamp(rim_coord.y,-.068,.094);
		float beam_half=.14+cut*(.566-3.78*cut);
		float section=(rim_coord.x-.002-.246*cut)*(1.31+cut*(16.63*cut-3.35));
		float square=section*section;
		float gap=abs(rim_coord.z)-beam_half*(1.-square*(.786+.214*square));
		// Current streaks and capillary foam slip along the timber. A
		// sine across the beam lit the whole side at once as the hull rose.
		float wobble=.59*sin(3.46*clock-11.*p0.x+1.06*combing)+.58*(ripple0-.5)+.72*(combing-.46);
		float press=smoothstep(-.046,.058,rim_coord.y);
		float lace=smoothstep(.204,.681,.675*combing+.325*ripple0);
		float curl=1.-smoothstep(.002,.021,abs(gap-.009-.007*wobble));
		float spill=1.-smoothstep(.004,.023,abs(gap-.033-.016*wobble-.013*press));
		float fringe=(.143+.69*lace+.107*press)*curl+(.374+.241*press)*lace*spill;
		fringe*=smoothstep(-.098,-.047,rim_coord.y)*(1.-smoothstep(.097,.234,rim_coord.y));
		tint=mix(tint,vec3(.633,.93,.91),min(1.,fringe));
		alpha=max(alpha,min(1.,fringe));
	}
	float mask=1.-smoothstep(1270.,1936.,hdist);
	tint*=mix(vec3(1.),vec3(1.,.58,.26),dusk)*(1.-.67*climate.x-.21*climate.w);
	return vec4(tint*(.74+.34*ripple0),alpha*mask*opacity*(.81+.16*ripple0));
}
void vertex(){
	vec3 u=normalize(VERTEX);
	vec2 atlas=vec2(fract(UV.x+.5)-.5,UV.y-.5)*domain;
	vec2 uv=atlas+.5+.5/vec2(512.,256.);
	float h=height(uv);
	coastline=vec2(h,max(h,0.));
	vec2 dx=vec2(1./512.,0.);vec2 dy=vec2(0.,1./256.);
	vec3 east=normalize(vec3(u.z,.0,-u.x)+vec3(.00001));
	vec3 south=cross(east,u);
	float du=max(height(uv+dx),0.)-max(height(uv-dx),0.);
	float dv=max(height(uv+dy),0.)-max(height(uv-dy),0.);
	slope=length(vec2(du,dv));
	p=u*tide_radius;
	NORMAL=normalize(u-(east*du+south*dv)*smoothstep(-.05,.2,h));
	float blanket=climate.z*smoothstep(.04,.55,h)*(1.-smoothstep(.2,.82,slope))*.033;
	if(lay_body>0.&&climate.z>.02&&h>.05){
		// Heaped snow has a body, a trodden way and a hearth lie lower.
		vec4 laid=textureLod(lay_map,(atlas*vec2(1024.,512.)+vec2(512.5,256.5))/vec2(1024.,512.),0.);
		blanket*=mix(1.,(1.-.62*laid.r)*(1.-smoothstep(.12,.42,laid.g)),lay_body);
		blanket+=lay_body*climate.z*(1.-smoothstep(.5,1.,slope))*(max(0.,laid.b-.502)*.150+min(0.,laid.b-.502)*.036)*(1.-laid.r)*(1.-smoothstep(.05,.3,laid.g));
		blanket*=1.-smoothstep(.35,.75,laid.a);
	}
	vec4 wave_field=tide_field(u,h);
	// The sea throws no shadow worth its price: there it just lies lower than any trough.
	vec4 stir=IN_SHADOW_PASS?vec4(stir_num>0&&h<-.002?-.35:0.):stir_field(u,h);
	rise=wave_field.yzw;
	stir_there=IN_SHADOW_PASS?vec2(0.,1.):stir_near_by(u,h);
	// Their slope is worked out for every pixel, in sea_stir.gdshaderinc.
	displacement=wave_field.x+stir.x;
	VERTEX=u*(tide_radius+max(h,0.)+blanket+displacement);
}
// Resolve the nearest four stamp centres, never bilinearly join neighbours.
// x: how deep this point is pressed, y: its lit rim, z: how trodden the snow is.
// A record: place, bearing and side in one number, second it was made, kind of
// foot and wear. globe.gd (_code, print_at) writes and reads the same.
// How much walking a spot has seen, 0-31.
float trodden(vec2 m,out vec4 four){
	vec2 grid=m*4.+vec2(512.,256.);
	vec2 base=floor(grid);
	vec2 part=grid-base;
	four=textureGather(tracks,clamp((base+1.)/vec2(1024.,512.),vec2(.001),vec2(.999)),3);
	if(four.x+four.y+four.z+four.w<.002)return 0.;
	vec4 worn=vec4(ivec4(four.wzxy*255.+.5)&ivec4(31));
	return mix(mix(worn.x,worn.y,part.x),mix(worn.z,worn.w,part.x),part.y);
}
// Drawn last in fragment(): there the loop costs next to nothing, in the
// middle of the snow it took .4 ms of a big fight.
vec2 boot_mark(vec2 m,float h,float feather,vec2 sun,vec4 four){
	vec2 grid=m*4.+vec2(512.,256.);
	vec2 base=floor(grid);
	vec2 part=grid-base;
	vec2 local_scale=vec2(max(.44,cos(m.y/tide_radius)),1.)*.25*(1.+max(0.,h)/tide_radius);
	vec2 result=vec2(0.);
	// The gathered look at all four cells comes from trodden().
	ivec4 seen=ivec4(four.wzxy*255.+.5);
	for(int j=0;j<4;j++,seen=seen.yzwx){
		int kind=seen.x>>5;
		if(kind==0)continue;
		vec2 cell=base+vec2(float(j%2),float(j/2));
		ivec4 mark=ivec4(texelFetch(tracks,clamp(ivec2(cell),ivec2(0),ivec2(1023,511)),0)*255.+.5);
		// Boot, the Navigator's, a child's, a paw; from five on those that stay.
		bool stays=kind>4;
		int foot=stays?(kind==5?1:kind-3):kind;
		float size=foot==1?.088:(foot==2?.114:(foot==4?.056:(stays?.080:.062)));
		float fresh=1.;
		if(!stays)fresh=1.-smoothstep(62.,146.,mod(print_now-float(mark.b),255.));
		else fresh=.86-.30*climate.w;
		if(fresh<.01)continue;
		int code=mark.r*256+mark.g;
		vec2 lies=(vec2(float(code/2160),float((code/72)%30))+.5)/17.-15./17.;
		vec2 delta=(grid-cell-lies)*local_scale;
		if(dot(delta,delta)>size*size*.52)continue;
		float a=float((code/2)%36)*.1745329252;
		vec2 along=vec2(cos(a),sin(a));
		vec2 uv=vec2(dot(delta,along),dot(delta,vec2(-along.y,along.x)))/size;
		float d;
		float deep=1.;
		if(foot==4){
			// Four toes in front of one pad.
			d=length((uv-vec2(-.17,0.))*vec2(1.,.86))-.25;
			d=min(d,length((uv-vec2(.30,.13))*vec2(.72,1.))-.105);
			d=min(d,length((uv-vec2(.30,-.13))*vec2(.72,1.))-.105);
			d=min(d,length((uv-vec2(.12,.31))*vec2(.72,1.))-.10);
			d=min(d,length((uv-vec2(.12,-.31))*vec2(.72,1.))-.10);
		}else{
			// One sole: heel, waist, broad ball and a round tip along a line that bends
			// inwards. No two steps are alike: a little width and depth of their own.
			float own=fract(float(code%977)*.0618);
			float t=clamp(uv.x+.5,0.,1.);
			float arch=(t-.40)*7.7;
			arch=exp(-arch*arch);
			float broad=.182+.018*own+.052*smoothstep(.35,.72,t)-.030*arch;
			float bend=.030*sin(t*3.6-.5)-.012;
			d=length(vec2(max(abs(uv.x-.01)-.51+broad,0.),uv.y*((code&1)==1?-1.:1.)-bend))-broad;
			// The arch presses less; ribs of the sole only from very near.
			deep=(.86+.24*own)*(1.-.20*arch);
			deep*=1.-.16*(1.-smoothstep(.05,.16,feather/size))*smoothstep(-.2,.6,sin(uv.x*44.))*(1.-smoothstep(-.09,-.03,d));
		}
		float edge=.034+feather/size;
		float press=1.-smoothstep(-edge,edge,d);
		float lip=(1.-smoothstep(.0,edge+.085,abs(d-.075)))*(1.-press);
		// The wall towards the sun lies in its own shade, the far one is lit.
		if(lay_body>0.){
			float turn=dot(normalize(delta+vec2(1e-5)),sun)*lay_body;
			press*=1.-.20*lay_body+.42*turn*smoothstep(-.26,.02,d);
			lip*=.72+.50*clamp(-turn,-1.,1.);
		}else lip*=.72;
		result=max(result,vec2(press*deep,lip)*fresh);
	}
	return result;
}

// Evaluate the same stone mass along the view ray and toward the sun.
// Top, cut face and cross cut overlap in local metres. The two vertical
// sections follow the bed angle. A fixed per-pixel LOD prevents shimmering
// when the ray changes step count across a bevel.
vec4 cliff_sample(vec3 xyz,vec3 weight,float lod){
	return textureLod(map_escarpment,xyz.xy,lod)*weight.z+
		textureLod(map_escarpment,xyz.zy+vec2(.427,.193),lod)*weight.x+
		textureLod(map_scree,xyz.xz+vec2(.152,.644),lod)*weight.y;
}
vec3 geology_frame(vec3 a,vec3 east,vec3 south,vec3 up){
	float x=dot(a,east),y=dot(a,south);
	return vec3(.823*x+.568*y,dot(a,up),.823*y-.568*x);
}
vec3 carved_normal(vec3 n,vec3 pos,float metres){
	vec3 dx=dFdx(pos),dy=dFdy(pos);
	vec3 r1=cross(dy,n),r2=cross(n,dx);
	float area=dot(dx,r1);
	vec3 diff=(r1*dFdx(metres)+r2*dFdy(metres))*sign(area)/max(1e-8,abs(area));
	return normalize(n-diff*inversesqrt(1.+.8*dot(diff,diff)));
}
void fragment(){
	float print_w=0.;
	vec4 print_four=vec4(0.);
	// The sea uses signed depth, but its mesh vertices stop at sea level.
	// Use the exposed face at mixed shore triangles to prevent water
	// from climbing halfway up even a nearly vertical bank.
	float h=mix(coastline.x,coastline.y,.47*smoothstep(.063,.44,coastline.y));
	// land that stands clear of the sea is land. Water no longer climbs
	// the triangles of a cliff, which drew the white saw teeth.
	if(look_shore)h=mix(coastline.x,coastline.y,smoothstep(.012,.085,coastline.y));
	vec2 m=vec2(fract(UV.x+.5)-.5,UV.y-.5)*(vec2(256.,128.)*domain);
	vec2 q=m*vec2(.973,1.022)+vec2(4.29,-7.39);
	float low=.5;
	float md=noise(q*3.1);
	vec2 pixel_m=fwidth(m);
	float resolve=1.-smoothstep(.013,.052,max(pixel_m.x,pixel_m.y));
	float fine=mix(.5,noise(q*19.),resolve);
	float sand=h+(md-.5)*.27+(fine-.5)*.18;
	float t=clock;
	// Use a single shore for both materials. The advancing crest heads
	// toward shallower signed depth, then climbs a few centimetres of
	// beach. Retreat takes longer and leaves a delayed wet line.
	vec3 shore_normal=NORMAL;
	float surf_foam=.0;
	float floe=.0;
	float swash=.0;
	float wet_lag=.0;
	// how far the last wave ran up, and how much film it left.
	float run_up=.05;
	float film_left=.0;
	float steep_shore=smoothstep(.50,.95,slope);
	// How much this spot is a trodden way, told by the land branch.
	float way_v=.0;
	float pixel_depth=clamp(.65*fwidth(h),.002,.073);
	vec2 footprint=pixel_m;
	float pixel_size=max(footprint.x,footprint.y);
	if(h>-.94 && h<.27){
		float shore_detail=1.-smoothstep(.012,.049,pixel_size);
		vec2 combing=vec2(dot(m,vec2(.571,.288)),dot(m,vec2(-.42,.834)));
		float level=log2(clamp(pixel_size*376.,1.,64.));
		vec4 froth=textureLod(currents,combing+vec2(.019,-.034)*t+.041*md,level);
		float beach_grain=(fine-.5)*shore_detail;
		float pocket=min(abs(froth.r-.54+.17*(froth.b-.5)),abs(.72*froth.g+.28*froth.a-.477));
		float threads=mix(.29,1.-smoothstep(.008,.066,pocket),shore_detail);
		float spray=smoothstep(.275,.722,.53*froth.a+.47*froth.b+.197*beach_grain);
		// Different swells in each cove, coherent across a few metres.
		// Smooth lobes are fully spent before each phase wraps.
		float set_wave=.5+.5*sin(dot(p,vec3(.481,.247,-.311))-.731*t+.29*froth.a);
		float cycle=fract(.308*t+dot(p,vec3(.074,.042,.062))+.133*set_wave
			+.103*(md-.5)+.067*(froth.b-.5)+.013*beach_grain);
		float rush=smoothstep(.123,.437,cycle)*(1.-smoothstep(.469,.954,cycle));
		float drain=smoothstep(.274,.52,cycle)*(1.-smoothstep(.62,.992,cycle));
		float shallow=(1.-smoothstep(.21,.813,slope))*(1.-climate.z);
		swash=rush*(.608+.392*set_wave);
		wet_lag=shallow*(.044*drain+.024*swash-.016)*(1.-smoothstep(.148,.218,h));
		float shore_depth=.05-h+clamp(.67*displacement,-.067,.131);
		float phase_front=fract(1.91*shore_depth+cycle+.071*(froth.a-.5));
		float white_edge=1.-smoothstep(.009,.081+pixel_depth*1.94,abs(phase_front-.294));
		float spent=smoothstep(.246,.362,phase_front)*(1.-smoothstep(.391,.803,phase_front));
		float tip=.106-swash*(.101+.057*shallow)+.039*(froth.b-.5)+.027*beach_grain;
		float fringe=1.-smoothstep(.004,.054+pixel_depth,abs(shore_depth-tip));
		float film=smoothstep(-.046-pixel_depth,.026+pixel_depth,shore_depth-tip);
		float sheet=1.-smoothstep(.042,.244,shore_depth);
		float aeration=.26+.45*spray+.29*threads;
		float breakers=white_edge*(.49+.51*spray)+spent*(.106+.482*threads)*aeration;
		float ebb=1.-smoothstep(.17,.91,shore_depth);
		float wash=.768*fringe+sheet*(.174+.387*threads)*(.55+.45*film);
		surf_foam=clamp(wash*aeration+breakers*ebb*(.447+.307*set_wave+.258*rush),.0,.95);
		surf_foam=mix(.235*sheet+.09*ebb,surf_foam,.28+.72*shore_detail);
		surf_foam*=1.-smoothstep(.067,.111+.038*shallow,h);
		if(look_shore){
			// Foam follows the height field, never the mesh: a bright lip where
			// the sheet stops, lace behind it, then clear water again.
			run_up=.046+(.088*swash+.010*(froth.b-.5)+.012*(md-.5))*(1.-steep_shore);
			film_left=max(drain*.85,swash)*shallow;
			float lip=h-run_up;
			vec4 net=textureLod(map_ocean,combing*.34+.05*froth.rg+vec2(.012,-.02)*t,max(0.,log2(max(.001,pixel_size*350.))));
			float lace=smoothstep(.20,.66,net.a+.34*(froth.b-.5));
			lace=mix(.36,lace,1.-smoothstep(.03,.12,pixel_size));
			float front=(1.-smoothstep(.003,.019+pixel_depth*.8,abs(lip+.006)))*(.50+.50*froth.b)*(.35+.65*rush+.25*drain);
			float behind=smoothstep(.008,-.022,lip)*(1.-smoothstep(.05,.34+.22*set_wave,-lip));
			float roller=1.-smoothstep(.02,.095+pixel_depth,abs(-h-.13-.34*fract(cycle+.42)));
			roller*=smoothstep(.0,.3,fract(cycle+.42))*(1.-smoothstep(.62,.98,fract(cycle+.42)))*smoothstep(.30,.62,froth.b+.25*set_wave);
			surf_foam=clamp(front*.85+behind*lace*(.26+.42*rush)+roller*(.30+.60*lace),0.,.94);
			surf_foam*=1.-smoothstep(run_up+.004,run_up+.030,h);
			// On a cliff the swell only laps at the foot.
			surf_foam*=1.-steep_shore*(.35+.4*froth.b);
		}
		// An anchored, uneven shelf of ice. Leave the waves on top.
		float ice_edge=h+.092+.35*(md-.5)+.131*beach_grain;
		floe=smoothstep(-.074-pixel_depth,.026+pixel_depth,ice_edge)*climate.z;
	}
	if(h<.05){
#ifdef SEA_SWELL
		#include "res://sea_swell.gdshaderinc"
#else
		#include "res://sea_look.gdshaderinc"
#endif
	}else{
		#include "res://ground_look.gdshaderinc"
	}
	// Keep the water/land branch invisible even on rapidly changing
	// coasts. Both sides meet at the same wet-sand and froth response.
	if(abs(h-.05)<.22){
		float feather=1.-smoothstep(.0,.057+.056*md+.103*smoothstep(.24,1.04,slope),abs(h-.05));
		vec3 wet=mix(vec3(.073,.104,.096),vec3(.193,.23,.184),fine*.52+swash*.38);
		vec3 rim_ice=vec3(.281,.392,.492)*(.66+.26*md+.19*fine);
		if(look_shore){
			// No grey halo: both sides meet in wet sand under a skin of water.
			feather*=.80;
			wet=mix(vec3(.118,.108,.078),vec3(.150,.190,.160),.45+.30*md)*(1.-.55*steep_shore);
		}
		vec3 margin=mix(wet,rim_ice,climate.z);
		margin=mix(margin,vec3(.505,.68,.717),surf_foam);
		ALBEDO=mix(ALBEDO,margin*.736,feather);
		EMISSION=mix(EMISSION,margin*(.139+.084*swash),feather);
		ROUGHNESS=mix(ROUGHNESS,.439,feather);
		SPECULAR=mix(SPECULAR,.186,feather);
		low=mix(low,md,feather);
		NORMAL=normalize(mix(NORMAL,shore_normal,feather));
	}
	if(t-formed<15. && distance(m,bridge_axis.xy)<5.4){
		vec2 local=m-bridge_axis.xy;
		float along=dot(local,bridge_axis.zw);
		float side=abs(dot(local,vec2(bridge_axis.w,-bridge_axis.z))+.137*sin(1.48*along));
		float a=smoothstep(0.,.42,t-formed-(along+5.)*.138)*(1.-smoothstep(4.,15.,t-formed));
		float f=noise(q*9.+vec2(.73*t,-.52*t));
		// Fade the wet ridge into the banks. Only low, freshly submerged edges whiten.
		a*=1.-smoothstep(3.2,5.25,length(local));
		a*=1.-smoothstep(.49,.70,h+.04*(md-.5));
		float tide=.035+.076*sin(t*3.1+along*1.8)+.072*(f-.5);
		float surf_line=1.-smoothstep(.075,.35,abs(h-tide));
		float wet=(1.-smoothstep(.96,1.34,side+md*.25))*a;
		float foam=(1.-smoothstep(.05,.4,abs(side-.94+.23*(f-.5)+.22*(md-.5))))*a*surf_line;
		ALBEDO=mix(ALBEDO,vec3(.16,.085,.029)*(.43+fine+.56*f),wet*.8);
		EMISSION+=vec3(.84,.966,1.)*foam*(.1+.73*f+.28*fine);
		// Exposed sand drains into a broken film. Its broad sheen leaves
		// the raised path readable when it crosses the sun's reflection.
		float silt=smoothstep(.05,.17,h);
		vec3 flecks=mix(vec3(.35,.25,.19),vec3(.163,.117,.086),silt);
		EMISSION+=flecks*smoothstep(.69,.86,.54*f+.46*fine)*wet;
		ROUGHNESS=mix(ROUGHNESS,mix(.22,.344+.121*md,silt),wet);
		SPECULAR=mix(SPECULAR,min(.198,SPECULAR),wet*silt);
	}
#ifdef WET_LAND
	// Soaked soil is darker and glossy; water stands on the flat six
	// per cent, with rings while it rains.
	if(soak>.004&&h>.07){
		float level_ground=1.-smoothstep(.03,.13,slope);
		vec4 dip=texture(currents,m*.137+vec2(.31,.74));
		float hollow0=smoothstep(.63,.69,.62*dip.b+.38*dip.r+.05*(md-.5));
		float pool=hollow0*level_ground*smoothstep(.25,.9,soak)*(1.-climate.z);
		float damp=soak*(1.-climate.z)*(.72+.28*dip.g);
		ALBEDO*=mix(1.,mix(.92,1.06,way_v),damp);
		ALBEDO=mix(ALBEDO,vec3(.020,.024,.024),pool*.82);
		float span2=dot(VERTEX,VERTEX);
		// Rain lays the grass down. Fine relief under a wet sheen glittered like foil.
		NORMAL=normalize(mix(NORMAL,shore_normal,damp*.78*(1.-smoothstep(.34,.70,slope))));
		vec3 flat_n=normalize(mat3(VIEW_MATRIX)*normalize(p));
		vec2 tilt=vec2(.0);
		if(pool>.02&&span2<460.){
			vec2 g0=m*2.6;vec2 cell=floor(g0);vec2 f0=g0-cell-.5;
			vec3 r0=fract(sin(vec3(dot(cell,vec2(127.1,311.7)),dot(cell,vec2(269.5,183.3)),dot(cell,vec2(419.2,371.9))))*43758.5453);
			float age=fract(clock*1.15+r0.z);
			vec2 d0=f0-(r0.xy-.5)*.5;
			float l=length(d0);
			float wave=sin((l-age*.46)*46.)*(1.-smoothstep(.0,.075,abs(l-age*.46)))*(1.-age);
			tilt=d0/max(.02,l)*wave*.55*climate.w*(1.-smoothstep(200.,460.,span2));
		}
		vec3 t0=normalize(cross(flat_n,vec3(.0,1.,.02)));
		NORMAL=normalize(mix(NORMAL,flat_n+t0*tilt.x+cross(flat_n,t0)*tilt.y,pool));
		float fres=pow(1.-clamp(dot(NORMAL,VIEW),.0,1.),3.);
		EMISSION+=wet_sky*(pool*(.035+1.15*fres)+damp*.075*(1.-pool)*(.35+fres*2.6))*(1.+tilt.x*2.);
		ROUGHNESS=mix(mix(ROUGHNESS,.66,damp*.85),.09,pool);
		SPECULAR=mix(SPECULAR,.42,max(pool,damp*.12));
	}
#endif
#ifdef NIGHT_SIDE
	// From outside: a warm band along the terminator, a faint blue night
	// in which the coast can still be read, and one warm point per home.
	if(outside>.001){
		vec3 out_n=normalize(p);
		float key0=dot(out_n,sunlight);
		float dark=1.-smoothstep(-.09,.10,key0);
		float band=smoothstep(-.13,-.01,key0)*(1.-smoothstep(.02,.20,key0));
		vec3 ground0=ALBEDO;
		ALBEDO=mix(ALBEDO,ALBEDO*vec3(1.28,.74,.46),band*.75*outside);
		// By day the sea keeps enough skylight to belong to its lit islets.
		EMISSION*=mix(1.,mix(.35,.12,climate.x),dark*outside);
		float land0=smoothstep(.02,.10,h);
		EMISSION+=mix(vec3(.0022,.0062,.0190),vec3(.0058,.0100,.0200)+ground0*vec3(.058,.084,.142),land0)*dark*outside;
		// The sun is behind the world at night: this crescent is its only light.
		EMISSION+=ground0*vec3(1.75,1.30,.92)*smoothstep(-.03,.42,key0)*outside*climate.x;
		float lamp0=texture(night_lights,(m+.25)/vec2(256.,128.)+.5).r;
		float glow0=lamp0*lamp0*.52+lamp0*.17;
		EMISSION+=vec3(1.,.40,.095)*glow0*outside*smoothstep(.12,.92,dark+.55*band);
	}
#endif
#ifdef PLOT_GLAZE
	if(plots_level>.001){
		float plot=mix(plot_light(plots_old,m-plots_at.xy),plot_light(plots_new,m-plots_at.zw),plots_blend);
		float edge=smoothstep(.04,.30,plot)*(1.-smoothstep(.34,.80,plot))*plots_level;
		plot=smoothstep(.02,.72,plot)*plots_level;
		// Water is bright by itself.
		float calm_sea=mix(.42,1.,smoothstep(-.05,.10,h));
		plot*=calm_sea;edge*=calm_sea;
		float grey=dot(ALBEDO,vec3(.30,.59,.11));
		float lush=smoothstep(.04,.34,(ALBEDO.g-ALBEDO.b)/max(ALBEDO.g,.02));
		ALBEDO=mix(ALBEDO,vec3(.130,.600,.250)*(.52+1.25*grey),min(.72,plot*mix(.42,.56,lush)+edge*mix(.14,.26,lush)));
		EMISSION+=vec3(.022,.108,.046)*(plot*mix(1.,1.30,lush)+edge*mix(.95,1.60,lush))*mix(1.,.36,climate.x)*mix(1.,.62,dusk);
	}
#else
	if(plots_level+plots_ring.w>.001){
		vec4 coat;
		vec3 shine;
		vec3 glass;
		plot_light(m,h,ALBEDO,VIEWPORT_SIZE.y,-VERTEX.z,-VERTEX.z*2./(PROJECTION_MATRIX[1][1]*VIEWPORT_SIZE.y),climate.x,dusk,climate.z,coat,shine,glass);
		ALBEDO=mix(ALBEDO*glass,coat.rgb,coat.a);
		EMISSION=EMISSION*(1.-.8*coat.a)+shine;
	}
#endif
	float limb=pow(1.-clamp(dot(normalize((VIEW_MATRIX*vec4(p,0.)).xyz),VIEW),0.,1.),4.);
#ifdef NIGHT_SIDE
	limb*=mix(1.,smoothstep(-.25,.35,dot(normalize(p),sunlight)),outside);
#endif
	EMISSION+=vec3(.029,.044,.065)*limb*(1.-.75*climate.x);
	EMISSION+=vec3(.174,.096,.073)*limb*bounce.w*(.76+.4*low);
	EMISSION+=ALBEDO*vec3(.046,.068,.14)*climate.x;

	if(print_w>.01){
		vec3 up_m=p*(1./tide_radius);
		vec3 east_m=normalize(vec3(up_m.z,.0,-up_m.x)+vec3(.00001));
		vec2 mark=boot_mark(m,h,min(.016,mix(max(footprint.x,footprint.y),.5*(footprint.x+footprint.y),lay_body)*.60),vec2(dot(turf_sun,east_m),dot(turf_sun,cross(east_m,up_m))),print_four);
		ALBEDO*=1.-vec3(.540,.470,.350)*print_w*mark.x;
		ALBEDO+=vec3(.060,.060,.052)*print_w*mark.y*(1.-.6*climate.x);
	}
}
