shader_type spatial;
// Grass, flowers, ferns, reeds, leaves and pebbles of the shared maps. For the eye
// alone. All colour is worked out per corner, so a pixel costs next to nothing.
// UV: x part (0 leaf, 1 bloom, 2 wood or stone, 3 a pad of snow), y how far up. UV2: x open to the sky, y a number of its own.
// INSTANCE_CUSTOM: place on the chart, number of its colour, phase. COLOR: the ground it stands on (a
// painted model: its tint), and its rank for thinning. Grass takes its colour from there.
render_mode cull_disabled, world_vertex_coords, diffuse_lambert, specular_disabled;
#include "res://land_air.gdshaderinc"
global uniform float tide_radius;
global uniform vec4 forest_weather;
global uniform vec4 forest_gale;
global uniform vec4 bounce;
#include "res://flora_root.gdshaderinc"
uniform sampler2D trample:filter_linear,repeat_disable,hint_default_black;
uniform sampler2D skin:source_color,filter_linear_mipmap_anisotropic;
uniform bool grey=false;     // the red picture of the stone model is granite in the game (landscape.gdshader)
uniform vec4 peak_stone=vec4(0.); // the stone of the peaks, as in landscape.gdshader
uniform float bloom_own=1.;  // how much a bloom keeps of its own colour
uniform bool painted=false;  // a model with a picture of its own: stones and fallen trees
uniform vec4 climate;
uniform vec3 turf_sun;
uniform float keep=.4;
uniform float sway=1.;
uniform float flat_light=.7; // how much a leaf is lit like the ground it stands on
uniform float glow=0.;
uniform float shine=1.;
uniform float mottle=0.;     // 1: every leaf picks its own colour, for fallen leaves
uniform vec3 leaf_a=vec3(.2);
uniform vec3 leaf_b=vec3(.2);
uniform float own=0.;        // how much of its own colour, the rest is the ground
uniform float tip=1.3;       // how much lighter than the ground it ends
uniform float foot=.82;      // how light its lower end is, next to the ground
uniform float foot_own=0.;   // how much of its own dark colour the foot has: on snow it must not begin white
uniform float spare=0.;      // share of the leaves one plant or another goes without
uniform float bloom_share=1.; // so many of the plants wear their blooms
uniform float span=.85;      // up to here the colour of the ground climbs
uniform vec3 blooms[6];
uniform int bloom_count=1;   // 0: ears in the tone of the grass
uniform float snow_hold=.8;
varying vec3 pigment;
varying vec3 light_n;
varying float crown;
varying float ember;
void vertex(){
	vec3 root=MODEL_MATRIX[3].xyz;
	vec2 c=INSTANCE_CUSTOM.xy;
	vec3 eye=MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
	vec3 ground=vec3(0.);
	vec2 grown=in_view(root,VIEW_MATRIX,PROJECTION_MATRIX)?root_growth(c,root,eye,COLOR.a,keep,ground):vec2(0.);
	pigment=vec3(0.);light_n=vec3(0.,1.,0.);crown=0.;ember=0.;
	if(grown.x<=0.)VERTEX=vec3(0.);
	else{
		vec3 up=root/tide_radius;
		float k=painted?.5:UV.y;
		vec3 arm=(VERTEX-root)*grown.x;
		vec3 n=normalize(NORMAL);
		vec3 east=normalize(vec3(up.z,0.,-up.x)+vec3(.00001));
		vec3 south=cross(east,up);
		// Each part stands on the ground right under it, also on a slope.
		vec2 away=vec2(dot(arm,east),dot(arm,south));
		float lift=ground.x+dot(away,ground.yz);
		if(sway>0.){
			// One front of wind after the other rolls over the land.
			vec2 trade=normalize(forest_weather.zw+vec2(.0001));
			float wave=sin(dot(c,trade)*.62-forest_weather.x*1.45+1.7*sin(dot(c,vec2(-trade.y,trade.x))*.21)+INSTANCE_CUSTOM.w);
			float shiver=sin(dot(c,vec2(-2.4,2.3))+forest_weather.x*3.5+UV2.y*6.);
			vec2 bend=trade*((.20+.45*forest_weather.y)*(.55+.6*wave)+.05*shiver);
			vec3 gale=up*tide_radius-forest_gale.xyz;
			bend+=vec2(dot(gale,south),-dot(gale,east))*forest_gale.w*.5*(1.-smoothstep(.1,4.,length(gale)));
			// Feet press it down, seen only from near by.
			vec3 push=vec3(0.);
			if(distance(eye,root)<34.)push=textureLod(trample,c/vec2(256.,128.)+.5,0.).rgb;
			bend+=push.b*(push.rg-.5)*2.;
			float high=dot(arm,up);
			arm+=(east*bend.x+south*bend.y)*high*k*sway;
			arm-=up*high*k*min(.8,.35*dot(bend,bend)*sway+.6*push.b);
			crown=.5+.5*wave;
		}
		if(spare>0.&&fract(UV2.y*17.3+INSTANCE_CUSTOM.w*9.1)<spare)arm=vec3(0.);
		VERTEX=root+arm+up*lift;
		// Lit like the slope it stands on: a leaf darker than its ground reads as a thorn.
		vec3 ground_n=normalize(up-east*ground.y-south*ground.z);
		float away_v=distance(eye,root);
		float afar=painted?0.:smoothstep(34.,66.,away_v);
		float level=painted?0.:smoothstep(8.,17.,away_v)*step(.6,flat_light);
		vec3 lit=normalize(mix(n,ground_n,max(max(flat_light,afar),level)));
		light_n=mat3(VIEW_MATRIX)*lit;
		NORMAL=lit; // the shadow of the land is looked up along it: a stray one puts a leaf into the shade of its own slope
		if(painted)pigment=mix(COLOR.rgb,peak_stone.rgb*2.9,peak_stone.a*smoothstep(1.1,2.1,ground.x));
		else{
			vec3 soil=COLOR.rgb;
			vec3 self=mix(leaf_a,leaf_b,fract(INSTANCE_CUSTOM.w*7.31));
			vec3 high=mix(soil*tip*vec3(1.05,1.,.88),self,own);
			vec3 leaf=mix(mix(soil*mix(foot,max(foot,1.14),level),self*.42,foot_own),high,smoothstep(-.05,span,k))*(.88+.24*UV2.y);
			// The front of the wind runs over the grass as a pale wave.
			leaf*=1.+.24*(crown-.5)*(.6+forest_weather.y)*step(.5,sway);
			if(UV.x>.5){
				int i=int(mod(INSTANCE_CUSTOM.z+floor(mottle*UV2.y*7.99),float(max(1,bloom_count))));
				vec3 petal=bloom_count>0?mix(soil,blooms[i],bloom_own*(1.-.80*smoothstep(17.,42.,away_v))):high*1.12;
				if(UV.x<1.5&&fract(INSTANCE_CUSTOM.w*23.7)>bloom_share)petal=high;
				if(UV.x>1.5)petal=mix(soil,self,own)*(.72+.5*UV2.y);
				if(UV.x>2.5)petal=mix(petal,vec3(.50,.57,.69)*1.02,climate.z);
				leaf=petal*mix(.62,1.10,k)*(.90+.20*UV2.y);
				ember=(UV.x<1.5?1.:0.)*glow;
			}
			leaf*=mix(mix(.66,1.,UV2.x),1.,max(afar,level));
			// From afar it is a tint of the land, never a sparkle.
			leaf=mix(leaf,soil,afar*.85);
			pigment=leaf;
		}
		pigment=mix(pigment,vec3(.014,.012,.011),grown.y*.9);
		float top=clamp(dot(normalize(mix(n,up,.35)),up),0.,1.);
		if(!painted)pigment=mix(pigment,vec3(.50,.57,.69)*(.82+.3*UV2.y),climate.z*snow_hold*smoothstep(.35,.95,k*.75+.35*top)*UV2.x);
		crown=painted?k:mix(k,.70,smoothstep(8.,17.,distance(eye,root))*step(.6,flat_light));
	}
}
void fragment(){
	vec3 n=normalize(light_n);
	NORMAL=n;
	vec3 c=pigment;
	if(painted){
		vec3 coat=texture(skin,UV).rgb;
		if(grey)coat=mix(coat,vec3(1.)*(.10+1.05*dot(coat,vec3(.45,.45,.1))),.88);
		c*=coat;
		float top=dot(n,normalize(mat3(VIEW_MATRIX)*normalize((INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz)));
		c=mix(c,vec3(.50,.57,.69),climate.z*snow_hold*smoothstep(.25,.7,top));
	}
	c*=mix(vec3(1.),vec3(.62,.70,.80),climate.w*.45*(1.-climate.z));
	ALBEDO=c;
	// Light through the leaves, most against the sun.
	vec3 sun=mat3(VIEW_MATRIX)*turf_sun;
	float lobe=clamp(.53-.47*dot(VIEW,sun),0.,1.);
	float graze=1.-clamp(dot(n,VIEW),0.,1.);
	EMISSION=c*vec3(1.08,1.04,.66)*bounce.rgb*(.05+lobe*lobe*(.20+.38*graze))*(.3+.9*crown)*shine*(1.-climate.x)*(1.-.7*climate.w);
	EMISSION+=c*vec3(.046,.068,.14)*climate.x;
	EMISSION+=c*ember*2.4;
	ROUGHNESS=.94;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
