extends RefCounted

# What gates give in a match with others. One rule for everybody: each gate that an
# alliance holds gives every tribe of it room for PEOPLE more people and trains and builds
# PACE faster, on top of the Light for the owner (tide.gd income). Gates of allies
# count together. A gate that is lost takes this away in the same step: nobody
# dies of it, but no new people come until there is room again.
#
# How many count for a tribe is in tribe.edge (tribes.gd), always 0 in single player.
const MOST=96 # people of one tribe, whatever it holds
static var people=3
static var pace=.1

# After every step of the gates, and when a tribe falls. True if anything changed.
static func recount(g)->bool:
	var changed=false
	for t in g.tribes.list:
		var n=0
		if t.out<.0:
			for gate in g.gates:n+=int(gate.row>=0 and g.tribes.is_ally(gate.row,t.row))
		if n==t.edge:continue
		t.edge=n
		t.limit=room(t,g.village.beds[t.row])
		changed=true
	return changed

static func room(t,beds:int)->int:return mini(maxi(MOST,beds),beds+people*t.edge)

# How fast a tribe trains and builds, 1 without a gate.
static func speed(t)->float:return 1.+pace*t.edge

# --- words, the same everywhere --------------------------------------------------

static func percent(n:int)->int:return roundi(pace*100.*n)
static func gates(n:int)->String:return "1 gate" if n==1 else "%d gates"%n

# What n gates give: "+9 people, 30% faster".
static func gain(n:int)->String:return "+%d people, %d%% faster"%[people*n,percent(n)]
static func now(n:int)->String:return gates(n)+": "+gain(n) if n else "No gate, no bonus"

# The rule for the narrow column of the room page, and in one full sentence.
static func each()->String:return "Each one: +%d people, train and build %d%% faster."%[people,percent(1)]
static func rule()->String:return "Each gate: +%d people, training and building %d%% faster, more Light."%[people,percent(1)]

# A gate that changed hands, for the player at this PC. was: who had it.
static func news(g,gate,was:int)->String:
	var me=g.me
	var n=g.tribes.list[me].edge
	var place=gate.name+" gate"
	if gate.row>=0 and g.tribes.is_ally(gate.row,me):
		var who="You took the "+place if gate.row==me else g.tribes.NAMES[gate.row]+" took the "+place+" for your side"
		return "%s: %s"%[who,gain(1)]+("   /   Now %s"%now(n) if n>1 else "")
	if was>=0 and g.tribes.is_ally(was,me):
		var who="You lost the "+place if was==me else "Your ally "+g.tribes.NAMES[was]+" lost the "+place
		return "%s: -%d people, %d%% slower   /   Now %s"%[who,people,percent(1),now(n) if n else "no gate"]
	return ""

# The page of the field guide for matches with others.
static func guide()->Array:
	return [
		["Win","Break every enemy hearth, or hold all gates","together with your allies for 65 seconds."],
		["Take a gate","Stand inside its ring and keep enemies out of it.","Your navigator counts as two people."],
		["Each gate","Room for %d more people. You train and build"%people,"%d%% faster. Its owner also gets more Light."%percent(1)],
		["More gates","It adds up. %s: %s."%[gates(3),gain(3)],"Allies count their gates together."],
		["Lose a gate","What it gave ends at once. Nobody dies, but no new","people come until you have room again."],
		["Left panel","Under the spells you see what your gates give now","and how many gates every tribe has."],
		["Landmark","Every map has one. Send people to kneel there","and you get free spells."]]
