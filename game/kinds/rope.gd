extends "res://kinds/together.gd"

# Two pairs of hands on a bell rope, and the man who swore he'd never touch
# it again. He walks down from Crown by himself. Nothing is rung without him.
const Shore=preload("res://m08_shore.gd")
const LATE=55

func site():return v.destination()
func spot():
	var q=w.nearest(Shore.bell(v)+Vector2(-.55,-.5),5)
	return q if q!=null else site()

# The rope hangs beside the beacon. Hands count at either of them.
func crew():
	return near(site(),ring())+near(spot(),3.).filter(func(u):return u.p.distance_to(site())>=ring())
func target():return spot()

func enter():
	Shore.keeper(v,w.CROWN)

func here():
	var u=Shore.keeper(v,site())
	return u!=null and u.p.distance_to(spot())<2.6

func working():
	return super.working() and (here() or age()>LATE*HZ)

func step():
	var u=Shore.keeper(v,site())
	if u and s().clock%20==0 and u.p.distance_to(spot())>1.2 and u.index>=u.route.size():g.order(u,spot())
	if s().timer==0 and working():v.tale.event("both")
	super.step()

func leave():
	var u=Shore.keeper(v)
	if u:
		u.anchor=u.p
		u.goal=u.p

func lacking():return v.short_handed(site(),int(task().n))
func hint():
	if lacking():return v.more_over()
	if crew().size()>=int(task().n) and !here():return "The keeper is coming down from Crown. Wait for him at the rope."
	return ""

func progress():
	if crew().size()>=int(task().n) and !here():return "Waiting for him"
	return super.progress()

func swing():return .05*sin(g.elapsed*3.) if s().timer>0 else .0
