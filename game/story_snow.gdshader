shader_type spatial;
render_mode diffuse_burley;
#include "res://land_air.gdshaderinc"
// Painted posts and stones that take the weather: snow lies on whatever looks
// up, thickest on the arm, the top and the stones round the foot.
uniform sampler2D map:source_color,filter_linear_mipmap_anisotropic;
uniform vec4 climate;          // written by climate.gd every frame
uniform float worn=0.;         // 1: bright blue paint on it has gone grey and flaked
uniform float foot=.16;        // height of the drift round it, in the units of the model
global uniform vec4 bounce;
varying float up;
varying float low;
varying vec3 at;
float hash(vec3 p){p=fract(p*.3183099+vec3(.71,.113,.419));p*=17.;return fract(p.x*p.y*p.z*(p.x+p.y+p.z));}
float noise(vec3 x){vec3 i=floor(x);vec3 f=fract(x);f=f*f*(3.-2.*f);
	return mix(mix(mix(hash(i),hash(i+vec3(1,0,0)),f.x),mix(hash(i+vec3(0,1,0)),hash(i+vec3(1,1,0)),f.x),f.y),
		mix(mix(hash(i+vec3(0,0,1)),hash(i+vec3(1,0,1)),f.x),mix(hash(i+vec3(0,1,1)),hash(i+vec3(1,1,1)),f.x),f.y),f.z);}
float lies(float u,float l,float n){return smoothstep(.30,.62,u+.34*l+.34*(n-.5));}
void vertex(){
	at=VERTEX;
	vec3 sky=normalize(MODEL_MATRIX[3].xyz);
	vec3 n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	up=dot(sky,n);
	low=1.-smoothstep(foot*.35,foot,VERTEX.y);
	float size=length(MODEL_MATRIX[1].xyz);
	VERTEX+=(NORMAL*.4+vec3(0.,.6,0.))*(.030/max(.001,size))*lies(up,low,.5)*climate.z;
}
void fragment(){
	vec3 c=texture(map,UV).rgb;
	float n=.6*noise(at*17.)+.4*noise(at*43.);
	float blue=smoothstep(.02,.12,c.b-c.r)*worn;
	float flake=smoothstep(.42,.60,.55*noise(at*vec3(24.,5.,24.))+.45*noise(at*vec3(60.,17.,60.)));
	c=mix(c,mix(vec3(.050,.085,.150),vec3(.115,.075,.045),flake)*(.7+.6*n),blue);
	float snow=lies(up,low,n)*climate.z;
	// Frost in the grain of the windward side.
	float rime=smoothstep(.62,.9,noise(at*vec3(38.,9.,38.)))*.30*climate.z*(1.-snow);
	c=mix(c*(1.-.25*climate.w),vec3(.55,.62,.74),rime);
	vec3 white=mix(vec3(.50,.60,.80),vec3(.80,.85,.93),smoothstep(.25,.9,up+.2*(n-.5)));
	ALBEDO=mix(c,white,snow);
	ROUGHNESS=mix(.82,.93,snow);
	SPECULAR=.2;
	EMISSION=ALBEDO*bounce.rgb*.04;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
