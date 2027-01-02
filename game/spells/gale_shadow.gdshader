shader_type spatial;
// What the gale throws on the ground, on roofs and on people: seen by the sun only.
// A dense sleeve inside a thin one, so the shade has a soft border.
// UV turn 0..1 and share of the height, VERTEX.z 0 inner sleeve, 1 outer one.
render_mode unshaded,cull_disabled,skip_vertex_transform;
uniform sampler3D air:repeat_enable,filter_linear;
#include "gale_shape.gdshaderinc"
uniform mat3 turf;
uniform float lift;
uniform vec4 stage;
varying float outer;
void vertex(){
	float h=UV.y*TALL*.92;
	float a=UV.x*TAU;
	float n=textureLod(air,vec3(UV.x-.8*age,h*.3-.6*age,.3),0.).r;
	outer=VERTEX.z;
	vec2 q=gale_axis(h)+vec2(cos(a),sin(a))*mix(gale_core(h)*.95,gale_rim(h)*.92,outer)*gale_rope(h,stage.z)*(.72+.56*n);
	float grown=(lift+h)/lift;
	VERTEX=(VIEW_MATRIX*vec4(turf*vec3(q.x*grown,h-dot(q,q)/(2.*lift)+lift,q.y*grown),1.)).xyz;
	NORMAL=vec3(0.,0.,1.);
	POSITION=PROJECTION_MATRIX*vec4(VERTEX,1.);
}
void fragment(){
	float h=UV.y*TALL*.92;
	float n=textureLod(air,vec3(UV.x-.8*age,h*.3-.6*age,.3),0.).r;
	float there=smoothstep(TALL*(1.-stage.y)-1.,TALL*(1.-stage.y),h)+step(h,stage.y*3.4);
	float share=min(1.,there)*mix(.50,.20,outer)*(1.-.45*UV.y)*(.5+n)*pow(1.-stage.w,1.6);
	float grid=fract(52.9829189*fract(dot(floor(FRAGCOORD.xy)+outer*vec2(7.,3.),vec2(.06711056,.00583715))));
	if(grid>share)discard;
}
