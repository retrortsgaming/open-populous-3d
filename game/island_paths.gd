extends RefCounted

# AStarGrid2D owns successful route selection and tie order. Cache only the
# proof that two land masses have no route. The grid's ONLY_IF_NO_OBSTACLES
# mode means each legal diagonal can be replaced by two cardinal steps.
# This lets packed east/west runs and one north/south hop cover precisely
# the same component, including one-cell bridges and blocked corners.
const PACKETS=4096
const LIMIT=6
const FIRST=1
const LAST=1<<31
var shore:PackedInt64Array=PackedInt64Array()
var components:Array[PackedInt64Array]=[]
func _init():
	reset()

func reset():
	shore.resize(PACKETS)
	shore.fill(0)
	components.clear()

# The outer two columns and four rows are solid padding in the world nav.
# A packet is 32 east/west neighbours. 16 packets form a 512-cell row.
func packet(x:int,y:int)->int:
	return ((y+128)<<4)+((x+256)>>5)

func stamp(x:int,y:int,blocked:bool):
	var i=packet(x,y)
	var bit=1<<(x&31)
	var old=shore[i]
	var next=(old&~bit) if blocked else (old|bit)
	if old!=next:
		shore[i]=next
		components.clear()

func open(cell:Vector2i)->bool:
	return shore[packet(cell.x,cell.y)]&(1<<(cell.x&31))!=0

func blocked(a:Vector2i,b:Vector2i)->bool:
	if components.is_empty():return false
	var i:int=packet(a.x,a.y)
	var j:int=packet(b.x,b.y)
	var sa:int=1<<(a.x&31)
	var sb:int=1<<(b.x&31)
	for region in components:
		var first:bool=(region[i]&sa)!=0
		var second:bool=(region[j]&sb)!=0
		if first or second:return first!=second
	return false

# Also runs on a worker (build_glow.gd), so every value has its type, see plots.gd.
func remember(origin:Vector2i):
	var source:int=packet(origin.x,origin.y)
	var seed:int=1<<(origin.x&31)
	if (shore[source]&seed)==0:return
	for region in components:
		if region[source]&seed:return
	var reached:PackedInt64Array=PackedInt64Array()
	reached.resize(PACKETS)
	var stack:Array[int]=[source]
	reached[source]=seed
	while not stack.is_empty():
		var i:int=stack.pop_back()
		var row:int=reached[i]
		var east:int=shore[i]
		# A single run of set bits is entirely reachable from any
		# admitted bit. Adding its lowest bit carries past the last one.
		if row==east or (east & (east+(east & -east)))==0:
			row=east
		else:
			var west:int=east
			var step:int=1
			while step<32:
				row|=((row<<step)&east)|((row>>step)&west)
				east&=east<<step
				west&=west>>step
				step<<=1
		reached[i]=row
		# Enter adjacent rows only through open, newly reached bits.
		var fresh:int=row&shore[i-16]&~reached[i-16]
		if fresh:
			reached[i-16]|=fresh
			stack.append(i-16)
		fresh=row&shore[i+16]&~reached[i+16]
		if fresh:
			reached[i+16]|=fresh
			stack.append(i+16)
		if row&FIRST and shore[i-1]&LAST and (reached[i-1]&LAST)==0:
			reached[i-1]|=LAST
			stack.append(i-1)
		if row&LAST and shore[i+1]&FIRST and (reached[i+1]&FIRST)==0:
			reached[i+1]|=FIRST
			stack.append(i+1)
	if components.size()>=LIMIT:components.pop_front()
	components.append(reached)
