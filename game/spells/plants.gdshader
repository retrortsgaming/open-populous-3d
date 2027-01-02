shader_type spatial;
// Shoots and flowers of Bloom. They unbend out of the soil from the centre outward and keep growing leaves.
//   INSTANCE_CUSTOM birth, life, seed, height     COLOR blossom colour
render_mode cull_disabled, diffuse_burley, specular_disabled;
#include "res://land_air.gdshaderinc"
uniform float clock;
varying vec3 paint;
varying float tip;
varying float petal;
void vertex(){
	float age=clock-INSTANCE_CUSTOM.x;
	float life=INSTANCE_CUSTOM.y;
	float seed=INSTANCE_CUSTOM.z;
	float g=clamp(age/.85,0.,1.);
	float e=1.-pow(1.-g,3.);
	e+=.16*sin(g*8.)*(1.-g);
	float out0=1.-smoothstep(life-7.,life,age);
	float h=UV.y;
	float open=smoothstep(.35,.95,age);
	vec3 v=VERTEX;
	bool flower=UV.x>1.5;
	if(flower){
		// Petals fold open around the head of the stem.
		vec3 c=vec3(0.,1.,0.);
		vec3 d=v-c;
		d=mix(vec3(d.x*.15,length(d.xz)*1.1,d.z*.15),d,open);
		v=c+d*open*COLOR.a;
	}else v.xz*=.35+.65*e;
	float curl=(1.-e)*1.9;
	float bend=curl*v.y+.10*sin(age*1.7+seed*40.)*v.y*v.y;
	float y=v.y;
	v.y=y*cos(min(1.5,bend));
	v.x+=y*sin(min(1.5,bend))*.8;
	VERTEX=v*max(.001,e*out0);
	tip=h;
	vec3 leaf=mix(vec3(.012,.036,.008),vec3(.150,.275,.050),h*h*.6+h*.4)*(.75+.5*fract(seed*13.));
	petal=flower?1.:0.;
	paint=flower?COLOR.rgb*(.62+.5*h):leaf;
	NORMAL=normalize(mix(NORMAL,vec3(0.,1.,0.),flower?.25:.62));
}
void fragment(){
	ALBEDO=paint;
	EMISSION=paint*petal*.16;
	ROUGHNESS=.82;
	BACKLIGHT=paint*.45;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
