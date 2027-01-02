// The body of the gale, shared by the air, its shadow and what it carries.
// Own frame: metres, the foot at zero, y along the local up, x east, z south.
// twister.gd carries people round the very line of gale_axis.
const float TALL=10.4;
uniform float age;
uniform float token;     // turn of the sway, from the cast
uniform vec2 heading;    // map direction of the cast
uniform float squeeze=1.;// a map metre to the east, in world metres
uniform float slim=1.;   // a spout over water is thinner
vec2 gale_axis(float h){
	float s=h/8.2;
	vec2 tilt=vec2(.62*sin(1.37*age+2.6*s+token),.46*cos(2.8*s+1.12*age-token));
	vec2 c=s*tilt-heading*(s*s*.95);
	// The rope wriggles a little round that line, too little for a rider to leave it.
	float w=smoothstep(.2,2.4,h)*.13;
	c+=w*vec2(sin(1.55*h-3.3*age+token),cos(1.27*h-2.8*age));
	return c*vec2(squeeze,1.);
}
float gale_core(float h){
	float u=max(0.,h)/TALL;
	return (.52+.34*exp(-h*h*1.3)+2.05*pow(u,1.7))*slim;
}
float gale_rim(float h){
	float u=max(0.,h)/TALL;
	return (.90+.70*exp(-max(0.,h)*1.5)+3.2*pow(u,1.7))*slim;
}
// At the end the column draws itself out into a rope. Close to the ground it stays.
float gale_rope(float h,float gone){return 1.-.60*gone*smoothstep(.4,2.6,h);}
// Radians a second: quick at the foot, heavy at the crown. The way the riders go.
float gale_spin(float h){return mix(6.4,2.3,smoothstep(0.,7.5,h));}
