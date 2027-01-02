shader_type spatial;
// Tells the lens where the column stands. Air leaves no depth, so the blur took
// the crown for the sky behind it. This paints nothing. Mesh: tornado_look.gd sleeve().
render_mode unshaded,cull_back,depth_draw_always,skip_vertex_transform,shadows_disabled,fog_disabled;
#include "gale_shape.gdshaderinc"
uniform mat3 turf;
uniform float lift;
uniform vec4 stage;
void vertex(){
	float h=UV.y*TALL*.84;
	float a=UV.x*TAU;
	vec2 q=gale_axis(h)+vec2(cos(a),sin(a))*gale_core(h)*.98*gale_rope(h,stage.z)*(1.-VERTEX.z);
	float grown=(lift+h)/lift;
	VERTEX=(VIEW_MATRIX*vec4(turf*vec3(q.x*grown,h-dot(q,q)/(2.*lift)+lift,q.y*grown),1.)).xyz;
	NORMAL=vec3(0.,0.,1.);
	// As the dust thins the depth slides back, so the blur returns softly.
	POSITION=PROJECTION_MATRIX*vec4(VERTEX*exp2(4.5*stage.w),1.);
}
void fragment(){
	float h=UV.y*TALL*.84;
	if(h<TALL*(1.-stage.y)&&h>stage.y*3.4)discard;
	ALBEDO=vec3(0.);
	ALPHA=0.;
}
