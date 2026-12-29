extends SceneTree
## godot --headless --path . --script res://tests/simulation_test.gd

const Sim := preload("res://game/simulation.gd")
const DT := 1.0 / 60.0
var _failed := 0
var _checked := 0
var _events: Array[String] = []


func _init() -> void:
	_shop()
	_navigation()
	_shots()
	_weapon_scaling()
	_dash()
	_dash_through_mixed_enemies()
	_impact_and_fragments()
	_bombs_and_lives()
	_enemy_shots()
	_elites()
	_pool()
	_full_run()
	print("Simulation: %d checks, %d failed" % [_checked, _failed])
	quit(1 if _failed else 0)


func _check(ok: bool, label: String) -> void:
	_checked += 1
	if not ok:
		_failed += 1
		push_error(label)


func _isolated() -> Sim:
	var run := Sim.new()
	run.reset(515, 0)
	run._next_drop = INF
	_events.clear()
	run.event.connect(func(id: String, _pos: Vector3, _value: int): _events.append(id))
	return run


func _count(run: Sim, kind: String) -> int:
	var n := 0
	for b in run.bodies:
		if b.kind == kind:
			n += 1
	return n


func _wait(run: Sim, seconds: float) -> void:
	run.step(seconds, Vector2.ZERO, Vector2.UP, false, false, false)


func _shop() -> void:
	var run := _isolated()
	_check(run.level == 1 and run.pellets() == 2 and run.damage() == 1, "Base shotgun")
	_check(not run.buy("life") and not run.buy("bomb") and not run.buy("gun"), "Insufficient funds")
	run.reset(0, 5500)
	_check(not run.buy("unknown") and run.gems == 5500, "Unknown purchase")
	for i in range(2, 11):
		_check(run.buy("gun") and run.level == i, "Shotgun purchase reaches level %d" % i)
	_check(not run.buy("gun") and run.gems == 1000, "No spending past level 10")
	_check(run.buy("bomb") and run.bombs == 4 and run.gems == 700, "Buy bomb")
	_check(run.buy("life") and run.lives == 4 and run.gems == 0, "Buy extra life")
	run.reset(10, 71)
	_check(run.lives == 3 and run.bombs == 3 and run.level == 1 and run.gems == 71, "Reset purchases")


func _navigation() -> void:
	var run := _isolated()
	run.step(.5, Vector2(1, -1), Vector2.DOWN, false, false, false)
	_check(is_equal_approx(run.frame.z.angle_to(Vector3.BACK), .5 * Sim.MOVE_SPEED), "No diagonal speed gain")
	_check(run.frame.z.x > 0 and run.frame.z.y > 0 and run.heading == Vector2.DOWN, "Independent aim")
	run.step(.5, Vector2(-1, 1), Vector2.UP, false, false, false)
	run.step(TAU / Sim.MOVE_SPEED, Vector2.UP, Vector2.LEFT, false, false, false)
	_check(run.frame.z.distance_to(Vector3.BACK) < .0001 and run.frame.x.distance_to(Vector3.RIGHT) < .0001,
			"Parallel transport through both poles")


func _shots() -> void:
	var run := _isolated()
	run.step(DT, Vector2.ZERO, Vector2.RIGHT, true, false, false)
	_check(run.bodies.size() == 2 and _events.count("shoot") == 1, "Dual shot")
	var first := run.bodies[0]
	var second := run.bodies[1]
	_check(first.pos.x > 0 and first.pos.y * second.pos.y < 0, "Symmetric spread around cursor")
	_wait(run, Sim.SHOT_RANGE / Sim.BULLET_SPEED - DT - .0001)
	_check(run.bodies.size() == 2 and first.distance < Sim.SHOT_RANGE, "Live before range limit")
	_wait(run, DT)
	_check(run.bodies.is_empty() and is_equal_approx(first.pos.angle_to(Vector3.BACK), deg_to_rad(100.0))
			and is_equal_approx(first.distance, Sim.SHOT_RANGE), "Expire exactly 100 degrees away")
	run.level = 10
	run.step(DT, Vector2.ZERO, Vector2.UP, true, false, false)
	_check(run.bodies.size() == 7 and run.bodies[0].hp == 3, "Full-level volley damage")
	# A grazing contact occurs between frames with neither endpoint overlapping.
	var shard := run._add("shard", Vector3.BACK, Vector3.RIGHT, 0.0)
	var a := Vector3(-.032, .061, 1).normalized()
	var b := Vector3(.032, .061, 1).normalized()
	_check(run._touches(a, b, .013, shard), "Swept pellet contact")


func _weapon_scaling() -> void:
	# Expected cumulative bonuses in percent, including the speed plateau at level 7.
	const RATE_PCT := [0, 0, 0, 0, 0, 2, 2, 4, 6, 8]
	const SPEED_PCT := [0, 0, 0, 0, 0, 3, 3, 6, 9, 12]
	for level in range(1, 11):
		var run := _isolated()
		run.level = level
		var count := 7 if level >= 7 else mini(level + 1, 6)
		var strength := maxi(1, level - 7)
		var rate: float = (1.0 + RATE_PCT[level - 1] / 100.0) / .16
		var speed: float = 3.85 * (1.0 + SPEED_PCT[level - 1] / 100.0)
		_check(run.pellets() == count and run.damage() == strength, "Shotgun volley at level %d" % level)
		_check(is_equal_approx(run.fire_interval(), 1.0 / rate) and is_equal_approx(run.bullet_speed(), speed),
				"Shotgun rate and speed at level %d" % level)
		run.step(DT, Vector2.ZERO, Vector2.UP, true, false, false)
		var valid := _count(run, "bullet") == count
		for shot in run.bodies:
			valid = valid and shot.hp == strength and is_equal_approx(shot.speed, speed)
		_check(valid, "Emitted pellet count, damage and speed at level %d" % level)
		if level < 5:
			continue
		# Count actual volleys at 60 Hz, allowing one shot at the window boundary.
		for i in range(1, 12 * 60):
			run.step(DT, Vector2.ZERO, Vector2.UP, true, false, false)
		_check(absf(_events.count("shoot") - rate * 12.0) <= 1.0 and is_equal_approx(run.bodies.back().speed, speed),
				"Sustained fire and emitted pellet speed at level %d" % level)
	var maxed := _isolated()
	maxed.level = 10
	maxed.step(DT, Vector2.ZERO, Vector2.UP, true, false, false)
	var pellet := maxed.bodies[0]
	_wait(maxed, deg_to_rad(100.0) / (3.85 * 1.12) - DT - .0001)
	_check(maxed.bodies.size() == 7 and pellet.distance < Sim.SHOT_RANGE, "Max-level volley lives until range limit")
	_wait(maxed, DT)
	_check(maxed.bodies.is_empty() and is_equal_approx(pellet.pos.angle_to(Vector3.BACK), deg_to_rad(100.0)),
			"Faster pellets still expire exactly 100 degrees away")


func _dash() -> void:
	var run := _isolated()
	for i in 5:
		var angle := .26 + i * .30
		var p := Vector3(sin(angle), 0, cos(angle))
		var target := run._add(["rock", "shard", "enemy_bullet", "spike", "elite"][i], p, Vector3.UP, 0.0)
		target.hp = 100
		target.cooldown = 1.0
	run.step(Sim.DASH_TIME * .25, Vector2.RIGHT, Vector2.UP, true, true, false)
	_check(run.frame.z.angle_to(Vector3.BACK) < PI * .125, "Dash eases in")
	_check(is_equal_approx(Sim.dash_arc(Sim.DASH_TIME * .25), run.frame.z.angle_to(Vector3.BACK))
			and Sim.dash_arc(-1.0) == 0.0 and is_equal_approx(Sim.dash_arc(2.0), PI * .5),
			"Trail and simulation share the eased arc and endpoints")
	run.step(Sim.DASH_TIME * .75, Vector2.LEFT, Vector2.DOWN, true, true, false)
	_check(run.frame.z.distance_to(Vector3.RIGHT) < .0001 and run.heading == Vector2.RIGHT,
			"Dash locks direction for a quarter circumference")
	_check(run.kills == 4 and run.lives == 3 and _count(run, "shard") == 0, "Dash kills without splitting")
	_check(_count(run, "enemy_bullet") == 0 and _count(run, "elite") == 0, "Dash clears bullets and elites")
	_check(not _events.has("shoot") and _events.count("dash") == 1, "No fire or redirection during dash")
	_check(run.dash_left == 0 and run.charge == 0, "Recharge starts after dash")
	run.step(DT, Vector2.ZERO, Vector2.UP, true, true, false)
	_check(run.dash_left == 0 and _count(run, "bullet") == 2, "Can fire but cannot dash during cooldown")
	_wait(run, Sim.DASH_COOLDOWN - 2.0 * DT)
	_check(run.charge < 1.0 and not _events.has("ready"), "No early recharge cue")
	_wait(run, DT)
	_check(run.charge == 1.0 and _events.count("ready") == 1, "Full recharge")
	_wait(run, .45)
	_check(_events.count("ready") == 1, "No repeated cue while already charged")
	run.step(Sim.DASH_TIME, Vector2.ZERO, Vector2.UP, false, true, false)
	_check(run.frame.z.distance_to(Vector3.UP) < .0001, "Stationary dash uses aim")


func _dash_through_mixed_enemies() -> void:
	var run := _isolated()
	var spike := run._add("spike", Vector3.RIGHT, Vector3.UP, 0.)
	run.elapsed = Sim.CYCLE_TIME - DT
	_wait(run, Sim.BOSS_INTRO + .1)
	if not run.boss:
		_check(false, "Boss arrives alongside the spike")
		return
	# The boss is checked first. Passing through it must not mask the smaller target.
	spike.pos = run.boss.pos
	var toward := Vector2(spike.pos.x, -spike.pos.y).normalized()
	run.step(Sim.DASH_TIME, toward, toward, false, true, false)
	_check(run.kills == 1 and _count(run, "spike") == 0 and run.lives == 3
			and run.boss != null and run.boss.hp == Sim.BOSS_HP,
			"Dash destroys a surviving spike inside the boss without damaging the boss")


func _impact_and_fragments() -> void:
	var run := _isolated()
	var pos := Vector3(0, sin(.5), cos(.5))
	var rock := run._add("rock", pos, Vector3.RIGHT, 0.0)
	rock.warning = .1
	run._add("bullet", pos, Vector3.RIGHT, Sim.BULLET_SPEED)
	_wait(run, DT)
	_check(_count(run, "rock") == 1 and rock.warning > 0, "Unlanded warnings are not targets")
	_wait(run, .12)
	_check(_events.count("impact") == 1, "One impact per landing")
	run._add("bullet", Vector3.BACK, Vector3.UP, Sim.BULLET_SPEED)
	_wait(run, .12)
	var n := _count(run, "shard")
	_check(run.kills == 1 and n >= 3 and n <= 5 and _count(run, "rock") == 0, "Large meteor splits")
	var shard: Sim.Body
	for body in run.bodies:
		if body.kind == "shard":
			shard = body
			break
	if not shard:
		return
	run._add("bullet", shard.pos, shard.dir, Sim.BULLET_SPEED)
	_wait(run, DT)
	_check(_count(run, "shard") == n - 1 and _count(run, "gem") >= 1 and run.score == 120,
			"Small meteor drops crystal")
	var pickup := run._add("gem", Vector3(.23, 0, 1).normalized(), Vector3.UP, 0)
	_wait(run, .15)
	_check(not run.bodies.has(pickup) and run.gems >= 2 and _events.has("gem"), "Crystal magnet and credit")


func _bombs_and_lives() -> void:
	var run := _isolated()
	_check(is_equal_approx((1.0 - cos(Sim.BOMB_RADIUS)) * .5, 1.0 / 3.0), "One third of sphere by area")
	var edge := Vector3.BACK.rotated(Vector3.UP, Sim.BOMB_RADIUS)
	var beyond := Vector3.BACK.rotated(Vector3.UP, Sim.BOMB_RADIUS + .001)
	run._add("rock", edge, Vector3.UP, 0.0)
	run._add("spike", Vector3.BACK, Vector3.UP, 0.0)
	run._add("rock", edge, Vector3.UP, 0.0).warning = 1
	run._add("enemy_bullet", edge, Vector3.UP, 0.0)
	var outside := run._add("rock", beyond, Vector3.UP, 0.0)
	var warning := run._add("rock", Vector3.FORWARD, Vector3.UP, 0.0)
	warning.warning = 1
	var distant_shot := run._add("enemy_bullet", Vector3.LEFT, Vector3.UP, 0.0)
	var friendly := run._add("bullet", Vector3(.3, 0, 1).normalized(), Vector3.UP, 0.0)
	run.step(.05, Vector2.ZERO, Vector2.UP, false, false, true)
	_check(run.bombs == 2 and run.lives == 3 and run.kills == 2 and _events.count("bomb") == 1,
			"One bomb clears landed targets up to the cap edge")
	_check(run.bodies.has(outside) and run.bodies.has(warning) and run.bodies.has(distant_shot)
			and run.bodies.has(friendly), "Bomb preserves distant targets, warnings, shots and friendly pellets")
	_check(_count(run, "gem") + 4 == run.bodies.size(), "Nearby warnings and hostile shots removed without fragments")
	run.bombs = 0
	run._add("spike", Vector3.BACK, Vector3.UP, 0.0)
	run._add("shard", Vector3.RIGHT, Vector3.UP, 0.0)
	run._add("rock", Vector3.LEFT, Vector3.UP, 0.0).warning = .8
	run.step(DT, Vector2.ZERO, Vector2.UP, false, false, true)
	_check(run.lives == 2 and run.bombs == 0 and run.kills == 2 and _count(run, "gem") == run.bodies.size(),
			"No free bombs; contact costs one life and clears all hazards")
	run._add("rock", run.frame.z, run.frame.x, 0.0)
	_wait(run, DT)
	_check(run.lives == 2 and run.invulnerable > 0 and not run.over, "Respawn protection")
	_wait(run, run.invulnerable + DT)
	_check(run.lives == 1 and not run.over, "Contact after protection expires")
	run.invulnerable = 0
	run._add("shard", run.frame.z, run.frame.x, 0.0).age = .5
	_wait(run, DT)
	_check(run.over and run.lives == 0 and _events.count("death") == 3 and _events.count("over") == 1,
			"Final life ends the run once")
	var t := run.elapsed
	run.gems = 500
	_wait(run, 1.0)
	_check(run.elapsed == t and not run.buy("life") and run.lives == 0, "Game over freezes simulation")
	run.reset(99, 5)
	_check(not run.over and run.score == 0 and run.kills == 0 and run.elapsed == 0
			and run.bodies.is_empty() and run.charge == 1.0, "Clean restart")


func _enemy_shots() -> void:
	var run := _isolated()
	var bullet := run._add("enemy_bullet", Vector3.RIGHT, Vector3.UP, 1.0)
	_wait(run, Sim.SHOT_RANGE - .0001)
	_check(run.bodies.size() == 1, "Enemy shot remains before limit")
	_wait(run, DT)
	_check(run.bodies.is_empty() and is_equal_approx(bullet.pos.angle_to(Vector3.RIGHT), deg_to_rad(100.0)),
			"Enemy shots have the same 100 degree range")
	run._add("elite", Vector3.FORWARD, Vector3.UP, 0.0)
	run._add("enemy_bullet", Vector3.RIGHT, Vector3.UP, 1.0)
	run._add("enemy_bullet", Vector3.BACK, Vector3.UP, 1.0)
	_wait(run, DT)
	_check(run.bodies.is_empty() and run.lives == 2 and run.kills == 0, "Enemy shot kills and clears both hemispheres")
	run._add("enemy_bullet", Vector3.BACK, Vector3.UP, 1.0)
	_wait(run, DT)
	_check(run.bodies.is_empty() and run.lives == 2, "Respawn absorbs bullet")


func _elites() -> void:
	var run := _isolated()
	run.elapsed = Sim.ELITE_START - 1.0
	run._next_drop = 0.0
	_wait(run, DT)
	_check(_count(run, "elite") == 0, "No early elite")
	run.elapsed = Sim.ELITE_START
	run._next_drop = 0.0
	_wait(run, DT)
	_check(_count(run, "elite") == 1 and run.bodies.back().warning > 0, "Single first elite with landing warning")

	run = _isolated()
	var origin := Vector3.BACK.rotated(Vector3.UP, 1.0)
	var elite := run._add("elite", origin, Vector3.UP, .5)
	_wait(run, DT)
	var locked := elite.dir
	_check(elite.windup == Sim.WINDUP_TIME and _events.count("charge") == 1,
			"Distinct charge event and countdown")
	run.step(Sim.WINDUP_TIME * .5, Vector2.UP, Vector2.UP, false, false, false)
	_check(elite.windup > 0 and elite.pos == origin and elite.dir == locked
			and _count(run, "enemy_bullet") == 0, "Charge locks position and direction, with no early shots")
	_wait(run, Sim.WINDUP_TIME * .5)
	_check(_events.count("barrage") == 1 and _count(run, "enemy_bullet") == 12,
			"One complete twelve-way volley")
	var radial := true
	var shots := 0
	for b in run.bodies:
		if b.kind == "enemy_bullet":
			var expected := locked.rotated(origin, shots * TAU / Sim.BARRAGE_COUNT)
			radial = radial and b.dir.distance_to(expected) < .0001 and b.pos.distance_to(origin) < .0001
			radial = radial and is_equal_approx(b.speed, .85)
			shots += 1
	_check(radial and shots == 12, "Even radial spacing around original aim at .85 radians per second")
	run.invulnerable = 8
	_wait(run, Sim.SHOT_RANGE / Sim.ENEMY_BULLET_SPEED + .1)
	_check(_count(run, "enemy_bullet") == 0 and _events.count("charge") == 1, "Dodge window before recharge")
	_wait(run, Sim.BARRAGE_COOLDOWN - Sim.SHOT_RANGE / Sim.ENEMY_BULLET_SPEED + .1)
	_check(elite.windup > 0 and _events.count("charge") == 2, "Surviving elite charges again")
	run._add("bullet", elite.pos, elite.dir, 0.0)
	_wait(run, Sim.WINDUP_TIME + DT)
	_check(run.kills == 1 and run.score == 1000 and _count(run, "gem") >= 6 and _events.count("barrage") == 1,
			"Killing during charge prevents firing and awards crystals")

	run = _isolated()
	run.elapsed = 70
	run._elite_waves = 2
	run._next_drop = 0.0
	_wait(run, DT)
	_check(_count(run, "elite") == 2, "Late adjacent elite pair")
	if run.bodies.size() < 2:
		return
	var a := run.bodies[0]
	var b := run.bodies[1]
	var gap := a.pos.angle_to(b.pos)
	_check(gap > a.radius + b.radius and gap < .6, "Adjacent landings do not overlap")
	run.invulnerable = 25
	run._next_drop = INF
	for i in 900:
		run.step(DT, Vector2.UP.rotated(i * .007), Vector2.UP, false, false, false)
		gap = minf(gap, a.pos.angle_to(b.pos))
	_check(gap > a.radius + b.radius, "Elite pair stays separated while moving")


func _pool() -> void:
	var run := _isolated()
	var target := run._add("elite", Vector3.BACK.rotated(Vector3.UP, .7), Vector3.UP, 0)
	target.flash = .4
	target.distance = .8
	target.windup = .3
	target.cooldown = .9
	target.attracted = true
	var id := target.uid
	run.step(DT, Vector2.ZERO, Vector2.UP, false, false, true)
	_check(target.uid == id and not run.bodies.has(target) and _count(run, "gem") >= 6,
			"Elite drops a large reward without recycling within the same step")
	var shot := run._add("bullet", Vector3.RIGHT, Vector3.UP, Sim.BULLET_SPEED)
	_check(shot == target and shot.uid > id and shot.hp == 1 and shot.flash == 0 and shot.distance == 0
			and shot.windup == 0 and shot.cooldown == 0 and not shot.attracted, "Reused body has fresh state and ID")
	var last := shot.uid
	run.reset(212, 0)
	_check(run._add("gem", Vector3.BACK, Vector3.UP, 0).uid > last, "Unique IDs survive reset")


func _full_run() -> void:
	var run := _isolated()
	run.reset(73, 0)
	_wait(run, .5)
	_check(run.bodies.size() == 1 and run.bodies[0].warning > 0 and _events.has("warning"), "Initial warning")
	_wait(run, 120)
	_check(run.over and run.lives == 0 and run.elapsed > 8.0, "Idle player eventually loses")
	# Keep this stress run alive while it reaches the fastest spawn phase.
	run.reset(91, 0)
	run.invulnerable = 300
	run.level = 10
	var spike_seen := false
	var peak := 0
	var valid := true
	for i in 240 * 60:
		var t := i * DT
		run.step(DT, Vector2.RIGHT.rotated(t * .6), Vector2.UP.rotated(t * 2.2), true, i % 205 == 0, false)
		peak = maxi(peak, run.bodies.size())
		if i % 60 == 0:
			for b in run.bodies:
				spike_seen = spike_seen or b.kind == "spike"
				valid = valid and absf(b.pos.length_squared() - 1) < .0001 and absf(b.pos.dot(b.dir)) < .0001
				valid = valid and run.bodies[b.slot] == b
	_check(spike_seen and run.kills > 0 and run.gems > 0, "Sustained pressure with spikes and pickups")
	_check(valid and is_equal_approx(run.frame.determinant(), 1), "No spherical drift")
	_check(peak < 300 and run._pool.size() <= Sim.MAX_POOL, "Bounded active set and pool")
	print("Stress: 240 simulated seconds, peak %d bodies, %d kills, %d gems" % [peak, run.kills, run.gems])
