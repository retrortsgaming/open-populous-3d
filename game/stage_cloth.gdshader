shader_type spatial;
render_mode cull_back,diffuse_burley,specular_disabled;
#include "res://land_air.gdshaderinc"
// The old blue sail on its pole. How it moves was worked out beforehand by a
// cloth simulation: from hanging still, through the first gust, to a
// long stretch of wind that repeats. stage_cloth_move.png holds one row per
// moment (12 a second), the upper half the coarse and the lower half the fine
// part of every position. UV2.y says which face of the cloth this is.
uniform sampler2D map:source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D move:filter_nearest,repeat_disable;
uniform ivec3 grid=ivec3(81,37,228);
uniform vec3 low;
uniform vec3 span;
uniform float moment=0.;
uniform float loop_from=120.;
uniform float sun=0.;
uniform float thick=.0065;
vec3 one(ivec2 q,int row){
	q=clamp(q,ivec2(0),grid.xy-1);
	ivec2 at=ivec2(q.y*grid.x+q.x,row);
	vec3 a=texelFetch(move,at,0).rgb*255.;
	vec3 b=texelFetch(move,at+ivec2(0,grid.z),0).rgb*255.;
	return low+span*(a*256.+b)/65535.;
}
vec3 place(ivec2 q,int a,int b,float k){return mix(one(q,a),one(q,b),k);}
void vertex(){
	ivec2 q=ivec2(round(UV*vec2(grid.xy-1)));
	float last=float(grid.z);
	float m=moment<last?moment:loop_from+mod(moment-last,last-loop_from);
	int a=int(floor(m));
	int b=a+1;
	if(b>=grid.z)b=int(loop_from);
	float k=fract(m);
	vec3 p=place(q,a,b,k);
	vec3 dx=place(q+ivec2(1,0),a,b,k)-place(q-ivec2(1,0),a,b,k);
	vec3 dy=place(q+ivec2(0,1),a,b,k)-place(q-ivec2(0,1),a,b,k);
	vec3 n=normalize(cross(dy,dx));
	VERTEX=p+n*UV2.y*thick;
	NORMAL=normalize(UV2.y>0.?n:-n);
	TANGENT=normalize(dx);
	BINORMAL=normalize(dy);
}
void fragment(){
	vec3 c=texture(map,UV).rgb;
	// Linen, thread and patch lie on top of the blue and let less light through.
	float sewn=smoothstep(.02,.16,max(c.r-c.b*.55,c.g-c.b*.72));
	ALBEDO=c;
	ROUGHNESS=.95;
	EMISSION=mix(c*vec3(1.6,1.75,1.9)+vec3(.012,.03,.06),c*.34,sewn)*sun;
	BACKLIGHT=c*mix(.6,.2,sewn);
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
