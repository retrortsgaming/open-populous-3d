extends RefCounted

# Stored casts and gifts. Light stays one pool. A seal can be filled from it
# ahead of time, and the stones hand out casts nobody had to pay for.
const A=preload("res://catalogue.gd")
const MARKUP=1.25
const GAP=80
const GIFT_LIMIT=4
const KEEP={
	"shove":4,"kinship":4,"upwell":4,"skyfire":4,"hornets":4,
	"bloom":3,"ward":3,"veil":3,"gale":3,"terrace":3,"purify":3,"echo":3,
	"undertow":2,"miasma":2,"trance":2,"earthquake":2,"firestorm":2,"tempest":2,"rally":2,"recall":2,
	"caldera":1,"osprey":1,"tsunami":1
}
# The rival's casting covers part of the book. A gift outside it turns into
# the nearest power that it can throw.
const RIVAL={"osprey":"tempest","earthquake":"firestorm","trance":"tempest","hornets":"gale","skyfire":"tempest"}
var g
var sides=[fresh(),fresh()]
var last=""
var given=0

func _init(game):
	g=game

static func fresh():
	return {"pour":"","fill":.0,"stored":{},"gifts":{},"gap":0}

func gifts(id,side=0)->int:
	return sides[side].gifts.get(id,0)

func stored(id,side=0)->int:
	return sides[side].stored.get(id,0)

func count(id,side=0)->int:
	return gifts(id,side)+stored(id,side)

func ready(id,side=0)->bool:
	return count(id,side)>0 and g.tick_count>=sides[side].gap

func give(side,id,n):
	if side and RIVAL.has(id):id=RIVAL[id]
	if !KEEP.has(id):return
	sides[side].gifts[id]=mini(GIFT_LIMIT,gifts(id,side)+n)
	given+=n
	if !side and g.hud:g.hud.queue_redraw()

func take(side,id)->String:
	var s=sides[side]
	s.gap=g.tick_count+GAP
	for key in ["gifts","stored"]:
		if s[key].get(id,0)<=0:continue
		s[key][id]-=1
		if s[key][id]<=0:s[key].erase(id)
		return key
	return ""

func put_back(side,id,key):
	if key not in ["gifts","stored"]:return
	sides[side][key][id]=sides[side][key].get(id,0)+1
	sides[side].gap=g.tick_count

func price(id)->float:
	return A.ACTIONS[id].light*MARKUP

func toggle(id,side=0):
	var s=sides[side]
	if !KEEP.has(id):return false
	if s.pour==id:
		s.pour=""
		if side==g.local_team:
			g.inform("%s   /   No longer filling"%A.ACTIONS[id].title,1.8)
			g.mixbus.fx("click",.32)
		return true
	if g.stage_index>=0 and g.atlas.why(id)!="" and !g.worship.vigils.knows(id):
		if side==g.local_team:g.reject(g.atlas.why(id))
		return true
	if stored(id,side)>=KEEP[id]:
		if side==g.local_team:g.reject("%s is full. %d ready to cast."%[A.ACTIONS[id].title,KEEP[id]])
		return true
	if s.pour!="" and s.fill>.0:
		# Light already poured goes back to the pool when you change seals.
		g.set_mana(side,minf(150.,g.get_mana(side)+s.fill/MARKUP))
	s.pour=id
	s.fill=.0
	if side==g.local_team:
		g.mixbus.fx("click",.5)
		g.inform("Pouring Light into %s   /   Half of your income until it is full"%A.ACTIONS[id].title,3.2)
	return true

# Returns the share of this tick's income that still belongs to the pool.
func pour(side,amount:float,pool:float)->float:
	var s=sides[side]
	if s.pour=="":return amount
	if stored(s.pour,side)>=KEEP[s.pour]:
		s.pour=""
		s.fill=.0
		return amount
	var part=amount if pool>=150. else amount*.5
	s.fill+=part
	var full=price(s.pour)
	if s.fill>=full:
		s.fill-=full
		s.stored[s.pour]=stored(s.pour,side)+1
		if side==g.local_team:
			g.mixbus.fx("point",.4)
			g.inform("%s   /   %d ready to cast"%[A.ACTIONS[s.pour].title,count(s.pour,side)],2.4)
		if s.stored[s.pour]>=KEEP[s.pour]:
			s.pour=""
			s.fill=.0
	return amount-part

func pack():
	if sides==[fresh(),fresh()]:return {}
	return {"rev":1,"side":sides.duplicate(true)}

static func valid(d):
	if !(d is Dictionary):return false
	if d.is_empty():return true
	const F=preload("res://save_omens.gd")
	if d.get("rev")!=1 or !(d.get("side") is Array) or d.side.size()!=2:return false
	for s in d.side:
		if !(s is Dictionary) or typeof(s.get("pour"))!=TYPE_STRING or (s.pour!="" and !KEEP.has(s.pour)):return false
		if !F.real_number(s.get("fill")) or s.fill<.0 or s.fill>200. or !F.integer(s.get("gap"),0,1000000000):return false
		for key in ["stored","gifts"]:
			if !(s.get(key) is Dictionary):return false
			for id in s[key]:
				if !KEEP.has(id) or !F.integer(s[key][id],1,GIFT_LIMIT if key=="gifts" else KEEP[id]):return false
	return true

func restore(d):
	sides=[fresh(),fresh()]
	if d.is_empty():return
	for i in 2:sides[i].merge(d.side[i].duplicate(true),true)
