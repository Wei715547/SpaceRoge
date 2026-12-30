extends Node3D

const Sim := preload("res://game/simulation.gd")
const Hud := preload("res://ui/hud.gd")
const PortraitHud := preload("res://ui/portrait_hud.gd")
const RankBoard := preload("res://ui/rank_board.gd")
const LANDSCAPE_UI := preload("res://ui/LandscapeUI.tscn")
const PORTRAIT_UI := preload("res://ui/PortraitUI.tscn")
const Desktop := preload("res://input/desktop.gd")
const Joystick := preload("res://input/joystick.gd")
const AutoAim := preload("res://input/auto_aim.gd")
const Sound := preload("res://sfx/sound.gd")
const Effects := preload("res://ui/effects.gd")
const START_GEMS := 0
const DEBUG_GEMS := 1000
const WIDE := Vector2i(1280,720)
const TALL := Vector2i(720,1280)
enum Screen { HOME, GUIDE, EQUIP, ACTIVE, PAUSE, SHOP, EXPLODING, RESULT, RANKS }

@export var start_portrait := false
## 在竖屏战斗中显示加晶石和跳阶段按钮，移动端和微信导出包也会生效。正式发布前取消勾选。
@export var show_test_buttons := false
@onready var stage := $Stage
var save_path := "user://flight.cfg"
var run := Sim.new()
var screen := Screen.HOME
var hud: Hud
var ranks: RankBoard
var _before_ranks := Screen.HOME
var _practice := false
var portrait := false
var stick := Joystick.new()
var auto_aim := AutoAim.new()
var _laying_out := false
var _landscape_size := WIDE
var sound := Sound.new()
var fx := Effects.new()
var bank := START_GEMS
var best := 0
var muted := false
var music_volume := .5
var sfx_volume := 1.
var audio_open := false
var _slider := ""
var _slider_owner := Joystick.NONE
var active_run := false
var earned := 0
var new_record := false
var pointer := Vector2(850,270)
var _fire := false
var _tap := false
var _dash := false
var _bomb := false
var _finish := 0.0
var _save_at := 0.0
var _closing := false
var _owns_window := false

func _ready() -> void:
	var data := ConfigFile.new()
	if data.load(save_path) == OK:
		bank = maxi(0, int(data.get_value("flight", "gems", START_GEMS)))
		best = maxi(0, int(data.get_value("flight", "record", 0)))
		muted = bool(data.get_value("options", "muted", false))
		music_volume = clampf(float(data.get_value("options", "music_volume", music_volume)), 0., 1.)
		sfx_volume = clampf(float(data.get_value("options", "sfx_volume", sfx_volume)), 0., 1.)
	run.reset(randi(), bank)
	add_child(sound)
	_apply_volume()
	fx.run = run
	fx.stage = stage
	$Interface.add_child(fx)
	var win := get_window()
	win.title = "星辰守卫者"
	win.min_size = Vector2i(320,320)
	if win.size.x > win.size.y:
		_landscape_size = win.size
	var tall := start_portrait or OS.has_feature("portrait") or OS.has_feature("mobile") or win.size.y > win.size.x
	if tall and win.size.x > win.size.y and _can_resize():
		_resize_preview(true)
	_layout(tall)
	if OS.has_feature("wechat_rank"):
		_install_ranks(JavaScriptBridge.get_interface("spaceRanks"))
	win.size_changed.connect(_on_resize)
	stage.update_view(run, 0., true, false)
	run.event.connect(_event)
	_switch(Screen.HOME)
	if get_tree().current_scene == self and get_tree().auto_accept_quit:
		_owns_window = true
		get_tree().auto_accept_quit = false
		get_window().close_requested.connect(_close)


func _install_ranks(bridge) -> void:
	ranks = RankBoard.new()
	ranks.game = self
	ranks.bridge = bridge
	ranks.hide()
	$Interface.add_child(ranks)
	ranks.fit_to(hud)


func _can_resize() -> bool:
	return not OS.has_feature("mobile") and not OS.has_feature("web") and DisplayServer.get_name() != "headless"


func _resize_preview(tall: bool) -> void:
	var win := get_window()
	var bounds := DisplayServer.screen_get_usable_rect(win.current_screen)
	if win.mode != Window.MODE_WINDOWED:
		win.mode = Window.MODE_WINDOWED
	if tall:
		_landscape_size = win.size
		var unit := maxi(30,mini(60,int((bounds.size.y-80)/16.)))
		win.size = Vector2i(9,16)*unit
	else:
		win.size = _landscape_size.min(bounds.size-Vector2i(8,60))
	win.position = bounds.position + (bounds.size-win.size)/2


func _on_resize() -> void:
	if _laying_out:
		return
	var pixels := get_window().size
	if pixels.x <= 0 or pixels.y <= 0:
		return
	_layout(pixels.y > pixels.x or OS.has_feature("portrait") or OS.has_feature("mobile"))


func _layout(tall: bool) -> void:
	# Keep the longer axis on tall phones. Wide tablets center the same
	# 720-unit control column without changing the combat field of view.
	_laying_out = true
	_release_volume(_slider_owner)
	var win := get_window()
	win.content_scale_size = TALL if tall else WIDE
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND if tall else Window.CONTENT_SCALE_ASPECT_KEEP
	var canvas := Vector2(WIDE)
	if tall:
		canvas = get_viewport().get_visible_rect().size.max(Vector2(TALL))
	if not hud or tall != portrait:
		if hud:
			hud.hide()
			hud.queue_free()
		portrait = tall
		hud = (PORTRAIT_UI if tall else LANDSCAPE_UI).instantiate() as Hud
		hud.game = self
		$Interface.add_child(hud)
		_clear_controls()
		fx.reset()
		hud.enter()
	_update_cursor()
	hud.size = Vector2(TALL.x,canvas.y) if tall else canvas
	hud.position = Vector2((canvas.x-hud.size.x)*.5,0.)
	if ranks:
		ranks.fit_to(hud)
	stick.reset()
	fx.size = canvas
	stage.layout(canvas,tall)
	hud.queue_redraw()
	_laying_out = false


func _update_cursor() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if screen == Screen.ACTIVE and not portrait else Input.MOUSE_MODE_VISIBLE


func _clear_controls() -> void:
	_fire = false
	_tap = false
	_dash = false
	_bomb = false
	stick.reset()
	auto_aim.reset()

func _persist() -> void:
	var data := ConfigFile.new()
	data.set_value("flight", "gems", bank)
	data.set_value("flight", "record", best)
	data.set_value("options", "muted", muted)
	data.set_value("options", "music_volume", music_volume)
	data.set_value("options", "sfx_volume", sfx_volume)
	if data.save(save_path) != OK:
		hud.notice("存档写入失败")
	_save_at = 0.

func _close() -> void:
	if _closing:
		return
	_closing = true
	set_physics_process(false)
	set_process_input(false)
	_persist()
	await sound.shutdown()
	get_tree().quit()

func _exit_tree() -> void:
	if _owns_window:
		get_tree().auto_accept_quit = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _switch(target: Screen) -> void:
	if ranks and screen == Screen.RANKS:
		ranks.dismiss()
		hud.show()
	if ranks and target == Screen.RANKS:
		_before_ranks = screen
		hud.hide()
		ranks.open()
	screen = target
	match screen:
		Screen.ACTIVE, Screen.PAUSE, Screen.SHOP:
			sound.play_music("boss" if run.boss else "battle")
		Screen.EXPLODING:
			sound.play_music("")
		_:
			sound.play_music("menu")
	_clear_controls()
	_update_cursor()
	fx.visible = screen in [Screen.ACTIVE, Screen.PAUSE, Screen.SHOP, Screen.EXPLODING]
	hud.enter()
	if screen == Screen.PAUSE:
		_persist()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_release_volume(_slider_owner)
		if screen == Screen.ACTIVE and not _closing:
			_switch(Screen.PAUSE)

func _prepare() -> void:
	active_run = false
	_practice = false
	new_record = false
	earned = 0
	run.reset(randi(), bank)
	stage.reset()
	fx.reset()
	_switch(Screen.EQUIP)

func _launch() -> void:
	active_run = true
	bank = run.gems
	_persist()
	sound.play("start")
	_switch(Screen.ACTIVE)

func _trade(id: String) -> void:
	if not run.buy(id):
		sound.play("deny")
		hud.notice("已达到最高等级" if id == "gun" and run.level == Sim.MAX_LEVEL else "晶石不足")
		return
	sound.play("buy")
	hud.purchased(id)
	if active_run:
		bank = run.gems
		_persist()

func test_buttons_enabled() -> bool:
	return show_test_buttons and portrait and screen == Screen.ACTIVE and not run.over


func _apply_volume() -> void:
	sound.set_levels(0. if muted else music_volume, 0. if muted else sfx_volume)


func _drag_volume(id: int, x: float) -> void:
	if id != _slider_owner:
		return
	var value := roundf(hud.volume_at(x) * 100.) / 100.
	if _slider == "music_volume":
		music_volume = value
	else:
		sfx_volume = value
	muted = false
	_apply_volume()


func _release_volume(id: int) -> void:
	if _slider_owner == Joystick.NONE or id != _slider_owner:
		return
	if _slider == "sfx_volume":
		sound.play("click")
	_slider_owner = Joystick.NONE
	_slider = ""
	_persist()


func action(id: String) -> void:
	if id == "" or _closing:
		return
	if audio_open:
		if id == "back":
			_release_volume(_slider_owner)
			audio_open = false
			hud.enter()
			sound.play("click")
			return
		if id != "mute":
			return
	if screen == Screen.RANKS:
		sound.play("click")
		if id == "back":
			_switch(_before_ranks)
		else:
			ranks.action(id)
		return
	if id == "test_gems" or id == "test_stage":
		if test_buttons_enabled():
			_run_test_action(id)
		return
	if id == "dash" or id == "nuke":
		if screen == Screen.ACTIVE:
			if id == "dash":
				_dash = true
			elif run.bombs > 0:
				_bomb = true
			else:
				hud.notice("核弹已用完")
				sound.play("deny")
		return
	if id in ["gun","bomb","life"] and screen in [Screen.EQUIP, Screen.SHOP]:
		_trade(id)
		return
	if id != "launch" and id != "mute":
		sound.play("click")
	match id:
		"audio":
			if screen in [Screen.HOME, Screen.PAUSE]:
				audio_open = true
				hud.enter()
		"rotate":
			if _can_resize():
				_resize_preview(not portrait)
		"mute":
			muted = not muted
			_apply_volume()
			_persist()
			if not muted:
				sound.play("click")
		"start":
			if active_run:
				_switch(Screen.PAUSE)
			else:
				_prepare()
		"launch": _launch()
		"pause": _switch(Screen.PAUSE)
		"resume": _switch(Screen.ACTIVE)
		"shop": _switch(Screen.SHOP)
		"guide": _switch(Screen.GUIDE)
		"ranks":
			if ranks and portrait and screen in [Screen.HOME, Screen.RESULT]:
				_switch(Screen.RANKS)
		"home": _switch(Screen.HOME)
		"quit": _close()
		"back":
			match screen:
				Screen.SHOP: _switch(Screen.PAUSE)
				Screen.GUIDE, Screen.RESULT, Screen.EQUIP: _switch(Screen.HOME)
				Screen.PAUSE: _switch(Screen.ACTIVE)
				Screen.ACTIVE: _switch(Screen.PAUSE)

func _run_test_action(id: String) -> void:
	if _closing:
		return
	if id == "test_gems":
		_practice = true
		# Keep pending equipment purchases separate from the saved wallet.
		bank += DEBUG_GEMS
		run.gems += DEBUG_GEMS
		hud.notice("晶石 +%d" % DEBUG_GEMS)
		_persist()
		return
	if id != "test_stage" or screen != Screen.ACTIVE:
		return
	_practice = true
	auto_aim.reset()
	fx.reset()
	stage.reset()
	run.debug_next_stage()
	var cycle := run._cycle_index()
	var phase := "陨石雨" if run.rain_active else "小怪与精英"
	if run.boss:
		phase = run.boss_name
	else:
		cycle += 1
	hud.notice("第 %d 轮 · %s" % [cycle, phase], 1.4)


func _input(ev: InputEvent) -> void:
	# Physical touch and mouse are handled directly. Ignore the duplicate
	# mouse click generated from the first finger by the engine.
	if ev.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if ev is InputEventScreenTouch:
		pointer = ev.position - hud.position
		if ev.pressed and not ev.canceled:
			_press(ev.index)
		else:
			_release_volume(ev.index)
			stick.release(ev.index)
			pointer = Vector2(-100,-100)
		return
	if ev is InputEventScreenDrag:
		if audio_open:
			_drag_volume(ev.index, ev.position.x-hud.position.x)
		else:
			stick.drag(ev.index,ev.position-hud.position)
		return
	if ev is InputEventMouse:
		pointer = ev.position - hud.position
		if ev is InputEventMouseMotion:
			if audio_open:
				_drag_volume(Joystick.MOUSE, pointer.x)
			elif portrait:
				stick.drag(Joystick.MOUSE,pointer)
	if ev is InputEventKey and ev.pressed and not ev.echo:
		if audio_open and ev.keycode not in [KEY_ESCAPE, KEY_M, KEY_F11]:
			return
		match ev.keycode:
			KEY_KP_ADD, KEY_PLUS, KEY_EQUAL, KEY_KP_MULTIPLY:
				if OS.has_feature("editor") and not ev.is_command_or_control_pressed() and not ev.alt_pressed:
					_run_test_action("test_gems" if ev.keycode == KEY_KP_MULTIPLY else "test_stage")
			KEY_ESCAPE: action("back")
			KEY_P:
				if screen in [Screen.PAUSE,Screen.ACTIVE]:
					action("back")
			KEY_B:
				if screen == Screen.ACTIVE or screen == Screen.PAUSE:
					action("shop")
				elif screen == Screen.SHOP:
					action("resume")
			KEY_ENTER, KEY_KP_ENTER:
				match screen:
					Screen.HOME, Screen.RESULT: action("start")
					Screen.EQUIP: action("launch")
					Screen.SHOP, Screen.PAUSE: action("resume")
					Screen.GUIDE: action("back")
			KEY_M: action("mute")
			KEY_V: action("rotate")
			KEY_SPACE:
				action("dash")
			KEY_F11:
				var win := get_window()
				win.mode = Window.MODE_WINDOWED if win.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
	if ev is InputEventMouseButton:
		if ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				_press(Joystick.MOUSE)
			else:
				_release_volume(Joystick.MOUSE)
				stick.release(Joystick.MOUSE)
				_fire = false
		elif ev.button_index == MOUSE_BUTTON_RIGHT and ev.pressed:
			action("nuke")


func _press(id: int) -> void:
	var target := ranks.hit(pointer) if screen == Screen.RANKS else hud.hit(pointer)
	if audio_open and target in ["music_volume", "sfx_volume"]:
		if _slider_owner == Joystick.NONE:
			_slider = target
			_slider_owner = id
			_drag_volume(id, pointer.x)
	elif not target.is_empty():
		action(target)
	elif screen == Screen.ACTIVE:
		if hud is PortraitHud:
			if hud.can_steer(pointer):
				stick.press(id,pointer)
		elif id == Joystick.MOUSE:
			_fire = true
			_tap = true

func _event(id: String, pos: Vector3, value: int) -> void:
	match id:
		"upgrade", "nuke", "shield": sound.play("buy")
		"points": sound.play("gem")
		"boss_in":
			sound.play_music("boss")
			sound.play("charge",.54)
		"boss_ready": sound.play("impact",.63)
		"boss_defeated":
			sound.play_music("battle")
			sound.play("bomb",.74)
		"impact": sound.play(id,1.14 if value else 1.,-10. if value else 0.)
		"barrage":
			match value:
				1: sound.play(id,1.36,-8.)
				2: sound.play(id,1.13,-3.)
				3: sound.play(id,1.24,-6.)
				4: sound.play(id,.69,-1.)
				_: sound.play(id,.82 if value == Sim.BOSS_COUNT else 1.)
		"ram": sound.play("dash",.60 if value else .8,-2.)
		"magma_pop": sound.play("bomb",1.4,-7.)
		"bubble_pop":
			sound.play("impact",1.36,-5.)
			stage.ripple(pos, 0., value * .001, run.elapsed)
		"tide_pop":
			sound.play("impact",.78 + value * .19,-2.)
			stage.ripple(pos, Sim.TIDE_EDGES[value+1], Sim.TIDE_EDGES[value], run.elapsed)
		"exposed": sound.play("ready",.76,-4.)
		_: sound.play(id)
	fx.on_event(id, pos, value)
	if id == "bomb":
		stage.detonate(pos)
	match id:
		"gem":
			earned += value
			bank = run.gems
			if _save_at <= 0.:
				_save_at = run.elapsed + 1.8
		"boss_defeated":
			if value > 0:
				hud.notice("击破%s   +%d" % [run.boss_name, value],2.1)
		"shield_break":
			hud.notice("护盾破碎   ·   触发核爆", 1.15)
		"death":
			if run.lives > 0:
				hud.notice("损失一命   ·   短暂无敌", 1.35)
		"over":
			new_record = run.score > best
			best = maxi(best, run.score)
			if ranks and active_run:
				ranks.finish(run.score, run.kills, run.elapsed, _practice)
			active_run = false
			_finish = 1.1
			_switch(Screen.EXPLODING)
			_persist()

func _physics_process(dt: float) -> void:
	if screen == Screen.ACTIVE:
		var move := Desktop.movement()
		if portrait:
			if not stick.value.is_zero_approx():
				move = stick.value
			var aim := auto_aim.update(run,dt)
			var fire := not aim.is_zero_approx()
			run.step(dt,move,aim if fire else move,fire,_dash,_bomb)
		else:
			run.step(dt,move,Desktop.aim(pointer,hud.size*.5),_fire or _tap,_dash,_bomb)
		_dash = false
		_bomb = false
		_tap = false
		if _save_at > 0. and run.elapsed >= _save_at:
			_persist()

func _process(dt: float) -> void:
	var playing := screen in [Screen.ACTIVE,Screen.EXPLODING]
	if screen == Screen.EXPLODING:
		_finish -= dt
		if _finish <= 0.:
			_switch(Screen.RESULT)
	var home := screen in [Screen.HOME, Screen.GUIDE, Screen.RANKS]
	var show_world := active_run or screen in [Screen.EXPLODING,Screen.RESULT]
	stage.update_view(run, dt, home, show_world)
	if playing:
		fx.advance(dt)
	if screen == Screen.RANKS:
		ranks.advance(dt)
	else:
		hud.advance(dt)
