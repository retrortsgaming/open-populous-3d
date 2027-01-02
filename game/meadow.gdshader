shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
#include "res://land_air.gdshaderinc"
#include "res://grass_color.gdshaderinc"
#include "res://turf_mix.gdshaderinc"
uniform bool look_ground=false;
uniform sampler2D map_grassland:repeat_enable,filter_linear_mipmap;
uniform float spring;
uniform float view_range=9.;
uniform float proximity=1.;
uniform vec3 turf_sun;
uniform sampler2D grain_table : repeat_enable,filter_linear;
global uniform float tide_radius;
global uniform vec4 forest_weather;
global uniform vec4 forest_gale;
global uniform vec4 bounce;
uniform sampler2D field : filter_linear,repeat_enable;
uniform sampler2D currents : repeat_enable,filter_linear_mipmap;
uniform sampler2D trample : filter_linear,repeat_disable,hint_default_black;
uniform sampler2D aftermath_map : repeat_enable,filter_linear,hint_default_black;
uniform bool aftermath_live=false;
uniform sampler2D lay_map : filter_linear,repeat_disable,hint_default_black;
uniform vec4 aftermath_fade;
uniform vec2 centre;
uniform vec4 climate;
uniform bool wild;
uniform vec4 villages;
uniform vec2 basin;
uniform vec3 tint=vec3(1.);
uniform vec2 sites[20];
uniform int site_count=0;
// In a shared match: where the way from each site leads.
uniform vec2 yards[20];
uniform bool yard_ways=false;
varying vec3 pigment;
varying float crown;
varying vec3 root_normal;

vec3 jitter(vec2 cell){
	vec3 z=fract(cell.xyx*vec3(.1031,.1030,.0973));
	z+=dot(z,z.yzx+33.33);
	return fract((z.xxy+z.yzz)*z.zyx);
}
void vertex(){
	// No rotation towards the viewer. Keep the world origin phase-locked as
	// cells leave the outer feathered band and wrap around into it.
	float stride=wild?.204:.207;
	vec2 cell=floor(centre/stride)+vec2(float(INSTANCE_ID%128),float(INSTANCE_ID/128))-64.;
	vec3 rand0=jitter(cell);
	vec3 r=jitter(cell+VERTEX.z*vec2(8.67,53.42));
	float k=VERTEX.y;
	float ang=6.283*rand0.z+VERTEX.z*2.400+.86*r.z;
	vec2 fan=vec2(cos(ang),sin(ang));
	vec2 m=(cell+.5+.96*(rand0.xy-.5))*stride+fan*(wild?.032:.041);
	float frost=smoothstep(.01,.42,climate.z);
	// Deep snow leaves a few dry tufts standing, only seen from near by.
	// Their blades are drawn together, so each tuft grows from one root.
	float bristle=0.;
	if(frost>0.){
		vec2 nest=m*.72;
		vec3 lot=jitter(floor(nest)+7.);
		vec2 off=(fract(nest)-.28-.44*lot.yz)/.72;
		bristle=step(.80,lot.x)*(1.-smoothstep(.20,.46,length(off)+.10*rand0.y))*(1.-smoothstep(9.,15.,view_range));
		m-=off*.80*step(.001,bristle);
	}
	vec2 uv=(m+vec2(.25))/vec2(256.,128.)+.5;
	float h=textureLod(field,uv,0.).x;
	vec2 dx=vec2(1./512.,0.);
	vec2 dy=vec2(0.,1./256.);
	vec2 incline=vec2(textureLod(field,uv+dx,0.).x-textureLod(field,uv-dx,0.).x,
		textureLod(field,uv+dy,0.).x-textureLod(field,uv-dy,0.).x);
	float grade=length(incline);
	float growth=smoothstep(.39,.89,h)*(1.-smoothstep(.19,.49,grade));
	growth*=1.-smoothstep(7.7,12.25,distance(m,centre));
	growth*=proximity*mix(1.,bristle,frost)*(1.-climate.y*.65);
	// Nothing green stands in a hearth or where its stones lie.
	vec2 bare=textureLod(lay_map,(m*4.+vec2(512.5,256.5))/vec2(1024.,512.),0.).ga;
	growth*=(1.-smoothstep(.10,.34,bare.x))*(1.-smoothstep(.20,.55,bare.y));
	vec2 lane=abs(m-basin);
	if(length(lane)<19.)growth*=smoothstep(.78,1.96,abs(lane.x-lane.y));
	if(growth>.001){
		for(int i=0;i<site_count;i++){
			vec2 delta=m-sites[i];
			vec2 dir=(yard_ways?yards[i]:(sites[i].x<0.?villages.xy:villages.zw))-sites[i];
			float f=clamp(dot(delta,dir)/max(.01,dot(dir,dir)),0.,1.);
			growth*=smoothstep(.55,1.21,length(delta-f*dir))*smoothstep(1.11,1.74,length(delta));
		}
	}
	vec2 atlas=m/vec2(256.,128.)+.5;
	vec3 residue=vec3(0.);
	if(aftermath_live){
		vec4 stamp=max(vec4(0.),textureLod(aftermath_map,atlas,0.)-aftermath_fade);
		growth*=1.-smoothstep(.025,.36,max(stamp.g,max(stamp.a,.47*stamp.r)));
		residue=stamp.rgb;
	}
	vec3 push=textureLod(trample,atlas,0.).rgb;
	vec2 u=m/tide_radius;
	vec3 up=vec3(sin(u.x)*cos(u.y),-sin(u.y),cos(u.x)*cos(u.y));
	vec3 east=vec3(cos(u.x),0.,-sin(u.x));
	vec3 south=cross(east,up);
	vec2 a=vec2(dot(m,vec2(.787,.617)),dot(m,vec2(-.617,.787)))+h*vec2(.125,-.29);
	vec4 bed=textureLod(currents,a*vec2(.047,.037),0.);
	vec4 row=textureLod(currents,(a+(bed.rg-.50)*.235)*vec2(.163,.237),0.);
	// Shallow grazing runs alternate with islands of taller growth.
	// Use independent local colour and density so green turf can stay clear.
	vec4 hollow=textureLod(currents,a*vec2(.34,.26)+.092*bed.ba,1.1);
	float tuft=.16*bed.b+.36*row.g+.14*row.a+.34*hollow.b;
	float rosette=smoothstep(.279,.513,tuft+.112*(rand0.y-.5));
	growth*=rosette*(.91+.15*hollow.r);
	float stem=wild && VERTEX.z==5. && rand0.z>.70 && row.g>.45?1.:0.;
	float len=mix(.077,.165,r.x)*(.7+.43*rand0.y)*(wild?1.07:.96)+.061*stem;
	float width=mix(.009,.017,r.y)*(wild?1.07:1.);
	float gust=sin(dot(m,vec2(1.04,.39))+3.1*bed.b+.61*row.g-forest_weather.x*1.72);
	float shiver=sin(dot(m,vec2(-2.41,2.38))+forest_weather.x*3.43+rand0.z);
	vec2 gust_dir=forest_weather.zw*(.19+.23*gust+.097*shiver+forest_weather.y*(.47+.28*gust));
	vec3 gale=up*tide_radius-forest_gale.xyz;
	gust_dir+=vec2(dot(gale,south),-dot(gale,east))*forest_gale.w*(1.-smoothstep(.1,4.,length(gale)));
	vec2 bend=fan*(.33+.44*r.y)+gust_dir+push.b*(push.rg-.5)*2.5;
	vec2 shift=len*(bend*k*k+fan*.086*k)+vec2(-fan.y,fan.x)*width*VERTEX.x;
	float foot=-.024-abs(grade)*.027;
	float tip=len*(1.-.85*push.b)*(1.-.19*min(1.,length(gust_dir)));
	VERTEX=up*(tide_radius+h+foot+growth*k*(tip-foot))+(east*shift.x+south*shift.y)*growth;
	// Keep slopes and the underside of two-sided foliage in the same
	// light as the soil. Blade tips catch a little more of the low sun.
	vec3 ground_n=normalize(up-east*incline.x-south*incline.y);
	NORMAL=ground_n;
	root_normal=mat3(VIEW_MATRIX)*ground_n;
	vec3 radial=up*tide_radius;
	vec2 swale=vec2(dot(radial,vec3(.845,.0,.535)),.98*radial.y-.195*radial.z);
	vec2 grain=swale*.264+.42*(bed.rg-.5)+.058*(row.rg-.5);
	vec2 fx=fract(grain);
	float loam=textureLod(grain_table,(floor(grain)+fx*fx*(3.-2.*fx)+.5)/1024.,0.).r;
	float dry=smoothstep(.30,.69,.52*loam+.25*bed.b+.16*bed.g+.07*row.a);
	float sod=.63*bed.r+.18*bed.a+.19*row.b;
	float md=.57*row.g+.43*row.b;
	vec3 base=field_color(bed,row,field_sun(bed,row),field_turf(bed,row),md,.0,spring);
	base=field_moisture(base,dry,1.-smoothstep(.31,.77,grade),sod,spring)*tint;
	base*=1.+.15*(loam-.5)+gust*(.032+.046*forest_weather.y)*row.g;
	if(look_ground){
		vec2 turned=vec2(dot(a,vec2(.799,.602)),dot(a,vec2(-.602,.799)));
		vec4 wide=textureLod(map_grassland,turned*.079+.045*(bed.rg-.5),2.);
		vec3 green;vec3 straw;
		vec3 share=turf_mix(bed,row,wide,.5,loam,grade,0.,spring,green,straw);
		base=(green*tint*share.x+straw*mix(vec3(1.),tint,.5)*share.y)/max(.05,share.x+share.y)*(1.12+gust*.06);
		growth*=smoothstep(.12,.5,share.x+share.y);
	}
	float autumn=smoothstep(.0,.86,climate.y);
	base=mix(base,vec3(.292,.146,.039)*(.82+.38*md),autumn*.81);
	base=mix(base,vec3(.315,.238,.118)*(.78+.44*md),frost*.9);
	base*=mix(vec3(1.),vec3(.55,.65,.78),climate.w*.74);
	if(!look_ground)base=mix(base,field_honey(bed,row,autumn)*tint,.22+.09*autumn);
	float warm=.57*bed.a+.25*row.g+.18*r.z;
	vec3 herb=base*mix(vec3(.76,.97,.8),vec3(1.11,1.056,.93),warm);
	herb*=mix(.691,1.127,k)*(.959+.087*rand0.x);
	vec3 bloom=mix(vec3(.56,.307,.034),vec3(.721,.618,.376),smoothstep(.39,.60,row.a));
	bloom=mix(bloom,vec3(.253,.34,.586),smoothstep(.58,.78,bed.r));
	float head=stem*smoothstep(.36,.88,k)*(1.-autumn)*(1.-climate.w*.36);
	herb=mix(herb,bloom,head*.78);
	pigment=mix(base,herb,proximity)*(.99-.179*push.b);
	crown=k;
}
void fragment(){
	NORMAL=normalize(root_normal);
	ALBEDO=pigment;
	vec3 sun=mat3(VIEW_MATRIX)*turf_sun;
	float lobe=clamp(.53-.47*dot(VIEW,sun),0.,1.);
	float graze=1.-clamp(dot(NORMAL,VIEW),0.,1.);
	float wrap=clamp(.76+.63*dot(NORMAL,sun),0.,1.);
	float shine=(.033+lobe*lobe*(.151+.34*graze))*wrap;
	EMISSION=pigment*vec3(1.025,1.04,.64)*bounce.rgb*(shine*(.48+.64*crown))*(1.-climate.x)*(1.-.75*climate.w)*(1.-climate.y);
	ROUGHNESS=.96;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
