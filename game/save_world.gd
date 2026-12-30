extends RefCounted

# Capture deterministic terrain as native single-channel image bytes. This
# preserves coastal thresholds, interrupted sculpt operations and footprints.
# Instanced props are addressed by their seeded order, never GPU instance IDs.
const ROOTS=["phase","timer","fault_age","revision","edits","occupied"]
const SHADERS=["fault_axis","heat","bridge_axis","formed","clock","sites","site_count"]
const WEATHER=["state","sim_state","sim_dusk","sim_erupt","sim_spring","sim_storm","strength","storm","dusk","spring","erupt","override_weather",
	"phase","embers_time","tower_tick","ground_rev","flash","had_snow","time","scout_fade"]
const CAMPS=["wood","beds","halls","wood_in","harms","spent","next_site","job_tick",
	"show_lots","selected","warn_time","hand_count","crew_marks","last_delivered",
	"red_health","last_rev","ui_tick","finished","healed"]
var g

func _init(game):
	g=game

func keys(node,names):
	var data={}
	for key in names:
		var v=node.get(key)
		if v is Dictionary or v is Array:v=v.duplicate(true)
		data[key]=v
	return data

func put(node,data,names):
	for key in names:
		if data.has(key):node.set(key,data[key])

func pure(value):
	return preload("res://safe_slot.gd").detached(value)

func record(fields):
	# A native recursive Dictionary copy avoids interpreting one assignment
	# per field in GDScript. Strip references, including nested scene links.
	var result=fields.duplicate(true)
	for key in fields:
		match typeof(fields[key]):
			TYPE_RID,TYPE_OBJECT,TYPE_SIGNAL,TYPE_CALLABLE:result.erase(key)
			TYPE_ARRAY,TYPE_DICTIONARY:
				if !pure(fields[key]):result.erase(key)
	return result

func records(list):
	var result=[]
	for item in list:result.append(record(item))
	return result

# The long rows of the map: trees, stones and woods. They only read plain data,
# so the snapshot of a big match counts them on a worker while the main
# thread copies the army.
func map_rows(w,c):
	var sizes=PackedFloat64Array()
	var cleared=PackedByteArray()
	sizes.resize(w.props.size())
	cleared.resize(w.props.size())
	for i in w.props.size():
		var prop=w.props[i]
		sizes[i]=prop.size
		cleared[i]=int(prop.get("cleared",false))
	var near={}
	if !w.edits.is_empty():
		for prop in w.close_props:near[prop.p]=true
	var woods=[]
	for tree in c.woods:
		woods.append([tree.p,tree.get("cleared",false),tree.get("size",null)])
	return {"sizes":sizes,"cleared":cleared,"near":near,"woods":woods}

func image_bytes(w,rows=null):
	if rows==null:rows=map_rows(w,g.climate)
	var saved=keys(w,ROOTS)
	saved.rng=w.rng.state
	saved.heights=w.heights.get_data()
	saved.trail=w.trail.get_data()
	saved.sole_records=true
	# A map patch may still wait for a quiet frame: the save takes it along.
	for at in w.charts:w.refresh_chart(at)
	w.charts.clear()
	saved.chart=w.chart.get_data()
	saved.material={}
	for name in SHADERS:
		var value=w.sea_mat.get_shader_parameter(name)
		if value!=null:saved.material[name]=value
	saved.sizes=rows.sizes
	saved.cleared=rows.cleared
	saved.near=rows.near
	# These hills already carry the level plots. Older saves have no such line.
	saved.level=true
	return saved

func surface(w,data):
	w.load_heights(data.heights)
	if !w.basin_plots.is_empty() and !data.get("level",false):
		w.level_plots(true)
		data.heights=w.heights.get_data()
	w.restore_trail(data)
	w.chart.set_data(240,176,false,Image.FORMAT_RGB8,data.chart)
	w.tex.update(w.heights)
	w.trail_tex.update(w.trail)
	w.map_tex.update(w.chart)
	w.dirty=false
	w.rng.state=data.rng
	w.close_props.clear()
	for i in w.props.size():
		var prop=w.props[i]
		prop.size=data.sizes[i]
		prop.cleared=bool(data.cleared[i])
		if data.near.has(prop.p):w.close_props.append(prop)
		w.position_prop(prop)

func nav(w,data):
	# Derive walkability from the exact image, including mixed old and new
	# coast in a half-complete bridge. Layer all occupied footprints last.
	put(w,data,ROOTS)
	var heights=data.heights.to_float32_array()
	var r=w.nav.region
	var nav_map=w.nav
	nav_map.fill_solid_region(r,true)
	var tags=w.routes if "routes" in w else null
	if tags:tags.reset()
	for y in range(r.position.y,r.end.y):
		var row=(y+128)*w.W+256
		for x in range(r.position.x,r.end.x):
			if heights[row+x]>=.13:
				nav_map.set_point_solid(Vector2i(x,y),false)
				if tags:tags.stamp(x,y,false)
	w.lock_sites()
	for key in SHADERS:
		if data.material.has(key):w.sea_mat.set_shader_parameter(key,data.material[key])
	w.changed_land.emit(r)

func climate(c,rows=null):
	if rows==null:rows=map_rows(g.world,c)
	var data=keys(c,WEATHER)
	data.rng=c.rng.state
	data.woods=rows.woods
	data.towers=records(c.towers)
	for tower in data.towers:
		# Every re-created light needs a first draw. These two flags
		# describe shader uploads on the discarded render objects only.
		tower.erase("quiet")
		tower.erase("shown")
		if !tower.has("wet"):tower.wet=.0
	data.next_tower=1
	if g.combat and g.combat.get("watch") and g.combat.watch.get("focused")!=null:data.focused=g.combat.watch.focused
	if g.combat and g.combat.get("watch"):data.next_tower=g.combat.watch.next_id
	return data

static func migrate_climate(clim: Dictionary) -> void:
	if !clim.has("sim_state") and clim.has("state"):
		clim["sim_state"] = clim["state"]
	if !clim.has("sim_dusk") and clim.has("dusk"):
		clim["sim_dusk"] = clim["dusk"]
	if !clim.has("sim_erupt") and clim.has("erupt"):
		clim["sim_erupt"] = clim["erupt"]
	if !clim.has("sim_spring") and clim.has("spring"):
		clim["sim_spring"] = clim["spring"]
	if !clim.has("sim_storm"):
		var st = clim.get("state")
		clim["sim_storm"] = st.w if st is Vector4 else float(clim.get("storm", 0.0))

func weather(c,data):
	migrate_climate(data)
	put(c,data,WEATHER)
	c.rng.state=data.rng
	# A climate update refreshes lights, materials and sun. Hide fallen
	# trees last, so a change of ground cannot bring them back.
	c.ground_rev=-1
	c.update(0.)
	# The map was built with level plots. A save from before that brings its own
	# hills, so every house and fence takes its height from the ground once more.
	for r in g.outposts.records:
		if r.alive and is_instance_valid(r.node):r.node.position=g.world.spot(r.p)
	var by_pos={}
	for tree in data.woods:by_pos[tree[0]]=tree
	for tree in c.woods:
		if !by_pos.has(tree.p):continue
		var copy=by_pos[tree.p]
		tree.cleared=copy[1]
		if copy[2]!=null:tree.size=copy[2]
		if tree.cleared and is_instance_valid(tree.node):tree.node.visible=false

func rebuild_towers(c,data):
	var lookup={}
	for original in data.towers:lookup[original.p]=original
	var watch=g.combat.get("watch") if g.combat else null
	# Keep the original iteration order. IDs can have holes after kills.
	# An original lookout can be destroyed and replaced on precisely the
	# same plot. Retire its lamp and model as well as the stale registry
	# entry. A village replacement must keep its own construction view.
	var sequence={}
	for t in c.towers:
		if !lookup.has(t.p):continue
		var desired=lookup[t.p]
		if t.get("site",0)!=desired.get("site",0):continue
		if !sequence.has(t.p) or sequence[t.p].id!=desired.id:sequence[t.p]=t
	for t in c.towers.duplicate():
		if !sequence.has(t.p) or !is_same(sequence[t.p],t):
			if watch:watch.remove_silent(t)
			else:
				c.towers.erase(t)
				c.lamps.erase(t)
				t.node.queue_free()
				t.tower.queue_free()
	c.towers.clear()
	for original in data.towers:
		if !sequence.has(original.p):continue
		var t=sequence[original.p]
		c.towers.append(t)
		var saved=original
		# Older Long Tide worlds only linked the first pair of gates.
		# Let the generated Crown and Reach lookouts follow their gate
		# immediately, without touching a village or test replacement.
		if t.get("gate",-1)>=2 and !t.get("site",0) and original.get("gate",-1)==-1:
			var lab=g.lab_sites.any(func(record):return record.id=="tower" and record.p==t.p)
			if !lab:
				saved=original.duplicate()
				saved.gate=t.gate
		if watch:watch.restore(t,saved)
		else:t.merge(saved,true)
		t.erase("quiet")
		t.erase("shown")
	if watch:
		watch.next_id=data.next_tower
		if watch.get("focused")!=null:watch.focused=data.get("focused",0)

func village(v):
	var data=keys(v,CAMPS)
	data.sites=records(v.sites)
	data.groves=v.groves.duplicate(true)
	data.needs=[[],[]]
	for side in 2:
		for s in v.needs[side]:data.needs[side].append(s.id)
	return data

func settlement(v,data):
	put(v,data,CAMPS)
	v.groves=data.groves
	v.buckets.clear()
	for lot in v.groves:v.buckets[lot.i]=lot
	v.registry.clear()
	v.sites=data.sites
	for s in v.sites:
		v.registry[s.id]=s
		if s.state=="ruin":
			if v.visuals.has(s.id):
				var visual=v.visuals[s.id]
				for part in [visual.node,visual.foundation,visual.addon]:
					if is_instance_valid(part):part.queue_free()
				v.visuals.erase(s.id)
			continue
		if s.state!="building":v.finish_view(s,false)
		if s.state in ["upgrading","building"]:v.build_view(s)
		var visual=v.visuals[s.id]
		for part in [visual.node,visual.foundation]:
			if is_instance_valid(part):part.position=v.w.spot(s.p)
	v.needs=[[],[]]
	for side in 2:
		for id in data.needs[side]:
			if v.registry.has(id):v.needs[side].append(v.registry[id])
	v.capacity()

# The first maps keyed their baked-in towers by their nominal positions.
# Reconcile them before the normal ID pass. Never revive a fallen tower
# or confuse it with a later, player-built replacement at the same spot.
func seat_guards(data):
	var w=g.world
	var built={}
	for site in data.lab:
		if site.id=="tower":built[site.p]=true
	var guards={}
	for t in g.climate.towers:
		if t.has("fixture"):guards[t.fixture]=t
	var moved=[]
	for saved in data.climate.towers:
		if saved.get("site",0) or built.has(saved.p):continue
		var t=guards.get(saved.get("fixture",saved.p))
		if !t or saved.id!=t.id:continue
		var p=saved.p
		if !saved.has("fixture") and p!=t.p:
			var blocks=data.terrain.occupied.filter(func(pair):return pair[0]!=p)
			var avoid=[]
			for tree in g.climate.woods:
				if tree.p.distance_to(t.anchor)<t.district.y+1.1:avoid.append(tree.p)
			var target=w.watch_plot(t.anchor,t.fixture-t.anchor,t.district.x,t.district.y,avoid,blocks)
			if target!=null:
				for pair in data.terrain.occupied:
					if pair[0]==p and is_equal_approx(pair[1],.47):pair[0]=target
				p=target
		if p!=t.p:
			var local=w.frame(t.p).inverse()*t.rest.basis
			t.p=p
			t.rest=Transform3D(w.frame(p)*local,w.spot(p))
			t.tower.transform=t.rest
			t.node.transform=Transform3D(w.frame(p),w.spot(p,t.height))
		if saved.p!=p:
			saved.p=p
			saved.rest=t.rest
			moved.append(t.id)
	return moved

func structures(data):
	var w=g.world
	var crew=g.get("construction") if !g.expedition else null
	if g.combat and g.combat.get("watch"):g.combat.watch.next_id=data.climate.next_tower
	var moved=seat_guards(data)
	var initial={}
	if data.has("mp_team_lodges") and !g.expedition and g.get("team_lodges") is Array and g.team_lodges.size()>=2:
		for s_i in 2:
			var side_init={}
			for l in g.team_lodges[s_i]:side_init[l.p]=l.node
			g.team_lodges[s_i].clear()
			var side_crew=g.constructions[s_i] if g.constructions.size()>s_i else null
			for l in data.mp_team_lodges[s_i]:
				if side_init.has(l.p) and l.get("original",true):
					l.node=side_init[l.p]
					side_init.erase(l.p)
				else:
					var ang=PI*.5-(g.get_home(s_i)-l.p).angle()
					l.node=g.building("house",l.p,1.045,s_i,ang,true)
				if !side_crew and l.time>.0:l.node.scale=Vector3.ONE*lerpf(.04,1.045,smoothstep(0.,36.,36.-l.time))
				g.team_lodges[s_i].append(l)
			for orphan in side_init.values():
				initial[orphan]=s_i
		g.lodges=g.team_lodges[g.local_team] if g.mp_active else g.team_lodges[0]
	else:
		for l in g.lodges:initial[l.p]=l.node
		g.lodges.clear()
		for l in data.lodges:
			if initial.has(l.p) and l.get("original",true):
				l.node=initial[l.p]
				initial.erase(l.p)
			else:
				l.node=g.building("house",l.p,1.045,0,PI/2-(g.BASE-l.p).angle(),true)
			if !crew and l.time>.0:l.node.scale=Vector3.ONE*lerpf(.04,1.045,smoothstep(0.,36.,36.-l.time))
			g.lodges.append(l)
		if !g.expedition:
			for orphan in initial.values():orphan.visible=false
			if g.get("twin"):g.twin.crew.rebuild(data.get("rival",{}).get("houses",[]))
		else:settlement(g.village,data.village)
	# Old saves keep every test tower placement, even after a collapse.
	# Preserve those receipts but only instantiate the final live model.
	var last={}
	for i in data.lab.size():
		if data.lab[i].id=="tower":last[data.lab[i].p]=i
	var active={}
	for tower in data.climate.towers:
		if !tower.get("site",0):active[tower.p]=true
	for i in data.lab.size():
		var site=data.lab[i]
		if site.id=="tower" and (last[site.p]!=i or !active.has(site.p)):
			g.lab_sites.append(site)
			continue
		g.place_lab(site.p,site.id,site.angle,true)
	if g.works:g.works.restore(data.get("lab_works",[]))
	if g.get("outposts") and g.outposts.has_method("restore"):g.outposts.restore(data.outposts)
	if data.has("mp_team_lodges") and !g.expedition and g.get("outposts"):
		# Ensure no orphaned initial lodge remains alive or hidden in outposts.
		for orphan_node in initial:
			if is_instance_valid(orphan_node):
				var matched=null
				for r in g.outposts.records:
					if r.alive and r.node==orphan_node:
						matched=r
						break
				if matched:g.outposts.break_up(matched,Vector2.ZERO,true)
				else:orphan_node.queue_free()
	rebuild_towers(g.climate,data.climate)
	nav(w,data.terrain)
	# Add the wider terrain reservation to old narrow navigation records.
	var roots={}
	for t in g.climate.towers:
		roots[t.p]=w.ROOT_RADIUS*(.81 if t.has("outpost") else 1.)
		if moved.has(t.id) and g.expedition:
			var sentry=g.combat.watch.crew
			sentry.locate(t)
			sentry.restore(t)
	if g.expedition:
		for s in g.village.sites:
			if s.kind=="lookout" and s.state=="building":
				roots[s.p]=w.ROOT_RADIUS*(.81 if s.has("outpost") else 1.)
	for pair in w.occupied:
		if pair.size()==2 and roots.has(pair[0]):pair.append(roots[pair[0]])
	# Legacy work sites have only a remaining duration. Use
	# restored navigation and post identities to assign builders.
	if data.has("mp_team_lodges") and !g.expedition:
		for s_i in 2:
			if g.constructions.size()>s_i and g.constructions[s_i]:g.constructions[s_i].restore()
	else:
		if crew:crew.restore()
		if g.get("twin"):g.twin.crew.restore()
