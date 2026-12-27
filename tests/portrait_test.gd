extends SceneTree
## Run with --headless or --resolution 720x1280 --audio-driver Dummy.
## The display run also validates the hit regions produced by the portrait HUD.

const Game := preload("res://Portrait.tscn")
const Sim := preload("res://game/simulation.gd")
const DT := 1.0 / 60.0
const PILOT := 3
const ACTION := 7
var game
var _profile := "user://portrait_test_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
var _checked := 0
var _failed := 0
var _shots := 0


func _initialize() -> void:
	_flow.call_deferred()


func _check(ok: bool, message: String) -> void:
	_checked += 1
	if not ok:
		_failed += 1
		push_error(message)


func _touch(index: int, p: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = p + game.hud.position
	e.pressed = pressed
	game._input(e)


func _drag(index: int, p: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = p + game.hud.position
	game._input(e)


func _tick(frames := 1) -> void:
	for i in frames:
		game._physics_process(DT)


func _tap(id: String) -> void:
	game._process(.25)
	if DisplayServer.get_name() == "headless":
		# CanvasItem._draw is skipped. Supply a hit region for the touch
		# router, leaving actual layout validation to the display run.
		game.hud._buttons.clear()
		game.hud._buttons[id] = Rect2(535, 1000, 90, 90)
	else:
		await RenderingServer.frame_post_draw
		_check(game.hud._buttons.has(id), "Missing portrait control: " + id)
		if not game.hud._buttons.has(id):
			return
	var rect: Rect2 = game.hud._buttons[id]
	var p := rect.get_center()
	_check(game.hud.hit(p) == id and Rect2(Vector2.ZERO, game.hud.size).has_point(p),
			"Portrait hit region: " + id)
	_touch(ACTION, p, true)
	_touch(ACTION, p, false)


func _check_clear_space(p: Vector2, label: String) -> void:
	_touch(PILOT, p, true)
	_check(game.hud.hit(p).is_empty() and game.stick.owner == game.stick.NONE
			and not game._bomb and not game._dash, label)
	_touch(PILOT, p, false)


func _check_thumb_controls() -> void:
	var size: Vector2 = game.hud.size
	var origin: Vector2 = game.stick.base
	_check(absf(origin.x-size.x*.5) < 2. and origin.y > size.y*.65 and origin.y < size.y*.82,
			"Stick is centered below the planet at " + str(size))
	var right: Vector2 = origin + Vector2.RIGHT * game.stick.REACH
	_touch(PILOT, right, true)
	_check(game.stick.owner == PILOT and game.stick.value.x > .9,
			"Steering can begin on the right half of the stick")
	_touch(PILOT, right, false)
	_check(game.stick.owner == game.stick.NONE and game.stick.value.is_zero_approx()
			and game.stick.base.is_equal_approx(origin), "Right-hand release returns to center")
	_check_clear_space(Vector2(157.,size.y-180.), "The former stick center cannot trigger a nuke or steer")
	if DisplayServer.get_name() == "headless":
		return
	var buttons: Dictionary = game.hud._buttons
	var has_skills := buttons.has("nuke") and buttons.has("dash")
	_check(has_skills, "Both skills are visible at " + str(size))
	if not has_skills:
		return
	var nuke: Rect2 = buttons["nuke"]
	var dash: Rect2 = buttons["dash"]
	var row := nuke.get_center().lerp(dash.get_center(),.5)
	var bounds := Rect2(Vector2.ZERO,size)
	_check(nuke.end.x < origin.x and dash.position.x > origin.x and absf(row.x-origin.x) < 2.
			and absf(nuke.get_center().y-dash.get_center().y) < 2.,
			"Nuke and dash form a centered row from left to right")
	_check(row.y > origin.y + game.stick.RADIUS and row.y > size.y*.85
			and bounds.encloses(nuke) and bounds.encloses(dash), "Both skills fit below the stick")
	_check_clear_space(row, "The gap between bottom skills does not capture touches")


func _aim_and_move(run: Sim) -> void:
	run._next_drop = INF
	_tick(5)
	_check(_shots == 0 and game.auto_aim.target == null, "No idle gunfire")
	var origin: Vector2 = game.stick.base
	var up := origin + Vector2.UP * 85.
	_touch(PILOT, origin, true)
	_drag(PILOT, origin + Vector2.UP * 4.)
	_check(game.stick.value.is_zero_approx(), "Small finger jitter stays in the dead zone")
	_drag(PILOT, origin + Vector2.UP * 43.)
	var initial := run.frame.z
	_tick(6)
	var arc := initial.angle_to(run.frame.z)
	_check(absf(arc - Sim.MOVE_SPEED * DT * 3.) < .001, "Half stick travels half the full-speed arc")
	_drag(ACTION, origin + Vector2.RIGHT * 90.)
	_check(game.stick.value.y < -.45 and is_zero_approx(game.stick.value.x), "A second drag cannot steal steering")
	_drag(PILOT, up)
	var start := run.frame
	var rock := run._add("shard", start.z.rotated(start.y,.75), start.y, 0.)
	_tick(4)
	_check(run.frame.z.dot(start.y) > .01, "Up on the stick moves the ship up")
	_check(game.auto_aim.target == rock and run.heading.x > .95 and _shots > 0,
			"An enemy to the right is targeted and fired on independently of movement")
	_tick(24)
	_check(run.kills == 1 and game.auto_aim.target == null, "Automatic fire destroys the shard and unlocks")
	var fired := _shots
	_tick(12)
	_check(_shots == fired, "Automatic fire stops after the last threat")
	_drag(PILOT, origin + Vector2.RIGHT * 86.)
	var stock := run.bombs
	await _tap("nuke")
	_tick(2)
	_check(run.bombs == stock - 1 and game.stick.value.x > .8,
			"A second finger spends one nuke without releasing the stick")
	await _tap("dash")
	_tick()
	_check(run.dash_left > 0. and run.heading.x > .99, "Dash follows the stick")
	_drag(PILOT, up)
	_tick(3)
	_check(run.heading.x > .99, "Dragging cannot turn a dash")
	_touch(PILOT, up, false)
	_check(game.stick.value.is_zero_approx(), "Lifting the owner releases the stick")
	_tick(50)
	var stopped := run.frame.z
	_tick(4)
	_check(stopped.is_equal_approx(run.frame.z), "No movement after release and dash completion")


func _pause_and_trade(run: Sim) -> void:
	var origin: Vector2 = game.stick.base
	_touch(PILOT, origin, true)
	_drag(PILOT, origin + Vector2.LEFT * 90.)
	_tick()
	_check(game.stick.value.x < -.8, "A new gesture can reacquire the stick")
	var frozen := run.elapsed
	await _tap("pause")
	_tick(12)
	_check(game.screen == game.Screen.PAUSE and run.elapsed == frozen and game.stick.value.is_zero_approx(),
			"Pausing clears a held stick and freezes the flight")
	await _tap("shop")
	var wallet := run.gems
	var stock := run.bombs
	await _tap("bomb")
	_check(run.bombs == stock + 1 and game.bank == wallet - Sim.BOMB_COST and run.elapsed == frozen,
			"Shop purchases update inventory and bank without advancing time")
	await _tap("resume")
	var stopped := run.frame.z
	_drag(PILOT, origin + Vector2.UP * 80.)
	_touch(PILOT, origin, false)
	_tick(4)
	_check(game.screen == game.Screen.ACTIVE and game.run == run and run.level == 2
			and run.elapsed > frozen and run.frame.z.is_equal_approx(stopped),
			"Resume keeps the flight and ignores a drag from before the pause")


func _desktop_preview(run: Sim) -> void:
	var start := run.frame
	var click := InputEventMouseButton.new()
	click.position = game.stick.base + game.hud.position
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	game._input(click)
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.position = click.position + Vector2.RIGHT * 85.
	game._input(drag)
	_tick(3)
	_check(run.frame.z.dot(start.x) > .01, "Desktop preview can fly by dragging the stick")
	click.position = drag.position
	click.pressed = false
	game._input(click)
	_check(game.stick.value.is_zero_approx(), "Mouse release centers the preview stick")


func _resize(pixels: Vector2i) -> void:
	root.size = pixels
	await process_frame
	game._process(DT)
	await RenderingServer.frame_post_draw


func _orientation(run: Sim) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var start_size := root.size
	var start_time := run.elapsed
	var start_wallet: int = game.bank
	var origin: Vector2 = game.stick.base
	_touch(PILOT, origin, true)
	_drag(PILOT, origin + Vector2.RIGHT * 85.)
	await _resize(Vector2i(960,540))
	_check(not game.portrait and game.hud.size == Vector2(1280,720)
			and game.stick.value.is_zero_approx(), "Switching to landscape releases a held gesture")
	_check(not game.hud._buttons.has("dash") and game.hud._buttons.has("pause"),
			"The landscape HUD replaces the phone controls")
	for dimensions in [Vector2i(360,800), Vector2i(422,907), Vector2i(540,720)]:
		await _resize(dimensions)
		var screen: Vector2 = root.get_visible_rect().size
		var height := maxf(1280.,720.*dimensions.y/dimensions.x)
		var anchor := Vector2(screen.x*.5, screen.y*.44)
		var center: Vector2 = game.stage.cam.unproject_position(game.stage.ship.position)
		_check(game.portrait and absf(game.hud.size.y-height) < 2.
				and absf(game.hud.position.x+360.-screen.x*.5) < 2.,
				"Centered portrait HUD at " + str(dimensions))
		_check(center.distance_to(anchor) < 4., "Ship and portrait projection agree at " + str(dimensions))
		_check_thumb_controls()
		await _tap("pause")
		_check(game.screen == game.Screen.PAUSE, "Touch coordinates follow the new layout")
		await _tap("resume")
	await _resize(start_size)
	_check(game.screen == game.Screen.ACTIVE and game.run == run and run.elapsed == start_time
			and game.bank == start_wallet and run.level == 2, "Orientation changes keep the flight intact")


func _flow() -> void:
	game = Game.instantiate()
	game.save_path = _profile
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.set_process_input(false)
	var run: Sim = game.run
	run.event.connect(func(id: String, _pos: Vector3, _value: int):
		if id == "shoot":
			_shots += 1)
	_check(game.portrait and game.screen == game.Screen.HOME, "Portrait entry opens the home screen")
	await _tap("guide")
	_check(game.screen == game.Screen.GUIDE, "Open touch controls guide")
	await _tap("home")
	await _tap("start")
	_check(game.screen == game.Screen.EQUIP, "Start opens equipment")
	await _tap("gun")
	_check(run.level == 2 and run.gems == game.bank - Sim.GUN_COST, "One tap upgrades exactly once")
	await _tap("launch")
	_check(game.screen == game.Screen.ACTIVE and game.bank == run.gems, "Launch commits equipment")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	_check_thumb_controls()
	await _aim_and_move(run)
	await _pause_and_trade(run)
	_desktop_preview(run)
	await _orientation(run)
	game.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_profile))
	print("Portrait: %d checks, %d failed" % [_checked, _failed])
	quit(1 if _failed else 0)
