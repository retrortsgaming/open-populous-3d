extends RefCounted

# Validate the shape and clocks of version-one Omens before rebuilding
# the scene. Delayed effects can reference a person or craft that died
# on the previous tick. The simulation decides how to expire those.
const LIFE={"shove":31,"hornets":224,"recall":44,"trance":720,"osprey":840}

static func integer(v,lo:int,hi:int)->bool:
	return typeof(v)==TYPE_INT and v>=lo and v<=hi

static func point(v)->bool:
	return v is Vector2 and v.is_finite()

static func real_number(v)->bool:
	return typeof(v) in [TYPE_FLOAT,TYPE_INT] and is_finite(float(v))

static func references(list)->bool:
	if !(list is Array):return false
	for id in list:
		if typeof(id)!=TYPE_INT or id<=0:return false
	return true

static func valid(data)->bool:
	if !(data is Dictionary) or !integer(data.get("version"),1,1):return false
	if typeof(data.get("serial"))!=TYPE_INT or data.serial<1:return false
	if !(data.get("settlers") is Array) or data.settlers.size()>9 or !(data.get("fields") is Array):return false
	var seen={}
	for row in data.settlers:
		if !(row is Dictionary) or !integer(row.get("id"),1,9) or seen.has(row.id):return false
		if !integer(row.get("camp"),0,2) or !point(row.get("p")) or !real_number(row.get("yaw")):return false
		if row.get("state") not in ["free","joined","sinking","lost"] or !integer(row.get("sink"),0,56):return false
		seen[row.id]=true
	seen.clear()
	for z in data.fields:
		if !(z is Dictionary) or !integer(z.get("id"),1,data.serial-1) or seen.has(z.id):return false
		if !LIFE.has(z.get("kind")) or !point(z.get("p")):return false
		if typeof(z.get("age"))!=TYPE_INT or z.age<0 or typeof(z.get("life"))!=TYPE_INT or z.life!=LIFE[z.kind]:return false
		seen[z.id]=true
		match z.kind:
			"hornets":
				if !references(z.get("fled")) or !references(z.get("landed")) or !integer(z.get("side",0),0,1):return false
			"recall":
				if !references(z.get("ids")):return false
			"trance":
				if typeof(z.get("owner"))!=TYPE_INT:return false
			"osprey":
				if typeof(z.get("wild",false))!=TYPE_BOOL:return false
				for k in ["cargo","cargo_at","dropped"]:
					if !integer(z.get(k,0),0,2000000000):return false
				if z.has("was"):
					var was=z.was
					if !(was is Array) or was.size()!=5 or !point(was[0]):return false
					for i in range(1,5):
						if !real_number(was[i]):return false
				for k in ["target","prey","hits"]:
					if typeof(z.get(k))!=TYPE_INT:return false
				for k in ["q","start","dest"]:
					if !point(z.get(k)):return false
				for k in ["h","yaw","pitch","bank"]:
					if !real_number(z.get(k)):return false
	return true

static func actor(u)->bool:
	if !integer(u.get("trance",0),0,720) or !integer(u.get("panic",0),0,240):return false
	return integer(u.get("home_phase",0),0,44) and point(u.get("home_goal",Vector2.ZERO))
