extends RefCounted
## Gameplay on a unit sphere. Distances, radii and speeds are angular (radians).
## frame.x is screen right, frame.y is screen up, frame.z is the player's position.

signal event(id: String, pos: Vector3, value: int)

const GUN_COST := 500
const BOMB_COST := 300
const LIFE_COST := 700
const MAX_LEVEL := 10
# Each column is a weapon level, starting at 1. Level 7 adds only a pellet.
const PELLETS_BY_LEVEL :=     [2, 3, 4, 5, 6, 6, 7, 7, 7, 7]
const DAMAGE_BY_LEVEL :=      [1, 1, 1, 1, 1, 1, 1, 1, 2, 3]
const SPEED_STEPS_BY_LEVEL := [0, 0, 0, 0, 0, 1, 1, 2, 3, 4]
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
const CYCLE_TIME := 180.0
const HP_GROWTH_PER_CYCLE := .50
const SPIKE_HP := 4
const ELITE_HP := 16
const MAX_PATROL_SPEED_BONUS := .30
const RAIN_START := CYCLE_TIME * .5
const RAIN_TIME := 15.0
const RAIN_WARNING := .83
const RAIN_INTERVAL := .116
const RAIN_NEAR := .15
const RAIN_FAR := .60
const RAIN_RADIUS := .044
const BOSS_INTRO := 3.0
const BOSS_COUNT := 16
const BOSS_WINDUP := .68
const BOSS_PERIOD := 1.48
const BOSS_SHOT_SPEED := .74
const BOSS_HP := 2400
const BOSS_NAME := "星环暴君"
const BOSS_REWARD := 20000
# A cycle closes with its own boss. Survivors keep the family assigned at spawn.
const ORIGINAL := 0
const BEETLE := 1
const TIDE := 2
const BOSS_NAMES := [BOSS_NAME, "熔炉甲皇", "幽潮女王"]
const MAGMA_COUNT := 5
const MAGMA_WINDUP := .45
const MAGMA_COOLDOWN := .40
const MAGMA_LIFE := 4.
const MAGMA_FLASH := .65
const MAGMA_BLAST := .215
const MAGMA_TURN := .64
const EMBER_RANGE := PI * .5
const RAM_TRIGGER := .55
const ELITE_RAM_ARC := 1.04
const ELITE_RAM_TIME := .53
const BOSS_RAM_ARC := 1.20
const BOSS_RAM_TIME := .50
# Each 120-degree sector takes eight volleys. Repeat it three times at the same speed.
const SPIRAL_WAVES := 24
const SPIRAL_STEP := deg_to_rad(15.)
const SPIRAL_INTERVAL := .28
# Shared edges, outside in. The last band is a disk.
const TIDE_EDGES := [.90, .68, .46, .24, 0.]
const TIDE_FIRST := .90
const TIDE_INTERVAL := .50
const TIDE_FAST_INTERVAL := .40
const MAX_THREATS := 38
const MAX_POOL := 256
const GEM_LIFETIME := 45.0
const GLOW_CHANCE := .10
const UPGRADE_CHANCE := .20
const NUKE_CHANCE := .05
const SHIELD_CHANCE := .03
const NUKE_DROP_LIMIT := 5
const POINTS_BONUS := 500
const RADII := {"rock": .102, "shard": .052, "spike": .077, "gem": .031, "bullet": .013,
		"elite": .106, "enemy_bullet": .021, "drop": .047, "boss": .210}
const REWARDS := {"rock": 100, "shard": 20, "spike": 150, "elite": 1000}


# A bubble isn't a target or a projectile. Its center stays fixed on the globe.
class Bubble:
	var pos: Vector3
	var radius: float
	var left: float
	var total: float
	var owner_uid: int
	var inner_radius := 0.
	var tide_layer := -1


class Body:
	var uid: int
	var slot: int
	var kind: String
	var family := ORIGINAL
	var action := ""
	var windup_total := 0.
	var sequence := 0
	var ram_left := 0.
	var ram_lockout := 0.
	var shot := ""
	var travel_limit := SHOT_RANGE
	var path_origin := Vector3.ZERO
	var path_dir := Vector3.ZERO
	var weave_side := 0.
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
	var rain := false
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
var boss: Body
var boss_name := BOSS_NAME
var bubbles: Array[Bubble] = []
var boss_max_hp := 0
var rain_active := false
var bodies: Array[Body] = []

var _next_rain := 0.
var _rain_cycle := -1
var _boss_cycle := 0
var _boss_time := 0.0
var _boss_volley := 0
var _half_damage := 0
var _passing_boss := false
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
	boss = null
	boss_max_hp = 0
	boss_name = BOSS_NAME
	bubbles.clear()
	rain_active = false
	_next_rain = 0.
	_rain_cycle = -1
	_boss_cycle = 0
	_boss_time = 0.0
	_boss_volley = 0
	_passing_boss = false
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


func pellets(at_level: int = level) -> int:
	return PELLETS_BY_LEVEL[at_level - 1]


func damage(at_level: int = level) -> int:
	return DAMAGE_BY_LEVEL[at_level - 1]


func speed_steps(at_level: int = level) -> int:
	return SPEED_STEPS_BY_LEVEL[at_level - 1]


# Bonuses add against the base stats. Frequency is the inverse of the interval.
func fire_interval() -> float:
	return FIRE_INTERVAL / (1.0 + speed_steps() * FIRE_RATE_STEP)


func bullet_speed() -> float:
	return BULLET_SPEED * (1.0 + speed_steps() * BULLET_SPEED_STEP)


func step(dt: float, move: Vector2, aim: Vector2, firing: bool, dash_pressed: bool, bomb_pressed: bool) -> void:
	if dt <= 0 or over:
		return
	# Short arcs keep the swept chord test accurate even after a slow render frame.
	var steps := maxi(1, ceili(dt * 60.0 - .00001))
	# Diagonal keys stay at full speed. Short stick deflections permit fine steering.
	move = move.limit_length(1.)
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
				heading = move.normalized()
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
		_move(move.normalized(), MOVE_SPEED * dt * move.length())

	if bomb and bombs > 0:
		bombs -= 1
		_detonate()
	if firing and not dashing and _fire_left <= 0:
		_shoot()
		_fire_left += fire_interval()
	else:
		_fire_left = maxf(0.0, _fire_left)

	for bubble in bubbles:
		bubble.left -= dt
	_schedule(dt, heading if dashing else move)
	_advance(dt)
	_resolve_hits(previous, dashing)
	if not bubbles.is_empty():
		_resolve_bubbles(previous, dashing)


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
	b.family = ORIGINAL
	b.action = ""
	b.windup_total = 0.
	b.sequence = 0
	b.ram_left = 0.
	b.ram_lockout = 0.
	b.shot = ""
	b.travel_limit = SHOT_RANGE
	b.path_origin = Vector3.ZERO
	b.path_dir = Vector3.ZERO
	b.weave_side = 0.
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
	b.rain = false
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


# The HUD and results use elapsed. Only wave scheduling and difficulty pause
# at the cycle boundary, starting when the boss portal opens.
func _wave_elapsed() -> float:
	return _boss_cycle * CYCLE_TIME if boss else elapsed - _boss_time


func cycle_time() -> float:
	# Epsilon keeps integer-second boundaries stable at 60 Hz.
	return fposmod(_wave_elapsed() + .000001, CYCLE_TIME)


func _cycle_index() -> int:
	return floori((_wave_elapsed() + .000001) / CYCLE_TIME)


# Each tier adds half the original HP, once at spawn.
func _spawn_hp(base_hp: int, tier: int) -> int:
	return roundi(base_hp * (1.0 + HP_GROWTH_PER_CYCLE * tier))


func _speed_progress() -> float:
	var start := RAIN_START + RAIN_TIME
	return clampf((cycle_time() - start) / (CYCLE_TIME - start), 0., 1.)


# Used by the editor shortcut. Enter the scheduled event directly instead of
# simulating several minutes of damage, movement and pickups in one frame.
func debug_next_stage() -> void:
	if over:
		return
	_clear_field(false)
	_hazards.clear()
	_shots.clear()
	_enemy_shots.clear()
	if boss:
		var defeated := boss
		defeated.hp = 0
		_retire(defeated)
		_resume_waves()
		# Play the defeat effect without granting score, kills or gems.
		event.emit("boss_defeated", defeated.pos, 0)
		# The diagonal leaves room for both landing markers on portrait screens.
		var axis := frame.y.rotated(frame.z, .52)
		_spawn_patrol("spike", frame.z.rotated(axis, .76), 0., 0., 0)
		_spawn_patrol("elite", frame.z.rotated(axis, -.84), 0., 0., 0)
	else:
		var cycle := _cycle_index()
		if cycle_time() < RAIN_START and _rain_cycle != cycle:
			elapsed = _boss_time + cycle * CYCLE_TIME + RAIN_START
		else:
			elapsed = _boss_time + (cycle + 1) * CYCLE_TIME
		_schedule(0.)
	_recycle()


func _schedule(dt: float, move := Vector2.ZERO) -> void:
	if boss:
		return
	var t := cycle_time()
	var cycle := _cycle_index()
	if cycle > _boss_cycle and t <= dt + .000002:
		_boss_cycle = cycle
		_begin_boss()
		return
	if t >= RAIN_START and t < RAIN_START + RAIN_TIME:
		if _rain_cycle != cycle:
			_rain_cycle = cycle
			rain_active = true
			_next_rain = t
			event.emit("rain_start", frame.z, cycle+1)
		if rain_active:
			# Keep the last landing inside the shower. Never backfill missed
			# markers at the same spot or cancel an announced landing on a turn.
			if t >= _next_rain and t + RAIN_WARNING < RAIN_START + RAIN_TIME:
				_rain_meteor(move)
				_next_rain += RAIN_INTERVAL + _rng.randf_range(-.022,.022)
			return
	if rain_active:
		rain_active = false
		_next_drop = 0.
		_next_elite = t + 7.
		event.emit("rain_end", frame.z, cycle+1)
	_normal_wave(dt, t)


func _rain_meteor(move: Vector2) -> void:
	# Lock each marker to the sphere at the moment it appears. Some land
	# ahead of moving ships, close enough to pass just behind a full-speed dodge.
	var ahead := not move.is_zero_approx() and _rng.randf() < .30
	var pos := frame.z
	for attempt in 6:
		var bearing := _rng.randf_range(-PI, PI)
		var arc := lerpf(RAIN_NEAR, RAIN_FAR, pow(_rng.randf(), 1.5))
		if ahead and attempt < 3:
			bearing = move.angle() + _rng.randf_range(-.94,.94)
			arc = _rng.randf_range(.36, RAIN_FAR)
		var toward := frame.x*cos(bearing) - frame.y*sin(bearing)
		pos = (frame.z*cos(arc) + toward*sin(arc)).normalized()
		# Keep adjacent warning outlines readable even when hovering.
		var clear := true
		for other in bodies:
			if other.rain and other.warning > 0. and other.pos.dot(pos) > cos(.125):
				clear = false
				break
		if clear:
			break
	# The landing point follows the pilot's recent path, the rock does not.
	var tangent := frame.z.slide(pos).normalized().rotated(pos,_rng.randf_range(-PI,PI))
	var b := _add("shard",pos,tangent,_rng.randf_range(.24,.33))
	b.rain = true
	b.warning = RAIN_WARNING
	b.radius = RAIN_RADIUS


func _normal_wave(dt: float, t: float) -> void:
	_next_drop -= dt
	if _next_drop > 0:
		return
	var count := 0
	var existing_elite: Body
	var elites := 0
	for b in bodies:
		# Leftover shower debris must not block the return of ordinary waves.
		if not b.rain and b.kind in REWARDS:
			count += 1
			if b.kind == "elite":
				existing_elite = b
				elites += 1
	if count >= MAX_THREATS:
		_next_drop = .4
		return
	var pressure := t / CYCLE_TIME
	var acceleration := _speed_progress()
	var pair := t >= 16 and _drops % (3 if t > 85 else 5) == 0
	var elite_wave := t >= _next_elite and elites < 2
	if elite_wave:
		_elite_waves += 1
		pair = elites == 0 and _elite_waves % 3 == 0
		_next_elite = t + lerpf(18.0, 10.0, pressure)
	var angle := .68 if _drops == 0 else _rng.randf_range(-PI, PI)
	for i in mini(2 if pair else 1, MAX_THREATS - count):
		var toward := frame.x * cos(angle) + frame.y * sin(angle)
		var arc := 1.04 if elite_wave else _rng.randf_range(.82, 1.27)
		var pos := (frame.z * cos(arc) + toward * sin(arc)).normalized()
		if elite_wave and existing_elite and existing_elite.pos.dot(pos) > cos(.43):
			pos = (frame.z * cos(arc) - toward * sin(arc)).normalized()
		var kind := "rock"
		if elite_wave:
			kind = "elite"
		elif t >= 18 and (_drops % 4 == 0 or _rng.randf() < pressure * .23):
			kind = "spike"
		_spawn_patrol(kind, pos, pressure, acceleration, i)
		angle += .56 if elite_wave else _rng.randf_range(1.75, 3.94)
	_next_drop = _rng.randf_range(.87, 1.13) * lerpf(1.93, .58, sqrt(pressure))


func _spawn_patrol(kind: String, pos: Vector3, pressure: float, acceleration: float, index: int) -> void:
	var aim := frame.z.slide(pos).normalized()
	var patrol_multiplier := 1.0 + MAX_PATROL_SPEED_BONUS * acceleration
	var cycle := _cycle_index()
	var b: Body
	if kind == "elite":
		b = _add(kind, pos, aim, .26 * patrol_multiplier)
		b.cooldown = .35
	elif kind == "spike":
		b = _add(kind, pos, aim, .34 * patrol_multiplier)
	else:
		if _drops > 0:
			aim = aim.rotated(pos, _rng.randf_range(-.62, .62))
		b = _add(kind, pos, aim, _rng.randf_range(.16, .235) + acceleration * .07)
		b.hp = _spawn_hp(5 + int(pressure * 13), cycle)
		b.glowing = _loot_rng.randf() < GLOW_CHANCE
	if kind == "elite" or kind == "spike":
		# After the shower, use the next cycle's opening HP until the next shower.
		var tier := cycle + int(cycle_time() >= RAIN_START + RAIN_TIME)
		b.hp = _spawn_hp(ELITE_HP if kind == "elite" else SPIKE_HP, tier)
		b.family = cycle % BOSS_NAMES.size()
		if b.family != ORIGINAL:
			# Separate the opening attacks of a paired elite wave.
			b.cooldown = .35 + index * 1.05 if kind == "elite" else .32
	b.warning = WARNING_TIME
	event.emit("warning", pos, 0)
	_drops += 1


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
			if b.warning > .000001:
				continue
			b.warning = 0.
			event.emit("boss_ready" if b == boss else "impact", b.pos, int(b.rain))
		match b.kind:
			"bullet", "enemy_bullet":
				_advance_shot(b, dt)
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
				if b.family == ORIGINAL:
					_advance_elite(b, dt)
				else:
					_advance_variant(b, dt)
				if partner and b.pos.dot(partner.pos) > cos(.27):
					# Keep the two bodies apart without moving a telegraphed firing point.
					if b.windup <= 0.0 and b.action != "ram":
						_separate(b, partner)
					elif partner.windup <= 0.0 and partner.action != "ram":
						_separate(partner, b)
				partner = b
				_hazards.append(b)
			"boss":
				if b.family == ORIGINAL:
					_advance_boss(b, dt)
				else:
					_advance_variant(b, dt)
				_hazards.append(b)
			"spike":
				if b.family == ORIGINAL:
					if absf(frame.z.dot(b.pos)) < .999999:
						b.dir = frame.z.slide(b.pos).normalized()
					b.travel(b.speed * dt)
				else:
					_advance_variant(b, dt)
				_hazards.append(b)
			_:
				if b.age > 24 and b.pos.dot(frame.z) < 0:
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


func _begin_boss() -> void:
	rain_active = false
	_elite_waves = 0
	_drops = 0
	_boss_volley = 0
	_passing_boss = false
	# Each boss uses the HP multiplier of the cycle it closes.
	boss_max_hp = _spawn_hp(BOSS_HP, _boss_cycle - 1)
	var toward := (-frame.x + frame.y*.43).normalized()
	var pos := (frame.z*cos(.76) + toward*sin(.76)).normalized()
	boss = _add("boss", pos, frame.z.slide(pos).normalized(), .32)
	boss.family = posmod(_boss_cycle - 1, BOSS_NAMES.size())
	boss_name = BOSS_NAMES[boss.family]
	_half_damage = 0
	boss.hp = boss_max_hp
	boss.warning = BOSS_INTRO
	boss.cooldown = .54
	event.emit("boss_in", pos, _boss_cycle)


func _advance_boss(b: Body, dt: float) -> void:
	# Hold still once the emitters light up. Alternate a targeted spoke with
	# a gap facing the pilot so that successive rings interleave.
	if b.windup > 0.:
		b.windup = maxf(0., b.windup - dt)
		if b.windup < .000001:
			b.windup = 0.
			b.cooldown = BOSS_PERIOD - BOSS_WINDUP
			_fire_ring(b, BOSS_COUNT, BOSS_SHOT_SPEED)
			_boss_volley += 1
		return
	var dot := b.pos.dot(frame.z)
	var target := frame.z.slide(b.pos)
	if target.length_squared() > .000001:
		b.dir = target.normalized()
	b.cooldown = maxf(0., b.cooldown - dt)
	if b.cooldown <= .000001 and dot >= cos(1.29) and dot < cos(.39):
		b.windup = BOSS_WINDUP
		b.dir = b.dir.rotated(b.pos, PI * (_boss_volley % 2) / BOSS_COUNT)
	elif dot < cos(1.03):
		b.travel(b.speed * dt)
	elif dot > cos(.58):
		b.travel(-b.speed * dt)
	else:
		# Slowly drift sideways along the shell between volleys.
		b.dir = b.dir.rotated(b.pos, PI*.5)
		b.travel(.115 * dt)


func _fire_ring(b: Body, count: int, speed: float) -> void:
	for i in count:
		var dir := b.dir.rotated(b.pos, TAU * i / count)
		var shot := _add("enemy_bullet", b.pos, dir, speed)
		if b == boss:
			shot.radius = .024
		_enemy_shots.append(shot)
	event.emit("barrage", b.pos, count)


func _advance_elite(b: Body, dt: float) -> void:
	# Once the windup starts, both position and firing direction lock in.
	if b.windup > 0.0:
		b.windup = maxf(0.0, b.windup - dt)
		if b.windup <= .000001:
			b.windup = 0.0
			b.cooldown = BARRAGE_COOLDOWN
			_fire_ring(b, BARRAGE_COUNT, ENEMY_BULLET_SPEED)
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


# New patrols share loot, collision, spawn limits and auto-aim with the original
# ranks. Only their attack schedules and projectile paths differ.
func _face_pilot(b: Body) -> void:
	var toward := frame.z.slide(b.pos)
	if toward.length_squared() > .000001:
		b.dir = toward.normalized()
	elif b.dir.is_zero_approx():
		b.dir = frame.x.slide(b.pos).normalized()


func _arm(b: Body, action: String, seconds: float) -> void:
	b.action = action
	b.windup = seconds
	b.windup_total = seconds
	if b.kind != "spike":
		event.emit("charge", b.pos, 0)


func _advance_variant(b: Body, dt: float) -> void:
	b.ram_lockout = maxf(0., b.ram_lockout - dt)
	if b.windup > 0.:
		b.windup = maxf(0., b.windup - dt)
		if b.windup <= .000001:
			b.windup = 0.
			_release_attack(b)
		return
	if b.action == "ram":
		_advance_ram(b, dt)
		return
	b.cooldown = maxf(0., b.cooldown - dt)
	if b.action == "exposed" or b.action == "rest":
		if b.cooldown > .000001:
			return
		b.action = ""
	_face_pilot(b)
	var distance := b.pos.angle_to(frame.z)
	var elite := b.kind == "elite"
	var close_ram := elite and b.family == BEETLE and b.ram_lockout <= 0. and distance <= RAM_TRIGGER
	var double_ram := b == boss and b.family == BEETLE and b.sequence == MAGMA_COUNT and b.cooldown <= .000001
	if close_ram or double_ram:
		b.ram_left = BOSS_RAM_ARC if double_ram else ELITE_RAM_ARC
		_arm(b, "ram", .80 if double_ram else .72)
		return
	if b.cooldown <= .000001 and distance <= 1.3:
		if b.family == BEETLE:
			if b == boss:
				_arm(b, "magma", MAGMA_WINDUP)
			elif elite:
				_arm(b, "weave", .65)
			else:
				_arm(b, "ember", .42)
		elif b == boss:
			if b.sequence == SPIRAL_WAVES:
				_tidal_rings(b)
			else:
				_arm(b, "spiral", .72)
		elif elite:
			_mark(b, frame.z, .16, 1.1)
			_arm(b, "lantern", .65)
		else:
			_mark(b, frame.z, .13, 1.2)
			_arm(b, "bubble", 1.2)
		return
	# Ranged units prefer a stand-off distance. The beetle minion never rams.
	var far := .94 if b == boss else .83
	if distance > far:
		b.travel(b.speed * dt)
	elif distance < .53:
		b.travel(-b.speed * dt)
	elif b == boss:
		b.dir = b.pos.cross(b.dir).normalized()
		b.travel(.115 * dt)


func _release_attack(b: Body) -> void:
	match b.action:
		"ember":
			_emit_round(b, b.dir, "ember", .9, EMBER_RANGE, .022)
			event.emit("barrage", b.pos, 1)
			b.cooldown = 2.45
		"weave":
			for side in [-1., 1.]:
				var round_body := _emit_round(b, b.dir, "weave", .88, PI, .024)
				round_body.path_origin = b.pos
				round_body.path_dir = b.dir
				round_body.weave_side = side
				round_body.pos = _weave_point(round_body)
				round_body.previous = round_body.pos
			event.emit("barrage", b.pos, 2)
			b.cooldown = 1.92
		"magma":
			_emit_round(b, b.dir, "magma", .69, INF, .054)
			event.emit("barrage", b.pos, 4)
			b.sequence += 1
			b.cooldown = MAGMA_COOLDOWN
		"ram":
			event.emit("ram", b.pos, int(b == boss))
			return
		"spiral":
			for i in 3:
				var tangent := b.dir.rotated(b.pos, TAU * i / 3.)
				_emit_round(b, tangent, "spiral", .94, PI, .025)
			event.emit("barrage", b.pos, 3)
			b.sequence += 1
			if b.sequence < SPIRAL_WAVES:
				# Keep a fixed rotation axis for the entire series, even when
				# the pilot crosses behind the queen.
				b.dir = b.dir.rotated(b.pos, SPIRAL_STEP).normalized()
				b.windup = SPIRAL_INTERVAL
				b.windup_total = SPIRAL_INTERVAL
				return
			b.cooldown = 1.18
		"lantern":
			# The second lamp samples a new position. Neither mark follows.
			_mark(b, frame.z, .16, 1.1)
			b.cooldown = 2.65
		"bubble":
			b.cooldown = 2.25
		"tide":
			b.sequence = 0
			b.cooldown = 1.16
	b.action = ""


func _advance_ram(b: Body, dt: float) -> void:
	var speed := BOSS_RAM_ARC / BOSS_RAM_TIME if b == boss else ELITE_RAM_ARC / ELITE_RAM_TIME
	var arc := minf(b.ram_left, speed * dt)
	b.travel(arc)
	b.ram_left = maxf(0., b.ram_left - arc)
	if b.ram_left > .000001:
		return
	b.ram_left = 0.
	if b != boss:
		b.action = "rest"
		b.cooldown = .76
		b.ram_lockout = 3.4
	elif b.sequence == MAGMA_COUNT:
		# Turn at the first impact point. Lock the new tangent before telegraphing.
		b.sequence += 1
		_face_pilot(b)
		b.ram_left = BOSS_RAM_ARC
		_arm(b, "ram", .60)
	else:
		b.sequence = 0
		b.action = "exposed"
		b.cooldown = 1.5
		event.emit("exposed", b.pos, 0)


func _emit_round(source: Body, direction: Vector3, style: String, speed: float, limit: float, radius: float) -> Body:
	var shot := _add("enemy_bullet", source.pos, direction, speed)
	shot.shot = style
	shot.family = source.family
	shot.travel_limit = limit
	shot.radius = radius
	_enemy_shots.append(shot)
	return shot


func _weave_point(b: Body) -> Vector3:
	# Opposite signed latitude around one great circle. Five crossings over
	# half a revolution, with each orb ending at its own antipode.
	var center := b.path_origin * cos(b.distance) + b.path_dir * sin(b.distance)
	var latitude := b.weave_side * .103 * cos(5. * b.distance)
	return (center * cos(latitude) + b.path_origin.cross(b.path_dir) * sin(latitude)).normalized()


func _advance_shot(b: Body, dt: float) -> void:
	var arc := minf(b.speed * dt, b.travel_limit - b.distance)
	b.distance += arc
	if b.shot == "weave":
		b.pos = _weave_point(b)
		b.dir = (b.pos - b.previous).slide(b.pos).normalized()
		return
	if b.shot == "magma":
		if b.age <= MAGMA_LIFE - MAGMA_FLASH:
			var toward := frame.z.slide(b.pos)
			if toward.length_squared() > .000001:
				var turn := b.dir.signed_angle_to(toward.normalized(), b.pos)
				b.dir = b.dir.rotated(b.pos, clampf(turn, -MAGMA_TURN * dt, MAGMA_TURN * dt))
		else:
			# Slow down in the final flash so the blast circle is legible.
			arc *= .28
	b.travel(arc)


func _mark(owner: Body, center: Vector3, radius: float, delay: float, layer := -1) -> void:
	var bubble := Bubble.new()
	bubble.pos = center
	bubble.owner_uid = owner.uid
	bubble.radius = radius
	bubble.tide_layer = layer
	if layer >= 0:
		bubble.inner_radius = TIDE_EDGES[layer + 1]
	bubble.total = delay
	bubble.left = delay
	bubbles.append(bubble)


func _tidal_rings(b: Body) -> void:
	# Lock the center and tempo once. Moving or crossing half HP during the
	# cast must not shift any of the marked bands.
	var center := frame.z
	var interval := TIDE_FAST_INTERVAL if b.hp * 2 <= boss_max_hp else TIDE_INTERVAL
	var layers := TIDE_EDGES.size() - 1
	for i in layers:
		_mark(b, center, TIDE_EDGES[i], TIDE_FIRST + i * interval, i)
	_arm(b, "tide", TIDE_FIRST + (layers - 1) * interval)


func _resolve_bubbles(previous: Vector3, dashing: bool) -> void:
	var hit := false
	for i in range(bubbles.size() - 1, -1, -1):
		var bubble := bubbles[i]
		# A dash can extinguish a central pearl, but cannot erase a whole annulus.
		if dashing and bubble.inner_radius == 0. and minf(previous.angle_to(bubble.pos), frame.z.angle_to(bubble.pos)) <= PLAYER_RADIUS + .03:
			bubbles.remove_at(i)
			continue
		if bubble.left > .000001:
			continue
		bubbles.remove_at(i)
		if bubble.tide_layer >= 0:
			event.emit("tide_pop", bubble.pos, bubble.tide_layer)
		else:
			event.emit("bubble_pop", bubble.pos, roundi(bubble.radius * 1000.))
		var distance := frame.z.angle_to(bubble.pos)
		if distance + PLAYER_RADIUS >= bubble.inner_radius and distance - PLAYER_RADIUS <= bubble.radius:
			hit = true
	# Overlapping bubbles in one wave cost at most one shield or life.
	if hit and not dashing and invulnerable <= 0.:
		_take_hit()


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
			var damage_dealt := bullet.hp
			if b == boss and b.action == "exposed":
				# Carry a half point across odd-damage pellets.
				_half_damage += damage_dealt
				damage_dealt += _half_damage >> 1
				_half_damage &= 1
			b.hp -= damage_dealt
			if b.hp <= 0:
				_break(b, true)
			else:
				b.flash = 1.0
				event.emit("hit", bullet.pos if b == boss else b.pos, 0)
			spent = true
			break
		if spent or bullet.distance >= SHOT_RANGE - .000001:
			_retire(bullet)
	for bullet in _enemy_shots:
		var contact := _touches(previous, frame.z, PLAYER_RADIUS, bullet)
		if contact and dashing:
			# A dash extinguishes even a fireball on its final tick.
			_retire(bullet)
			continue
		var burst := bullet.shot == "magma" and (contact or bullet.age >= MAGMA_LIFE - .000001)
		if burst:
			event.emit("magma_pop", bullet.pos, roundi(MAGMA_BLAST * 1000.))
			contact = contact or frame.z.dot(bullet.pos) >= cos(PLAYER_RADIUS + MAGMA_BLAST)
		if contact or burst or bullet.distance >= bullet.travel_limit - .000001:
			_retire(bullet)
		if contact and not dashing and invulnerable <= 0.:
			_take_hit()
			return
	for b in _hazards:
		if b.hp <= 0:
			continue
		if not _touches(previous, frame.z, PLAYER_RADIUS, b):
			if b == boss:
				_passing_boss = false
			continue
		if b == boss:
			# A dash ending inside the hull must allow a safe exit.
			if dashing or invulnerable > 0. or b.age < BOSS_INTRO + .4:
				_passing_boss = true
			if not _passing_boss:
				_passing_boss = true
				_take_hit()
				break
			# A dash can still hit an enemy sharing the boss's position.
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
	if b.family == TIDE:
		for i in range(bubbles.size() - 1, -1, -1):
			if bubbles[i].owner_uid == b.uid:
				bubbles.remove_at(i)
	b.hp = 0
	_retire(b)
	kills += 1
	if b == boss:
		_finish_boss(b)
		return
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
			var shard := _add("shard", b.pos, dir, _rng.randf_range(.23, .33) + _speed_progress() * .085)
			shard.hp = 1 + mini(int(cycle_time() / 55.0), 4)
			shard.travel(.063)
		else:
			var gem := _add("gem", b.pos, dir, _rng.randf_range(.22, .46))
			gem.travel(.03)


func _resume_waves() -> void:
	# All time beyond the completed waves belongs to boss fights, including
	# the introduction. Start the next full cycle at this exact defeat time.
	_boss_time = elapsed - _boss_cycle * CYCLE_TIME
	boss = null
	boss_max_hp = 0
	_passing_boss = false
	_next_drop = 2.5
	_next_elite = ELITE_START


func _finish_boss(b: Body) -> void:
	# This can run inside the pellet hit loop. Only remove hostile shots,
	# and invalidate the pending collision list before it can deal damage.
	_resume_waves()
	bubbles.clear()
	_enemy_shots.clear()
	for i in range(bodies.size()-1,-1,-1):
		if bodies[i].kind == "enemy_bullet":
			_retire(bodies[i])
	score += BOSS_REWARD
	for i in 24:
		var dir := b.dir.rotated(b.pos, TAU * i / 24.)
		var gem := _add("gem", b.pos, dir, _rng.randf_range(.36,.74))
		gem.travel(.045)
	event.emit("boss_defeated", b.pos, BOSS_REWARD)


func _clear_field(bomb: bool) -> void:
	for i in range(bubbles.size() - 1, -1, -1):
		if not bomb or frame.z.dot(bubbles[i].pos) >= cos(BOMB_RADIUS) - .000001:
			bubbles.remove_at(i)
	for i in range(bodies.size() - 1, -1, -1):
		var b := bodies[i]
		if b.kind == "gem" or b.kind == "drop" or b == boss:
			continue
		if bomb and (b.kind == "bullet" or frame.z.dot(b.pos) < cos(BOMB_RADIUS) - .000001):
			continue
		if bomb and b.kind in REWARDS and b.warning <= 0.0:
			_break(b, false)
		else:
			_retire(b)
	_next_drop = 1.05
	# A real or shield-triggered nuke damages the boss at most once.
	if bomb and boss and boss.warning <= 0. and frame.z.dot(boss.pos) >= cos(BOMB_RADIUS) - .000001:
		boss.hp -= roundi(boss_max_hp * .10)
		boss.flash = 1.
		if boss.hp <= 0:
			_break(boss, false)
