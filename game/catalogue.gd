extends RefCounted

# Stable IDs are the wire format for saves, orders, cooldowns and AI. The
# decks only choose placement and shortcuts. No gameplay uses a slot.
const CORE=["upwell","undertow","skyfire","bloom","lodge","guardian","firestorm","earthquake","miasma"]
const RITES=["gale","ward","veil","terrace","purify","caldera","echo","tempest","rally","tsunami"]
const TOWN=["hand","slinger","mender","hall","lookout","upgrade","skiff","airship","work","dyehouse","turncoat","boatyard"]
const LAB=["tower","longhouse","shrine","beacon","statue","fence"]
# Deck order is presentation only. CORE and RITES also name the two
# simulation paths used by earlier seeds and regression scenarios.
const POWERS=["upwell","undertow","skyfire","bloom","gale","ward","firestorm","earthquake","miasma"]
const BOONS=["veil","terrace","purify","caldera","echo","tempest","rally","tsunami"]
const BUILD=["lodge","hall","lookout","upgrade","skiff","airship","dyehouse","boatyard"]
# Seconds until a fallen rival navigator stands at her hearth again. Ours: 14.
const RIVAL_RETURN=120.
const PEOPLE=["guardian","hand","slinger","mender","mage","work","turncoat"]
const VILLAGE=["lodge","guardian","mage"]
# The short match has no builders, boats or timber. With everything unlocked in
# test mode its village page offers all that can stand and fight there.
const VILLAGE_ALL=["lodge","guardian","tower","slinger","longhouse","mender","shrine","beacon","mage"]
static var opened=false
const OMENS=["shove","kinship","hornets","trance","osprey","recall","slack"]
const OMENS_SHORT=["shove","kinship","hornets","trance","osprey","recall"]
# Stable page numbers are used in match saves. Keep the display order
# separate to let the spell tabs sit together above settlement actions.
const DECKS=[POWERS,BOONS,BUILD,PEOPLE,OMENS]
const LABELS=["Powers","Rites","Build","Train","Omens"]
# Alt and a number take that card of the page that is open. Shift and a number
# build from any page. Numbers alone and with Ctrl are the groups of the player.
const PREFIX=["Alt + ","Alt + ","Shift + ","Alt + ","Alt + "]
# The row of numbers, by the place of the key: keyboards that need Shift for a digit
# work as well. 0 to 8, or -1.
static func digit(e)->int:
	for k in [e.physical_keycode,e.keycode]:
		if k>=KEY_1 and k<=KEY_9:return int(k-KEY_1)
	return -1
# The page a number key means, or -1 for a group. AltGr arrives as Ctrl and Alt.
static func key_page(e,open)->int:
	if e.alt_pressed:return open
	return 2 if e.shift_pressed and !e.ctrl_pressed else -1
const LONG=[0,1,4,2,3]
const SHORT=[0,1,4,2]
const EARLY_LABELS=["Powers","Rites","Village","","Omens"]
static func order(long_game):
	return LONG if long_game else SHORT
static func advance(page,long_game):
	var tabs=order(long_game)
	return tabs[(tabs.find(page)+1)%tabs.size()]
# Build 45 rows can be switched off in rules.cfg. Read once a session.
const RULED={"dyehouse":"spies","turncoat":"spies","boatyard":"boatyard","slack":"slack"}
static var pages={}
static func allowed(id)->bool:
	return !RULED.has(id) or preload("res://rules.gd").on(RULED[id])
static func shown(page):
	if !pages.has(page):pages[page]=DECKS[page].filter(func(id):return allowed(id))
	return pages[page]
static func items(page,long_game):
	if page not in order(long_game):return []
	if !long_game and page==2:return VILLAGE_ALL if opened else VILLAGE
	if !long_game and page==4:return OMENS_SHORT
	return shown(page) if page in [2,3,4] else DECKS[page]
static func page_count(long_game):
	return order(long_game).size()
static func labels(long_game):
	return LABELS if long_game else EARLY_LABELS
static func slot(id,long_game):
	for page in order(long_game):
		var pos=items(page,long_game).find(id)
		if pos>=0:return Vector2i(page,pos)
	return Vector2i(-1,-1)
# range: how far the caster stands from the aim on level ground, for both sides
# (casting.gd adds a little on a hill). ground: how far from the aim the power
# still moves the land by more than a step, the measure of keepout.gd.
const ACTIONS={
	"campfire":{"title":"Campfire","kind":"post","light":0,"cool":0.,"radius":.4,"tip":"Set a campfire on dry ground. Your group gathers to guard it. Give them a new order to leave."},
	"upwell":{"title":"Upwell","kind":"spell","light":18,"cool":2.,"radius":6.1,"range":22.,"ground":5.3,"tip":"Makes land rise from the sea, so your people can walk across. Click a gold ripple for a safe crossing."},
	"undertow":{"title":"Undertow","kind":"spell","light":16,"cool":4.,"radius":4.3,"range":17.,"ground":4.2,"tip":"Sinks land into the sea. Every boat in the ring goes down, yours too. A stranded skiff of yours floats again."},
	"skyfire":{"title":"Skyfire","kind":"spell","light":30,"cool":8.,"radius":3.3,"range":17.,"relay":true,"tip":"Lightning: 56 damage to every enemy in the ring and 1.6 s stun. Hit a lookout with it and it cannot shoot for 18 s."},
	"bloom":{"title":"Heal","kind":"spell","light":20,"cool":7.,"radius":4.2,"range":22.,"tip":"Gives up to 58 health back to all your people in the ring."},
	"lodge":{"title":"Lodge","kind":"build","light":36,"wood":14,"cool":3.,"radius":1.3,"duration":36.,"tip":"Four more beds, so you can have four more people. Build near the hearth.","quick":"Build near home. Four more beds, and free guardians come faster."},
	"guardian":{"title":"Guardian","kind":"train","light":13,"wood":3,"cool":0.,"radius":0.,"duration":12.,"tip":"Fights enemies up close. Put them in front of your archers.","quick":"Shoots enemies with a bow. Needs one free bed."},
	"firestorm":{"title":"Firestorm","kind":"spell","light":44,"cool":28.,"radius":4.8,"range":17.,"relay":true,"tip":"Burning stones fall for 4 seconds. Each one does 26 damage to every enemy it hits."},
	"earthquake":{"title":"Earthquake","kind":"spell","light":32,"cool":21.,"radius":5.4,"range":17.,"ground":4.7,"tip":"Tears the ground open. 38 damage to enemies along the crack, and they are stunned for 3.6 seconds."},
	"miasma":{"title":"Poison Cloud","kind":"spell","light":24,"cool":17.,"radius":4.,"range":17.,"relay":true,"tip":"A green cloud for 8 seconds. Enemies inside walk slower and lose 8 health every second."},
	"gale":{"title":"Gale","kind":"spell","light":22,"cool":12.,"radius":4.6,"range":17.,"tip":"A whirlwind throws enemies high into the air. It starts after one second. People under a Shield stay on the ground."},
	"ward":{"title":"Shield","kind":"spell","light":26,"cool":19.,"radius":4.5,"range":22.,"tip":"For 12 seconds your people in the ring take only half damage, and wind cannot lift them. They can still drown."},
	"veil":{"title":"Hiding Mist","kind":"spell","light":19,"cool":16.,"radius":4.8,"range":22.,"tip":"For 11 seconds enemies cannot see your people in the mist. Whoever attacks or comes close to an enemy is seen."},
	"terrace":{"title":"Flatten Land","kind":"spell","light":15,"cool":6.,"radius":4.,"range":22.,"ground":3.6,"tip":"Makes bumpy ground flat and clears away trees, bushes and rocks, so you can build there at once. You get no wood for them. Beaches and houses do not change."},
	"purify":{"title":"Purify","kind":"spell","light":14,"cool":9.,"radius":5.,"range":22.,"tip":"Takes away poison and stun from your people in the ring. Poison cannot hurt them for 8 seconds."},
	"caldera":{"title":"Volcano","kind":"spell","light":65,"cool":48.,"radius":5.2,"range":17.,"ground":5.2,"tip":"A volcano grows out of the ground and burns enemies near it 3 times, 31 damage each."},
	"echo":{"title":"Decoy","kind":"spell","light":17,"cool":17.,"radius":1.,"range":22.,"tip":"Makes a false person for 14 seconds. Enemies shoot at it and not at your people. It cannot fight or take gates."},
	"tempest":{"title":"Tempest","kind":"spell","light":39,"cool":27.,"radius":3.8,"range":17.,"tip":"A thundercloud moves away from your Navigator. It strikes the nearest enemy 6 times, 23 damage each."},
	"rally":{"title":"Rally","kind":"spell","light":25,"cool":22.,"radius":5.2,"range":22.,"tip":"Your people in the ring walk and attack faster for 13 seconds."},
	"tsunami":{"title":"Tsunami","kind":"spell","light":50,"cool":36.,"radius":5.3,"range":17.,"tip":"A big wave rolls from the sea onto the land. It hits both armies, breaks buildings, puts out fires and can sink skiffs. Stay on high ground."},
	"shove":{"title":"Shockwave","kind":"spell","light":7,"cool":3.,"radius":1.65,"range":17.,"tip":"Throws enemies away from the point you click, 13 damage. Click behind them to throw them toward you."},
	"kinship":{"title":"Call Settlers","kind":"spell","light":14,"cool":10.,"radius":3.25,"range":22.,"tip":"Free settlers in the ring join you as builders, even from far away and without a free bed. Walking up to them does the same for free.","quick":"Free settlers in the ring join you as guardians, even from far away and without a free bed. Walking up to them does the same for free."},
	"hornets":{"title":"Hornets","kind":"spell","light":23,"cool":17.,"radius":3.8,"range":17.,"tip":"Hornets chase enemies away and sting them while they run, about 21 damage each. Balloons have to land."},
	"trance":{"title":"Trance","kind":"spell","light":37,"cool":26.,"radius":3.1,"range":17.,"tip":"Up to 2 enemy fighters fight for you for 18 seconds. Then they go back."},
	"osprey":{"title":"Osprey","kind":"spell","light":62,"cool":51.,"radius":6.4,"range":17.,"tip":"A giant bird attacks enemies 6 times, 32 damage each. Every second time it lifts the enemy up and drops them dead. A Navigator is too heavy for it."},
	"recall":{"title":"Homeward","kind":"spell","light":32,"cool":24.,"radius":4.2,"range":22.,"tip":"Brings all your people in the ring back to your hearth in one second. Use it to save a group or to defend your home."},
	"slack":{"title":"Final Battle","kind":"spell","light":110,"cool":0.,"radius":3.,"range":22.,"tip":"Both armies go to one place and fight, up to 40 fighters each. The last side standing wins the match. After 2:30 the side with more health wins. Once per match, from tide 9."},
	"hand":{"title":"Builder","kind":"train","light":9,"wood":0,"cool":0.,"duration":10.,"radius":0.,"tip":"Cuts wood, builds and repairs. After 30 seconds without an order they find work by themselves. You can always train a first builder, even without a free bed."},
	"slinger":{"title":"Archer","kind":"train","light":17,"wood":5,"cool":0.,"duration":16.,"radius":0.,"hall":true,"tip":"Shoots enemies from far away. Right-click a lookout of yours to put up to four archers on it."},
	"mender":{"title":"Priest","kind":"train","light":21,"wood":6,"cool":0.,"duration":20.,"radius":0.,"hall":true,"tip":"Heals your people. When nobody is hurt, a priest can talk a nearby enemy into joining you."},
	"mage":{"title":"Mage","kind":"train","light":40,"wood":12,"cool":0.,"duration":24.,"radius":0.,"hall":true,"tip":"Throws a fireball every 5 seconds, farther than an arrow. Up to 96 damage, people near it fly away, buildings and boats catch fire. Weak up close. Only one at a time. If he falls, wait 60 seconds.","quick":"Throws a fireball every 5 seconds, farther than an arrow. Up to 96 damage, people near it fly away, lookouts and houses catch fire. Weak up close. Only one at a time. If he falls, wait 60 seconds."},
	"hall":{"title":"Hall","kind":"build","light":32,"wood":22,"cool":4.,"duration":42.,"radius":1.5,"tip":"You need it to train archers, priests and the Mage and to build balloons. Build near the hearth."},
	"lookout":{"title":"Lookout","kind":"build","light":24,"wood":15,"cool":6.,"duration":32.,"radius":.69,"tip":"A tower that shoots enemies and wolves. It holds up to four archers, who shoot farther from it. Up to four lookouts near home, and one smaller one at each gate you hold."},
	"upgrade":{"title":"Expand","kind":"upgrade","light":23,"wood":12,"cool":4.,"duration":27.,"radius":1.3,"tip":"Makes a finished lodge bigger: four more beds and stronger walls. Click the lodge first. Once per lodge."},
	"skiff":{"title":"Skiff","kind":"boat","light":18,"wood":10,"cool":9.,"radius":1.25,"tip":"Carries five people over water. Put it on open water near your shore. Then select people and right-click it."},
	"airship":{"title":"Balloon","kind":"boat","light":38,"wood":18,"cool":22.,"radius":1.1,"hall":true,"tip":"Flies over land and sea with two people. Select them and right-click the balloon to board, press U to get out. Archers in it shoot twice as far and do half again the damage while it flies."},
	"work":{"title":"Work crews","kind":"order","light":0,"cool":0.,"radius":0.,"tip":"The selected builders look for work by themselves again. With none selected, all builders do."},
	"dyehouse":{"title":"Dye house","kind":"build","light":26,"wood":14,"cool":4.,"duration":34.,"radius":1.2,"hall":true,"tip":"You need it to train spies. Build near the hearth."},
	"boatyard":{"title":"Boatyard","kind":"build","light":22,"wood":16,"cool":4.,"duration":30.,"radius":1.2,"tip":"Boats and balloons cost much less Light here, and are repaired next to it. Build on the shore near home."},
	"turncoat":{"title":"Spy","kind":"train","light":19,"wood":4,"cool":0.,"duration":16.,"radius":0.,"dye":true,"tip":"Leave a spy alone for two seconds and it wears enemy colours. Right-click an enemy house or lookout to burn it. Enemy Navigators, lookouts, patrols and spies still know who it is."},
	"tower":{"title":"Tower","kind":"lab","light":0,"cool":0.,"radius":.62,"model":"lantern","scale":2.18,"tip":"Shoots at enemies that come close. Build it on level ground. Up to four can stand at once."},
	"longhouse":{"title":"Hall","kind":"lab","light":0,"cool":0.,"radius":1.48,"model":"longhouse","scale":1.45,"tip":"A large hall for your village. It adds no beds. In this match, archers and priests train without one."},
	"shrine":{"title":"Shrine","kind":"lab","light":0,"cool":0.,"radius":1.08,"model":"sanctum","scale":2.4,"tip":"A stone temple with two spires. It decorates your village and stands more damage than a lodge."},
	"beacon":{"title":"Beacon","kind":"lab","light":0,"cool":0.,"radius":.56,"model":"beacon","scale":1.91,"tip":"A tall post with your banners. It marks a place on the island but does not shoot or claim land."},
	"statue":{"title":"Statue","kind":"lab","light":0,"cool":0.,"radius":1.1,"model":"oracle","scale":1.67},
	"fence":{"title":"Fence","kind":"lab","light":0,"cool":0.,"radius":.42,"model":"stockade","scale":.43}
}
# Timers every build 44 save carries. Newer actions start at zero when an
# older match is opened, so the list of a save must never grow past this.
const BASE44=["upwell","undertow","skyfire","bloom","lodge","guardian","firestorm","earthquake","miasma",
	"gale","ward","veil","terrace","purify","caldera","echo","tempest","rally","tsunami",
	"shove","kinship","hornets","trance","osprey","recall",
	"hand","slinger","mender","hall","lookout","upgrade","skiff","airship","work",
	"tower","longhouse","shrine","beacon","statue","fence"]
static func fresh():
	var timers={}
	for id in ACTIONS:
		if id!="campfire":timers[id]=0.
	return timers
static func shortcut(id,long_game=false):
	if id in LAB:return "F"+str(4+LAB.find(id))
	var key=slot(id,long_game)
	return PREFIX[key.x]+str(key.y+1) if key.x>=0 else ""
