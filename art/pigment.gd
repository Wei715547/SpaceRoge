@tool
extends EditorScenePostImport
## Keep the same finish when a GLB is opened by itself in Godot.
const PAINT := preload("res://art/enamel.tres")

func _post_import(scene: Node) -> Object:
	for mesh: MeshInstance3D in scene.find_children("*", "MeshInstance3D"):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.material_override = PAINT
	return scene
