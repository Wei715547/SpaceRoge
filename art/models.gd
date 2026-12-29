extends RefCounted
## The files in art/source are authored in parts. Each exported GLB
## has one mesh and a single vertex-painted surface. Local +Y forward, +Z up.
const MODELS := {
	"ship": preload("res://art/ship.glb"),
	"rock": preload("res://art/rock.glb"),
	"shard": preload("res://art/shard.glb"),
	"spike": preload("res://art/spike.glb"),
	"elite": preload("res://art/elite.glb"),
	"boss": preload("res://art/boss.glb"),
	"beetle_1": preload("res://art/beetle_1.glb"),
	"beetle_2": preload("res://art/beetle_2.glb"),
	"beetle_3": preload("res://art/beetle_3.glb"),
	"tide_1": preload("res://art/tide_1.glb"),
	"tide_2": preload("res://art/tide_2.glb"),
	"tide_3": preload("res://art/tide_3.glb"),
	"gem": preload("res://art/gem.glb"),
	"points": preload("res://art/points.glb"),
	"upgrade": preload("res://art/upgrade.glb"),
	"nuke": preload("res://art/nuke.glb"),
	"shield": preload("res://art/shield.glb"),
}
# Family is fixed when a body spawns. Surviving units keep their old mesh.
const ENEMIES := {
	"spike": ["spike", "beetle_1", "tide_1"],
	"elite": ["elite", "beetle_2", "tide_2"],
	"boss": ["boss", "beetle_3", "tide_3"],
}
const REWARD_COLORS := {
	"points": Color("fffbf1"), "upgrade": Color("a6ff46"),
	"nuke": Color("ffbc26"), "shield": Color("48caff")
}
const PLASMA := Color("ca5bff")
const PAINT := preload("res://art/enamel.tres")

var _meshes: Dictionary[String, Mesh] = {}


func _init() -> void:
	# Retain the imported mesh resource only. Every body can share its buffers.
	for kind: String in MODELS:
		var scene: Node3D = MODELS[kind].instantiate()
		var part := scene.get_child(0) as MeshInstance3D
		_meshes[kind] = part.mesh
		scene.free()

func mesh_for(kind: String) -> Mesh:
	return _meshes[kind]

func make(kind: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = kind.capitalize()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.mesh = _meshes[kind]
	node.material_override = PAINT.duplicate() if kind in ["ship","elite","boss"] else PAINT
	if kind == "boss":
		node.material_override.set_shader_parameter("boss_model",true)
	return node

func animate(node: Node3D, kind: String, time: float, flash: float, boost: float) -> void:
	var model := node as MeshInstance3D
	if kind in ["ship","elite","boss"]:
		var mat := model.material_override as ShaderMaterial
		mat.set_shader_parameter("throttle", clampf(boost, 0., 1.))
		if kind == "ship":
			mat.set_shader_parameter("flicker", sin(time*43.) + .47*sin(time*101.))
		elif kind == "boss":
			mat.set_shader_parameter("boss_spin", fmod(time*.54,TAU))
		mat.set_shader_parameter("flash", clampf(flash, 0., 1.))
