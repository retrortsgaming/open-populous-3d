extends RefCounted

# Only this adapter touches a window. A lower fullscreen resolution changes
# the per-window 3D render scale while the interface stays at native DPI.
# The operating system's display mode and the desktop resolution never change.
const QUALITIES=["Low","Medium","High"]
const HEIGHTS=[540,576,720,900,1080,1152,1440,1800,2160,2880,4320]
const SAFE=Vector2i(1920,1080)
const START=Vector2i(1600,900)
const MARGIN=Vector2i(16,48)
var g
var isolated=false
var desktop=SAFE
var usable=Rect2i(Vector2i.ZERO,SAFE)
var border=MARGIN
var screen=-1
var full_target=SAFE
var window_target=START
var virtual_full=false
var last_full=false
var quality="High"
var brightness=1.
var vsync=true
var observed_sky=0
var observed_sun=0
var base_exposure=1.
var base_shadows=78.
var base_blur=1.5
var sun_blur=1.5     # the same for the chosen quality; climate.gd softens it further under a low sun
var base_occlusion=true
var monitor_delay=.0
var settle=0
var scale=1.

# A very large screen. A picture of 2160 lines costs the graphics card 1.4 times
# what one of 1663 lines costs, and sharpened by the card (FSR 1) the two look
# alike in play. So the world is drawn a little smaller there; names, panels and
# the pointer always keep every dot of the screen. The chosen resolution stays
# what the settings page says. The size is picked when a world is built. During a
# match it can only go down, in a quiet moment, when the card is really late.
const LARGE=1500                         # lines from which this is done
const STEPS=[1.,.9,.83,.77,.72,.67]      # part of each side, never less
const FIRST=.72                          # before anything was measured
const FIXED=.27                          # part of the work that stays the same
var ease=1.
var learned={}                           # screen and quality -> the size that was fast enough
var barred=1.1                           # a size that was too slow is not tried again
var hertz=60.
var loads=[]                             # middle graphics card time of each four seconds, ms
var late_runs=0
var runs=0
var late_row=0
var window_gpu=[]
var window_frames=0
var window_late=0
var window_us=0
var last_us=0
var quiet=.0
var due=false

func _init(game,diagnostic):
	g=game
	isolated=diagnostic or DisplayServer.get_name()=="headless"
	var win=g.get_window()
	virtual_full=win.mode in [Window.MODE_FULLSCREEN,Window.MODE_EXCLUSIVE_FULLSCREEN]
	last_full=virtual_full
	if isolated:return
	read_screen()
	if !last_full and sane(win.size):window_target=win.size

static func label(size):
	return "%d × %d"%[size.x,size.y]

static func sane(size):
	return size.x>0 and size.y>0 and size.x<=32768 and size.y<=32768

static func parse(value):
	if typeof(value)!=TYPE_STRING or value.length()>13:return Vector2i.ZERO
	var pair=value.split(" × ")
	if pair.size()!=2 or !pair[0].is_valid_int() or !pair[1].is_valid_int():return Vector2i.ZERO
	var size=Vector2i(pair[0].to_int(),pair[1].to_int())
	return size if sane(size) and label(size)==value else Vector2i.ZERO

static func fits(size,cap):
	return sane(size) and size.x<=cap.x and size.y<=cap.y

static func plan(native,limit,full,current=Vector2i.ZERO):
	var result=[]
	if !sane(native) or !sane(limit):return result
	var cap=native if full else limit.min(native)
	for h in HEIGHTS:
		if h>cap.y:break
		if full and h*4<native.y:continue
		# Respect ultrawide and taller monitors. Never stretch a 16:9
		# image into a different aspect or present a misleading size.
		var w=roundi(float(native.x)*h/native.y*.5)*2 if full else roundi(h*16./9.)
		var target=Vector2i(w,h)
		if fits(target,cap) and (!full or h<native.y):result.append(target)
	if full:
		result.append(native)
	elif fits(current,cap) and !result.has(current):
		result.append(current)
		result.sort_custom(func(a,b):return a.x*a.y<b.x*b.y)
	if result.is_empty():result.append(cap)
	return result

static func pick(wanted,pool):
	if pool.is_empty():return Vector2i.ZERO
	if pool.has(wanted):return wanted
	if !sane(wanted):return pool.back()
	var nearest=pool[0]
	var best=INF
	for item in pool:
		var distance=Vector2(item).distance_squared_to(Vector2(wanted))
		if distance<best:
			best=distance
			nearest=item
	return nearest

static func render_ratio(native,target,full):
	if !full or !sane(native) or !fits(target,native):return 1.
	return clampf(float(target.y)/native.y,.25,1.)

func full_now():
	if isolated:return virtual_full
	return g.get_window().mode in [Window.MODE_FULLSCREEN,Window.MODE_EXCLUSIVE_FULLSCREEN]

func pool(full):
	var limit=(usable.size-border).max(Vector2i.ONE)
	var result=plan(desktop,limit,full,window_target)
	# A player may manually resize the client beyond the conservative
	# border allowance. A pure audio edit must still be valid then.
	if !full and !isolated and !full_now() and window_target==g.get_window().size and fits(window_target,desktop) and !result.has(window_target):
		result.append(window_target)
	return result

func resolutions(full):
	var labels=[]
	for size in pool(full):labels.append(label(size))
	return labels

func selected():
	return label(full_target if full_now() else window_target)

func fit(value,full):
	return label(pick(parse(value),pool(full)))

func read_screen():
	if isolated:return false
	var win=g.get_window()
	var number=win.current_screen
	if number<0 or number>=DisplayServer.get_screen_count():return false
	var native=DisplayServer.screen_get_size(number)
	if !sane(native):return false
	var rate=DisplayServer.screen_get_refresh_rate(number)
	hertz=rate if rate>20. else 60.
	var work=DisplayServer.screen_get_usable_rect(number)
	if !sane(work.size):work=Rect2i(DisplayServer.screen_get_position(number),native)
	var chrome=border if number==screen else MARGIN
	if win.mode==Window.MODE_WINDOWED:
		var decorations=win.get_size_with_decorations()-win.size
		if decorations.x<256 and decorations.y<256:chrome=MARGIN.max(decorations)
	if number==screen and native==desktop and work==usable and chrome==border:return false
	var moved=number!=screen or native!=desktop
	screen=number
	desktop=native
	usable=work
	border=chrome
	if moved:full_target=desktop
	window_target=pick(window_target,pool(false))
	return true

# Reading an old preferences record has no authority to open or resize
# windows. A different monitor always starts at its native resolution.
func restore(data):
	quality=data.get("quality","High")
	vsync=data.get("vsync",true)
	brightness=float(data.get("brightness",1.))
	var known=data.get("detail")
	if known is Dictionary:
		for key in known:
			if key is String and key.length()<40 and known[key] is float and STEPS.has(known[key]) and learned.size()<12:learned[key]=known[key]
	if data.get("display_size","")==label(desktop):
		var saved=parse(data.get("resolution",""))
		if pool(true).has(saved):full_target=saved
		var last=parse(data.get("window_resolution",""))
		if full_now() and fits(last,(usable.size-border).max(Vector2i.ONE)):window_target=last
	set_surface(true)

func persist(data):
	data.fullscreen=true
	data.resolution=label(full_target)
	data.window_resolution=label(window_target)
	data.display_size=label(desktop)
	if !learned.is_empty():data.detail=learned.duplicate()

func switch_mode():
	if isolated:return
	# F11 restores the last window size independently from the preferred
	# fullscreen resolution. A draft can override either on Apply.
	var next=!full_now()
	var size=full_target if next else pick(window_target,pool(false))
	set_mode(next,size)

func set_mode(full,size):
	var changed=full_now()!=full
	if full:full_target=size
	else:window_target=size
	if isolated:
		virtual_full=full
		set_surface(false)
		return
	var win=g.get_window()
	if changed:win.mode=Window.MODE_FULLSCREEN if full else Window.MODE_WINDOWED
	if !full:
		# Some systems report their frame decorations only after the
		# fullscreen transition. Settle again once those insets are known.
		if win.mode==Window.MODE_MAXIMIZED:win.mode=Window.MODE_WINDOWED
		fit_window()
	if changed:settle=2
	set_surface(changed)

func fit_window():
	if isolated or full_now():return
	var win=g.get_window()
	read_screen()
	window_target=pick(window_target,plan(desktop,(usable.size-border).max(Vector2i.ONE),false,window_target))
	win.size=window_target
	win.position=usable.position+(usable.size-window_target)/2

func set_surface(sync):
	last_full=full_now()
	scale=render_ratio(desktop,full_target,last_full)
	if isolated:return
	var win=g.get_window()
	if !large():ease=1.
	elif ease==1. and loads.is_empty():ease=learned.get(place(),FIRST)
	var how=Viewport.SCALING_3D_MODE_FSR if ease<1. else Viewport.SCALING_3D_MODE_BILINEAR
	if win.scaling_3d_mode!=how:win.scaling_3d_mode=how
	if !is_equal_approx(win.scaling_3d_scale,scale*ease):win.scaling_3d_scale=scale*ease
	fine_print()
	if sync:
		var id=win.get_window_id()
		var mode=DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED
		if DisplayServer.window_get_vsync_mode(id)!=mode:DisplayServer.window_set_vsync_mode(mode,id)

# Things nobody can see between dots this small, compared side by side at full
# size: triangles smaller than a dot, the last step of the soft shadow edge, the
# finest steps of bounced light and of the blur of near things.
var printed=-1
func fine_print():
	var big=large()
	g.get_window().mesh_lod_threshold=clampf(lines()*ease/1080.,1.,2.) if big else 1.
	if printed==int(big):return
	printed=int(big)
	var set0=func(name,fine):return fine if big else int(ProjectSettings.get_setting_with_override("rendering/"+name))
	RenderingServer.directional_soft_shadow_filter_set_quality(set0.call("lights_and_shadows/directional_shadow/soft_shadow_filter_quality",RenderingServer.SHADOW_QUALITY_SOFT_LOW))
	RenderingServer.camera_attributes_set_dof_blur_quality(set0.call("camera/depth_of_field/depth_of_field_bokeh_quality",RenderingServer.DOF_BLUR_QUALITY_VERY_LOW),ProjectSettings.get_setting_with_override("rendering/camera/depth_of_field/depth_of_field_use_jitter"))
	var at="rendering/environment/ssil/"
	RenderingServer.environment_set_ssil_quality(set0.call("environment/ssil/quality",RenderingServer.ENV_SSIL_QUALITY_VERY_LOW),ProjectSettings.get_setting_with_override(at+"half_size"),ProjectSettings.get_setting_with_override(at+"adaptive_target"),ProjectSettings.get_setting_with_override(at+"blur_passes"),ProjectSettings.get_setting_with_override(at+"fadeout_from"),ProjectSettings.get_setting_with_override(at+"fadeout_to"))

# How many lines the player asked for.
func lines()->float:
	return desktop.y*scale if last_full else float(g.get_window().size.y)

func large()->bool:
	return quality!="Low" and lines()>=LARGE

func place()->String:
	return "%d %s"%[roundi(lines()),quality]

# The largest size that should cost no more than "goal" ms, when size "at" costs "ms".
static func eased(ms:float,at:float,goal:float)->float:
	var whole=ms/(FIXED+(1.-FIXED)*at*at)
	for s in STEPS:
		if whole*(FIXED+(1.-FIXED)*s*s)<=goal:return s
	return STEPS.back()

# The time one picture may take: 60 a second, or what a slower screen shows.
func budget()->float:
	return 1000./clampf(hertz,30.,60.)

static func high_part(list:Array)->float:
	var row=list.duplicate()
	row.sort()
	return row[mini(row.size()-1,row.size()*4/5)]

# A world is being built, nothing is on the screen that could jump.
func choose_size():
	if isolated:return
	RenderingServer.viewport_set_measure_render_time(g.get_window().get_viewport_rid(),large())
	if !large():return
	if runs>=5:
		var want=eased(high_part(loads),ease,budget()*.70)
		if want>ease:
			# Only a card with much room to spare gets more dots.
			for s in STEPS:
				if s<=want and s<barred and late_runs==0:
					ease=maxf(ease,s)
					break
		elif want<ease and late_runs*5>runs:ease=want
		learn()
	if unsaved and g.settings:
		unsaved=false
		g.settings.dirty=g.settings.store.write_enabled
		g.settings.timer=.42
	forget()
	set_surface(false)

# Kept with the settings, written when the next world is built.
var unsaved=false
func learn():
	if learned.get(place())==ease:return
	learned[place()]=ease
	unsaved=true

func forget():
	loads=[]
	runs=0
	late_runs=0
	late_row=0
	due=false
	fresh_window()

func fresh_window():
	window_gpu=[]
	window_frames=0
	window_late=0
	window_us=0

func watch_load():
	var now=Time.get_ticks_usec()
	var us=now-last_us
	last_us=now
	if g.state!="play" or g.booting or us>400000 or !large():
		if g.state!="play":fresh_window()
		return
	var limit=budget()*1000.
	window_frames+=1
	window_us+=us
	if us>limit*1.3:window_late+=1
	if window_frames%16==0:window_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(g.get_window().get_viewport_rid()))
	if window_us>=4000000:
		if window_gpu.size()>=4:
			var ms=high_part(window_gpu)
			# Late because of the card, not of anything else.
			var late=window_late*8>window_frames and ms>budget()*.86
			loads.append(ms)
			if loads.size()>40:loads.pop_front()
			runs+=1
			late_runs+=int(late)
			late_row=late_row+1 if late else 0
			if late_row>=3 and ease>STEPS.back():due=true
		fresh_window()
	if !due:return
	# A quiet moment: the lens rests and nothing is being dragged.
	var still=g.drag==null and !g.rotating and g.centre.distance_to(g.focus)<.05 and absf(g.distance-g.zoom)<.05 and absf(angle_difference(g.yaw,g.bearing))<.004
	quiet=quiet+us*.000001 if still else .0
	if quiet<.35:return
	quiet=.0
	barred=minf(barred,ease)
	var below=STEPS.filter(func(s):return s<ease)
	ease=minf(below[0],eased(high_part(loads.slice(-3)),ease,budget()*.78))
	learn()
	forget()
	set_surface(false)

func install(data):
	var display_change=data.fullscreen!=full_now() or data.resolution!=selected()
	var sync=vsync!=data.vsync
	var visual=quality!=data.quality or brightness!=data.brightness
	vsync=data.vsync
	quality=data.quality
	brightness=float(data.brightness)
	if display_change or visual:
		loads=[]
		ease=1.
		barred=1.1
	if display_change:set_mode(data.fullscreen,parse(data.resolution))
	if sync:set_surface(true)
	if visual:
		apply_scene()
		set_surface(false)

func apply_scene():
	# Preserve each world's authored exposure and sun. Relative values
	# cannot accumulate when a player repeatedly opens the settings page.
	if !is_instance_valid(g.sky) or !is_instance_valid(g.sun):return
	var env=g.sky.environment
	if !is_instance_valid(env):return
	if observed_sky!=env.get_instance_id():
		observed_sky=env.get_instance_id()
		base_exposure=env.tonemap_exposure
		base_occlusion=env.ssao_enabled
	if observed_sun!=g.sun.get_instance_id():
		observed_sun=g.sun.get_instance_id()
		choose_size()
		base_shadows=g.sun.directional_shadow_max_distance
		base_blur=g.sun.shadow_blur
	var high=quality=="High"
	var low=quality=="Low"
	env.tonemap_exposure=base_exposure*brightness
	env.ssao_enabled=base_occlusion and !low
	env.ssil_enabled=base_occlusion and high
	g.sun.directional_shadow_max_distance=base_shadows*(.5 if low else (1. if high else .75))
	sun_blur=base_blur*(.65 if low else (1. if high else .85))
	g.sun.shadow_blur=sun_blur
	if isolated:return
	# High is a path with MSAA. Medium uses a lightweight edge
	# pass. Low keeps light, fog, fire and spell cues but drops SSAO and AA.
	var win=g.get_window()
	# On a very large screen two samples do what four do on a small one.
	var samples=(Viewport.MSAA_2X if large() else Viewport.MSAA_4X) if high else Viewport.MSAA_DISABLED
	var edge=Viewport.SCREEN_SPACE_AA_FXAA if !high and !low else Viewport.SCREEN_SPACE_AA_DISABLED
	if win.msaa_3d!=samples:win.msaa_3d=samples
	if win.screen_space_aa!=edge:win.screen_space_aa=edge

func tick(dt):
	if is_instance_valid(g.sun) and observed_sun!=g.sun.get_instance_id():apply_scene()
	if isolated:return
	watch_load()
	if settle>0:
		settle-=1
		if !settle:
			if !full_now():fit_window()
			set_surface(true)
		return
	monitor_delay-=dt
	if monitor_delay>0.:return
	monitor_delay=.6
	var changed=read_screen()
	var full=full_now()
	if !full:
		var win=g.get_window()
		if win.mode==Window.MODE_WINDOWED and fits(win.size,desktop):window_target=win.size
	if changed or last_full!=full:set_surface(true)
