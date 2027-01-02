extends RefCounted
# Build 45 gameplay switchboard, the twin of looks.gd. Each rule here adds
# something to play. Turn one off and the match runs as build 44 did.
#   rules.cfg beside the player (or in the user folder):
#     [rules]
#     vigils=false
# Tests may pass rule_off=vigils,slack or rule_only=vigils or rule_off=all.
const ROWS={
	"spies":["Spies","Spies dress like the enemy and set houses on fire"],
	"boatyard":["Boatyard","Cheaper craft and repairs at a yard on the shore"],
	"company":["Company strip","Counts by kind for a mixed selection"],
	"vigils":["Stones to capture","Kneel at a stone for free spells, a new spell or lightning"],
	"stores":["Saved spells","Free spells from stones, and spells you save for later"],
	"passage":["Navigator returns","She comes back after 14 s. Who beats her takes some Light"],
	"slack":["Final Battle","A spell from the Song House: both armies fight, the winner wins"],
	"cells":["Prisons","Free the prisoners and they join you"],
	"cradle":["Rest at home","People at a lodge heal, and a new builder comes for free"]
}
const Looks=preload("res://looks.gd")
static var table={}
static var ready=false
static var imposed=false # the host's rules, for one match with other people

static func boot():
	ready=true
	for id in ROWS:table[id]=true
	var cfg=ConfigFile.new()
	for path in ["user://rules.cfg",OS.get_executable_path().get_base_dir().path_join("rules.cfg")]:
		if cfg.load(path)!=OK or !cfg.has_section("rules"):continue
		for id in cfg.get_section_keys("rules"):
			if table.has(id):table[id]=bool(cfg.get_value("rules",id))
	var args=OS.get_cmdline_user_args()
	if !args.has("--test-run"):return
	for v in args:
		if v.begins_with("rule_off="):
			for id in v.substr(9).split(","):
				if id=="all":
					for k in table:table[k]=false
				elif table.has(id):table[id]=false
		elif v.begins_with("rule_only="):
			var keep=v.substr(10).split(",")
			for k in table:table[k]=k in keep

# The rules of the host replace those of this PC until the match is over.
# Slack Water, the kneeling stones, the Sea Cells and the spies know two sides
# only and stay off.
static func impose(rules:Dictionary):
	boot()
	imposed=true
	for id in table:table[id]=bool(rules.get(id,true))
	for id in ["slack","vigils","cells","spies"]:table[id]=false
	Looks.pinned=["boats_built","groves"]
	load("res://stride.gd").even=true
	load("res://catalogue.gd").pages={} # the pages of the panel leave out what is off

static func release():
	if imposed:
		boot()
		Looks.pinned=[]
		load("res://stride.gd").even=false
		load("res://catalogue.gd").pages={}
	imposed=false

static func on(id:String)->bool:
	if !ready:boot()
	return table.get(id,false)
