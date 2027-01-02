shader_type spatial;
render_mode cull_disabled;
#include "res://land_air.gdshaderinc"
varying vec3 local;

void vertex() {
	local=VERTEX;
}

void fragment() {
	// Twenty-two radial planks. Their end grain and joints follow the
	// physical facets and narrow towards the central pylon.
	float radius=length(local.xz);
	float sector=atan(local.x,local.z)*3.501409+.5;
	float wood=floor(sector);
	float seed=fract(sin(wood*32.91)*1852.73);
	float along=radius-.12*seed;
	float across=(fract(sector)-.5)*radius;
	float broad=sin(across*29.+seed*21.+1.8*sin(5.*along));
	float ripple=sin((across+.011*broad)*106.+along*(2.5-seed*7.));
	float pores=sin(across*245.+ripple*1.1+along*8.+seed*24.);
	float wear=clamp(.373+seed*.313+.114*broad+.076*ripple+.055*pores,0.,1.);
	vec3 cedar=mix(vec3(.067,.017,.007),vec3(.409,.175,.057),wear);
	float line=min(fract(sector),1.-fract(sector))*radius;
	float aa=clamp(fwidth(line)*.624,.001,.025);
	float joint=1.-smoothstep(.011-aa,.011+aa,line);
	float edge=smoothstep(.011-aa,.011+aa,line)*(1.-smoothstep(.023-aa,.023+aa,line));
	cedar*=1.-joint*.77+edge*.113;
	float ring=abs(radius-.904);
	float pin=length(vec2(abs(across)-.25,ring*3.1));
	float hammer=1.-smoothstep(.016,.051,pin);
	cedar=mix(cedar,vec3(.095,.052,.022),hammer);
	float balance=.84+.115*broad+.061*ripple;
	vec3 sides=COLOR.rgb*balance;
	// Warm flax tied around the lower struts. Use an integer number of
	// twists around the post and lose contrast as a twist falls below
	// a pixel. No sampling or extra geometry at strategy distance.
	float twist=sector*63.4030517+local.y*74.0;
	float flax=1.0-smoothstep(1.0,3.8,fwidth(twist));
	if(local.y<-.93 && COLOR.r>.39) {
		float rope=sin(twist)+.26*sin(2.0*twist-1.11);
		sides*=vec3(.813,.786,.712)*(.887+.136*rope*flax);
	}
	float top=(1.-step(.002,abs(local.y)))*step(.186,radius);
	ALBEDO=mix(sides,cedar,top);
	ROUGHNESS=.865;
	SPECULAR=.139;
	EMISSION=ALBEDO*.055;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
