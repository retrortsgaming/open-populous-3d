shader_type spatial;
// Planks, stones, straw and leaves that ride round the gale, are flung out, land
// and lie. One draw. tornado_look.gd rewrites a piece once, where its ride ends.
//   MODEL_MATRIX[1] sizes     INSTANCE_CUSTOM turn a second, tumble, seed, shape     COLOR tint
//   riding: [0] first second, seconds of the ride, first angle   [2] top of the ride, ring in rims, where it stood
//   flung:  [0] speed   [2] second it was flung, seconds to the ground, -1   [3] where, from the foot
// UV.x is the shape a triangle belongs to: 0 stone, 1 plank or straw, 2 leaf.
render_mode cull_disabled,skip_vertex_transform,diffuse_burley,specular_schlick_ggx;
#include "res://land_air.gdshaderinc"
#include "gale_shape.gdshaderinc"
uniform mat3 turf;
uniform float lift;
varying vec3 paint;
varying float shape;
varying vec3 grain;
mat3 spin(vec3 k,float a){
	float c=cos(a);float s=sin(a);vec3 m=k*(1.-c);
	return mat3(vec3(m.x*k.x+c,m.x*k.y+k.z*s,m.x*k.z-k.y*s),vec3(m.y*k.x-k.z*s,m.y*k.y+c,m.y*k.z+k.x*s),vec3(m.z*k.x+k.y*s,m.z*k.y-k.x*s,m.z*k.z+c));
}
void vertex(){
	vec3 ride=MODEL_MATRIX[0].xyz;
	vec3 law=MODEL_MATRIX[2].xyz;
	vec3 side=NORMAL;
	NORMAL=vec3(0.,0.,1.);
	POSITION=vec4(0.,0.,-2.,1.);
	paint=COLOR.rgb;
	shape=INSTANCE_CUSTOM.w;
	grain=VERTEX;
	bool flung=law.z<0.;
	float k=flung?age-law.x:(age-ride.x)/ride.y;
	if(abs(UV.x-shape)<.4&&k>=0.&&(flung||k<1.)){
		float s=INSTANCE_CUSTOM.z;
		float turn=s*40.+INSTANCE_CUSTOM.y*age;
		float grown=1.;
		float yaw=0.;
		vec3 at;
		if(flung){
			float drag=shape>1.5?1.5:.12;
			float f=min(k,law.y);
			at=MODEL_MATRIX[3].xyz+ride*(1.-exp(-drag*f))/drag;
			at.y-=(shape>1.5?1.05:4.6)*f*f;
			// It comes to lie flat.
			float down=smoothstep(law.y-.22,law.y+.04,k);
			float rest=s*40.+INSTANCE_CUSTOM.y*(law.x+law.y-.22);
			if(down>0.)turn=(mod(rest+PI,TAU)-PI)*(1.-down);
			yaw=s*30.*down;
			grown=1.-smoothstep(3.2,4.4,k-law.y+s);
			at.y+=.5*MODEL_MATRIX[1].y*down;
		}else{
			float h=.10+law.x*k*k*(3.-2.*k);
			float ring=mix(law.z,gale_rim(h)*law.y,smoothstep(0.,.42,k));
			float a=ride.z+INSTANCE_CUSTOM.x*(age-ride.x)*(.55+.45*k);
			vec2 q=gale_axis(h)*smoothstep(0.,.3,k)+vec2(cos(a),sin(a))*ring;
			float wide=(lift+h)/lift;
			at=vec3(q.x*wide,h-dot(q,q)/(2.*lift),q.y*wide);
			grown=smoothstep(0.,.10,k);
		}
		vec3 axis=normalize(vec3(sin(s*91.),cos(s*57.),sin(s*33.+1.))+.01);
		// None fills the picture right before the lens.
		grown*=smoothstep(1.,4.5,distance(turf*(at+vec3(0.,lift,0.)),CAMERA_POSITION_WORLD));
		mat3 pose=turf*spin(vec3(0.,1.,0.),yaw)*spin(axis,turn);
		VERTEX=(VIEW_MATRIX*vec4(turf*(at+vec3(0.,lift,0.))+pose*(VERTEX*MODEL_MATRIX[1].xyz*grown),1.)).xyz;
		NORMAL=normalize((VIEW_MATRIX*vec4(pose*normalize(side/max(MODEL_MATRIX[1].xyz,vec3(.001))),0.)).xyz);
		POSITION=PROJECTION_MATRIX*vec4(VERTEX,1.);
	}
}
void fragment(){
	// A leaf is pointed.
	if(shape>1.5&&abs(grain.z)*2.>1.-4.*grain.x*grain.x)discard;
	float vein=shape>.5&&shape<1.5?sin(grain.x*23.+2.*sin(grain.z*4.)):sin(grain.x*7.+3.*sin(grain.y*5.)+grain.z*6.);
	ALBEDO=paint*(.86+.18*vein);
	ROUGHNESS=.9;
	SPECULAR=.2;
	if(shape>1.5)BACKLIGHT=paint*.5;
	if(!FRONT_FACING)NORMAL=-NORMAL;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
