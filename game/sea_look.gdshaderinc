// Body of the sea branch in globe.gdshader fragment().
// Pasted in place by the preprocessor: every local of fragment() is visible here.
		// Capillary waves in a wind frame. A single filtered field is
		// shared by the paired currents and near-shore surf.
		vec2 wind=vec2(dot(m,vec2(.951,.308)),dot(m,vec2(-.308,.951)));
		vec2 advect=wind*vec2(.086,.181)+vec2(.012*t,-.026*t);
		// Broad current bands use a continuous globe projection. The
		// low frequency color stays fixed under moving capillary waves.
		float water_detail=1.-smoothstep(80.,1600.,dot(VERTEX,VERTEX));
		vec2 chartwash=vec2(dot(p,vec3(.81,-.19,.55)),dot(p,vec3(-.25,-.951,-.05)));
		vec4 shoal=texture(currents,chartwash*.0217);
		low=shoal.b;
		float pigment=smoothstep(.284,.73,dot(shoal.rgb,vec3(.37,.16,.47)));
		vec4 wave=texture(currents,advect+.069*shoal.bg+.027*md);
		vec4 ripple=texture(currents,wind*vec2(.211,.718)+vec2(.004*t,.051*t)+.044*wave.rg);
		float w=clamp(wave.r*1.20+wave.b*.09-.145,0.,1.);
		float f=clamp(ripple.g*1.17+ripple.b*.13-.15,0.,1.);
		float chop=sin(3.55*t+wind.x*7.+wind.y*19.8+f*4.8+(w-.5)*4.1+wave.a*2.7)*(.15+.85*water_detail);
		vec3 radial=normalize(p);
		vec3 east=normalize(vec3(radial.z,.0,-radial.x)+vec3(.00001));
		vec3 south=cross(east,radial);
		#include "res://sea_stir.gdshaderinc"
		// Transfer the long waves' orbital motion to the fine wave trains.
		// Use the very same tangent and lift that pitch and raise the skiffs.
		vec2 orbit=vec2(dot(rise,east),dot(rise,south));
		vec2 big_flow=wind*vec2(.079,.121)+vec2(-.008,-.024)*t+.06*(shoal.rb-.5)+orbit*vec2(.06,.074);
		vec4 swell_map=texture(map_ocean,big_flow);
		vec2 chop_flow=vec2(wind.x*.737-.675*wind.y,.675*wind.x+.737*wind.y);
		vec4 chop_map=texture(map_ocean,chop_flow*vec2(.145,.263)+vec2(.006,-.047)*t+.011*(swell_map.rg-.5));
		float rolling=.66*swell_map.b+.34*chop_map.b;
		float group_lift=clamp(.5+2.86*(displacement-.8*stir_lift)+.316*(shoal.a-.5),.0,1.);
		float depth=clamp(-h*.487+.21*(pigment-.48)+.062*(wave.a-.5),0.,1.);
		float flecked=.5+(.21*(fine-.5)+.46*(ripple.b-.5)+.33*(wave.a-.49))*water_detail;
		// Submerged sand and channels follow the live, deformable seabed.
		vec3 shallows=mix(vec3(.004,.225,.261),vec3(.041,.455,.293),pigment);
		vec3 offshore=mix(vec3(.001,.012,.060),vec3(.002,.043,.138),pigment);
		float shelf=1.-smoothstep(.07,1.66,-h+.184*(pigment-.47));
		vec3 sea_blue=mix(vec3(.002,.063,.17),vec3(.006,.21,.309),pigment);
		vec3 ocean=mix(shallows,sea_blue,smoothstep(.074,.583,depth));
		ocean=mix(ocean,offshore,smoothstep(.455,.97,depth));
		// Skip both anisotropic relief fetches where the seabed has vanished.
		// Compute gradients before masking so the shelf keeps the same LOD.
		vec2 refract_uv=wind*.247+(.065+.083*depth)*(swell_map.rg-.5)+.058*(chop_map.rg-.5);
		vec2 ref_x=dFdx(refract_uv);
		vec2 ref_y=dFdy(refract_uv);
		float bed_trans=(1.-smoothstep(.02,.84,depth))*(1.-smoothstep(.65,.94,1.-dot(NORMAL,VIEW)));
		if(bed_trans>.0){
			vec4 bed_floor=textureGrad(map_seabed,refract_uv,ref_x,ref_y);
			vec4 coral=textureGrad(map_riverpath,refract_uv*.798+vec2(.138,.673),ref_x*.798,ref_y*.798);
			float pools=smoothstep(.439,.696,.63*shoal.g+.21*coral.a+.16*bed_floor.a);
			vec3 shelf_tint=mix(vec3(.135,.42,.297),vec3(.009,.301,.277),smoothstep(.014,.444,-h));
			shelf_tint*=.43+bed_floor.b*.83+.39*coral.b;
			shelf_tint*=mix(vec3(1.),vec3(.64,.40,.48),pools*.91);
			ocean=mix(ocean,shelf_tint,bed_trans*.85);
		}
		vec2 sunwash=wind+vec2(f-.5,w-.5)*.167-clamp(-h,.0,.68)*vec2(.12,.21);
		vec4 seabed=texture(currents,sunwash*vec2(.34,.436)+.122*shoal.gb);
		float shoal_blend=smoothstep(.23,.82,.6*seabed.g+.24*seabed.b+.16*shoal.a);
		float loose_sand=(1.-smoothstep(.0,.44,-h+.138*(seabed.b-.5)));
		ocean=mix(ocean,vec3(.205,.325,.207),loose_sand*(.24+.52*shoal_blend));
		ocean*=1.+shelf*(.37*(shoal_blend-.5)+.158*(seabed.r-.5));
		// Interference between two bands of bent light. Shallow shelves
		// catch the pattern. Depth, cloud, ice and surf break it up.
		vec4 beam0=texture(currents,sunwash*vec2(.247,.389)+vec2(.024,-.049)*t+.101*ripple.ga);
		vec4 beam1=texture(currents,vec2(sunwash.y,-sunwash.x)*.424+vec2(-.023,.031)*t+.159*beam0.ba);
		float cord=min(abs(beam0.r*.72+.28*beam1.a-.515),abs(.74*beam1.g+.26*beam0.a-.492));
		vec4 ray_a=texture(map_ocean,wind*.131+.041*(beam0.rg-.5)+vec2(.006,-.011)*t);
		vec4 ray_b=texture(map_ocean,wind.yx*.154+.043*(beam1.rg-.5)+vec2(-.008,.015)*t);
		float interference=smoothstep(.51,.91,ray_a.a*.6+ray_b.a*.4);
		float caustic=.45*(1.-smoothstep(.003,.053,cord))*(.31+.69*beam1.b)+1.08*interference;
		float backwash=1.-smoothstep(.066,.63,-h);
		float salt=smoothstep(.247,.81,ray_a.a*.54+chop_map.a*.54);
		// Let windward facets break in groups over a swell and relax in its trough.
		// Keep the water-only whitecaps out of the shore's shared margin.
		float windward=smoothstep(.331,.686,dot(swell_map.rg,vec2(.35,.65)));
		float swell_crest=smoothstep(.628,.884,rolling+.21*(f-.5)+.068*(group_lift-.5))*(.24+.76*salt);
		swell_crest*=.49+.367*windward+.628*group_lift;
		float sea_foam=clamp(surf_foam*(.84+.57*salt)+.63*swell_crest*(.38+.53*climate.w+.66*backwash)
			+backwash*salt*(.233+.166*swash)+stir_foam,.0,.993);
		// A raised crest lets light through, a trough lies dark.
		rolling=clamp(rolling+1.5*stir_lift,.0,1.);
		ocean*=mix(vec3(.69,.754,.85),vec3(1.48,1.32,1.15),rolling);
		ocean+=vec3(.012,.120,.118)*min(1.2,stir_crest)*(1.-.75*climate.x)*(1.-floe);
		ocean*=stir_shade;
		ocean+=vec3(.015,.115,.098)*swell_crest*water_detail;
		float scatter=shelf*(1.-sea_foam)*(1.-floe)*(1.-climate.w*.87)*(1.-climate.x)*(1.-.69*dusk);
		ocean+=vec3(.137,.283,.162)*caustic*scatter*(.3+.7*water_detail)*(1.-smoothstep(.04,.139,max(pixel_m.x,pixel_m.y)));
		ocean+=vec3(.009,.019,.023)*mix(.38,w*w+f*.23,.37+.63*water_detail);
		ocean+=vec3(.009,.051,.098)*climate.y;
		ocean=mix(ocean,vec3(.045,.076,.14),.52*climate.z);
		ocean=mix(ocean,vec3(.315,.462,.59)*(.53+.33*md+.24*fine),floe);
		float surf=.47*smoothstep(.891,1.,f+chop*.13+w*.14);
		float frosty=.48*smoothstep(.78,.96,f*.47+w*.28+flecked*.32+chop*.155);
		float glints=smoothstep(.9,.998,w*.42+f*.42+chop*.245);
		float lace=smoothstep(.264,.727,beam0.g*.5+beam1.r*.26+seabed.b*.24);
		float crest=smoothstep(.056,.657,sea_foam*(.76+.89*lace));
		vec3 froth_light=mix(vec3(.265,.596,.578),vec3(.857,.987,.978),lace);
		ocean=mix(ocean,froth_light,min(.985,.49*crest+.73*sea_foam+.064*surf));
		ocean+=vec3(1.,.945,.84)*glints*(.11+.23*water_detail);
		ocean+=vec3(.81,.93,1.)*frosty*(.038+.268*smoothstep(-1.3,-.05,h))*(1.-floe*.71);
		ocean*=.965+.119*(flecked-.5);
		vec3 sight=normalize((INV_VIEW_MATRIX*vec4(VIEW,0.)).xyz);
		float angle=clamp(dot(radial,sight),.0,1.);
		float grazing=1.-angle;
		float surface=grazing*grazing*grazing;
		float shiver=(flecked-.5)*.046;
		vec3 slope0=east*(.103*(w-.5)+.048*(ripple.r-.5)+shiver)+south*(.127*(f-.5)+.021*chop+.68*shiver);
		vec2 tilts=vec2(beam1.r+.68*beam0.g-.84,beam0.b+.66*beam1.b-.83);
		vec2 long_wave=vec2(sin(wind.x*2.68+wind.y*.68-1.61*t+1.9*shoal.r),
			cos(wind.y*4.4-wind.x*1.43+2.18*t+2.3*shoal.a));
		slope0+=east*(tilts.x*.085+.029*long_wave.x)+south*(tilts.y*.113+.043*long_wave.y);
		slope0*=(.73+.58*water_detail)*(.86+.41*climate.w)*(1.-.80*floe);
		vec2 primary=.51*(swell_map.rg-.5)*vec2(.85,1.19);
		vec2 secondary=.302*(chop_map.rg-.5);
		vec2 capillary=primary+vec2(dot(secondary,vec2(.737,.675)),dot(secondary,vec2(-.675,.737)));
		vec2 tangent=vec2(dot(capillary,vec2(.951,-.308)),dot(capillary,vec2(.308,.951)));
		float wind_scale=(.89+.44*climate.w)*(.68+.32*water_detail)*(1.-.73*floe)*(1.-.48*crest);
		slope0=slope0*.63+(east*tangent.x+south*tangent.y)*wind_scale;
		vec3 normal=normalize(radial+slope0-rise_all);
		vec3 ray=reflect(-sight,normal);
		vec3 ray_glitter=reflect(-sight,normalize(radial+(1.63+.31*water_detail)*slope0-rise_all));
		float shine=max(0.,dot(ray_glitter,sunlight));
		// Merge the two narrow solar lobes. Beyond pixel scale trade their
		// peak for a broader highlight rather than single-frame sparkles.
		float resolved=1.-smoothstep(.011,.081,pixel_size);
		float sparkle=pow(shine,mix(233.,488.,resolved))*mix(.57,.965,resolved);
		float gloss=pow(shine,51.)*.41+sparkle*(.63+1.34*water_detail);
		vec3 sky_path=normalize(ray-radial*dot(ray,radial)+.0001);
		vec3 sun_path=normalize(sunlight-radial*dot(sunlight,radial)+.0001);
		float horiz=max(.0,dot(sky_path,sun_path));
		float blush=pow(horiz,22.)*pow(max(.0,dot(ray,sunlight)),4.);
		float ribbon=pow(horiz,96.)*smoothstep(.34,.93,w*.38+f*.42+.21*beam0.a+.12*chop);
		float fresnel=pow(1.-clamp(dot(normal,sight),.0,1.),3.8);
		vec3 atmosphere=mix(vec3(.094,.283,.541),vec3(.74,.231,.054),dusk);
		atmosphere=mix(atmosphere,vec3(.16,.204,.272),climate.w);
		atmosphere=mix(atmosphere,vec3(.016,.043,.095),climate.x);
		float eye=length(CAMERA_POSITION_WORLD);
		float near=1.-smoothstep(66.,92.,eye);
		vec3 reflected=vec3(.0);
		float mirror=.0;
		float silhouette=.0;
		if(near>.001){
			float b=max(.0,dot(ray,radial))*49.;
			float flight=sqrt(460.+b*b)-b;
			vec2 cloud_uv=vec2(m.x,-m.y)*.01171875+vec2(-.00186,-.00094)*t+vec2(.286,.148);
			cloud_uv+=vec2(dot(east,ray),-dot(south,ray))*(flight/21.4);
			vec2 cumulus=textureLod(overcast,cloud_uv,1.56).rg;
			vec3 soft=mix(vec3(.21,.306,.445),vec3(.38,.137,.055),dusk);
			vec3 layer=soft*cumulus.r+vec3(.76,.77,.83)*cumulus.g;
			layer*=1.-.84*climate.x-.24*climate.w;
			atmosphere=mix(atmosphere,atmosphere*(1.-cumulus.r)+layer,.53);
			// Resolve banks and sails with the broader ripples. The smaller
			// capillaries still scatter the sun without shredding the sail.
			vec3 image_ray=reflect(-sight,normalize(radial+.64*slope0-rise_all));
			if(angle<.92){
				vec4 bank=banks(m,radial,east,south,image_ray,w);
				mirror=bank.a*(1.-smoothstep(.74,.92,angle));
				reflected=bank.rgb;
			}
			for(int i=0;i<hull_count;i++){
				vec3 delta=hull_core[i].xyz-CAMERA_POSITION_WORLD;
				vec4 image=keel(p+radial*displacement,image_ray,hull_core[i],hull_axis[i],hull_frame[i],hull_dye[i],dot(delta,delta),f,.56*lace+.44*salt);
				reflected=mix(reflected,image.rgb,image.a);
				mirror=mix(mirror,1.,image.a);
				silhouette=max(silhouette,image.a);
			}
		}
		float clear=(1.-clamp(sea_foam*(.96-.336*silhouette)+floe*.79,.0,1.));
		float influence=near*mirror*clear*clamp(.261+.482*grazing+.401*silhouette,.0,.91);
		vec3 warm=mix(vec3(1.,.93,.74),vec3(1.,.539,.173),dusk);
		float glow=clear*(.9+.1*near)*(1.-.91*climate.w)*(1.-climate.x);
		vec3 glint=warm*glow*(.491+.509*dusk)*(gloss+.235*blush+(.137+.387*dusk)*ribbon);
		glint+=vec3(.063,.162,.395)*climate.x*(.092*blush+.286*gloss+.082*ribbon);
		float sky_weight=(.092+.628*fresnel+.143*surface)*(1.-.61*crest);
		// Rim of transmitted jade on curling waves; a brighter, narrow
		// specular core and a cooler, wider reflection towards the horizon.
		float luminous=smoothstep(.54,.91,rolling)*smoothstep(.03,.61,-h);
		glint+=vec3(.007,.112,.101)*luminous*glow*(.35+.76*blush);
		glint+=warm*glow*(.24*pow(shine,118.)+.67*sparkle);
		atmosphere*=vec3(.75,.945,1.052);
		ocean*=mix(1.,.75,smoothstep(.33,.80,shoal.a)*.55);
		// Ash on the water of a burning land.
		ocean=mix(ocean,vec3(dot(ocean,vec3(.3,.5,.2)))*vec3(.62,.70,.74),.62*land_dress.y);
		ALBEDO=ocean*(.704-.22*fresnel)*(1.-influence);
		EMISSION=(ocean*(.224+.134*shelf)+atmosphere*sky_weight*(.79+.31*f))*(1.-influence);
		EMISSION+=reflected*influence*.82+glint*(1.-.93*influence);
		EMISSION+=froth_light*crest*(.116+.116*scatter)*(1.-.84*climate.x);
		// Looking through the barrel still reveals the distant ocean. The
		// longest grazing paths pick up the sky's low, sun-facing tint.
		if(angle<.159 && eye<tide_radius+22.){
			float salt_air=(1.-smoothstep(.0,.159,angle))*smoothstep(68.,182.,dot(VERTEX,VERTEX));
			salt_air*=smoothstep(.023,.289,-h)*(1.-smoothstep(9.,22.,eye-tide_radius));
			salt_air*=.403*(1.-.84*climate.x)*(1.-.89*influence);
			float forward_lobe=.62/(2.62+2.*dot(sight,sunlight));
			vec3 haze=mix(vec3(.393,.613,.877),vec3(.702,.586,.403),climate.y);
			haze=mix(haze,vec3(.606,.716,.91),climate.z);
			haze=mix(haze,vec3(.184,.254,.336),climate.w);
			haze=mix(haze,mix(vec3(.422,.141,.231),vec3(1.42,.394,.084),forward_lobe),dusk);
			haze=mix(haze,vec3(.027,.057,.127),climate.x);
			haze=mix(haze,vec3(1.331,.148,.019),eruption*.95);
			haze+=vec3(.108,.151,.19)*(1.-.82*climate.x);
			ALBEDO*=1.-salt_air;
			EMISSION=mix(EMISSION,haze,salt_air);
		}
		ROUGHNESS=mix(.211-.036*water_detail+.082*climate.w-.014*dusk,.628,max(crest,floe));
		SPECULAR=(.31+.073*dusk-.178*max(crest,floe))*mix(.32,1.,smoothstep(.15,.56,angle));
		NORMAL=normalize(mat3(VIEW_MATRIX)*normal);
