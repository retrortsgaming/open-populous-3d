extends RefCounted

# A seat belongs to one hull and one actor, including walking reservations.
# Disembarked IDs in a landing party are historical. The person can die
# or leave before the next selection update, so don't reattach them.
const Fields=preload("res://save_omens.gd")
const VESSEL=preload("res://fleet.gd").TYPE

static func facing(value):
	if !(value is Basis) or !value.is_finite():return false
	return absf(value.determinant()-1.)<.01

static func position(value):
	return value is Vector3 and value.is_finite()

static func transition(u,aboard):
	if !Fields.real_number(u.get("ride_span")) or u.ride_span<=.0:return false
	if !position(u.get("ride_from")) or !facing(u.get("ride_start")):return false
	if typeof(u.get("ride_air"))!=TYPE_BOOL:return false
	if aboard:
		if !Fields.real_number(u.get("ride")) or u.ride<.0 or u.ride>1.:return false
		return position(u.get("ride_enter"))
	if u.debark>u.ride_span or typeof(u.get("ride_escape"))!=TYPE_BOOL:return false
	return position(u.get("ride_way")) and facing(u.get("ride_turn")) and facing(u.get("ride_out"))

static func voyage(c):
	if !Fields.point(c.get("p")) or !Fields.integer(c.get("team"),0,1):return false
	if c.get("phase") not in ["idle","boarding","moving","unloading","beached"]:return false
	if !(c.get("route") is PackedVector2Array) or !Fields.integer(c.get("index"),0,c.route.size()):return false
	for point in c.route:
		if !point.is_finite():return false
	for key in ["target","dst","dock","loading","queued","drop","recall"]:
		if !c.has(key) or (c[key]!=null and !Fields.point(c[key])):return false
	for key in ["hp","max","alt","heading","velocity","bank","touched","delay","moored","boarding","hatch","wait_until"]:
		if !Fields.real_number(c.get(key)):return false
	if !Fields.real_number(c.get("reef",.0)):return false
	return preload("res://raising.gd").valid(c) and Fields.references(c.get("group")) and legs(c)

static func valid(items,ids,reading):
	var booked={}
	for c in items:
		if !VESSEL.has(c.get("kind")) or typeof(c.get("cap"))!=TYPE_INT or c.cap!=VESSEL[c.kind].cap:return false
		if typeof(c.get("air"))!=TYPE_BOOL or c.air!=(c.kind=="airship"):return false
		if !(c.get("passengers") is Array) or !(c.get("waiting") is Array):return false
		if c.passengers.size()+c.waiting.size()>c.cap:return false
		if reading and !voyage(c):return false
		var seats={}
		for key in ["passengers","waiting"]:
			var aboard=key=="passengers"
			for id in c[key]:
				if typeof(id)!=TYPE_INT or !ids.has(id) or booked.has(id):return false
				var u=ids[id]
				if !Fields.integer(u.get("ferry_slot"),0,c.cap-1) or seats.has(u.ferry_slot):return false
				if u.ship!=(c.id if aboard else 0) or u.get("transport")!=(0 if aboard else c.id):return false
				if aboard and (!transition(u,true) or u.ride_air!=c.air):return false
				seats[u.ferry_slot]=id
				booked[id]=true
	for u in ids.values():
		if (u.ship or u.get("transport",0)) and !booked.has(u.id):return false
		if !Fields.real_number(u.get("debark",.0)):return false
		if u.get("debark",.0)>.0 and (booked.has(u.id) or !transition(u,false)):return false
	return true

# A reversed patrol can legitimately aim at its origin, index -1. Empty
# chains use a separate dictionary. Keep older plans without check/version.
static func route(u):
	if typeof(u.index)!=TYPE_INT or u.index<0:return false
	for p in u.route:
		if !p.is_finite():return false
	var plan=u.get("chain",{})
	if !(plan is Dictionary):return false
	if plan.is_empty():return true
	if !(plan.get("marks") is Array) or plan.marks.is_empty():return false
	if plan.marks.size()>preload("res://waypoints.gd").MAX_MARKS:return false
	if !Fields.integer(plan.get("index"),-1,plan.marks.size()-1):return false
	if typeof(plan.get("direction"))!=TYPE_INT or plan.direction not in [-1,1]:return false
	if typeof(plan.get("loop"))!=TYPE_BOOL or typeof(plan.get("waiting"))!=TYPE_BOOL:return false
	if !Fields.point(plan.get("origin")) or !plan.has("actual"):return false
	if plan.actual!=null and !Fields.point(plan.actual):return false
	if typeof(plan.get("version",0))!=TYPE_INT or !Fields.real_number(plan.get("check",.0)):return false
	if !Fields.real_number(plan.get("retry")):return false
	for point in plan.marks:
		if !Fields.point(point):return false
	if plan.has("acts"):
		if !(plan.acts is Array) or plan.acts.size()!=plan.marks.size():return false
		for act in plan.acts:
			if !(act is Array) or act.size()!=2 or !(act[0] in preload("res://waypoints.gd").ACTS) or typeof(act[1])!=TYPE_INT:return false
	if plan.has("hunt") and (!(plan.hunt is Array) or plan.hunt.size()!=2 or !(plan.hunt[0] is String) or typeof(plan.hunt[1])!=TYPE_INT):return false
	return true

# What a craft still has before her: older saves know nothing of it.
static func legs(c)->bool:
	if !c.has("legs"):return true
	if !(c.legs is Array) or c.legs.is_empty() or c.legs.size()>preload("res://fleet.gd").MOST_LEGS:return false
	return c.legs.all(func(leg):return leg is Array and leg.size()==3 and Fields.point(leg[0]) and leg[1] is String and typeof(leg[2])==TYPE_INT)
