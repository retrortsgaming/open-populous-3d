extends "res://tide.gd"

# How a shared match is decided. No tides and no points: a tribe is out when its
# hearth falls, the last alliance standing wins, and so does an alliance that
# holds all gates together for KEEP seconds. All out in the same step is a draw.
# The rival of the single game has no part here.
const KEEP=65.
var looked=-1 # the gate Y showed last, on this PC only

func _init(game):
	super(game)
	held=[.0,.0,.0,.0,.0] # seconds with all gates, by alliance
	until=INF

func snapshot():return {}
func restore(_saved):pass
func need(_side=0):return ""
# From gate to gate, one more with every call.
func visit():
	looked=(looked+1)%g.gates.size()
	var site=g.gates[looked]
	g.tracking=false
	g.focus=site.p
	g.zoom=23.
	g.bearing=0.
	g.mixbus.fx("click",.28)
	g.inform("%s gate   /   %s"%[site.name,g.tribes.holder(site)],3.)
func step(_dt):pass

# Who is still in: the numbers of the alliances.
func standing()->Array:
	var out=[]
	for t in g.tribes.list:
		var side=g.tribes.side[t.row]
		if t.out<.0 and !out.has(side):out.append(side)
	return out

# The alliance that has every gate now, -1 for none.
func master()->int:
	var side=-1
	for gate in g.gates:
		if gate.row<0:return -1
		var one=g.tribes.side[gate.row]
		if side>=0 and one!=side:return -1
		side=one
	return side

func resolve(dt):
	if g.state!="play":return
	for t in g.tribes.list:
		if t.out<.0 and t.hp<=.0:beaten(t)
		elif t.out>=.0 and g.tick_count%20==0:scatter(t)
	var left=standing()
	if left.size()<2:
		over(left,"Every hearth has fallen." if left.is_empty() else "The last hearth of the others fell.")
		return
	var who=master()
	for side in held.size():held[side]=minf(KEEP,held[side]+dt) if side==who else .0
	g.hold=held[who] if who>=0 else .0
	if who<0:return
	if held[who]>=KEEP-.0001:
		over([who],"All gates held for %d seconds."%int(KEEP))
		return
	for edge in [.0,KEEP-30.]:
		if held[who]>edge and held[who]-dt<=edge:
			var mine=who==g.tribes.side[g.me]
			g.tribes.tell(g.me,("%s all gates   /   %d seconds to victory" if mine else "%s all gates   /   Take one back within %d seconds")%["You hold" if mine else "Your enemies hold",ceili(KEEP-held[who])],5.)
			g.tribes.say(g.me,"bank" if mine else "rival",true)

# Whoever stood nearest to the hearth when it fell gets the credit.
func _by(t)->int:
	var best=-1
	var near=400.
	for u in g.units:
		if u.hp<=.0 or !g.tribes.is_enemy(t.row,u.team):continue
		var d=u.p.distance_squared_to(t.home)
		if d<near:
			near=d
			best=u.team
	return best

func beaten(t):
	t.out=g.elapsed
	t.beaten_by=_by(t)
	var was=g.row
	g.tribes.act(t.row)
	final_focus=t.home
	g.village.fall_hearth(t.row)
	t.training.clear()
	t.casting.clear()
	if g.worship:g.worship.passage.rows[t.row]={} # who was on her way back stays away
	var freed=[]
	for gate in g.gates:
		if gate.row!=t.row:continue
		gate.row=-1
		gate.w=.0
		freed.append(gate)
	g.tribes.Edge.recount(g)
	for gate in freed:g.show_gate(gate,t.row,[0,0,0,0])
	# Boats go down and lookouts come down. Other houses stay, empty.
	if g.fleet:
		for c in g.fleet.items.duplicate():
			if c.team==t.row and c.hp>.0:g.fleet.damage(c,c.hp+1.)
	for post in g.climate.towers.duplicate():
		if post.team==t.row and post.hp>.0:g.combat.watch.damage(post,post.hp*2.)
	g.tribes.act(was)
	scatter(t)
	if g.lobby:g.lobby.beaten(t.row,t.beaten_by)

# Nobody leads them any more: they fall where they stand. Again a little later
# for those who came out of a boat or a house.
func scatter(t):
	for u in g.units.duplicate():
		if g.tribes.root(u)==t.row and u.hp>.0 and !u.ship:g.hurt(u,u.max*4.,true)
	t.respawn=.0

func over(winners:Array,cause:String):
	ended=cause
	final_focus=g.tribes.list[g.me].home if winners.is_empty() or g.tribes.side[g.me] not in winners else final_focus
	if g.lobby:g.lobby.decide(winners,numbers())
	# The end is said and shown to the player at this PC.
	var was=g.row
	g.tribes.act(g.me)
	g.finish(g.tribes.side[g.me] in winners)
	g.tribes.act(was)

func numbers()->Array:
	var rows=[]
	for t in g.tribes.list:
		var gates=0
		for gate in g.gates:gates+=int(gate.row==t.row)
		rows.append({"people":t.player_count,"built":g.village.sites.filter(func(s):return s.team==t.row and s.kind!="hearth" and s.state!="ruin").size(),"lost":t.lost,"gates":gates})
	return rows
