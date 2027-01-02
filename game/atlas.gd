extends RefCounted

# A mission is a chart, not a random match. The seed belongs to this
# index. Checkpoint schemas depend on the generation and objective revision.
const A=preload("res://catalogue.gd")
const Charts=preload("res://campaign_planets.gd")
const CHAPTERS=preload("res://voyage_lines.gd").CHAPTERS
const VERSIONS=[2,2,2,2,2,2,2,2,2,2]
var g
var book=[]
var gates={}
# Session-only level access. The chronicle stays authoritative for every
# earned unlock, checkpoint and victory, including genuine restores.
var all_missions=false

func practice_picker():
	return all_missions and (g.state=="menu" or g.trial_run)

func _init(game):
	g=game
	var unlocked_ids=[]
	for i in count():
		var row=CHAPTERS[i]
		var names=PackedStringArray()
		# The Mage comes with the mission that brings the Priests.
		for id in row[4]+(["mage"] if "mender" in row[4] else []):
			gates[id]=i
			unlocked_ids.append(id)
			names.append(A.ACTIONS[id].title)
		book.append({"index":i,"name":row[0],"mode":row[1],"brief":row[2],"goal":row[3],"ending":row[5],
			"unlocks":"   •   ".join(names),"allow":unlocked_ids.duplicate(),"seed":seed_for(i)})

static func revision(index):
	return VERSIONS[index] if index>=0 and index<VERSIONS.size() else -1

static func seed_for(index):
	return Charts.SEEDS[index] if index>=0 and index<Charts.SEEDS.size() else -1

func count():
	return CHAPTERS.size()

func entry(index):
	return book[index] if index>=0 and index<count() else {}

func unlocked(index):
	return index>=0 and index<count() and (practice_picker() or g.atlas_log.unlocked(index))

func cleared(index):
	return index>=0 and index<count() and g.atlas_log.earned(index)

func why(id):
	if g.stage_index<0 or (g.testing and g.free_play):return ""
	if id in A.LAB or id=="campfire":return ""
	var first=gates.get(id,-1)
	if first<0:return "Unavailable in this campaign"
	return "" if first<=g.stage_index else "Opens in mission %d"%(first+1)

func launch(index):
	if g.shared or g.booting or g.exit_requested or g.state not in ["menu","pause","lost","won"]:return false
	if !unlocked(index):
		g.reject("Complete the preceding mission first.")
		return false
	if g.store_id[0]=="" or g.install.check(g.store_id[1])=="":
		g.pick_dir()
		return false
	if g.stage_index>=0:g.atlas_log.before_leave()
	if !g.atlas_log.start(index,practice_picker()):return false
	if g.port and preload("res://looks.gd").on("ui_loading"):
		g.port.chapter=["MISSION %02d"%(index+1),entry(index).name,entry(index).brief]
	g.map_seed=seed_for(index)
	g.repeat_seed=true
	g.expedition=true
	g.begin()
	return true

func leave():
	if g.stage_index>=0:g.atlas_log.before_leave()
	g.stage_index=-1
	g.mission=null
	g.trial_run=false
	g.repeat_seed=false
