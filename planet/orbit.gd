extends Node3D

@export var interactive := true
@export_range(0.0, 20.0, 0.1) var spin_degrees := 3.0
@onready var planet: Node3D = $Meadow
@onready var camera: Camera3D = $Camera3D
var _touches := {}
var _mouse_down := false
var _speed := Vector2.ZERO
var _zoom := 1.0


func _ready() -> void:
	if not interactive:
		set_process_input(false)
		set_process(false)
		return
	get_viewport().msaa_3d = Viewport.MSAA_2X
	get_viewport().size_changed.connect(_fit)
	_fit()


func _fit() -> void:
	var size := get_viewport().get_visible_rect().size
	camera.keep_aspect = Camera3D.KEEP_WIDTH if size.x < size.y else Camera3D.KEEP_HEIGHT
	camera.fov = 29.0 / _zoom
	var sky: ShaderMaterial = $WorldEnvironment.environment.sky.sky_material
	var canopy := 2.081
	var horizon := canopy / sqrt(camera.position.length_squared()-canopy*canopy)
	var aspect := size.x/size.y if camera.keep_aspect == Camera3D.KEEP_WIDTH else 1.0
	sky.set_shader_parameter("planet_r", aspect*horizon/tan(deg_to_rad(camera.fov)*.5))


func _turn(motion: Vector2) -> void:
	var axis := Vector3(motion.y, motion.x, 0)
	if axis.length_squared() > 0.0000001:
		planet.global_rotate(axis.normalized(), axis.length())
		planet.orthonormalize()


func _drag(relative: Vector2, velocity: Vector2) -> void:
	var size := get_viewport().get_visible_rect().size
	var factor := 2.4 / (minf(size.x, size.y) * _zoom)
	_turn(relative*factor)
	_speed = (velocity*factor).limit_length(3.0)


func _magnify(by: float) -> void:
	_zoom = clampf(_zoom*by, 0.7, 2.35)
	_fit()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_mouse_down = event.pressed
			if _mouse_down:
				_speed = Vector2.ZERO
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_magnify(1.1)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_magnify(1/1.1)
	elif event is InputEventMouseMotion and _mouse_down:
		_drag(event.relative, event.velocity)
	elif event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			_speed = Vector2.ZERO
		else:
			_touches.erase(event.index)
	elif event is InputEventScreenDrag and _touches.has(event.index):
		if _touches.size() == 1:
			_drag(event.relative, event.velocity)
		elif _touches.size() == 2:
			var other := int(_touches.keys()[0]) if _touches.keys()[1] == event.index else int(_touches.keys()[1])
			var anchor: Vector2 = _touches[other]
			_magnify(anchor.distance_to(event.position) / maxf(1.0, anchor.distance_to(_touches[event.index])))
			_speed = Vector2.ZERO
		_touches[event.index] = event.position


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_touches.clear()
		_mouse_down = false
		_speed = Vector2.ZERO


func _process(delta: float) -> void:
	if _mouse_down or not _touches.is_empty():
		return
	_turn((_speed + Vector2(1.0, -0.18) * deg_to_rad(spin_degrees)) * delta)
	_speed *= exp(-4.0 * delta)
