extends Node3D
## Shared 3D instance buffers. Slots are transient, so recycling a simulation
## body never reuses an old mesh, hit flash, or projectile transform.
const Sim := preload("res://game/simulation.gd")
const Models := preload("res://art/models.gd")
const BOLT := preload("res://game/projectile.gdshader")
const RESERVE := {"rock":48, "shard":96, "spike":48, "gem":256, "elite":2, "rounds":64,
	"beetle_1":16, "tide_1":16, "beetle_2":2, "tide_2":2,
	"points":32, "upgrade":10, "nuke":8, "shield":4, "halos":48, "tides":16}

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
		if kind == "tides":
			mm.mesh = _tide_mesh()
			var material := ShaderMaterial.new()
			material.shader = preload("res://game/tide.gdshader")
			material.render_priority = 1
			node.material_override = material
		elif kind == "rounds" or kind == "halos":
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

# The shader bends this polar grid to fit any band or disk. Splitting it in
# both directions keeps the projection smooth at the horizon of the globe.
static func _tide_mesh() -> ArrayMesh:
	const SECTORS := 128
	const ROWS := 6
	var grid := SurfaceTool.new()
	grid.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in ROWS + 1:
		for i in SECTORS + 1:
			var uv := Vector2(float(i) / SECTORS, float(row) / ROWS)
			grid.set_uv(uv)
			grid.add_vertex(Vector3(uv.x, uv.y, 0.))
			if row < ROWS and i < SECTORS:
				var start := row * (SECTORS + 1) + i
				var end := start + SECTORS + 1
				for k in [start, start+1, end, end, start+1, end+1]:
					grid.add_index(k)
	return grid.commit()

func put_tide(facing: Basis, shell_radius: float, center: Vector3, inner: float, outer: float,
		progress: float, heat: float) -> void:
	# Choose axes in world space so the current doesn't turn when the pilot moves.
	var north := Vector3.UP if absf(center.y) < .99 else Vector3.RIGHT
	var axes := facing * Basis.looking_at(center, north, true)
	var pose := Transform3D(axes.scaled(Vector3.ONE * shell_radius), Vector3.ZERO)
	_all.tides.put(pose, Color(inner, outer, progress, heat))

func put_body(b: Sim.Body, pose: Transform3D, charge: float) -> void:
	var kind := b.reward if b.kind == "drop" else b.kind
	if kind == "spike" or kind == "elite":
		kind = Models.ENEMIES[kind][b.family]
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
	var visible_speed := tangent.slide(to_eye).length()
	var length_scale := 1. if enemy else lerpf(.78,1.92,visible_speed)
	var unit := radius*b.radius*6.
	# Foreshortening changes the trail, never the center of the collision.
	var axes := Basis(side*unit,forward*unit*length_scale,to_eye*unit)
	# One draw for all shots. Pack only normalized values for GL compatibility.
	var style := .25 if enemy else 0.
	var blink := 0.
	var pulse := 0.
	match b.shot:
		"ember", "weave":
			style = .5
		"magma":
			style = .75
			pulse = fposmod(b.age*3., 1.)
			var left := Sim.MAGMA_LIFE - b.age
			if left <= Sim.MAGMA_FLASH:
				blink = smoothstep(-.45, .45, cos(38.*left))
		"spiral":
			style = 1.
	var trail := visible_speed * minf(b.distance/(b.radius*5.), 1.) if style >= .5 else 0.
	_all.rounds.put(Transform3D(axes,pos), Color(style,trail,pulse,blink))
