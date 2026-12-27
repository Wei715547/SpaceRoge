extends RefCounted
## One owner at a time. Other fingers can operate the skills while steering.
const NONE := -2
const MOUSE := -1
const REACH := 74.
const DEAD_ZONE := 12.
var owner := NONE
var base := Vector2.ZERO
var value := Vector2.ZERO
var rest := Vector2.ZERO


func layout(height: float) -> void:
	rest = Vector2(157.,height-180.)
	reset()


func reset() -> void:
	owner = NONE
	base = rest
	value = Vector2.ZERO


func press(id: int, p: Vector2) -> void:
	if owner != NONE or p.x > 350. or p.y < rest.y-155.:
		return
	owner = id
	# Let a thumb start a little outside the pad on taller phones.
	if p.distance_to(rest) > 120.:
		base = p.clamp(Vector2(106.,rest.y-43.),Vector2(230.,rest.y+42.))
	drag(id,p)


func drag(id: int, p: Vector2) -> void:
	if id != owner:
		return
	var delta := p-base
	var strength := clampf((delta.length()-DEAD_ZONE)/(REACH-DEAD_ZONE),0.,1.)
	value = delta.normalized()*strength


func release(id: int) -> void:
	if id == owner:
		reset()
