shader_type spatial;
render_mode cull_disabled;
#include "res://land_air.gdshaderinc"

// UV follows one piece of timber at a time, in metres along its axis
// and turns around it. The seed belongs to this cut, never the camera.
void fragment() {
	float x = UV.x;
	float t = UV.y * 6.2831853;
	float a = UV2.x;
	float kind = UV2.y;
	vec3 albedo = COLOR.rgb;
	if (kind < -0.5) {
		vec2 p = UV - vec2(.09*sin(a*7.),.14*cos(3.*a));
		float r = length(p);
		float rings = r*40.+sin(p.x*3.+a)*1.6;
		float aa = 1.-smoothstep(.72,2.4,fwidth(rings));
		albedo *= .82 + aa*.18*sin(rings) + .09*cos(12.*r);
	} else if (kind > .5) {
		// Twisted fibre lashing with a darker edge at each seam.
		float cord = x*278.+t;
		float aa = 1.-smoothstep(1.,3.2,fwidth(cord));
		float ridge = .5+.5*cos(cord);
		float fibre = (.14+.13*sin(t*16.+cord*1.35))*ridge;
		albedo *= .65 + aa*(.25*ridge+.23*fibre);
	} else {
		// Wide heartwood streaks stay legible from a tactical camera.
		float lengthwise = x*(3.6+1.6*a)+a*41.;
		float wave = .116*sin(lengthwise+t)+.052*sin(2.06*lengthwise);
		float fibres = t + wave + a*14.;
		float grain = fibres*9.+.47*sin(lengthwise+fibres*3.);
		float thread = fibres*28.+sin(grain)*.9+lengthwise*.6;
		float broad = .5+.5*sin(fibres*4.+.39*cos(lengthwise));
		float line = mix(.5,.5+.5*sin(grain),1.-smoothstep(.7,3.2,fwidth(grain)));
		float fine = sin(thread)*(1.-smoothstep(.64,2.89,fwidth(thread)));
		float dark = .1*smoothstep(.78,.97,line);
		float tone = .65+.21*broad+.17*line-.9*dark+.08*fine;
		albedo *= tone * vec3(1.,.945,.862);
	}
	ALBEDO = albedo;
	ROUGHNESS = .87;
	SPECULAR = .155;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
