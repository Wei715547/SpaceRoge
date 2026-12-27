extends Node3D

const Sim := preload("res://game/simulation.gd")
const Hud := preload("res://ui/hud.gd")
const Sound := preload("res://sfx/sound.gd")
const Effects := preload("res://ui/effects.gd")
const START_GEMS := 212
const CENTER := Vector2(640,360)
enum Screen { HOME, GUIDE, EQUIP, ACTIVE, PAUSE, SHOP, EXPLODING, RESULT }

@onready var stage := $Stage
var save_path := "user://flight.cfg"
var run := Sim.new()
var screen := Screen.HOME
var hud := Hud.new()
var sound := Sound.new()
var fx := Effects.new()
var bank := START_GEMS
var best := 0
var muted := false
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
	get_window().min_size = Vector2i(800,450)
	var data := ConfigFile.new()
	if data.load(save_path) == OK:
		bank = maxi(0, int(data.get_value("flight", "gems", START_GEMS)))
		best = maxi(0, int(data.get_value("flight", "record", 0)))
		muted = bool(data.get_value("options", "muted", false))
	run.reset(randi(), bank)
	stage.update_view(run, 0., true, false)
	add_child(sound)
	sound.set_volume(0.0 if muted else 1.0)
	fx.run = run
	fx.stage = stage
	$Interface.add_child(fx)
	hud.game = self
	$Interface.add_child(hud)
	run.event.connect(_event)
	_switch(Screen.HOME)
	if get_tree().current_scene == self and get_tree().auto_accept_quit:
		_owns_window = true
		get_tree().auto_accept_quit = false
		get_window().close_requested.connect(_close)

func _persist() -> void:
	var data := ConfigFile.new()
	data.set_value("flight", "gems", bank)
	data.set_value("flight", "record", best)
	data.set_value("options", "muted", muted)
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
	screen = target
	_fire = false
	_tap = false
	_dash = false
	_bomb = false
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if screen == Screen.ACTIVE else Input.MOUSE_MODE_VISIBLE
	fx.visible = screen in [Screen.ACTIVE, Screen.PAUSE, Screen.SHOP, Screen.EXPLODING]
	hud.enter()
	if screen == Screen.PAUSE:
		_persist()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if screen == Screen.ACTIVE and not _closing:
			_switch(Screen.PAUSE)

func _prepare() -> void:
	active_run = false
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

func action(id: String) -> void:
	if id == "" or _closing:
		return
	if id in ["gun","bomb","life"] and screen in [Screen.EQUIP, Screen.SHOP]:
		_trade(id)
		return
	if id != "launch" and id != "mute":
		sound.play("click")
	match id:
		"mute":
			muted = not muted
			sound.set_volume(0.0 if muted else 1.0)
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
		"home": _switch(Screen.HOME)
		"quit": _close()
		"back":
			match screen:
				Screen.SHOP: _switch(Screen.PAUSE)
				Screen.GUIDE, Screen.RESULT, Screen.EQUIP: _switch(Screen.HOME)
				Screen.PAUSE: _switch(Screen.ACTIVE)
				Screen.ACTIVE: _switch(Screen.PAUSE)

func _input(ev: InputEvent) -> void:
	if ev is InputEventMouse:
		pointer = ev.position
	if ev is InputEventKey and ev.pressed and not ev.echo:
		match ev.keycode:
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
			KEY_SPACE:
				if screen == Screen.ACTIVE:
					_dash = true
			KEY_F11:
				var win := get_window()
				win.mode = Window.MODE_WINDOWED if win.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
	if ev is InputEventMouseButton:
		if ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				var target := hud.hit(pointer)
				if not target.is_empty():
					action(target)
				elif screen == Screen.ACTIVE:
					_fire = true
					_tap = true
			else:
				_fire = false
		elif ev.button_index == MOUSE_BUTTON_RIGHT and ev.pressed and screen == Screen.ACTIVE:
			_bomb = true
			if run.bombs == 0:
				hud.notice("核弹已用完")
				sound.play("deny")

func _event(id: String, pos: Vector3, value: int) -> void:
	match id:
		"upgrade", "nuke", "shield": sound.play("buy")
		"points": sound.play("gem")
		"boss_in": sound.play("charge",.54)
		"boss_ready": sound.play("impact",.63)
		"boss_defeated": sound.play("bomb",.74)
		"impact": sound.play(id,1.14 if value else 1.,-10. if value else 0.)
		"barrage": sound.play(id,.82 if value == Sim.BOSS_COUNT else 1.)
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
			hud.notice("击破%s   +%d" % [Sim.BOSS_NAME, value],2.1)
		"shield_break":
			hud.notice("护盾破碎   ·   触发核爆", 1.15)
		"death":
			if run.lives > 0:
				hud.notice("损失一命   ·   短暂无敌", 1.35)
		"over":
			new_record = run.score > best
			best = maxi(best, run.score)
			active_run = false
			_finish = 1.1
			_switch(Screen.EXPLODING)
			_persist()

func _physics_process(dt: float) -> void:
	if screen == Screen.ACTIVE:
		var move := Vector2(
			int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A)),
			int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W)))
		var aim := pointer-CENTER
		run.step(dt, move, aim if aim.length_squared() > 9. else Vector2.ZERO, _fire or _tap, _dash, _bomb)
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
	var home := screen == Screen.HOME or screen == Screen.GUIDE
	var show_world := active_run or screen in [Screen.EXPLODING,Screen.RESULT]
	stage.update_view(run, dt, home, show_world)
	if playing:
		fx.advance(dt)
	hud.advance(dt)
