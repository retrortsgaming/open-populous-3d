extends RefCounted

# Small supplementary stamps for the rites, omens and village pages.
# Full-colour sigils and goldwork keep their own high-resolution surfaces.
const SIGNS=preload("res://inlay.gd").RUNES
const TONES={
	"upwell":"803d23","undertow":"174574","skyfire":"572650",
	"bloom":"2b5831","gale":"274765","ward":"253863",
	"firestorm":"90291d","earthquake":"742e20","miasma":"54233f",
	"veil":"285452","terrace":"7a4624","purify":"295f3f",
	"caldera":"90291d","echo":"253f74","tempest":"472758","rally":"7c381a","tsunami":"153f66",
	"shove":"133c69","kinship":"60341f","hornets":"793710",
	"trance":"62255f","osprey":"5d301e","recall":"285251",
	"lodge":"6c321e","hall":"783c23","lookout":"5a2916","upgrade":"285830","skiff":"163b57","airship":"493160",
	"guardian":"712e24","hand":"66361d","slinger":"2d4d2a","mender":"215846","work":"693b1a","turncoat":"4a2560","mage":"8a2a1a","dyehouse":"3b2f74","boatyard":"1d4a5e",
	"home":"42243a","hero":"42243a","all":"42243a","light":"213e84",
	"timber":"6a2b17","hearth":"a23019","people":"42243a","gate":"48233b"
}
const MARKS={
	"home":[
		".......#........",".......####.....","......*#+++.....","......###.......",
		".....#####......","....#######.....","...#########....","..###.###.###...",
		".###.#####.###..","###############.","..#.#.*#*.#.#...","..#+#.###.#+#...",
		"..#+#.#.#.#+#...","..###.#.#.###...",".#############..","................"],
	"hero":[
		".......*........","......###.......","..#....#....#...","...#..*#*..#....",
		".....#####......","....###*###.....",".#.###+++###.#..","*####++*++####*.",
		".#.###+++###.#..","....###*###.....",".....#####......","...#..*#*..#....",
		"..#....#....#...","......###.......",".......*........","................"],
	"all":[
		".......*........","......###.......",".....#####......","..##..###..##...",
		".####.###.####..",".####.....####..","..##.#####.##...",".##.#######.##..",
		"###.###+###.###.","###.##+*+##.###.","###.###+###.###.","###.#######.###.",
		".##..#####..##..",".##..#####..##..",".....#####......","................"],
	"light":[
		"....*....","...#*#...","..##*##..",".###*###.","*#**#**#*",
		".++##+++.","..++#++..","...+++...","....+...."],
	"timber":[
		".......##..",".....####*.", "...####..##","..##*##..#.",
		".###..###..","..##.##...#","..###...###",".*#*#.###..",
		"#*##*##....","#####......",".###......."],
	"hearth":[
		".....*.....",".....#*....","....###....","....###*...",
		"..*.####...",".*######*#.",".###*####*.",".###**####.",
		".##****###.","..##**###..","...#####..."],
	"people":[
		"....###....","....###....",".##.###.##.",".##.....##.",".#.#####.#.",
		"##.#####.##","##.#####.##","##.#####.##",".#..###..#.","....###...."],
	"gate":[
		".....#.....","..#######..",".##..*..##.","##..***..##","##...*...##","##.......##",
		"##.......##","##.......##","##.......##","###.....###","####...####"]
}
var h
var atlas
var sheet
var zones={}
var next=Vector2i.ZERO
var high=0
var origin=Vector2i.ZERO
var ink={}
func _init(hud,sigils):
	h=hud
	sheet=Image.create_empty(768,512,false,Image.FORMAT_RGBA8)
	for id in TONES:ink[id]=Color(TONES[id])
	for id in SIGNS:
		if sigils.has(id):continue
		icon(id,SIGNS[id])
		icon(id,SIGNS[id],true)
	for id in MARKS:
		if !sigils.has(id):icon(id,MARKS[id])
	atlas=ImageTexture.create_from_image(sheet)
	sheet=null
func reserve(id,w,h0):
	assert(!zones.has(id),"Duplicate atlas key "+id)
	if next.x+w>sheet.get_width():
		next.x=0
		next.y+=high+2
		high=0
	origin=next
	zones[id]=Rect2(next,Vector2i(w,h0))
	assert(next.y+h0<=sheet.get_height(),"Sidebar texture full")
	next.x+=w+2
	high=maxi(high,h0)
func block(x,y,w,h0,c):
	if w<=0 or h0<=0:return
	sheet.fill_rect(Rect2i(origin+Vector2i(x,y),Vector2i(w,h0)),c)
func pixel(x,y,c):
	sheet.set_pixel(origin.x+x,origin.y+y,c)
func tile(id,r,tint=Color.WHITE):
	h.brush.draw_texture_rect_region(atlas,r,zones[id],tint)
func at(id,c,w,tint=Color.WHITE):
	tile(id,Rect2((c-Vector2.ONE*w*.5).round(),Vector2.ONE*w),tint)
func icon(id,glyph,muted=false):
	var width=glyph[0].length()
	var height=glyph.size()
	var n=maxi(width,height)
	var side=n*2+4
	reserve(("dim_" if muted else "")+id,side,side)
	var base=ink[id]
	var second=Color("bd4819")
	if id in ["undertow","tsunami","tempest","echo","gale","light","ward","skiff","airship"]:second=Color("427ab4")
	if id in ["bloom","purify","upgrade","mender"]:second=Color("5d8a34")
	var edge=Color("361c31")
	for pass0 in 2:
		for y in height:
			for x in glyph[y].length():
				var ch=glyph[y][x]
				if ch==".":continue
				var ix=2+n-width+x*2
				var iy=2+n-height+y*2
				if pass0==0:
					block(ix,iy+1,2,2,Color("fff0a0") if !muted else Color("f6cc69"))
					continue
				var color=base if ch=="#" else (second if ch=="+" else Color("ffed9b"))
				if ch=="#" and (x==0 or glyph[y][x-1]=="." or y==height-1 or glyph[y+1][x]=="."):
					color=color.lerp(edge,.7)
				if muted:color=Color("966235") if ch!="*" else Color("eed082")
				block(ix,iy,2,2,color)
