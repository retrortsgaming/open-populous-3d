shader_type spatial;
#include "res://land_air.gdshaderinc"
// Artist meshes remain one draw while UV2 assigns each rigid region to
// its pivot. Match the dye and reed treatments of team and landscape.
global uniform vec4 bounce;
global uniform vec4 amber_edge;
#include "res://sun_scatter.gdshaderinc"
uniform sampler2D map:source_color,filter_linear_mipmap_anisotropic;
uniform vec4 climate;
uniform bool red=false;
uniform bool hull=false;
uniform int yard=0;
uniform vec3 banner=vec3(0.);
uniform int detail=0;
uniform vec2 sentry_frame;
uniform vec3 stretch=vec3(1.);
uniform vec4 motion[64];
uniform float charred;
uniform float age;
varying vec3 local;
varying float top;
varying vec4 state;

float hash(vec2 p){
	vec3 z=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	z+=dot(z,z.yzx+33.33);
	return fract((z.x+z.y)*z.z);
}
float noise(vec2 q){
	vec2 i=floor(q);vec2 f=fract(q);f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x),mix(hash(i+vec2(0.,1.)),hash(i+1.),f.x),f.y);
}
void vertex(){
	int k=int(UV2.x+.5)*4;
	vec4 x=motion[k];
	vec4 y=motion[k+1];
	vec4 z=motion[k+2];
	state=motion[k+3]; // lens cutoff, release, heat, water
	mat3 turn=mat3(x.xyz,y.xyz,z.xyz);
	// Smoothly taper only the Long Tide lookout's flared foot, in metres.
	if(detail==3 && sentry_frame.y>0.0){
		float level=sentry_frame.x+sentry_frame.y*VERTEX.y;
		if(level<.72){
			float radius=length(stretch.xz*VERTEX.xz);
			float excess=max(0.0,radius-(.518-.151*level)+.026);
			VERTEX.xz*=1.0-(1.0-smoothstep(.49,.72,level))*excess*excess/max(.00001,radius*(excess+.026));
		}
	}
	if((detail==1&&VERTEX.y>.025)||(detail==3&&VERTEX.y>.48)){
		float angle=atan(VERTEX.x,VERTEX.z);
		float blade=hash(vec2(floor(angle*176.),floor(VERTEX.y*24.)));
		VERTEX.y+=.024*(blade-.5);
	}
	local=VERTEX;
	VERTEX=turn*(local*stretch)+vec3(x.w,y.w,z.w);
	NORMAL=normalize(turn*(NORMAL/stretch));
	top=dot(normalize((MODEL_MATRIX*vec4(VERTEX,1.)).xyz),normalize(MODEL_NORMAL_MATRIX*NORMAL));
}

void fragment(){
	float cover=state.x;
	if(cover>.00001){
		// Same coverage threshold as sight_coverage.gd in the handoff.
		vec2 pixel=floor(FRAGCOORD.xy);
		vec2 tile=floor(pixel/3.);
		vec3 seed=fract(tile.xyx*.1031);
		seed+=dot(seed,seed.yzx+33.33);
		float mask=fract(52.982*fract(dot(pixel,vec2(.06711056,.00583715)))+.49*fract((seed.x+seed.y)*seed.z));
		if(mask<cover)discard;
	}
	vec3 albedo=texture(map,UV).rgb;
	float scatter_scale=.76;
	float linen=.0;
	float material_kind=UV2.y;
	EMISSION=vec3(0.);
	SPECULAR=.225;
	if(material_kind>.5){
		// Dark end grain and broken rushes only on sealed cut faces.
		// The phase travels with the physical cut through every bounce.
		vec2 q=UV+vec2(.107,-.034);
		vec2 edge=fwidth(q);
		float spread=max(edge.x,edge.y);
		float sponge=noise(q*17.);
		float thread=mix(.5,noise(q*vec2(71.,9.)+sponge),1.-smoothstep(.008,.04,spread));
		float fibre=mix(.5,noise(q*vec2(168.,32.)+.8*thread),1.-smoothstep(.002,.021,spread));
		float density=.43*sponge+.29*thread+.28*fibre;
		// Exposed grain picks up its pigment from the actual atlas.
		// Fold within a single painted island, clear of the white seams.
		vec2 cell=sin(vec2(21.*q.x+5.23*q.y,14.18*q.y-2.67*q.x)+.39*sponge);
		vec3 surface=mix(vec3(.067,.016,.005),vec3(.236,.085,.023),density);
		float bite=.006*density+.0015*(fibre-.5);
		if(material_kind>1.5 && material_kind<2.5){
			vec2 knot=vec2(.535,.304);
			vec2 reach=vec2(.024,.041);
			if(detail==1){
				knot=vec2(.645,.171);
				reach=vec2(.061,.047);
			}else if(detail<0){
				knot=vec2(.318,.313);
				reach=vec2(.066,.038);
			}
			vec3 thatch=texture(map,knot+reach*cell).rgb;
			if(detail==0)thatch=vec3(.382,.183,.053);
			float radius=length(local.xz);
			// A tied ring of rushes has a dense outer edge and a dim
			// porous core. Read the courses on the newly exposed face.
			float ratio=radius/max(.104,.94-local.y);
			if(detail==1)ratio=length(vec2(local.x*.63,local.z))/max(.138,.641-local.y);
			float crust=smoothstep(.29,.92,ratio+.091*(sponge-.5));
			float lay=(local.y+.32*radius)*(detail==3?36.:23.);
			float stripe=fract(lay+.27*thread+.154*sponge);
			float binder=1.-smoothstep(.024,.223,min(stripe,1.-stripe));
			binder*=1.-smoothstep(.36,1.,fwidth(lay));
			float reed=1.-smoothstep(.036,.16,abs(thread-.475));
			vec3 pigment=mix(thatch,vec3(.293,.116,.031),.26);
			float shell=.41+.594*crust;
			float crack=clamp(.24+.54*density-.257*binder-.088*reed,.059,.88);
			surface=pigment*shell*crack+vec3(.021,.007,.002);
			bite+=.012*(thread-.5)-.007*binder+.002*reed;
		}else if(material_kind>2.5){
			float grit=mix(.5,noise(vec2(q.x*51.,q.y*42.)),1.-smoothstep(.008,.047,spread));
			float strata=.55*sponge+.22*grit+.23*thread;
			surface=mix(vec3(.043,.027,.019),vec3(.241,.173,.112),strata);
			if(material_kind>3.5)surface*=vec3(1.34,1.14,.91);
		}else if(detail==1 || detail==3 || detail<0){
			vec2 timber=detail==3?vec2(.171,.579):detail==1?vec2(.334,.891):vec2(.467,.837);
			vec3 grain=texture(map,timber+cell*vec2(.034,.022)).rgb;
			surface=mix(surface,grain*(.62+.51*thread),.43);
		}
		float depth=.64+.29*state.y;
		ALBEDO=depth*surface*(.68+.46*density);
		NORMAL=surface_relief(NORMAL,VERTEX,bite);
		ROUGHNESS=.88;
		SPECULAR=.164;
	}else if(detail<0){
		vec3 a=albedo;
		float mask=smoothstep(.015,.09,min(a.g,a.b)-a.r);
		vec3 col=red?vec3(1.04,.073,.028):vec3(.018,.079,.68);
		if(banner.g>.001)col=banner;
		ALBEDO=mix(mix(a,vec3(dot(a,vec3(.3,.55,.15))),.36)*.73,col*(max(a.g,a.b)+.13),mask*.94);
		float bump=dot(a,vec3(.3,.55,.15))*.0023;
		float wear=fract(sin(dot(floor(UV*700.),vec2(23.7,77.04)))*255.62);
		float angle=atan(local.x,local.z);
		float blade=fract(sin(floor(angle*134.)+floor(local.y*21.)*.167)*783.19);
		wear=mix(.5,wear,1.-smoothstep(.23,1.11,length(fwidth(UV))*700.));
		float sheaf=sin(angle*113.+.71*sin(5.*angle+2.*local.y)+sin(local.y*9.));
		blade=mix(.5,blade,1.-smoothstep(.26,1.36,fwidth(angle)*134.));
		blade+=.23*sheaf*(1.-smoothstep(.35,2.4,fwidth(angle)*113.));
		float luma=dot(a,vec3(.31,.52,.17));
		float roof=smoothstep(-.3,-.08,local.y)*(1.-mask);
		bump+=.014*roof*blade+.0016*wear;
		float ripple=sin(angle*4.+sin(local.y*14.)+local.y*7.);
		ALBEDO=mix(ALBEDO,vec3(.43,.335,.203)*(.77+.27*wear),smoothstep(.07,.17,luma)*(1.-roof)*.55*(1.-mask));
		ALBEDO=mix(ALBEDO,col*.55,smoothstep(.69,.78,ripple)*(1.-roof)*(1.-mask)*smoothstep(-.73,-.6,local.y)*.86);
		ALBEDO*=.69+.38*wear+(.39*blade-.089)*roof;
		ALBEDO+=vec3(.095,.044,.007)*roof*blade;
		ALBEDO=mix(ALBEDO,vec3(.62,.67,.76)*(.78+.18*wear),climate.z*smoothstep(.16,.73,top+.14*wear));
		NORMAL=surface_relief(NORMAL,VERTEX,bump);
		EMISSION=col*mask*(.033+climate.x*.113);
		if(banner.g>.001){ALBEDO=mix(ALBEDO,banner*(.43+.75*a.b),mask); EMISSION+=mask*banner*.26;}
		ROUGHNESS=mix(.88,.55,climate.w);
		SPECULAR=.191;
		scatter_scale=.69;
		linen=mask*.23;
	}else{
		vec3 c=albedo;
		if(yard>0){
		// Whatever is painted green-blue on the picture takes the colour of its
		// side: the dyed stripes, the bands on the posts, the stem of the boat.
		// Weave, folds and wood grain live in the brightness of that paint.
		vec3 team=yard==1?vec3(.012,.062,.36):vec3(.47,.024,.012);
		float cloth=smoothstep(.8,1.5,albedo.g/max(albedo.r,.001))*smoothstep(.012,.03,albedo.g);
		float dyed=.16+4.1*albedo.g;
		c=mix(c,mix(team*dyed,vec3(.16)*dyed,.035),cloth);
		scatter_scale=mix(.15,.36,cloth);
		}else if(hull && red){
			float dye=smoothstep(.03,.13,albedo.b-albedo.r);
			c=mix(c,vec3(.65,.029,.012)*(.28+albedo.b),dye);
		}
		float grain=dot(albedo,vec3(.27,.58,.15));
		float fibres=.0;
		float sculpt=grain*.0054;
		if(detail>0){
			vec2 q=vec2(local.x+.63*local.z,local.y+.31*local.z);
			vec2 px=fwidth(q);
			float spread=max(px.x,px.y);
			vec3 visible=1.-smoothstep(vec3(.32),vec3(1.15),spread*vec3(22.2,76.5,245.));
			float a=mix(.5,noise(q*22.2),visible.x);
			float b=mix(.5,noise(q*76.5),visible.y);
			float d=mix(.5,noise(q*245.),visible.z);
			float fleck=a*.41+b*.31+d*.28;
			vec2 curl_uv=vec2(atan(local.x,local.z),local.y);
			vec2 bundle=curl_uv*vec2(26.,5.3);
			bundle.x+=.51*a+.96*local.y;
			float wide=mix(.5,noise(bundle),1.-smoothstep(.42,1.62,fwidth(bundle.x)));
			float reeds=mix(.5,noise(curl_uv*vec2(113.,19.)),1.-smoothstep(.31,1.2,fwidth(curl_uv.x)*113.));
			float grain2=.58*wide+.42*reeds;
			fibres=(detail==1 || detail==3)?smoothstep(.035,.154,albedo.r-albedo.b)*smoothstep(.02,.23,grain):.0;
			sculpt+=mix((a-.5)*.0063+(b-.5)*.0023,(wide-.5)*.021+(reeds-.5)*.0061,fibres);
			c*=.47+fleck*.93+.27*grain2;
			// Irregular overlapping sheaves over the eaves. Retain the hand
			// painted team colours and average the ties away at a distance.
			float course=local.y*6.28+.139*wide+.069*reeds;
			float terrace=fract(course);
			float cut_end=smoothstep(.74,.97,terrace)-smoothstep(.965,.999,terrace);
			float cuff=smoothstep(.015,.104,terrace)*(1.-smoothstep(.084,.353,terrace));
			c*=1.+(.16*cuff-.23*cut_end)*fibres*visible.x;
			sculpt+=.014*(cuff-cut_end)*fibres*visible.x;
			float fringe=(1.-smoothstep(.0,.24,fract(course)))*visible.x;
			float shade_line=smoothstep(.71,.99,fract(course))*visible.x;
			sculpt+=fibres*(.013*fringe-.008*shade_line+.008*(grain2-.5));
			float earth=1.-smoothstep(-.49,-.18,local.y+.13*(a-.5));
			c*=mix(vec3(1.),vec3(.54,.44,.28),earth*.75);
			if(detail==1){
				float straw=smoothstep(.04,.17,albedo.r-albedo.b)*smoothstep(.06,.27,grain);
				vec3 thatch=mix(vec3(.132,.043,.012),vec3(.71,.423,.127),.18*a+.63*grain2+.19*b);
				c=mix(c,thatch,straw*.8);
				if(local.y<.14 && local.y>-.51 && albedo.b>.35){
					vec2 point=vec2((abs(local.x)-.563)*.87,local.y+.335);
					float l=length(point);
					float s=sin(l*55.-atan(point.y,point.x)*2.1);
					float pigment=smoothstep(.13,.21,s+.35*(b-.5))*(1.-smoothstep(.128,.148,l));
					c=mix(c,hull&&red?vec3(.52,.039,.011):vec3(.024,.068,.37),pigment*.94);
				}
			}
			if(detail==2){
				c=mix(c,c*vec3(.64,.74,.36),smoothstep(.58,.8,fleck+.17*earth));
				c*=.82;
			}
			if(detail==3){
				float angle=atan(local.x,local.z);
				float windows=smoothstep(.16,.21,local.y)*(1.-smoothstep(.422,.485,local.y));
				float panel=windows*smoothstep(.076,.29,grain);
				float bands=sin(angle*16.+.4)*.5+.5;
				float wicker=(1.-smoothstep(.045,.15,abs(sin((angle+local.y*2.7)*16.))))+(1.-smoothstep(.045,.15,abs(sin((angle-local.y*2.7)*16.))));
				panel*=1.-min(1.,wicker)*.72;
				vec3 pigment=red?vec3(.46,.036,.012):vec3(.011,.044,.289);
				float daylight=1.-climate.x;
				c=mix(c,pigment*(.5+fleck),panel*daylight*.85);
				c=mix(c,vec3(.22,.066,.007)*(.49+b),panel*climate.x);
				EMISSION+=vec3(.74,.188,.014)*panel*climate.x*(.72+.29*bands);
				if(local.y<.151){
					float curl=angle*3.1+sin(local.y*8.)*.61+local.y*6.37;
					float mark=smoothstep(.5,.58,cos(curl)+.16*(b-.5));
					vec3 wall=mix(vec3(.59,.45,.282),pigment,mark);
					wall*=.54+.81*fleck+.15*d;
					c=mix(c,wall,smoothstep(-.86,-.52,local.y)*(1.-smoothstep(-.06,.16,local.y))*.94);
				}
				if(local.y>.46){
					c*=.25+.98*grain2+.29*d;
				}
			}
			c*=mix(vec3(1.),vec3(1.165,1.027,.861)*(.73+.52*wide+.41*fringe-.38*shade_line),fibres);
		}
		float dust=smoothstep(.12,.77,top+.45*(grain-.31))*climate.z;
		if(banner.g>.001){
			float dye=smoothstep(.018,.11,c.b-max(c.r,c.g));
			c=mix(c,banner*(.33+c.b*.86),dye);
		}
		ALBEDO=mix(c*(1.-climate.w*.24),vec3(.58,.65,.79)*(.73+.34*grain),dust);
		NORMAL=surface_relief(NORMAL,VERTEX,sculpt*(1.-dust)*.86);
		ROUGHNESS=mix(mix(.74+.113*fibres,.369+.168*fibres,climate.w),.94,dust);
		SPECULAR=.225+.089*climate.w-.091*fibres;
	}
	// The gallery lamp and woven colour survive the initial swing, then
	// go dark as the timbers separate. No extra light or alpha pass.
	EMISSION*=1.-smoothstep(.13,.75,state.y);
	if(charred>.001 || state.z>.001){
		// UV2.y is negative only within a few centimetres of an
		// actual seam. The dye and plaster stay cool elsewhere.
		float seam=material_kind>.5?.79:smoothstep(.19,.97,-material_kind);
		float pigment=material_kind>.5?0.:smoothstep(.03,.24,albedo.b-albedo.r);
		vec2 curl=local.xy+local.z*vec2(.372,.81);
		float smoke=noise(curl*13.7);
		float crack=noise(curl*vec2(55.,82.)+.37*smoke);
		float soot=smoothstep(.24,.91,smoke*.72+crack*.49);
		ALBEDO*=mix(vec3(1.),vec3(.32,.23,.17),soot*charred*(.39+.61*seam));
		float flame=state.z*smoothstep(.29,.88,crack*.67+smoke*.55);
		float ember=smoothstep(.574,.794,crack);
		float pulse=.86+.14*sin(16.1*age+27.*smoke);
		float tear=smoothstep(.06,.41,state.y)*seam*(1.-.83*pigment);
		EMISSION+=vec3(1.,.207,.018)*flame*pulse*tear*(.18+ember*1.14);
	}
	ALBEDO*=mix(vec3(1.),vec3(.52,.617,.683),state.w);
	ROUGHNESS=mix(ROUGHNESS,.428,state.w);
	float shoulder=1.-clamp(dot(NORMAL,VIEW),0.,1.);
	float scatter=shoulder*shoulder*(.72+.28*shoulder)+.096;
	EMISSION+=(.013+ALBEDO*.184)*bounce.rgb*scatter;
	EMISSION+=sun_wrap(NORMAL,VIEW,ALBEDO,amber_edge,linen,scatter_scale);
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
