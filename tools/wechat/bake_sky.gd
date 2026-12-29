extends SceneTree
## Re-bake with Godot 4.8 (graphics enabled) if the main menu sky changes.
## The WeChat loader runs before the engine or its asset subpackage is available.

func _initialize() -> void:
	_bake.call_deferred()

func _bake() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1080, 2376)
	viewport.own_world_3d = true
	var material := ShaderMaterial.new()
	material.shader = preload("res://planet/stardust.gdshader")
	material.set_shader_parameter("screen_span", Vector2(viewport.size) / 540.0)
	# No planet is drawn on the loading screen, so omit its atmospheric glow.
	material.set_shader_parameter("planet_r", -10.0)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = material
	env.sky.radiance_size = Sky.RADIANCE_SIZE_32
	var camera := Camera3D.new()
	camera.environment = env
	viewport.add_child(camera)
	root.add_child(viewport)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	var err := image.save_jpg("res://tools/wechat/stardust.jpg", 0.96)
	if err != OK:
		push_error(error_string(err))
	quit(0 if err == OK else 1)
