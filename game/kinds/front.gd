extends "res://kinds/base.gd"

# The four armies. war_front.gd still owns every rule, this only answers for
# it. In mission 9 the brother stands with Green: caravan[0], unarmed as far
# as the armies care, never killed. When he is hurt he sits down behind the
# line until he has his breath back.
const Oracle=preload("res://oracle.gd")
const REST=14
var pair=[]
var mark

func brother():
	if v.index!=8 or s().caravan.is_empty():return null
	var u=g.by_id(s().caravan[0])
	return u if u and !u.team else null

func step():
	if v.index!=8 or s().clock%16:return
	var u=brother()
	if !u:
		if s().clock%(4*HZ)==0:v.guest(w.CROWN+Vector2(-5,1))
		return
	if aux("rest")>s().clock:
		u.hp=minf(u.max,u.hp+1.6)
		if u.p.distance_to(_rear())>2.:Oracle.walk(g,u,_rear(),1.5)
		return
	if u.hp<u.max*.3:
		s().aux.rest=s().clock+REST*HZ
		g.combat.unpin(u)
		u.hp=maxf(u.hp,6.)
		return
	Oracle.tend(u)
	if !u.foe:Oracle.walk(g,u,_post(),2.2)

func _rear():
	var p=w.nearest(w.CROWN+Vector2(-7.5,1.5),6)
	return p if p!=null else w.CROWN
func _post():
	var p=w.nearest(w.CROWN.lerp(v.front.target(),.35)+Vector2(-1.8,.4),5)
	return p if p!=null else w.CROWN

func done():return (s().clock&3)==0 and v.front.won()
func target():return v.front.target()
func hint():
	if v.front.wave()==3 and v.front.status()=="Navigator to Crown":return "Bring the Navigator or six of your own fighters to Crown."
	if v.front.wave()==3 and v.front._row().get("secure",0)>0:return "Crown is nearly ours. Keep the Navigator and your fighters there."
	if v.front.wave()==3 and v.front._row().has("counter"):return "Attack at the marker and keep the Navigator at Crown."
	return ""
func progress():return v.front.status() if v.front.wave() else "To the Oracle"
func ratio():return maxi(0,v.front.wave()-1)/3.
func render(dt):
	if v.index!=8:return
	if pair.is_empty():
		pair=Oracle.make_lamp(g)
		nodes.append_array(pair)
	Oracle.hold_lamp(g,pair,brother())
	mark=Oracle.sign(self,mark,dt,brother())
