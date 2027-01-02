extends RefCounted

# The kneeling stones of the campaign: where they stand, what they give and
# what people say about them. All of them are finds. No goal names one, no line
# sends anybody there, and a mission is won without a single knee on the ground.
#
# STONES: per chapter, rows for vigils.setup() (kind, p, angle and what it
# holds). angle: where the face looks, measured like a unit's yaw. Near zero is
# south, towards the usual camera. aim: a storm called here breaks over there.
# Two keys are for the story alone: from (nobody remarks on the stone before
# that beat) and hint (shown when the stone has no hint of its own).
const STONES={
	1:[{"kind":"tide","p":Vector2(-26.5,9.5),"angle":.3,"gift":"upwell","count":2}],
	2:[{"kind":"needle","p":Vector2(-27.5,-7.),"angle":.3,
		"hint":"The Needle   /   It shows where enemy boats will land. Send your Navigator here for 8 s."}],
	3:[{"kind":"tide","p":Vector2(-28.,-10.),"angle":.3,"gift":"skyfire","count":2}],
	4:[{"kind":"weather","p":Vector2(18.,22.),"angle":.3,"effect":"storm"}],
	5:[{"kind":"weather","p":Vector2(0.,3.5),"angle":.05,"effect":"storm","aim":Vector2(-39.,16.),"from":"v6c"},
		{"kind":"song","p":Vector2(-18.5,-18.),"angle":.3,"teach":"recall"}],
	6:[{"kind":"tide","p":Vector2(-39.5,2.5),"angle":.3,"gift":"undertow","count":1}],
	7:[{"kind":"tide","p":Vector2(14.,-19.),"angle":.3,"need":8,"gift":"tsunami","count":1}],
	8:[{"kind":"song","p":Vector2(-32.,-12.),"angle":.3,"teach":"osprey","from":"v9b"},
		{"kind":"raven","p":Vector2(2.,-9.),"angle":.3,"from":"v9e"}]
}

# Said once when somebody first stands before it, and once when it answers.
const SAYS={
	1:[["stone:tide",["s2_tide1"],""],["stone:tide:woke",["s2_tide2"],""]],
	2:[["stone:needle",["s3_needle1","s3_needle2"],""],["stone:needle:woke",["s3_needle3"],""]],
	3:[["stone:tide",["s4_tide1"],""],["stone:tide:woke",["s4_tide2"],""]],
	4:[["stone:weather",["s5_weather1"],""],["stone:weather:woke",["s5_weather2"],""]],
	5:[["stone:weather",["s6_weather1"],""],["stone:weather:woke",["s6_weather2"],""],
		["stone:song",["s6_song1"],""],["stone:song:woke",["s6_song2"],""]],
	6:[["stone:tide",["s7_tide1"],""],["stone:tide:woke",["s7_tide2"],""]],
	7:[["stone:tide",["s8_tide1"],""],["stone:tide:woke",["s8_tide2"],""]],
	8:[["stone:song",["s9_song1"],""],["stone:song:woke",["s9_song2"],""],
		["stone:raven",["s9_raven1"],""],["stone:raven:woke",["s9_raven2"],""]]
}
const WORDS={
	"s2_tide1":["narrator","Mother knelt at one of these every spring. I held her shoes."],
	"s2_tide2":["Navigator","The sea went quiet round our knees. That's two roads it owes us."],
	"s3_needle1":["narrator","It's humming. Put your hand on it. No, flat."],
	"s3_needle2":["Navigator","It hums loudest towards the water."],
	"s3_needle3":["Navigator","Oars. It hears oars. I can tell you which beach."],
	"s4_tide1":["narrator","Somebody swept the snow off its face. This morning, by the look of it."],
	"s4_tide2":["Navigator","It's warm. Put it in a dead tree and it'll burn till we're past."],
	"s5_weather1":["Navigator","See how smooth its nose is? Every fisherman on this shore has touched that."],
	"s5_weather2":["narrator","I only asked for a bit of wind."],
	"s6_weather1":["Navigator","Every sail on this side points home. Kneel down with me."],
	"s6_weather2":["narrator","Home's under that cloud. Sorry about the washing."],
	"s6_song1":["narrator","Somebody's humming in there. There's nobody in there."],
	"s6_song2":["Navigator","It's what you sing to call children in for supper. I've got all of it."],
	"s7_tide1":["narrator","There's a fish bone at its feet. Somebody's been feeding it."],
	"s7_tide2":["Navigator","The ice will open where I ask it to. Once."],
	"s8_tide1":["Navigator","Eight hollows in the grass. Eight people wore those."],
	"s8_tide2":["Navigator","It gave me the big one. I'll mind where I put it."],
	"s9_song1":["Navigator","A Song House. My teacher said they'd all fallen in."],
	"s9_song2":["Navigator","It's a song for birds. Big ones. I'll keep my voice down."],
	"s9_raven1":["narrator","Three birds cut in the top. Somebody scratched out the fourth."],
	"s9_raven2":["Navigator","Three of them. Keep your head under something!"]
}
const NOTICE=6.5

static func rows(index):
	return STONES.get(index,[]).map(func(row):return row.duplicate())

# --- the story side, called by the director on mission ticks -----------------

static func step(tale):
	var v=tale.v
	if v.state.clock%10 or !v.g.worship:return
	var stones=v.g.worship.vigils.stones
	if stones.is_empty():return
	if v.g.elapsed-v.g.cinema.closed_at<12.:return
	for s in stones:
		var key="stone:"+s.kind
		if s.done[0]>0:
			if key+":woke" in v.state.fired:continue
			if s.kind=="needle":_listen(v,s)
			tale._fire(key+":woke")
			continue
		if key in v.state.fired or s.state!="open" or v.urgent() or v.route.find(v.page())<v.route.find(s.get("from",v.route[0])):continue
		if !_seen(v,s):continue
		tale._fire(key)
		if s.get("hint","")!="":v.g.inform(s.hint,6.)

static func _seen(v,s):
	for u in v.g.units:
		if !u.team and !u.ship and u.hp>0. and !v.is_guest(u) and u.p.distance_squared_to(s.p)<NOTICE*NOTICE:return true
	return false

# --- the Needle hears boats before anybody sees them -------------------------

static func listening(v):
	if !v.g.worship:return false
	return v.g.worship.vigils.stones.any(func(s):return s.kind=="needle" and s.done[0]>0)

static func _listen(v,s):
	s.to=v.open_beach(v.g.BASE,0)
	v.g.clickmark=s.to
	v.g.marking=2.4
