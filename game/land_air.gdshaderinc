// The air in front of the land. The globe grows paler towards its rim, and so does
// everything that stands on it or flies over it: every solid thing adds this at the
// end of fragment(). Without it rocks and trees stay dark on a hill that fades away.
// climate.gd sends both values once a frame.
global uniform vec4 land_mist; // the light at the very rim. w: how far outside the planet we are
global uniform vec4 land_day;  // towards the sun. w: radius of the planet
// Names of its own: a uniform with the same name in the shader would win over a local here.
vec3 land_air(vec3 air_at,vec3 air_view,mat4 air_frame){
	vec3 air_up=air_at-air_frame[3].xyz;
	float air_high=length(air_up);
	// Small pictures of a model in a menu have no planet under them.
	if(air_high<land_day.w*.8)return vec3(0.);
	air_up/=air_high;
	float air_rim=1.-clamp(dot(air_up,air_view),0.,1.);
	air_rim*=air_rim;
	air_rim*=air_rim;
	air_rim*=mix(1.,smoothstep(-.25,.35,dot(air_up,mat3(air_frame)*land_day.xyz)),land_mist.w);
	return land_mist.rgb*air_rim;
}
