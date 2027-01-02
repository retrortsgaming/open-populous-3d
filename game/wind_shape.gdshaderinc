// Different rates across the radius give the outer wisps a little lag.
// The same centerline and rotation drive the dust sheets and lifted grit.
float wind_turns(float t,float layer){
	return t*(.874-.104*layer)+.027*sin(3.71*t+variant);
}
float wind_growth(float t){
	return smoothstep(.034,.952,t);
}
vec2 wind_center(float h,float t){
	// twister.gd carries people round this same line.
	vec2 tilt=vec2(.62*sin(1.37*t+2.6*h+variant),.46*cos(2.8*h+1.12*t-variant));
	return h*tilt-forward_axis*(h*h*.95);
}
vec2 wind_radial(float turn,float h,float t){
	float a=turn*TAU;
	float curl=.041*sin(a*3.+h*7.13-4.9*t)+.022*sin(a*5.-3.81*t-h*4.6);
	return vec2(cos(a),sin(a))*(1.+curl);
}
float wind_width(float h,float layer,float t){
	float bend=.052*sin(7.3*h-4.01*t+variant+.74*layer)+.021*cos(12.*h-3.39*t+1.65*layer);
	float throat=.24+.19*layer;
	float cap=pow(h,1.42)*(1.62+1.08*layer);
	float foot=1.-smoothstep(.0,.317,h);
	return (throat+cap+bend)*(.61+.39*wind_growth(t))+.62*foot*foot;
}
float wind_height(float h,float layer,float t){
	return (7.7+.5*layer)*(.32+.68*wind_growth(t))*h;
}
vec3 wind_spot(vec2 delta,float h,float height){
	// The foot hugs the hillside. Rising dust crosses horizontal terrain
	// discontinuities without sticking to mountains as it circles.
	vec2 q=anchor+delta;
	vec3 axis=normal_at(anchor);
	vec3 east=vec3(cos(anchor.x/tide_radius),.0,-sin(anchor.x/tide_radius));
	vec3 south=cross(east,axis);
	vec3 root=axis*(tide_radius+max(.0,altitude(anchor)))+east*delta.x+south*delta.y;
	vec3 foot=normal_at(q)*(tide_radius+max(.0,altitude(q)));
	return mix(foot,root,smoothstep(.02,.23,h))+axis*height;
}
