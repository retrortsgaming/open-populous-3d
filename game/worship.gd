extends RefCounted

# One owner for everything people do with the old stones. main.gd, the save
# file and the HUD talk to this object, never to the parts behind it.
const A=preload("res://catalogue.gd")
const Rules=preload("res://rules.gd")
const Vigils=preload("res://vigils.gd")
const Stores=preload("res://stores.gd")
const Rival=preload("res://vigil_rival.gd")
const Slack=preload("res://slack.gd")
const Passage=preload("res://passage.gd")
const Cells=preload("res://cells.gd")
const Cradle=preload("res://cradle.gd")
var g
var vigils
var stores
var rival
var slack
var passage
var cells
var cradle
var view
var passage_view
var slack_view
var home_view
var waysides

func _init(game):
	g=game
	vigils=Vigils.new(g)
	stores=Stores.new(g)
	rival=Rival.new(g,self)
	slack=Slack.new(g,self)
	passage=Passage.new(g,self)
	cells=Cells.new(g,self)
	cradle=Cradle.new(g,self)

func setup():
	if Rules.on("vigils"):vigils.setup()
	if Rules.on("cells"):cells.setup()
	# In a match for several tribes the landmark of the map gives stored casts.
	if g.shared and Rules.on("stores"):vigils.landmarks()
	view=preload("res://vigil_view.gd").new(g,self)
	g.board.add_child(view)
	passage_view=preload("res://passage_view.gd").new(g,self,view)
	g.board.add_child(passage_view)
	slack_view=preload("res://slack_view.gd").new(g,self,view)
	g.board.add_child(slack_view)
	home_view=preload("res://home_view.gd").new(g,self)
	g.board.add_child(home_view)
	if g.shared:
		waysides=preload("res://net/waysides.gd").new(g)
		g.board.add_child(waysides)

func step(dt):
	passage.step()
	if slack.on:slack.step(dt)
	if slack.on:return
	vigils.step(dt)
	if !cells.rows.is_empty():cells.step()
	if Rules.on("cradle"):cradle.step()

func render(dt):
	if view:
		view.render(dt)
		passage_view.render(dt)
		slack_view.render(dt)
		home_view.render(dt)
	if waysides:waysides.render()

# --- hooks for main.gd ------------------------------------------------------

func held(id)->bool:
	return Rules.on("stores") and stores.ready(id)

# Why a power cannot be used right now, beyond Light and its timer.
func why(id)->String:
	if id=="slack":return slack.why() if Rules.on("slack") else "Final Battle is switched off in this match."
	if slack.on and A.ACTIONS[id].kind=="spell" and id not in Slack.ALLOWED:return "Only %s, %s and %s work in the Final Battle."%Slack.ALLOWED.map(func(x):return A.ACTIONS[x].title)
	return ""

func fell(u):
	if Rules.on("passage"):passage.fell(u)

func returned(u):
	if u and Rules.on("passage"):passage.returned(u)

# A power of a later chapter opens early: as a stored cast from a Tide Stone,
# or for good when the Navigator learned it in a Song House.
func gifted(id)->bool:
	if g.stage_index>=0 and vigils.knows(id):return true
	return Rules.on("stores") and stores.gifts(id)>0

func income(side,amount,pool):
	return stores.pour(side,amount,pool) if Rules.on("stores") else amount

func hurt(u):
	if u.kneel:vigils.rouse(u)

# A click on a stone, or on the ground at its foot.
func send(p,forced):
	if forced or p==null or slack.on:return false
	var s=vigils.near(p,.75)
	if s!=null and s.state not in ["sinking","spent"]:return vigils.command(s,g.chosen) or true
	var pen=cells.near(p)
	if pen!=null:return cells.command(pen,g.chosen) or true
	if Rules.on("cradle") and g.expedition and g.stage_index<0:
		var home=cradle.near(p)
		if home!=null:return cradle.command(home,g.chosen)
	return false

func at_screen(screen):
	return view.pick(screen) if view else null

# --- saving -----------------------------------------------------------------

static func capture(game,data):
	if !game.get("worship"):return
	for row in [["vigils",game.worship.vigils],["stores",game.worship.stores],["vigil_rival",game.worship.rival],["slack",game.worship.slack],["passage",game.worship.passage],["cells",game.worship.cells],["cradle",game.worship.cradle]]:
		var pack=row[1].pack()
		if !pack.is_empty():data[row[0]]=pack

static func valid(data,ids)->bool:
	var tick=data.get("tick",0)
	return Vigils.valid(data.get("vigils",{}),ids,tick) and Stores.valid(data.get("stores",{})) and Rival.valid(data.get("vigil_rival",{})) and Slack.valid(data.get("slack",{}),ids,tick) and Passage.valid(data.get("passage",{}),tick) and Cells.valid(data.get("cells",{}),tick) and Cradle.valid(data.get("cradle",{}),tick)

func restore(data):
	vigils.restore(data.get("vigils",{}))
	stores.restore(data.get("stores",{}))
	rival.restore(data.get("vigil_rival",{}))
	slack.restore(data.get("slack",{}))
	passage.restore(data.get("passage",{}))
	cells.restore(data.get("cells",{}))
	cradle.restore(data.get("cradle",{}))
	if view:
		view.reset()
		passage_view.reset()
		slack_view.reset()
		home_view.reset()
