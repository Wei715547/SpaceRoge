extends Node3D
## Rendering stays in the player's local frame. No projection or camera math is
## needed in the combat simulation, including when crossing either pole.

const Batches := preload("res://game/batches.gd")
const Models := preload("res://art/models.gd")
const Sim := preload("res://game/simulation.gd")
const R := 2.96
const RAIN_FALL := .46
const RAIN_HEIGHT := 2.45
const HERO_SIZE := .064 * R
const MENU_X := 1.95
const START_FOV := 30.0
const PLAY_FOV := 32.7
const FOCUS := Vector2(640, 360)
const PORTRAIT_FOV := 36.6
const PANEL_FOV := 35.6
const RING := preload("res://game/shell.gdshader")
const DECOR := [
	["rock", Vector3(-1.78, 1.23, 1.00), .30],
	["gem", Vector3(1.40, 1.76, .86), .163],
	["gem", Vector3(1.08, 2.04, .42), .105],
	["spike", Vector3(1.93, -1.38, 1.53), .347],
	["shard", Vector3(2.20, .92, .99), .189],
	["gem", Vector3(-1.18, -1.92, 1.18), .141],
]

@onready var cam: Camera3D = $"../FlowerPlanet/Camera3D"
@onready var meadow: Node3D = $"../FlowerPlanet/Meadow"
@onready var sky: ShaderMaterial = $"../FlowerPlanet/WorldEnvironment".environment.sky.sky_material
var models := Models.new()
var ship := models.make("ship")
var tyrant := models.make("boss")
var _boss_family := Sim.ORIGINAL
var portal := MeshInstance3D.new()
var _event_zoom := 0.
var shell := MeshInstance3D.new()
var barrier := MeshInstance3D.new()
var decor := Node3D.new()
var craft: Array[Node3D] = []
var batches := Batches.new()

class Ripple:
	var pos: Vector3
	var inner: float
	var outer: float
	var start: float

const RIPPLE_TIME := .38
var _ripples: Array[Ripple] = []
var _airborne := false
var _pulse := 1.
var _motion := Vector2.ZERO
var _bank := 0.
var _prev_heading := Vector2.UP
var _last_time := 0.
var warp := ColorRect.new()
var intro := 1.0
var elapsed := 0.0
var drift := Vector2.ZERO
var _widen := 0.0
var _turn := Basis.IDENTITY
var _menu_turn := Basis.IDENTITY
var _last := Basis.IDENTITY
var portrait := false
var canvas := FOCUS*2.
var focal_px := 0.

func layout(bounds: Vector2, tall: bool) -> void:
	canvas = bounds
	portrait = tall
	warp.size = bounds
	sky.set_shader_parameter("screen_span",bounds/360.)
	# The 4.7 WeChat template supplies pixel coordinates to sky shaders.
	# Use the render target size here, independent of logical HUD units and DPR.
	if OS.has_feature("wechat") and Engine.get_version_info().hex < 0x040800:
		var pixels := Vector2(get_window().size).max(Vector2.ONE)
		sky.set_shader_parameter("screen_uv_scale", Vector2.ONE / pixels)

func _ready() -> void:
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	add_child(batches)
	batches.build(models)
	add_child(ship)
	tyrant.visible = false
	add_child(tyrant)
	portal.mesh = QuadMesh.new()
	var vortex := ShaderMaterial.new()
	vortex.shader = preload("res://game/portal.gdshader")
	portal.material_override = vortex
	portal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	portal.visible = false
	add_child(portal)
	var bubble := SphereMesh.new()
	bubble.radius = .273
	bubble.height = .546
	bubble.radial_segments = 36
	bubble.rings = 18
	barrier.mesh = bubble
	var shield := ShaderMaterial.new()
	shield.shader = preload("res://game/barrier.gdshader")
	shield.render_priority = 2
	barrier.material_override = shield
	barrier.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	barrier.visible = false
	add_child(barrier)
	warp.name = "DashBlur"
	warp.size = canvas
	warp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	warp.visible = false
	var fx := ShaderMaterial.new()
	fx.shader = preload("res://game/warp.gdshader")
	warp.material = fx
	add_child(warp)
	add_child(decor)
	add_child(shell)
	shell.mesh = _build_shell()
	var mat := ShaderMaterial.new()
	mat.shader = RING
	mat.set_shader_parameter("bomb_radius", Sim.BOMB_RADIUS)
	shell.material_override = mat
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.visible = false
	for entry in DECOR:
		var model := models.make(entry[0])
		craft.append(model)
		decor.add_child(model)
	cam.position.x = MENU_X
	cam.fov = START_FOV

func _build_shell() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# An icosahedron subdivided three times, with individual barycentric triangles.
	var a := Vector3.BACK
	var h := 1.0 / sqrt(5.0)
	for i in 5:
		var p := Vector3(2*h, 0, h).rotated(a, TAU*i/5.)
		var q := p.rotated(a, TAU/5.)
		var j := p.rotated(a, PI/5.)
		j.z = -h
		var k := j.rotated(a, TAU/5.)
		_facet(surface, a, q, p, 3)
		_facet(surface, p, q, j, 3)
		_facet(surface, j, q, k, 3)
		_facet(surface, j, k, -a, 3)
	return surface.commit()

func _facet(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, depth: int) -> void:
	if depth > 0:
		var p := (a+b).normalized()
		var q := (b+c).normalized()
		var t := (c+a).normalized()
		_facet(surface, a, p, t, depth-1)
		_facet(surface, p, b, q, depth-1)
		_facet(surface, t, q, c, depth-1)
		_facet(surface, p, q, t, depth-1)
	else:
		var vertices := [a,b,c]
		for i in 3:
			surface.set_color([Color.RED,Color.GREEN,Color.BLUE][i])
			surface.set_normal(vertices[i])
			surface.add_vertex(vertices[i]*R)

func detonate(pos: Vector3) -> void:
	_pulse = 0.
	shell.material_override.set_shader_parameter("source",pos)

func ripple(pos: Vector3, inner: float, outer: float, now: float) -> void:
	var wave := Ripple.new()
	wave.pos = pos
	wave.inner = inner
	wave.outer = outer
	wave.start = now
	_ripples.append(wave)

func reset() -> void:
	_ripples.clear()
	batches.begin()
	batches.finish()
	warp.visible = false
	_bank = 0.
	_prev_heading = Vector2.UP
	_last_time = 0.
	_motion = Vector2.ZERO
	_pulse = 1.
	shell.material_override.set_shader_parameter("bomb_phase",1.)
	_last = Basis.IDENTITY
	_turn = _menu_turn
	_widen = 0.0
	_event_zoom = 0.
	portal.visible = false
	tyrant.visible = false

func update_view(run: Sim, dt: float, menu: bool, battle: bool) -> void:
	elapsed += dt
	intro = 0. if (battle and not menu) else move_toward(intro, 1.0 if menu else 0.0, dt*2.65)
	var sim_dt := maxf(0.,run.elapsed - _last_time)
	_last_time = run.elapsed
	if _pulse < 1.:
		_pulse = minf(1.,_pulse+sim_dt/.78)
		shell.material_override.set_shader_parameter("bomb_phase",_pulse)
	var blend := smoothstep(0., 1., intro)
	var dash_fraction := 1.-run.dash_left/Sim.DASH_TIME
	var pulse := smoothstep(0.,.18,dash_fraction) * (1.-smoothstep(.61,1.,dash_fraction))
	_widen = lerpf(_widen, pulse, 1.-exp(-sim_dt*19.))
	warp.visible = not menu and battle and pulse > .002
	if warp.visible:
		warp.material.set_shader_parameter("power",pulse)
		warp.material.set_shader_parameter("direction",run.heading)
	cam.position.x = 0. if portrait else MENU_X*blend
	var duel := run.boss != null and not run.over
	var zoom := (1.1 if portrait else 2.6) if run.rain_active else 0.
	if duel:
		var axis := run.frame.x if portrait else run.frame.y
		zoom = (0. if portrait else 3.9) + 5.5*smoothstep(.46,.84,absf(axis.dot(run.boss.pos)))
	_event_zoom = lerpf(_event_zoom, zoom, 1.-exp(-sim_dt*3.))
	# Use a 720-unit short axis for both layouts. The portrait camera tilts a
	# little to leave the bottom clear for the pilot's thumbs.
	var play := PORTRAIT_FOV if portrait else PLAY_FOV
	var angle := lerpf(play + 2.4*_widen + _event_zoom,PANEL_FOV if portrait else START_FOV,blend)
	focal_px = 360. / tan(deg_to_rad(angle)*.5)
	cam.fov = rad_to_deg(2.*atan(.5*canvas.y/focal_px))
	cam.rotation.x = -atan(canvas.y*lerpf(.06,.015,blend)/focal_px) if portrait else 0.
	if warp.visible:
		warp.material.set_shader_parameter("origin",cam.unproject_position(Vector3.BACK*R)/canvas)
	if menu:
		_menu_turn = _menu_turn.rotated(Vector3(.13,1.,.1).normalized(), dt*.104).orthonormalized()
		drift += Vector2(.0028, -.001)*dt
	elif battle:
		var delta := _last.transposed()*run.frame.z
		if sim_dt > 0.:
			var velocity := (Vector2(delta.x,-delta.y)/sim_dt).limit_length()
			_motion = _motion.lerp(velocity,1.-exp(-sim_dt*10.))
		drift += Vector2(delta.x,delta.y)*.29
	_last = run.frame
	var facing := run.frame.transposed()
	meadow.basis = _menu_turn if menu else facing * _turn
	shell.basis = facing
	shell.visible = not menu
	var center := cam.unproject_position(Vector3.ZERO)
	var rad := 2.081 / sqrt(100.-2.081*2.081) * focal_px/360.
	var shift := 1. if portrait else 1.045
	sky.set_shader_parameter("planet_xy", (center-canvas*.5)*Vector2(1,-1)/360.*shift)
	sky.set_shader_parameter("planet_r", rad)
	sky.set_shader_parameter("drift", drift)
	decor.visible = menu
	batches.visible = battle and not menu
	var flying := battle and not menu and not run.over
	if flying and duel:
		_pose_boss(run.boss,facing)
	else:
		portal.visible = false
		tyrant.visible = false
	if flying != _airborne:
		_airborne = flying
		meadow.set_flight_shadow(flying)
	ship.visible = menu or flying
	barrier.visible = flying and run.shields > 0
	if menu:
		_showcase()
	else:
		_play_view(run, facing, battle, sim_dt)

func _showcase() -> void:
	var t := elapsed
	var bank := .47 + .16*sin(t*1.45)
	var roll := Basis(Vector3.BACK, -.91 + .055*cos(t*.91))
	ship.basis = (roll * Basis(Vector3.RIGHT,.22) * Basis(Vector3.UP,bank)).scaled(Vector3.ONE*.598)
	ship.position = Vector3(1.55+.076*sin(t*1.17), -.12+.083*cos(t*1.61), 2.63)
	if portrait:
		ship.position = Vector3(1.06+.076*sin(t*1.17),-.74+.083*cos(t*1.61),2.63)
	models.animate(ship, "ship", t, 0., .38+.16*cos(t*2.8))
	for i in craft.size():
		var node := craft[i]
		var item: Array = DECOR[i]
		var kind: String = item[0]
		var spin := t*(.55+.026*i)+i*1.4
		var rot := Basis(Vector3.RIGHT, -.24)*Basis(Vector3.UP, spin)
		if kind == "spike":
			rot = Basis(Vector3.BACK, -.27+sin(spin)*.1)*Basis(Vector3.UP,-.28)
		elif kind == "gem":
			rot = Basis(Vector3.BACK, .47*cos(spin*.7))*Basis(Vector3.UP,spin)
		node.position = item[1]+Vector3(sin(spin),cos(spin*.81),0)*.088
		if portrait and kind == "spike":
			node.position = Vector3(-2.14+.07*cos(spin),-.97+.09*sin(spin),1.22)
		node.basis = rot.scaled(Vector3.ONE*float(item[2]))

func _play_view(run: Sim, facing: Basis, battle: bool, dt: float) -> void:
	var blink := run.invulnerable > 0. and fmod(run.elapsed,.2) < .085
	var boost := 1. if run.dash_left > 0 else .07 + .24*_motion.length()
	var yaw := -Vector2.UP.angle_to(run.heading)
	var steering := clampf(_prev_heading.angle_to(run.heading)/maxf(.001,dt),-6.,6.)
	_prev_heading = run.heading
	var target := run.heading.orthogonal().dot(_motion)*.40-steering*.036
	_bank = lerpf(_bank,target if run.dash_left <= 0. else 0.,1.-exp(-dt*12.))
	var roll := _bank + .06*sin(run.elapsed*2.7)
	if run.dash_left > 0.:
		roll += TAU*smoothstep(0.,1.,1.-run.dash_left/Sim.DASH_TIME)
	var pitch := -.16-.09*run.heading.dot(_motion)+.044*sin(run.elapsed*2.)
	var attitude := Basis(Vector3.BACK,yaw)*Basis(Vector3.RIGHT,pitch)*Basis(Vector3.UP,roll)
	ship.position = Vector3.BACK*(R + .022*cos(run.elapsed*2.8))
	ship.basis = attitude.scaled(Vector3.ONE*HERO_SIZE)
	if barrier.visible:
		barrier.position = ship.position
		barrier.material_override.set_shader_parameter("clock",run.elapsed)
	models.animate(ship, "ship", run.elapsed, .58 if blink else 0., boost)
	if not battle:
		return
	batches.begin()
	for mark in run.bubbles:
		var progress := clampf(1. - mark.left / mark.total, 0., 1.)
		# Only the next band lights up. Derive its lead time from the cast,
		# not the queen's current HP (which may have changed since locking).
		var lead := .60
		if mark.tide_layer == 0:
			lead = Sim.TIDE_FIRST
		elif mark.tide_layer > 0:
			lead = (mark.total - Sim.TIDE_FIRST) / mark.tide_layer
		var heat := 0.
		if mark.left <= lead + .000001:
			heat = .16 + .64 * clampf(1. - mark.left / lead, 0., 1.)
		batches.put_tide(facing, R, mark.pos, mark.inner_radius, mark.radius, progress, heat)
	for i in range(_ripples.size() - 1, -1, -1):
		var wave := _ripples[i]
		var t := (run.elapsed - wave.start) / RIPPLE_TIME
		if t >= 1.:
			_ripples.remove_at(i)
		else:
			batches.put_tide(facing, R, wave.pos, wave.inner, wave.outer, t, 1.)
	for b in run.bodies:
		if b.kind == "bullet" or b.kind == "enemy_bullet":
			batches.put_round(b,facing,R,cam.position)
		elif b != run.boss and b.warning <= (RAIN_FALL if b.rain else .64):
			_pose(b, facing)
	batches.finish()

func _pose_boss(b: Sim.Body, facing: Basis) -> void:
	if _boss_family != b.family:
		_boss_family = b.family
		tyrant.mesh = models.mesh_for(Models.ENEMIES.boss[b.family])
		tyrant.material_override.set_shader_parameter("boss_model", b.family == Sim.ORIGINAL)
	var n := facing*b.pos
	var at := n*R
	var eye := (cam.position-at).normalized()
	var phase := 1.-b.warning/Sim.BOSS_INTRO
	var radius := b.radius*R
	portal.visible = phase < 1.
	if portal.visible:
		portal.position = at - eye*.24
		portal.basis = Basis.looking_at(eye, Vector3.UP, true).scaled(Vector3.ONE*radius*5.1)
		portal.material_override.set_shader_parameter("phase",phase)

	var emerge := smoothstep(.51,.86,phase)
	tyrant.visible = emerge > .001
	if not tyrant.visible:
		return
	var duration := Sim.BOSS_WINDUP if b.family == Sim.ORIGINAL else b.windup_total
	var charge := 1.-b.windup/duration if b.windup > 0. and duration > 0. else 0.
	var size := emerge*1.11 - .11*smoothstep(.86,1.,phase)
	tyrant.position = at + eye*(.036*sin(b.age*3.2) - .18*(1.-emerge))
	var look := (eye-.24*Vector3(n.x,n.y,0.)).normalized()
	var turn := Basis.looking_at(look,Vector3.UP,true)
	turn *= Basis(Vector3.RIGHT, -.12+.06*cos(b.age*2.))
	turn *= Basis(Vector3.BACK, .066*sin(b.age*1.7) - 1.6*(1.-emerge))
	var furnace := 0.
	if b.family == Sim.BEETLE:
		if b.action == "ram":
			turn *= _ram_tilt(b, facing*b.dir, charge)
			if b.ram_left > 0. and b.windup <= 0.:
				charge = 1.
		elif b.action == "exposed":
			furnace = .72 + .28*cos(b.age*17.)
			turn *= Basis(Vector3.RIGHT, .21)
	elif b.family == Sim.TIDE:
		var breath := .035*sin(b.age*4.) + .08*charge
		turn = turn * Basis.from_scale(Vector3(1.+breath, 1.-.5*breath, 1.))
	tyrant.basis = turn.scaled(Vector3.ONE*radius*size)
	tyrant.material_override.set_shader_parameter("furnace", furnace)
	models.animate(tyrant,"boss",b.age,b.flash*.32,charge)

static func _ram_tilt(b: Sim.Body, dir: Vector3, charge: float) -> Basis:
	# Pitch toward the locked heading without turning the whole face edge-on.
	var lean := -.35*charge if b.windup > 0. else .52
	return Basis(Vector3.BACK, -dir.x*lean) * Basis(Vector3.RIGHT, dir.y*lean)

static func rain_fall(left: float) -> float:
	# The 3D rock and the tip of its streak must coincide while the planet turns.
	var t := 1. - left/RAIN_FALL
	return 1. - t*t

func _pose(b: Sim.Body, facing: Basis) -> void:
	var n := facing*b.pos
	if n.z < -.68 and b.warning <= 0.:
		return
	var dir := facing*b.dir
	var radius := b.radius*R
	var fall := rain_fall(b.warning) if b.rain else pow(b.warning/.64, 2.)
	var pos := n*(R + (RAIN_HEIGHT if b.rain else 4.6)*fall)
	var turn := Basis(dir.cross(n), dir, n)
	var charge := 0.
	match b.kind:
		"spike", "elite" when b.family != Sim.ORIGINAL:
			var beat := b.age*4.2 + b.uid*1.37
			turn = Basis.looking_at(cam.position-pos, Vector3.UP, true)
			turn *= Basis(Vector3.BACK, .12*sin(beat))
			if b.windup > 0. and b.windup_total > 0.:
				charge = 1.-b.windup/b.windup_total
			if b.family == Sim.TIDE:
				var breath := .07*cos(beat) + .12*charge
				turn *= Basis.from_scale(Vector3(1.+breath, 1.-.55*breath, 1.))
				pos += n*.048*sin(beat)
			elif b.action == "ram":
				turn *= _ram_tilt(b,dir,charge)
				if b.ram_left > 0. and b.windup <= 0.:
					charge = 1.
			else:
				turn *= Basis(Vector3.RIGHT, -.13+.09*cos(beat))
				radius *= 1.+.08*charge
		"drop":
			var beat := b.age*3.35 + b.uid*1.48
			pos += n*.055*sin(beat)
			turn = Basis.looking_at(cam.position-pos,Vector3.UP,true)
			turn *= Basis(Vector3.UP, .34*sin(beat*.79))
			turn *= Basis(Vector3.BACK, .082*cos(beat))
			radius *= .45 + .55*smoothstep(0.,.16,b.age)
		"elite":
			var up := n.lerp((cam.position-pos).normalized(),.28).normalized()
			turn = Basis(Quaternion(Vector3.BACK,up))*Basis(Vector3.BACK,b.age*1.38)
			pos += n*.052*sin(b.age*3.6)
			if b.windup > 0.:
				charge = 1.-b.windup/Sim.WINDUP_TIME
				radius *= 1.+.12*charge
		"spike":
			var front := (cam.position-pos).normalized()
			var gaze := (front-.27*Vector3(n.x,n.y,0.)).normalized()
			var right := Vector3.UP.cross(gaze).normalized()
			turn = Basis(right,gaze.cross(right),gaze)
			turn = turn * Basis(Vector3.BACK,.22*n.x+.13*sin(b.age*5.))
			radius *= 1.+.048*cos(b.age*6.)
		"gem":
			turn = Basis(Quaternion(Vector3.BACK,n))
			turn = turn*Basis(Vector3.BACK,sin(b.age*2.3)*.29)*Basis(Vector3.UP,b.age*2.35)
			pos += n*.042*sin(b.age*4.)
			radius *= 1.12
			if not b.attracted:
				radius *= maxf(.005,1.-smoothstep(Sim.GEM_LIFETIME-1.,Sim.GEM_LIFETIME,b.age))
		_:
			var roll := b.age*1.44 + n.y + b.uid*.72
			turn = turn*Basis(Vector3.RIGHT,roll)*Basis(Vector3.UP,roll*1.35)
	radius *= 1.-.83*fall
	if b.glowing or b.kind == "drop":
		batches.put_halo(b,pos,cam.position,radius)
	turn = turn.scaled(Vector3.ONE * radius)
	batches.put_body(b,Transform3D(turn,pos),charge)
