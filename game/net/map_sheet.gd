extends Node

# The maps of the room page, drawn from the very data the match is built from:
# globe.gd makes the land of net/shared_maps.gd once more, for the eye alone, and
# a shader paints it in the colours of its country and its hour. So a map that is
# changed changes here too, at any size, and nobody has to bake pictures.
#   want(id)        ask for a map; it is made on another thread, one at a time
#   has(id)         its land is known
#   show(id,size)   the big picture, redrawn only when map or size change
#   small(id,size)  a thumbnail, the same picture at its own size
#   place(id,p,r)   where a point of the chart lies in a picture that fills r
# It never reads or writes the match that runs, and has a random stream of its own.
#
# The game ships with these pictures, made once with this very code: net/maps/<id>_big.res, net/maps/<id>.res and net/map_places.gd. As long as they belong to the maps of
# this build nothing is made while people are in the room, so the room never has to wait.
# A map that was changed and not baked again is made live, as before.
const Maps=preload("res://net/shared_maps.gd")
const Landmarks=preload("res://net/landmarks.gd")
const Places=preload("res://net/map_places.gd")
const COLOURS={   # sand, turf, stone, peak, leaves, shallow and deep water
	"green":["d9bd84","78963f","8d8466","d9d4c6","2f5122","3f98a4","123450"],
	"snow":["b9c6d2","e6edf4","93a0b2","ffffff","2f4f49","6f9fb6","1a3853"],
	"desert":["ecd29b","dcae68","a5603a","c98a58","5a6c2f","46a5aa","143b52"],
	"autumn":["cfae78","9c9148","85725c","cfc6b4","b8501c","44848c","153248"],
	"volcano":["7b6a60","51463f","37302f","75635b","4a4a28","436c7c","132638"],
	"steppe":["d8c592","b7a561","8f7a58","d2c6a4","5c6630","44909c","132e46"],
	"tropic":["f3e6c0","58a54e","8a8470","d6d6c4","22652f","45c6bf","0f4764"],
	"coast":["c2baa4","7b9160","7f8286","c6c8c6","35543f","52939c","17384c"]}
const CODE="""shader_type canvas_item;
uniform sampler2D field:filter_linear,repeat_enable;
uniform vec2 middle;
uniform vec2 view;
uniform vec3 sand;uniform vec3 turf;uniform vec3 stone;uniform vec3 peak;uniform vec3 shallow;uniform vec3 deep;
uniform float ice;uniform float dunes;uniform float patches;uniform vec3 patch_tone;
uniform vec3 warm;uniform float night;
uniform vec2 crater;
uniform vec4 played;
// Islands that are only scenery are left out: what is seen here is what is played.
vec2 both(vec2 p){
	vec2 b=textureLod(field,p/vec2(256.,128.)+.5+.5/vec2(512.,256.),0.).rg;
	vec2 off=max(played.xy-p,p-played.zw);
	return vec2(mix(b.r,-2.5,smoothstep(2.5,5.,max(off.x,off.y))),b.g);
}
float at(vec2 p){return both(p).r;}
float hash(vec2 p){return fract(sin(dot(p,vec2(41.3,289.1)))*43758.5453);}
float grain(vec2 p){vec2 i=floor(p);vec2 f=fract(p);f=f*f*(3.-2.*f);return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);}
float cloud(vec2 p){return grain(p*.31)*.5+grain(p*.83+7.)*.3+grain(p*2.3+3.)*.2;}
void fragment(){
	vec2 p=middle+(UV-.5)*view;
	vec2 b=both(p);
	float h=b.r;
	vec2 e=vec2(.5,0.);
	vec2 g=vec2(at(p+e.xy)-at(p-e.xy),at(p+e.yx)-at(p-e.yx));
	float n=cloud(p);
	float fine=grain(p*4.1)*.6+grain(p*9.3)*.4;
	vec3 land=mix(sand,turf,smoothstep(.22,.66,h+.30*(n-.5)));
	land=mix(land,sand,dunes*(.30+.30*sin(p.x*.9+p.y*1.5+6.*n)));
	land=mix(land,patch_tone,patches*smoothstep(.50,.72,n)*smoothstep(.4,.8,h));
	land=mix(land,stone,smoothstep(1.7,2.8,h+.5*(n-.5)));
	land=mix(land,peak,smoothstep(3.2,4.6,h));
	land*=.86+.28*fine*(.5+n);
	float slope=length(g);
	land=mix(land,stone*.82,smoothstep(.65,1.7,slope)*.7*(1.-.55*ice));
	float light=dot(normalize(vec3(-g*1.05,1.)),normalize(vec3(-.55,-.68,.62)));
	land*=.46+1.16*clamp(light,0.,1.);
	float shade=0.;
	for(int i=1;i<6;i++)shade=max(shade,at(p+vec2(-.52,-.64)*float(i))-max(h,0.)-.46*float(i));
	land*=1.-.42*smoothstep(.0,.9,shade);
	// The bed of the sea has hard steps that nobody sees from above through water.
	float bed=clamp(h,-1.75,0.)*2.;
	float many=2.;
	for(int i=0;i<30;i++){
		float far=.9+float(i)*.15;
		vec2 q=p+vec2(cos(float(i)*2.39996),sin(float(i)*2.39996))*far;
		float w=1.-float(i)*.02;
		bed+=clamp(at(q),-1.75,0.)*w;
		many+=w;
	}
	bed=bed/many+.22*(n-.5);
	vec3 sea=mix(shallow,deep,smoothstep(-.12,-1.60,bed));
	sea*=.90+.10*grain(p*vec2(.35,1.1))+.10*grain(p*vec2(1.3,3.9));
	float edge=fwidth(h)*1.2+.012;
	float foam=smoothstep(-.30,-.05,h+.10*(fine-.5))*(1.-smoothstep(.0,.10,h));
	sea=mix(sea,vec3(.82,.90,.94),ice*smoothstep(-.70,-.28,h+.5*(n-.5)));
	vec3 c=mix(sea,land,smoothstep(.02-edge,.02+edge,h));
	c=mix(c,vec3(.90,.96,.95),foam*.60);
	float crust=smoothstep(.40,.78,grain(p*1.7)*.55+grain(p*3.6)*.25+n*.3);
	vec3 molten=mix(vec3(1.30,.55,.11),vec3(.42,.11,.05),crust)*(1.-.45*smoothstep(.75,.40,b.g));
	c=mix(c,molten,smoothstep(.35,.65,b.g));
	c=mix(c,mix(vec3(1.35,.85,.30),vec3(1.05,.28,.06),smoothstep(.2,1.9,distance(p,crater)+.5*(fine-.5))),(1.-smoothstep(1.3,2.3,distance(p,crater)))*step(crater.x,900.));
	c*=warm;
	c=mix(c,dot(c,vec3(.3,.5,.2))*vec3(.42,.60,1.02)+vec3(.0,.012,.045),night);
	vec2 rim=abs(UV-.5)*2.;
	c*=1.-.30*pow(max(rim.x,rim.y),6.);
	COLOR=vec4(c,1.);
}"""

class Leaves extends Node2D:
	var spots=[]      # [place in the picture, half width, colour, a number of its own]
	var small=false
	var kind="leaf"   # leaf, fir or palm
	# A tree from above: a crown of a few heads of leaves, the points of a fir or
	# the fronds of a palm, with its shadow. Never a ball.
	func crown(p:Vector2,k:float,c:Color,odd:int):
		var turn=odd*.7
		draw_circle(p+Vector2(.34,.42)*k,k*.92,Color(.02,.05,.04,.26),true,-1.,true)
		if kind=="leaf":
			for i in 4:draw_circle(p+Vector2.from_angle(turn+i*TAU/4.)*k*.46,k*(.50+.06*((odd+i)%3)),c.darkened(.20),true,-1.,true)
			draw_circle(p,k*.55,c.darkened(.06),true,-1.,true)
			for i in 3:draw_circle(p+Vector2(-.24,-.30)*k+Vector2.from_angle(turn+i*TAU/3.)*k*.24,k*.23,Color(c.lightened(.14),.8),true,-1.,true)
			return
		var arms=8 if kind=="fir" else 6
		var star=PackedVector2Array()
		for i in arms*2:star.append(p+Vector2.from_angle(turn+i*PI/arms)*k*((1. if kind=="fir" else 1.12) if i%2==0 else .56 if kind=="fir" else .34))
		draw_colored_polygon(star,c.darkened(.12))
		star.append(star[0])
		draw_polyline(star,c.darkened(.12),.8,true)
		draw_circle(p-Vector2(.12,.16)*k,k*(.36 if kind=="fir" else .24),c.lightened(.16),true,-1.,true)
	func _draw():
		for s in spots:
			if small:draw_circle(s[0],s[1],Color(s[2].darkened(.10),.38),true,-1.,true)
			else:crown(s[0],s[1],s[2],s[3])

class Sheet extends SubViewport:
	var id=""
	var face=ColorRect.new()
	var leaves=Leaves.new()
	func _init():
		disable_3d=true
		transparent_bg=false
		render_target_update_mode=SubViewport.UPDATE_DISABLED
		face.material=ShaderMaterial.new()
		add_child(face)
		add_child(leaves)

static var shader
var lands={}               # id -> {tex, mid, span, trees, land, air, fire}
var queue=[]
var worker:Thread
var making=""
var fronts=[]              # two big pictures, the old one stays while the new one comes in
var front=0
var turned_at=-9999
var thumbs={}
var dark=DisplayServer.get_name()=="headless"
var baked=false            # the pictures that came with the game are of these maps
var big={}                 # id -> the big picture, once it is read
var asked={}               # id -> being read on another thread
var last=["",null]         # what the big place shows
var older=null             # what it showed before

func _init():
	baked=Places.DIGEST==Maps.digest() and !OS.get_cmdline_user_args().has("maps_live")
	if baked:lands=Places.ROWS.duplicate()

static func file(id:String)->String:return "res://net/maps/"+id+"_big.res"

# The big picture that came with the game. Never waits for the disk: until it is read
# the small one stands in its place, drawn from the same land.
func stored(id:String)->Texture2D:
	if big.has(id):return big[id]
	if !asked.has(id):
		asked[id]=true
		ResourceLoader.load_threaded_request(file(id))
	var how=ResourceLoader.load_threaded_get_status(file(id))
	if how==ResourceLoader.THREAD_LOAD_LOADED:big[id]=ResourceLoader.load_threaded_get(file(id))
	return big.get(id)

func has(id:String)->bool:return lands.has(id)

func want(id:String):
	if dark or id=="" or lands.has(id) or id==making or id in queue:return
	if Maps.find(id).is_empty():return
	queue.append(id)

# The map on show goes first.
func first(id:String):
	want(id)
	if id in queue:
		queue.erase(id)
		queue.push_front(id)

# Nothing new is begun once a match is being built, and the match gets the
# memory of the pictures. The lands stay, so the room has them back at once.
func rest():
	queue.clear()
	for s in fronts+thumbs.values():s.queue_free()
	fronts=[]
	thumbs={}
	front=0
	turned_at=-9999
	big={}
	asked={}
	last=["",null]
	older=null

func _process(_dt):
	if worker and !worker.is_alive():
		take(worker.wait_to_finish())
		worker=null
		making=""
	if !worker and !queue.is_empty():
		making=queue.pop_front()
		worker=Thread.new()
		worker.start(survey.bind(making),Thread.PRIORITY_LOW)

func _exit_tree():
	queue.clear()
	if worker:worker.wait_to_finish()
	worker=null

# On the other thread: the land as the match builds it, with the seed of the map.
static func survey(id:String)->Dictionary:
	var w=load("res://globe.gd").new()
	w.configure_shared(id,Maps.find(id).seed_base)
	w.build_islands()
	Maps.plant(w)
	var cells=w.heights.get_data().to_float32_array()
	var hot={}
	for c in w.lava:hot[(posmod(c.y+128,256))*512+posmod(c.x+256,512)]=true
	if !hot.is_empty():
		# The list has all low ground near a stream. What the open sea reaches is sea.
		var edge=[0]
		var sea={0:true}
		while !edge.is_empty():
			var i=edge.pop_back()
			for n in [i-1,i+1,i-512,i+512]:
				if n<0 or n>=cells.size() or cells[n]>=.2 or sea.has(n):continue
				sea[n]=true
				edge.append(n)
		for i in hot.keys():
			if sea.has(i):hot.erase(i)
	var two=PackedFloat32Array()
	two.resize(cells.size()*2)
	# What is played, up to its last dry foot. Islands far out are scenery.
	var shore=int(w.match_map.shore*2.)
	var lo=Vector2(999,999)
	var hi=-lo
	for y in 256:
		for x in 512:
			var i=y*512+x
			two[i*2]=cells[i]
			if cells[i]>.05 and absi(x-256)<=shore and absi(y-128)<=112:
				lo=lo.min(Vector2(x-256,y-128)*.5)
				hi=hi.max(Vector2(x-256,y-128)*.5)
	for i in hot:two[i*2+1]=1.
	var trees=[]
	for o in w.props:
		if !o.small and o.kind in [w.oak,w.trees]:trees.append([o.p,o.size,o.kind==w.oak])
	var m=w.match_map
	var out={"id":id,"image":Image.create_from_data(512,256,false,Image.FORMAT_RGF,two.to_byte_array()),"lo":lo,"hi":hi,"trees":trees,
		"land":m.land,"air":m.air,"fire":m.get("fire",false),"marks":Landmarks.places(w)}
	w.free()
	return out

func take(got:Dictionary):
	lands[got.id]={"tex":ImageTexture.create_from_image(got.image),"mid":(got.lo+got.hi)*.5,"span":got.hi-got.lo,"trees":got.trees,"land":got.land,"air":got.air,"fire":got.fire,"marks":got.marks}

# What a picture of this shape shows: all of the played land with some sea around.
func frame(id:String,shape:Vector2)->Rect2:
	var m=lands.get(id)
	var mid=m.mid if m else Vector2.ZERO
	var span:Vector2=(m.span if m else Vector2(124,104))+Vector2(9,9)
	var k=maxf(span.x/shape.x,span.y/shape.y)
	return Rect2(mid-shape*k*.5,shape*k)

func place(id:String,p:Vector2,r:Rect2)->Vector2:
	var f=frame(id,r.size)
	return r.position+(p-f.position)/f.size*r.size

func colours(land:String)->Array:return COLOURS.get(land,COLOURS.green).map(func(c):return Color(c))

func paint(s:Sheet,id:String,pixels:Vector2i,tiny:bool):
	var m=lands[id]
	var ink=colours(m.land)
	var f=frame(id,Vector2(pixels))
	if !shader:
		shader=Shader.new()
		shader.code=CODE
	s.id=id
	s.size=pixels
	s.face.size=Vector2(pixels)
	var mat=s.face.material
	mat.shader=shader
	mat.set_shader_parameter("field",m.tex)
	mat.set_shader_parameter("middle",f.get_center())
	mat.set_shader_parameter("view",f.size)
	for i in 4:mat.set_shader_parameter(["sand","turf","stone","peak"][i],ink[i])
	mat.set_shader_parameter("shallow",ink[5])
	mat.set_shader_parameter("deep",ink[6])
	mat.set_shader_parameter("ice",1. if m.land=="snow" else .0)
	mat.set_shader_parameter("dunes",1. if m.land=="desert" else .0)
	mat.set_shader_parameter("patches",{"autumn":.8,"coast":.6,"volcano":.6,"green":.35,"tropic":.3,"steppe":.5}.get(m.land,.0))
	mat.set_shader_parameter("patch_tone",Color({"autumn":"b5702c","coast":"86687e","volcano":"6f6a68","steppe":"a8843c","tropic":"3d8a44"}.get(m.land,"5d8034")))
	# The hour is a tint, never so dark that the land is hard to read.
	var a=m.air
	var glow=maxf(a.gold*.7,smoothstep(.3,.9,a.low))
	var tint=Vector3.ONE.lerp(Vector3(1.10,.94,.96) if a.dawn>.5 else Vector3(1.16,.95,.76),glow)
	if a.rain>.3:tint*=Vector3(.90,.94,.98)
	mat.set_shader_parameter("warm",tint)
	mat.set_shader_parameter("night",clampf(a.night*.95,.0,.6))
	var half=m.span*.5
	mat.set_shader_parameter("played",Vector4(m.mid.x-half.x,m.mid.y-half.y,m.mid.x+half.x,m.mid.y+half.y))
	mat.set_shader_parameter("crater",Vector2.ZERO if m.fire else Vector2(999,999))
	var k=pixels.x/f.size.x
	var fir:bool=m.land=="snow"
	var spots=[]
	var near=Rect2(m.mid-half,m.span).grow(2.)
	for t in m.trees:
		if !near.has_point(t[0]):continue
		var q=(t[0]-f.position)*k
		if !Rect2(Vector2.ZERO,Vector2(pixels)).grow(4.).has_point(q):continue
		var c:Color=ink[4]
		var odd=posmod(int(t[0].x*37.)+int(t[0].y*91.),7)
		if m.land=="autumn":c=[Color("a8622a"),Color("8c4a26"),Color("b07c30"),Color("66682f")][odd%4]
		else:c=c.lightened(.05*(odd%4))
		c=c.lerp(ink[1],.34 if m.land=="autumn" else .16)
		if a.night>.3:c=c.darkened(.35)
		spots.append([q,maxf(.7,t[1]*(.60 if fir else .66)*k),c,odd])
	s.leaves.spots=spots
	s.leaves.small=tiny
	s.leaves.kind="fir" if fir else "palm" if m.land in ["tropic","desert"] else "leaf"
	s.leaves.queue_redraw()
	s.render_target_update_mode=SubViewport.UPDATE_ONCE

# The texture of the big picture, or null while the land is still being made.
func show(id:String,pixels:Vector2i)->Texture2D:
	if dark:return null
	if baked and lands.has(id):
		var art=stored(id)
		if last[0]!=id:
			if last[0]!="" and last[1]:
				older=last[1]
				turned_at=Time.get_ticks_msec()
			last=[id,null]
		if art:last[1]=art
		return art
	if fronts.is_empty():
		for i in 2:
			fronts.append(Sheet.new())
			add_child(fronts[i])
	if !lands.has(id):
		first(id)
		return null
	var s=fronts[front]
	if s.id!=id or s.size!=pixels:
		if s.id!=id:
			if s.id!="":turned_at=Time.get_ticks_msec()
			front=1-front
			s=fronts[front]
		paint(s,id,pixels,false)
	return s.get_texture()

# The map before, while the new one fades in: [texture, how much of the new one].
func before()->Array:
	var t=(Time.get_ticks_msec()-turned_at)/240.
	if baked and older and t<1.:return [older,smoothstep(.0,1.,t)]
	if baked or t>=1. or fronts.is_empty() or fronts[1-front].id=="":return [null,1.]
	return [fronts[1-front].get_texture(),smoothstep(.0,1.,t)]

func small(id:String,pixels:Vector2i)->Texture2D:
	if dark or baked:return null
	if !lands.has(id):
		want(id)
		return null
	if !thumbs.has(id):
		thumbs[id]=Sheet.new()
		add_child(thumbs[id])
	var s=thumbs[id]
	if s.size!=pixels or s.id!=id:paint(s,id,pixels,true)
	return s.get_texture()
