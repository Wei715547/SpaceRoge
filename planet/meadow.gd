@tool
extends Node3D

const Botany := preload("res://planet/botany.gd")
const MEADOW := preload("res://planet/meadow.gdshader")
const SHADE := preload("res://planet/contact.gdshader")
const RADIUS := 2.0

@export var meadow_seed := 81
@export_range(1000, 32000, 100) var grass_tufts := 3800
@export_range(10, 200, 1) var flower_groups := 92
@export_range(0, 800, 10) var leaf_clusters := 290
@export_tool_button("重新生成草地") var rebuild := _build

var _rng := RandomNumberGenerator.new()
var _rocks: Array[Vector4] = []
var _flowers: Array[Vector3] = []
var _shade: Array[Vector4] = []
var _materials: Array[ShaderMaterial] = []


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children(true):
		if child.has_meta("generated"):
			remove_child(child)
			child.queue_free()
	_rng.seed = meadow_seed
	_rocks.clear()
	_flowers.clear()
	_shade.clear()
	_materials.clear()
	for layer in 5:
		var material := ShaderMaterial.new()
		material.shader = SHADE if layer == 4 else MEADOW
		if layer != 4:
			material.set_shader_parameter("layer", layer)
		material.set_shader_parameter("center", global_position)
		material.set_shader_parameter("sun", get_node("../Sun").global_basis.z)
		_materials.append(material)
	var ground := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = RADIUS
	sphere.height = RADIUS * 2
	sphere.radial_segments = 72
	sphere.rings = 36
	ground.mesh = sphere
	_attach(ground, 0)
	var builder := Botany.new()
	_scatter_stones(builder)
	_scatter_grass(builder)
	_scatter_flowers(builder)
	var leaves := _batch(builder.rosette(), leaf_clusters, 2)
	var used := 0
	for i in leaf_clusters:
		var up := _direction()
		if not _free(up, 0.04):
			continue
		var size := _rng.randf_range(0.62, 1.2)
		_place(leaves, used, up, size)
		_shade.append(Vector4(up.x, up.y, up.z, size*.152))
		used += 1
	leaves.visible_instance_count = used
	_scatter_shadows()


func set_flight_shadow(visible_in_flight: bool) -> void:
	for i in 4:
		_materials[i].set_shader_parameter("flight_shadow", visible_in_flight)


func _attach(node: GeometryInstance3D, layer: int) -> void:
	node.set_meta("generated", true)
	node.material_override = _materials[layer]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node, false, Node.INTERNAL_MODE_BACK)


func _batch(mesh: Mesh, count: int, layer: int) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = layer == 1 or layer == 2
	batch.mesh = mesh
	batch.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	_attach(node, layer)
	return batch


func _direction(y := 2.0, angle := -1.0) -> Vector3:
	if y > 1:
		y = _rng.randf_range(-1, 1)
	var a := _rng.randf() * TAU if angle < 0 else angle
	var r := sqrt(maxf(0, 1-y*y))
	return Vector3(cos(a)*r, y, sin(a)*r)


func _frame(up: Vector3) -> Basis:
	var local := Basis(Quaternion(Vector3.UP, up))
	return local.rotated(up, _rng.randf()*TAU)


func _place(batch: MultiMesh, index: int, up: Vector3, size: float, tint := 0.0) -> void:
	var basis := _frame(up).scaled(Vector3.ONE * size)
	batch.set_instance_transform(index, Transform3D(basis, up * RADIUS))
	# These meshes are opaque. The unused opacity component carries the
	# variation for each plant, saving one per-instance data channel.
	batch.set_instance_color(index, Color(1.,1.,1.,tint))


func _free(up: Vector3, margin: float) -> bool:
	for rock in _rocks:
		if up.distance_to(Vector3(rock.x, rock.y, rock.z))*RADIUS < rock.w + margin:
			return false
	for other in _flowers:
		if up.distance_to(other)*RADIUS < 0.084 + margin:
			return false
	return true


func _scatter_grass(builder: Botany) -> void:
	var batch := _batch(builder.grass(_rng), grass_tufts, 1)
	var noise := FastNoiseLite.new()
	noise.seed = meadow_seed
	noise.frequency = 1.3
	# Jitter a Fibonacci spiral rather than leaving random bald patches at low density.
	var jitter := 0.97/sqrt(float(grass_tufts))
	for i in grass_tufts:
		var up := _direction((i+0.5)*2.0/grass_tufts-1.0, i*2.399963)
		up = (up + _direction()*jitter).normalized()
		var patch := noise.get_noise_3dv(up*RADIUS)
		var size := _rng.randf_range(0.83,1.22) + patch*.27
		_place(batch, i, up, size, clampf(_rng.randf_range(0.14, 0.86)+patch*0.65, 0, 1))


func _scatter_flowers(builder: Botany) -> void:
	var daisies := _batch(builder.flower(false), flower_groups*4, 2)
	var marigolds := _batch(builder.flower(true), flower_groups*4, 2)
	var white := 0
	var gold := 0
	for group in flower_groups:
		# Jitter the golden-angle spiral so each hemisphere has small drifts of flowers.
		var y := (group+0.5)*2.0/flower_groups - 1.0
		var center := _direction(y, group*2.399963 + 1.7)
		center = (center + _direction()*0.115).normalized()
		var frame := _frame(center)
		var golden := _rng.randf() < 0.15
		var blush := _rng.randf() < 0.18
		for i in _rng.randi_range(1, 3):
			var a := i*2.4 + _rng.randf_range(-0.3, 0.3)
			var offset := (frame.x*cos(a) + frame.z*sin(a)) * _rng.randf_range(0.086, 0.165)
			var up := center if i == 0 else (center+offset).normalized()
			if not _free(up, 0.064):
				continue
			_flowers.append(up)
			var size := _rng.randf_range(0.85, 1.25) if i == 0 else _rng.randf_range(0.72, 0.95)
			_shade.append(Vector4(up.x, up.y, up.z, size*.116))
			if golden:
				_place(marigolds, gold, up, size * 0.89)
				gold += 1
			else:
				_place(daisies, white, up, size, 1.0 if blush else 0.0)
				white += 1
	daisies.visible_instance_count = white
	marigolds.visible_instance_count = gold


func _scatter_stones(builder: Botany) -> void:
	var centers := [
		Vector3(-0.68, 0.44, 0.59), Vector3(0.17, 0.73, 0.66),
		Vector3(0.43, -0.29, 0.87), Vector3(-0.49, -0.57, 0.66),
		Vector3(0.92, 0.28, 0.27), Vector3(-0.93, -0.19, 0.16),
		Vector3(0.37, -0.93, -0.1), Vector3(0.59, 0.6, -0.56),
		Vector3(-0.28, 0.92, -0.27), Vector3(0.8, -0.34, -0.5),
		Vector3(-0.58, 0.06, -0.82), Vector3(-0.58, -0.71, -0.37),
		Vector3(0.08, -0.4, -0.92)]
	var stones := _batch(builder.stone(_rng), centers.size()*4, 3)
	for i in centers.size():
		var center: Vector3 = centers[i].normalized()
		var frame := _frame(center)
		var size := _rng.randf_range(0.124, 0.19)
		for j in 4:
			var a := j*2.3
			var offset := (frame.x*cos(a)+frame.z*sin(a)) * size * 0.61
			var up := center if j == 0 else (center+offset).normalized()
			var r := size if j == 0 else size*_rng.randf_range(0.44, 0.73)
			var scale_xyz := Vector3(r, r*_rng.randf_range(0.78, 1.33), r*0.84)
			var stone_basis := _frame(up).scaled_local(scale_xyz)
			stones.set_instance_transform(i*4+j, Transform3D(stone_basis, up*(RADIUS+0.013)))
			_rocks.append(Vector4(up.x, up.y, up.z, r))
			_shade.append(Vector4(up.x, up.y, up.z, r*1.56))


func _scatter_shadows() -> void:
	# One additional batched draw for all soft contact shadows, no shadow maps.
	var tile := PlaneMesh.new()
	tile.size = Vector2.ONE*2.
	var batch := _batch(tile, _shade.size(), 4)
	for i in _shade.size():
		var blob := _shade[i]
		var up := Vector3(blob.x,blob.y,blob.z)
		var frame := Basis(Quaternion(Vector3.UP,up)).scaled(Vector3.ONE*blob.w)
		batch.set_instance_transform(i, Transform3D(frame,up*RADIUS))
