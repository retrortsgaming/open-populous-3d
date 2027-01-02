shader_type spatial;
// Lumber, frames and small fittings: painted by their vertex colours only.
render_mode cull_disabled;
#include "res://land_air.gdshaderinc"
void fragment(){
	ALBEDO=COLOR.rgb;
	ROUGHNESS=.86;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
