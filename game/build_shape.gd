extends RefCounted
# From the cells where a building may stand to a drawing: the distance from the
# edge in metres, more than zero inside, for the outline globe.gdshader draws on
# the ground (build_light.gdshaderinc). Runs on a worker thread (build_glow.gd).
# Specks nobody could aim at are left out and steps become smooth curves. Holes are
# cut out as they are, so the drawing does not promise more than the rules do. Only
# a single cell is closed: there the ring at the pointer says no.
const REACH=2.5     # metres the distance is known for, on both sides
const NONE=1000
const HOLE=2        # a hole with fewer cells than this is closed
const SMALL=24      # and one with fewer than this gets a faint line

# How many cells the nearest cell with this value is away, up to `most` cells.
static func away(cells:PackedByteArray,want:int,w:int,h:int,most:int)->PackedFloat32Array:
	var row:PackedInt32Array=PackedInt32Array()
	row.resize(w*h)
	for y in h:
		var d:int=NONE
		var i:int=y*w
		for x in w:
			d=0 if cells[i]==want else d+1
			row[i]=d
			i+=1
		d=NONE
		for x in w:
			i-=1
			d=0 if cells[i]==want else d+1
			if d<row[i]:row[i]=d
	var out:PackedFloat32Array=PackedFloat32Array()
	out.resize(w*h)
	var limit:int=most*most
	for y in h:
		var up:int=mini(most,y)
		var down:int=mini(most,h-1-y)
		for x in w:
			var i:int=y*w+x
			var r:int=row[i]
			var best:int=mini(limit,r*r)
			var k:int=1
			while k*k<best:
				if k<=up:
					r=row[i-k*w]
					best=mini(best,r*r+k*k)
				if k<=down:
					r=row[i+k*w]
					best=mini(best,r*r+k*k)
				k+=1
			out[i]=sqrt(float(best))
	return out

# Patches of this value with fewer cells than `least` change to the other value.
static func sweep(cells:PackedByteArray,want:int,w:int,h:int,least:int)->PackedByteArray:
	var seen:PackedByteArray=PackedByteArray()
	seen.resize(w*h)
	for start in w*h:
		if seen[start] or cells[start]!=want:continue
		seen[start]=1
		var patch:PackedInt32Array=PackedInt32Array([start])
		var next:int=0
		while next<patch.size():
			var i:int=patch[next]
			next+=1
			var x:int=i%w
			if x>0 and !seen[i-1] and cells[i-1]==want:
				seen[i-1]=1
				patch.append(i-1)
			if x<w-1 and !seen[i+1] and cells[i+1]==want:
				seen[i+1]=1
				patch.append(i+1)
			if i>=w and !seen[i-w] and cells[i-w]==want:
				seen[i-w]=1
				patch.append(i-w)
			if i<w*(h-1) and !seen[i+w] and cells[i+w]==want:
				seen[i+w]=1
				patch.append(i+w)
		if patch.size()<least:
			for i in patch:cells[i]=1-want
	return cells

# `open` is n x n cells of a quarter metre, `box` the part that can be free.
# Red: metres from the edge. Green: how strong the outline is there, a hole of a
# few cells only gets a faint one.
static func field(open:PackedByteArray,n:int,box:Rect2i)->Image:
	var all:PackedFloat32Array=PackedFloat32Array()
	all.resize(n*n*2)
	for i in n*n:
		all[i*2]=-REACH
		all[i*2+1]=1.
	var area:Rect2i=box.grow(12).intersection(Rect2i(0,0,n,n)) if box.has_area() else Rect2i()
	var w:int=area.size.x
	var h:int=area.size.y
	var raw:PackedByteArray=PackedByteArray()
	raw.resize(w*h)
	for y in h:
		for x in w:raw[y*w+x]=int(open[(area.position.y+y)*n+area.position.x+x]!=0)
	var count:int=raw.count(1)
	if count and w>6 and h>6:
		# First with soft corners. Where that loses too much, a strip of shore or the
		# last few places there are, closer along the cells.
		var part:PackedFloat32Array=PackedFloat32Array()
		var kept:PackedByteArray=PackedByteArray()
		var sigma:float=.0
		var inset:float=.0 # metres the outline keeps inside
		for step:Array in [[.62,8,HOLE,.28,.035],[.42,3,HOLE,.40,.02]]:
			var cells:PackedByteArray=sweep(raw.duplicate(),0,w,h,step[2])
			sigma=step[0]
			inset=step[4]
			part.resize(w*h)
			for i in w*h:part[i]=float(cells[i])
			part=smooth(smooth(part,1,w,h,sigma),w,w,h,sigma)
			kept.resize(w*h)
			for i in w*h:
				# The line never passes the middle of a cell that is refused.
				if !cells[i]:part[i]=minf(part[i],step[3])
				kept[i]=int(part[i]>=.5)
			kept=sweep(kept,1,w,h,step[1])
			var seen:int=0
			for i in w*h:seen+=int(kept[i] and raw[i])
			if seen>=count*.8:break
		var inside:PackedFloat32Array=away(kept,0,w,h,11)
		var beyond:PackedFloat32Array=away(kept,1,w,h,11)
		var solid:PackedByteArray=sweep(kept.duplicate(),0,w,h,SMALL)
		var bold:PackedFloat32Array=PackedFloat32Array()
		bold.resize(w*h)
		bold.fill(1.)
		for y in range(3,h-3):
			for x in range(3,w-3):
				if kept[y*w+x] or !solid[y*w+x]:continue
				for dy in range(-3,4):
					for dx in range(-3,4):bold[(y+dy)*w+x+dx]=.0
		bold=smooth(smooth(bold,1,w,h,1.),w,w,h,1.)
		for y in range(3,h-3):
			for x in range(3,w-3):
				var i:int=y*w+x
				var far:float=inside[i]-beyond[i]+(-.5 if kept[i] else .5)
				# Close to the edge the share itself says how far it is, finer than a cell.
				var m:float=part[i]
				if m>.02 and m<.98 and (m>=.5)==bool(kept[i]):far=lerpf(probit(m)*sigma,far,smoothstep(.8,2.2,absf(far)))
				var at:int=((area.position.y+y)*n+area.position.x+x)*2
				all[at]=clampf(far*.25-inset,-REACH,REACH)
				all[at+1]=bold[i]
	var image:Image=Image.create_from_data(n,n,false,Image.FORMAT_RGF,all.to_byte_array())
	image.convert(Image.FORMAT_RGH)
	return image

# How many standard deviations a share of the normal curve is away from its middle.
static func probit(share:float)->float:
	var t:float=sqrt(-2.*log(minf(share,1.-share)))
	t-=(2.30753+.27061*t)/(1.+.99229*t+.04481*t*t)
	return t if share>.5 else -t

static func smooth(d:PackedFloat32Array,step:int,w:int,h:int,sigma:float)->PackedFloat32Array:
	var a:float=exp(-.5/(sigma*sigma))
	var b:float=exp(-2./(sigma*sigma))
	var c:float=exp(-4.5/(sigma*sigma))
	var all:float=1./(1.+2.*(a+b+c))
	var out:PackedFloat32Array=d.duplicate()
	for y in range(3,h-3):
		for x in range(3,w-3):
			var i:int=y*w+x
			out[i]=(d[i]+(d[i-step]+d[i+step])*a+(d[i-2*step]+d[i+2*step])*b+(d[i-3*step]+d[i+3*step])*c)*all
	return out
