// Body for both seas (sea_look, sea_swell) in the sea branch of globe.gdshader. Needs
// h, t, wind, ripple, radial and pixel_size. Gives rise_all, stir_lift, stir_foam, stir_crest.
// Costs nothing while no Undertow turns anywhere: stir_num is 0.
		// The sea around a whirlpool (Undertow): rings that run out, ripples on
		// them, foam on broken crests, and streaks drawn in to the rim.
		vec3 rise_all=rise;
		float stir_lift=.0;
		float stir_foam=.0;
		float stir_crest=.0;
		float stir_shade=1.;
		// The rings are flat at the border of this circle, so no seam can show there.
		if(stir_there.x>.001){
			float open_bed=smoothstep(.0,.30,-h);
			float stir_span=dot(VERTEX,VERTEX);
			float stir_near=1.-smoothstep(120.,1500.,stir_span);
			float rag=.55*ripple.b+.45*ripple.a;
			float fine_lod=log2(clamp(pixel_size*330.,1.,64.));
			vec4 torn_map=textureLod(currents,wind*.085+vec2(.013,-.008)*t,max(0.,log2(clamp(pixel_size*float(textureSize(currents,0).x)*.085,1.,256.))));
			vec3 stir_rise=vec3(.0);
			vec3 stir_pos=radial*tide_radius;
			for(int i=0;i<stir_num;i++){
				vec3 rel=stir_pos-stir_at[i].xyz;
				float R=stir_at[i].w;
				float r=length(rel);
				vec4 run=stir_run[i];
				if(r>stir_far[i]||stir_idle(i,r))continue;
				float calm=stir_num>1?min(1.,stir_there.y/stir_wall(i,r)):1.;
				vec3 mark;
				vec4 wave=stir_one(i,rel,r,calm,true,mark);
				float strong=mark.y*run.y*open_bed;
				stir_lift+=wave.x*open_bed;
				stir_rise+=wave.yzw*open_bed;
				// Fine ripples ride outwards on the swell, in broken fans.
				vec3 out_dir=rel/max(.05,r);
				float fan=smoothstep(.30,.68,torn_map.g)*stir_near*strong;
				if(fan>.02){
					float r1=9.4*r-9.*run.x+3.*torn_map.r;
					float r2=15.1*r-12.*run.x-5.*torn_map.b;
					stir_rise+=out_dir*(.20*cos(r1)+.15*cos(r2))*(fan-.02);
				}
				// Crests break in places, lace stays behind them.
				float torn=smoothstep(.49,.65,torn_map.b+.11*(strong-.75)+.12*(rag-.5));
				float lip=smoothstep(.76,1.02,mark.x+.26*(rag-.5));
				float lace=strong*torn*(1.-smoothstep(.02,.42,mark.z));
				if(lace>.02){
					float net=textureLod(map_ocean,wind*.33+vec2(.012,-.02)*t+.03*(ripple.rg-.5),fine_lod).a;
					lace*=smoothstep(.40,.72,net+.30*(rag-.5));
				}
				stir_foam+=strong*torn*lip*(.25+.95*rag)+.26*lace;
				stir_crest+=strong*smoothstep(.1,1.,mark.x);
				// The whirlpool draws the water in: long streaks wind to its rim.
				float pull=smoothstep(.0,.7,run.x)*(1.-smoothstep(6.,9.6,run.x))*run.y;
				pull*=smoothstep(R*.55,R*.86,r)*(1.-smoothstep(R*.95,R*1.95,r))*open_bed*calm;
				if(pull>.004){
					vec3 hub=normalize(stir_at[i].xyz);
					vec3 hub_x=normalize(vec3(hub.z,.0,-hub.x)+vec3(.00001));
					float around=atan(dot(rel,cross(hub_x,hub)),dot(rel,hub_x));
					float far_in=log(r/(R*.94));
					float s0=(around+3.1*far_in-run.w)*.1591549;
					float lod=log2(clamp(pixel_size*230./r,1.,64.));
					vec4 thread=textureLod(currents,vec2(s0*7.,far_in*.60+.12*run.x),lod+.6);
					float line=smoothstep(.50,.84,.60*thread.b+.40*thread.g+.07*pull);
					stir_foam+=pull*line*(.12+.72*rag);
					stir_rise+=(cross(radial,out_dir)*.6+out_dir)*(thread.r-.5)*.55*pull*stir_near;
				}
			}
			stir_rise-=radial*dot(stir_rise,radial);
			// Many rings at once never stand steeper than water can.
			stir_rise/=1.+.35*dot(stir_rise,stir_rise);
			stir_foam=min(stir_foam,1.)*mix(.55,1.,1.-smoothstep(500.,3400.,stir_span));
			rise_all+=stir_rise;
			// The side of a wave towards the sun is lighter, its back lies in shade.
			stir_shade=clamp(1.-1.05*dot(stir_rise,sunlight),.52,1.55);
		}
