extends "res://celebration.gd"

# A won match with other people. The camera flies home and never stands still, evening
# falls within a few seconds, and lanterns rise from every yard of the village until the
# sky is full of them. Only then the page with the result. Seen on this PC only: no
# order, no step and no random number of the match passes through here.
const TRIP=4.6            # seconds until the camera is home
const SHOW=15.            # seconds until the page with the result
const PAPERS=84
const EVENING=672.        # the hour of the day table it ends in, the first stars are out
const FALLS=5.6           # seconds for that
var papers=[]
var sky_pool
var dusk0=.0
var dusk_by=.0
var words
var lines=[]

func length()->float:return SHOW

func victory_sites():
	target=g.BASE
	if g.shared:
		folk=g.me
		# Who fell before his ally won is taken to the ally.
		if g.tribes.list[g.me].out>=.0:
			for t in g.tribes.list:
				if t.out<.0 and g.tribes.side[t.row]==g.tribes.side[g.me]:
					folk=t.row
					break
		target=g.tribes.list[folk].home
		g.focus=target
	home=true
	var sites=[[target,2.77]]
	return sites

func _init(game,collapse_delay=.0):
	super(game,collapse_delay)
	signal_ending=false
	if g.lanterns:
		sky_pool=g.lanterns.pool(stage,PAPERS)
		rise()
	dusk0=g.climate.day_shift
	if !w.match_map.is_empty():
		var maps=w.SharedMaps
		var now=maps.clock(w.match_map,g.climate.match_time())
		if now<EVENING-20. or now>860.:
			var step=1.
			while step<maps.LASTS and absf(wrapf(maps.clock(w.match_map,g.climate.match_time()+step)-EVENING,-480.,480.))>3.:step+=.5
			dusk_by=step
	title()

# Where they start: in rings round the hearth, on open ground, the first ones close by.
func rise():
	var taken=[]
	for o in g.world.occupied:taken.append([o[0],o[1]])
	var n=0
	var k=0
	while n<PAPERS and k<PAPERS*6:
		k+=1
		var far=1.9+9.6*sqrt(float(n)/PAPERS)
		var q=target+Vector2.from_angle(k*2.39996)*far
		if w.altitude(q)<.06 or taken.any(func(b):return b[0].distance_to(q)<b[1]*.8):continue
		var s=func(i):return fposmod(sin((n+1)*12.9898+i*78.233)*43758.5453,1.)
		papers.append({"p":q,"height":maxf(.0,w.altitude(q)),"delay":TRIP*.34+(n%7)*.31+float(n)/PAPERS*8.2+.9*s.call(1),
			"life":24.+5.*s.call(2),"phase":TAU*s.call(3),"size":.94+.42*s.call(4),"speed":.78+.52*s.call(5),
			"drift":.22+.26*s.call(6),"turn":1.3*(s.call(7)-.5),"colour":s.call(8),
			"wind":Vector2.from_angle(.4+.5*s.call(9)),"home":q,"rise":.0})
		n+=1

func title():
	var layer=CanvasLayer.new()
	layer.layer=3
	stage.add_child(layer)
	words=Control.new()
	words.set_anchors_preset(Control.PRESET_FULL_RECT)
	words.mouse_filter=Control.MOUSE_FILTER_IGNORE
	words.modulate.a=.0
	layer.add_child(words)
	for row in [["VICTORY",.085,Color("ffdf9c"),.085],["Your people light the sky",.028,Color("fff4dc"),.185]]:
		var l=Label.new()
		l.text=row[0]
		l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter=Control.MOUSE_FILTER_IGNORE
		l.add_theme_font_override("font",g.hud.strong)
		l.add_theme_color_override("font_color",row[2])
		l.add_theme_color_override("font_outline_color",Color(.02,.03,.07,.55))
		words.add_child(l)
		lines.append([l,row[1],row[3]])

func lay(time):
	var size=g.get_viewport().get_visible_rect().size
	for row in lines:
		var px=roundi(size.y*row[1])
		row[0].add_theme_font_size_override("font_size",px)
		row[0].add_theme_constant_override("outline_size",roundi(px*.16))
		row[0].position=Vector2(0,size.y*row[2])
		row[0].size=Vector2(size.x,px*1.5)
	words.modulate.a=smoothstep(TRIP-1.4,TRIP+.3,time)*(1.-smoothstep(SHOW-1.5,SHOW-.3,time))

func camera(t,dt):
	var f=clampf(t/TRIP,.0,1.)
	var blend=f*f*f*(f*(6.*f-15.)+10.)
	var arc=sin(PI*f)
	var p=origin+route*blend
	p.x=wrapf(p.x,-w.span*.5,w.span*.5)
	p.y=clampf(p.y,-w.latitude_cap,w.latitude_cap)
	# It is already turning when it arrives, and it goes on turning and rising.
	var late=maxf(.0,t-TRIP*.5)
	var on=late*late/(late+2.2)
	var yaw=lerp_angle(yaw0,final_yaw,blend)+.02*t+.046*on
	var d=lerpf(range0,22.,blend)+raise_by*arc*arc+14.*(1.-exp(-on*.045))
	g.centre=p
	g.yaw=yaw
	g.distance=d
	g.focus=p
	g.zoom=d
	g.bearing=yaw
	var b=w.frame(p).rotated(w.up(p),yaw)
	var angle=lerpf(1.105,.035,smoothstep(15.,73.,d))
	angle=lerpf(angle,1.19,blend)
	g.sight.place(p,b,angle,d,dt)
	# Look a little up, so the lanterns have the sky.
	g.cam.rotate_object_local(Vector3.RIGHT,.135*blend)
	g.sky.environment.sky.sky_material.set_shader_parameter("origin",g.cam.position)

func step(result_time,dt):
	var time=result_time-delay
	if skipped>=.0:time=maxf(time,SHOW+maxf(.0,result_time-skipped))
	if time<.0:
		# Whoever is at home already sees it turn from the first moment.
		g.bearing+=.02*dt
		g.camera_step(dt)
		return
	if !entered:
		start_camera()
		yaw0+=.02*dt # no frame without a step where the two moves join
	g.climate.day_shift=dusk0+dusk_by*smoothstep(.0,1.,clampf(time/FALLS,.0,1.))
	camera(time,dt)
	g.climate.update(dt*2.)
	cheer(time)
	lay(time)
	for site in lights:
		var k=maxf(.0,time-TRIP*.55)
		site.ink.set_shader_parameter("age",k)
		var peak=smoothstep(.0,1.42,k)*(1.-.5*smoothstep(3.,6.,k))
		site.lamp.light_energy=site.gain*(2.94+.11*sin(k*2.08))*peak
	if sky_pool:fly(time)

# The lanterns of the village, with their paper, flame and wind, in a pool of their own.
func fly(time):
	var l=g.lanterns
	var was=l.mm
	l.mm=sky_pool
	l.visible=0
	l.eye=g.cam.global_position
	l.heading=-g.cam.global_basis.z
	for item in papers:l.send(null,item,.0,time-item.delay,1.)
	sky_pool.visible_instance_count=l.visible
	l.mm=was
	l.visible=0
