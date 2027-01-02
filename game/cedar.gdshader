shader_type spatial;
#include "res://land_air.gdshaderinc"
// Flush laid cedar, staggered butt joints, pitch between the boards and
// narrow transverse supports. Floors remain opaque under all light levels.
float random2d(vec2 v){
	vec3 z=fract(v.xyx*vec3(.1031,.1030,.0973));
	z+=dot(z,z.yzx+33.33);
	return fract((z.x+z.y)*z.z);
}
float noise(vec2 q){
	vec2 i=floor(q);vec2 f=fract(q);f=f*f*(3.-2.*f);
	return mix(mix(random2d(i),random2d(i+vec2(1.,0.)),f.x),mix(random2d(i+vec2(0.,1.)),random2d(i+1.),f.x),f.y);
}
void fragment(){
	vec2 p=UV;
	vec2 board=p*vec2(1.70,21.)+vec2(.1,.5);
	board.x+=.39*floor(board.y);
	float id=random2d(floor(board));
	vec2 edge=abs(fract(board)-.5);
	vec2 aa=max(vec2(.001),fwidth(board)*.73);
	float tar=1.-(1.-smoothstep(.495-aa.x,.495+aa.x,edge.x))*(1.-smoothstep(.466-aa.y,.466+aa.y,edge.y));
	float ring=noise(vec2(p.x*7.,p.y*124.));
	float grain=noise(vec2(p.x*22.,p.y*387.+1.78*ring));
	float dye=id*.39+.27*ring+.34*grain;
	vec3 timber=mix(vec3(.069,.018,.006),vec3(.41,.172,.051),dye);
	float ribs=1.-smoothstep(.006,.013,abs(fract(p.x*4.92+.83)-.5)/4.92);
	vec2 nails=vec2(abs(fract(p.x*4.92+.83)-.5)/4.92,abs(abs(p.y)-.082));
	float copper=1.-smoothstep(.002,.005,length(nails));
	vec3 base=timber*(1.-.72*tar);
	base=mix(base,vec3(.158,.064,.023)*(.71+.66*ring),ribs*.9);
	base=mix(base,vec3(.50,.26,.061),copper*.88);
	ALBEDO=base;
	ROUGHNESS=.88;
	SPECULAR=.12;
	EMISSION=base*.061;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
