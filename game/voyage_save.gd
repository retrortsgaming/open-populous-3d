extends RefCounted

# A checkpoint must describe the same chapter as its chart and current
# narration. The save worker runs these checks without a live scene.
const Charts=preload("res://campaign_planets.gd")
const Story=preload("res://voyage_lines.gd")
const Fleet=preload("res://fleet.gd")
const War=preload("res://war_front.gd")
const Stones=preload("res://stone_book.gd")
const Fields=preload("res://save_omens.gd")
const MAX_TICK=100000000
const EXTRA={"advance_at":MAX_TICK,"horn":MAX_TICK,"guardians":MAX_TICK,
	"reached":255,"hits":200,"leg":32,"trip":10000000}

static func on_chart(p,span):
	return Fields.point(p) and absf(p.x)<=span*.5+.001 and absf(p.y)<=span*.25-7.+.001

# Roster entries may refer to a casualty from this tick. Cleanup runs on
# the next simulation step, so do not insist every historical ID is alive.
static func ids(list,limit,low=1,high=99999999):
	if !(list is Array) or list.size()>limit:return false
	var seen={}
	for uid in list:
		if !Fields.integer(uid,low,high) or seen.has(uid):return false
		seen[uid]=true
	return true

static func landmarks(row,span):
	for key in ["vent","head","muster"]:
		if !on_chart(row.get(key),span):return false
	if row.sites.size()>16 or row.posts.size()>16 or row.camps.size()>3:return false
	for key in ["sites","posts","camps"]:
		var seen={}
		for item in row[key]:
			if !(item is Dictionary) or !on_chart(item.get("p"),span):return false
			if key=="camps":
				if item.has("active") and !(item.active is bool):return false
				if !Fields.integer(item.get("id"),0,2):return false
			elif !Fields.integer(item.get("id"),1,99999999):return false
			if seen.has(item.id):return false
			seen[item.id]=true
	return ids(row.named,3,0,2)

# Fixed shelters and palisades are generated with the chart. Storing
# their losses by persistent key and ID keeps replacements distinct.
static func valid_fixtures(posts):
	if !(posts is Dictionary) or !posts.has_all(["ids","hurt","lost","next","broken"]):return false
	if !Fields.integer(posts.next,1,100000000) or !Fields.integer(posts.broken,0,100000000):return false
	if !(posts.ids is Dictionary) or posts.ids.size()>=posts.next:return false
	for key in posts.ids:
		if !(key is String) or !Fields.integer(posts.ids[key],1,posts.next-1):return false
	for key in ["hurt","lost"]:
		if !(posts[key] is Array) or posts[key].size()>=posts.next:return false
		for entry in posts[key]:
			if !(entry is Array) or entry.size()<2 or !(entry[0] is String):return false
			if key=="hurt":
				if entry.size()!=2 or !Fields.real_number(entry[1]):return false
			elif entry.size()!=3 or !Fields.point(entry[1]) or !Fields.integer(entry[2],1,posts.next-1):return false
	return true

# What build 45 adds: spoken lines, one-shot events, tallies, choices and
# the memory carried between missions. Every key is required and bounded.
const Director=preload("res://story_director.gd")
const Words=preload("res://story_script.gd")
const MEMORY={"boats3":[6,9],"cold4":[-1,2],"homes7":[0,7],"boats8":[6,12],"ice7":[0,16777215]}
const CHOICES={"saved5":["mast","men","both"],"quiet6":[true,false],"boy7":[true,false],"truce7":[true,false]}

static func valid_memory(memory):
	if !(memory is Dictionary) or memory.size()>MEMORY.size()+CHOICES.size():return false
	for key in memory:
		if MEMORY.has(key):
			if !Fields.integer(memory[key],MEMORY[key][0],MEMORY[key][1]):return false
		elif CHOICES.has(key):
			if typeof(memory[key])!=typeof(CHOICES[key][0]) or memory[key] not in CHOICES[key]:return false
		else:return false
	return true

static func text(value,limit=32):
	return (value is String or value is StringName) and value.length()<=limit

static func bad(code):
	if "--test-run" in OS.get_cmdline_user_args():print("STORY STATE refused ",code)
	return false

static func spoken(line):
	return Words.WORDS.has(line) or Stones.WORDS.has(line)

static func story(row,id,span):
	for key in ["count","lost"]:
		if !Fields.integer(row.get(key),0,100):return bad(1)
	for key in ["timer","say_at","say_until","hold_until","sky_at","shower","shower_for","sink_at","stall_at","beaten"]:
		if !Fields.integer(row.get(key),0,MAX_TICK):return bad(2)
	if !Fields.integer(row.get("sky_row"),-1,Words.SKY[id].size()-1):return bad(3)
	if !Fields.real_number(row.get("stall")) or absf(row.stall)>4.:return bad(4)
	for key in ["flag","aided"]:
		if !(row.get(key) is bool):return bad(5)
	if !text(row.get("say")) or (row.say!="" and !spoken(row.say)):return bad(6)
	if !text(row.get("scene")) or (row.scene!="" and row.scene not in Words.MID.values()):return bad(7)
	if !(row.get("fired") is Array) or row.fired.size()>96:return bad(8)
	var seen={}
	for key in row.fired:
		if !text(key) or seen.has(key):return bad(9)
		seen[key]=true
	if !(row.get("talk") is Array) or row.talk.size()>12:return bad(10)
	for item in row.talk:
		if !(item is Array) or item.size()!=2 or !(item[0] is String) or !spoken(item[0]):return bad(11)
		if !Fields.integer(item[1],0,row.clock):return bad(12)
	if !(row.get("marks") is Array) or row.marks.size()>24:return bad(13)
	for item in row.marks:
		if !(item is Dictionary) or item.size()!=4 or !text(item.get("id")) or !on_chart(item.get("p"),span):return bad(14)
		for key in ["at","done"]:
			if !Fields.integer(item.get(key),0,MAX_TICK):return bad(15)
	if !(row.get("sub") is Array) or row.sub.size()>8:return bad(16)
	for key in row.sub:
		if !text(key):return bad(17)
	if !(row.get("aux") is Dictionary) or row.aux.size()>64:return bad(18)
	for key in row.aux:
		if !text(key) or !Fields.integer(row.aux[key],0,MAX_TICK):return bad(19)
	return ids(row.get("small"),8) and valid_memory(row.get("memory"))

static func valid(row,id,counters,flags,lists):
	if !(row is Dictionary) or !Fields.integer(id,0,9):return false
	if !Fields.integer(row.get("level"),id,id) or !Fields.integer(row.get("schema"),3,3):return false
	for key in counters:
		if !Fields.integer(row.get(key),0,MAX_TICK):return false
	for key in flags:
		if !(row.get(key) is bool):return false
	for key in lists:
		if !(row.get(key) is Array) or row[key].size()>256:return false
	if !(row.get("message") is String) or row.message.length()>220:return false
	if row.wave>100 or row.warn>100:return false
	for key in EXTRA:
		if !Fields.integer(row.get(key),0,EXTRA[key]):return false
	if !(row.get("begin_phase") is bool) or !Fields.integer(row.get("phase_at"),0,row.clock):return false
	if !Fields.integer(row.get("phase"),0,Story.ROUTES[id].size()-1):return false
	if !ids(row.get("caravan"),8) or !ids(row.get("foes"),256):return false
	if !ids(row.marines,256) or !ids(row.riders,256):return false
	var chart=Charts.profile(id)
	if !story(row,id,chart.span):return false
	if !landmarks(row,chart.span):return false
	for item in row.line:
		if !(item is Dictionary) or item.get("role","") not in ["guardian","slinger","mender"]:return false
		if !Fields.integer(item.get("gate"),-1,3):return false
	for item in row.orders:
		if !(item is Dictionary) or !Fields.integer(item.get("id"),1,99999999):return false
		if !Fields.integer(item.get("gate"),-1,3):return false
		for k in ["born","blocked"]:
			if !Fields.integer(item.get(k),0,row.clock+40):return false
	if !(row.get("front") is Dictionary) or !(row.get("voyagers") is Dictionary):return false
	if !row.voyagers.is_empty() and !chart.has("harbour"):return false
	return War.valid(row.front,id) and Fleet.valid_voyagers(row.voyagers)
