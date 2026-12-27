extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var exporter = preload("res://addons/godot_mini_game/exporter.gd").new()
	exporter.log_callback = func(message: String) -> void:
		print(message)
	var err: int = exporter.import_template_zip(args[0])
	if err == OK:
		err = await exporter.export_mini_game("wechat", args[1], "portrait", "Portrait", args[2])
	if err == OK:
		var logo := Image.new()
		err = logo.load_svg_from_string(FileAccess.get_file_as_string("res://ui/logo.svg"), .5)
		if err == OK:
			err = logo.save_png(args[2].path_join("images/logo.png"))
		var sky := Image.create(4, 4, false, Image.FORMAT_RGB8)
		sky.fill(Color("0a1032"))
		if err == OK:
			err = sky.save_png(args[2].path_join("images/background.png"))
	if err != OK:
		push_error(error_string(err))
	quit(0 if err == OK else 1)
