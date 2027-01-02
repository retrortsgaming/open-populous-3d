shader_type spatial;
render_mode cull_disabled;
#include "res://land_air.gdshaderinc"
instance uniform float tension=0.;
void vertex(){
	// The tips take up a little under 8 cm of draw. The nock takes the rest.
	// UV.x is a per-vertex draw weight, from riser to string centre.
	VERTEX.z -= tension * UV.x;
}
void fragment(){
	ALBEDO=COLOR.rgb;
	ROUGHNESS=.763;
	SPECULAR=.16;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
