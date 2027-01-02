shader_type spatial;
render_mode cull_disabled,diffuse_burley;
#include "res://land_air.gdshaderinc"
// Small cloth that was modelled, draped and painted beforehand. The folds are
// in the mesh; the wind only travels through them. COLOR.rgb is the shade
// between the folds, COLOR.a how far the wind may move this point.
uniform sampler2D map:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
global uniform vec4 bounce;
uniform float now=0.;
uniform float gale=1.;
uniform float night=0.;
uniform float thin=1.;         // how much light comes through: rope and wood 0
uniform vec3 along=vec3(1.,0.,0.);   // the way the waves run
uniform vec3 across=vec3(0.,0.,1.);  // the way they lift the cloth
uniform float waves=7.;
uniform float speed=5.;
uniform float reach=.10;
uniform vec4 gather=vec4(0.);  // x how far it is gathered to the pole, y where that begins, z pleats, w unused
uniform float flour=0.;        // snow that has settled on it
varying float up;
void vertex(){
	float w=COLOR.a*COLOR.a*.35+COLOR.a*.65;
	float s=dot(VERTEX,along);
	float side=dot(VERTEX,cross(along,across));
	float a=s*waves-now*speed;
	float b=s*waves*1.83-now*speed*1.41+side*3.1;
	float c=side*2.3-now*speed*.37+s*1.7;
	float lift=(sin(a)*.62+sin(b)*.26+sin(c)*.34)*reach*w*gale;
	float slope=(cos(a)*.62*waves+cos(b)*.26*waves*1.83+cos(c)*.34*1.7)*reach*w*gale;
	VERTEX+=across*lift-along*abs(lift)*.32;
	VERTEX.y+=sin(a*.8+1.)*.18*reach*w*gale;
	NORMAL=normalize(NORMAL-along*slope*dot(NORMAL,across)*.85);
	if(gather.x>.001){
		float d=max(0.,VERTEX.x-gather.y);
		float x=gather.y+d*mix(1.,.14,gather.x);
		VERTEX.z=VERTEX.z*(1.-.7*gather.x)+sin(d*31.)*.05*gather.x*smoothstep(0.,.2,d);
		VERTEX.y-=d*.42*gather.x;
		VERTEX.x=x;
		NORMAL=normalize(NORMAL+vec3(-cos(d*31.)*.9*gather.x,0.,0.));
	}
	up=dot(normalize(MODEL_MATRIX[3].xyz),normalize(MODEL_NORMAL_MATRIX*NORMAL));
}
void fragment(){
	vec3 c=texture(map,UV).rgb;
	vec3 shade=mix(vec3(.62,.66,.86),vec3(1.),COLOR.g)*COLOR.g;
	c*=shade;
	c=mix(c,vec3(.62,.69,.80),flour*smoothstep(.45,.85,up));
	ALBEDO=c;
	ROUGHNESS=.94;
	SPECULAR=.08;
	BACKLIGHT=c*vec3(1.,.90,.76)*.55*thin;
	EMISSION=c*(bounce.rgb*.05+.03+.13*night*thin);
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
