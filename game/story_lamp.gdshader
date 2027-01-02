shader_type spatial;
render_mode cull_disabled,diffuse_burley;
#include "res://land_air.gdshaderinc"
// The small lantern of the campaign: dark straw cap, iron ribs, oiled panes.
// COLOR.r is the cap, COLOR.g iron, COLOR.b shade. lit 0 is a cold lamp by day.
uniform sampler2D map:source_color,filter_linear_mipmap_anisotropic;
instance uniform float lit=1.;
global uniform vec4 bounce;
varying vec3 at;
void vertex(){at=VERTEX;}
void fragment(){
	vec3 c=texture(map,UV).rgb;
	float pane=smoothstep(.24,.45,min(c.r,c.g)-c.b*.9)*smoothstep(.30,.5,c.g)*(1.-step(.5,COLOR.r))*(1.-step(.5,COLOR.g))*(1.-smoothstep(.375,.395,at.y));
	c=mix(c,vec3(.13,.082,.045)*(.45+2.2*dot(c,vec3(.3,.6,.1))),max(step(.5,COLOR.r),smoothstep(.395,.41,at.y))*(1.-step(.5,COLOR.g)));
	c=mix(c,vec3(.045,.042,.046),step(.5,COLOR.g));
	float mid=clamp(1.-abs(at.y-.24)*3.4,0.,1.);
	float face=clamp(dot(NORMAL,VIEW),0.,1.);
	// Cold: horn panes, grey green, with the sky on them and soot at the top.
	vec3 cold=mix(vec3(.15,.145,.115),vec3(.38,.37,.30),mid*.7+.3*face)*(.8+.3*sin(at.y*50.)*.2);
	vec3 warm=mix(vec3(.95,.30,.045),vec3(1.,.74,.30),mid*face);
	ALBEDO=mix(c,mix(cold,warm*.6,lit),pane);
	ROUGHNESS=mix(.88,.34,pane*(1.-lit));
	SPECULAR=mix(.15,.5,pane*(1.-lit));
	EMISSION=pane*lit*warm*(.55+1.75*mid*mix(.45,1.,face))+c*lit*(1.-pane)*(1.-smoothstep(.38,.40,at.y))*vec3(.9,.42,.14)*.22+ALBEDO*bounce.rgb*.04;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
