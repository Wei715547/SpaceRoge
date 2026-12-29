extends RefCounted
## One owner at a time. Other fingers can operate the skills while steering.
const NONE := -2
const MOUSE := -1
const REACH := 74.
const DEAD_ZONE := 12.
const RADIUS := 107.
var owner := NONE
var base := Vector2.ZERO
var value := Vector2.ZERO


func reset() -> void:
	owner = NONE
	base = Vector2.ZERO
	value = Vector2.ZERO


func press(id: int, p: Vector2) -> void:
	if owner != NONE:
		return
	owner = id
	base = p
	value = Vector2.ZERO


func drag(id: int, p: Vector2) -> void:
	if id != owner:
		return
	var delta := p-base
	var strength := clampf((delta.length()-DEAD_ZONE)/(REACH-DEAD_ZONE),0.,1.)
	value = delta.normalized()*strength


func release(id: int) -> void:
	if id == owner:
		reset()
