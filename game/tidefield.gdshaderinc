// The same low-frequency wave coefficients drive the globe vertices
// and the keel samples in water_motion.gd. Positions are on the radius,
// so the field crosses the map seam continuously, including at the poles.
uniform float tide_time;
uniform int tide_num;
uniform vec4 tide_origin[3];
uniform vec4 tide_aim[3];
uniform vec4 tide_data[3];

vec4 tide_field(vec3 u,float seabed){
	if(seabed>-.002)return vec4(0.);
	vec3 pos=u*tide_radius;
	float mask=smoothstep(.002,.49,-seabed);
	vec3 k1=vec3(.682,.419,.298);
	vec3 k2=vec3(-.734,.857,.613);
	float a=dot(pos,k1)-tide_time*1.52;
	float b=dot(pos,k2)-tide_time*2.08;
	vec3 k3=vec3(1.184,-1.562,.637);
	float c=dot(pos,k3)-tide_time*2.694;
	float lift=.068*sin(a)+.038*sin(b)+.018*sin(c)+.008*sin(2.*a);
	vec3 gradient=(.068*cos(a)+.016*cos(2.*a))*k1+.038*cos(b)*k2+.018*cos(c)*k3;
	for(int i=0;i<tide_num;i++){
		vec3 rel=pos-tide_origin[i].xyz;
		if(dot(rel,rel)>428.)continue;
		vec3 dir=tide_aim[i].xyz;
		vec3 span=tide_data[i].xyz;
		float x=dot(rel,dir);
		float y=dot(rel,span);
		float radius=tide_origin[i].w;
		float strength=tide_aim[i].w;
		float dist=tide_data[i].w;
		float lobe=x+.031*y*y;
		if(abs(y)>radius+3.5 || lobe>6. || lobe< -17.)continue;
		float side=(1.-smoothstep(radius*.64,radius+3.5,abs(y)));
		float decay=smoothstep(-17.,-6.,lobe)*(1.-smoothstep(-2.,.87,lobe));
		decay*=smoothstep(-4.2,-.55,lobe+dist);
		float crest=.37*exp(-.30*lobe*lobe);
		float trough=.18*exp(-.411*(lobe+2.86)*(lobe+2.86));
		float tail=1.48*lobe+.19*dist;
		float curl=crest-trough+.128*sin(tail)*decay;
		float dv=-.60*lobe*crest+.822*(lobe+2.86)*trough+.18944*cos(tail)*decay;
		lift+=strength*side*curl;
		gradient+=strength*side*dv*(dir+.062*y*span);
	}
	gradient-=dot(u,gradient)*u;
	return vec4(lift,gradient)*mask;
}

// Undertow stirs the sea far around its whirlpool: one strong swell runs out,
// ring after ring follows, the water sags towards the hollow and is choppy at
// its rim. water_motion.gd carries the same sums for the boats (stirred()).
// Picture only: the rules read the sea without it.
uniform int stir_num=0;
uniform vec4 stir_at[6];  // centre on the radius, radius of the spell
uniform vec4 stir_run[6]; // seconds since the impact (below 0: the chant), strength, seed, turn of the whirlpool
uniform vec4 stir_edge[6]; // worked out once a frame: how far the first ring is, where calm water follows, how far the hollow is open (0 to 1), how strong the rings are
uniform float stir_far[6]; // metres its rings run: shorter while others turn too
const float STIR_K=2.06;

// Nothing of this cast stirs here now: too far out, or its last ring has gone by.
bool stir_idle(int i,float r){
	float t=stir_run[i].x;
	return r>stir_at[i].w*2.6&&(t<=.0||r>stir_edge[i].x+1.9)||t>10.&&r<stir_edge[i].y;
}
// Rings of one whirlpool do not cross the open hollow of another.
float stir_wall(int i,float r){
	float R=stir_at[i].w;
	return max(.02,1.-stir_edge[i].z*(1.-smoothstep(R*.6,R*1.1,r)));
}
float stir_walls(vec3 pos){
	float all=1.;
	if(stir_num>1)for(int i=0;i<stir_num;i++)all*=stir_wall(i,distance(pos,stir_at[i].xyz));
	return all;
}
// walls: what the hollows of all the others leave of this cast here.
// x height, yzw gradient. mark: x 1 on a crest, y how strong the rings are here,
// z how long ago the crest passed, 0 to 1.
// pix: for the light of one pixel. It leaves out what only a hull or a vertex can tell.
// (Names with st_ : some of the sheets that use this have uniforms called size, rim or run.)
vec4 stir_one(int i,vec3 rel,float r,float walls,const bool pix,out vec3 mark){
	mark=vec3(0.);
	float R=stir_at[i].w;
	vec4 st_run=stir_run[i];
	vec4 st_edge=stir_edge[i];
	float t=st_run.x;
	float st_seed=st_run.z;
	vec3 n=rel/max(.05,r);
	float lift=0.;
	vec3 grad=vec3(0.);
	// The chant: the water trembles and small rings already draw inwards.
	float omen=0.;
	if(t<.5){
		omen=smoothstep(-.8,-.15,t)*(1.-smoothstep(.0,.5,t))*smoothstep(.3,1.2,r)*(1.-smoothstep(R*1.1,R*2.4,r))*walls;
		float a=4.2*r+7.*t;
		float st_sin=sin(a);
		lift+=.080*omen*st_sin;
		grad+=n*(.336*omen*cos(a));
		mark=vec3(st_sin,.62*omen,1.);
	}
	if(t>.0){
		float st_size=smoothstep(st_edge.y,st_edge.y+5.,r)*smoothstep(R*.58,R*1.12,r)*(1.-smoothstep(stir_far[i]*.3,stir_far[i],r))*st_edge.w*walls;
		// Where hardly anything is left the sums are not worth their price.
		st_size=max(0.,st_size-.012);
		if(st_size>0.&&r<st_edge.x+1.9){
			// No ring is a perfect circle.
			vec3 k1=vec3(.31,.22,-.26);
			vec3 k2=vec3(-.29,.44,.35);
			float w1=dot(rel,k1)+st_seed;
			float w2=dot(rel,k2)-1.7*st_seed;
			float ahead=r-st_edge.x+(.72*sin(w1)+.50*sin(w2))/STIR_K;
			float a=STIR_K*ahead;
			float st_first=exp(-ahead*ahead*.8);
			// Along its way round a ring swells up and sinks again.
			st_size*=(1.-smoothstep(.15,1.25,ahead))*(.80+.38*sin(dot(rel,vec3(.56,-.63,.41))+2.3*st_seed+.35*t));
			float st_high=.255*st_size*(1.+.75*st_first);
			float st_sin=sin(a);
			float st_cos=cos(a);
			lift+=st_high*(st_cos+.24*(2.*st_cos*st_cos-1.));
			vec3 st_way=STIR_K*n;
			if(!pix)st_way+=.72*cos(w1)*k1+.50*cos(w2)*k2;
			grad-=st_high*st_sin*(1.+.96*st_cos)*st_way;
			mark=vec3(st_cos,max(.62*omen,st_size*(1.+.5*st_first)),fract(-a*.1591549));
		}
		// Choppy water at the rim, and the sea sags towards the hollow.
		if(st_edge.z>.0&&r<R*2.6){
			float st_rim=(r-1.18*R)/(.62*R);
			st_rim=max(0.,.0515*st_edge.z*exp(-st_rim*st_rim)-.0015)*walls;
			if(st_rim>0.){
				vec3 c1=vec3(3.1,-1.9,2.6);
				vec3 c2=vec3(-2.7,3.4,1.7);
				vec3 c3=vec3(1.2,4.1,-3.3);
				float b1=dot(rel,c1)-5.1*t;
				float b2=dot(rel,c2)-5.6*t+st_seed;
				float b3=dot(rel,c3)-6.3*t;
				if(!pix)lift+=st_rim*(sin(b1)+sin(b2)+.8*sin(b3));
				grad+=st_rim*(cos(b1)*c1+cos(b2)*c2+.8*cos(b3)*c3);
			}
			float sag=.20*st_edge.z*exp(-r*r/(R*R));
			lift-=sag;
			grad+=n*(2.*r/(R*R)*sag);
		}
	}
	return vec4(lift,grad)*st_run.y;
}
vec4 stir_field(vec3 u,float seabed){
	vec4 sum=vec4(0.);
	if(stir_num==0||seabed>-.002)return sum;
	vec3 pos=u*tide_radius;
	vec3 mark;
	float all=-1.;
	for(int i=0;i<stir_num;i++){
		vec3 rel=pos-stir_at[i].xyz;
		float R=stir_at[i].w;
		float d2=dot(rel,rel);
		if(d2>stir_far[i]*stir_far[i])continue;
		float r=sqrt(d2);
		if(stir_idle(i,r))continue;
		if(all<.0)all=stir_walls(pos);
		sum+=stir_one(i,rel,r,stir_num>1?min(1.,all/stir_wall(i,r)):1.,false,mark);
	}
	sum.yzw-=dot(u,sum.yzw)*u;
	return sum*smoothstep(.002,.36,-seabed);
}
// For the pixels between the vertices. x: rings of any whirlpool reach here, y: stir_walls.
vec2 stir_near_by(vec3 u,float seabed){
	if(stir_num==0||seabed>.6)return vec2(0.,1.);
	vec3 pos=u*tide_radius;
	for(int i=0;i<stir_num;i++){
		float r=distance(pos,stir_at[i].xyz);
		if(r<stir_far[i]+1.&&!stir_idle(i,max(0.,r-1.)))return vec2(1.,stir_walls(pos));
	}
	return vec2(0.,1.);
}
float swell(vec3 u,float h){return tide_field(u,h).x+stir_field(u,h).x;}
vec3 wake_slope(vec3 u,float h){return tide_field(u,h).yzw+stir_field(u,h).yzw;}
