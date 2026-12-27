extends SceneTree
## godot --headless --path . --script res://tests/cycle_test.gd

const Sim := preload("res://game/simulation.gd")
const DT := 1.0 / 60.0
const CAPS := {"rock": .305, "shard": .415, "spike": .525, "elite": .36}
var _events: Array[String] = []
var _failed := 0
var _checked := 0


func _init() -> void:
	_check(Sim.CYCLE_TIME == 300. and Sim.RAIN_START == 150. and Sim.RAIN_TIME == 15., "Five-minute schedule")
	_speed_curve()
	_cycle_health()
	_phase_continuity(150.)
	_phase_continuity(300.)
	_rain()
	_rain_evasion()
	_arrival_and_rings()
	_combat_and_repeat()
	print("Cycle: %d checks, %d failed" % [_checked, _failed])
	quit(1 if _failed else 0)


func _check(ok: bool, label: String) -> void:
	_checked += 1
	if not ok:
		_failed += 1
		push_error(label)


func _at(seconds: float) -> Sim:
	var run := Sim.new()
	run.reset(271, 0)
	run.elapsed = seconds
	_events.clear()
	run.event.connect(func(id: String, _pos: Vector3, _value: int): _events.append(id))
	return run


func _step(run: Sim, seconds := DT, bomb := false) -> void:
	run.step(seconds, Vector2.ZERO, Vector2.UP, false, false, bomb)


func _count(run: Sim, kind: String) -> int:
	var count := 0
	for b in run.bodies:
		count += int(b.kind == kind)
	return count


func _normal_count(run: Sim) -> int:
	return _count(run, "rock") + _count(run, "spike") + _count(run, "elite")


func _speeds(seconds: float) -> Dictionary:
	# Compare real spawns and fragments, including the upper end of randomized speeds.
	var run := Sim.new()
	var peaks := {}
	for i in 64:
		run.reset(i, 0)
		run.elapsed = seconds
		for wave in 8:
			run._next_drop = 0.
			run._schedule(DT)
		run._break(run._add("rock", Vector3.RIGHT, Vector3.UP, 0.), true)
		for b in run.bodies:
			peaks[b.kind] = maxf(peaks.get(b.kind, 0.), b.speed)
	return peaks


func _speed_curve() -> void:
	var early := _speeds(45.)
	var before_rain := _speeds(149.)
	var after_rain := _speeds(165.)
	var midway := _speeds(232.5)
	var late := _speeds(299.)
	var next := _speeds(345.)
	for kind in CAPS:
		var base: float = early.get(kind, 0.)
		var peak: float = late.get(kind, 0.)
		_check(base > 0. and absf(base - before_rain.get(kind, 0.)) < .005
				and absf(base - next.get(kind, 0.)) < .005, kind + " stays slow before rain and resets next cycle")
		_check(absf(base - after_rain.get(kind, 0.)) < .005 and base < midway.get(kind, 0.)
				and midway.get(kind, 0.) < peak, kind + " only accelerates gradually after 2:45")
		_check(peak <= CAPS[kind] + .00001 and peak > CAPS[kind] - .01,
				kind + " accelerates toward half its previous speed cap")
	_check(Sim.MOVE_SPEED == .96 and Sim.ENEMY_BULLET_SPEED == .85, "Pilot and elite projectiles retain speed")


func _cycle_health() -> void:
	for i in 3:
		var offset := 300. * i
		var wave := _at(offset + 1.)
		wave._next_drop = 0.
		_step(wave)
		var rock := wave.bodies[0]
		_check(rock.kind == "rock" and rock.hp == [5, 8, 10][i], "Rock HP rounds after scaling")
		wave.elapsed = offset + 60.
		wave._break(rock, true)
		var shards_ok := _count(wave, "shard") >= 3
		for b in wave.bodies:
			if b.kind == "shard":
				shards_ok = shards_ok and b.hp == 2
		_check(shards_ok, "Fragments retain their within-cycle HP")
		var elite := _at(offset + 60.)
		elite._next_drop = 0.
		_step(elite)
		_check(elite.bodies[0].kind == "elite" and elite.bodies[0].hp == [16, 24, 32][i], "Elite HP by cycle")
		var spike := _at(offset + 20.)
		spike._next_drop = 0.
		_step(spike)
		_check(spike.bodies[0].kind == "spike" and spike.bodies[0].hp == [3, 5, 6][i], "Spike HP by cycle")
		var rain := _at(offset + 150. - DT)
		_step(rain)
		_check(rain.bodies[0].rain and rain.bodies[0].hp == 1, "All showers retain one-hit shards")
		var duel := _at(offset + 300. - DT)
		var kept := duel._add("rock", Vector3.RIGHT, Vector3.UP, 0.)
		kept.hp = 2
		_step(duel, Sim.BOSS_INTRO + .1)
		var hp: int = [2400, 3600, 4800][i]
		_check(duel.bodies.has(kept) and kept.hp == 2, "Surviving enemies keep their remaining health")
		_check(duel.boss_max_hp == hp and duel.boss.hp == hp, "Boss HP uses the closing cycle")
		_step(duel, DT, true)
		_check(duel.boss.hp == roundi(.9 * hp), "Nuke removes ten percent of the scaled boss HP")


func _phase_continuity(start: float) -> void:
	var run := _at(start - DT)
	run.invulnerable = 3.
	run._next_drop = 0.
	var rock := run._add("rock", Vector3.UP, Vector3.RIGHT, .2)
	rock.warning = .5
	var spike := run._add("spike", Vector3.RIGHT, Vector3.UP, .34)
	var elite := run._add("elite", run.frame.z.rotated(run.frame.y, .7), Vector3.UP, .26)
	var shot := run._add("enemy_bullet", Vector3.LEFT, Vector3.UP, Sim.ENEMY_BULLET_SPEED)
	var ids := [rock.uid, spike.uid, elite.uid, shot.uid]
	_step(run)
	_check(run.rain_active if start == 150. else run.boss != null, "Phase starts at %s" % start)
	_step(run, Sim.WINDUP_TIME + .1)
	_check(run.bodies.has(rock) and run.bodies.has(spike) and run.bodies.has(elite) and run.bodies.has(shot)
			and ids == [rock.uid, spike.uid, elite.uid, shot.uid], "Existing threats survive transition at %s" % start)
	_check(rock.warning == 0. and rock.pos != Vector3.UP and spike.pos != Vector3.RIGHT
			and shot.distance > 0. and _events.has("barrage"), "Old warnings, enemies and shots remain active")
	_check(_normal_count(run) == 3 and not _events.has("warning"), "Ordinary spawns pause during the event")


func _rain() -> void:
	var run := _at(150. - 1.5 * DT)
	run.invulnerable = 25.
	_step(run)
	_check(not run.rain_active, "No premature rain")
	# Move across the sphere while tracking every announced landing point.
	var targets: Dictionary[int, Vector3] = {}
	var landed := {}
	var valid := true
	var nearby := true
	var locked := true
	var continuous := true
	var last_spawn := -1
	var last_impact := -1
	var close_count := 0
	var drift := Vector3.ZERO
	for i in 15 * 60:
		run.step(DT, Vector2.RIGHT, Vector2.UP, false, false, false)
		valid = valid and run.rain_active and run.boss == null
		for b in run.bodies:
			if not targets.has(b.uid):
				targets[b.uid] = b.pos
				valid = valid and b.kind == "shard" and b.rain and b.warning > .6 and b.warning < 1.05
				var distance := b.pos.angle_to(run.frame.z)
				nearby = nearby and distance >= .119 and distance <= .621
				close_count += int(distance < .35)
				continuous = continuous and i > last_spawn and i - last_spawn <= 15
				last_spawn = i
			if b.warning > 0.:
				locked = locked and b.pos.distance_to(targets[b.uid]) < .0001
			elif not landed.has(b.uid):
				landed[b.uid] = true
				last_impact = i
				locked = locked and b.previous.distance_to(targets[b.uid]) < .0001
				drift += run.frame.transposed() * b.dir
	_check(valid and not landed.is_empty(), "Only warned small meteors arrive from 2:30 to 2:45")
	_check(targets.size() >= 100 and continuous and last_impact >= 14 * 60,
			"A dense stream of individual meteors keeps landing through the final second")
	_check(nearby and close_count >= 25, "New warnings follow the moving pilot at close range")
	_check(locked, "Once shown, each landing point stays fixed on the rotating sphere until impact")
	_check(drift.length() < .7 * landed.size(), "Landed shards scatter instead of travelling in parallel")
	var rolling: Dictionary[int, Vector3] = {}
	for b in run.bodies:
		if landed.has(b.uid):
			rolling[b.uid] = b.pos
	_step(run)
	_check(not run.rain_active and _events.count("rain_start") == 1 and _events.count("rain_end") == 1,
			"Single rain start and end at the scheduled times")
	var continuing := 0
	for b in run.bodies:
		if rolling.has(b.uid) and b.pos != rolling[b.uid] and run._hazards.has(b):
			continuing += 1
	_check(continuing > 0 and continuing == rolling.size(), "All landed meteors keep moving and colliding at 2:45")
	_step(run, 4.)
	_check(_normal_count(run) > 0, "Regular spawns resume after the shower")
	_check(_count(run, "shard") > 0, "Rain debris coexists with the resumed ordinary waves")


func _rain_evasion() -> void:
	# Same full-strength gun, same sweep, only movement changes.
	var hit_while_still := 0
	var hit_while_moving := 0
	for sample in 6:
		for moving in [false, true]:
			var run := Sim.new()
			run.reset(sample, 0)
			run.elapsed = Sim.RAIN_START - DT
			run.level = Sim.MAX_LEVEL
			var move := Vector2.RIGHT if moving else Vector2.ZERO
			for i in 15 * 60:
				var aim := Vector2.LEFT.rotated(i * DT * 2.2)
				run.step(DT, move, aim, true, false, false)
				if run.lives < 3:
					if moving:
						hit_while_moving += 1
					else:
						hit_while_still += 1
					break
	_check(hit_while_still >= 5, "Stationary sweeping fire cannot reliably clear the shower")
	_check(hit_while_moving < hit_while_still, "Flying away from marked impacts rewards movement")


func _arrival_and_rings() -> void:
	var run := _at(300. - 1.5 * DT)
	var loot := run._add("drop", Vector3.FORWARD, Vector3.UP, 0.)
	loot.reward = "points"
	var gem := run._add("gem", Vector3.LEFT, Vector3.UP, 0.)
	_step(run)
	_check(run.boss == null, "No premature boss")
	_step(run)
	var boss := run.boss
	_check(boss != null and boss.kind == "boss" and boss.warning > 0. and _events.count("boss_in") == 1,
			"Boss introduction starts at 5:00")
	if boss == null:
		return
	_check(run.bodies.has(loot) and run.bodies.has(gem), "Boss arrival keeps pickups")
	run._add("bullet", boss.pos, boss.dir, Sim.BULLET_SPEED)
	_step(run, Sim.BOSS_INTRO - .1, true)
	_check(run.boss == boss and boss.hp == run.boss_max_hp and boss.warning > 0.
			and _count(run, "enemy_bullet") == 0, "Invulnerable, non-firing introduction")
	for i in 6 * 60:
		_step(run)
		if _count(run, "enemy_bullet") > 0:
			break
	var ring: Array[Vector3] = []
	for b in run.bodies:
		if b.kind == "enemy_bullet":
			ring.append(b.dir.slide(boss.pos).normalized())
	var spaced := ring.size() == 16 and ring.size() == Sim.BOSS_COUNT
	for direction in ring:
		var target := direction.rotated(boss.pos, TAU / Sim.BOSS_COUNT)
		var found := false
		for other in ring:
			found = found or target.distance_to(other) < .001
		spaced = spaced and found
	_check(spaced and boss.warning <= 0., "One equally spaced 16-shot circle on the boss tangent plane")
	run.invulnerable = 12.
	_step(run, 8.)
	_check(_normal_count(run) == 0 and _count(run, "boss") == 1, "No ordinary spawns during the fight")
	run.elapsed = 449.99
	_step(run)
	_check(not run.rain_active and not _events.has("rain_start"), "A long boss fight skips overlapping rain")
	run.elapsed = 599.99
	_step(run)
	_check(run.boss == boss and _events.count("boss_in") == 1, "No duplicate boss if a fight lasts another cycle")


func _combat_and_repeat() -> void:
	var run := _at(299.99)
	_step(run, Sim.BOSS_INTRO + .1)
	var boss := run.boss
	_check(boss != null and boss.warning <= 0., "Boss becomes vulnerable")
	if boss == null:
		return
	var full := boss.hp
	boss.pos = run.frame.z.rotated(run.frame.y, .75)
	boss.dir = run.frame.y
	run.step(Sim.DASH_TIME, Vector2.RIGHT, Vector2.UP, false, true, false)
	_check(run.boss == boss and boss.hp == full and run.lives == 3
			and run.frame.z.distance_to(Vector3.RIGHT) < .0001, "Dash passes through without killing the boss")
	boss.pos = run.frame.z.rotated(run.frame.y, 1.8)
	_step(run, DT, true)
	_check(boss.hp == full, "Out-of-range nuke does no damage")
	boss.pos = run.frame.z.rotated(run.frame.y, .7)
	_step(run, DT, true)
	var damage := full - boss.hp
	_check(absf(damage - full * .1) <= 1. and run.bombs == 1, "Local nuke removes 10 percent of maximum HP")
	run.shields = 1
	run._add("enemy_bullet", run.frame.z, run.frame.y, 0.)
	_step(run)
	_check(run.shields == 0 and run.bombs == 1 and run.lives == 3 and boss.hp == full - 2 * damage,
			"Shield absorbs a hit and detonates without spending a bomb")
	run._add("enemy_bullet", -run.frame.z, run.frame.y, 0.)
	run._add("enemy_bullet", run.frame.z, run.frame.y, 0.)
	_step(run)
	_check(run.lives == 2 and run.boss == boss and boss.hp == full - 2 * damage
			and _count(run, "enemy_bullet") == 0, "Death clears bullets but preserves the damaged boss")
	var score := run.score
	var gems := _count(run, "gem")
	run.level = 7
	run.invulnerable = 0.
	run._add("enemy_bullet", run.frame.z, run.frame.y, 0.)
	run._add("bullet", boss.pos, boss.dir, 0.).hp = boss.hp
	_step(run)
	_check(run.boss == null and _events.count("boss_defeated") == 1 and run.score > score
			and run.lives == 2 and _count(run, "enemy_bullet") == 0,
			"Lethal shot rewards once and clears even a projectile about to hit")
	_check(_count(run, "gem") == gems + 24, "Defeating the boss drops exactly 24 gems")
	_step(run, 5.)
	_check(_normal_count(run) > 0 and run.level == 7 and run.bombs == 1 and run.lives == 2,
			"Combat resumes without resetting gear or lives")
	run.invulnerable = 20.
	run.elapsed = 449.99
	_step(run)
	_check(run.rain_active and _events.has("rain_start"), "Rain recurs at 7:30")
	_step(run, Sim.RAIN_TIME)
	# Jump to the next boss while the same shards are still in play.
	var debris := _count(run, "shard")
	run.elapsed = 599.99
	_step(run)
	_check(_events.count("boss_in") == 2 and _count(run, "boss") == 1, "Boss recurs at 10:00")
	_check(debris > 0 and _count(run, "shard") == debris, "The next boss also preserves existing shards")
	# Isolate hull contact from the debris left by the clock jump.
	run._clear_field(false)
	_step(run, Sim.BOSS_INTRO + .5)
	if run.boss:
		run.invulnerable = 0.
		run.boss.pos = run.frame.z
		_step(run)
		_check(run.lives == 1 and run.boss != null, "Ordinary hull contact costs a life")
	run.reset(1, 0)
	_check(not run.rain_active and run.boss == null and run.bodies.is_empty(), "Reset clears all phase state")
