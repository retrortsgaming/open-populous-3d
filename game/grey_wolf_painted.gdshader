shader_type spatial;
#include "res://land_air.gdshaderinc"
// Marks its pixels, so that hidden.gdshader draws nobody's outline over a wolf.
stencil_mode write, compare_always, 1;

// The finished wolf of wolf.glb: one painted texture instead of the vertex
// paint of grey_wolf.gdshader. Light, frost, flinch and closing eyes match it.
// UV2.x: 0 bare, 1 fur, 2 round the eyes. UV2.y: 1 where the vertex colour
// replaces the texture (inside of the mouth).
global uniform vec4 bounce;
global uniform vec4 amber_edge;
uniform sampler2D pelt:source_color,filter_linear_mipmap_anisotropic;
instance uniform vec3 coat=vec3(1.);
instance uniform vec4 weather=vec4(0.);
// 1 whole, 0 gone. Points are left out in a fine, even pattern: what stays is as
// solid as before, so nobody looks into the body.
instance uniform float solid=1.;
varying float upness;

void vertex() {
	vec3 world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	upness=dot(normalize(world),normalize(MODEL_NORMAL_MATRIX*NORMAL));
}
void fragment() {
	if(solid<.999 && fract(52.9829189*fract(dot(floor(FRAGCOORD.xy),vec2(.06711056,.00583715))))>=solid)discard;
	float fringe=1.-clamp(dot(NORMAL,VIEW),0.,1.);
	vec3 tint=mix(texture(pelt,UV).rgb,COLOR.rgb,clamp(UV2.y,0.,1.));
	// Only the yellow of the iris shines, not the fur round it.
	float eye=clamp(UV2.x-1.,0.,1.)*smoothstep(.28,.52,tint.r-tint.b);
	float fur=clamp(UV2.x,0.,1.)*(1.-eye);
	tint*=mix(vec3(1.),mix(coat,vec3(1.04,1.032,1.062),.26*weather.x),fur);
	float frost=smoothstep(.22,.91,upness)*weather.x*fur;
	tint=mix(tint,vec3(.765,.797,.835),.215*frost);
	float edge=fringe*fringe;
	float amber=max(.0,dot(NORMAL,amber_edge.xyz)+amber_edge.w);
	// The lid covers all that is yellow or olive, also the dim rim of the iris.
	float lid=smoothstep(.2,.6,UV2.x-1.)*smoothstep(.10,.26,(tint.g-tint.b)/(tint.g+.02));
	tint=mix(tint,vec3(.105,.092,.085),max(eye,lid)*smoothstep(.04,.64,weather.z));
	ALBEDO=tint*(1.+weather.y*.124);
	EMISSION=(.016+tint*.168)*bounce.rgb*edge;
	EMISSION+=vec3(.113,.057,.022)*amber*edge*fur;
	EMISSION+=weather.w*tint*.103+tint*eye*(.21+.227*weather.w)*(1.-weather.z);
	// Moonlight along the back and the ears: a wolf must be noticed at night.
	// Wide and weak. A narrow rim breaks into white specks on the tufts.
	float moon=(.25+.75*fringe)*smoothstep(-.35,1.,upness)*weather.w*(1.-weather.z)*fur;
	EMISSION+=vec3(.052,.076,.135)*moon;
	ROUGHNESS=mix(.48,.869,fur);
	SPECULAR=mix(.27,.12,fur);
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
