extends RefCounted

# One short word for everything that decides how a match runs: the version, all
# scripts, the maps and the army library. It is made from the files themselves,
# so nobody has to remember to change a number. Two games with different words
# would drift apart and never meet in a room.
const FOLDERS=["res://","res://net","res://kinds","res://spells","res://scenes"]
static var scripts=""
static var native=""

static func text(version:String,maps:String)->String:
	if scripts=="":scripts=_scripts()
	if native=="":native=_native()
	return "%s/%s/%s/%s"%[version,scripts,maps,native]

# Every script of the game, as text in the editor and packed in a build. Tests
# are left out. The order of the names is the same on every PC.
static func _scripts()->String:
	var sum=HashingContext.new()
	sum.start(HashingContext.HASH_SHA256)
	for folder in FOLDERS:
		var names=Array(DirAccess.get_files_at(folder))
		names.sort()
		for name in names:
			var path:String=folder.path_join(name)
			if name.ends_with(".tres.remap"):
				# Packed under another name in a build.
				var way=ConfigFile.new()
				if way.load(path)==OK:path=str(way.get_value("remap","path",path))
			elif name.get_extension() not in ["gd","gdc","tres"]:continue
			var bytes=FileAccess.get_file_as_bytes(path)
			sum.update((name.get_basename()+" %d\n"%bytes.size()).to_utf8_buffer())
			if !bytes.is_empty():sum.update(bytes)
	return sum.finish().hex_encode().left(12)

static func _native()->String:
	if !ClassDB.class_exists("ArmyKernel"):return "script"
	# Windows, macOS and Linux round the last digits of a sine differently, and so do two
	# kinds of processor. A match needs the same digits, so only the same systems meet.
	return OS.get_name().to_lower()+"-"+Engine.get_architecture_name()
