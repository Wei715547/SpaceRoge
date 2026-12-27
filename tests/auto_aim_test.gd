extends SceneTree
## godot --headless --path . --script res://tests/auto_aim_test.gd
const Sim := preload("res://game/simulation.gd")
const AutoAim := preload("res://input/auto_aim.gd")
const DT := 1. / 60.
var _checks := 0
var _failed := 0


func _init() -> void:
	_filter()
	_priority()
	_recycling()
	_intercept()
	_dash()
	print("Auto aim: %d checks, %d failed" % [_checks, _failed])
	quit(1 if _failed else 0)


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		push_error(label)


func _empty() -> Sim:
	var run := Sim.new()
	run.reset(19, 0)
	run._next_drop = INF
	return run


func _body(run: Sim, kind: String, arc: float, side := Vector2.RIGHT) -> Sim.Body:
	var tangent := run.frame.x * side.x - run.frame.y * side.y
	var pos := run.frame.z * cos(arc) + tangent * sin(arc)
	return run._add(kind, pos, run.frame.z.slide(pos).normalized(), 0.)


func _filter() -> void:
	var run := _empty()
	var gun := AutoAim.new()
	_check(gun.update(run, DT) == Vector2.ZERO, "No firing into empty space")
	for kind in ["drop", "gem", "bullet", "enemy_bullet"]:
		_body(run, kind, .24)
	_body(run, "rock", .35).warning = .5
	_body(run, "shard", .35).hp = 0
	_body(run, "elite", PI * .55)
	_body(run, "spike", Sim.SHOT_RANGE + .2)
	_check(gun.update(run, DT) == Vector2.ZERO and gun.target == null, "Only visible live enemies can be locked")
	var boss := _body(run, "boss", .76, Vector2.LEFT)
	boss.warning = Sim.BOSS_INTRO
	_check(gun.update(run, DT) == Vector2.ZERO, "No shooting during boss arrival")
	boss.warning = 0.
	boss.windup = Sim.BOSS_WINDUP
	_check(gun.update(run, DT) == Vector2.LEFT and gun.target == boss, "Target a vulnerable charging boss")
	run.over = true
	_check(gun.update(run, DT) == Vector2.ZERO and gun.target == null, "No firing on game over")


func _priority() -> void:
	var run := _empty()
	var gun := AutoAim.new()
	var back := _body(run, "rock", .9, Vector2.DOWN)
	var front := _body(run, "rock", .9, Vector2.UP)
	_check(gun.update(run, DT) == Vector2.UP and gun.target == front, "Heading breaks a tie")
	back.travel(.055)
	_check(gun.update(run, DT) == Vector2.UP and gun.target == front, "Small rank shifts keep the lock")
	var close := _body(run, "shard", .24)
	_check(gun.update(run, DT) == Vector2.RIGHT and gun.target == close, "Near threats can interrupt a lock")
	close.dir = -close.dir
	close.speed = .35
	var pursuer := _body(run, "spike", .31, Vector2.LEFT)
	pursuer.speed = .52
	_check(gun.update(run, DT) == Vector2.LEFT and gun.target == pursuer, "Choose a closing spike over departing debris")
	gun.reset()
	_check(gun.target == null, "Reset drops a lock")


func _recycling() -> void:
	var run := _empty()
	var gun := AutoAim.new()
	var old := _body(run, "rock", .75)
	gun.update(run, DT)
	run._retire(old)
	_check(gun.target == null, "A removed target disappears immediately on the HUD")
	run._recycle()
	var fresh := _body(run, "rock", .75)
	_check(fresh == old and gun.target == null, "A pooled body cannot inherit the old lock")
	var better := _body(run, "rock", .70, Vector2.LEFT)
	_check(gun.update(run, DT) == Vector2.LEFT and gun.target == better, "Recycled enemy has no lock bonus")


func _intercept() -> void:
	for level in [1, 10]:
		var run := _empty()
		var gun := AutoAim.new()
		run.level = level
		run.frame = Basis(Vector3.RIGHT, 1.9) * Basis(Vector3.UP, 1.4)
		var shard := _body(run, "shard", 1.24)
		shard.speed = .415
		shard.dir = run.frame.y
		var aim := gun.update(run, DT)
		_check(aim.is_normalized() and aim.x > .9 and aim.y < -.08, "Lead a crossing shard beyond a pole")
		for i in 30:
			run.step(DT, Vector2.ZERO, aim, i == 0, false, false)
		_check(run.kills == 1 and gun.target == null, "One moving-target volley connects at level %d" % level)


func _dash() -> void:
	var run := _empty()
	var gun := AutoAim.new()
	_body(run, "rock", .83, Vector2.UP)
	run.step(DT, Vector2.RIGHT, gun.update(run, DT), true, true, false)
	_check(run.heading == Vector2.RIGHT and run.bodies.size() == 1, "Dash input beats autofire")
	_check(gun.update(run, DT) == Vector2.ZERO and gun.target == null, "No locking or firing mid-dash")
	run.step(run.dash_left, Vector2.ZERO, Vector2.ZERO, false, false, false)
	var elite := _body(run, "elite", .58)
	_check(gun.update(run, DT).is_normalized() and gun.target == elite, "Reacquire after a dash")
