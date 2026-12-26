extends Node3D
## Shared 3D instance buffers. Slots are transient, so recycling a simulation
## body never reuses an old mesh, hit flash, or projectile transform.
const Sim := preload("res://game/simulation.gd")
const Models := preload("res://art/models.gd")
const BOLT := preload("res://game/projectile.gdshader")
const RESERVE := {"rock":48, "shard":96, "spike":48, "gem":256, "elite":2, "rounds":64,
	"points":32, "upgrade":10, "nuke":8, "shield":4, "halos":48}

class Batch:
	var mesh := MultiMesh.new()
	var used := 0

	func put(pose: Transform3D, state: Color) -> void:
		if used == mesh.instance_count:
			var buf := mesh.buffer
			mesh.instance_count *= 2
			buf.resize(buf.size()*2)
			mesh.buffer = buf
			for i in range(used, mesh.instance_count):
				mesh.set_instance_color(i, Color.WHITE)
		mesh.set_instance_transform(used, pose)
		mesh.set_instance_custom_data(used, state)
		used += 1

var _all: Dictionary[String, Batch] = {}

func build(models: Models) -> void:
	var paint := Models.PAINT.duplicate() as ShaderMaterial
	paint.set_shader_parameter("batched",true)
	for kind: String in RESERVE:
		var row := Batch.new()
		var node := MultiMeshInstance3D.new()
		var mm := row.mesh
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		if kind == "rounds" or kind == "halos":
			mm.mesh = QuadMesh.new()
			var material := ShaderMaterial.new()
			material.shader = BOLT if kind == "rounds" else preload("res://game/halo.gdshader")
			material.render_priority = 3 if kind == "rounds" else 1
			node.material_override = material
		else:
			mm.mesh = models.mesh_for(kind)
			node.material_override = paint
		mm.instance_count = RESERVE[kind]
		# Preserve the mesh's vertex pigments in the compatibility renderer.
		for i in mm.instance_count:
			mm.set_instance_color(i, Color.WHITE)
		mm.visible_instance_count = 0
		mm.custom_aabb = AABB(Vector3.ONE*-8.,Vector3.ONE*16.)
		node.multimesh = mm
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.name = kind.capitalize()
		add_child(node)
		_all[kind] = row

func begin() -> void:
	for row: Batch in _all.values():
		row.used = 0

func finish() -> void:
	for row: Batch in _all.values():
		row.mesh.visible_instance_count = row.used

func put_body(b: Sim.Body, pose: Transform3D, charge: float) -> void:
	var kind := b.reward if b.kind == "drop" else b.kind
	var electric := .78+.22*sin(b.age*8.) if b.glowing else 0.
	_all[kind].put(pose,Color(b.flash*.86,charge,electric))

func put_halo(b: Sim.Body, pos: Vector3, eye: Vector3, radius: float) -> void:
	var facing := Basis.looking_at(eye-pos, Vector3.UP, true)
	var tint: Color = Models.PLASMA if b.glowing else Models.REWARD_COLORS[b.reward]
	var scale := Vector3.ONE * 4.4 * radius
	# Two half ranges encode electric filaments or a simple reward halo.
	tint.a = (.5 if b.glowing else 0.) + .5*fposmod(b.age*.38+b.uid*.17,1.)
	_all.halos.put(Transform3D(facing.scaled(scale),pos),tint)

func put_round(b: Sim.Body, facing: Basis, radius: float, cam_pos: Vector3) -> void:
	var enemy := b.kind == "enemy_bullet"
	if b.distance < .038 and not enemy:
		return
	var n := facing*b.pos
	if n.z < -.56:
		return
	var pos := n * radius
	var to_eye := (cam_pos - pos).normalized()
	var tangent := facing*b.dir
	var side := tangent.cross(to_eye)
	if side.length_squared() < .000001:
		side = Vector3.RIGHT.slide(to_eye)
	side = side.normalized()
	var forward := to_eye.cross(side).normalized()
	var length_scale := 1. if enemy else lerpf(.78,1.92,tangent.slide(to_eye).length())
	var unit := radius*b.radius*6.
	# Foreshortening changes the trail, never the center of the collision.
	var axes := Basis(side*unit,forward*unit*length_scale,to_eye*unit)
	_all.rounds.put(Transform3D(axes,pos), Color(1. if enemy else 0.,1.,0.))
