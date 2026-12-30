extends SceneTree
## Run headless for profile and input checks, or with --audio-driver Dummy
## to also exercise the actual landscape and portrait hit regions.

const Game := preload("res://SpaceRoge.tscn")
var game
var _profile := "user://audio_test_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
var _checked := 0
var _failed := 0


func _initialize() -> void:
	_flow.call_deferred()


func _check(ok: bool, message: String) -> void:
	_checked += 1
	if not ok:
		_failed += 1
		push_error(message)


func _create() -> void:
	game = Game.instantiate()
	game.save_path = _profile
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.set_process_input(false)


func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	game._input(e)


func _point(id: String) -> Vector2:
	if DisplayServer.get_name() == "headless":
		# Without _draw there are no hit regions. Keep the real horizontal
		# center of the slider so input still exercises its value mapping.
		game.hud._buttons.clear()
		game.hud._buttons[id] = Rect2(game.hud.size*.5 - Vector2(180,20), Vector2(360,40))
	else:
		game._process(.1)
		await RenderingServer.frame_post_draw
	var rect: Rect2 = game.hud._buttons.get(id, Rect2())
	_check(rect.has_area() and game.hud.hit(rect.get_center()) == id, "Audio control: " + id)
	return rect.get_center() + game.hud.position


func _capture(name: String) -> void:
	if DisplayServer.get_name() != "headless" and "--capture" in OS.get_cmdline_user_args():
		game._process(.1)
		await RenderingServer.frame_post_draw
		var path := ProjectSettings.globalize_path("res://build/" + name + ".png")
		_check(root.get_texture().get_image().save_png(path) == OK, "Save " + path)


func _press(p: Vector2, down: bool) -> void:
	if game.portrait:
		var touch := InputEventScreenTouch.new()
		touch.position = p
		touch.index = 3
		touch.pressed = down
		game._input(touch)
	else:
		var click := InputEventMouseButton.new()
		click.position = p
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		game._input(click)


func _tap(id: String) -> void:
	var p := await _point(id)
	_press(p, true)
	_press(p, false)


func _flow() -> void:
	var legacy := ConfigFile.new()
	legacy.set_value("options", "muted", true)
	_check(legacy.save(_profile) == OK, "Create a legacy muted profile")
	_create()
	game._layout(false)
	for name: String in ["menu", "battle", "boss"]:
		var stream: AudioStreamOggVorbis = game.sound.MUSIC[name]
		_check(stream.loop and stream.get_length() > 0., "Looping music: " + name)
	_check(game.muted and game.music_volume == .5 and game.sfx_volume == 1.,
			"Legacy mute survives with independent default levels")
	_check(game.sound.track == "menu", "Home music")
	await _tap("audio")
	await _capture("AudioMuted")
	_key(KEY_ENTER)
	_check(game.audio_open and game.screen == game.Screen.HOME, "Audio captures menu shortcuts")
	var music := await _point("music_volume")
	_press(music, true)
	var mouse := InputEventMouseMotion.new()
	mouse.button_mask = MOUSE_BUTTON_MASK_LEFT
	mouse.position = music - Vector2(100,0)
	game._input(mouse)
	_press(mouse.position, false)
	_check(not game.muted and game.music_volume == .25 and game.sfx_volume == 1.,
			"Mouse adjusts only music and unmutes")
	await _capture("AudioLandscape")
	_key(KEY_M)
	_check(game.muted and game.music_volume == .25, "Global mute keeps levels")
	_key(KEY_ESCAPE)
	_check(not game.audio_open and game.screen == game.Screen.HOME, "Esc closes the panel")

	if DisplayServer.get_name() == "headless":
		game._layout(true)
	else:
		root.size = Vector2i(405,720)
		await process_frame
	_check(game.portrait, "Switch to touch layout")
	await _tap("audio")
	await _tap("mute")
	await _capture("AudioPortrait")
	await _tap("back")
	_check(not game.audio_open and not game.muted, "Touch mute and close")
	game.action("start")
	_check(game.sound.track == "menu", "Equipment keeps menu music")
	game.action("launch")
	_check(game.sound.track == "battle", "Launch starts combat music")
	game.run.debug_next_stage()
	_check(game.run.rain_active and game.sound.track == "battle", "Shower keeps combat music")
	game.run.debug_next_stage()
	_check(game.run.boss != null and game.sound.track == "boss", "Boss entrance changes music")
	game.action("pause")
	await _tap("audio")
	var effects := await _point("sfx_volume")
	_press(effects, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 3
	drag.position = effects + Vector2(500,0)
	game._input(drag)
	_check(game.sfx_volume == 1., "Dragging past the right edge clamps to full volume")
	drag.position = effects - Vector2(500,0)
	game._input(drag)
	_check(game.sfx_volume == 0. and game.music_volume == .25, "Effects can be silenced independently")
	drag.position = effects + Vector2(125,0)
	game._input(drag)
	drag.index = 4
	drag.position = effects - Vector2(180,0)
	game._input(drag)
	_press(effects + Vector2(125,0), false)
	_check(game.audio_open and game.sfx_volume == .75 and game.music_volume == .25,
			"Paused touch drag changes only effects")
	await _capture("AudioPause")
	_key(KEY_ESCAPE)
	_check(game.screen == game.Screen.PAUSE and game.sound.track == "boss", "Closing stays paused")
	game.action("shop")
	_check(game.sound.track == "boss", "Supply station keeps boss music")
	game.action("resume")
	game.action("pause")
	game.action("home")
	_check(game.sound.track == "menu", "Return home during a boss fight")
	game.action("start")
	_check(game.sound.track == "boss", "Continue restores boss music")
	game.action("resume")
	game.run.debug_next_stage()
	_check(game.run.boss == null and game.sound.track == "battle", "Defeat resumes combat music")
	game.free()
	_create()
	_check(not game.muted and game.sfx_volume == .75 and game.music_volume == .25, "Reload levels")
	game.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_profile))
	print("Audio: %d checks, %d failed" % [_checked, _failed])
	quit(1 if _failed else 0)
