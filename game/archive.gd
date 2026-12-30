extends RefCounted

# A snapshot is taken between simulation ticks. The writer operates only on
# the detached snapshot. No Node or live scene state crosses the thread.
const Bank=preload("res://safe_slot.gd")
const Match=preload("res://save_match.gd")
const PERIOD=180.
const QUIET_FRAMES=30
const ARMY=120
const SLOTS=["manual","auto","campaign"]
# Keep the loader moving forward through the primary map, its backup,
# and the rare case where the player's own match must be rolled back.
const STEPS=[
	[.19,.48,.62,.67,.84],
	[.85,.86,.87,.88,.89],
	[.90,.91,.92,.93,.94]
]
var layers_held=false
var store=Bank.new()
var campaign_bank=preload("res://chapter_bank.gd").new()
var pending_stage=-1
var departure=false
var departure_failed=false
var g
var world_io
var next_auto=PERIOD
var waited=0
var recent={}
var errors={}
var writer
var reader
var read_started=0
var read_us=0
var phases=[]
var pending_slot=""
var pending_label=""
var announce_save=false
var restoring=false
var requested=""
var incoming={}
var fallback={}
var prior_match={}
var reverting=false
var attempts=0
var stage=0
var restored=false
var resume_word=[]
var recovered=false
var message=""
var remaining=.0
var capture_us=0
var write_started=0
var last_bytes=0

# A receipt belongs to a world, never to the newest file in its slot.
# Keep the point in time that was captured, not when the writer finishes.
var receipt=[]
var pending_receipt=[]
var saved_in=""
var saved_label=""
var frozen_orders=null
var skip_departure=false
var discard_confirmed=false
var last_write_ok=false

# During boarding the new destination is queued before routing starts.
# A second click can replace it without advancing the simulation.
static func craft_orders(c):
	return [c.id,c.phase,c.get("target"),c.get("dst"),c.get("queued"),c.get("route"),
		c.get("waiting"),c.get("loading"),c.get("drop")]

func orders_mark():
	if g.state=="pause" and frozen_orders!=null:return frozen_orders
	# A command can land between the save and pause on the same tick.
	# Ignore camera motion, menu focus and preferences.
	var orders=[]
	for u in g.units:
		if u.team:continue
		orders.append([u.id,u.goal,u.order,u.route,u.get("task",""),u.get("after_delivery",{}),
				u.get("reserved_watch",0),u.get("chain",{}),u.get("auto_work",false)])
	if g.fleet:
		for c in g.fleet.items:
			if !c.team:orders.append(craft_orders(c))
	if g.rally:orders.append(g.rally.points)
	if g.scout:orders.append(g.scout.target)
	if g.casting:orders.append(g.casting.pack())
	# These commands can change without advancing a simulation step.
	# In particular, skipping narration must survive leaving immediately.
	if g.get("lesson"):orders.append(g.lesson.snapshot())
	if g.get("mission"):orders.append(g.mission.state.get("voyagers",{}))
	var mark=orders.hash()
	if g.state=="pause":frozen_orders=mark
	return mark

func progress_mark():
	return [g.tick_count,g.testing,g.trial_run,g.free_play,g.hp,g.mana,g.next_unit_id,
			g.world.revision,g.armed,g.training.hash(),g.ready_time.hash(),orders_mark()]

func dirty():
	if g.state not in ["play","pause"]:return false
	return receipt.is_empty() or !recent.has(saved_in) or receipt[0]!=g.tick_count or receipt!=progress_mark()

func location(slot):
	return "Campaign checkpoint" if slot=="campaign" else ("Autosave" if slot=="auto" else "Manual save")

func saved_line():
	return sentence(saved_in,saved_label)

# A save as the end of a sentence: "checkpoint, mission 5, 00:30" or
# "manual save, Tide, 12:41".
func sentence(slot,title):
	var words=title.trim_suffix(" *").split(" ",false)
	var line={"campaign":"checkpoint","auto":"autosave"}.get(slot,"manual save")
	if words.size()>1:line+=", "+("mission %d"%int(words[0]) if slot=="campaign" else " ".join(words.slice(0,-1)))
	return line+", "+words[-1] if !words.is_empty() else line

func acknowledge(mark,slot,title):
	receipt=mark
	saved_in=slot
	saved_label=title

func _init(game):
	g=game
	world_io=Match.new(g)
	for slot in SLOTS:
		if storage(slot).write_enabled:read_slot(slot,false)

func storage(slot):
	return campaign_bank if slot=="campaign" else store

func active_slot():
	return "campaign" if g.stage_index>=0 else "manual"

func locked():
	return g.stage_index>=0 and (g.trial_run or g.testing)

func notice(text):
	message=text
	remaining=4.
	if g.state=="play":g.inform(text,3.)
	if is_instance_valid(g.hud):g.hud.queue_redraw()

func available(slot="manual"):
	if slot=="campaign" and g.atlas_log and !g.atlas_log.can_continue(recent.get(slot)):return false
	return !restoring and recent.has(slot) and writer==null

func label(slot="manual"):
	if slot=="campaign" and g.atlas_log:return g.atlas_log.resume_label()
	if slot==pending_slot:return "Saving..."
	if !recent.has(slot):return "Unreadable" if errors.has(slot) else "Empty"
	return recent[slot].label

func formatted(data):
	var seconds=floori(data.main.elapsed)
	if data.has("stage_index"):return "%02d   %02d:%02d"%[data.stage_index+1,seconds/60,seconds%60]
	return ("Tide" if data.long else "Gates")+" %02d:%02d"%[seconds/60,seconds%60]+(" *" if data.main.testing else "")

func reset_timer(initial=false):
	if initial:
		frozen_orders=null
		pending_receipt=[]
		if !restoring:
			receipt=[]
			saved_in=""
			saved_label=""
		resume_word=[]
		# Retain the slot, but never carry the previous world's banner
		# into a fresh match or post a late success over a title screen.
		remaining=.0
		message=""
		announce_save=false
	var delay=PERIOD
	if g.stage_index>=0:delay=30. if initial else 90.
	next_auto=delay+(.0 if initial else g.elapsed)

func can_save():
	if g.get("mp_active"):return false
	if g.stage_index>=0 and g.atlas_log and g.atlas_log.protected_profile:return false
	if g.cinema and g.cinema.active():return false
	return !locked() and storage(active_slot()).write_enabled and !restoring and writer==null and g.state in ["play","pause"] and !g.booting and !g.exit_requested

func entry(row):
	return {"sequence":row.sequence,"which":row.which,"label":formatted(row.data),"ticket":row.ticket,"stage":row.data.get("stage_index",-1)}

func read_slot(slot,report,rows=null):
	if slot not in SLOTS:return {}
	recent.erase(slot)
	errors.erase(slot)
	var list=rows if rows is Array else storage(slot).scan(slot)
	var rejected=[]
	var high=0
	var failure=""
	for row in list:
		high=maxi(high,row.get("sequence",0))
		if row.has("error"):
			failure=row.error
			rejected.append(row)
		elif (slot=="campaign")!=row.data.has("stage_index") or !world_io.check(row.data,true):
			failure="Save belongs to a different build."
			rejected.append(row)
		elif slot=="campaign" and g.atlas_log and !g.atlas_log.can_continue(entry(row)):
			failure="This checkpoint has ended."
			rejected.append(row)
		elif !recent.has(slot):
			recent[slot]=entry(row)
		elif report and restoring and requested==slot:
			fallback={"data":row.data,"entry":entry(row)}
	if recent.has(slot):
		recent[slot].seen=high
		for row in list:
			if row.which!=recent[slot].which:continue
			if report:
				recovered=false
				for bad in rejected:
					if bad.get("sequence",0)>row.sequence or (!bad.has("sequence") and bad.modified>=row.modified):recovered=true
			return row.data
	if !failure.is_empty():errors[slot]=failure
	if report:notice(failure if !failure.is_empty() else "No saved game yet.")
	return {}

func save(slot="manual"):
	if g.get("mp_active"):
		if slot!="auto":notice("Saving is disabled in Multiplayer.")
		return false
	if slot not in SLOTS or (slot=="campaign" and g.stage_index<0):return false
	var announce=slot!="auto"
	if g.stage_index>=0:slot="campaign"
	var bank=storage(slot)
	if !can_save():
		if announce:
			if locked():notice("Test run. Saving and unlocks are off.")
			elif slot=="campaign" and g.atlas_log and g.atlas_log.protected_profile:notice(g.atlas_log.warning)
			elif !bank.write_enabled:notice("Cannot find the save folder.")
			elif writer:notice("Saving...")
			elif !restoring:notice("Start a match to save.")
		return false
	var start=Time.get_ticks_usec()
	var data=world_io.capture()
	capture_us=Time.get_ticks_usec()-start
	if !write_snapshot(slot,data,announce):return false
	pending_receipt=progress_mark()
	message=""
	remaining=.0
	return true

func write_snapshot(slot,data,announce):
	last_write_ok=false
	var bank=storage(slot)
	var latest=recent.get(slot,{}).duplicate()
	if slot=="campaign" and g.atlas_log:
		latest.seen=maxi(latest.get("seen",0),g.atlas_log.retirement())
	writer=Thread.new()
	pending_label=formatted(data)
	pending_slot=slot
	pending_stage=data.get("stage_index",-1)
	announce_save=announce
	write_started=Time.get_ticks_msec()
	# The complete load schema is applied to the decoded temporary file.
	# Pass a static function so the writer never dereferences this scene.
	var err=writer.start(bank.publish.bind(slot,data,latest,Match.loadable),Thread.PRIORITY_LOW)
	if err!=OK:
		writer=null
		pending_slot=""
		notice("Could not start save.")
		return false
	return true

func join():
	if !writer:return
	var result=writer.wait_to_finish()
	writer=null
	var slot=pending_slot
	var mark=pending_receipt
	pending_receipt=[]
	pending_slot=""
	if !(result is Dictionary) or !result.has("sequence"):
		if departure:departure_failed=true
		notice(result.get("error","Write failed. Previous save kept.") if result is Dictionary else "Write failed. Previous save kept.")
		return
	last_write_ok=true
	result.label=pending_label
	result.stage=pending_stage
	recent[slot]=result
	errors.erase(slot)
	last_bytes=result.bytes
	if store.diagnostic:print("ARCHIVE ",slot," seq=",result.sequence," bytes=",result.bytes," snapshot_us=",capture_us," elapsed_ms=",Time.get_ticks_msec()-write_started)
	if !mark.is_empty():acknowledge(mark,slot,result.label)
	if announce_save:notice("Game saved: "+sentence(slot,result.label))

func restore(slot="",already_protected=false):
	if g.get("mp_active"):
		notice("Loading saves is disabled in Multiplayer.")
		return false
	if slot=="":slot=active_slot()
	var bank=storage(slot)
	if slot not in SLOTS or restoring or g.booting or g.exit_requested:return false
	if g.state not in ["menu","play","pause","lost","won"]:return false
	if writer:
		if writer.is_alive():notice("Finishing save. Please try again.");return false
		join()
	if !bank.write_enabled:notice("Cannot find the save folder.");return false
	if slot=="campaign" and g.atlas_log and !g.atlas_log.resumable():
		notice("No active campaign checkpoint.")
		return false
	if g.store_id[0]=="" or g.install.check(g.store_id[1])=="":
		g.store_id=["",""]
		g.pick_dir()
		return false
	if !recent.has(slot) and !FileAccess.file_exists(bank.path(slot,0)) and !FileAccess.file_exists(bank.path(slot,1)):
		notice("No saved game yet.")
		return false
	# Begin showing progress before touching either gameplay scene. Hashing,
	# decompression and file I/O run off-thread. Only the main thread may
	# validate gameplay references and replace a world.
	departure=false
	departure_failed=false
	phases.clear()
	incoming={}
	fallback={}
	prior_match={}
	reverting=false
	attempts=0
	recovered=false
	read_started=Time.get_ticks_usec()
	reader=Thread.new()
	if reader.start(bank.scan.bind(slot))!=OK:reader=null
	requested=slot
	skip_departure=already_protected
	stage=0
	restored=false
	restoring=true
	g.booting=true
	phase(.0)
	return true

func accept_read():
	if reader and reader.is_alive():return false
	var rows=reader.wait_to_finish() if reader else null
	reader=null
	incoming=read_slot(requested,true,rows)
	read_us=Time.get_ticks_usec()-read_started
	if incoming.is_empty():
		restoring=false
		g.booting=false
		requested=""
		phase(-1.)
		return false
	# An older generator can produce a valid payload but disagree on the
	# number of seeded resources. Keep an in-memory copy of the active
	# mission until the rebuilt world has accepted its state.
	if g.state in ["play","pause"]:
		var captured=Time.get_ticks_usec()
		prior_match={"data":world_io.capture(),"deadline":next_auto,"trial":g.trial_run}
		prior_match.us=Time.get_ticks_usec()-captured
		prior_match.autosave=!skip_departure and requested!="campaign" and g.stage_index>=0 and g.settings.autosave and !locked() and !g.atlas_log.protected_profile
	g.drag=null
	g.rotating=false
	g.photo=false
	g.hud.visible=true
	# Keep the live board intact until the reader has accepted a slot.
	if g.port or store.diagnostic:hold_layers()
	phase(.12)
	return true

func phase(fraction):
	if store.diagnostic:phases.append(fraction)
	if g.has_method("show_load"):g.show_load(fraction)
	g.hud.queue_redraw()

func select_world(data):
	g.stage_index=data.get("stage_index",-1)
	g.trial_run=false
	g.expedition=data.long
	g.map_seed=data.seed
	g.repeat_seed=true

# In-memory deterministic tests can rebuild without presenting a frame.
func reload_match(data):
	select_world(data)
	g.new_match()

func hold_layers():
	if layers_held:return
	layers_held=true
	g.hud.hide()
	g.mixbus.set_process(false)
	g.mixbus.begin_world_release()

func release_layers():
	if !layers_held:return
	layers_held=false
	if is_instance_valid(g.hud):g.hud.show()
	if is_instance_valid(g.mixbus):g.mixbus.set_process(true)

func build_scene(part):
	if part==0:resume_word=[]
	var quiet=g.mixbus.muted
	g.mixbus.muted=true
	if g.port or store.diagnostic:
		if part==0:
			select_world(incoming)
		g.build_stage(part,false)
		phase(STEPS[2 if reverting else mini(attempts,1)][part])
	else:
		# A directly launched scene without the loading overlay must
		# replace its board before the next presentation frame.
		reload_match(incoming)
		phase(STEPS[2 if reverting else mini(attempts,1)][-1])
		stage=7
	g.mixbus.muted=quiet
	if stage==7:attempts+=1

func load_attempt():
	if world_io.hydrate(incoming):
		if reverting:g.trial_run=prior_match.trial
		elif prior_match.get("autosave",false):
			# Retain a departing campaign only after its replacement loaded.
			# Reuse the detached rollback copy and wait on the loading
			# screen for the writer without blocking the main thread.
			capture_us=prior_match.us
			departure=true
			departure_failed=!write_snapshot("campaign",prior_match.data,false)
		# Hydration has deliberately silenced all voices. Remember only
		# an unfinished word. Its remaining clip starts on actual play.
		if g.incantation and g.incantation.winding():
			var d=g.incantation.pack()
			resume_word=[d.id,d.voice,maxi(0,g.tick_count-d.start)*.025]
		g.pause_game()
		restored=!reverting
		return true
	# A valid save can still fail the generated map check. Try its older
	# generation first, then rebuild the player's original match on pause.
	if !fallback.is_empty():
		fallback.entry.seen=recent[requested].seen
		recent[requested]=fallback.entry
		incoming=fallback.data
		fallback={}
		recovered=true
		return false
	recent.erase(requested)
	errors[requested]="Incompatible world."
	recovered=false
	if !prior_match.is_empty() and !reverting:
		incoming=prior_match.data
		reverting=true
		return false
	g.stage_index=-1
	g.trial_run=false
	g.menu()
	reverting=false
	return true

func advance_load(dt=.01667):
	if stage==2 and layers_held and !g.mixbus.release_world_step(dt):return true
	stage+=1
	match stage:
		1:phase(.05)
		2:
			if !accept_read():stage=1
		3,4,5,6,7:build_scene(stage-3)
		8:
			var quiet=g.mixbus.muted
			g.mixbus.muted=true
			var done=load_attempt()
			g.mixbus.muted=quiet
			if done:
				release_layers()
				phase(.96)
			else:stage=2
		9:
			if departure and writer:
				stage=8
				return true
			phase(1.)
		_:
			g.booting=false
			restoring=false
			incoming={}
			g.curtain=.0
			if reverting:next_auto=prior_match.deadline
			else:reset_timer()
			prior_match={}
			fallback={}
			phase(-1.)
			if store.diagnostic:print("ARCHIVE read_elapsed_us=",read_us," total_us=",Time.get_ticks_usec()-read_started," phases=",phases)
			departure=false
			if restored:acknowledge(progress_mark(),requested,label(requested))
			if restored and departure_failed:notice("Loaded. Could not save the campaign checkpoint.")
			elif restored:notice(("Recovered: " if recovered else "Loaded: ")+sentence(requested,label(requested)))
			elif reverting:notice("Incompatible world. Your current match is paused.")
			else:notice("The saved world requires a different build.")
			requested=""
	return true

func frame(dt):
	remaining=maxf(0.,remaining-dt)
	if g.exit_requested:return false
	if g.atlas_log and g.atlas_log.pending:g.atlas_log.tick(dt)
	if writer and !writer.is_alive():join()
	if restoring:return advance_load(dt)
	if g.state=="play" and g.settings.autosave and !g.testing and g.elapsed>=next_auto and can_save():
		# With an army on the field the copy costs the main thread some
		# milliseconds. Take it in a frame that has no battle step to pay
		# for, if one comes soon.
		if g.units.size()>ARMY and waited<QUIET_FRAMES and g.step_bank+dt*g.settings.speed>=.025:
			waited+=1
			return false
		waited=0
		reset_timer()
		save("auto")
	return false

# A restored cross-fade can flush the skeleton on the same frame the
# board is unfrozen. Avoid charging that frame to a bow twice.
func resume_accessories():
	frozen_orders=null
	if !resume_word.is_empty():
		var word=resume_word
		resume_word=[]
		if g.incantation and g.incantation.winding() and !g.mixbus.cast_selected:
			g.mixbus.chant_now(word[0],word[1],word[2])
	var stamp=Engine.get_process_frames()
	for u in g.units:
		if u.role=="slinger" and is_instance_valid(u.get("grip")):u.grip.frame_id=stamp

func close():
	if g.atlas_log and g.atlas_log.pending:g.atlas_log.flush()
	release_layers()
	if writer:join()
	if reader:
		reader.wait_to_finish()
		reader=null
