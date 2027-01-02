extends RefCounted
# grade. The colour script: one row per state of the air. Key light and
# shadow fill take opposite hues, and one small curve gives cool toes and warm
# shoulders. climate.gd calls it last, so with the look off nothing changes.
#
# key, key energy, sun height, fill, fill energy, veil colour, veil density,
# bounce, rim, exposure, contrast, saturation, toe tint, shoulder tint, gamma,
# then the sky: zenith, middle, horizon, horizon opposite the sun.
const NAMES=["key","power","rise","fill","shade","veil","thick","bounce","rim","exposure","contrast","saturation","toe","shoulder","gamma","zenith","mid","horizon","away","cloud","belly"]
const DAY=["#fff0cf",1.92,.84,"#6c8fb8",.80,"#a9cfe6",.00115,"#7f9ab8",.50,.87,.16,1.03,[-.004,.004,.014],[.014,.004,-.020],1.06,"#1f5da6","#4b90cf","#b4dbec","#a9d2ea","#fff6e6","#8ea9c8"]
const DRY=["#ffe9ba",1.85,.80,"#8796b4",.74,"#e0cfa8",.0014,"#a89a84",.55,.86,.15,1.0,[.004,.002,.008],[.018,.006,-.024],1.05,"#376fae","#76a2c9","#e9d8b0","#d5d2bd","#fff3dc","#a7a9b4"]
const LATE=["#ffd08a",2.7,.46,"#5d6fa0",1.10,"#e6c99b",.0014,"#6e78a4",.55,.87,.18,1.04,[-.004,.002,.022],[.024,.006,-.030],1.10,"#2f5f9f","#7d9cc2","#f4d29a","#c9c3cf","#ffe2b0","#8b8fb4"]
const DUSK=["#ffbc86",3.15,.34,"#5064a0",2.5,"#70587f",.0017,"#50548c",.30,.88,.20,.97,[-.004,.0,.022],[.018,.004,-.022],1.08,"#262858","#423f78","#f0884a","#5a5286","#ffb486","#50507e"]
const DAWN=["#ffc58a",3.05,.28,"#4c5c8c",1.40,"#c2a4a6",.0021,"#5e6c9c",.38,.82,.20,1.02,[-.006,.002,.026],[.022,.004,-.020],1.10,"#35548a","#8090b4","#f3b482","#b89cb4","#ffd2b0","#8483a8"]
const RAIN=["#c3cdd2",1.75,.80,"#4f6272",2.50,"#74838b",.0026,"#5d7078",.18,.86,.18,.94,[-.004,.003,.010],[-.004,.002,.006],1.04,"#3e4a54","#56646d","#84929a","#74828a","#87949c","#4e5b65"]
# Falling snow keeps the darker air that rain had before it was opened up.
const SLEET=["#c3cdd2",1.30,.80,"#4f6272",1.20,"#74838b",.0026,"#5d7078",.18,.86,.18,.94,[-.004,.003,.010],[-.004,.002,.006],1.14,"#3e4a54","#56646d","#84929a","#74828a","#87949c","#4e5b65"]
const WINTER=["#ffe9cc",1.22,.62,"#8aa3cc",.56,"#d5dfe9",.0023,"#8fa6c8",.36,.84,.16,1.0,[-.006,.002,.020],[.012,.003,-.012],1.10,"#5f89b6","#9dbad6","#e8e8e6","#cfdbe8","#fff4e4","#9fb2cc"]
const NIGHT=["#8ba4f2",.94,.92,"#a4b4ff",.244,"#22305c",.0007,"#3d5ca0",.34,.87,.10,1.08,[.0,.0,.004],[.012,.002,-.010],1.02,"#060b20","#0d1838","#223a6c","#1a2c56","#34497a","#131d3c"]
# A golden evening, only on maps of a match that ask for it (air.gold).
const GOLD=["#ffd28a",2.75,.44,"#77809a",1.15,"#e9c98c",.0014,"#8c8590",.55,.87,.18,1.05,[-.004,.002,.018],[.026,.008,-.030],1.09,"#6f8a86","#d6ab55","#ffc05a","#f0c070","#ffdc98","#a98660"]
const VENT=["#e0986a",2.8,.56,"#64585f",2.95,"#4a2c28",.0032,"#5c4e46",.55,.95,.12,1.0,[-.004,.0,.010],[.022,.002,-.022],1.02,"#1a141e","#7d3428","#f06a2a","#6a3028","#e8844c","#4a2a2c"]
static var rows={}
var now={}
var lut:ImageTexture
var strip:Image
var lut_clock=0.
var sent=[]
var dawn=0.
# Scenes may fix the first light or the last light by hand. -1 follows the clock.
var dawn_hint=-1.

static func unpack(row):
	var out={}
	for i in NAMES.size():
		var v=row[i]
		if v is String:v=Color(v).srgb_to_linear()
		elif v is Array:v=Color(v[0],v[1],v[2])
		out[NAMES[i]]=v
	return out

func _init():
	if rows.is_empty():
		for pair in [["day",DAY],["dry",DRY],["late",LATE],["dusk",DUSK],["dawn",DAWN],["rain",RAIN],["sleet",SLEET],["winter",WINTER],["night",NIGHT],["vent",VENT],["gold",GOLD]]:rows[pair[0]]=unpack(pair[1])
	now=rows.day.duplicate()
	strip=Image.create_empty(256,1,false,Image.FORMAT_RGBH)
	lut=ImageTexture.create_from_image(strip)

func toward(id,amount):
	if amount<=.0:return
	var other=rows[id]
	for key in now:now[key]=lerp(now[key],other[key],amount)

# Weights come from the same eased season values that drive everything else.
func resolve(c,fire,t):
	var cycle=fposmod(t,144.)
	var first=dawn_hint if dawn_hint>=.0 else smoothstep(80.,92.,cycle)*(1.-smoothstep(136.,143.9,cycle))
	var air=c.hour()
	if air!=null and dawn_hint<.0:first=air.dawn
	dawn=first
	now=rows.day.duplicate()
	toward("dry",c.state.y*.9)
	toward("late",smoothstep(.06,.5,c.dusk))
	var low=smoothstep(.42,.95,c.dusk)
	toward("dusk",low*(1.-first))
	toward("dawn",low*first)
	if air!=null:toward("gold",air.gold)
	toward("winter",c.state.z*(1.-.72*low))
	var shower=c.state.w*(1.-.35*c.state.z)
	var snow=shower*c.state.z
	toward("rain",1.-(1.-shower)/(1.-snow))
	toward("sleet",snow)
	toward("night",smoothstep(.0,.96,c.state.x))
	toward("vent",smoothstep(.0,.92,fire)*(1.-.35*c.state.x))

func height(before:float)->float:return now.rise

func paint(c,amb,sun,near,flash,dt,instant):
	var s=now
	var gain=c.strength
	sun.light_color=s.key.linear_to_srgb()
	sun.light_energy=s.power+flash*1.52
	amb.ambient_light_color=s.fill.linear_to_srgb()
	amb.ambient_light_energy=s.shade*gain+flash*.46
	amb.fog_light_color=s.veil.linear_to_srgb()
	amb.fog_density=s.thick*near
	amb.fog_sun_scatter=.10+.10*c.dusk
	amb.adjustment_contrast=1.
	amb.adjustment_brightness=1.
	amb.adjustment_saturation=s.saturation
	amb.glow_intensity=.36+.10*c.state.x+.05*c.dusk
	amb.glow_hdr_threshold=1.34
	amb.glow_bloom=.0
	var b=s.bounce*2.1*gain
	RenderingServer.global_shader_parameter_set("bounce",Vector4(b.r,b.g,b.b,c.haze*.34))
	lut_clock-=dt
	if instant or lut_clock<=.0:
		lut_clock=.25
		curve(amb)

# sRGB in, sRGB out: gamma, a soft S around the middle, tinted toe and shoulder.
func curve(amb):
	var s=now
	var wanted=[s.contrast,s.gamma,s.toe,s.shoulder]
	if wanted==sent:return
	sent=wanted
	for i in 256:
		var x=float(i)/255.
		var y=pow(x,s.gamma)
		var bend=y*y*(3.-2.*y)
		y=lerpf(y,bend,s.contrast*1.8)
		var low=4.*y*pow(1.-y,3.)*1.6
		var high=4.*y*y*y*(1.-y)*1.6
		strip.set_pixel(i,0,Color(clampf(y+low*s.toe.r+high*s.shoulder.r,.0,1.),clampf(y+low*s.toe.g+high*s.shoulder.g,.0,1.),clampf(y+low*s.toe.b+high*s.shoulder.b,.0,1.)))
	lut.update(strip)
	if amb.adjustment_color_correction!=lut:amb.adjustment_color_correction=lut

func sky(mat):
	var s=now
	for id in ["zenith","mid","horizon","away","cloud","belly","key"]:
		var v=s[id]
		mat.set_shader_parameter("tone_"+id,Vector3(v.r,v.g,v.b))
