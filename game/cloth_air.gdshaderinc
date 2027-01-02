// How a flag moves, for the banners (pennon.gdshader) and the flags of the
// houses (house_cloth.gdshader). Held fast along the pole. Folds are born there,
// grow and travel to the free end. When the wind lets go the cloth hangs.
global uniform vec4 forest_weather; // seconds, force 0..1, direction east and south
// x: strength of the wind here, .2 to 1. y: how far the folds have travelled.
// The travel is the sum of the wind so far. A speed that is multiplied with the
// clock would make the folds jump, more with every minute of the match.
vec2 cloth_gust(vec3 foot,float seed){
	float t=forest_weather.x;
	float a=.81*t+dot(foot,vec3(.418,-.194,.266));
	float b=2.3*t+seed*9.;
	float g=.60+.24*sin(a)+.10*sin(b);
	float run=5.5*t-.65*cos(a)-.10*cos(b);
	return vec2(mix(g,1.,.45*forest_weather.y),run);
}
vec3 cloth_wind(vec3 radial){
	vec3 east=normalize(vec3(radial.z,.0,-radial.x)+vec3(.00001));
	vec3 south=cross(east,radial);
	vec2 blow=length(forest_weather.zw)>.001?normalize(forest_weather.zw):vec2(.8,.6);
	return normalize(east*blow.x+south*blow.y);
}
// A point of the cloth as (downwind, across, up), for a cloth one long.
// s: 0 at the pole to 1 at the free end. v: -1 below to 1 above. tall: half its height.
vec3 cloth_fly(float s,float v,float tall,vec2 gust,float heavy,float seed){
	float bend=mix(1.15,.14,smoothstep(.2,1.,gust.x))+.3*heavy;
	float calm=1.-smoothstep(.3,.8,gust.x);
	float grip=1.-exp(-3.2*s);
	float wave=(.040+.040*gust.x)*sin(6.2*s-gust.y+.55*v+seed*6.28);
	wave+=.016*gust.x*sin(13.5*s-1.8*gust.y-.8*v+seed*17.);
	wave+=.030*calm*sin(15.*s+2.6*v+seed*11.);
	return vec3(sin(bend*s)/bend,grip*wave,(cos(bend*s)-1.)/bend+v*tall);
}
