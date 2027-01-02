shader_type spatial;
// Hats, wraps, tools and packs. Same light as the body that carries them.
render_mode cull_disabled;
#include "res://land_air.gdshaderinc"
global uniform vec4 bounce;
global uniform vec4 amber_edge;
uniform bool read=true;
#include "res://sun_scatter.gdshaderinc"
#include "res://unit_look.gdshaderinc"
// Arrows only: keep the shaft at least a pixel and a half wide in flight.
uniform bool flying=false;
varying vec3 up_view;
void vertex(){
	if(flying){
		float size=max(.0001,length(MODEL_MATRIX[0].xyz));
		float px=length((MODELVIEW_MATRIX*vec4(VERTEX,1.)).xyz)*.00079;
		VERTEX+=NORMAL*max(.0,px*.72-.004)/size;
	}
	up_view=unit_up(VIEW_MATRIX,MODEL_MATRIX);
}
void fragment(){
	vec3 tone=COLOR.rgb;
	vec3 lit=ALBEDO;
	vec3 glow=vec3(.0);
	// The baked colours are final, so undo only the skin curve.
	if(!read)lit=tone;
	else unit_shade(lit,glow,pow(max(tone,vec3(.0)),vec3(1.12)),tone,.0,FRONT_FACING?NORMAL:-NORMAL,VIEW,normalize(up_view),-VERTEX.z,.62,bounce,amber_edge,-1.);
	ALBEDO=lit;
	if(flying)glow+=tone*.34*bounce.rgb;
	EMISSION=glow;
	ROUGHNESS=.82;
	SPECULAR=.22;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
