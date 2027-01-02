shader_type spatial;
render_mode cull_disabled;
#include "res://land_air.gdshaderinc"

// Reuse the construction mesh unchanged. Craft records two banks of
// timber in one non-indexed triangle list. The split falls between
// complete poles, so a wrap and its post keep the same transform.
uniform vec4 motion[64];
uniform vec3 stretch=vec3(1.);
uniform int middle;
uniform int course_end;
uniform int tail_count;
uniform int foot_count;
uniform bool joined_rail=false;
uniform float age;
uniform float charred;
uniform vec4 climate;
varying vec4 state;

void vertex(){
	int k=VERTEX_ID<middle?0:4;
	// Rung and lashing ranges are complete, capped poles at the end
	// of each bank. Keep the low steps with their embedded footings.
	int knot_offset=VERTEX_ID-(k==0?middle:course_end)+tail_count;
	if(knot_offset>=0)k+=(knot_offset<foot_count?16:8);
	else if(joined_rail && VERTEX_ID-(k==0?0:middle)<96)k+=24;
	vec4 x=motion[k];
	vec4 y=motion[k+1];
	vec4 z=motion[k+2];
	state=motion[k+3];
	mat3 turn=mat3(x.xyz,y.xyz,z.xyz);
	VERTEX=turn*(VERTEX*stretch)+vec3(x.w,y.w,z.w);
	NORMAL=normalize(turn*(NORMAL/stretch));
}

// UV follows one piece of timber at a time, in metres along its axis
// and turns around it. The seed belongs to this cut, never the camera.
void fragment() {
	if(state.x>.00001){
		vec2 pixel=floor(FRAGCOORD.xy);
		vec2 tile=floor(pixel/3.);
		vec3 seed=fract(tile.xyx*.1031);
		seed+=dot(seed,seed.yzx+33.33);
		float mask=fract(52.982*fract(dot(pixel,vec2(.06711056,.00583715)))+.49*fract((seed.x+seed.y)*seed.z));
		if(mask<state.x)discard;
	}
	float x = UV.x;
	float t = UV.y * 6.2831853;
	float a = UV2.x;
	float kind = UV2.y;
	vec3 albedo = COLOR.rgb;
	if (kind < -0.5) {
		vec2 p = UV - vec2(.09*sin(a*7.),.14*cos(3.*a));
		float r = length(p);
		float rings = r*40.+sin(p.x*3.+a)*1.6;
		float aa = 1.-smoothstep(.72,2.4,fwidth(rings));
		albedo *= .82 + aa*.18*sin(rings) + .09*cos(12.*r);
	} else if (kind > .5) {
		// Twisted fibre lashing with a darker edge at each seam.
		float cord = x*278.+t;
		float aa = 1.-smoothstep(1.,3.2,fwidth(cord));
		float ridge = .5+.5*cos(cord);
		float fibre = (.14+.13*sin(t*16.+cord*1.35))*ridge;
		albedo *= .65 + aa*(.25*ridge+.23*fibre);
	} else {
		// Wide heartwood streaks stay legible from a tactical camera.
		float lengthwise = x*(3.6+1.6*a)+a*41.;
		float wave = .116*sin(lengthwise+t)+.052*sin(2.06*lengthwise);
		float fibres = t + wave + a*14.;
		float grain = fibres*9.+.47*sin(lengthwise+fibres*3.);
		float thread = fibres*28.+sin(grain)*.9+lengthwise*.6;
		float broad = .5+.5*sin(fibres*4.+.39*cos(lengthwise));
		float line = mix(.5,.5+.5*sin(grain),1.-smoothstep(.7,3.2,fwidth(grain)));
		float fine = sin(thread)*(1.-smoothstep(.64,2.89,fwidth(thread)));
		float dark = .1*smoothstep(.78,.97,line);
		float tone = .65+.21*broad+.17*line-.9*dark+.08*fine;
		albedo *= tone * vec3(1.,.945,.862);
	}
	float course=sin((x+3.26*a)*36.68+t*.74);
	float coal=smoothstep(.26,.87,course)*charred;
	float blaze=smoothstep(.81,.985,course)*state.z;
	ALBEDO = albedo*mix(vec3(1.),vec3(.503,.559,.626),state.w)*(1.-coal*.56);
	EMISSION=vec3(1.,.207,.018)*blaze*(.63+.18*sin(age*12.6+a*11.))*(1.+.39*climate.x);
	ROUGHNESS = mix(.87,.41,state.w);
	SPECULAR = .155;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
