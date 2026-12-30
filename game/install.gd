extends RefCounted

const PRODUCT="1207659027"
const APP="2616430"
const HIVES=["HKLM\\SOFTWARE\\WOW6432Node","HKLM\\SOFTWARE","HKCU\\SOFTWARE"]
var checked=[]
# Another program may pass a list of local drives. Without one, every drive
# letter is allowed.
var volumes=OS.get_environment("OPENPOPULOUS_LOCAL_VOLUMES") if OS.get_environment("OPENPOPULOUS_NATIVE")=="1" and OS.has_environment("OPENPOPULOUS_LOCAL_VOLUMES") else ""

static func volume_allowed(path:String,letters:String)->bool:
	return !path.is_empty() and (letters.is_empty() or path[0].to_upper() in letters)

func registry(key:String,property:String)->String:
	var lines=[]
	if OS.get_name()!="Windows":return ""
	var reg=OS.get_environment("SystemRoot").path_join("System32/reg.exe")
	# Missing keys are normal. Collect reg.exe diagnostics without opening a console.
	if OS.execute(reg,["query",key,"/v",property],lines,true,false)!=0 or lines.is_empty():return ""
	for line in str(lines[0]).split("\n"):
		var field=line.find("REG_SZ")
		if field>=0:return line.substr(field+6).strip_edges().replace("\\","/")
	return ""

static func metadata(path:String)->String:
	if !FileAccess.file_exists(path):return ""
	var f=FileAccess.open(path,FileAccess.READ)
	if f==null or f.get_length()>4194304:return ""
	return f.get_as_text()

# Steam writes quoted KeyValues. Older library files may use bare numbers.
# Match named fields only in their own object, never in a
# comment, nested depot, or sibling. Duplicate keys make the object ambiguous.
static func key_values(doc:String,numbered=false)->Dictionary:
	doc=doc.trim_prefix("\ufeff")
	var root={}
	var node=root
	var parents=[]
	var key=""
	var i=0
	while i<doc.length():
		var c=doc[i]
		i+=1
		if c in [" ","\t","\n","\r"]:continue
		if c=="/" and i<doc.length() and doc[i]=="/":
			i=doc.find("\n",i)
			if i==-1:break
		elif numbered and key.is_empty() and c in "0123456789":
			var first=i-1
			while i<doc.length() and doc[i] in "0123456789":i+=1
			key=doc.substr(first,i-first)
			if node.has(key):return {}
		elif c=="{":
			if key.is_empty() or parents.size()>=24:return {}
			parents.append(node)
			node[key]={}
			node=node[key]
			key=""
		elif c=="}":
			if !key.is_empty() or parents.is_empty():return {}
			node=parents.pop_back()
		elif c=='"':
			var start=i
			while true:
				i=doc.find('"',i)
				if i==-1:return {}
				var j=i
				while j>start and doc[j-1]=="\\":j-=1
				if (i-j)%2==0:break
				i+=1
			var token=doc.substr(start,i-start).replace("\\\\","\\").replace('\\"','"')
			i+=1
			if key.is_empty():
				key=token.to_lower()
				if key.is_empty() or node.has(key):return {}
			else:
				node[key]=token
				key=""
		else:return {}
	if !key.is_empty() or !parents.is_empty():return {}
	return root

static func safe_name(leaf:String)->bool:
	if leaf.is_empty() or leaf in [".",".."] or leaf!=leaf.strip_edges() or leaf.ends_with("."):return false
	# A literal percent is legal on Windows. Do not expand variables from a folder name.
	if !leaf.replace("%","_").is_valid_filename():return false
	for i in leaf.length():
		if leaf.unicode_at(i)<32:return false
	var base=leaf.get_slice(".",0).strip_edges().to_upper()
	if base in ["CON","AUX","PRN","NUL","CONIN$","CONOUT$"]:return false
	return !(base.length()==4 and base.left(3) in ["COM","LPT"] and base[3] in "0123456789¹²³")

static func local_path(path:String)->String:
	path=path.replace("\\","/")
	if OS.get_name()!="Windows":
		# macOS and Linux: any absolute folder the player points at.
		if path.begins_with("~/"):path=OS.get_environment("HOME").path_join(path.substr(2))
		if !path.begins_with("/") or path.length()<3 or path.contains("/../"):return ""
		return path.trim_suffix("/")
	if path.length()<3 or path.substr(1,2)!=":/" or path[0].to_upper() not in "ABCDEFGHIJKLMNOPQRSTUVWXYZ":return ""
	if path.length()>3:path=path.trim_suffix("/")
	for part in path.substr(3).split("/",true):
		if path.length()>3 and !safe_name(part):return ""
	return path

static func add_path(paths:Array,path:String):
	var local=local_path(path)
	if local.is_empty():return
	for p in paths:
		if p.nocasecmp_to(local)==0:return
	paths.append(local)

static func libraries(doc:String)->Array:
	var rows=key_values(doc,true).get("libraryfolders")
	var paths=[]
	if rows is Dictionary:
		for id in rows:
			if !id.is_valid_int() or id.begins_with("-") or id.begins_with("+"):continue
			var value=rows[id]
			if value is Dictionary:value=value.get("path")
			if value is String:add_path(paths,value)
	return paths

static func steam_entry(doc:String)->String:
	var root=key_values(doc)
	var state=root.get("appstate")
	if root.size()!=1 or !(state is Dictionary):return ""
	var id=state.get("appid")
	var flags=state.get("stateflags")
	if !(id is String) or !(flags is String) or id!=APP or flags!="4":return ""
	var leaf=state.get("installdir")
	if !(leaf is String) or !safe_name(leaf):return ""
	return leaf

static func steam_matches(doc:String,dir:String)->bool:
	var path=local_path(dir)
	if path.is_empty():return false
	var common=path.get_base_dir()
	if common.get_file().to_lower()!="common" or common.get_base_dir().get_file().to_lower()!="steamapps":return false
	var leaf=steam_entry(doc)
	return !leaf.is_empty() and leaf.nocasecmp_to(path.get_file())==0

static func app_document(apps:String)->String:
	return metadata(apps.path_join("appmanifest_"+APP+".acf"))

# The discs of 1998 did not care about capitals. Linux does: look each part up.
static func on_disk(path:String)->String:
	if FileAccess.file_exists(path) or OS.get_name()=="Windows":return path
	var at="/"
	for part in path.trim_prefix("/").split("/",false):
		var next=at.path_join(part)
		if !DirAccess.dir_exists_absolute(next) and !FileAccess.file_exists(next):
			var dir=DirAccess.open(at)
			if dir==null:return path
			for other in Array(dir.get_directories())+Array(dir.get_files()):
				if other.nocasecmp_to(part)==0:
					next=at.path_join(other)
					break
		at=next
	return at

func large(path:String,size:int):
	path=on_disk(path)
	if !FileAccess.file_exists(path):return false
	var f=FileAccess.open(path,FileAccess.READ)
	return f!=null and f.get_length()>size

# Windows retail installation. The discovery paths are hints only. Recognize
# the actual local data, including an installation restored after reinstalling
# Windows. Only check installed files, never run the installer or read license keys.
const LEVEL_HEADER_BYTES=616
const LEVEL_DATA_BYTES=192137
const BULLFROG="\\Bullfrog Productions Ltd\\Populous: The Beginning"
const VISUAL_DATA=[
	["data/GLOBEBAK.DAT",307200,"c56cc464f5bfd3c7b1f7628a144dddb352bc2e680f6ea517aa0f35ab70f026aa"],
	["data/HSPR0-0.DAT",1471487,"62e5cc915a16302670027bac9535f6b90f00e38694575294418dcefb04394655"],
	["data/hfx0-0.dat",1094550,"681eb1734fd73f86a6a52a8540415ec69a241a378161b60e9c9da1263d4ee0bf"]
]
const CAMPAIGN_DATA=[
	["levels/levl2001.dat",192137,"97cdb6e170f68b462b5b36c42c99a598b0466e0131a105f30612f50d7f16e40c"],
	["levels/levl2013.dat",192137,"5ad694a1f60e0df174ef300fb763d5fc1c48f4b520d1a743bdb1a4b930fc9c3f"],
	["levels/levl2025.dat",192137,"6cc14078875a74383139e43af4f8e5ceea7b300347fbe0396e6faa6e6f8a4a4b"]
]

static func retail_join(drive:String,folder:String)->String:
	drive=drive.strip_edges().replace("\\","/").trim_suffix("/")
	folder=folder.strip_edges().replace("\\","/")
	if drive.length()==1:drive+=":"
	if drive.length()!=2 or drive[1]!=":" or drive[0].to_upper() not in "ABCDEFGHIJKLMNOPQRSTUVWXYZ":return ""
	if folder.is_empty() or folder.begins_with("//"):return ""
	return local_path(drive+"/"+folder.trim_prefix("/"))

static func retail_hints(fields:PackedStringArray)->Array:
	var paths=[]
	if fields.size()%3!=0:return paths
	for i in range(0,fields.size(),3):
		add_path(paths,fields[i])
		add_path(paths,fields[i+2])
		add_path(paths,retail_join(fields[i+1],fields[i+2]))
	return paths

func retail_candidates()->Array:
	var paths=[]
	if OS.get_environment("OPENPOPULOUS_NATIVE")=="1":
		paths=retail_hints(OS.get_environment("OPENPOPULOUS_RETAIL").split("|",true))
	else:
		for hive in HIVES:
			var key=hive+BULLFROG
			add_path(paths,registry(key,"InstallPath"))
			var folder=registry(key,"InstallDirectory")
			add_path(paths,folder)
			if !folder.is_empty():add_path(paths,retail_join(registry(key,"InstallDrive"),folder))
	for name in ["ProgramFiles(x86)","ProgramFiles","ProgramW6432"]:
		var program=OS.get_environment(name)
		if !program.is_empty():add_path(paths,program.path_join("Bullfrog/Populous"))
	# Avoid guessing drive letters in direct editor launches with no volume list.
	for letter in volumes:
		add_path(paths,letter+":/Bullfrog/Populous")
	for drive in drives():
		for folder in ["Program Files (x86)/Bullfrog/Populous","Program Files/Bullfrog/Populous","Bullfrog/Populous"]:add_path(paths,drive.path_join(folder))
	return paths

func matches_stock(dir:String,files:Array)->int:
	var count=0
	for entry in files:
		var file=on_disk(dir.path_join(entry[0]))
		# Only hash small known-size data, never large or arbitrary files.
		if !FileAccess.file_exists(file):continue
		var f=FileAccess.open(file,FileAccess.READ)
		if f==null or f.get_length()!=entry[1]:continue
		f.close()
		if FileAccess.get_sha256(file)==entry[2]:count+=1
	return count

# All 25 originals have the same baseline record sizes. Larger records may
# include extra data. A partial set or truncated mission is not a full install.
func campaign_complete(dir:String)->bool:
	for i in range(2001,2026):
		var stem=dir.path_join("levels/levl%d"%i)
		if !large(stem+".hdr",LEVEL_HEADER_BYTES-1) or !large(stem+".dat",LEVEL_DATA_BYTES-1):return false
	return true

static func stock_evidence(visual:int,missions:int)->bool:
	return visual>0 and missions>0 and visual+missions>=3

func retail_layout(dir:String)->bool:
	if !(large(dir+"/Sound/Soundd2.sdt",5000000) or large(dir+"/Sound/Soundd2low.sdt",5000000)):return false
	if !campaign_complete(dir):return false
	var art=matches_stock(dir,VISUAL_DATA)
	return art>0 and stock_evidence(art,matches_stock(dir,CAMPAIGN_DATA))

static func steam_location(path:String)->bool:
	var parent=path.get_base_dir()
	return parent.get_file().to_lower()=="common" and parent.get_base_dir().get_file().to_lower()=="steamapps"

func check(dir:String,expected:String="")->String:
	var path=local_path(dir)
	if path.length()<=3 or !volume_allowed(path,volumes):return ""
	checked.append(path)
	if !(large(path+"/D3DPopTB.exe",1400000) or large(path+"/popTB.exe",1400000)):return ""
	if !large(path+"/levels/levl2001.dat",80000):return ""
	var gog=path+"/goggame-"+PRODUCT
	var store_file=FileAccess.file_exists(gog+".info")
	var steam=steam_location(path)
	if large(path+"/Sound/Soundd2.sdt",5000000):
		if store_file and expected in ["","GOG"]:
			var data=JSON.parse_string(metadata(gog+".info").trim_prefix("\ufeff"))
			if data is Dictionary and str(data.get("gameId",""))==PRODUCT:return "GOG"
		if steam and expected in ["","Steam"] and steam_matches(app_document(path.get_base_dir().get_base_dir()),path):return "Steam"
	# Never reinterpret a failed digital-store check as retail.
	if expected not in ["","CD"] or store_file or steam or FileAccess.file_exists(gog+".hashdb") or FileAccess.file_exists(gog+".script") or FileAccess.file_exists(path+"/gog.ico") or FileAccess.file_exists(path+"/installscript.vdf"):return ""
	if retail_layout(path):return "CD"
	return ""

# Mac and Linux players keep the Windows game in a bottle: a folder that holds
# a small Windows drive. Only the usual places are read.
const BOTTLES={
	"macOS":["~/Library/Application Support/CrossOver/Bottles"],
	"Linux":["~/.cxoffice","~/Games","~/Games/Heroic/Prefixes","~/Games/Heroic/Prefixes/default","~/.local/share/bottles/bottles"]}

static func folders(path:String)->Array:
	var dir=DirAccess.open(path) if DirAccess.dir_exists_absolute(path) else null
	if dir==null:return []
	dir.include_hidden=true
	var names=Array(dir.get_directories())
	names.sort()
	return names.filter(func(leaf):return !dir.is_link(leaf))

static func bottle_drives(places:Array)->Array:
	var drives=[]
	for place in places:
		for leaf in folders(place):
			var drive=place.path_join(leaf).path_join("drive_c")
			if DirAccess.dir_exists_absolute(drive):drives.append(drive)
	return drives

static func drives()->Array:
	var home=OS.get_environment("HOME")
	if OS.get_name()=="Windows" or home.is_empty():return []
	var found=bottle_drives(BOTTLES.get(OS.get_name(),[]).map(func(place):return home.path_join(place.trim_prefix("~/"))))
	var plain=home.path_join(".wine/drive_c")
	if DirAccess.dir_exists_absolute(plain):found.append(plain)
	return found

# GOG lets the player name the folder, so look at each game beside it.
static func bottle_gog(drive:String)->Array:
	var paths=[]
	for shelf in ["GOG Games","Program Files (x86)/GOG Galaxy/Games","Program Files/GOG Galaxy/Games","Program Files (x86)/GOG.com","Program Files (x86)","Program Files"]:
		for leaf in folders(drive.path_join(shelf)):add_path(paths,drive.path_join(shelf).path_join(leaf))
	for leaf in folders(drive):add_path(paths,drive.path_join(leaf))
	return paths

# A player may point at the folder around the game, or at one inside it.
func look_around(dir:String)->Array:
	var root=local_path(dir)
	if root.is_empty():return ["",""]
	var up=root
	for step in 3:
		var store=check(up)
		if store!="":return [store,up]
		if up.get_base_dir()==up:break
		up=up.get_base_dir()
	var row=[root]
	var seen=0
	for depth in 6:
		var next=[]
		for at in row:
			for leaf in folders(at):
				seen+=1
				if seen>4000:return ["",""]
				var path=at.path_join(leaf)
				var store=check(path)
				if store!="":return [store,path]
				next.append(path)
		row=next
	return ["",""]

func steam_candidates(report=null)->Array:
	var clients=[]
	var games=[]
	if OS.get_environment("OPENPOPULOUS_NATIVE")=="1":
		# An older caller passes only the single HKCU hint.
		add_path(clients,OS.get_environment("OPENPOPULOUS_STEAM"))
		for p in OS.get_environment("OPENPOPULOUS_STEAM_ROOTS").split("|",false):add_path(clients,p)
		for p in OS.get_environment("OPENPOPULOUS_STEAM_GAMES").split("|",false):add_path(games,p)
	else:
		var user="HKCU\\SOFTWARE\\Valve\\Steam"
		add_path(clients,registry(user,"SteamPath"))
		var exe=registry(user,"SteamExe")
		if exe.get_file().to_lower()=="steam.exe":add_path(clients,exe.get_base_dir())
		for hive in HIVES:
			add_path(clients,registry(hive+"\\Valve\\Steam","InstallPath"))
			add_path(games,registry(hive+"\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\Steam App "+APP,"InstallLocation"))
	for name in ["ProgramFiles(x86)","ProgramFiles"]:
		var program=OS.get_environment(name)
		if !program.is_empty():add_path(clients,program.path_join("Steam"))
	if OS.get_name()!="Windows":
		for folder in ["~/.steam/steam","~/.local/share/Steam","~/.var/app/com.valvesoftware.Steam/.local/share/Steam","~/Library/Application Support/Steam"]:add_path(clients,folder)
		for drive in drives():
			for folder in ["Program Files (x86)/Steam","Program Files/Steam"]:add_path(clients,drive.path_join(folder))
	var roots=clients.duplicate()
	var catalogs=0
	var parsed=0
	for client in clients:
		if !volume_allowed(client,volumes):continue
		var first=""
		for vdf in ["steamapps/libraryfolders.vdf","config/libraryfolders.vdf"]:
			var text=metadata(client.path_join(vdf))
			if text.is_empty() or text==first:continue
			first=text
			catalogs+=1
			var paths=libraries(text)
			if !paths.is_empty():parsed+=1
			for root in paths:add_path(roots,root)
	if report is Dictionary:
		report.catalogs=catalogs
		report.parsed=parsed
		report.hints=roots.size()
		report.uninstall=games.size()
	for root in roots:
		if !volume_allowed(root,volumes):continue
		var apps=root.path_join("steamapps")
		var leaf=steam_entry(app_document(apps))
		if !leaf.is_empty():add_path(games,apps.path_join("common").path_join(leaf))
	return games

# Store only a user-picked location in the player's versioned profile.
# Its files and metadata must pass check() again on every launch and match.
# Why a chosen folder was not enough, in words for the player.
static func lacking(dir:String)->String:
	var names:Array=[]
	for leaf in DirAccess.get_files_at(dir):names.append(leaf.to_lower())
	var parts:Array=[]
	for leaf in DirAccess.get_directories_at(dir):parts.append(leaf.to_lower())
	if "d3dpoptb.exe" in names or "poptb.exe" in names:
		if "levels" in parts and "sound" in parts:return "Some files of the original game are missing in there. Please install it again, then choose the folder."
		return "The exe alone is not enough. Choose the whole installed folder, with levels and Sound in it."
	for leaf in names:
		if leaf.begins_with("setup") and leaf.ends_with(".exe"):return "That is only the setup file. Install the original game first, then choose the folder it went into."
	return "The original game is not installed in there. Choose the folder with D3DPopTB.exe, levels and Sound."

func select_folder(dir:String,bank)->Array:
	var hit=look_around(dir)
	var store=hit[0]
	var root=hit[1]
	if store=="":return ["",""]
	if bank and bank.write_enabled and !bank.diagnostic:
		var records=bank.scan("location")
		var result=bank.publish("location",{"folder":root,"store":store},records[0] if !records.is_empty() else {})
		if result.has("error"):push_warning("The selected game folder could not be remembered.")
	return [store,root]

static func gog_hints(first:String,others:String)->Array:
	var paths=[]
	add_path(paths,first)
	for folder in others.split("|",false):add_path(paths,folder)
	return paths

func gog_candidates()->Array:
	var paths=[]
	if OS.get_environment("OPENPOPULOUS_NATIVE")=="1":
		paths=gog_hints(OS.get_environment("OPENPOPULOUS_GOG"),OS.get_environment("OPENPOPULOUS_GOG_GAMES"))
	else:
		for root in HIVES:
			for hint in [["\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\"+PRODUCT+"_is1","InstallLocation"],["\\GOG.com\\Games\\"+PRODUCT,"path"]]:
				add_path(paths,registry(root+hint[0],hint[1]))
	for folder in ["C:/GOG Games/Populous 3","D:/GOG Games/Populous 3","E:/GOG Games/Populous 3"]:
		add_path(paths,folder)
	for drive in drives():
		for folder in bottle_gog(drive):add_path(paths,folder)
	return paths

func find_game(bank=null):
	if bank and bank.write_enabled and !bank.diagnostic:
		for record in bank.scan("location"):
			var data=record.get("data",{})
			var dir=data.get("folder")
			var expected=data.get("store","")
			if !(dir is String) or expected not in ["","GOG","Steam","CD"]:continue
			var chosen=check(dir,expected)
			if chosen!="":return [chosen,dir]
	for p in gog_candidates():
		if check(p,"GOG")=="GOG":return ["GOG",p]
	for p in steam_candidates():
		if check(p,"Steam")=="Steam":return ["Steam",p]
	for p in retail_candidates():
		if check(p,"CD")=="CD":return ["CD",p]
	return ["",""]
