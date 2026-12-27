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


func layout(height: float) -> void:
	# Keep the pad between the orbit and the bottom row, within thumb reach on long phones.
	var bottom := clampf(height*.5-360.,280.,436.)
	base = Vector2(360.,height-bottom)
	reset()


func reset() -> void:
	owner = NONE
	value = Vector2.ZERO


func press(id: int, p: Vector2) -> void:
	# Allow a little slack on either side of the ring. Once captured, dragging is unrestricted.
	if owner != NONE or p.distance_to(base) > RADIUS+16.:
		return
	owner = id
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
