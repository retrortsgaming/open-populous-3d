extends RefCounted

# Hand-drawn source vectors are imported with the game. Keep GPU mipmaps
# for fractional HUD scales, e.g. 720p TV and 1440p windowed play.
const ART={
	"upwell":preload("res://sigils/upwell.svg"),
	"undertow":preload("res://sigils/undertow.svg"),
	"skyfire":preload("res://sigils/skyfire.svg"),
	"bloom":preload("res://sigils/bloom.svg"),
	"gale":preload("res://sigils/gale.svg"),
	"ward":preload("res://sigils/ward.svg"),
	"firestorm":preload("res://sigils/firestorm.svg"),
	"earthquake":preload("res://sigils/earthquake.svg"),
	"miasma":preload("res://sigils/miasma.svg"),
	"home":preload("res://sigils/home.svg"),
	"oracle":preload("res://sigils/oracle.svg"),
	"campfire":preload("res://sigils/campfire.svg"),
	"hero":preload("res://sigils/hero.svg"),
	"all":preload("res://sigils/all.svg"),
	"timber":preload("res://sigils/timber.svg"),
	"feather":preload("res://sigils/feather.svg"),
	"lodge":preload("res://sigils/lodge.svg"),
	"hall":preload("res://sigils/hall.svg"),
	"lookout":preload("res://sigils/lookout.svg"),
	"upgrade":preload("res://sigils/upgrade.svg"),
	"skiff":preload("res://sigils/skiff.svg"),
	"airship":preload("res://sigils/airship.svg"),
	"guardian":preload("res://sigils/guardian.svg"),
	"hand":preload("res://sigils/hand.svg"),
	"slinger":preload("res://sigils/slinger.svg"),
	"mender":preload("res://sigils/mender.svg"),
	"work":preload("res://sigils/work.svg"),
	"turncoat":preload("res://sigils/turncoat.svg"),
	"mage":preload("res://sigils/mage.svg"),
	"dyehouse":preload("res://sigils/dyehouse.svg"),
	"boatyard":preload("res://sigils/boatyard.svg"),
	"veil":preload("res://sigils/veil.svg"),
	"terrace":preload("res://sigils/terrace.svg"),
	"purify":preload("res://sigils/purify.svg"),
	"caldera":preload("res://sigils/caldera.svg"),
	"echo":preload("res://sigils/echo.svg"),
	"tempest":preload("res://sigils/tempest.svg"),
	"rally":preload("res://sigils/rally.svg"),
	"tsunami":preload("res://sigils/tsunami.svg"),
	"shove":preload("res://sigils/shove.svg"),
	"kinship":preload("res://sigils/kinship.svg"),
	"hornets":preload("res://sigils/hornets.svg"),
	"trance":preload("res://sigils/trance.svg"),
	"osprey":preload("res://sigils/osprey.svg"),
	"recall":preload("res://sigils/recall.svg"),
	"slack":preload("res://sigils/slack.svg"),
	"shrine":preload("res://sigils/shrine.svg"),
	"beacon":preload("res://sigils/beacon.svg")
}
# The same building under its test mode name wears the same picture.
const ALIKE={"tower":"lookout","longhouse":"hall"}
static var _icons={}
static func icons()->Dictionary:
	if _icons.is_empty():
		for key in ART:
			var tex=ART[key]
			if tex.has_method("get_image"):
				var source=tex.get_image()
				if source!=null and !source.has_mipmaps():
					source.fix_alpha_edges()
					source.generate_mipmaps()
					tex=ImageTexture.create_from_image(source)
			_icons[key]=tex
		for key in ALIKE:_icons[key]=_icons[ALIKE[key]]
	return _icons
