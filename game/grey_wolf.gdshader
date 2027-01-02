shader_type spatial;
#include "res://land_air.gdshaderinc"
// See grey_wolf_painted.gdshader and hidden.gdshader.
stencil_mode write, compare_always, 1;

global uniform vec4 bounce;
global uniform vec4 amber_edge;
instance uniform vec3 coat=vec3(1.);
instance uniform vec4 weather=vec4(0.);
// 1 whole, 0 gone. Points are left out in a fine, even pattern: what stays is as
// solid as before, so nobody looks into the body.
instance uniform float solid=1.;
varying float upness;

// Vary individual hairs and broad warm tufts in the skinned UVs. The
// painted shoulder mantle, face mask and socks live in vertex colours.
float fleck(vec2 cell) {
	vec3 v=fract(cell.xyx*vec3(.1031,.103,.0973));
	v+=dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
float fibre(vec2 p) {
	vec2 cell=floor(p);
	vec2 f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(fleck(cell),fleck(cell+vec2(1.,0.)),f.x),
	           mix(fleck(cell+vec2(0.,1.)),fleck(cell+vec2(1.)),f.x),f.y)-.5;
}
void vertex() {
	vec3 world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	upness=dot(normalize(world),normalize(MODEL_NORMAL_MATRIX*NORMAL));
}
void fragment() {
	if(solid<.999 && fract(52.9829189*fract(dot(floor(FRAGCOORD.xy),vec2(.06711056,.00583715))))>=solid)discard;
	float fur=clamp(UV2.x,0.,1.);
	float eye=clamp(-UV2.x,0.,1.);
	float fringe=1.-clamp(dot(NORMAL,VIEW),0.,1.);
	vec3 tint=COLOR.rgb;
	if(fur>.01) {
		vec2 trail=UV*vec2(34.,16.);
		float broad=fibre(trail);
		trail.x+=broad*.38;
		float detail=1.-smoothstep(.42,1.3,length(fwidth(trail)));
		float streaks=fibre(trail*vec2(4.7,1.55))*detail;
		vec3 winter=mix(coat,vec3(1.04,1.032,1.062),.26*weather.x);
		tint*=winter*(1.+.26*broad+.21*streaks);
		float frost=smoothstep(.22,.91,upness+.17*broad)*weather.x;
		tint=mix(tint,vec3(.765,.797,.835),.215*frost);
	}
	float edge=fringe*fringe;
	float amber=max(.0,dot(NORMAL,amber_edge.xyz)+amber_edge.w);
	tint=mix(tint,vec3(.018,.012,.008),eye*smoothstep(.04,.64,weather.z));
	ALBEDO=tint*(1.+weather.y*.124);
	EMISSION=(.016+tint*.168)*bounce.rgb*edge;
	EMISSION+=vec3(.113,.057,.022)*amber*edge*fur;
	EMISSION+=weather.w*tint*.103+tint*eye*(.21+.227*weather.w)*(1.-weather.z);
	ROUGHNESS=mix(.48,.869,fur);
	SPECULAR=mix(.27,.12,fur);
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
