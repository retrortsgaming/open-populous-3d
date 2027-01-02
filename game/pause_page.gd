extends RefCounted

# The pause card, one system from top to bottom: where you are, Resume, what
# to do next, then every other action in one two-column table. All commands
# are the same plate (command() of the menu kit), all gaps come from GAP.
const W=536.          # inner width, the same edges for every row
const ROW=46.
const GAP=10.
const COL=(W-GAP)*.5
const BLOCK=212.      # the reading block: tabs and one page
const TABS=40.
const PAD=16.
const NAMES={"objective":"Objective","story":"The story so far","keys":"Controls"}
var h
var g
var tab="objective"
var seen=-1

func _init(hud):
	h=hud
	g=h.game

func story():
	return h.campaign.active()

func draw(x,y):
	if g.shared:
		together(x,y)
		return
	# A new pause opens on the objective, the same pause keeps its page.
	if seen!=g.tick_count:
		seen=g.tick_count
		tab="objective"
	var menu=h.stone.glass
	menu.begin("pause")
	var card=Rect2(x-326,y-362,652,724)
	menu.shell(card)
	var top=card.position.y
	var left=x-W*.5
	menu.carve(h.face,"Paused" if !g.shared else "Match goes on",x,top+72,46,h.PALE,1)
	h.label(h.font,where(),x,top+102,18,h.JADE if g.testing else menu.FAINT,1,W)
	var at=top+124
	menu.command("pause",Rect2(left,at,W,50),"resume","Resume","Esc",true)
	at+=50+PAD
	block(Rect2(left,at,W,BLOCK))
	at+=BLOCK+PAD
	var saving=g.archive.writer!=null
	pair(left,at,["save","save","Saving..." if saving else "Save game","" if saving else "Ctrl + S",g.archive.can_save()],["archive","load","Load game","Ctrl + L",!g.shared])
	save_note(left,at+ROW+22)
	at+=ROW+36
	pair(left,at,["settings","settings","Settings"],["guide","guide","Field guide","?"])
	# Below the line: everything that leaves this game.
	at+=ROW+14
	menu.rule(x,at,W,Color(h.BRASS,.95))
	at+=14
	pair(left,at,["replay","replay","Restart mission" if story() else "Restart this world","R",!g.shared],["campaign","campaign","Campaign"] if story() else ["play","world","New world","",!g.shared])
	at+=ROW+GAP
	pair(left,at,["menu","menu","Main menu"],["exit","exit","Exit game"])

# In a match with other people nothing stops, so nothing here saves, loads or
# starts again.
func together(x,y):
	var menu=h.stone.glass
	menu.begin("pause")
	var card=Rect2(x-326,y-180,652,360)
	menu.shell(card)
	var top=card.position.y
	var left=x-W*.5
	menu.carve(h.face,"Match menu",x,top+72,42,h.PALE,1)
	h.label(h.font,"The match goes on while this is open.",x,top+104,18,menu.FAINT,1,W)
	menu.command("pause",Rect2(left,top+130,W,50),"resume","Back to the match","Esc",true)
	pair(left,top+196,["settings","settings","Settings"],["guide","guide","Field guide","?"])
	menu.rule(x,top+262,W,Color(h.BRASS,.95))
	menu.command("leave_match",Rect2(left,top+282,W,ROW),"exit","Leave match")

func pair(left,y,one,two):
	for i in 2:
		var c=[one,two][i]
		h.stone.glass.command(c[0],Rect2(left+i*(COL+GAP),y,COL,ROW),c[1],c[2],c[3] if c.size()>3 else "",false,c[4] if c.size()>4 else true)

func where():
	var parts=["The Long Tide" if g.expedition else "The Twin Gates","World %d"%g.map_seed,g.climate.label]
	if story():parts=["Mission %02d"%(g.stage_index+1),h.campaign.record().name]
	parts.append(h.stamp(g.elapsed))
	if g.testing:parts.append("Test mode")
	elif h.campaign.practice():parts.append("Practice run")
	return "  ·  ".join(parts)

func save_note(x,y):
	var a=g.archive
	var note="Saving writes your campaign checkpoint." if story() else "Saving replaces your manual save. Autosave is separate."
	var tint=h.stone.glass.FAINT
	var good=a.message.begins_with("Game saved") or a.message.begins_with("Loaded: ")
	if a.locked():
		note="Practice run. Saving and unlocks are off." if !g.testing else "Test run. Saving and unlocks are off."
		tint=h.HONEY
	elif a.writer:note="Writing the "+a.location(a.pending_slot).to_lower()+"..."
	elif a.remaining>0 and (!a.dirty() or !good and !a.message.begins_with("Recovered: ")):
		note=a.message
		tint=h.JADE if good else h.HONEY
	elif !a.can_save():
		note="Saving is unavailable. Check your save folder."
		if story() and g.atlas_log and g.atlas_log.warning!="":note=g.atlas_log.warning
		tint=h.HONEY
	elif !a.dirty():
		note="Saved: "+a.saved_line()
		tint=h.JADE
	elif a.saved_in!="":note="Last saved: "+a.saved_line()
	h.label(h.font,note,x,y,16,tint,0,W)

# --- The reading block -----------------------------------------------------

func block(r):
	var menu=h.stone.glass
	menu.well(r)
	var ids=["objective","story","keys"] if story() else ["objective","keys"]
	var wide=floorf(r.size.x/ids.size())
	h.rect(r.position.x+PAD,r.position.y+TABS,r.size.x-PAD*2,1,Color(h.BRASS,.4))
	for i in ids.size():
		var id="tab_"+ids[i]
		var box=Rect2(r.position.x+i*wide,r.position.y,wide,TABS)
		var open=tab==ids[i]
		var lit=menu.light(id,menu.hot_at(id,box))
		h.buttons.append([id,box])
		var c=box.get_center()
		var half=h.width(menu.carved,NAMES[ids[i]],17)*.5+8.
		h.label(menu.carved,NAMES[ids[i]],c.x,c.y+6,17,menu.GOLD if open else menu.FAINT.lerp(menu.LIGHT,lit),1,wide-20)
		if open:h.rect(c.x-half,box.end.y-1,half*2,3,menu.GOLD)
	var x=r.position.x+PAD
	var y=r.position.y+TABS
	match tab:
		"objective":objective(x,y,r)
		"story":h.campaign.pages.write(recap(),menu.hand,x,y+34,18,W-PAD*2,5,h.PALE,0,26.)
		"keys":key_table(x,y+27)

# What to do, how to do it and how far it is. The step of the story and the
# task in it have different names, so each one says which it is.
func objective(x,y,r):
	var menu=h.stone.glass
	var goal=current()
	menu.carve(menu.carved,goal.title,x,y+34,22,h.PALE,0,W-PAD*2)
	h.campaign.pages.write(goal.how,h.font,x,y+61,17,W-PAD*2,2,menu.TEXT,0,23.)
	var foot=Rect2(r.position.x+COL+GAP,r.end.y-ROW-PAD,COL-PAD,ROW)
	if goal.has("label"):
		h.label(menu.carved,goal.label,x,foot.position.y+17,15,menu.GOLD,0,COL-PAD-8)
		h.label(h.font,goal.state,x,foot.position.y+39,17,h.PALE,0,COL-PAD-8)
	if goal.get("place",false):menu.command("locate",foot,"locate","Show on map","Y")

func current():
	var m=h.campaign.mission
	if m:
		# In a quiet moment the banner only says to wait. This page keeps that secret.
		if m.silent():return {"title":"Wait.","how":""}
		var plain=m.plain_task()
		if plain!="":return {"title":plain,"how":m.hint(),"label":"Story step","state":m.headline(),"place":true}
		return {"title":m.headline(),"how":m.hint(),"label":"Progress","state":m.progress(),"place":true}
	if g.shared:return {"title":"The last tribe standing","how":"Destroy every enemy hearth, or hold every gate for %d seconds."%int(g.tide.KEEP),
		"label":"People","state":" / ".join(g.tribes.list.map(func(t):return str(t.player_count) if t.out<.0 else "out")),"place":false}
	if g.tide:return {"title":"Hold the "+g.gates[g.tide.mark].name+" gate","how":"Hold the marked gate when the tide turns. First to 12 wins.",
		"label":"Score","state":"%d to %d"%[g.tide.score[0],g.tide.score[1]],"place":true}
	return {"title":"Hold both gates","how":"Hold both gates together for %d seconds."%int(g.GOAL),
		"label":"Progress","state":"%d of %d gates held"%[g.gates.filter(func(gate):return gate.own>0).size(),g.gates.size()]}

func recap():
	var m=h.campaign.mission
	return " ".join(h.campaign.recap_row(h.campaign.record().brief,m.route,m.phase_index()).slice(1))

# The keys most used, in two columns. The settings show the same table.
func key_table(left,y):
	var menu=h.stone.glass
	var table=[["Drag","Select units","Right-click","Attack move"],["Shift + click","Add units","Shift + right-click","Add a point"],
		["Ctrl + 1 to 9","Save group","1 to 9","Call group"],["Alt + 1 to 9","Use open page","Ctrl + right-click","Move only"],["WASD","Pan","Q / E","Turn camera"],["Space, Tab","Home, globe","F, H","Army, Navigator"],
		(["?","Field guide"] if g.state=="pause" and task()==null else ["Y","Show objective"])+["Alt + P","Test mode"]]
	for i in table.size():
		for j in 2:
			var x=left+j*251
			h.label(h.strong,table[i][2*j],x,y+i*20,15,menu.GOLD,0,140 if j else 96)
			h.label(h.font,table[i][2*j+1],x+(145 if j else 105),y+i*20,15,h.PALE,0,115)

# --- Actions ---------------------------------------------------------------

func action(id):
	if id=="locate":locate()
	elif id=="leave_match":g.lobby.ask("leave")
	elif id.begins_with("tab_"):tab=id.trim_prefix("tab_")
	else:return false
	return true

# Back to the island, with the camera on the objective.
func locate():
	var goal=task()
	if goal==null:return
	g.pause_game()
	goal.visit()

func task():
	return h.campaign.mission if h.campaign.mission else g.tide
