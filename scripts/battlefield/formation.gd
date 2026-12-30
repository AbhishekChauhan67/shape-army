class_name Formation
extends RefCounted
## A group of soldiers sharing one order. The anchor is an invisible point
## that moves with the order; each soldier tries to stand at anchor + slot.

enum Order { HOLD, MARCH, CHARGE, RETREAT, FOLLOW }
const ORDER_NAMES: Array[String] = ["HOLD", "MARCH", "CHARGE", "RETREAT", "FOLLOW"]

var id := 0
var team := 0
var order := Order.MARCH
var members: Array[Unit] = []
var anchor := Vector2.ZERO
## Points to visit before hunting enemies (used for flanking).
var waypoints: Array[Vector2] = []
var retreat_point := Vector2.ZERO

# Refreshed a few times per second by update().
var centroid := Vector2.ZERO
var alive := 0
var visible := 0          # members the enemy can see
var settled := 0.0        # share of members standing where they should
var _waited := 0.0
var pace := 50.0
var engaged := 0.0        # share of members currently fighting
var goal := Vector2.ZERO
var has_goal := false
var _follow_offset := Vector2.ZERO
var _leader: Unit = null


## Re-centres the anchor and stores every member's place relative to it.
func capture_slots() -> void:
	refresh()
	anchor = centroid
	for u in members:
		u.slot = u.pos - anchor
	_leader = null


func refresh() -> void:
	var sum := Vector2.ZERO
	var fighting := 0
	var ready := 0
	alive = 0
	visible = 0
	pace = INF
	for u in members:
		if u.hp > 0.0:
			alive += 1
			sum += u.pos
			pace = minf(pace, u.speed)
			visible += 0 if u.hidden else 1
			ready += 1 if u.state != Unit.State.MOVING else 0
			if u.target:
				fighting += 1
	if alive > 0:
		centroid = sum / alive
		engaged = float(fighting) / alive
		settled = float(ready) / alive
	else:
		pace = 0.0
		engaged = 0.0


func set_order(o: Order, point := Vector2.ZERO) -> void:
	order = o
	waypoints.clear()
	_leader = null
	if o == Order.RETREAT:
		retreat_point = point
	for u in members:
		u.think_timer = 0.0
		if o == Order.RETREAT:
			u.set_target(null)
	if o == Order.HOLD:
		capture_slots()


func update(sim: BattleSim, dt: float) -> void:
	if (sim.tick + id) % 8 == 0:
		refresh()
		if alive == 0:
			return
		if order == Order.MARCH or order == Order.CHARGE:
			var e := sim.nearest_enemy(centroid, team)
			has_goal = e != null
			if e:
				goal = e.pos
		# After a melee, reform where the group stands rather than walking back.
		if order != Order.HOLD and order != Order.RETREAT and engaged > 0.4:
			anchor = anchor.lerp(_mean_anchor(), 0.5)
	if alive == 0:
		return
	match order:
		Order.MARCH, Order.CHARGE:
			var dest := goal
			if not waypoints.is_empty():
				dest = waypoints[0]
				if anchor.distance_squared_to(dest) < 900.0:
					waypoints.remove_at(0)
			elif not has_goal:
				return
			# Wait for stragglers and for members that are busy fighting.
			var lag := anchor.distance_to(centroid)
			# Slots that fall in a river leave the group short of the anchor for
			# good, so also go on once everyone has got as far as they can.
			var go := lag < 70.0 or settled > 0.6 or _waited > 6.0
			if engaged < 0.4 and go:
				anchor = anchor.move_toward(dest, pace * dt * (1.0 if lag < 35.0 else 0.4))
				_waited = maxf(_waited - dt * 2.0, 0.0) if lag >= 70.0 else 0.0
			else:
				_waited += dt
		Order.RETREAT:
			anchor = anchor.move_toward(retreat_point, pace * dt)
			if anchor.distance_squared_to(retreat_point) < 4.0 and centroid.distance_squared_to(retreat_point) < 3600.0:
				set_order(Order.HOLD)
		Order.FOLLOW:
			if _leader == null or _leader.hp <= 0.0:
				_leader = sim.nearest_commander(centroid, team, self)
				if _leader == null:
					set_order(Order.MARCH)
					return
				_follow_offset = (centroid - _leader.pos).limit_length(140.0)
			anchor = _leader.pos + _follow_offset


func _mean_anchor() -> Vector2:
	var sum := Vector2.ZERO
	var n := 0
	for u in members:
		if u.hp > 0.0:
			sum += u.pos - u.slot
			n += 1
	return sum / n if n > 0 else anchor
