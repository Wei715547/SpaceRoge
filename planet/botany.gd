@tool
extends RefCounted
## Small reusable meshes. Local +Y always points away from the planet.

var _mesh := SurfaceTool.new()


func _begin() -> void:
	_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)


func _point(p: Vector3, normal: Vector3, color: Color, h: float) -> void:
	_mesh.set_normal(normal)
	_mesh.set_color(color)
	_mesh.set_uv(Vector2(0, h))
	_mesh.add_vertex(p)


func _face(a: Vector3, b: Vector3, c: Vector3, color: Color, normal: Vector3, sway := 0.0) -> void:
	for p: Vector3 in [a, b, c]:
		_point(p, normal, color, p.y * sway)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, normal: Vector3, sway := 0.0) -> void:
	_face(a, b, c, color, normal, sway)
	_face(a, c, d, color, normal, sway)


func _out(angle: float) -> Vector3:
	return Vector3(cos(angle), 0.0, sin(angle))


func grass(rng: RandomNumberGenerator) -> ArrayMesh:
	# One broad triangle per tapered blade. A fanned base fills the gaps
	# between tufts without extra shells or texture transparency.
	_begin()
	for i in 8:
		var angle := i*2.4 + rng.randf_range(-0.28,0.28)
		var out := _out(angle)
		var base := out*rng.randf_range(0.009,0.049) - Vector3.UP*0.008
		var side := _out(angle+rng.randf_range(1.03,2.06))*rng.randf_range(0.024,0.038)
		var tip := base + Vector3.UP*rng.randf_range(.062,.136) + out*rng.randf_range(.037,.103)
		var tone := Color(rng.randf(),rng.randf(),0.)
		var normal := (Vector3.UP + out*.72).normalized()
		_point(base-side,normal,tone,0.)
		_point(base+side,normal,tone,0.)
		_point(tip,normal,tone,1.)
	return _mesh.commit()


func _leaf(start: Vector3, out: Vector3, length: float, rise: float, width: float, tone: Color) -> void:
	var side := out.cross(Vector3.UP) * width
	var middle := start + out * length * 0.47 + Vector3.UP * rise * 0.68
	var fold := middle + Vector3.UP * width * 0.52
	var tip := start + out * length + Vector3.UP * rise
	for sign_x in [-1.0, 1.0]:
		var edge: Vector3 = middle + side * sign_x
		var normal := (Vector3.UP - out * 0.5 + (edge - middle).normalized() * 0.45).normalized()
		_face(start, edge, fold, tone.darkened(0.18), normal, 4.0)
		_face(edge, tip, fold, tone, normal, 4.0)


func rosette() -> ArrayMesh:
	_begin()
	for i in 6:
		var t := i / 6.0
		_leaf(Vector3.ZERO, _out(i * 2.4), 0.157 - 0.09*t, 0.082 + 0.122*t,
				0.036 - 0.012*t, Color("329f61").lerp(Color("b3de41"), t))
	return _mesh.commit()


func flower(golden: bool) -> ArrayMesh:
	_begin()
	var head := Vector3(0.026, 0.168, 0.0)
	for i in 3:
		var a := _out(i * TAU / 3.0) * 0.006
		var b := _out((i+1) * TAU / 3.0) * 0.006
		_quad(a, b, head+b, head+a, Color("80b82e"), a.normalized(), 5.0)
	_leaf(head*0.27, _out(0.1), 0.086, 0.081, 0.025, Color("91da35"))
	_leaf(head*0.39, _out(3.0), 0.083, 0.058, 0.021, Color("54b94c"))
	var axis := Vector3(0.25, 1, 0).normalized()
	var count := 7 if golden else 8
	var petal := Color("ffbd29") if golden else Color("fffdf6")
	for i in count:
		var out := _out(i * TAU / count).slide(axis).normalized()
		var side := out.cross(axis) * 0.022
		var root := head + out * 0.009
		var mid := head + out * 0.049 + axis * 0.004
		var tip := head + out * 0.077 + axis * (0.016 + 0.006*sin(i*4.0))
		var normal := (axis - out * 0.3).normalized()
		_face(root, mid-side, mid+side, petal.darkened(0.055), normal, 5.0)
		_quad(mid-side, tip-side*0.62, tip+side*0.62, mid+side, petal, normal, 5.0)
		_face(tip-side*0.62, tip+out*0.005, tip+side*0.62, petal, normal, 5.0)
	for i in 10:
		var out := _out(i * TAU / 10).slide(axis).normalized()
		var next := _out((i+1) * TAU / 10).slide(axis).normalized()
		var a := head + out*0.03
		var b := head + next*0.03
		var c := head + next*0.021 + axis*0.016
		var d := head + out*0.021 + axis*0.016
		_quad(a, b, c, d, Color("ff960d"), (out+axis).normalized(), 5.0)
		_face(c, d, head+axis*0.021, Color("ffda24"), axis, 5.0)
	return _mesh.commit()


func stone(rng: RandomNumberGenerator) -> ArrayMesh:
	_begin()
	var previous: Array[Vector3] = []
	for j in 4:
		var ring: Array[Vector3] = []
		for i in 7:
			var p := _out((i+j*0.37) * TAU / 7) * float([0.83, 1.0, 0.73, 0.32][j])
			p *= rng.randf_range(0.84, 1.12)
			p.y = float([-0.32, 0.27, 0.73, 0.94][j]) + rng.randf_range(-0.1, 0.1)
			ring.append(p)
		for i in 7:
			var k := (i+1) % 7
			if j > 0:
				_facet(previous[i], ring[i], ring[k], rng)
				_facet(previous[i], ring[k], previous[k], rng)
			if j == 3:
				_facet(ring[i], Vector3.UP, ring[k], rng)
		previous = ring
	return _mesh.commit()


func _facet(a: Vector3, b: Vector3, c: Vector3, rng: RandomNumberGenerator) -> void:
	var normal := (b-a).cross(c-a).normalized()
	if normal.dot(a) < 0:
		normal = -normal
	var color := Color("81929a").lerp(Color("c7cdc2"), 0.42 + normal.y*0.4 + rng.randf_range(-0.2,0.2))
	_face(a, b, c, color, normal, 1.0)
