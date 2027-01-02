shader_type spatial;
// Build 45. Broad crowns, firs and undergrowth: dark cores under
// leaf cards whose normals follow the round of the crown, light through the
// edge, sky through the gaps.
render_mode cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx, alpha_to_coverage;
#include "res://land_air.gdshaderinc"
global uniform float tide_radius;
uniform sampler2D map:source_color,filter_linear_mipmap_anisotropic;
uniform sampler2D mineral:repeat_enable,filter_linear_mipmap_anisotropic;
uniform vec4 climate;
global uniform vec4 bounce;
global uniform vec4 amber_edge;
#include "res://sun_scatter.gdshaderinc"
#include "res://bough.gdshaderinc"
#include "res://canopy_wind.gdshaderinc"
uniform bool leaf=true;
uniform bool sight_mask=false;
// A falling tree keeps the numbers of the place where it stood: its hue and value come
// from there, and drawn from a moving place they flickered (timberfall.gd).
uniform vec3 fallen_seats[60];
instance uniform int fallen_base=0;
// 0 broad crown, 1 fir, 2 undergrowth
uniform int species=0;
uniform bool look_night=false;
// Above 0 leaves in autumn colours, below 0 the share of the wood that an ash fall has burnt bare.
uniform float turning=0.;
instance uniform vec3 sight_tint=vec3(1.0);
#ifdef ROOTED
// Small bushes and firs of the shared maps: the shader sets them on the ground.
#include "res://flora_root.gdshaderinc"
uniform float keep=.4;
uniform vec4 hue=vec4(0.); // colour of the leaves and how much of it
uniform float perch=.4;
uniform float laden=0.; // how much fresh snow lies on it, more than on the trees
#endif
varying vec3 bend;
varying flat vec4 plant;
varying vec4 card;
varying float sky_side;
void vertex(){
	if(sight_mask && COLOR.a<.02)VERTEX*=.00001;
	card=CUSTOM0;
	vec3 seat=fallen_tree?fallen_seats[min(59,fallen_base+INSTANCE_ID)]:MODEL_MATRIX[3].xyz;
	// Four calm random numbers per tree: hue, value, age and phase.
	plant=fract(sin(vec4(dot(seat,vec3(12.71,31.17,7.43)),dot(seat,vec3(26.95,18.33,24.61)),dot(seat,vec3(11.35,27.19,8.31)),dot(seat,vec3(42.67,5.13,19.7))))*vec4(437.58,218.31,391.17,157.71));
	if(turning<0. && card.g>.2 && plant.z<-turning*(species==1?.5:1.))VERTEX=vec3(0.);
	sway_crown(VERTEX,NORMAL,MODEL_MATRIX,MAIN_CAM_INV_VIEW_MATRIX[3].xyz,fallen_tree);
	if(card.g>.5){
		// Leaves shiver on their own twig, stronger in rain and storm.
		float t=forest_weather.x;
		float beat=sin(t*(3.1+2.3*card.b)+card.b*41.+plant.w*6.)*(.006+.016*forest_weather.y)*card.a;
		VERTEX+=NORMAL*beat;
	}
	if(fallen_tree)fallen_bend(VERTEX,NORMAL,INSTANCE_CUSTOM,MODEL_MATRIX);
	vec3 n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	sky_side=dot(normalize((MODEL_MATRIX*vec4(VERTEX,1.)).xyz),n);
	bend=(VIEW_MATRIX*vec4(n,0.)).xyz;
#ifdef ROOTED
	vec3 ground=vec3(0.);
	vec2 grown=in_view(MODEL_MATRIX[3].xyz,VIEW_MATRIX,PROJECTION_MATRIX)?root_growth(INSTANCE_CUSTOM.xy,MODEL_MATRIX[3].xyz,MAIN_CAM_INV_VIEW_MATRIX[3].xyz,COLOR.a,keep,ground):vec2(0.);
	VERTEX=(VERTEX+vec3(0.,perch,0.))*grown.x+vec3(0.,ground.x/length(MODEL_MATRIX[1].xyz),0.);
	if(grown.x<=0.)VERTEX=vec3(0.);
#endif
}
void fragment(){
	vec3 n=normalize(bend);
	float leafy=step(.2,card.g);
	float edge=1.;
	vec4 buds=vec4(.5);
	float spine=0.;
	if(card.g>.83){
		// Needles: a rib with drooping combs on both sides.
		float along=UV2.y*.5+.5;
		float across=abs(UV2.x);
		float comb=species==1?17.:11.;
		float px=fwidth(along*comb);
		float tooth=abs(fract(along*comb-across*1.25)-.5)*2.;
		tooth=mix(tooth,.5,smoothstep(.35,1.1,px));
		float taper=(1.-pow(along,2.4)*.86)*smoothstep(-.10,.22,along);
		edge=.5+(taper*(.66+.42*tooth)-across)*2.2;
		spine=1.-smoothstep(.0,.22,across);
		buds=vec4(.35+.5*tooth,.5+.3*spine,.45+.4*tooth,.4+.3*tooth);
	}else if(card.g>.5){
		buds=texture(mineral,UV);
		float r=length(UV2);
		// Whole leaves up to the rim, then only the ones that reach out.
		edge=.5+(buds.b*1.15+.30*buds.r-.30-smoothstep(.46,1.04,r)*1.05)*1.35;
	}else if(leafy>.5){
		buds=texture(mineral,UV*1.7+plant.xy);
	}
	vec3 c;
	float trans=0.;
	float rough=.86;
	if(leafy<.5){
		vec3 bark=species==1?vec3(.105,.060,.036):texture(map,UV).rgb*vec3(1.04,.90,.76)*1.35;
		c=bark*(.55+.45*card.r)*(.84+.3*plant.y);
		if(turning<0.)c=mix(c*vec3(.34,.33,.36),vec3(.150,.143,.145),.45*smoothstep(.35,.9,sky_side+.3*(card.r-.5)));
		rough=.92;
	}else{
		float sun_side=smoothstep(-.35,.85,sky_side);
		vec3 deep;vec3 fresh;
		if(species==1){
			deep=vec3(.012,.038,.027);
			fresh=mix(vec3(.036,.084,.042),vec3(.056,.094,.032),plant.x);
		}else if(species==2){
			deep=vec3(.020,.052,.018);
			fresh=mix(vec3(.062,.120,.026),vec3(.104,.136,.034),plant.x);
		}else{
			deep=mix(vec3(.018,.050,.020),vec3(.034,.052,.014),plant.x);
			fresh=mix(vec3(.052,.116,.030),vec3(.118,.142,.034),plant.x);
			// One crown in nine has turned early.
			fresh=mix(fresh,vec3(.190,.112,.026),smoothstep(.87,.93,plant.z)*.62);
			if(turning>0.){
				// Autumn: gold, orange and red crowns, a few still green.
				vec3 gold_v=mix(vec3(.330,.205,.030),vec3(.360,.120,.022),smoothstep(.30,.62,plant.z));
				gold_v=mix(gold_v,vec3(.265,.040,.022),smoothstep(.68,.86,plant.z));
				float turned_v=turning*smoothstep(.10,.22,plant.w);
				fresh=mix(fresh,gold_v,turned_v);
				deep=mix(deep,gold_v*.30,turned_v);
			}
		}
		float open=card.r;
		float light=clamp(open*.80-.06+.30*sun_side+.24*(card.b-.5)+.30*(buds.g-.5),0.,1.);
		c=mix(deep,fresh,smoothstep(.12,.98,light));
		c*=mix(.46,1.10,smoothstep(.05,.85,open))*(.80+.34*plant.y);
		c*=.70+.50*buds.a+.22*buds.g;
		c+=fresh*.55*spine*(1.-climate.z)*.4;
		// The underside of a clump keeps its cool.
		c*=mix(vec3(.80,.96,1.10),vec3(1.07,1.01,.90),smoothstep(-.2,.8,sky_side));
		trans=step(.5,card.g)*(.30+.70*open);
		vec3 thirsty=vec3(dot(c,vec3(.55,.62,.1)))*vec3(1.28,.80,.34);
		c=mix(c,thirsty,climate.y*(species==1?.45:.80));
		// Winter: summer green drains out of the broad crowns.
		vec3 bare=vec3(dot(c,vec3(.4,.5,.1)))*vec3(1.02,.92,.80);
		c=mix(c,bare,climate.z*(species==1?.22:.72));
		if(turning<0.){
			// What still lives is singed, with ash on its upper side.
			c=mix(c,vec3(dot(c,vec3(.4,.5,.1)))*vec3(.96,.84,.70)*.50,.80);
			c=mix(c,vec3(.105,.102,.106)*(.65+.6*buds.r),.62*smoothstep(.45,.95,sky_side+.22*(buds.r-.5)));
		}
	}
#ifdef ROOTED
	if(leafy>.5)c=mix(c,dot(c,vec3(.6,1.1,.3))*hue.rgb*(.75+.6*plant.x),hue.a*smoothstep(.1,.5,card.r));
#endif
	// The per-tree tint only shifts value. Hue comes from the crown itself.
	c*=mix(.80,1.14,smoothstep(.30,.60,dot(COLOR.rgb*sight_tint,vec3(.34,.40,.26))));
	c*=1.-climate.w*.22;
	float snow=climate.z*smoothstep(.40,.80,sky_side+.26*(buds.r-.5)+.18*card.r)*(leafy>.5?(species==1?.62*smoothstep(.35,.95,card.a):1.):.35);
#ifdef ROOTED
	snow=max(snow,climate.z*laden*leafy*smoothstep(.10,.55,sky_side+.22*(buds.r-.5)+.15*card.r));
#endif
	c=mix(c,vec3(.50,.57,.69)*(.80+.24*buds.r),snow*.94);
	ALBEDO=c;
	NORMAL=n;
	ROUGHNESS=mix(mix(rough,.80,trans),.55,climate.w*.7);
	SPECULAR=.12+.10*climate.w;
	vec3 through=c*vec3(1.55,1.45,.50)*trans*(1.-snow)*(1.-.5*climate.w);
	BACKLIGHT=through*.85;
	float shoulder=1.-clamp(dot(n,VIEW),0.,1.);
	EMISSION=(.006+c*.17)*bounce.rgb*(shoulder*shoulder*.7+.13)*(.35+.65*card.r);
	EMISSION+=sun_wrap(n,VIEW,c,amber_edge,trans*(1.-snow)*.8,.30)*card.r;
	// From outside, trees and roofs keep a trace of blue starlight, so
	// they never stand as black holes on a lamp-lit ground.
	if(look_night)EMISSION+=c*vec3(.16,.23,.38)*climate.x*smoothstep(72.,96.,length(VERTEX));
	ALPHA=clamp(edge,0.,1.);
	ALPHA_SCISSOR_THRESHOLD=.38;
	ALPHA_ANTIALIASING_EDGE=.42;
	ALPHA_TEXTURE_COORDINATE=UV*vec2(1024.);
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
