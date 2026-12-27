extends SceneTree
## Controller and UI regression. On a display, clicks also test actual button rectangles.
## This script always uses its own temporary profile.
const Game := preload("res://SpaceRoge.tscn")
const Sim := preload("res://game/simulation.gd")
const DT := 1.0 / 60.0
var game
var _checked := 0
var _failed := 0
var _profile := "user://test_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
var _events: Array[String] = []

func _initialize() -> void:
	_flow.call_deferred()

func _check(ok: bool, what: String) -> void:
	_checked += 1
	if not ok:
		_failed += 1
		push_error(what)

func _create() -> void:
	game = Game.instantiate()
	game.save_path = _profile
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)

func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = code
	game._input(e)

func _mouse(p: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new()
	e.position = p
	e.button_index = button
	e.pressed = true
	game._input(e)
	e.pressed = false
	game._input(e)

func _click(id: String, p: Vector2) -> void:
	game._process(.4)
	if DisplayServer.get_name() == "headless":
		game.action(id)
	else:
		await RenderingServer.frame_post_draw
		_check(game.hud.hit(p) == id, "Missing button: " + id)
		_mouse(p)

func _count(kind: String) -> int:
	var count := 0
	for b: Sim.Body in game.run.bodies:
		if b.kind == kind:
			count += 1
	return count

func _first(kind: String) -> Sim.Body:
	for b: Sim.Body in game.run.bodies:
		if b.kind == kind:
			return b
	return null

func _display_frame() -> void:
	if DisplayServer.get_name() != "headless":
		game._process(1.0 / 60.0)
		await RenderingServer.frame_post_draw

func _local_bomb(run: Sim) -> void:
	# Put the local targets off the dash path so the bomb is their only cause of death.
	var near_pos := run.frame.z.rotated(run.frame.x, .75)
	run._add("rock", near_pos, run.frame.x, 0.0)
	run._add("enemy_bullet", near_pos, run.frame.x, .85)
	run._add("spike", near_pos, run.frame.x, 0.0).warning = 1.0
	var far_rock := run._add("rock", -run.frame.z, run.frame.x, 0.0)
	var far_shot := run._add("enemy_bullet", -run.frame.z, run.frame.y, .85)
	_mouse(Vector2(1004,423), MOUSE_BUTTON_RIGHT)
	game._physics_process(DT)
	_check(run.bombs == 3 and _events.count("bomb") == 1 and run.score == Sim.REWARDS.rock,
			"Right click spends one bomb and scores the local active rock")
	_check(_count("rock") == 1 and _count("spike") == 0 and _count("enemy_bullet") == 1
			and run.bodies.has(far_rock) and run.bodies.has(far_shot) and _count("bullet") == 3,
			"Local bomb cancels nearby warnings and hostile shots, preserving distant threats and friendly fire")

func _elite_wave(run: Sim) -> void:
	# Keep the ship stationary and shielded while the actual spawn timer runs.
	# No fabricated elite, timestamps, or wave counters.
	run.invulnerable = 45.0
	for i in ceili(Sim.ELITE_START * 2):
		if run.elapsed >= Sim.ELITE_START - .5 or run.over:
			break
		game._physics_process(.5)
	_check(_count("elite") == 0 and _events.has("impact") and _count("spike") > 0, "Normal waves before elite")
	for i in 40:
		game._physics_process(.1)
		if _first("elite"):
			break
	var elite := _first("elite")
	_check(elite != null and elite.warning > 0 and run.elapsed >= Sim.ELITE_START, "First elite landing warning")
	if not elite:
		return
	await _display_frame()
	for i in 60:
		game._physics_process(.05)
		if elite.windup > 0:
			break
	_check(elite.warning == 0 and elite.windup > 0 and _events.count("charge") == 1
			and _count("enemy_bullet") == 0, "Elite charges before firing")
	await _display_frame()
	_key(KEY_P)
	var frozen := run.elapsed
	var windup := elite.windup
	game._physics_process(Sim.WINDUP_TIME + .5)
	_check(game.screen == game.Screen.PAUSE and run.elapsed == frozen and elite.windup == windup
			and not _events.has("barrage"), "Pause freezes charge and prevents firing")
	_key(KEY_P)
	game._physics_process(windup + .08)
	_check(game.screen == game.Screen.ACTIVE and _events.count("barrage") == 1
			and _count("enemy_bullet") == Sim.BARRAGE_COUNT, "Resume releases the entire radial barrage")
	await _display_frame()
	var score := run.score
	_mouse(Vector2(860,300), MOUSE_BUTTON_RIGHT)
	game._physics_process(DT)
	_check(run.bombs == 2 and _count("elite") == 0 and _count("enemy_bullet") == 0
			and run.score >= score + Sim.REWARDS.elite, "Right click clears elite and its nearby volley")
	run.invulnerable = 0.0
	await _display_frame()

func _loot_flow(run: Sim) -> void:
	_key(KEY_ENTER)
	var stock := run.bombs
	var wallet := run.gems
	var shield := run._add("drop", run.frame.z, run.frame.x, 0.)
	shield.reward = "shield"
	var item := run._add("drop", run.frame.x, run.frame.y, 0.)
	item.reward = "upgrade"
	game._physics_process(DT)
	game._process(DT)
	_check(run.shields == 1 and game.stage.barrier.visible and run.level == 1, "Shield pickup shows the bubble")
	_key(KEY_B)
	game._physics_process(1.)
	_check(run.bodies.has(item) and run.shields == 1, "Shop keeps shield and unclaimed upgrade")
	_key(KEY_B)
	run._add("enemy_bullet", run.frame.z, run.frame.x, 0.)
	var count := _events.count("bomb")
	game._physics_process(DT)
	game._process(DT)
	_check(run.lives == 3 and run.bombs == stock and run.shields == 0 and not game.stage.barrier.visible
			and _events.count("bomb") == count+1 and run.bodies.has(item), "Free local blast on shield loss")
	item.pos = run.frame.z
	item.dir = run.frame.y
	game._physics_process(DT)
	_check(run.level == 2 and run.gems == wallet and game.bank == wallet
			and not run.bodies.has(item), "Upgrade pickup affects the gun without debiting the wallet")
	await _display_frame()

func _encounter_flow(run: Sim) -> void:
	# Stay alive while skipping from the first landings straight to the boss.
	run.invulnerable = 10.
	run.elapsed = Sim.RAIN_START - DT
	game._physics_process(DT)
	game._process(DT)
	_check(run.rain_active and _count("shard") == 1 and _first("shard").warning > 0.,
			"Rain starts with a single visible warning")
	await _display_frame()
	game._physics_process(.55)
	_check(_count("shard") >= 4, "Warnings accumulate continuously before the first impact")
	await _display_frame()
	game._physics_process(.39)
	await _display_frame()
	var survivors := _count("shard")
	run.elapsed = Sim.CYCLE_TIME - DT
	game._physics_process(1.4)
	game._process(DT)
	var stage = game.stage
	_check(stage.portal.visible and not stage.tyrant.visible, "Vortex opens before the ship appears")
	_check(_count("shard") == survivors, "The portal opens without removing earlier meteors")
	await _display_frame()
	_key(KEY_B)
	var frozen := run.elapsed
	game._physics_process(2.)
	game._process(.3)
	_check(run.elapsed == frozen and stage.portal.visible and not stage.tyrant.visible, "Shop pauses arrival")
	_key(KEY_B)
	game._physics_process(1.)
	game._process(DT)
	_check(stage.portal.visible and stage.tyrant.visible, "The boss emerges through the vortex")
	await _display_frame()
	game._physics_process(1.57)
	game._process(DT)
	_check(not stage.portal.visible and stage.tyrant.visible and run.boss.windup > 0., "Boss charges after arrival")
	await _display_frame()
	game._physics_process(.75)
	_check(_count("enemy_bullet") == Sim.BOSS_COUNT, "First boss volley")
	await _display_frame()
	run.boss.hp = 1
	_mouse(Vector2(570,310), MOUSE_BUTTON_RIGHT)
	game._physics_process(DT)
	game._process(DT)
	# Nearby rocks can drop extra gems when caught in the same blast as the boss.
	_check(not stage.tyrant.visible and not stage.portal.visible and run.boss == null
			and _count("enemy_bullet") == 0 and _count("gem") >= 24, "Boss defeated by nuke, gems left behind")
	await _display_frame()

func _flow() -> void:
	_create()
	var s = game.Screen
	var run: Sim = game.run
	run.event.connect(func(id: String, _pos: Vector3, _value: int): _events.append(id))
	_check(game.screen == s.HOME and game.bank == 212, "New profile")
	_check(not game.sound.CUES.has("warning") and game.sound.CUES.has("impact"),
			"Silent spawn warnings, audible landings")
	_check(game.sound.CUES.has("ready") and game.sound.CUES.ready[0].get_length() > 0.,
			"Dash recharge has a playable sample")
	await _click("guide", Vector2(967,515))
	_check(game.screen == s.GUIDE, "Manual")
	_key(KEY_ESCAPE)
	await _click("start", Vector2(960,423))
	await _click("gun", Vector2(397,414))
	_check(run.gems == 132 and run.level == 2, "Preview purchase")
	await _click("back", Vector2(995,132))
	_key(KEY_ENTER)
	_check(run.level == 1 and run.gems == 212, "Leaving equipment screen rolls back uncommitted items")
	# Keep meteor trajectories and bonus rolls deterministic during the timed wave.
	run.reset(91, game.bank)
	await _click("life", Vector2(880,419))
	_check(run.lives == 3 and run.gems == 212, "Unaffordable life")
	await _click("gun", Vector2(397,414))
	await _click("launch", Vector2(641,548))
	_check(game.screen == s.ACTIVE and game.bank == 132, "Commit equipment")
	_mouse(Vector2(991,360))
	game._physics_process(DT)
	_check(run.bodies.size() == 3 and run.heading == Vector2.RIGHT, "A single click shoots towards cursor")
	_key(KEY_SPACE)
	game._physics_process(DT)
	_check(run.dash_left > 0. and run.charge == 0., "Dash input")
	await _click("pause", Vector2(1224,53))
	var frozen := run.elapsed
	game._physics_process(.3)
	_check(game.screen == s.PAUSE and frozen == run.elapsed, "Pause freezes simulation")
	await _click("home",Vector2(637,422))
	await _click("start",Vector2(962,421))
	_check(game.screen == s.PAUSE and run.elapsed == frozen, "In-memory continue")
	await _click("shop",Vector2(644,342))
	await _click("bomb",Vector2(642,422))
	_check(game.bank == 32 and run.bombs == 4, "Mid-game purchase")
	await _click("resume",Vector2(637,547))
	_local_bomb(run)
	_key(KEY_B)
	_check(game.screen == s.SHOP, "Shop hotkey")
	_key(KEY_B)
	game._notification(MainLoop.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(game.screen == s.PAUSE, "Focus loss")
	_key(KEY_ESCAPE)
	_mouse(Vector2(341,360))
	game._physics_process(run.dash_left)
	_check(run.frame.z.distance_to(Vector3.RIGHT) < .0001 and run.heading == Vector2.RIGHT
			and run.dash_left == 0 and _events.count("shoot") == 1, "Dash ignores a leftward shot and finishes at 90 degrees")
	run._add("gem", run.frame.z, run.frame.x, 0.)
	game._physics_process(DT)
	_check(game.bank == 34 and game.earned == 2, "Wallet and run earnings")
	await _elite_wave(run)
	# Losing a life clears far-side hazards, but the player can return for loot.
	var kept := run._add("drop", -run.frame.z, run.frame.x, 0.)
	kept.reward = "points"
	run._add("enemy_bullet", -run.frame.z, run.frame.x, .85)
	run._add("rock", -run.frame.z, run.frame.x, .0).warning = 1.0
	run._add("enemy_bullet", run.frame.z, run.frame.x, .85)
	game._physics_process(DT)
	_check(run.lives == 2 and run.invulnerable > 0 and run.bodies.has(kept)
			and _count("gem") + _count("drop") == run.bodies.size(),
			"Enemy shot costs a life, removes all threats and preserves pickups")
	var round_score := run.score
	game._physics_process(130.)
	_check(game.screen == s.EXPLODING and run.lives == 0, "All lives used")
	game._process(1.2)
	var wallet: int = game.bank
	_check(wallet == 32 + game.earned and wallet == run.gems, "Purchases and pickups balance at game over")
	_check(game.screen == s.RESULT and game.best == round_score and game.new_record, "Result screen and earned record")
	await _click("start", Vector2(642,474))
	_check(game.screen == s.EQUIP and run.lives == 3 and run.level == 1 and run.gems == wallet
			and run.bombs == 3 and run.bodies.is_empty() and run.score == 0, "Clean restart")
	await _loot_flow(run)
	await _encounter_flow(run)
	_key(KEY_M)
	game.free()
	_create()
	_check(game.bank == wallet and game.best == round_score and game.muted, "Save and restore")
	game.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_profile))
	print("Game flow: %d checks, %d failed" % [_checked,_failed])
	quit(1 if _failed else 0)
