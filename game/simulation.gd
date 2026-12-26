extends RefCounted
## Gameplay on a unit sphere. Distances, radii and speeds are angular (radians).
## frame.x is screen right, frame.y is screen up, frame.z is the player's position.

signal event(id: String, pos: Vector3, value: int)

const GUN_COST := 80
const BOMB_COST := 100
const LIFE_COST := 300
const MAX_LEVEL := 10
const MAX_PELLETS := 6
const FULL_SPREAD_LEVEL := MAX_PELLETS - 1
const FIRE_RATE_STEP := .02
const BULLET_SPEED_STEP := .03
const PLAYER_RADIUS := .057
const MOVE_SPEED := .96
const DASH_TIME := .80
const DASH_COOLDOWN := 3.3
const FIRE_INTERVAL := .16
const BULLET_SPEED := 3.85
const SHOT_RANGE := deg_to_rad(100.0)
# A spherical cap of angular radius a covers (1-cos(a))/2 of the planet.
const BOMB_RADIUS := acos(1.0 / 3.0)
const WARNING_TIME := 1.45
const ELITE_START := 30.0
const WINDUP_TIME := .9
const BARRAGE_COUNT := 12
const BARRAGE_COOLDOWN := 2.45
const ENEMY_BULLET_SPEED := .85
const MAX_THREATS := 38
const MAX_POOL := 256
const GEM_LIFETIME := 45.0
const GLOW_CHANCE := .10
const UPGRADE_CHANCE := .20
const NUKE_CHANCE := .05
const SHIELD_CHANCE := .02
const NUKE_DROP_LIMIT := 5
const POINTS_BONUS := 500
const RADII := {"rock": .102, "shard": .052, "spike": .077, "gem": .031, "bullet": .013,
		"elite": .106, "enemy_bullet": .021, "drop": .047}
const REWARDS := {"rock": 100, "shard": 20, "spike": 150, "elite": 1000}


class Body:
	var uid: int
	var slot: int
	var kind: String
	var pos: Vector3
	var dir: Vector3
	var previous: Vector3
	var radius: float
	var speed := 0.0
	var age := 0.0
	var warning := 0.0
	var windup := 0.0
	var cooldown := 0.0
	var flash := 0.0
	var hp := 1
	var distance := 0.0
	var attracted := false
	var glowing := false
	var reward := ""

	# Advance along a great circle and transport its tangent through the same angle.
	func travel(arc: float) -> void:
		var c := cos(arc)
		var s := sin(arc)
		var start := pos
		pos = (start * c + dir * s).normalized()
		dir = (dir * c - start * s).slide(pos).normalized()


var frame := Basis.IDENTITY
var heading := Vector2.UP
var lives := 3
var bombs := 3
var shields := 0
var gems := 0
var level := 1
var score := 0
var kills := 0
var elapsed := 0.0
var dash_left := 0.0
var invulnerable := 0.0
var charge := 1.0
var over := false
var bodies: Array[Body] = []

var _rng := RandomNumberGenerator.new()
# Rolling a reward must not reroll the trajectory or number of fragments.
var _loot_rng := RandomNumberGenerator.new()
var _fire_left := 0.0
var _next_drop := 0.35
var _next_elite := ELITE_START
var _elite_waves := 0
var _drops := 0
var _hazards: Array[Body] = []
var _shots: Array[Body] = []
var _enemy_shots: Array[Body] = []
var _next_uid := 0
var _pool: Array[Body] = []
var _retired: Array[Body] = []


func reset(seed_value: int, gems_at_start: int) -> void:
	_rng.seed = seed_value
	_loot_rng.seed = seed_value ^ 0x72AD139F
	frame = Basis.IDENTITY
	heading = Vector2.UP
	lives = 3
	bombs = 3
	shields = 0
	gems = maxi(0, gems_at_start)
	level = 1
	score = 0
	kills = 0
	elapsed = 0.0
	dash_left = 0.0
	invulnerable = 0.0
	charge = 1.0
	over = false
	while not bodies.is_empty():
		_retire(bodies.back())
	_recycle()
	_hazards.clear()
	_shots.clear()
	_enemy_shots.clear()
	_fire_left = 0.0
	_next_drop = 0.35
	_next_elite = ELITE_START
	_elite_waves = 0
	_drops = 0


func buy(item: String) -> bool:
	if over:
		return false
	match item:
		"gun":
			if gems < GUN_COST or level >= MAX_LEVEL:
				return false
			gems -= GUN_COST
			level += 1
		"bomb":
			if gems < BOMB_COST:
				return false
			gems -= BOMB_COST
			bombs += 1
		"life":
			if gems < LIFE_COST:
				return false
			gems -= LIFE_COST
			lives += 1
		_:
			return false
	return true


func pellets() -> int:
	return mini(level + 1, MAX_PELLETS)


func bonus_levels() -> int:
	return maxi(0, level - FULL_SPREAD_LEVEL)


func damage() -> int:
	return 1 + bonus_levels()


# Bonuses add against the base stats. Frequency is the inverse of the interval.
func fire_interval() -> float:
	return FIRE_INTERVAL / (1.0 + bonus_levels() * FIRE_RATE_STEP)


func bullet_speed() -> float:
	return BULLET_SPEED * (1.0 + bonus_levels() * BULLET_SPEED_STEP)


func step(dt: float, move: Vector2, aim: Vector2, firing: bool, dash_pressed: bool, bomb_pressed: bool) -> void:
	if dt <= 0 or over:
		return
	# Short arcs keep the swept chord test accurate even after a slow render frame.
	var steps := maxi(1, ceili(dt * 60.0 - .00001))
	move = move.normalized()
	aim = aim.normalized()
	for i in steps:
		_tick(dt / steps, move, aim, firing, dash_pressed and i == 0, bomb_pressed and i == 0)
		if over:
			break
	_recycle()


func _tick(dt: float, move: Vector2, aim: Vector2, firing: bool, dash: bool, bomb: bool) -> void:
	elapsed += dt
	invulnerable = maxf(0.0, invulnerable - dt)
	_fire_left -= dt
	if dash_left <= 0:
		if not aim.is_zero_approx():
			heading = aim
		if charge < 1.0:
			charge += dt / DASH_COOLDOWN
			if charge >= 1.0 - .000001:
				charge = 1.0
				event.emit("ready", frame.z, 0)
		if dash and charge >= 1.0:
			charge = 0.0
			dash_left = DASH_TIME
			if not move.is_zero_approx():
				heading = move
			event.emit("dash", frame.z, 0)

	var previous := frame.z
	var dashing := dash_left > 0
	if dashing:
		var before := dash_arc(DASH_TIME - dash_left)
		dash_left = maxf(0.0, dash_left - dt)
		if dash_left < .000001:
			dash_left = 0.0
		_move(heading, dash_arc(DASH_TIME - dash_left) - before)
	elif not move.is_zero_approx():
		_move(move, MOVE_SPEED * dt)

	if bomb and bombs > 0:
		bombs -= 1
		_detonate()
	if firing and not dashing and _fire_left <= 0:
		_shoot()
		_fire_left += fire_interval()
	else:
		_fire_left = maxf(0.0, _fire_left)

	_schedule(dt)
	_advance(dt)
	_resolve_hits(previous, dashing)


static func dash_arc(seconds: float) -> float:
	# Integrate the eased arc, so a fractional final tick still reaches 90 degrees.
	var u := clampf(seconds / DASH_TIME, 0.0, 1.0)
	return PI * .5 * lerpf(u, smoothstep(0.0, 1.0, u), .32)


func _move(input: Vector2, arc: float) -> void:
	# Rotating the entire frame parallel-transports both control axes across the poles.
	var axis := Vector3(input.y, input.x, 0)
	frame = (frame * Basis(axis, arc)).orthonormalized()


func _add(kind: String, pos: Vector3, dir: Vector3, speed: float) -> Body:
	var b: Body = Body.new() if _pool.is_empty() else _pool.pop_back()
	_next_uid += 1
	b.uid = _next_uid
	b.slot = bodies.size()
	b.kind = kind
	b.pos = pos
	b.previous = pos
	b.dir = dir
	b.speed = speed
	b.radius = RADII[kind]
	b.age = 0.0
	b.warning = 0.0
	b.windup = 0.0
	b.cooldown = 0.0
	b.flash = 0.0
	b.hp = 1
	b.distance = 0.0
	b.attracted = false
	b.glowing = false
	b.reward = ""
	bodies.append(b)
	return b


func _retire(b: Body) -> void:
	# Swap-remove in O(1). Iterate backward when mutating the live array.
	var last: Body = bodies.pop_back()
	if last != b:
		last.slot = b.slot
		bodies[b.slot] = last
	b.slot = -1
	if _pool.size() + _retired.size() < MAX_POOL:
		_retired.append(b)


func _recycle() -> void:
	# A killed body can still be referenced by collision lists until step() ends.
	if not _retired.is_empty():
		_pool.append_array(_retired)
		_retired.clear()


func _shoot() -> void:
	var count := pellets()
	var speed := bullet_speed()
	var strength := damage()
	var forward := frame.x * heading.x - frame.y * heading.y
	for i in count:
		var angle := (i - (count - 1) * .5) * deg_to_rad(5.0)
		var b := _add("bullet", frame.z, forward.rotated(frame.z, angle), speed)
		b.hp = strength
	event.emit("shoot", frame.z, 0)


func _schedule(dt: float) -> void:
	_next_drop -= dt
	if _next_drop > 0:
		return
	var count := 0
	var existing_elite: Body
	var elites := 0
	for b in bodies:
		if b.kind in REWARDS:
			count += 1
			if b.kind == "elite":
				existing_elite = b
				elites += 1
	if count >= MAX_THREATS:
		_next_drop = .4
		return
	var pressure := minf(elapsed / 210.0, 1.0)
	var pair := elapsed >= 16 and _drops % (3 if elapsed > 85 else 5) == 0
	var elite_wave := elapsed >= _next_elite and elites < 2
	if elite_wave:
		_elite_waves += 1
		pair = elites == 0 and _elite_waves % 3 == 0
		_next_elite = elapsed + lerpf(18.0, 10.0, pressure)
	var angle := .68 if _drops == 0 else _rng.randf_range(-PI, PI)
	for i in mini(2 if pair else 1, MAX_THREATS - count):
		var toward := frame.x * cos(angle) + frame.y * sin(angle)
		var arc := 1.04 if elite_wave else _rng.randf_range(.82, 1.27)
		var pos := (frame.z * cos(arc) + toward * sin(arc)).normalized()
		if elite_wave and existing_elite and existing_elite.pos.dot(pos) > cos(.43):
			pos = (frame.z * cos(arc) - toward * sin(arc)).normalized()
		var aim := frame.z.slide(pos).normalized()
		var b: Body
		if elite_wave:
			b = _add("elite", pos, aim, .44 + pressure * .28)
			b.hp = 12 + int(pressure * 24)
			b.cooldown = .35
		elif elapsed >= 18 and (_drops % 4 == 0 or _rng.randf() < pressure * .23):
			b = _add("spike", pos, aim, .34 + pressure * .71)
			b.hp = 3 + int(pressure * 10)
		else:
			if _drops > 0:
				aim = aim.rotated(pos, _rng.randf_range(-.62, .62))
			b = _add("rock", pos, aim, _rng.randf_range(.18, .29) + pressure * .32)
			b.hp = 5 + int(pressure * 13)
			b.glowing = _loot_rng.randf() < GLOW_CHANCE
		b.warning = WARNING_TIME
		event.emit("warning", pos, 0)
		angle += .56 if elite_wave else _rng.randf_range(1.75, 3.94)
		_drops += 1
	_next_drop = _rng.randf_range(.87, 1.13) * lerpf(1.93, .58, sqrt(pressure))


func _advance(dt: float) -> void:
	_hazards.clear()
	_shots.clear()
	_enemy_shots.clear()
	var partner: Body
	for i in range(bodies.size() - 1, -1, -1):
		var b := bodies[i]
		b.age += dt
		b.previous = b.pos
		b.flash = maxf(0.0, b.flash - dt * 8.0)
		if b.warning > 0.0:
			b.warning = maxf(0.0, b.warning - dt)
			if b.warning > 0.0:
				continue
			event.emit("impact", b.pos, 0)
		match b.kind:
			"bullet", "enemy_bullet":
				var arc := minf(b.speed * dt, SHOT_RANGE - b.distance)
				b.distance += arc
				b.travel(arc)
				if b.kind == "bullet":
					_shots.append(b)
				else:
					_enemy_shots.append(b)
			"drop":
				# The badge stays at its landing point, including on the far side.
				if b.pos.dot(frame.z) >= cos(PLAYER_RADIUS + b.radius + .025):
					_pickup(b)
			"gem":
				if _collect(b, dt):
					_retire(b)
			"elite":
				_advance_elite(b, dt)
				if partner and b.pos.dot(partner.pos) > cos(.27):
					# Keep the two bodies apart without moving a telegraphed firing point.
					if b.windup <= 0.0:
						_separate(b, partner)
					elif partner.windup <= 0.0:
						_separate(partner, b)
				partner = b
				_hazards.append(b)
			_:
				if b.kind == "spike":
					if absf(frame.z.dot(b.pos)) < .999999:
						b.dir = frame.z.slide(b.pos).normalized()
				elif b.age > 24 and b.pos.dot(frame.z) < 0:
					# Retire old drifting debris only on the far side.
					_retire(b)
					continue
				b.travel(b.speed * dt)
				_hazards.append(b)


func _separate(moving: Body, fixed: Body) -> void:
	var away := moving.pos.slide(fixed.pos).normalized()
	if away.is_zero_approx():
		away = fixed.dir
	moving.pos = (fixed.pos * cos(.27) + away * sin(.27)).normalized()
	moving.dir = moving.dir.slide(moving.pos).normalized()


func _advance_elite(b: Body, dt: float) -> void:
	# Once the windup starts, both position and firing direction lock in.
	if b.windup > 0.0:
		b.windup = maxf(0.0, b.windup - dt)
		if b.windup <= .000001:
			b.windup = 0.0
			b.cooldown = BARRAGE_COOLDOWN
			for i in BARRAGE_COUNT:
				var dir := b.dir.rotated(b.pos, TAU * i / BARRAGE_COUNT)
				var shot := _add("enemy_bullet", b.pos, dir, ENEMY_BULLET_SPEED)
				_enemy_shots.append(shot)
			event.emit("barrage", b.pos, BARRAGE_COUNT)
		return
	b.cooldown = maxf(0.0, b.cooldown - dt)
	var alignment := b.pos.dot(frame.z)
	if absf(alignment) < .999999:
		b.dir = frame.z.slide(b.pos).normalized()
	if b.cooldown <= 0.0 and alignment > cos(1.24):
		b.windup = WINDUP_TIME
		event.emit("charge", b.pos, BARRAGE_COUNT)
	elif alignment < cos(.93):
		b.travel(b.speed * dt)
	elif alignment > cos(.52):
		b.travel(-b.speed * dt)


# Conditional chances per glowing rock. An unclaimed upgrade reserves one
# level, so collecting it later keeps the next drop chance unchanged.
func loot_chances() -> Vector3:
	var effective_level := level
	for b in bodies:
		if b.kind == "drop" and b.reward == "upgrade":
			effective_level += 1
	var upgrade := 0.0
	if effective_level < MAX_LEVEL:
		upgrade = UPGRADE_CHANCE * pow(.5, effective_level - 1)
	return Vector3(upgrade, NUKE_CHANCE if bombs < NUKE_DROP_LIMIT else 0.0, SHIELD_CHANCE)


func _drop_reward(rock: Body) -> void:
	var odds := loot_chances()
	var roll := _loot_rng.randf()
	var drop := _add("drop", rock.pos, rock.dir, 0.)
	if roll < odds.x:
		drop.reward = "upgrade"
	elif roll < odds.x + odds.y:
		drop.reward = "nuke"
	elif roll < odds.x + odds.y + odds.z:
		drop.reward = "shield"
	else:
		drop.reward = "points"


func _pickup(b: Body) -> void:
	var reward := b.reward
	_retire(b)
	# A supply station purchase can fill the last level after the drop.
	if reward == "upgrade" and level >= MAX_LEVEL:
		reward = "points"
	match reward:
		"upgrade":
			level += 1
			event.emit("upgrade", b.pos, level)
		"nuke":
			bombs += 1
			event.emit("nuke", b.pos, bombs)
		"shield":
			shields += 1
			event.emit("shield", b.pos, shields)
		"points":
			score += POINTS_BONUS
			event.emit("points", b.pos, POINTS_BONUS)


func _collect(b: Body, dt: float) -> bool:
	var dot := b.pos.dot(frame.z)
	if dot > cos(.082):
		gems += 2
		event.emit("gem", b.pos, 2)
		return true
	if dot > cos(.34):
		b.attracted = true
	if b.attracted:
		b.dir = frame.z.slide(b.pos).normalized()
		b.speed = 2.65
	else:
		b.speed *= exp(-3.1 * dt)
	b.travel(b.speed * dt)
	return not b.attracted and (b.age > GEM_LIFETIME or (b.age > 22 and dot < 0.))


func _touches(start: Vector3, end: Vector3, radius: float, b: Body) -> bool:
	# Relative swept collision catches pellets and dashes that skim a moving shard.
	if end.dot(b.pos) < .94:
		return false
	var offset := start - b.previous
	var relative := end - b.pos - offset
	var t := clampf(-offset.dot(relative) / maxf(relative.length_squared(), .00000001), 0.0, 1.0)
	var contact := 2.0 * sin((radius + b.radius) * .5)
	return (offset + t * relative).length_squared() <= contact * contact


func _resolve_hits(previous: Vector3, dashing: bool) -> void:
	for bullet in _shots:
		var spent := false
		for b in _hazards:
			if b.hp <= 0 or not _touches(bullet.previous, bullet.pos, bullet.radius, b):
				continue
			b.hp -= bullet.hp
			if b.hp <= 0:
				_break(b, true)
			else:
				b.flash = 1.0
				event.emit("hit", b.pos, 0)
			spent = true
			break
		if spent or bullet.distance >= SHOT_RANGE - .000001:
			_retire(bullet)
	for bullet in _enemy_shots:
		if _touches(previous, frame.z, PLAYER_RADIUS, bullet):
			if not dashing and invulnerable <= 0:
				_take_hit()
				return
			_retire(bullet)
		elif bullet.distance >= SHOT_RANGE - .000001:
			_retire(bullet)
	for b in _hazards:
		if b.hp <= 0 or not _touches(previous, frame.z, PLAYER_RADIUS, b):
			continue
		if dashing:
			_break(b, false)
		elif invulnerable <= 0 and (b.kind != "shard" or b.age >= .18):
			_take_hit()
			break


func _detonate() -> void:
	_clear_field(true)
	event.emit("bomb", frame.z, 0)


func _take_hit() -> void:
	if shields > 0:
		shields -= 1
		event.emit("shield_break", frame.z, shields)
		_detonate()
		return
	lives -= 1
	over = lives <= 0
	_clear_field(false)
	invulnerable = 0.0 if over else 2.5
	event.emit("death", frame.z, 0)
	if over:
		event.emit("over", frame.z, 0)


func _break(b: Body, split: bool) -> void:
	b.hp = 0
	_retire(b)
	kills += 1
	var points: int = REWARDS[b.kind]
	score += points
	event.emit("break", b.pos, points)
	if b.kind == "rock" and b.glowing:
		_drop_reward(b)
	var fragments := split and b.kind == "rock"
	var count := _rng.randi_range(3, 5) if fragments else _rng.randi_range(1, 2)
	if b.kind == "elite":
		count = _rng.randi_range(6, 9)
	var offset := _rng.randf() * TAU
	for i in count:
		var dir := b.dir.rotated(b.pos, offset + TAU * i / count + _rng.randf_range(-.16, .16))
		if fragments:
			var shard := _add("shard", b.pos, dir, _rng.randf_range(.31, .51) + minf(elapsed / 650.0, .32))
			shard.hp = 1 + mini(int(elapsed / 55.0), 4)
			shard.travel(.063)
		else:
			var gem := _add("gem", b.pos, dir, _rng.randf_range(.22, .46))
			gem.travel(.03)


func _clear_field(bomb: bool) -> void:
	for i in range(bodies.size() - 1, -1, -1):
		var b := bodies[i]
		if b.kind == "gem" or b.kind == "drop":
			continue
		if bomb and (b.kind == "bullet" or frame.z.dot(b.pos) < cos(BOMB_RADIUS) - .000001):
			continue
		if bomb and b.kind in REWARDS and b.warning <= 0.0:
			_break(b, false)
		else:
			_retire(b)
	_next_drop = 1.05
