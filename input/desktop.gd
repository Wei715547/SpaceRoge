extends RefCounted

static func movement() -> Vector2:
	return Vector2(
		int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A)),
		int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W))).normalized()


static func aim(pointer: Vector2, center: Vector2) -> Vector2:
	var dir := pointer-center
	return dir if dir.length_squared() > 9. else Vector2.ZERO
