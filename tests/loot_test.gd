extends SceneTree
## godot --headless --path . --script res://tests/loot_test.gd

const Sim := preload("res://game/simulation.gd")
const DT := 1.0 / 60.0
const REWARDS := ["points", "upgrade", "nuke", "shield"]
var _failed := 0
var _checked := 0
var _events: Array[String] = []


func _init() -> void:
	_chances()
	_rock_rewards()
	_dash_and_bomb()
	_persistence()
	_pickups()
	_shields()
	_protection_priority()
	_reuse()
	print("Loot: %d checks, %d failed" % [_checked, _failed])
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


func _step(run: Sim, seconds := DT, bomb := false) -> void:
	run.step(seconds, Vector2.ZERO, Vector2.UP, false, false, bomb)


func _at(run: Sim, kind: String, angle: float) -> Sim.Body:
	return run._add(kind, run.frame.z.rotated(run.frame.y, angle), run.frame.y, 0.0)


func _drop(run: Sim, reward: String, angle := 0.0) -> Sim.Body:
	var item := _at(run, "drop", angle)
	item.reward = reward
	return item


func _of_kind(run: Sim, kind: String) -> Array[Sim.Body]:
	var matches: Array[Sim.Body] = []
	for b in run.bodies:
		if b.kind == kind:
			matches.append(b)
	return matches


func _chances() -> void:
	var run := _isolated()
	for level in range(1, 11):
		run.level = level
		var upgrade := .20 * pow(.5, level - 1) if level < 10 else 0.0
		_check(run.loot_chances().distance_to(Vector3(upgrade, .05, .03)) < .0000001,
				"Conditional odds at level %d" % level)
	run.level = 1
	_drop(run, "shield", PI)
	_drop(run, "points", PI)
	_drop(run, "nuke", PI)
	_check(run.loot_chances().is_equal_approx(Vector3(.20, .05, .03)), "Other pickups do not reserve upgrades")
	_drop(run, "upgrade", PI)
	_drop(run, "upgrade")
	var reserved := run.loot_chances()
	_check(reserved.is_equal_approx(Vector3(.05, .05, .03)), "Each unclaimed upgrade halves the next chance")
	_step(run)
	_check(run.level == 2 and run.pellets() == 3 and run.loot_chances().is_equal_approx(reserved),
			"Claiming a reserved level leaves the next chance unchanged")
	run.level = 9
	_check(run.loot_chances().x == 0.0, "Effective level ten blocks further upgrade drops")
	run.level = 10
	run.bombs = 5
	_check(run.loot_chances().is_equal_approx(Vector3(0, 0, .03)), "At both limits only shields and points remain")


func _rock_rewards() -> void:
	var plain := _isolated()
	plain._break(_at(plain, "rock", .8), true)
	var run := _isolated()
	var rock := _at(run, "rock", .8)
	rock.glowing = true
	run._break(rock, true)
	var items := _of_kind(run, "drop")
	_check(_of_kind(plain, "drop").is_empty() and items.size() == 1 and items[0].reward in REWARDS
			and items[0].pos.is_equal_approx(rock.pos), "Only the glowing rock adds one pickup at impact")
	var ordinary := _of_kind(plain, "shard")
	var fragments := _of_kind(run, "shard")
	var same := ordinary.size() == fragments.size() and fragments.size() in [3, 4, 5]
	for i in mini(ordinary.size(), fragments.size()):
		same = same and fragments[i].pos.is_equal_approx(ordinary[i].pos) and not fragments[i].glowing
	_check(same, "Bonus roll preserves the seeded fracture pattern")
	_check(run.score == Sim.REWARDS.rock and run.level == 1, "Uncollected reward grants nothing yet")

	# Exercise actual scheduling and rolls over fixed seeds, without relying on exact roll counts.
	var seen := {}
	var glowing := 0
	var valid := true
	for i in 512:
		run.reset(i, 0)
		_step(run, .5)
		if run.bodies.size() != 1 or run.bodies[0].kind != "rock":
			valid = false
			break
		rock = run.bodies[0]
		glowing += int(rock.glowing)
		rock.glowing = true
		rock.warning = 0.0
		run._break(rock, false)
		items = _of_kind(run, "drop")
		if items.size() != 1 or not items[0].reward in REWARDS:
			valid = false
			break
		seen[items[0].reward] = true
	_check(valid and glowing > 0 and glowing < 512, "Scheduler produces both ordinary and glowing rocks")
	_check(seen.size() == 4, "All four rewards can roll on a direct destruction")


func _dash_and_bomb() -> void:
	var run := _isolated()
	_at(run, "rock", .75).glowing = true
	for i in ceili(Sim.DASH_TIME / DT):
		run.step(DT, Vector2.RIGHT, Vector2.UP, false, i == 0, false)
		if run.kills > 0:
			break
	var drops := _of_kind(run, "drop")
	_check(drops.size() == 1 and _of_kind(run, "shard").is_empty(), "Dash shatters a glowing rock without fragments")
	if not drops.is_empty():
		var reward := drops[0].reward
		_step(run, run.dash_left)
		_check(_of_kind(run, "drop").is_empty() and _events.count(reward) == 1, "Dash picks up its reward exactly once")

	run = _isolated()
	_at(run, "rock", .7).glowing = true
	var warning := _at(run, "rock", .9)
	warning.glowing = true
	warning.warning = 1.0
	var far := _at(run, "rock", Sim.BOMB_RADIUS + .1)
	far.glowing = true
	_step(run, DT, true)
	_check(_of_kind(run, "drop").size() == 1 and _of_kind(run, "shard").is_empty()
			and run.kills == 1 and run.bodies.has(far), "Bomb rewards only a landed glowing rock within range")
	_step(run, DT, true)
	_check(_of_kind(run, "drop").size() == 1 and run.bombs == 1, "Another blast preserves the unclaimed item")


func _persistence() -> void:
	var run := _isolated()
	var back := _drop(run, "upgrade", PI)
	var front := _drop(run, "points", .65)
	# The shower can add meteors while both rewards are still waiting.
	_step(run, maxf(Sim.RAIN_START, Sim.GEM_LIFETIME + 1.))
	_check(_of_kind(run, "drop").size() == 2 and back.pos.is_equal_approx(Vector3.FORWARD) and front.age > Sim.GEM_LIFETIME,
			"Drops outlive crystal expiry on both hemispheres")
	_at(run, "enemy_bullet", 0.0)
	_step(run)
	_check(run.lives == 2 and run.bodies.has(back) and run.bodies.has(front), "Death clears threats but keeps drops")
	run._next_drop = INF
	run.step(PI / Sim.MOVE_SPEED, Vector2.RIGHT, Vector2.UP, false, false, false)
	_check(run.level == 2 and run.score == 500 and _of_kind(run, "drop").is_empty(), "Returning across the planet collects both items")
	_drop(run, "upgrade", PI)
	run.shields = 2
	run.reset(99, 14)
	_check(run.shields == 0 and run.level == 1 and run.gems == 14 and run.bodies.is_empty()
			and is_equal_approx(run.loot_chances().x, .20), "New run clears shields, drops and reserved levels")


func _pickups() -> void:
	var run := _isolated()
	run.level = 9
	run.gems = Sim.GUN_COST
	_drop(run, "upgrade")
	_check(run.buy("gun") and run.level == 10, "Shop can fill the last level while an upgrade is pending")
	_step(run)
	_check(Sim.POINTS_BONUS == 500 and run.score == 500 and run.level == 10 and _events.count("points") == 1
			and not _events.has("upgrade"), "Surplus upgrade converts to 500 points")
	run.bombs = 4
	_drop(run, "nuke")
	_drop(run, "nuke")
	_check(is_equal_approx(run.loot_chances().y, .05), "Uncollected nukes do not count toward stock")
	_step(run)
	_check(run.bombs == 6 and run.loot_chances().y == 0.0 and _events.count("nuke") == 2,
			"Pickup can exceed five nukes while further drops are blocked")
	_step(run, DT, true)
	_check(run.bombs == 5 and run.loot_chances().y == 0.0, "Five nukes still blocks new drops")
	_step(run, DT, true)
	_check(run.bombs == 4 and is_equal_approx(run.loot_chances().y, .05), "Spending below five restores nuke drops")


func _shields() -> void:
	var run := _isolated()
	_drop(run, "shield")
	_drop(run, "shield")
	_step(run)
	_check(run.shields == 2 and _events.count("shield") == 2, "Shield layers stack")
	var edge := Sim.BOMB_RADIUS
	_at(run, "rock", edge - .001)
	_at(run, "enemy_bullet", edge - .001)
	_at(run, "rock", .7).warning = 1.0
	var far := _at(run, "rock", edge + .001)
	var shot := _at(run, "enemy_bullet", edge + .001)
	var item := _drop(run, "nuke", .5)
	_at(run, "spike", 0.0)
	_step(run)
	_check(run.shields == 1 and run.lives == 3 and run.bombs == 3 and _events.count("bomb") == 1,
			"Contact consumes one shield and detonates without spending life or ammo")
	_check(_of_kind(run, "rock").size() == 1 and _of_kind(run, "enemy_bullet").size() == 1
			and run.bodies.has(far) and run.bodies.has(shot) and run.bodies.has(item) and run.kills == 2,
			"Shield pulse matches the bomb radius, cancels warnings and leaves loot intact")
	run.bombs = 0
	_at(run, "enemy_bullet", 0.0)
	_at(run, "enemy_bullet", 0.0)
	_step(run)
	_check(run.shields == 0 and run.lives == 3 and run.bombs == 0 and _events.count("bomb") == 2
			and _events.count("shield_break") == 2 and not _events.has("death"),
			"Simultaneous enemy shots break only one layer even at zero ammo")
	_at(run, "enemy_bullet", 0.0)
	_step(run)
	_check(run.lives == 2 and _events.count("death") == 1 and _events.count("bomb") == 2
			and _of_kind(run, "rock").is_empty(), "A later unshielded hit clears the whole arena")


func _protection_priority() -> void:
	var run := _isolated()
	run.shields = 1
	run.invulnerable = .5
	_at(run, "spike", 0.0)
	_at(run, "enemy_bullet", 0.0)
	_step(run)
	_check(run.shields == 1 and run.lives == 3 and not _events.has("bomb"), "Respawn protection precedes shields")
	run.invulnerable = 0.0
	_at(run, "enemy_bullet", .5)
	run.step(Sim.DASH_TIME, Vector2.RIGHT, Vector2.UP, false, true, false)
	_check(run.shields == 1 and run.lives == 3 and run.kills == 1 and _of_kind(run, "enemy_bullet").is_empty()
			and not _events.has("shield_break") and not _events.has("bomb"), "Dash precedes shields for bodies and shots")


func _reuse() -> void:
	var run := _isolated()
	var drop := _drop(run, "points")
	_step(run)
	var rock := _at(run, "rock", .7)
	_check(rock == drop and rock.reward.is_empty() and not rock.glowing, "Recycled drop forgets the old reward")
	rock.glowing = true
	run._break(rock, false)
	_step(run)
	var shot := _at(run, "bullet", .3)
	_check(shot == rock and not shot.glowing and shot.reward.is_empty(), "Recycled glowing rock has no stale bonus")
