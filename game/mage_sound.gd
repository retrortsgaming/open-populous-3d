extends RefCounted

# The Mage's own voice and the sounds of his fire. Each pool is filled with the recorded files
# res://sound/c45_<pool><n>.ogg that are there. Until they come, sounds the game already has
# stand in for the fire, and the men's common answers for his orders. What nobody else could
# say for him (that he has fallen, that he has to wait) stays silent.
const TAKES={"mage_ready":2,"mage_select":4,"mage_go":4,"mage_attack":4,"mage_fallen":1,"mage_wait":2,
	"mage_charge":2,"mage_throw":2,"mage_fly":2,"mage_hit":3}
const SPARE={"mage_ready":["archer"],"mage_select":["ready"],"mage_go":["move"],"mage_attack":["move"],
	"mage_charge":["mg_fire_cast"],"mage_throw":["ember_shot"],"mage_fly":["mg_fire_fly"],"mage_hit":["mg_fire_boom"]}
const VOICES=["mage_ready","mage_select","mage_go","mage_attack","mage_fallen","mage_wait"]
# Seconds before the same kind of line can come again, as for the others.
const GAP={"mage_ready":12.,"mage_select":11.9,"mage_go":9.7,"mage_attack":9.7,"mage_fallen":9.,"mage_wait":7.}
const ELSE={"ready":"mage_select","move":"mage_go","climb":"mage_go","rush":"mage_attack"}

static func files(pool)->Array:
	var list=[]
	for j in range(1,10):
		var file="c45_"+pool+str(j)
		if ResourceLoader.exists("res://sound/"+file+".ogg"):list.append(file)
	return list

static func register(b):
	for pool in TAKES:
		var list=files(pool)
		if list.is_empty():
			for other in SPARE.get(pool,[]):list=list+b.pools.get(other,[])
		if pool=="mage_fly":
			# A loop of its own: the same take may be a single sound elsewhere.
			var loops=[]
			for key in list:
				var clip=b.get_clip(key).duplicate()
				clip.loop=true
				b.bank["c45_loop_"+key]=clip
				loops.append("c45_loop_"+key)
			list=loops
		b.pools[pool]=list

# Only the Mage is selected: he answers himself.
static func alone(g)->bool:
	return g.chosen.size()==1 and g.chosen[0].role=="mage"

# He is sent to attack: does he go at once, or does the flame still gather?
static func sent(g)->String:
	return "mage_wait" if g.chosen[0].cd>2. else "mage_attack"
