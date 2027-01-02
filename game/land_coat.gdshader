shader_type spatial;
// The haze of the land (land_air.gdshaderinc) as a last thin coat over the engine's own
// plain materials, for the few things that are painted with those (land_coat.gd).
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://land_air.gdshaderinc"
void fragment(){
	ALBEDO=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
