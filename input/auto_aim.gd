extends RefCounted
## Aim in the pilot's tangent plane so the same shot works across either pole.
const Sim := preload("res://game/simulation.gd")
const CLOSE := .22
const LOCK_MARGIN := .09

var _locked: Sim.Body
var _uid := -1
var target: Sim.Body:
	get:
		# A hit may retire a body between the physics step and the HUD draw.
		if _locked and _locked.uid == _uid and _locked.slot >= 0 and _locked.hp > 0:
			return _locked
		return null


func reset() -> void:
	_locked = null
	_uid = -1


func update(run: Sim, dt: float) -> Vector2:
	if run.over or run.dash_left > 0.:
		reset()
		return Vector2.ZERO
	var pilot := run.frame.z
	var forward := run.frame.x * run.heading.x - run.frame.y * run.heading.y
	var best: Sim.Body
	var best_cost := INF
	var distance := 0.
	var muzzle := run.bullet_speed()
	for b in run.bodies:
		if b.warning > 0. or b.hp <= 0 or (b.kind != "boss" and not Sim.REWARDS.has(b.kind)):
			continue
		var facing := pilot.dot(b.pos)
		if facing < 0. or facing < cos(Sim.SHOT_RANGE):
			continue
		var arc := acos(clampf(facing, 0., 1.))
		var lateral := maxf(.001, sqrt(maxf(0., 1.-facing*facing)))
		var closing := pilot.dot(b.dir) * b.speed / lateral if b.windup <= 0. else 0.
		var gap := arc - b.radius - Sim.PLAYER_RADIUS
		if arc - closing * Sim.SHOT_RANGE / muzzle > Sim.SHOT_RANGE + b.radius:
			continue
		# Estimate clearance a fraction of a second ahead. Keep the current
		# lock across small changes in rank, except for immediate threats.
		var cost := gap - closing * .23
		if gap > CLOSE:
			cost -= .025 * forward.dot(b.pos) / lateral
			if b == _locked and b.uid == _uid:
				cost -= LOCK_MARGIN
		else:
			cost -= .16
			if b == _locked and b.uid == _uid:
				cost -= .015
		if cost < best_cost:
			best = b
			best_cost = cost
			distance = arc
	if not best:
		reset()
		return Vector2.ZERO
	_locked = best
	_uid = best.uid
	var hit := best.pos
	if best.kind == "rock" or best.kind == "shard":
		# Drifting rocks follow a great circle. Refine the flight time once.
		for i in 2:
			var lead := best.speed * distance / muzzle
			hit = best.pos * cos(lead) + best.dir * sin(lead)
			distance = pilot.angle_to(hit)
	elif best.windup <= 0. and dt > 0. and best.kind == "boss":
		# Only the boss strafes between volleys. Its firing direction can
		# differ from the actual displacement of its hull.
		hit += (best.pos - best.previous).limit_length(best.speed * dt) * (distance / (muzzle * dt))
	var aim := Vector2(hit.dot(run.frame.x), -hit.dot(run.frame.y))
	return run.heading if aim.is_zero_approx() else aim.normalized()
