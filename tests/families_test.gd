extends SceneTree
## godot --headless --path . --script res://tests/families_test.gd

const Sim := preload("res://game/simulation.gd")
const DT := 1. / 60.
var _checked := 0
var _failed := 0
var _events: Array[String] = []


func _init() -> void:
	_rotation()
	_beetle_shots()
	_elite_ram()
	_king()
	_magma()
	_jellies()
	_queen()
	_tide_hits()
	_collisions()
	print("Enemy families: %d checks, %d failed" % [_checked, _failed])
	quit(1 if _failed else 0)


func _check(ok: bool, label: String) -> void:
	_checked += 1
	if not ok:
		_failed += 1
		push_error(label)


func _at(seconds := 0.) -> Sim:
	var run := Sim.new()
	run.reset(127, 0)
	run.elapsed = seconds
	run._next_drop = INF
	_events.clear()
	run.event.connect(func(id: String, _pos: Vector3, _value: int): _events.append(id))
	return run


func _step(run: Sim, seconds := DT, move := Vector2.ZERO) -> void:
	run.step(seconds, move, Vector2.UP, false, false, false)


func _duel(cycle: int) -> Sim:
	var run := _at(cycle * Sim.CYCLE_TIME - DT)
	_step(run, Sim.BOSS_INTRO + .1)
	return run


func _unit(run: Sim, kind: String, family: int, arc: float) -> Sim.Body:
	var pos := run.frame.z.rotated(run.frame.y, arc)
	var b := run._add(kind, pos, run.frame.z.slide(pos).normalized(), .32)
	b.family = family
	b.hp = 100
	return b


func _volley(run: Sim, pattern: String) -> Array[Sim.Body]:
	var shots: Array[Sim.Body] = []
	for tick in 480:
		_step(run)
		for b in run.bodies:
			if b.kind == "enemy_bullet" and b.shot == pattern:
				shots.append(b)
		if not shots.is_empty():
			break
	_check(not shots.is_empty(), "Live attack produces " + pattern)
	return shots


func _rotation() -> void:
	for i in 7:
		var family: int = [Sim.ORIGINAL, Sim.BEETLE, Sim.TIDE][i % 3]
		var run := _at(i * Sim.CYCLE_TIME + 20.)
		run._next_drop = 0.
		_step(run)
		var mob := run.bodies[0]
		run.elapsed = i * Sim.CYCLE_TIME + 60.
		run._next_drop = 0.
		_step(run)
		var elite: Sim.Body = run.bodies.back()
		_check(mob.kind == "spike" and mob.family == family and elite.kind == "elite"
				and elite.family == family, "Scheduled roster in cycle %d" % (i+1))
		run.elapsed = (i+1) * Sim.CYCLE_TIME - DT
		_step(run)
		_check(run.boss != null and run.boss.family == family and run.boss.warning > 0.,
				"Boss belongs to the closing cycle %d" % (i+1))
		_check(mob.family == family and elite.family == family, "No mid-fight family changes")


func _beetle_shots() -> void:
	for kind in ["spike", "elite"]:
		var run := _at()
		var source := _unit(run, kind, Sim.BEETLE, .94)
		var small: bool = kind == "spike"
		var shots := _volley(run, "ember" if small else "weave")
		_check(shots.size() == (1 if small else 2), "One ember or one crossed pair per volley")
		if shots.size() != (1 if small else 2):
			continue
		if small:
			var aim := run.frame.z.slide(source.pos).normalized()
			_check(aim.dot(shots[0].dir) > .999, "Ember aims down the pilot's great circle")
		# The combat plane is XZ. Dodge to its pole to observe the full life of the shot.
		run.frame = Basis(Vector3.RIGHT, -PI / 2.)
		source.cooldown = INF
		var limit := PI / 2. if small else PI
		var valid := true
		var crossings := 0
		var side := 0.
		for tick in 600:
			if shots[0].slot < 0:
				break
			for b in shots:
				valid = valid and b.pos.is_normalized() and absf(b.pos.dot(b.dir)) < .0001
				valid = valid and is_equal_approx(b.travel_limit, limit) and b.distance <= limit
			if not small:
				var gap := shots[0].pos.y - shots[1].pos.y
				if absf(gap) > .01:
					crossings += int(gap * side < 0.)
					side = gap
			_step(run)
		for b in shots:
			valid = valid and b.slot < 0 and is_equal_approx(b.distance, limit)
		_check(valid, "Projectile stays on sphere and retires at exact range for " + kind)
		if not small:
			_check(crossings >= 2, "The two shots exchange sides repeatedly")
	var close := _at()
	var bug := _unit(close, "spike", Sim.BEETLE, .33)
	close.invulnerable = 10.
	var no_ram := true
	for tick in 300:
		_step(close)
		no_ram = no_ram and bug.action != "ram" and bug.pos.angle_to(close.frame.z) > .16
	_check(no_ram, "A nearby small beetle stays ranged")


func _elite_ram() -> void:
	var run := _at()
	var elite := _unit(run, "elite", Sim.BEETLE, .36)
	for tick in 240:
		_step(run)
		if elite.action == "ram" and elite.windup > 0.:
			break
	_check(elite.action == "ram" and elite.windup > 0., "Approaching a guard triggers a warned ram")
	if elite.windup <= 0.:
		return
	var locked := elite.dir
	_step(run, elite.windup * .5, Vector2.UP)
	_check(elite.dir.distance_to(locked) < .0001, "Guard cannot steer after the charge warning locks")
	_step(run, elite.windup + .15)
	_check(elite.pos.distance_to(elite.previous) > elite.speed * DT, "Guard actually lunges")


func _king() -> void:
	var run := _duel(2)
	var king := run.boss
	run.invulnerable = 60.
	var fired: Array[float] = []
	for tick in 600:
		_step(run)
		for b in run.bodies:
			if b.shot == "magma" and b.age == 0.:
				fired.append(run.elapsed)
		if king.action == "ram":
			break
	_check(fired.size() == 5 and king.action == "ram", "King opens with five fireballs before charging")
	if fired.size() != 5 or king.action != "ram":
		return
	for i in range(1, fired.size()):
		_check(absf(fired[i] - fired[i-1] - .85) < .001, "Fireballs launch 0.85 seconds apart")

	# Dodge sideways during each warning. Neither strike may turn to follow
	# that dodge, but the second must lock onto the new position at the bend.
	for i in 2:
		var start := king.pos
		var locked := run.frame.z.slide(start).normalized()
		var warning := .8 if i == 0 else .6
		_check(king.action == "ram" and is_equal_approx(king.windup, warning)
				and is_equal_approx(king.ram_left, 1.2) and king.dir.dot(locked) > .9999,
				"Each short ram locks its own position and direction before moving")
		_step(run, warning, Vector2.UP if i == 0 else Vector2.RIGHT)
		_check(king.pos.distance_to(start) < .001 and king.dir.dot(locked) > .9999
				and king.windup == 0., "Pilot movement does not shift the marked path")
		var length := 0.
		for tick in 30:
			var before := king.pos
			_step(run)
			length += before.angle_to(king.pos)
		var expected := start * cos(1.2) + locked * sin(1.2)
		_check(absf(length - 1.2) < .001 and king.pos.distance_to(expected) < .001,
				"Each ram travels 1.2 radians along its marked arc in half a second")
	_check(_events.count("ram") == 2 and king.action == "exposed" and is_equal_approx(king.cooldown, 1.5),
			"Exactly two charges open a 1.5-second damage window")
	for i in 2:
		run._add("bullet", king.pos, king.dir, 0.)
	_step(run)
	_check(king.hp == run.boss_max_hp - 3, "Two single-damage hits deal three while exposed")
	_step(run, 1.5 - 2. * DT)
	_check(king.action == "exposed", "Exposure lasts until the final tick")
	var restart := _volley(run, "magma")
	_check(restart.size() == 1 and restart[0].age == 0. and king.sequence == 1
			and _events.count("ram") == 2, "The next cycle starts with a fresh fireball volley")


func _magma() -> void:
	var run := _duel(2)
	var volley := _volley(run, "magma")
	if volley.is_empty():
		return
	var ball := volley[0]
	# Isolate the full fuse and blast from the other four shots.
	run.boss.cooldown = INF
	run.boss.speed = 0.
	_check(is_equal_approx(Sim.MAGMA_LIFE, 4.), "A missed fireball survives for four seconds")
	_check(ball.radius > Sim.RADII.enemy_bullet and Sim.MAGMA_FLASH > 0.
			and Sim.MAGMA_FLASH < Sim.MAGMA_LIFE, "Magma is larger and has an end-of-life warning")
	run.frame = Basis(Vector3.RIGHT, .4)
	var miss := absf(ball.pos.cross(ball.dir).dot(run.frame.z))
	_step(run, .2)
	var corrected := absf(ball.pos.cross(ball.dir).dot(run.frame.z))
	_check(corrected < miss and corrected > .001, "Magma tracks a lateral dodge without snapping")
	# Remain away until the last tick, then stand outside the projectile but inside the blast.
	run.frame = Basis(Quaternion(Vector3.BACK, -ball.pos))
	_step(run, Sim.MAGMA_LIFE - ball.age - DT)
	_check(ball.slot >= 0 and not _events.has("magma_pop"), "Live fireball until the fuse expires")
	var edge := ball.pos.rotated(ball.dir, Sim.MAGMA_BLAST * .85)
	run.frame = Basis(Quaternion(Vector3.BACK, edge))
	_step(run, 2. * DT)
	_check(ball.slot < 0 and _events.count("magma_pop") == 1 and run.lives == 2,
			"Timed magma burst deals area damage exactly once")


func _jellies() -> void:
	for kind in ["spike", "elite"]:
		var run := _at()
		var jelly := _unit(run, kind, Sim.TIDE, .53)
		for tick in 300:
			_step(run)
			if not run.bubbles.is_empty():
				break
		_check(run.bubbles.size() == 1, "First telegraph from " + kind)
		if run.bubbles.is_empty():
			continue
		var first := run.bubbles[0]
		var target := first.pos
		_check(first.owner_uid == jelly.uid and target.distance_to(run.frame.z) < .001,
				"Bubble initially marks the pilot")
		_step(run, .73, Vector2.UP)
		_check(first.pos.distance_to(target) < .001 and not _events.has("bubble_pop"),
				"Delayed bubbles stay fixed while the pilot moves")
		if kind == "elite":
			_check(run.bubbles.size() == 2 and run.bubbles[1].pos.angle_to(target) > .45
					and absf(run.bubbles[1].left - first.left - .65) < .04,
					"Lanterns record two separate positions staggered by .65s")
			_step(run, first.left + DT)
			_check(_events.count("bubble_pop") == 1 and run.bubbles.size() == 1,
					"Only the earlier lantern detonates first")
		run._add("bullet", jelly.pos, jelly.dir, 0.).hp = jelly.hp
		_step(run)
		_check(jelly.slot < 0 and run.bubbles.is_empty(), "Killing the caster cancels pending marks")
	for dash in [false, true]:
		var run := _at()
		_unit(run, "spike", Sim.TIDE, .55)
		for tick in 240:
			_step(run)
			if not run.bubbles.is_empty():
				break
		if run.bubbles.is_empty():
			continue
		_step(run, run.bubbles[0].left - DT)
		run.step(2. * DT, Vector2.UP, Vector2.UP, false, dash, false)
		_check(run.lives == (3 if dash else 2), "Bubble damage obeys active dash state")


func _queen() -> void:
	for wounded in [false, true]:
		var run := _duel(3)
		run.invulnerable = 40.
		if wounded:
			run.boss.hp = roundi(run.boss_max_hp * .5)
		var first := _volley(run, "spiral")
		if first.size() != 3:
			_check(false, "Three queen projectiles per volley")
			continue
		var original := first[0].dir
		var valid := true
		for i in 3:
			valid = valid and absf(first[i].dir.angle_to(first[(i+1)%3].dir) - TAU/3.) < .001
			valid = valid and is_equal_approx(first[i].travel_limit, PI)
		_check(valid, "Queen emits three bearings 120 degrees apart with half-orbit range")
		var origin := run.boss.pos
		var waves := 1
		var last_volley := run.elapsed
		var steady := true
		var reached_limit := false
		for tick in 600:
			# Move off the first line. Later volleys must not aim at the new position.
			_step(run, DT, Vector2.UP if tick < 18 else Vector2.ZERO)
			var spokes := 0
			for b in run.bodies:
				if b.shot == "spiral" and b.age == 0.:
					# The three bearings repeat every eight volleys, without a pause.
					var delta := original.signed_angle_to(b.dir, origin) - waves * deg_to_rad(15.)
					valid = valid and absf(wrapf(delta, -PI/3., PI/3.)) < .001
					valid = valid and is_equal_approx(b.travel_limit, PI)
					spokes += 1
			if spokes:
				steady = steady and absf(run.elapsed - last_volley - .28) < DT
				last_volley = run.elapsed
				valid = valid and spokes == 3
				waves += 1
			for b in first:
				if b.slot < 0 and is_equal_approx(b.distance, PI):
					reached_limit = reached_limit or b.pos.angle_to(-origin) < .01
			if not run.bubbles.is_empty():
				break
		_check(waves == 24 and steady, "Three uninterrupted eight-volley sweeps at 0.28-second intervals")
		_check(valid, "Each triple volley rotates 15 degrees around the locked axis and travels half an orbit")
		_check(reached_limit, "A free spiral shot expires at the antipode")
		_check(run.bubbles.size() == 4 and absf(run.elapsed - last_volley - 1.18) < DT,
				"Tide marks three annuli and a core after the final volley cooldown")
		if run.bubbles.size() != 4:
			continue
		var center := run.frame.z
		var edges := [.90, .68, .46, .24, 0.]
		var interval := .4 if wounded else .5
		for i in 4:
			var mark := run.bubbles[i]
			_check(mark.tide_layer == i and mark.pos.distance_to(center) < .001
					and is_equal_approx(mark.radius, edges[i]) and is_equal_approx(mark.inner_radius, edges[i+1])
					and is_equal_approx(mark.left, .9 + i * interval),
					"Locked tide bands tile the cap and count down from the outside in")
		if wounded:
			_step(run, .3, Vector2.UP)
			for i in 4:
				if run.bubbles.is_empty():
					_check(false, "Tide survives until its final layer fires")
					break
				var next := run.bubbles[0]
				_step(run, next.left - DT)
				_check(next.pos.distance_to(center) < .001 and next.tide_layer == i
						and _events.count("tide_pop") == i, "The next ring holds its original position")
				_step(run)
				_check(run.bubbles.size() == 3-i and _events.count("tide_pop") == i+1,
						"One ring bursts at each deadline")
			# At half health the last spiral shots outlive the tide by four ticks.
			_step(run, .1)
			var restart := _volley(run, "spiral")
			_check(restart.size() == 3 and restart[0].age == 0. and run.boss.sequence == 1
					and run.bubbles.is_empty(), "Spiral restarts at volley one after the tide resolves")
			_step(run, 8.)
			_check(run.bubbles.size() == 4 and _events.count("barrage") == 48,
					"Another complete spiral precedes the second tide")
			run.reset(127, 0)
			_check(run.bubbles.is_empty() and run.boss == null, "Reset clears pending tides")
		else:
			run._add("bullet", run.boss.pos, run.boss.dir, 0.).hp = run.boss.hp
			_step(run)
			var clear := run.bubbles.is_empty() and run.boss == null
			for b in run.bodies:
				clear = clear and b.kind != "enemy_bullet"
			_check(clear, "Killing the queen clears pending tides and rotating bullets")


# Skip the spiral and keep the boss hull clear of every sampled bearing.
func _tide_cast() -> Sim:
	var run := _duel(3)
	run.boss.pos = run.frame.z.rotated(run.frame.y, 1.28)
	run.boss.sequence = 24
	run.boss.cooldown = 0.
	_step(run)
	return run


func _tide_hits() -> void:
	# A pilot waiting in any band is safe during all earlier blasts, then hit.
	var distances := [.79, .57, .35, 0.]
	for layer in 4:
		var covered := true
		for i in (16 if layer < 3 else 1):
			var run := _tide_cast()
			var axis := run.frame.y.rotated(run.frame.z, TAU*i/16.)
			run.frame = Basis(axis, distances[layer]) * run.frame
			_step(run, .9 + layer*.5 - DT)
			covered = covered and run.lives == 3
			_step(run)
			covered = covered and run.lives == 2 and _events.count("tide_pop") == layer+1
		_check(covered, "Tide layer %d hits every bearing only when it bursts" % layer)
	for distance in [.60, .65, .93, .98]:
		var run := _tide_cast()
		run.frame = Basis(run.frame.x, distance) * run.frame
		_step(run, .9)
		var hit: bool = distance == .65 or distance == .93
		_check(run.lives == (2 if hit else 3), "Both edges of the ring account for the pilot radius")

	var dash := _tide_cast()
	_step(dash, .5)
	dash.step(.4-DT, Vector2.UP, Vector2.UP, false, true, false)
	_check(dash.bubbles.size() == 3 and not _events.has("tide_pop"),
			"Dash from the center erases the pearl but leaves all three annuli")
	_step(dash)
	_check(dash.lives == 3 and dash.bubbles.size() == 2 and _events.count("tide_pop") == 1,
			"Dash through the exploding outer annulus is safe")

	var rush := _tide_cast()
	_step(rush, .9, Vector2.UP)
	_check(rush.lives == 2 and _events.count("tide_pop") == 1,
			"Flying straight out at full speed runs into the first blast")

	var dodge := _tide_cast()
	_step(dodge, 1.)
	_step(dodge, 1.4, Vector2.UP)
	_check(dodge.lives == 3 and _events.count("tide_pop") == 4,
			"Timing a move into a spent band avoids damage even without dash")


func _collisions() -> void:
	for pattern in ["ember", "weave", "magma", "spiral"]:
		var run := _at()
		match pattern:
			"ember", "weave":
				_unit(run, "spike" if pattern == "ember" else "elite", Sim.BEETLE, .98)
			"magma":
				run = _duel(2)
			"spiral":
				run = _duel(3)
		var group := _volley(run, pattern)
		if group.is_empty():
			continue
		_step(run, .4)
		var shot := group[0]
		var pellet := run._add("bullet", shot.pos, shot.dir, 0.)
		_step(run)
		_check(shot.slot >= 0 and pellet.slot >= 0, "Player pellet cannot cancel " + pattern)
		run.frame = Basis(Quaternion(Vector3.BACK, shot.pos))
		run.shields = 1
		run.step(DT, Vector2.RIGHT, Vector2.UP, false, true, false)
		_check(shot.slot < 0 and run.lives == 3 and run.shields == 1 and not _events.has("magma_pop"),
				"Dash erases %s without cost or detonation" % pattern)
		var reused := run._add("enemy_bullet", Vector3.RIGHT, Vector3.UP, .85)
		_check(group.has(reused) and reused.family == Sim.ORIGINAL and reused.shot.is_empty()
				and reused.action.is_empty() and reused.travel_limit == Sim.SHOT_RANGE,
				"Pooled %s leaves no state on a regular projectile" % pattern)
	for cycle in [2, 3]:
		var run := _duel(cycle)
		var boss := run.boss
		var toward := Vector2(boss.pos.x, -boss.pos.y).normalized()
		for kind in ["spike", "elite"]:
			var enemy := run._add(kind, boss.pos, boss.dir, 0.)
			enemy.family = boss.family
			enemy.hp = 9999
			enemy.cooldown = INF
		run.step(Sim.DASH_TIME, toward, toward, false, true, false)
		_check(run.kills == 2 and run.lives == 3 and boss.hp == run.boss_max_hp,
				"Dash kills both ranks regardless of HP, but passes through each new boss")
