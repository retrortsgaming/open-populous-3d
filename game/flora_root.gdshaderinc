// The roots of the plants of a shared map (net/shared_flora.gd). A plant keeps its
// place on the chart; the live height field lifts it, so it moves with every spell.
// It draws back where people build, where a fire burns, on rock and in deep water.
uniform sampler2D field:filter_linear,repeat_enable;
uniform sampler2D clear_map:filter_linear,repeat_disable,hint_default_black;
uniform bool turf=false;              // grass: the only thing that comes back on flattened land
uniform sampler2D lay_map:filter_linear,repeat_disable,hint_default_black;
uniform sampler2D aftermath_map:repeat_enable,filter_linear,hint_default_black;
uniform bool aftermath_live=false;
uniform vec4 aftermath_fade;
uniform vec2 waterline=vec2(.30,.46); // the lowest ground it stands on, bare to full
uniform vec2 steep=vec2(.62,.92);
uniform float swap=60.;               // from here on only the thinned, wider ones are drawn
uniform float sprung=1.;              // grows in once, when the match begins
float root_height(vec2 m){return textureLod(field,(m+vec2(.25))/vec2(256.,128.)+.5,0.).x;}
// False when a plant is left, right, over or under the picture, or behind the eye.
bool in_view(vec3 root,mat4 view,mat4 lens){
	vec3 v=(view*vec4(root*(1.+1.2/length(root)),1.)).xyz;
	return v.z<3.5&&abs(v.x)*lens[0][0]<4.5*lens[0][0]-min(v.z,0.)&&abs(v.y)*abs(lens[1][1])<4.5*abs(lens[1][1])-min(v.z,0.);
}
// x how much of it stands (0 to 1.8), y how burnt it is
// ground: its height there and how it climbs, metres for each metre east and south
vec2 root_growth(vec2 c,vec3 root,vec3 eye,float rank,float keep,out vec3 ground){
	ground=vec3(0.);
	float far=smoothstep(swap-26.,swap-14.,distance(eye,root));
	float g=rank<keep?1.+.42*far+.38*smoothstep(swap,swap+24.,distance(eye,root)):1.-far;
	g*=sprung;
	if(g<.02||dot(eye-root,root)<-200.)return vec2(0.);
	float h=root_height(c);
	float dx=root_height(c+vec2(.5,0.))-h;
	float dy=root_height(c+vec2(0.,.5))-h;
	float across=max(.2,cos(c.y/length(root)));
	ground=vec3(h,dx/across*2.,dy*2.);
	g*=smoothstep(waterline.x,waterline.y,h)*(1.-smoothstep(steep.x,steep.y,length(ground.yz)));
	// r what is built, g what Flatten Land has cleared: 1 just now, half of it for good.
	vec2 bare=textureLod(clear_map,(c*2.+vec2(256.5,128.5))/vec2(512.,256.),0.).rg;
	g*=1.-smoothstep(.12,.62,bare.r);
	g*=1.-(turf?smoothstep(.55,.95,bare.g):smoothstep(.06,.42,bare.g));
	vec2 laid=textureLod(lay_map,(c*4.+vec2(512.5,256.5))/vec2(1024.,512.),0.).ga;
	g*=(1.-smoothstep(.10,.34,laid.x))*(1.-smoothstep(.20,.55,laid.y));
	float burnt=0.;
	if(aftermath_live){
		vec4 stamp=max(vec4(0.),textureLod(aftermath_map,c/vec2(256.,128.)+.5,0.)-aftermath_fade);
		burnt=smoothstep(.03,.40,stamp.g);
		g*=(1.-smoothstep(.05,.45,max(stamp.a,.47*stamp.r)))*(1.-.62*burnt);
	}
	return vec2(g<.04?0.:g,burnt);
}
