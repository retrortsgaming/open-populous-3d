// Body of the land branch in globe.gdshader fragment().
// Pasted in place by the preprocessor: every local of fragment() is visible here.
		// Project the slow field on the sphere, across the longitude seam.
		vec2 swale=vec2(dot(p,vec3(.845,.0,.535)),.98*p.y-.195*p.z);
		// Irregular, mip-filtered clusters. The two sets of fine blades
		// lie across one another so their tips break up at grazing angles.
		vec2 blade_axis=vec2(dot(m,vec2(.787,.617)),dot(m,vec2(-.617,.787)))+h*vec2(.125,-.29);
		vec4 meadow=texture(currents,blade_axis*vec2(.047,.037));
		vec2 sway=blade_axis+(meadow.rg-.50)*.235;
		vec4 tufts=texture(currents,sway*vec2(.163,.237));
		vec2 comb=sway+.048*(tufts.rg-.5);
		vec4 blades=texture(currents,comb*vec2(1.59,.671));
		vec2 drift=vec2(.312*comb.x-.950*comb.y,.950*comb.x+.312*comb.y);
		vec4 tips=texture(currents,drift*vec2(2.22,1.14)+.51*meadow.ba);
		float meadow_edge=smoothstep(.10,.51,h);
		float turf=field_turf(meadow,tufts);
		float loam=noise(swale*.264+.42*(meadow.rg-.5)+.058*(tufts.rg-.5));
		low=mix(loam,meadow.b,meadow_edge);
		md=mix(md,.57*tufts.g+.43*tufts.b,meadow_edge);
		fine=mix(fine,.55*blades.r+.24*blades.b+.21*tips.g,meadow_edge);
		float fleck=.47*tips.r+.34*tips.a+.19*blades.g;
		sand=h+(md-.5)*.24+(fine-.5)*.099;
		// The larger dry and damp color areas are independent of zoom.
		// Meter-scale detail stays quiet at a distance and on very oblique slopes.
		float camera_range=length(VERTEX);
		float detail_fade=1.-smoothstep(8.,29.,camera_range);
		float sunlit=field_sun(meadow,tufts);
		float leaf_fiber=(blades.g-.5)*.118+(tips.a-.5)*.051+(tips.r-.5)*.04;
		vec3 grass=field_color(meadow,tufts,sunlit,turf,md,detail_fade*leaf_fiber,spring);
		float flecks=smoothstep(.792-.069*spring,.96,tips.r*.61+blades.a*.39)*smoothstep(.41,.70,md);
		grass=mix(grass,mix(vec3(.69,.49,.11),vec3(.75,.564,.237),spring),flecks*(.23+spring*.35)*detail_fade);
		// Patches several metres across stay legible from a tactical camera.
		// The wind brushes the grass tips only. Soil and stones stay fixed.
		float dry_field=smoothstep(.30,.69,.52*loam+.25*meadow.b+.16*meadow.g+.07*tufts.a);
		float sod=.63*meadow.r+.18*meadow.a+.19*tufts.b;
		float sward_edge=.54*(meadow.g-.5)+.27*(tufts.r-.5)+.19*(tufts.b-.5);
		float clearing=1.-smoothstep(.31,.77,slope);
		float breeze=sin(dot(m,vec2(1.04,.39))+3.1*meadow.b+.61*tufts.g-forest_weather.x*1.72);
		grass=field_moisture(grass,dry_field,clearing,sod,spring);
		grass*=1.+clearing*(.15*(loam-.5)+breeze*(.032+.046*forest_weather.y)*tufts.g);
		// Fine ripples are soft on shallow sand, with less detail at
		// the far limb. Their phase follows wind, never camera motion.
		float wavelet=dot(blade_axis,vec2(8.7,23.2))+meadow.g*6.4+tufts.b*3.49;
		float grain_wave=.023*sin(wavelet+sin(t*.19+2.53*meadow.b)*.26)*detail_fade;
		float tint=smoothstep(.22,.74,.56*meadow.g+.36*meadow.b+.08*tufts.a);
		vec3 beach=mix(vec3(.246,.161,.077),vec3(.367,.267,.155),tint);
		beach*=.89+.19*md+grain_wave+.253*detail_fade*(fleck-.5);
		vec3 rock=mix(vec3(.061,.039,.028),vec3(.204,.154,.095),md*.65+fine*.35);
		float seam=.45*tufts.r+.55*meadow.a;
		rock*=.46+.47*seam+.5*fleck+.22*fine;
		rock*=vec3(.93,.975,1.08)*(.83+.29*smoothstep(.22,.62,seam+.12*low));
		float outcrop=smoothstep(.27,.58,slope)*smoothstep(.24,.62,h);
		rock*=1.+detail_fade*.30*(tips.g+blades.a-1.);
		// Rock geometry shares its coarse shape with the collision surface.
		// Slip the narrower beds relative to that mass at grazing angles.
		float layer_weight=.92;
		float ridge_top=smoothstep(1.81,2.77,h+.3*(tufts.b-.48))*clamp(distance(m,lawn.xy)*.45-lawn.z,0.,1.);
		float stone_mask=max(.98*ridge_top,smoothstep(.287,.76,slope+.13*(tufts.a-.5))*smoothstep(.16,.58,h));
		float frost_face=climate.z*smoothstep(.50,1.08,slope)*smoothstep(.40,.81,h);
		vec4 shelf=vec4(.5);
		vec3 rock_gradient=vec3(.0);
		float pore=.0;
		float sun_pit=.0;
		vec3 view_dx=dFdx(VERTEX),view_dy=dFdy(VERTEX);
		float metres_px=max(length(view_dx),length(view_dy));
		vec3 face=cross(view_dx,view_dy);
		vec3 face_n=face*sign(dot(face,NORMAL))*inversesqrt(max(1.e-19,dot(face,face)));
		float polish=1.-smoothstep(.023,.096,metres_px);
		if(stone_mask>.001){
			vec3 radial=normalize(p);
			vec3 east=normalize(vec3(p.z,0.,-p.x)+vec3(.00001));
			vec3 south=cross(east,radial);
			vec3 n=geology_frame(mat3(INV_VIEW_MATRIX)*NORMAL,east,south,radial);
			vec3 eye=geology_frame(mat3(INV_VIEW_MATRIX)*VIEW,east,south,radial);
			vec3 key=geology_frame(turf_sun,east,south,radial);
			vec3 tri=n*n;
			tri*=tri;
			tri/=max(.001,dot(tri,vec3(1.)));
			vec2 cap=vec2(dot(m,vec2(.823,.568)),dot(m,vec2(-.568,.823)));
			float lift=h+.145*cap.y+.072*cap.x+.37*meadow.b+.098*tufts.a;
			vec3 place=vec3(cap.x,lift,cap.y);
			place.xz+=.61*(meadow.rg-.5)+.113*(tufts.ga-.5);
			vec3 dim=vec3(.118,.156,.132);
			vec3 tc=place*dim;
			float lod=clamp(log2(max(.001,166.*metres_px)),.0,7.);
			vec3 uvw=tc;
			float scale=.147*polish;
			// Depth-stepped stone past 22 m is below a pixel. Its price pays for the ground.
			if(look_ground)scale*=1.-smoothstep(16.,22.,camera_range);
			if(scale>.002){
				float facing=dot(eye,n);
				vec3 ray=(eye-n*facing)*dim*scale/max(.36,facing);
				vec3 start=tc+ray*.5;
				vec3 step_uv=ray*.125;
				float diff=.999-cliff_sample(start,tri,lod).g;
				float prev=diff;
				uvw=start;
				for(int j=0;j<8;j++){
					uvw-=step_uv;
					prev=diff;
					diff=1.-.125*float(j+1)-cliff_sample(uvw,tri,lod).g;
					if(diff<=.0)break;
				}
				uvw+=step_uv*clamp(-diff/max(.0001,prev-diff),.0,1.);
			}
			vec4 bedrock=cliff_sample(uvw,tri,lod);
			// A second independent exposure, rotated and over three times finer.
			vec3 fleck_pos=uvw.zxy*3.23+vec3(.13,.74,.15);
			vec4 grain=textureLod(map_scree,fleck_pos.xy,lod+1.41)*tri.y+
				textureLod(map_scree,fleck_pos.zy,lod+1.41)*tri.z+
				textureLod(map_scree,fleck_pos.xz,lod+1.41)*tri.x;
			float scour=smoothstep(.24,.73,.6*meadow.g+.4*tufts.g);
			float grit=mix(.15,.37,scour);
			shelf=mix(bedrock,grain,grit);
			float solar=dot(n,key);
			if(solar>.035 && scale>.002){
				vec3 beam=(key-n*solar)*dim*scale/max(.24,solar);
				float high1=cliff_sample(uvw+beam*.16,tri,lod).g-.16;
				float high2=cliff_sample(uvw+beam*.35,tri,lod+.36).g-.35;
				sun_pit=smoothstep(.01,.19,max(high1,high2)-bedrock.g)*polish*smoothstep(.04,.21,solar);
			}
			// Eroded pockets collect ochre. Sheltered, up-facing cracks hold moss.
			float colour=smoothstep(.18,.79,.39*meadow.a+.47*shelf.a+.14*md);
			vec3 basalt=mix(vec3(.043,.047,.061),vec3(.216,.119,.060),colour);
			vec3 dust=vec3(.29,.242,.18);
			float pale=smoothstep(.34,.93,shelf.g*.53+.36*meadow.b+.11*tufts.a);
			basalt=mix(basalt,dust,pale*(.31+.46*colour));
			float lichen=smoothstep(.46,.79,tufts.r*.44+.23*meadow.b+.33*grain.g)*smoothstep(.34,.96,n.y);
			basalt=mix(basalt,vec3(.065,.092,.032)*(.68+.93*grain.a),lichen*.86);
			// Exposed mineral bands continue around the rim. They break up
			// wherever the shelf has eroded, with a cooler seam below the lip.
			float layer=lift*1.72+.236*(bedrock.g-.5)+.135*grain.a+.117*tufts.a;
			float cliff_cut=fract(layer);
			float lip=smoothstep(.03,.156,cliff_cut)*(1.-smoothstep(.156,.44,cliff_cut));
			float undercut=smoothstep(.69,.901,cliff_cut)*(1.-smoothstep(.926,.992,cliff_cut));
			float joint=(lip-.86*undercut)*(1.-smoothstep(.04,.185,metres_px))*(.31+.69*scour);
			basalt*=vec3(1.)+vec3(.289,.244,.190)*joint;
			basalt*=mix(vec3(.85,.91,1.08),vec3(1.123,1.062,.971),smoothstep(.18,.79,meadow.b*.37+.63*bedrock.r));
			float horizon=.148+.952*shelf.b;
			// The long beds still read through shadow. Keep fractured edges
			// separate from that mass, then filter the finer grit by footprint.
			float broken=(bedrock.g-bedrock.r)*.21+(grain.g-.51)*.25;
			float shade_cut=.465+.771*shelf.g+.20*shelf.a+broken*(.38+.62*polish);
			rock=basalt*horizon*max(.31,shade_cut)*(1.-.51*sun_pit);
			// A world-space tetrahedral stencil samples the actual cut rock at
			// the intersection. Differencing the height between screen pixels
			// used to give every pair of rows the same slope when turning.
			float reach=clamp(.56*metres_px,.0065,.105);
			vec3 delta=dim*reach;
			vec2 off=vec2(1.,-1.);
			vec3 slope3=off.xyy*cliff_sample(uvw+delta*off.xyy,tri,lod).g
				+off.yyx*cliff_sample(uvw+delta*off.yyx,tri,lod).g
				+off.yxy*cliff_sample(uvw+delta*off.yxy,tri,lod).g
				+off.xxx*cliff_sample(uvw+delta*off.xxx,tri,lod).g;
			slope3*=(.208/(4.*reach));
			// Bed dip and the edges of the worn ledges lean into the light.
			float ledge=(smoothstep(.035,.094,cliff_cut)-smoothstep(.094,.16,cliff_cut))
				-(smoothstep(.154,.27,cliff_cut)-smoothstep(.27,.44,cliff_cut));
			slope3.y+=ledge*.271*scour;
			slope3.xz+=slope3.y*vec2(.072,.145);
			rock_gradient=mat3(VIEW_MATRIX)*(east*(.823*slope3.x-.568*slope3.z)
				+south*(.568*slope3.x+.823*slope3.z)+radial*slope3.y);
			pore=shelf.b*(.32+.68*shelf.g);
			if(look_rock){
				// Beds of uneven thickness, tilted seven degrees, that follow the
				// height all round the hill. The upper edge is sharp and catches the
				// key light, the hollow under the next bed stays cool.
				// Every block has slipped a little, so no bed runs unbroken round the hill.
				float slip=(bedrock.r-.5)*.30+(grain.r-.5)*.05;
				float level=h+.123*cap.x+.045*cap.y+.46*(meadow.b-.5)+.12*(tufts.a-.5)+slip;
				float s=level*1.95+.35*sin(level*2.3+1.4)+.15*sin(level*5.1);
				float bed=floor(s),f=s-bed;
				float px=fwidth(level)*1.95;
				float crisp=1.-smoothstep(.10,.55,px);
				float soft=.03+px*.8;
				float ledge=smoothstep(.60,.80,f)*(1.-smoothstep(1.-soft,1.,f));
				float hollow=(1.-smoothstep(.02,.30,f))+smoothstep(1.-soft,1.,f);
				float bedded=smoothstep(.36,.60,.60*meadow.a+.40*tufts.b+.10*sin(bed*2.7));
				float face_on=smoothstep(.30,.74,slope)*mix(.22,1.,bedded);
				float tone=bed_hash(bed),hue=bed_hash(bed+17.);
				vec3 stone=mix(vec3(.112,.098,.092),vec3(.232,.176,.116),hue);
				stone=mix(stone,vec3(.285,.250,.200),step(.80,tone)*.7);
				stone=mix(stone,vec3(.062,.058,.066),step(tone,.18)*.8);
				float grit_v=.50+.62*shelf.g*mix(1.,shelf.b,.6)+.22*(grain.g-.5);
				float joints=mix(1.,smoothstep(.05,.70,bedrock.b),.78);
				stone*=grit_v*joints;
				stone*=mix(1.,.54,hollow*face_on*crisp);
				stone=mix(stone,stone*vec3(1.46,1.35,1.18)+vec3(.016,.012,.006),ledge*crisp*(.12+.68*face_on));
				// A little turf holds on where a ledge is flat enough to stand on.
				float shelf_turf=smoothstep(.70,.86,n.y+.16*(tufts.r-.5))*smoothstep(.40,.62,tufts.g*.6+meadow.b*.4)*(1.-climate.y);
				stone=mix(stone,mix(vec3(.040,.066,.020),vec3(.105,.120,.036),tufts.b),shelf_turf*.72);
				stone*=mix(vec3(.80,.90,1.14),vec3(1.10,1.02,.90),smoothstep(.10,.85,f));
				rock=mix(rock*1.12,stone,.80);
				rock_gradient+=mat3(VIEW_MATRIX)*(-radial*(ledge*.95-hollow*.55)*crisp*face_on*.55);
				rock_gradient*=.82;
			}
		}
		// Desaturated shingle collects in shallow, uneven lenses. Use the
		// mip-filtered tuft grain for the chips, never screen-space dither.
		float gravel=smoothstep(.46,.69,.53*sod+.32*tufts.g+.15*meadow.a);
		float flint=smoothstep(.52,.72,.69*tufts.r+.31*tufts.a+.16*detail_fade*(blades.b-.5));
		vec3 shale=mix(vec3(.067,.062,.051),vec3(.224,.205,.164),.57*tufts.b+.43*md);
		shale*=.78+.29*tufts.a+.23*flint+.14*detail_fade*(fleck-.5);
		beach*=1.+.26*(loam-.5)+.13*(dry_field-.5);
		beach=mix(beach,shale,gravel*(.16+.51*flint)*clearing*smoothstep(.06,.27,h));
		vec3 loess=mix(vec3(.106,.066,.037),vec3(.271,.166,.070),.52*sunlit+.30*tufts.a+.18*meadow.r);
		loess*=.65+.42*md+.19*fine+.085*tufts.r;
		float scuff=clearing*smoothstep(.55,.88,.72*dry_field+.28*sod+sward_edge*.4);
		grass=mix(grass*turf_tint,loess,scuff*(.36-.18*spring));
		grass=mix(grass,shale,gravel*clearing*(.085+.30*flint));
		vec3 land=mix(beach,grass,smoothstep(.1,.77,sand));
		land=mix(land,rock,smoothstep(.41,.78,slope+.19*md)*smoothstep(.32,.68,h));

		// Reduce squared site and trail distances independently before
		// evaluating the two distinct soft-shoulder offsets.
		vec2 closest=vec2(180.);
		for(int i=0;i<site_count;i++){
			vec2 a=sites[i];
			vec2 delta=m-a;
			vec2 dir=(yard_ways?yards[i]:(a.x<0.?villages.xy:villages.zw))-a;
			float k=clamp(dot(delta,dir)/max(.01,dot(dir,dir)),0.,1.);
			vec2 d=delta-dir*k;
			closest=min(closest,vec2(dot(d,d),dot(delta,delta)));
		}
		float road=min(sqrt(closest.x)+.47-.22*low,sqrt(closest.y)*.64);
		float trail=1.-smoothstep(.42,.93,road+.16*md-.24*low+.08*fine);
		land=mix(land,mix(vec3(.158,.083,.045),vec3(.46,.305,.178),.31*md+.35*fine+.23*low+.11*blades.a),trail*.92);
		// The Basin's four approaches follow the actual diagonal marches.
		// A narrower spur bends around each oak to the inner longhouse.
		vec2 delta_basin=abs(m-landmarks.zw);
		float bowl=length(delta_basin);
		if(bowl<24.){
			float rim=smoothstep(13.,17.,bowl)*(1.-smoothstep(20.,24.,bowl));
			land=mix(land,rock*(.48+fleck+md*.39),smoothstep(.64,1.33,slope)*rim*.8);
			float advance=.707107*(delta_basin.x+delta_basin.y);
			float lateral=.707107*(delta_basin.x-delta_basin.y);
			float bend=.89*(loam-.5)+.73*(meadow.b-.5)+sward_edge;
			float edging=.39*sward_edge+.12*(tufts.b-.5)+.062*(fine-.5);
			float lane=abs(lateral-bend)+edging;
			float trunk=(1.-smoothstep(.21,.97,lane))*(1.-smoothstep(11.9,14.4,advance));
			float fork=abs(abs(lateral)-.49*bend-3.49*smoothstep(4.65,9.34,advance));
			float spur=(1.-smoothstep(.09,.61,fork+edging))*smoothstep(4.35,6.1,advance)*(1.-smoothstep(9.14,10.05,advance));
			float apron=1.-smoothstep(1.08,2.52,bowl+bend*.64);
			float usable=smoothstep(.15,.43,h)*(1.-smoothstep(.54,.91,slope));
			float roadbed=max(apron,max(trunk,spur*.84))*usable;
			float verge=(1.-smoothstep(.58,2.38,lane))*(1.-smoothstep(8.7,13.91,bowl));
			float terrace_weight=(1.-smoothstep(7.15,11.3,bowl+bend))*usable;
			float grassland=smoothstep(.18,.84,1.-dry_field+sward_edge-.26*verge);
			vec3 paddock=mix(loess,grass,grassland*.84+.085);
			paddock=mix(paddock,shale,gravel*(.27+.54*flint));
			land=mix(land,paddock,terrace_weight*.93);
			vec3 ochre=loess*(.97+.39*dry_field+.18*tufts.b);
			ochre=mix(ochre,shale,gravel*(.21+.53*flint));
			float track_wear=roadbed*(.69+.27*smoothstep(.26,.64,tufts.g+.21*dry_field));
			land=mix(land,ochre,track_wear);
			// Carry the filtered grain through the tactical middle distance.
			// The larger pale patches read as worn stone under the grain.
			float weave=.16*(tufts.a-.5)+.24*(blades.b-.5)+.18*(tips.a-.5)+.13*(blades.r-.5);
			land*=1.+weave*max(terrace_weight,track_wear);
			trail=max(trail,track_wear*.81);
		}
		float arroyo=smoothstep(.0,.83,turf+md*.18-slope*.31);
		vec3 soil=mix(vec3(.146,.058,.019),vec3(.555,.326,.136),arroyo)*(.51+fine*.52+fleck*.38);
		soil*=1.+clearing*(.31*(loam-.5)-.21*gravel*(.47+flint));
		land=mix(land,soil,climate.y*(.625+.22*arroyo)*(1.-stone_mask*layer_weight));
		// Four physically distinct ground surfaces. Their two tangent channels,
		// colour relief and wear are mip-filtered as a unit. On steep faces the
		// two projections keep the split strata level over a curved hillside.
		vec2 layer_base=comb*.243+.019*(meadow.rb-.5);
		vec4 blades_hi=texture(map_grassland,layer_base+.0017*breeze*tufts.gb);
		vec4 gravel_hi=texture(map_riverpath,drift*.257+.032*(meadow.rb-.5));
		vec4 dune_hi=texture(map_seabed,blade_axis*.193+.037*(meadow.gb-.5));
		float mineral_mask=stone_mask*(1.-.94*trail);
		float salt_mask=(1.-smoothstep(.085,.67,sand))*(1.-trail);
		float prairie_mask=(1.-salt_mask)*(1.-mineral_mask)*(1.-trail);
		float warm_wear=smoothstep(.26,.69,sod*.65+tufts.g*.35+.29*(blades_hi.a-.48));
		vec3 pollen=mix(vec3(.71,.952,.96),vec3(1.122,1.04,.80),warm_wear);
		float tiller=blades_hi.b-.48;
		land*=mix(vec3(1.),pollen*(1.+.42*tiller+.091*(blades_hi.a-.5)),prairie_mask*(1.-climate.y*.64));
		float pebbled=clamp(trail+salt_mask*.31*gravel+prairie_mask*scuff*.51,.0,1.);
		vec3 rut=mix(vec3(.56,.35,.17),vec3(.195,.109,.063),.31+.46*tufts.b);
		land=mix(land,mix(rut,vec3(.49,.39,.244),gravel_hi.a*.73)*(.45+1.09*gravel_hi.b),.76*pebbled);
		land=mix(land,land*vec3(1.21,1.076,.923)*(.52+1.068*dune_hi.b),salt_mask);
		float wet_edge=(1.-smoothstep(.025,.176,h+.043*(dune_hi.b-.5)+.018*breeze-wet_lag))*(1.-mineral_mask);
		land*=mix(vec3(1.),vec3(.46,.51,.63),wet_edge);
		land=mix(land,rock,.91*mineral_mask);
		float turf_relief=0.;
		if(look_ground){
			// Grass, straw and soil compete by height, so every border is ragged.
			// Two turned scales of the same maps carry the middle distance.
			vec2 turned=vec2(dot(blade_axis,vec2(.799,.602)),dot(blade_axis,vec2(-.602,.799)));
			vec4 wide=texture(map_grassland,turned*.079+.045*(meadow.rg-.5));
			vec4 shingle=texture(map_riverpath,turned.yx*.205+.05*(tufts.rg-.5));
			float clump=.52*wide.b+.30*blades_hi.b+.18*blades.g;
			float relief=smoothstep(.26,.72,clump);
			float parch=dry_field*.62+.30*(wide.a-.45)+.16*(1.-md);
			parch-=.13*spring;
			float worn=max(trail,smoothstep(.40,.74,slope+.24*(wide.a-.5)))
				+.50*smoothstep(.61,.86,.52*loam+.30*wide.a+.18*tufts.r)*clearing;
			worn=clamp(worn+.30*pebbled*(1.-salt_mask),0.,1.);
			vec3 tall3=vec3(relief,.30+.58*wide.a*blades_hi.b*1.5,.20+.55*shingle.b);
			vec3 share=vec3(1.02-worn*.94-.62*smoothstep(.34,.66,parch),(1.-worn*.88)*smoothstep(.26,.70,parch),worn*1.06);
			vec3 w3=rival_blend(tall3,clamp(share,0.,1.2));
			float shade_v=mix(.52,1.36,relief);
			vec3 green=mix(vec3(.036,.074,.019),vec3(.094,.136,.031),.55*sunlit+.45*wide.b);
			green=mix(green,vec3(.052,.112,.030),.50*spring+.18*meadow.r);
			green*=shade_v*(.86+.28*blades.g);
			vec3 straw=mix(vec3(.108,.094,.030),vec3(.238,.192,.075),.60*wide.b+.40*blades_hi.a);
			straw*=mix(.62,1.26,relief)*(.88+.24*blades.b);
			vec3 earth=mix(vec3(.074,.046,.028),vec3(.196,.132,.078),.55*shingle.b+.45*loam);
			float pebble=smoothstep(.40,.80,shingle.a);
			earth=mix(earth,mix(vec3(.128,.108,.084),vec3(.232,.200,.156),tufts.b),pebble*.60);
			// Trodden ways: pale dusty middle, dark damp shoulder.
			float centre=smoothstep(.55,.98,trail);
			earth*=mix(.88,1.62,centre*(.60+.40*shingle.b));
			vec3 sward=(green*turf_tint)*w3.x+(straw*mix(vec3(1.),turf_tint,.5))*w3.y+earth*w3.z;
			// The turf stands a finger above bare soil and shades its own edge.
			float seam_v=4.*w3.z*(1.-w3.z);
			sward*=1.-.34*seam_v;
			float bloom_v=smoothstep(.74,.93,tips.r*.55+blades.a*.45)*w3.x*detail_fade*(.25+.5*spring);
			sward=mix(sward,vec3(.62,.50,.20),bloom_v*.55);
			vec3 baked=mix(vec3(.150,.082,.040),vec3(.400,.262,.140),.5*wide.b+.5*shingle.b)*mix(.7,1.2,relief);
			sward=mix(sward,baked,climate.y*(.50+.28*arroyo));
			float cover=(1.-salt_mask)*(1.-mineral_mask);
			land=mix(land,sward,cover);
			turf_relief=cover*(relief*.018*(w3.x+.6*w3.y)+w3.z*(shingle.b*.026-.030));
			// Seen from command height the nap would read as knitting: hold it back.
			turf_relief*=1.-.80*smoothstep(9.,26.,camera_range);
		}
		if(look_shore){
			// Bands by height above the sea. Cliffs drop straight in, no beach.
			float sandy=(1.-smoothstep(.16,.46,h+.16*(dune_hi.b-.5)+.10*(tufts.b-.5)))*(1.-smoothstep(.42,.78,slope))*(1.-.6*trail);
			float ripple=dune_hi.b*.65+dune_hi.a*.35;
			vec3 dry_sand=mix(vec3(.350,.304,.224),vec3(.520,.462,.352),.55*ripple+.45*tufts.a);
			dry_sand*=.84+.26*fine;
			// Weed, shell grit and driftwood at the high-water mark.
			float mark_h=.235+.06*(meadow.g-.5)+.05*(tufts.b-.5);
			float wrack=(1.-smoothstep(.010,.034+pixel_depth,abs(h-mark_h)))*smoothstep(.44,.60,.55*blades.b+.45*tips.g);
			dry_sand=mix(dry_sand,vec3(.052,.046,.026),wrack*.80);
			dry_sand=mix(dry_sand,vec3(.62,.58,.50),wrack*smoothstep(.66,.80,tips.a)*.8);
			float damp=1.-smoothstep(.0,.075,h-run_up-.055*(1.-.5*ripple));
			dry_sand*=mix(vec3(1.),vec3(.50,.50,.52),damp);
			land=mix(land,dry_sand,sandy);
			// A black tide line and weed on every rock that meets the sea.
			float reach_up=.33+.16*(tufts.r-.5)+.10*(shelf.g-.5);
			float wet_rock=(1.-smoothstep(reach_up*.55,reach_up,h))*smoothstep(.42,.78,slope);
			land=mix(land,rock*vec3(.30,.33,.34)+vec3(.004,.010,.006)*tufts.g,wet_rock*.92);
			salt_mask*=1.-wet_rock;
		}
		if(land_dress.x+land_dress.y+land_dress.z+land_dress.w>.001){
			float bare_v=(1.-smoothstep(.40,.80,slope))*(1.-.55*trail);
			vec4 far_v=texture(map_grassland,blade_axis*.031+.03*(meadow.gr-.5));
			if(land_dress.x>0.){
				// Wind ripples on low dunes, coarse gravel in the hollows, warm rock.
				float dune=.5+.5*sin(dot(m,vec2(.31,.52))+4.2*meadow.b+2.1*far_v.a);
				float crease=dune_hi.b*.62+dune_hi.a*.38;
				vec3 sand_v=mix(vec3(.375,.232,.112),vec3(.640,.452,.245),clamp(.42*dune+.34*crease+.30*far_v.b,0.,1.));
				sand_v=mix(sand_v,vec3(.700,.545,.335),smoothstep(.62,.95,dune)*.45);
				// Red sand lies in broad drifts between the pale one.
				sand_v=mix(sand_v,sand_v*vec3(1.02,.74,.56),.62*smoothstep(.44,.66,.6*meadow.a+.4*far_v.g));
				sand_v*=.80+.24*fine+.22*(crease-.5);
				float reg=smoothstep(.52,.74,.55*gravel_hi.a+.45*far_v.a+.25*(loam-.5))*(1.-smoothstep(.55,.9,dune));
				sand_v=mix(sand_v,mix(vec3(.255,.160,.088),vec3(.450,.310,.185),gravel_hi.b),reg*.40);
				// Fine ripples across the wind, fading where the camera is far.
				float ripple_v=sin(dot(m,vec2(3.1,5.2))+5.5*meadow.b+3.*far_v.a);
				sand_v*=1.+.055*ripple_v*(1.-reg)*(1.-smoothstep(30.,60.,camera_range));
				// A little scrub keeps to the damp ground by the water.
				float damp_v=1.-smoothstep(.45,1.05,h+.5*(far_v.a-.5));
				land=mix(land,sand_v,land_dress.x*bare_v*(1.-.42*damp_v*smoothstep(.40,.66,tufts.g*.6+meadow.b*.4)));
				float bed_v=.5+.27*sin(h*5.1+4.6*far_v.a+2.2*meadow.b)+.23*sin(h*13.7+7.4*far_v.b+3.1*loam);
				bed_v=mix(.5,bed_v,.45+.55*smoothstep(.36,.62,far_v.b));
				vec3 mesa=mix(vec3(.300,.128,.062),vec3(.560,.300,.150),bed_v)*(.62+.62*gravel_hi.b);
				land=mix(land,mesa,land_dress.x*smoothstep(.36,.74,slope)*smoothstep(.25,.5,h)*.80);
				// A road trodden by many feet: dark packed ground, two ruts, pale sand blown to its sides.
				if(old_roads){
					vec2 way_v=textureLod(old_road,(m*2.+vec2(256.5,128.5))/vec2(512.,256.),0.).rg;
					if(way_v.x<.99){
						// In half widths of the road. Its edge is frayed, sand has drifted over it in places;
						// the two ruts keep to its line and come and go.
						float off_v=way_v.x*3.6+1.1*(meadow.b-.5)+.9*(far_v.a-.5)+.6*(tufts.g-.5);
						float worn_v=way_v.y*bare_v*(1.-.25*smoothstep(.54,.70,.6*far_v.g+.4*meadow.r));
						float bed=1.-smoothstep(.50,1.70,off_v);
						float rut=(1.-smoothstep(.06,.24,abs(way_v.x*3.6+.16*(meadow.b-.5)-.46)))*smoothstep(.30,.62,.5*tufts.r+.5*far_v.b);
						land=mix(land,vec3(.720,.560,.350)*(.86+.24*fine),(1.-smoothstep(.2,1.1,abs(off_v-1.85)))*.36*worn_v);
						land=mix(land,mix(vec3(.215,.128,.066),vec3(.345,.220,.120),gravel_hi.b)*(1.-.30*rut),bed*.90*worn_v);
					}
				}
			}
			if(land_dress.y>0.){
				// Black cinders, pale ash in the hollows, rust where it cooled slowly.
				vec3 cinder_v=mix(vec3(.011,.012,.016),vec3(.050,.050,.057),.5*gravel_hi.b+.5*far_v.b);
				float drift_v=smoothstep(.44,.66,.6*far_v.b+.4*meadow.r+.12*(fine-.5));
				cinder_v=mix(cinder_v,vec3(.128,.128,.138)*(.72+.5*dune_hi.b),drift_v*.60*(1.-smoothstep(.3,.7,slope)));
				cinder_v=mix(cinder_v,vec3(.085,.036,.026),smoothstep(.60,.80,.6*far_v.a+.4*loam)*.40);
				// Some dry grass is left.
				float grown_v=smoothstep(.56,.72,.55*meadow.b+.45*far_v.a)*(1.-smoothstep(1.2,2.2,h))*smoothstep(.34,.60,tufts.g);
				land=mix(land,cinder_v,land_dress.y*(.97-.30*grown_v)*(1.-.14*trail));
				// The crust on the slopes still glows in its cracks, most near the crater.
				float near_v=1.-smoothstep(6.,17.,distance(m,landmarks.xy));
				float hot_v=smoothstep(.50,.66,far_v.a+.34*near_v)*smoothstep(.22,.50,slope+.30*near_v)*smoothstep(.7,1.4,h);
				float crack_v=1.-smoothstep(.0,.030+.6*pixel_depth,abs(.42*md+.36*noise(q*2.7+vec2(3.1,-1.4))+.22*noise(q*6.1+vec2(-1.7,5.2))+.08*(fine-.5)-.49));
				land=mix(land,vec3(.012,.010,.011),land_dress.y*hot_v*(.30+.55*crack_v));
				EMISSION+=mix(vec3(.95,.070,.006),vec3(3.1,.98,.10),crack_v*crack_v*crack_v)*land_dress.y*hot_v*crack_v*(.35+.65*eruption)*(.70+.30*sin(clock*.9+m.x*.8+m.y*.6));
			}
			if(land_dress.z>0.){
				// Leaves gather in drifts, thicker where the wood stands.
				float pile_v=smoothstep(.42,.70,.50*far_v.b+.30*meadow.r+.25*tufts.g);
				float leaf_v=smoothstep(.40,.62,.6*tufts.b+.4*blades_hi.a);
				vec3 fallen=mix(vec3(.300,.088,.022),vec3(.500,.250,.045),smoothstep(.35,.65,tufts.r));
				land=mix(land,fallen*(.60+.65*blades_hi.b),land_dress.z*pile_v*(.30+.45*leaf_v)*bare_v*smoothstep(.35,.6,h));
			}
			if(land_dress.w>0.){
				float moor=smoothstep(.46,.66,.55*far_v.a+.45*meadow.b)*smoothstep(.45,.8,h);
				// Heather stands in cushions, with grass showing between them.
				float cushion=smoothstep(.40,.60,.55*tufts.b+.45*blades_hi.a);
				vec3 heath=mix(vec3(.070,.058,.046),vec3(.310,.128,.262),cushion)*(.62+.76*blades_hi.b);
				land=mix(land,heath,land_dress.w*moor*(.24+.50*cushion)*bare_v);
				float crag_v=smoothstep(.55,.74,.5*gravel_hi.a+.5*loam);
				land=mix(land,mix(vec3(.105,.108,.112),vec3(.300,.300,.295),gravel_hi.b),land_dress.w*crag_v*.55*bare_v);
			}
		}
		float track_micro=mix((blades_hi.b-.49)*.013,(dune_hi.b-.5)*.032,salt_mask);
		track_micro=mix(track_micro,(gravel_hi.b-.5)*.011+(gravel_hi.a-.5)*.008,pebbled);
		if(look_ground)track_micro=mix(track_micro,turf_relief,(1.-salt_mask)*(1.-mineral_mask));
		float snow=.0;
		vec4 lay_v=vec4(.0,.0,.5,.0);
		float ragged=.0;
		float hot_soil=.0;
		// Relief of bare soil from the map's own slopes. Differencing its height
		// between pixels drew every texel as a little brick close up.
		vec2 grit_tilt=vec2(.0);
		if(lay_live && camera_range<120.){
			// The map is soft on purpose. The ground's own grain tears its edges.
			vec2 torn=(meadow.rg-.5)*.34+(tufts.rb-.5)*.30+detail_fade*(blades.rb-.5)*.10;
			lay_v=textureLod(lay_map,((m+torn)*4.+vec2(512.5,256.5))/vec2(1024.,512.),0.);
			ragged=.62*(tufts.a-.5)+.34*(md-.5)+.30*(fine-.5)*detail_fade;
			float dug=max(lay_v.g,climate.z*smoothstep(.35,.8,lay_v.r));
			if(dug>.02){
				float close_px=clamp(log2(max(.001,870.*metres_px)),0.,9.);
				vec4 grit=textureLod(map_riverpath,drift*.85+.03*(tufts.rg-.5),close_px);
				vec4 crumb=grit.abgr;
				if(detail_fade>.36)crumb=mix(crumb,textureLod(map_scree,drift.yx*.62+.05*(tufts.gb-.5),max(0.,close_px-.45)),smoothstep(.36,.60,detail_fade));
				float damp_v=max(climate.z,climate.w*.8);
				vec3 mud=mix(vec3(.066,.044,.030),vec3(.205,.140,.092),clamp(.62*grit.b+.38*tufts.b+.35*(crumb.g-.5),0.,1.));
				mud=mix(mud,vec3(.235,.205,.170)*(.55+.75*grit.b),smoothstep(.62,.84,grit.a)*.62);
				mud*=mix(.92,.70,damp_v);
				// Singed and trodden, more discreet where no snow had to melt.
				float g=lay_v.g+.38*ragged;
				float soil_v=mix(smoothstep(.20,.52,g)*.90,smoothstep(.17,.46,g),climate.z);
				hot_soil=soil_v*smoothstep(.02,.10,lay_v.g);
				float ash_v=smoothstep(.52,.86,g+.16*(crumb.r-.5))*hot_soil;
				vec3 cinder=mix(vec3(.030,.026,.024),vec3(.215,.205,.195),smoothstep(.40,.72,.55*crumb.g+.45*fine));
				// A little charcoal, scattered further than the ash.
				float coal_v=smoothstep(.71,.79,.35*crumb.r+.65*tips.b+.10*(g-.5))*smoothstep(.26,.55,g)*detail_fade;
				float worn_v=smoothstep(.36,.74,lay_v.r+.55*ragged)*climate.z;
				// Wet earth lies under the whole thaw, so no summer green shows at its rim.
				float under_v=climate.z*smoothstep(.02,.09,lay_v.g);
				float soil_all=max(max(hot_soil,worn_v),under_v);
				land=mix(land,mud,soil_all);
				land=mix(land,cinder,ash_v*.74);
				land=mix(land,vec3(.018,.015,.014),coal_v*hot_soil*.85);
				track_micro*=1.-soil_all;
				vec2 tilt_v=(grit.rg-.5)*2.1*soil_all;
				grit_tilt=tilt_v.x*vec2(.8317,-.5552)+tilt_v.y*vec2(.5551,.8317);
			}
		}
		if(climate.z>.001){
			// Wind drifts sampled in the local slope frame. The grain is
			// mip filtered independently of the 512 x 256 collision grid.
			vec2 terrain=vec2(dot(m,vec2(.743,.671)),dot(m,vec2(-.671,.743)));
			terrain+=vec2(.63,-.52)*h;
			vec4 crust=texture(currents,terrain*vec2(.071,.192));
			vec4 grain=texture(currents,terrain*vec2(.819,.635)+.021*crust.rg);
			vec4 tiny=texture(currents,terrain*vec2(2.17,3.546));
			// Blend samples, never UVs. Moving UVs by the slope would stretch
			// a transition along the rim. Dry land and shore keep their grain.
			crust=mix(crust,shelf,.92*frost_face);
			grain=mix(grain,shelf.agbr,.88*frost_face);
			tiny=mix(tiny,shelf.brga,.78*frost_face);
			float winter_detail=1.-smoothstep(76.,1078.,dot(VERTEX,VERTEX));
			float groove=crust.a-.49;
			float wind=(crust.b-.5)*.54+groove*.29+(grain.b-.5)*.17*winter_detail;
			float drift_band=smoothstep(.29,.69,.34*crust.r+.4*crust.b+.26*crust.g);
			float edge=smoothstep(.37,.79,grain.a*.48+drift_band*.52);
			float heaped=(lay_v.b-.502)*2.;
			// Snow lies on an old road too. Only its middle is kept half open.
			float road_v=smoothstep(.36,.82,trail+.30*ragged);
			float pack=climate.z*1.016-slope*.503-.16*road_v-.19+heaped*.46;
			snow=smoothstep(.026,.611,pack+.61*wind+.099*(grain.a-.5)*winter_detail+.078*(drift_band-.5));
			// Ways: soft and pressed at first, earth only where everybody walks.
			float print_px=max(footprint.x,footprint.y);
			vec3 up_p=p*(1./tide_radius);
			vec3 east_p=normalize(vec3(up_p.z,.0,-up_p.x)+vec3(.00001));
			float wear_v=snow>.02&&print_px<.12?trodden(m,print_four):0.;
			float trod_v=smoothstep(1.6,11.,wear_v+4.*ragged);
			float way_lay=smoothstep(.10,.66,lay_v.r+.50*ragged);
			float path_v=max(max(way_lay,trod_v*.92),road_v*.90);
			// Snow stays between the ruts, bare earth is the exception.
			float mire=max(smoothstep(.47,.93,lay_v.r+.60*ragged),max(smoothstep(18.,31.,wear_v+9.*ragged)*.6,smoothstep(.62,1.05,trail+.44*ragged)*.62));
			mire*=mix(.35,1.,smoothstep(.36,.62,grain.a));
			float slush=smoothstep(.015,.30,lay_v.g+.20*ragged);
			snow*=(1.-.72*mire)*(1.-hot_soil);
			snow*=1.-.30*slush*(1.-smoothstep(.25,.7,grain.a));
			// Where the wind keeps it thin the ground shows (its dry tufts: meadow.gdshader).
			snow*=1.-.30*clamp(-1.6*heaped-.12,0.,1.)*smoothstep(.42,.66,grain.b)*(1.-path_v);
			// Single grains that catch the light as the camera moves, near by only.
			float sparkle=0.;
			if(lay_body>0.&&print_px<.011){
				vec2 grid_v=m*76.;
				vec2 grain_v=floor(grid_v);
				vec3 lot_v=fract(grain_v.xyx*vec3(.1031,.1030,.0973));
				lot_v+=dot(lot_v,lot_v.yzx+33.33);
				lot_v=fract((lot_v.xxy+lot_v.yzz)*lot_v.zyx);
				float glance=.5+.5*sin(lot_v.y*41.+dot(VIEW,vec3(23.,31.,17.)));
				sparkle=step(.974,lot_v.x)*glance*glance*(1.-smoothstep(.12,.34,length(grid_v-grain_v-.5)))*(1.-smoothstep(.0045,.011,print_px))*(1.-path_v);
			}
			float blue=smoothstep(.02,.71,slope)*(.55+.35*drift_band);
			vec3 powder=mix(vec3(.379,.462,.59),vec3(.49,.548,.639),.80*drift_band+.20*edge);
			vec3 blanket=mix(powder,vec3(.286,.356,.493),blue);
			blanket*=1.+wind*.254+(.102*(grain.a-.5)+.063*(tiny.r-.5))*winter_detail;
			blanket+=vec3(.30,.285,.25)*sparkle;
			// Low drifts with a blue lee side, and fine ridges the wind left.
			float ridge=1.-abs(2.*grain.b-1.);
			float lee_v=smoothstep(.35,.72,crust.b*.6+crust.g*.4);
			blanket*=mix(vec3(.875,.915,.965),vec3(1.03),lee_v);
			blanket*=1.+(.13*(ridge-.62)*lee_v)*winter_detail*(1.-path_v);
			blanket*=1.+.10*max(0.,heaped);
			blanket*=mix(vec3(1.),vec3(.560,.585,.650)*(.95+.30*(grain.a-.5)),.94*path_v);
			blanket=mix(blanket,vec3(.205,.205,.215)*(.74+.55*grain.b),slush*.66);
			vec3 slate=mix(vec3(.073,.069,.083),vec3(.183,.158,.146),clamp(.17+.71*grain.b+.48*wind,.0,1.));
			slate=mix(slate,rock*vec3(.85,.93,1.19),.76*stone_mask*layer_weight);
			if(look_snow){
				// Snow falls from above and drifts with the wind. It fills hollows
				// and ledges first and leaves ribs, windward faces and paths bare.
				// Cliffs keep the layered cover that follows their own beds.
				float cliff=stone_mask*layer_weight;
				float rock_snow=snow;
				vec3 rock_blanket=blanket;
				vec3 rock_slate=slate;
				vec3 face_w=mat3(INV_VIEW_MATRIX)*NORMAL;
				vec3 up_w=normalize(p);
				vec3 east_w=normalize(vec3(up_w.z,.0,-up_w.x)+vec3(.00001));
				vec3 south_w=cross(east_w,up_w);
				float lee=dot(face_w,east_w*.86+south_w*.50);
				float rib=(shelf.g-.48)*stone_mask;
				float settle=1.30*climate.z-1.22*smoothstep(.34,.92,slope)+mix(.36,.15,cliff)*lee-1.05*rib-1.05*trail
					+.20*(drift_band-.5)+.20*(grain.a-.5)-.06;
				// Feet and sledges keep the ways open: thin, patchy snow over trodden earth.
				vec2 lay_v=mix(vec2(.08,.34),vec2(.0,.52),trail);
				snow=smoothstep(lay_v.x,lay_v.y,settle+.34*trail*(grain.r-.5));
				float depth_v=smoothstep(.30,.95,settle);
				powder=mix(vec3(.360,.430,.545),vec3(.520,.570,.640),depth_v*.75+.25*edge);
				blanket=powder*(1.+.20*wind+(.10*(grain.a-.5)+.05*(tiny.r-.5))*winter_detail);
				// Thin rim where the ground shows through and the snow is wet.
				blanket*=mix(vec3(.74,.80,.90),vec3(1.),smoothstep(.35,.95,snow));
				float glitter=smoothstep(.93,.995,tiny.g*.55+grain.b*.45)*(1.-smoothstep(9.,14.,camera_range));
				blanket+=vec3(.55,.52,.46)*glitter;
				slate=rock*vec3(.80,.86,1.0);
				float trodden=trail*(1.-stone_mask*layer_weight)*climate.z;
				vec3 slush=mix(vec3(.198,.146,.104),vec3(.290,.220,.158),.55*grain.b+.45*md)*(.80+.34*tiny.r)*(1.+.85*climate.w);
				// Whatever else lies bare is winter grass, never summer green.
				vec3 dun=vec3(dot(land,vec3(.40,.50,.10)))*vec3(1.22,.98,.74);
				land=mix(land,dun,climate.z*(1.-stone_mask)*(1.-trodden)*.75);
				land=mix(land,slush,trodden*.66);
				blanket*=mix(vec3(1.),vec3(.88,.82,.75),trodden*.8);
				snow=mix(snow,rock_snow,cliff);
				blanket=mix(blanket,rock_blanket,cliff);
				slate=mix(slate,rock_slate,cliff);
			}
			land=mix(land,slate,smoothstep(.26,.64,slope)*climate.z*.86);
			land=mix(land,blanket,snow);
			// The drift tangent follows the planet when the player turns.
			vec2 dimples=((grain.rg-.5)*mix(.085,.150,path_v)+(tiny.rg-.5)*mix(.027,.075,path_v))*winter_detail;
			dimples+=(crust.rg-.5)*.150*(1.-path_v);
			if(look_snow)dimples=mix((crust.rg-.5)*.34+(grain.rg-.5)*.17*winter_detail+(tiny.rg-.5)*.04*winter_detail,dimples,stone_mask*layer_weight);
			vec3 radial=up_p;
			vec3 east=east_p;
			vec3 south=cross(east,radial);
			vec3 relief=mat3(VIEW_MATRIX)*(east*dot(dimples,vec2(.743,-.671))+south*dot(dimples,vec2(.671,.743)));
			if(lay_body>0. && snow>.03){
				// Heaps and hollows of the wind catch the light on their own.
				vec2 at_lay=(m*4.+vec2(512.5,256.5))/vec2(1024.,512.);
				float b0=textureLod(lay_map,at_lay,0.).b;
				float bx=textureLod(lay_map,at_lay+vec2(1.5/1024.,0.),0.).b-b0;
				float by=textureLod(lay_map,at_lay+vec2(0.,1.5/512.),0.).b-b0;
				relief-=mat3(VIEW_MATRIX)*(east*bx+south*by)*.50*lay_body*(1.-path_v);
			}
			NORMAL=normalize(NORMAL+relief*snow);
			print_w=snow*(1.-smoothstep(.014,.042,mix(print_px,.5*(footprint.x+footprint.y),lay_body)))*(1.-.35*path_v);
			EMISSION+=vec3(.016,.012,.007)*snow*(.64+.36*drift_band)*(1.-.82*climate.x);
			// Night sky fills a shadow on snow with blue, also beside a warm fire.
			EMISSION+=vec3(.0,.020,.074)*snow*climate.x;
		}
		land=mix(land,land*vec3(.55,.65,.78),climate.w*.74);
		float scatter=smoothstep(.875,.969,.77*blades.r+.23*tips.a)*detail_fade;
		land+=vec3(.113,.086,.057)*scatter*(1.-snow);
		if(vapour>.001 && distance(m,marsh)<5.4){
			float ven=1.-smoothstep(2.3,4.34,length(m-marsh)+md*.69);
			float bubbles=noise(q*3.1+clock*.45);
			float lace=1.-smoothstep(.009,.068,abs(bubbles+.27*fine-.625));
			land=mix(land,vec3(.032,.068,.011),ven*vapour*.86);
			EMISSION+=vec3(.18,.37,.017)*(.23+.63*lace)*ven*vapour;
		}
		// Dark cooled slag on the outer face. The incandescent waterline
		// clips the physical moving lake where it actually meets stone.
		vec2 bowl_local=m-landmarks.xy;
		float crater=length(bowl_local)+.22*(md-.5);
		if(crater<5.96){
			float bed=1.-smoothstep(2.94,5.6,crater+low*.61);
			float grain=clamp(md*.52+fleck*.29+fine*.34,.0,1.);
			grain=mix(grain,dot(shelf.rgb,vec3(.34,.45,.21)),.84*frost_face);
			vec3 basalt=mix(vec3(.021,.017,.021),vec3(.107,.073,.064),grain);
			basalt*=.69+.66*turf;
			float exposed=smoothstep(2.22,3.54,crater)*snow;
			land=mix(land,basalt,bed*(1.-exposed*.86));
			float wall=1.-smoothstep(1.69,2.95,crater+md*.39);
			float heatline=1.-smoothstep(.0,.21,abs(h-2.69-crater_lift+.16*(fine-.5)));
			float skid=atan(bowl_local.y,bowl_local.x+.0001);
			float crease=sin(5.*skid+.87*crater+.74*md-.49*low);
			float ledge=smoothstep(.57,.98,crease+.26*md+.127*(fine-.5));
			float vein=noise(q*3.47+vec2(.09,-.11)*clock);
			float seam=1.-smoothstep(.002,.047,abs(.43*md+.43*vein+.14*fine-.48));
			float belt=1.-smoothstep(2.51,3.86,crater+low*.56);
			float film=smoothstep(.09,.95,eruption)*belt*ledge*seam;
			float scorch=wall*(.22+.24*md+.39*eruption);
			vec3 bronze=vec3(.316,.053,.009)*scorch*(.48+.38*vein+.48*grain);
			bronze+=vec3(1.24,.099,.004)*wall*heatline*(.27+.54*vein);
			EMISSION+=bronze+vec3(2.14,.271,.012)*film;
		}
		if(heat>.001 && distance(m,fault_axis.xy)<6.){
			vec2 d=m-fault_axis.xy;
			float a=dot(d,fault_axis.zw);
			float b=abs(dot(d,vec2(fault_axis.w,-fault_axis.z))+.28*sin(a*2.7)+.15*sin(a*6.)+.41*(md-.5)+.2*(fine-.5));
			float core=1.-smoothstep(.125,.375,b);
			float side=1.-smoothstep(.009,.051,abs(md*.79+low*.21+fine*.12-.51));
			float burn=(1.-smoothstep(3.3,5.3,abs(a)))*(1.-smoothstep(.18,1.63,b))*heat;
			land=mix(land,rock*.39,burn*.98);
			float flow=noise(q*5.7+vec2(.48*clock,.74*clock));
			EMISSION+=mix(vec3(1.7,.051,.004),vec3(3.87,1.44,.05),flow*flow)*burn*(core+.54*side+.13);
		}
		if(magma.z>.001 && distance(m,magma.xy)<5.4){
			vec2 nearpit=m-magma.xy;
			float rad=length(nearpit)+.27*(md-.5)+.19*(fine-.48);
			float crust=(1.-smoothstep(2.4,4.87,rad))*magma.z;
			float bed=1.-smoothstep(.52,1.04,rad);
			float boil=noise(q*4.7+vec2(.55*magma.w,.32*magma.w));
			float cracks=1.-smoothstep(.008,.075,abs(md*.74+fine*.21+boil*.23-.54));
			float run=sin(atan(nearpit.x,nearpit.y)*8.+md*2.35+fine*.74);
			float cap=smoothstep(.54,.91,run)*smoothstep(.73,1.13,rad);
			land=mix(land,mix(vec3(.048,.029,.026),rock*.46,md)*(.8+.47*fleck),crust);
			vec3 melt=mix(vec3(1.25,.049,.004),vec3(3.21,1.35,.095),boil*boil);
			EMISSION+=melt*crust*(bed*(.49+.51*boil)+cap*(.052+.72*cracks)+.26*cracks);
		}
		// Broad transmission lobe for sun shining through a low canopy.
		// Mask the shoreline, rock, paths, snow and bare or burnt earth.
		float velvet=smoothstep(.25,.91,sand)*(1.-smoothstep(.22,.64,slope))
			*(1.-trail)*(1.-snow)*(1.-climate.y)*(1.-climate.x)*(1.-.75*climate.w);
		vec3 solar_view=mat3(VIEW_MATRIX)*turf_sun;
		float glow=clamp(.53-.47*dot(VIEW,solar_view),0.,1.);
		float graze=1.-clamp(dot(NORMAL,VIEW),0.,1.);
		float wrap=clamp(.76+.63*dot(NORMAL,solar_view),0.,1.);
		float halo=(.064+glow*glow*(.107+.269*graze))*(1.+detail_fade*.58*(blades.g-.5))*wrap;
		EMISSION+=land*vec3(1.12,1.04,.59)*bounce.rgb*(velvet*halo);
		// Microfibres stay attached to the ground. Foot pressure bends the nap
		// in the direction of travel. Living tips give way to the ash pass below.
		if(meadow_kind>0 && climate.z<.42 && camera_range<26.){
			float canopy=(1.-trail)*(1.-outcrop)*clearing*smoothstep(.39,.92,sand)
				*(1.-smoothstep(.02,.42,climate.z))*(1.-smoothstep(14.,26.,camera_range))*(1.-.9*land_dress.y);
			vec3 push=textureLod(trample,m/vec2(256.,128.)+.5,0.).rgb;
			vec2 sweep=(push.rg-.5)*2.*push.b;
			float gust=breeze*(.42+.44*forest_weather.y)+.27*sin(dot(m,vec2(-.83,1.58))-forest_weather.x*2.35);
			float dry=smoothstep(.0,.86,climate.y);
			vec3 honey=field_honey(meadow,tufts,dry);
			float nap=0.;
			if(meadow_kind!=2){
				vec2 brush_dir=normalize(vec2(.88,.4)+.94*(meadow.rg-.5)+.46*sweep);
				vec2 lean=brush_dir*(gust*.054+.036)+sweep*.097;
				vec2 fibres=comb+lean*(.35+.85*tufts.a)+.095*(tufts.ga-.5)+.047*(blades.ab-.5);
				vec4 detail=texture(currents,vec2(fibres.x*3.4+.62*fibres.y,fibres.y*1.29));
				vec4 lay=texture(currents,vec2(fibres.y*2.41+.84*fibres.x,fibres.x*.87));
				nap=(smoothstep(.32,.84,detail.g*.65+lay.r*.35)-.42)*(meadow_kind==3?.092:.19)*detail_fade;
				nap+=.043*gust*(.32+.68*tufts.a);
			}
			land=mix(land,mix(land,honey*turf_tint,.22+.09*dry)*(1.+nap*(1.-push.b)-.235*push.b),canopy);
		}
		// Travel across the islands with the prevailing wind. Keep cloud
		// shade broad and tint it blue without flattening the local normals.
		vec2 cloud_drift=m*.0201+vec2(.0041,.0014)*t;
		vec2 cover=textureLod(overcast,cloud_drift,1.44+2.4*land_dress.x).rg;
		// On bare sand a blue shade with a firm edge looks like a stain.
		float shade=smoothstep(.33-.13*land_dress.x,.68+.14*land_dress.x,cover.x*.81+cover.y*.19);
		float bright=(1.-climate.x)*(1.-.59*climate.w);
		land*=mix(vec3(1.),mix(vec3(1.185,1.115,1.02),mix(vec3(.616,.743,.926),vec3(.90,.83,.78),land_dress.x),shade),bright);
		float rugged=mineral_mask*(1.-snow);
		float micro=track_micro*(1.-snow)*(.16+.84*polish);
		// Magnified, the height maps would show their texels: hand over to slopes.
		float near_v=1.-smoothstep(.0026,.0056,metres_px);
		if(near_v>.01){
			micro*=1.-.85*near_v;
			vec2 g_v=(gravel_hi.rg-.5)*pebbled*near_v;
			vec2 d_v=(dune_hi.rg-.5)*salt_mask*(1.-pebbled)*1.5*near_v;
			grit_tilt+=(g_v.x*vec2(.8317,-.5552)+g_v.y*vec2(.5551,.8317)+d_v.x*vec2(.787,.617)+d_v.y*vec2(-.617,.787))*(1.-hot_soil);
		}
		if(dot(grit_tilt,grit_tilt)>.00001){
			vec3 up_g=p*(1./tide_radius);
			vec3 east_g=normalize(vec3(up_g.z,.0,-up_g.x)+vec3(.00001));
			NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*(east_g*grit_tilt.x+cross(east_g,up_g)*grit_tilt.y)*(1.-snow)*(1.-rugged));
		}
		vec3 geom_n=normalize(mix(NORMAL,face_n,rugged*.36));
		vec3 relief3=rock_gradient-geom_n*dot(geom_n,rock_gradient);
		relief3*=inversesqrt(1.+.8*dot(relief3,relief3))*(.21+.79*polish);
		NORMAL=normalize(mix(carved_normal(geom_n,VERTEX,micro),normalize(geom_n-relief3),rugged));
		ALBEDO=land;
		float shore_glow=(1.-smoothstep(.08,.72,sand))*(1.-trail)*(1.-snow);
		float open_ground=(1.-outcrop)*(1.-trail)*(1.-snow)*(1.-climate.x);
		EMISSION+=land*vec3(.115,.074,.035)*bounce.rgb*open_ground*(.39+.61*shore_glow);
		way_v=trail;
		ROUGHNESS=mix(mix(.89,.92,shore_glow),.819-.229*pore,rugged)-(.424-.198*rugged)*climate.w;
		// The dark grains stay wet for another beat after the foam retreats.
		// A thin sky sheen travels down the slope. Snow and bare rock keep
		// their existing roughness outside that moving film.
		float sheen=wet_edge*max(.0,wet_lag*17.4)*(1.-snow);
		EMISSION+=mix(vec3(.096,.186,.265),vec3(.272,.139,.081),dusk)*sheen
			*(.038+.263*graze*graze)*(1.-.84*climate.x);
		ROUGHNESS=mix(ROUGHNESS,.221-.072*sheen,wet_edge*(1.-snow));
		SPECULAR=.108+.195*rugged+.128*climate.w+.25*wet_edge*(1.-snow);
		if(look_shore && h<.36){
			// The last wave leaves a mirror that drains away downhill.
			float beach_v=(1.-smoothstep(.42,.78,slope))*(1.-snow);
			float glass=(1.-smoothstep(-.012,.030+.035*film_left,h-run_up-.012*(dune_hi.b-.5)))*beach_v;
			float spray_wet=(1.-smoothstep(.12,.34,h))*smoothstep(.42,.78,slope)*(1.-snow);
			ROUGHNESS=mix(ROUGHNESS,.11,glass);
			ROUGHNESS=mix(ROUGHNESS,.34,spray_wet*.8);
			SPECULAR=mix(SPECULAR,.55,max(glass,spray_wet*.7));
			vec3 sky_v=mix(vec3(.150,.300,.470),vec3(.66,.31,.17),dusk);
			sky_v=mix(sky_v,vec3(.16,.19,.22),climate.w)*(1.-.93*climate.x)+vec3(.012,.024,.055)*climate.x;
			float grz=1.-clamp(dot(normalize(mix(NORMAL,shore_normal,.8)),VIEW),0.,1.);
			EMISSION+=sky_v*glass*(.055+.62*grz*grz*grz);
			ALBEDO*=1.-.34*glass;
			float froth_v=surf_foam*(1.-snow);
			ALBEDO=mix(ALBEDO,vec3(.80,.86,.86),froth_v);
			EMISSION+=vec3(.10,.125,.13)*froth_v*(1.-.9*climate.x);
			ROUGHNESS=mix(ROUGHNESS,.62,froth_v);
		}
		// After the spray and sparks clear the ground still tells you where
		// a spell landed. Stains use the terrain's world-anchored grain.
		if(aftermath_live){
			vec2 sweep=(meadow.rg-.5)*.37+(tufts.ba-.5)*.194
				+detail_fade*(blades.rb-.5)*.073;
			vec4 stamp=textureLod(aftermath_map,(m+sweep)/vec2(256.,128.)+.5,0.);
			vec4 residue=max(vec4(0.),stamp-aftermath_fade);
			if(dot(residue,vec4(1.))>.004){
				float variegation=.52*md+.31*tufts.a+.17*fine;
				vec4 ink=smoothstep(vec4(.012),vec4(.84,.80,.71,.86),residue*(.92+variegation*.24));
				float wetness=ink.r;
				float ash=ink.g;
				float dug=ink.a*(1.-ash*.73);
				float exposed=clamp(dug+.82*ash+.5*wetness,.0,1.);
				float char_tone=smoothstep(.22,.85,variegation+.21*(tips.r-.5)*detail_fade);
				vec3 stain=mix(vec3(.051,.022,.011),vec3(.21,.100,.040),char_tone);
				ALBEDO=mix(ALBEDO,stain*vec3(.93,.88,.84),dug*.76);
				vec3 coal=mix(vec3(.011,.009,.009),vec3(.064,.037,.026),char_tone);
				coal+=.032*ash*smoothstep(.63,.86,variegation)*vec3(.83,.78,.72);
				float fissure=0.;
				if(look_ground){
					// Burnt turf bakes, shrinks and splits. Pale ash gathers on the rim.
					vec4 baked_v=textureLod(map_scree,m*.62+.07*(tufts.rg-.5),clamp(log2(max(.001,635.*metres_px)),0.,7.));
					fissure=(1.-smoothstep(.12,.74,baked_v.b))*(1.-smoothstep(.05,.16,metres_px));
					coal=mix(coal*(.55+.95*baked_v.r),vec3(.004,.003,.003),fissure*.85);
					float rim_v=smoothstep(.10,.34,ash)*(1.-smoothstep(.42,.80,ash));
					coal=mix(coal,vec3(.170,.162,.152)*(.60+.7*baked_v.g),rim_v*smoothstep(.35,.62,variegation+.22*(baked_v.a-.5))*.75);
				}
				ALBEDO=mix(ALBEDO,coal,ash*.943);
				EMISSION*=1.-.49*exposed;
				float embers=ink.b*(1.-smoothstep(.0,.36,residue.r))*(1.-.74*climate.w);
				float redline=smoothstep(.52,.735,variegation+.31*detail_fade*(blades.b-.5));
				EMISSION+=vec3(.85,.093,.007)*embers*(.052+.57*redline*redline);
				if(look_ground)EMISSION+=vec3(1.35,.20,.018)*embers*fissure*(.55+.45*sin(clock*2.1+m.x*3.+tufts.r*9.));
				float pools=wetness*(1.-.63*smoothstep(.16,.54,slope));
				vec3 silt=mix(vec3(.053,.039,.023),vec3(.112,.091,.054),variegation);
				vec3 drenched=mix(ALBEDO*vec3(.44,.55,.57),silt,.21*(1.-ash));
				drenched+=vec3(.004,.012,.017)*(.4+graze);
				ALBEDO=mix(ALBEDO,drenched,wetness);
				ROUGHNESS=mix(ROUGHNESS,.215+.19*variegation,pools);
				SPECULAR=mix(SPECULAR,.312,pools);
				float glaze=(.061+.165*graze*graze)*(.58+.42*variegation);
				EMISSION+=vec3(.11,.214,.286)*pools*glaze*(1.-.84*climate.x);
			}
		}
