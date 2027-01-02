// swell and sea_moods. Body of the sea branch in globe.gdshader
// fragment(), chosen instead of sea_look.gdshaderinc. Colour comes from depth
// and sky; nothing glows by itself, so night and storm are dark on their own.
		vec2 wind=vec2(dot(m,vec2(.951,.308)),dot(m,vec2(-.308,.951)));
		vec3 radial=normalize(p);
		vec3 east=normalize(vec3(radial.z,.0,-radial.x)+vec3(.00001));
		vec3 south=cross(east,radial);
		vec3 down_wind=normalize(east*.951+south*.308);
		vec3 cross_wind=normalize(-east*.308+south*.951);
		float range2=dot(VERTEX,VERTEX);
		float near_water=1.-smoothstep(60.,780.,range2);
		float mid_water=1.-smoothstep(500.,3400.,range2);
		float storm=climate.w;
		float ice_air=climate.z;
		// Calm lanes and gust patches, 30 to 60 metres long. They steer the
		// height of the chop, the width of the sun path and the foam.
		vec2 chartwash=vec2(dot(p,vec3(.81,-.19,.55)),dot(p,vec3(-.25,-.951,-.05)));
		vec4 shoal=texture(currents,chartwash*.0217);
		low=shoal.b;
		vec2 gust_uv=vec2(dot(p,vec3(.62,.21,-.75)),dot(p,vec3(-.18,.94,.21)))*vec2(.011,.026)+vec2(-.0021,.0008)*t;
		vec4 gusts=textureLod(currents,gust_uv,1.5);
		float gust=smoothstep(.36,.66,.68*gusts.b+.32*gusts.r);
		float breeze=mix(mix(.34,1.,gust),1.35+.35*gust,storm);
		// Three scales. Swell 14 to 22 m, chop 2 to 4 m, ripples under .5 m.
		vec3 s1=vec3(.262,.221,-.142);vec3 s2=vec3(-.143,.312,.219);vec3 s3=vec3(.361,-.121,.254);
		float a1=dot(p,s1)-.86*t+1.3*(gusts.r-.5);
		float a2=dot(p,s2)-1.04*t;
		float a3=dot(p,s3)-1.21*t+.9*(shoal.r-.5);
		float swell_h=.5*sin(a1)+.32*sin(a2)+.26*sin(a3);
		vec3 long_slope=.5*cos(a1)*s1+.32*cos(a2)*s2+.26*cos(a3)*s3;
		long_slope-=radial*dot(long_slope,radial);
		long_slope*=mix(.20,.40,storm);
		vec2 big_flow=wind*vec2(.079,.121)+vec2(-.008,-.024)*t+.05*(shoal.rb-.5);
		vec2 chop_flow=vec2(wind.x*.737-.675*wind.y,.675*wind.x+.737*wind.y);
		vec4 swell_map=texture(map_ocean,big_flow);
		vec4 chop_map=texture(map_ocean,chop_flow*vec2(.145,.263)+vec2(.006,-.047)*t+.012*(swell_map.rg-.5));
		vec4 ripple=texture(currents,wind*vec2(.311,.918)+vec2(.006*t,.061*t)+.05*swell_map.rg);
		vec4 ripple2=texture(currents,wind.yx*vec2(.83,.52)+vec2(-.043*t,.021*t)+.05*chop_map.rg);
		vec2 mid_slope=.62*(swell_map.rg-.5)+.46*(chop_map.rg-.5);
		vec2 fine_slope=vec2(ripple.r+ripple2.g-1.,ripple.g+ripple2.b-1.);
		float mid_gain=breeze*mix(.42,1.,mid_water);
		vec3 slope0=long_slope+(down_wind*mid_slope.x+cross_wind*mid_slope.y)*mid_gain;
		vec3 slope1=slope0+(down_wind*fine_slope.x+cross_wind*fine_slope.y)*.21*near_water*mix(.6,1.,breeze);
		float rolling=.60*swell_map.b+.40*chop_map.b;
		#include "res://sea_stir.gdshaderinc"
		// Metres of water below the surface, looking along the bent ray.
		vec3 sight=normalize((INV_VIEW_MATRIX*vec4(VIEW,0.)).xyz);
		float angle=clamp(dot(radial,sight),.0,1.);
		float bed=max(.0,.05-h);
		float depth=bed+.05*swell_h*smoothstep(.1,.9,bed)+.10*(shoal.g-.5)*smoothstep(.05,.5,bed);
		depth=max(.0,depth);
		float path=depth*(1.+.55*(1.-angle));
		vec3 through=exp(-path*vec3(4.6,1.18,1.02));
		// The live sea floor, bent by the slope above it.
		vec3 floor_tint=vec3(.42,.36,.235);
		float bed_seen=max(through.g,.0)*mid_water;
		if(bed_seen>.05){
			vec2 bent=wind*.247+(mid_slope*.16+fine_slope*.03*near_water)*min(1.,depth*2.4);
			vec4 sand_map=texture(map_seabed,bent);
			vec4 reef=texture(map_riverpath,bent*.71+vec2(.138,.673));
			float weed=smoothstep(.47,.70,.62*shoal.g+.38*reef.b)*smoothstep(.12,.5,depth);
			vec3 bed_paint=mix(floor_tint*(.55+.8*sand_map.b),vec3(.075,.125,.075)*(.5+reef.b),weed*.8);
			// Caustics: two moving nets, sharp in the shallows, gone by a metre.
			vec4 ray_a=texture(map_ocean,wind*.171+.05*fine_slope*near_water+vec2(.007,-.013)*t);
			vec4 ray_b=texture(map_ocean,wind.yx*.204+.04*mid_slope+vec2(-.010,.017)*t);
			float net=smoothstep(.50,.94,.5*ray_a.a+.5*ray_b.a+.12*(ripple.a-.5));
			net*=smoothstep(.02,.16,depth)*(1.-smoothstep(.35,1.15,depth));
			bed_paint*=1.+2.6*net*(1.-storm)*(1.-climate.x)*(1.-.6*dusk)*near_water;
			floor_tint=mix(floor_tint,bed_paint,near_water*.6+.4);
		}
		vec3 deep=vec3(.0026,.0265,.0790);
		vec3 scatter=vec3(.004,.088,.108);
		deep=mix(deep,vec3(.007,.021,.050),dusk*.8);
		scatter=mix(scatter,vec3(.012,.055,.075),dusk*.8);
		deep=mix(deep,vec3(.0050,.0230,.0310),storm);
		scatter=mix(scatter,vec3(.012,.052,.058),storm);
#ifdef SEA_MOODS
		deep=mix(deep,vec3(.0110,.0330,.0530),ice_air);
		scatter=mix(scatter,vec3(.030,.082,.098),ice_air);
#endif
#ifdef SEA_MOODS
		// Moonlight does not reach into the water: near black, tinted by the sky.
		deep*=1.-.66*climate.x;
		scatter*=1.-.72*climate.x;
#endif
		// Water adds its own colour as light is lost on the way down and up.
		float body=1.-exp(-path*2.1);
		vec3 ocean=floor_tint*through+scatter*body*exp(-path*.74)+deep*(1.-exp(-path*.92));
		// Crests thin out and pass light; troughs sink. Broad patches differ.
		ocean*=mix(.72,1.26,smoothstep(-.85,.95,swell_h+.9*(rolling-.5)+2.6*stir_lift))*(.84+.32*shoal.a);
		float thin=smoothstep(.56,.88,rolling)*breeze;
		thin+=.85*min(1.2,stir_crest);
		ocean*=stir_shade;
		ocean+=scatter*.62*thin*smoothstep(.1,.8,depth)*(1.-.5*storm);
		vec2 cloud_drift=m*.0201+vec2(.0041,.0014)*t;
		vec2 cover=textureLod(overcast,cloud_drift,1.44).rg;
		float shade=smoothstep(.33,.68,cover.x*.81+cover.y*.19)*(1.-climate.x)*(1.-.6*storm);
		ocean*=mix(vec3(1.06),vec3(.62,.72,.84),shade);
		// Foam. Fair weather has a few caps in the gusts. A storm breaks along
		// the crests, across the wind, and drags streaks out behind them.
		float ridge=smoothstep(.58,.83,swell_map.b*.62+chop_map.b*.38+.10*swell_h);
		float froth=smoothstep(.30,.74,.55*ripple.b+.45*ripple2.a);
		float caps=ridge*froth*smoothstep(.62,1.,gust)*.34*mid_water;
#ifdef SEA_MOODS
		if(storm>.01){
			// Breakers stand in short lines across the wind, 8 metres apart. The
			// lip is bright, the back greys and dissolves into lace and streaks.
			vec4 wob=textureLod(currents,wind*vec2(.004,.0125)+vec2(.37,.11),3.2);
			float march=wind.x*.125+1.5*(wob.r-.5)+.7*(wob.b-.5)+.04*(swell_map.r-.5)-.16*t;
			float who0=floor(march);
			float tail=smoothstep(.36,.92,march-who0)*(1.-smoothstep(.90,1.,march-who0));
			float broken=textureLod(currents,vec2(who0*.137+.004*t,wind.y*.043+who0*.31),2.).b;
			float grow=tail*smoothstep(.42,.66,broken+.14*(gust-.5));
			float lip=smoothstep(.68,.90,march-who0);
			vec4 comb=texture(currents,vec2(wind.x*.047,wind.y*.31)+vec2(-.021,.004)*t+.04*gusts.rg);
			float lace=.40*froth+.34*comb.g+.26*ripple.g;
			float line=smoothstep(.78-.56*grow,1.16-.56*grow,lace)*smoothstep(.02,.35,grow)*(.40+.38*lip);
			float streaks=smoothstep(.55,.82,comb.b*.75+.25*ripple.a)*(.25+.75*gust);
			// Torn caps between them, so no breaker stands alone.
			float torn=ridge*froth*(.08+.28*gust);
			// Over the shallows the sea stands up once more and rolls ashore.
			float roll=fract(bed*2.6+.21*t+1.4*(wob.r-.5)+.15*(swell_map.b-.5));
			float shoal_line=smoothstep(.40,.90,roll)*(1.-smoothstep(.90,1.,roll));
			shoal_line*=smoothstep(.05,.16,bed)*(1.-smoothstep(.55,.95,bed));
			shoal_line*=smoothstep(.52-.42*shoal_line,.88-.42*shoal_line,lace);
			caps=mix(caps,max(max(line,torn),max(streaks*.12,shoal_line*.80)),storm);
		}
#else
		caps=mix(caps,ridge*froth*.8,storm);
#endif
		caps*=mix(smoothstep(.16,.7,bed),smoothstep(.03,.2,bed),storm);
		float sea_foam=clamp(surf_foam*(.85+.55*froth)*(1.+.9*storm)+caps+stir_foam,.0,.97);
		vec3 froth_paint=mix(vec3(.36,.50,.50),vec3(.80,.85,.84),froth);
		float plates=.0;
		float plate_rim=.0;
#ifdef SEA_MOODS
		if(ice_air>.02&&bed<.95){
			// Drifting plates with a dark wet edge, whole against the beach.
			vec2 q0=m*1.15+.18*(vec2(ripple.r,ripple.g)-.5)+vec2(.02*sin(.4*t),.02*cos(.31*t));
			vec2 cell=floor(q0);vec2 f0=q0-cell;
			float d1=9.,d2=9.,who=.0;
			for(int j=0;j<9;j++){
				vec2 o=vec2(float(j%3)-1.,float(j/3)-1.);
				vec2 k=fract(sin(vec2(dot(cell+o,vec2(127.1,311.7)),dot(cell+o,vec2(269.5,183.3))))*43758.5453);
				vec2 r0=o+.14+.72*k-f0;
				float l=dot(r0,r0);
				if(l<d1){d2=d1;d1=l;who=k.x;}else if(l<d2)d2=l;
			}
			float seam=sqrt(d2)-sqrt(d1);
			float reach0=.32+.52*who+.34*(shoal.r-.5);
			float alive=1.-smoothstep(reach0-.10,reach0+.02,bed);
			float gap=mix(.03,.20,smoothstep(.0,.7,bed));
			float aa=.02+2.*pixel_size;
			plates=alive*smoothstep(gap-aa,gap+aa,seam)*ice_air;
			plate_rim=alive*ice_air*(1.-smoothstep(gap+.04,gap+.13,seam))*plates;
		}
#endif
		float cap_ice=max(plates,floe*.0);
#ifndef SEA_MOODS
		cap_ice=floe;
#endif
		vec3 normal=normalize(radial+slope0*(1.-.9*cap_ice)-rise_all);
		vec3 normal_fine=normalize(radial+slope1*(1.-.9*cap_ice)-rise_all);
		vec3 ray=reflect(-sight,normal);
		ray+=radial*max(.0,.02-dot(ray,radial));
		float facing=clamp(dot(normal_fine,sight),.0,1.);
		float spread=mix(.075,.17,gust)+.10*storm+.13*(1.-near_water)*mix(.6,1.,breeze);
		float fresnel=.02+.98*pow(1.-facing,5.)/(1.+4.2*spread);
		// The sky in this direction, read from the same row as the sky dome.
		float solar=distance(normalize(ray),sunlight);
		float turn=.62/(.62+solar*solar);
		vec3 rim=mix(sea_away,sea_horizon,mix(1.,turn,max(dusk,eruption)));
		float up_ray=clamp(dot(normalize(ray),radial),.0,1.);
		vec3 atmosphere=mix(rim,sea_zenith,smoothstep(.0,.62,up_ray));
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
			vec2 cumulus=textureLod(overcast,cloud_uv,1.9).rg;
			atmosphere=mix(atmosphere,mix(rim,sea_cloud,.6),smoothstep(.2,.8,cumulus.r)*.6);
			vec3 image_ray=reflect(-sight,normalize(radial+.5*slope0-rise_all));
			if(angle<.92&&depth>.02){
				vec4 bank=banks(m,radial,east,south,image_ray,ripple.r);
				mirror=bank.a*(1.-smoothstep(.74,.92,angle));
				reflected=bank.rgb;
			}
			for(int i=0;i<hull_count;i++){
				vec3 delta=hull_core[i].xyz-CAMERA_POSITION_WORLD;
				vec4 image=keel(p+radial*displacement,image_ray,hull_core[i],hull_axis[i],hull_frame[i],hull_dye[i],dot(delta,delta),ripple.g,froth);
				reflected=mix(reflected,image.rgb,image.a);
				mirror=mix(mirror,1.,image.a);
				silhouette=max(silhouette,image.a);
			}
		}
		float open_water=(1.-sea_foam*(1.-.4*silhouette))*(1.-cap_ice);
		float influence=near*mirror*open_water*clamp(.10+.62*pow(1.-angle,2.)+.46*silhouette,.0,.9);
		ocean=mix(ocean,froth_paint,sea_foam*sea_foam*.35+sea_foam*.6);
#ifdef SEA_MOODS
		vec3 sheet_ice=mix(vec3(.40,.50,.58),vec3(.72,.77,.80),smoothstep(.35,.7,.5*ripple.b+.5*shoal.b));
		ocean=mix(ocean,sheet_ice,plates);
		ocean=mix(ocean,vec3(.050,.085,.105),plate_rim*.75);
#else
		ocean=mix(ocean,vec3(.315,.462,.59)*(.7+.33*md),floe);
#endif
		// Glitter: single facets close by, one broad road further out. Both
		// live only around the mirror line to the sun or the moon.
		float star_up=smoothstep(-.02,.10,dot(radial,sunlight));
		vec3 sharp=reflect(-sight,normalize(radial+slope1*1.35-rise_all));
		float hit=max(.0,dot(sharp,sunlight));
		float facets=pow(hit,mix(180.,620.,near_water))*mix(.5,3.4,near_water);
		float wide=pow(max(.0,dot(ray,sunlight)),mix(90.,38.,gust))*.20;
		float cover_sun=(1.-.96*storm)*(1.-.55*shade);
		vec3 glint=sea_glint*(facets+wide)*star_up*open_water*cover_sun;
		ALBEDO=ocean*(1.-.72*fresnel*open_water)*(1.-influence);
		EMISSION=atmosphere*fresnel*open_water*(1.-influence);
		EMISSION+=reflected*sea_level*influence+glint*(1.-.8*influence);
#ifndef SEA_MOODS
		EMISSION+=ocean*.12*climate.x;
#endif
		// The last few degrees before the limb dissolve into the horizon.
		if(angle<.17&&eye<tide_radius+22.){
			float salt_air=(1.-smoothstep(.0,.17,angle))*smoothstep(90.,420.,range2);
			salt_air*=smoothstep(.02,.29,-h)*(1.-smoothstep(9.,22.,eye-tide_radius));
			salt_air*=.62*(1.-.8*influence);
			float ahead=length(-sight-sunlight);
			vec3 air0=mix(sea_away,sea_horizon,mix(1.,.62/(.62+ahead*ahead),max(dusk,eruption)));
			ALBEDO*=1.-salt_air;
			EMISSION=mix(EMISSION,air0,salt_air);
		}
		ROUGHNESS=mix(clamp(spread+.04,.06,.42),.72,max(sea_foam,cap_ice*.75));
		SPECULAR=mix(.36,.12,max(sea_foam,cap_ice*.4))*mix(.25,1.,cover_sun)*mix(.35,1.,smoothstep(.10,.5,angle));
		NORMAL=normalize(mat3(VIEW_MATRIX)*mix(normal,normal_fine,near_water*.8));
