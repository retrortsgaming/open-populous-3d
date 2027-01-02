shader_type spatial;
#include "res://land_air.gdshaderinc"
global uniform float tide_radius;
uniform sampler2D map:source_color,filter_linear_mipmap_anisotropic;
uniform vec4 climate;
global uniform vec4 bounce;
global uniform vec4 amber_edge;
#include "res://sun_scatter.gdshaderinc"
uniform bool leaf=false;
uniform bool look_night=false;
uniform bool look_groves=false;
uniform bool look_snow=false;
#include "res://bough.gdshaderinc"
#include "res://canopy_wind.gdshaderinc"
uniform bool sight_mask=false;
instance uniform vec2 sentry_frame : instance_index(11) = vec2(0.0);
instance uniform vec3 sight_tint=vec3(1.0);
uniform bool hull=false;
uniform bool red=false;
// The dyed canvas and painted bands of the boatyard: 1 blue, 2 red.
uniform int yard=0;
uniform vec3 banner=vec3(0.);
uniform int detail=0;
// Shared maps: boulders high on a peak are of the same stone as its cliffs, or they
// stand there like dark holes in the haze. rgb: that stone, w: how much. 0 none.
uniform vec4 peak_stone=vec4(0.);
uniform sampler2D mineral : repeat_enable,filter_linear_mipmap_anisotropic;
varying float top;
varying float thaw;
uniform sampler2D lay_map : filter_linear,repeat_disable,hint_default_black;
varying vec3 local;
#include "res://home_look.gdshaderinc"
uniform float time;
// Soil and moss creep up what stands in the ground, so high in metres. 0 none.
uniform float rooted=0.;
uniform vec3 brighter=vec3(1.);
// Light along the edges. Flat hewn sides want little of it: they go white as a whole.
uniform float rim=.76;
// A room behind a doorway, lit by one lamp: its middle and radius in model space.
uniform vec4 room=vec4(0.);
uniform sampler2D ground_field:filter_linear,repeat_enable;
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
	// Smoothly taper only the Long Tide lookout's flared foot, in metres.
	if(detail==3 && sentry_frame.y>0.0){
		float level=sentry_frame.x+sentry_frame.y*VERTEX.y;
		if(level<.72){
			float radius=length(MODEL_MATRIX[0].xyz*VERTEX.x+MODEL_MATRIX[2].xyz*VERTEX.z);
			float excess=max(0.0,radius-(.518-.151*level)+.026);
			VERTEX.xz*=1.0-(1.0-smoothstep(.49,.72,level))*excess*excess/max(.00001,radius*(excess+.026));
		}
	}
	if(detail==5)VERTEX.y+=.21*smoothstep(-.65,-.34,VERTEX.y);
	if((detail==1&&VERTEX.y>.025)||(detail==3&&VERTEX.y>.48)){
		float angle=atan(VERTEX.x,VERTEX.z);
		float blade=hash(vec2(floor(angle*176.),floor(VERTEX.y*24.)));
		VERTEX.y+=.024*(blade-.5);
	}
	// Keep the opaque forest batched. One fading proxy owns this crown.
	if(sight_mask && COLOR.a<.02)VERTEX*=.00001;
	local=VERTEX;
	if(leaf)sway_crown(VERTEX,NORMAL,MODEL_MATRIX,MAIN_CAM_INV_VIEW_MATRIX[3].xyz,fallen_tree);
	if(fallen_tree)fallen_bend(VERTEX,NORMAL,INSTANCE_CUSTOM,MODEL_MATRIX);
	vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	top=dot(normalize(p),normalize(MODEL_NORMAL_MATRIX*NORMAL));
	thaw=0.;
	if(detail==6&&climate.z>.02){
		// A stone beside a hearth carries no snow.
		vec2 ll=vec2(atan(p.x,p.z),-asin(clamp(p.y/length(p),-1.,1.)))*tide_radius;
		thaw=smoothstep(.0,.16,textureLod(lay_map,(ll*4.+vec2(512.5,256.5))/vec2(1024.,512.),0.).g);
	}
}
void fragment(){
	vec3 albedo=texture(map,UV).rgb;
	vec3 c=albedo*COLOR.rgb*sight_tint*brighter;
	float awning=0.;
	if(yard>0){
		// Whatever is painted green-blue on the picture takes the colour of its
		// side: the dyed stripes, the bands on the posts, the stem of the boat.
		// Weave, folds and wood grain live in the brightness of that paint.
		vec3 team=banner.g>.001?banner*.52:(yard==1?vec3(.012,.062,.36):vec3(.47,.024,.012));
		float cloth=smoothstep(.8,1.5,albedo.g/max(albedo.r,.001))*smoothstep(.012,.03,albedo.g);
		float dyed=.16+4.1*albedo.g;
		c=mix(c,mix(team*dyed,vec3(.16)*dyed,.035),cloth);
		awning=cloth;
	}else if(hull && red){
		float dye=smoothstep(.03,.13,albedo.b-albedo.r);
		c=mix(c,vec3(.65,.029,.012)*(.28+albedo.b),dye);
	}
	float grain=dot(albedo,vec3(.27,.58,.15));
	float transmission=leaf?smoothstep(-.012,.052,albedo.g-albedo.r)*(1.-climate.z):0.;
	float fibres=.0;
	float sculpt=grain*(leaf?.0032:.0054);
	float crystal=.0;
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
				c=mix(c,banner.g>.001?banner*.55:(hull&&red?vec3(.52,.039,.011):vec3(.024,.068,.37)),pigment*.94);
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
			vec3 pigment=banner.g>.001?banner*.5:(red?vec3(.46,.036,.012):vec3(.011,.044,.289));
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
		if(detail==4){
			// Project in branch space. Adjacent clusters turn in different
			// directions with the crown, never with the player's camera.
			float crown=smoothstep(.03,.31,(local.y-crown_shape.x)*crown_shape.y);
			float leaves=crown*smoothstep(-.037,.028,albedo.g-albedo.r)*smoothstep(.023,.12,grain);
			vec3 sample_pos=local*.814+.51*COLOR.gbr;
			vec4 top_leaf=texture(mineral,sample_pos.xz+.09*sample_pos.y);
			vec4 side_leaf=texture(mineral,vec2(.73*sample_pos.x+.62*sample_pos.z,sample_pos.y));
			vec4 buds=mix(side_leaf,top_leaf,smoothstep(.09,.83,abs(top)));
			float crownlight=clamp(1.19*buds.r-.19+.39*(buds.b-.45),.0,1.);
			vec3 chlorophyll=mix(vec3(.028,.069,.026),vec3(.195,.242,.043),smoothstep(.14,.81,.56*buds.r+.44*buds.a));
			float opening=.49+.46*buds.g+.56*buds.b+.38*(buds.a-.39);
			c=mix(c,mix(c*vec3(1.16,1.17,.77),chlorophyll,.45)*opening*(.66+.48*crownlight),leaves);
			float close_leaf=1.-smoothstep(.012,.036,spread);
			sculpt+=leaves*(.072*(buds.r-.5)+.026*(buds.g-.5)+.009*(buds.b-.5))*close_leaf;
			transmission=max(transmission,leaves*(.36+.55*buds.b)*(1.-climate.z));
		}
		if(detail==5){
			float a0=atan(local.x,local.z);
			if(local.y>-.36 && albedo.b>albedo.r){
				float crest=sin(a0*6.+1.8*sin(local.y*8.4));
				c=mix(c,vec3(.004,.012,.056),smoothstep(.23,.44,crest)*.87);
				c+=vec3(.038,.063,.17)*smoothstep(.12,.79,local.y)*(.24+a);
				float stitch=1.-smoothstep(.009,.021,abs(fract(local.y*3.2)-.5));
				c=mix(c,vec3(.41,.236,.065),stitch*.86);
			}
			c*=.51+.91*fleck;
		}
		if(detail==6){
			// Ground boulders and spires vary per instance. Use the same
			// weathering as the slope, projected in world metres.
			vec3 v=(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz;
			vec3 axis=abs(mat3(INV_VIEW_MATRIX)*NORMAL);
			axis*=axis;
			axis*=axis;
			axis/=max(.001,dot(axis,vec3(1.)));
			vec3 peg=v*.492+COLOR.rgb*.348;
			vec4 plates=texture(mineral,peg.yz)*axis.x+texture(mineral,peg.zx)*axis.y+texture(mineral,peg.xy)*axis.z;
			float rust=smoothstep(.19,.81,.72*plates.a+.28*plates.r);
			vec3 granite=mix(vec3(.054,.05,.058),vec3(.216,.15,.091),rust);
			granite=mix(granite,vec3(.077,.097,.038),smoothstep(.46,.93,top)*smoothstep(.49,.81,plates.a)*.68);
			granite*=mix(.45,1.31,plates.g)*mix(.42,1.09,plates.b)*(.93+.19*b);
			c=mix(albedo*COLOR.rgb,granite,.84);
			float aloft=peak_stone.a*smoothstep(1.1,2.1,length(v)-tide_radius);
			if(aloft>0.)c=mix(c,peak_stone.rgb*mix(.60,1.36,plates.g)*mix(.76,1.16,plates.b)*mix(.88,1.10,plates.a),aloft);
			c*=sight_tint;
			crystal=plates.b*plates.r;
			sculpt=.062*(plates.g-.48)+.006*(plates.a-.5);
		}
	}
	if(leaf){
		// Red oxide on this palm atlas marks only the bare stem. Use
		// old frond scars only while their spacing covers a few pixels.
		if(crown_shape.z>.94){
			float stem=smoothstep(.011,.082,albedo.r-1.42*albedo.g)*(1.-smoothstep(.59,.83,(local.y-crown_shape.x)*crown_shape.y));
			float h=(local.y-crown_shape.x)*crown_shape.y;
			float phase=h*21.2+.67*local.x+.21*local.z;
			phase+=.19*sin(local.x*4.+h*17.)+.084*sin(local.z*19.+h*36.);
			float fade=1.-smoothstep(.19,.57,fwidth(phase));
			float seam=abs(fract(phase+.5)-.5);
			float scar=1.-smoothstep(.029,.157,seam);
			float ridge=1.-smoothstep(.035,.18,abs(fract(phase+.317)-.5));
			float value=.61+.73*smoothstep(.008,.66,albedo.r);
			vec3 bark=(.28*albedo.r+vec3(.039,.011,.003))*vec3(1.,.51,.19);
			bark*=value*(1.+fade*(.168*ridge-.317*scar));
			bark*=.76+.24*smoothstep(.04,.19,h);
			c=mix(c,bark*COLOR.rgb*sight_tint,stem);
		}

		// Sky-facing tips stay yellow-green, dense lower foliage goes cool.
		float sap=smoothstep(-.44,.78,top+.53*(grain-.28));
		vec3 frond=mix(vec3(.47,.728,.81),vec3(1.24,1.22,.813),sap);
		c*=mix(vec3(1.),frond,transmission*(1.-climate.z));
		c=mix(c,c*vec3(1.42,.77,.48)+vec3(.04,.014,.003),climate.y*.72);
		c=mix(c,vec3(dot(c,vec3(.29,.64,.07)))*vec3(.51,.68,.79),climate.z*.8);
	}
	if(lived && detail==1){
		float straw=smoothstep(.04,.17,albedo.r-albedo.b)*smoothstep(.06,.27,grain);
		float pane=(1.-smoothstep(.022,.055,grain))*smoothstep(-.014,.003,albedo.b-albedo.r)*step(local.y,.13)*step(-.50,local.y);
		vec3 indoors=vec3(0.);
		home_weather(c,indoors,local,-.50,.569,vec3(.50,.44,.0),straw,pane,climate.x,time);
		EMISSION+=indoors;
	}
	float dust=smoothstep(.12,.77,top+.45*(grain-.31))*climate.z*(1.-thaw);
	if(yard>0 && climate.z>.0){
		// Snow slides off tight canvas. It stays in the folds and along the
		// ridge, the dyed stripes come through in between.
		float drift=.62*noise(local.xz*vec2(5.3,3.7)+7.)+.38*noise(local.xz*vec2(13.,9.)+3.);
		dust*=1.-awning*(.93-.80*smoothstep(.50,.70,drift));
	}
	if(rooted>0.){
		vec3 at=(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz;
		float out_r=length(at);
		vec2 ll=vec2(atan(at.x,at.z),-asin(clamp(at.y/out_r,-1.,1.)))*tide_radius;
		float above=out_r-tide_radius-max(0.,textureLod(ground_field,(ll+.25)/vec2(256.,128.)+.5,0.).r);
		if(room.w>0.){
			// Only what faces the middle axis is inside.
			vec3 away=mat3(VIEW_MATRIX)*(MODEL_MATRIX*vec4(local.x,0.,local.z,0.)).xyz;
			float inside=smoothstep(.0,.35,-dot(NORMAL,normalize(away)))*step(length(local-room.xyz),room.w*1.2);
			// And its floor, which is most of what the opening view sees.
			vec3 upward=normalize(mat3(VIEW_MATRIX)*MODEL_MATRIX[1].xyz);
			inside=max(inside,smoothstep(.4,.7,dot(NORMAL,upward))*(1.-smoothstep(.95,1.15,length(local.xz)))*step(local.y,.6));
			c*=mix(vec3(1.),vec3(.30,.085,.014),inside);
		}
		float rag=.62*noise(ll*7.+at.y)+.38*noise(ll*21.+3.*at.y);
		float line=above/rooted+1.1*(rag-.5);
		float soil=1.-smoothstep(.10,.62,line);
		vec3 mud=mix(vec3(.088,.052,.026),vec3(.165,.108,.056),rag);
		c=mix(c,mud*(.72+.9*grain),soil*.92);
		// Moss sits above the soil, on what looks up and in the shade of it.
		float moss=smoothstep(.12,.5,line)*(1.-smoothstep(.85,1.55,line))*smoothstep(.42,.66,rag+.22*top);
		c=mix(c,mix(vec3(.046,.082,.016),vec3(.118,.142,.030),rag)*(.6+1.1*grain),moss*.62);
		c*=mix(.62,1.,smoothstep(-.02,.10,above));
	}
	float rim_gain=rim;
	// Most of a boatyard stands in the shade of its own awning. The full glow
	// lay over ribs, deck and beams there like a beige haze.
	if(yard>0)rim_gain=mix(.15,.36,awning);
	if(leaf && look_groves){
		// Each palm has its own age. Old inner fronds go dark, tips take the sun.
		vec2 own=fract((COLOR.rgb*sight_tint).rg*vec2(17.3,41.7));
		float reach=length(local.xz)*crown_shape.w;
		float heart=smoothstep(.10,.72,reach+.22*top);
		c*=mix(vec3(.40,.50,.56),vec3(1.16,1.10,.90),heart*transmission+(1.-transmission)*.62);
		c*=mix(vec3(1.10,.98,.80),vec3(.88,1.04,.92),own.x)*mix(.84,1.12,own.y);
		c=mix(c,vec3(dot(c,vec3(.3,.6,.1))),.12*transmission);
		rim_gain=.27;
	}
	if(leaf && look_snow)dust*=crown_shape.z>.94?.70*smoothstep(.20,.78,top):.8;
	if(banner.g>.001){
		float dye=smoothstep(.018,.11,c.b-max(c.r,c.g));
		c=mix(c,banner*(.33+c.b*.86),dye);
	}
	ALBEDO=mix(c*(1.-climate.w*.24),vec3(.58,.65,.79)*(.73+.34*grain),dust);
	NORMAL=surface_relief(NORMAL,VERTEX,sculpt*(1.-dust)*.86);
	float finish=mix(.74+.113*fibres,.513,transmission)-.217*crystal;
	ROUGHNESS=mix(mix(finish, .369+.168*fibres,climate.w),.94,dust);
	// Soft daylight returned from the sky and ground. No extra light pass.
	float shoulder=1.-clamp(dot(NORMAL,VIEW),0.,1.);
	float scatter=shoulder*shoulder*(.72+.28*shoulder)+.096;
	EMISSION+=(.013+ALBEDO*.184)*bounce.rgb*scatter;
	EMISSION+=sun_wrap(NORMAL,VIEW,ALBEDO,amber_edge,transmission,rim_gain);
	// From outside, trees and roofs keep a trace of blue starlight, so
	// they never stand as black holes on a lamp-lit ground.
	// Dark stone altars and statues get more of it than pale thatch.
	if(look_night){
		vec3 star=vec3(.16,.23,.38);
		if(!leaf && detail!=6)star=vec3(.94,.97,1.22)*min(1.3,.20+.045/max(.02,dot(ALBEDO,vec3(.3,.6,.1))));
		EMISSION+=ALBEDO*star*climate.x*smoothstep(72.,96.,length(VERTEX));
	}
	SPECULAR=.225+.168*crystal+.139*transmission+.089*climate.w-.091*fibres;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
