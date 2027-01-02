shader_type spatial;
// Build 45. Tufts for the command camera: two rings of world-anchored
// cells. A cell keeps its jitter for ever, reads the live height field, takes its
// colour from the ground under it and fades by height, never by alpha.
render_mode cull_disabled, diffuse_burley, specular_disabled;
#include "res://land_air.gdshaderinc"
#include "res://grass_color.gdshaderinc"
#include "res://turf_mix.gdshaderinc"
global uniform float tide_radius;
global uniform vec4 forest_weather;
global uniform vec4 forest_gale;
global uniform vec4 bounce;
uniform sampler2D field:filter_linear,repeat_enable;
uniform sampler2D currents:repeat_enable,filter_linear_mipmap;
uniform sampler2D grain_table:repeat_enable,filter_linear;
uniform sampler2D map_grassland:repeat_enable,filter_linear_mipmap;
uniform sampler2D trample:filter_linear,repeat_disable,hint_default_black;
uniform sampler2D aftermath_map:repeat_enable,filter_linear,hint_default_black;
uniform bool aftermath_live=false;
uniform sampler2D lay_map:filter_linear,repeat_disable,hint_default_black;
uniform vec4 aftermath_fade;
uniform float spring;
uniform vec3 turf_sun;
uniform vec4 climate;
uniform vec2 centre;
uniform float near_blades=0.;
uniform vec4 villages;
uniform vec2 basin;
uniform vec3 tint=vec3(1.);
uniform vec2 sites[20];
uniform int site_count=0;
// In a shared match: where the way from each site leads.
uniform vec2 yards[20];
uniform bool yard_ways=false;
uniform float stride=.44;
uniform int side_count=112;
uniform vec2 band=vec2(0.,24.);
uniform float size=1.;
varying vec3 pigment;
varying float crown;
varying vec3 root_normal;
varying float shimmer;
vec3 jitter(vec2 cell){
	vec3 z=fract(cell.xyx*vec3(.1031,.1030,.0973));
	z+=dot(z,z.yzx+33.33);
	return fract((z.xxy+z.yzz)*z.zyx);
}
void vertex(){
	vec2 cell=floor(centre/stride)+vec2(float(INSTANCE_ID%side_count),float(INSTANCE_ID/side_count))-float(side_count/2);
	vec3 r0=jitter(cell+vec2(17.,91.)*size);
	vec2 m=(cell+.5+.94*(r0.xy-.5))*stride;
	vec2 u=m/tide_radius;
	vec3 up=vec3(sin(u.x)*cos(u.y),-sin(u.y),cos(u.x)*cos(u.y));
	float away=distance(m,centre);
	float growth=smoothstep(band.x-3.,band.x+1.,away+2.4*(r0.z-.5))*(1.-smoothstep(band.y-7.,band.y,away+4.*(r0.z-.5)));
	if(band.x<1.)growth=1.-smoothstep(band.y-5.,band.y,away+3.*(r0.z-.5));
	growth*=mix(1.,smoothstep(7.2,11.6,away),near_blades);
	// Skip everything the lens cannot see before the first texture read.
	vec4 clip=PROJECTION_MATRIX*(VIEW_MATRIX*vec4(up*(tide_radius+1.),1.));
	vec3 eye=MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
	if(clip.w<.2||abs(clip.x)>clip.w*1.08+.8||abs(clip.y)>clip.w*1.12+1.4||dot(eye-up*(tide_radius+3.),up)<0.)growth=0.;
	growth*=(1.-smoothstep(.02,.40,climate.z));
	pigment=vec3(0.);crown=0.;root_normal=vec3(0.,1.,0.);shimmer=0.;
	if(growth>.01){
		vec2 uv=(m+vec2(.25))/vec2(256.,128.)+.5;
		float h=textureLod(field,uv,0.).x;
		vec2 dx=vec2(1./512.,0.);vec2 dy=vec2(0.,1./256.);
		vec2 incline=vec2(textureLod(field,uv+dx,0.).x-textureLod(field,uv-dx,0.).x,textureLod(field,uv+dy,0.).x-textureLod(field,uv-dy,0.).x);
		float grade=length(incline);
		growth*=smoothstep(.40,.72,h)*(1.-smoothstep(.34,.60,grade));
		vec2 lane=abs(m-basin);
		if(length(lane)<19.)growth*=smoothstep(.78,1.96,abs(lane.x-lane.y));
		// Nothing grows on the floor of a house.
		growth*=1.-smoothstep(.20,.55,textureLod(lay_map,(m*4.+vec2(512.5,256.5))/vec2(1024.,512.),0.).a);
		if(growth>.01)for(int i=0;i<site_count;i++){
			vec2 delta=m-sites[i];
			vec2 dir=(yard_ways?yards[i]:(sites[i].x<0.?villages.xy:villages.zw))-sites[i];
			float f=clamp(dot(delta,dir)/max(.01,dot(dir,dir)),0.,1.);
			growth*=smoothstep(.50,1.05,length(delta-f*dir))*smoothstep(1.15,1.80,length(delta));
		}
		vec2 atlas=m/vec2(256.,128.)+.5;
		if(aftermath_live){
			vec4 stamp=max(vec4(0.),textureLod(aftermath_map,atlas,0.)-aftermath_fade);
			growth*=1.-smoothstep(.025,.36,max(stamp.g,max(stamp.a,.47*stamp.r)));
		}
		if(growth>.01){
			vec2 a=vec2(dot(m,vec2(.787,.617)),dot(m,vec2(-.617,.787)))+h*vec2(.125,-.29);
			vec4 bed=textureLod(currents,a*vec2(.047,.037),0.);
			vec4 row=textureLod(currents,(a+(bed.rg-.50)*.235)*vec2(.163,.237),0.);
			vec2 turned=vec2(dot(a,vec2(.799,.602)),dot(a,vec2(-.602,.799)));
			vec4 wide=textureLod(map_grassland,turned*.079+.045*(bed.rg-.5),2.);
			vec3 radial=up*tide_radius;
			vec2 swale=vec2(dot(radial,vec3(.845,.0,.535)),.98*radial.y-.195*radial.z);
			vec2 grain=swale*.264+.42*(bed.rg-.5)+.058*(row.rg-.5);
			vec2 fx=fract(grain);
			float loam=textureLod(grain_table,(floor(grain)+fx*fx*(3.-2.*fx)+.5)/1024.,0.).r;
			vec3 green;vec3 straw;
			vec3 share=turf_mix(bed,row,wide,.5,loam,grade,0.,spring,green,straw);
			// Tufts stand in drifts with mown lawns between them, never everywhere.
			float drift_v=smoothstep(.31,.54,.44*wide.b+.30*row.g+.26*bed.b+.16*(r0.x-.5)+.10*share.y);
			growth*=drift_v*(share.x*.92+share.y*1.05);
			if(growth>.05){
				vec3 r1=jitter(cell*1.7+VERTEX.z*vec2(8.67,53.42));
				float k=VERTEX.y;
				float ang=6.283*r0.z+VERTEX.z*2.400+.8*r1.z;
				vec2 fan=vec2(cos(ang),sin(ang));
				float tall_v=mix(.17,.34,r1.x*r1.x)*(.92+.32*share.y)*size*(.75+.5*r0.y);
				float width=mix(.022,.040,r1.y)*size;
				// One rolling front of wind, eight metres long, moving downwind.
				vec2 trade=normalize(forest_weather.zw+vec2(.0001));
				float wave=sin(dot(m,trade)*.80-forest_weather.x*1.55+2.1*bed.b+.8*row.g);
				float shiver=sin(dot(m,vec2(-2.41,2.38))+forest_weather.x*3.6+r0.z*5.);
				float force=.26+.62*forest_weather.y;
				vec2 bend=trade*(force*(.55+.60*wave)+.07*shiver)+fan*(.20+.42*r1.y);
				vec3 east=vec3(cos(u.x),0.,-sin(u.x));
				vec3 south=cross(east,up);
				vec3 gale=radial-forest_gale.xyz;
				bend+=vec2(dot(gale,south),-dot(gale,east))*forest_gale.w*(1.-smoothstep(.1,4.,length(gale)));
				vec3 push=textureLod(trample,atlas,0.).rgb;
				bend+=push.b*(push.rg-.5)*2.5;
				growth*=1.-.72*push.b;
				vec2 root=fan*.075*size*(.35+r1.z);
				vec2 shift=root+tall_v*bend*k*k*growth+vec2(-fan.y,fan.x)*width*VERTEX.x*sqrt(growth);
				float lift=tall_v*k*growth*(1.-.22*min(1.,length(bend)));
				// A few cells in warm drifts carry flowers.
				float patch_v=smoothstep(.51,.66,bed.r*.6+row.a*.4);
				float bloom=step(.80-.42*patch_v-.10*spring,r0.x)*step(VERTEX.z,2.5)*share.x*patch_v*(1.-climate.y)*(1.-.5*climate.w);
				lift+=bloom*k*.085*growth;
				if(bloom>.2&&k>.5)shift+=vec2(-fan.y,fan.x)*VERTEX.x*.034;
				VERTEX=up*(tide_radius+h-.02+lift)+east*shift.x+south*shift.y;
				vec3 ground_n=normalize(up-east*incline.x-south*incline.y);
				NORMAL=ground_n;
				root_normal=mat3(VIEW_MATRIX)*ground_n;
				vec3 base=(green*tint*share.x+straw*mix(vec3(1.),tint,.5)*share.y)/max(.05,share.x+share.y);
				float autumn=smoothstep(.0,.86,climate.y);
				base=mix(base,vec3(.300,.190,.092),autumn*.72);
				base*=mix(vec3(1.),vec3(.55,.65,.78),climate.w*.74);
				vec3 tip_c=base*mix(mix(vec3(2.05,1.72,1.15),vec3(2.70,2.05,1.25),r0.y),mix(vec3(1.42,1.34,1.02),vec3(1.78,1.52,1.10),r0.y),clamp(share.y,0.,1.));
				// Bent backs of the leaves flash paler as the front passes.
				tip_c*=1.+(.16+.20*forest_weather.y)*wave;
				vec3 colour=mix(base*.50,tip_c,smoothstep(.0,1.,k));
				vec3 petal=mix(vec3(.46,.39,.22),vec3(.60,.34,.04),step(.44,bed.g));
				petal=mix(petal,vec3(.34,.20,.50),step(.54,row.b));
				colour=mix(colour,petal,bloom*smoothstep(.72,.96,k));
				pigment=mix(base,colour,min(1.,growth*1.6));
				crown=k;
				shimmer=.5+.5*wave;
			}else VERTEX=vec3(0.);
		}else VERTEX=vec3(0.);
	}else VERTEX=vec3(0.);
}
void fragment(){
	NORMAL=normalize(root_normal);
	ALBEDO=pigment;
	vec3 sun=mat3(VIEW_MATRIX)*turf_sun;
	float lobe=clamp(.53-.47*dot(VIEW,sun),0.,1.);
	float graze=1.-clamp(dot(NORMAL,VIEW),0.,1.);
	float wrap=clamp(.76+.63*dot(NORMAL,sun),0.,1.);
	float shine=(.05+lobe*lobe*(.20+.40*graze))*wrap;
	EMISSION=pigment*vec3(1.10,1.06,.55)*bounce.rgb*(shine*(.30+.90*crown))*(1.-climate.x)*(1.-.75*climate.w)*(1.-climate.y);
	ROUGHNESS=.95;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
