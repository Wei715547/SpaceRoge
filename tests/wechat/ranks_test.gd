extends SceneTree
## Mock the platform boundary, not the menu or game controller. Optional
## -- --capture saves screenshots of the simulated board under build/.

const Game := preload("res://Portrait.tscn")
var game
var failed := 0
var checked := 0


class FakeBridge:
	var requests := []
	var uploads := []
	var response := ""
	var area := Rect2()
	var closed := false

	func load(tab: String) -> void:
		closed = false
		requests.append(tab)
		if tab == "friends":
			response = '{"error":"DENIED"}'
			return
		if tab == "settings":
			response = '{"ok":true}'
			return
		var data := []
		for i in 17:
			var call_sign: String = ["星辰","流星","银河","星火","航行者","领航员"][i%6]
			data.append({"rank":i+1,"name":call_sign+"%06X" % (1215659+i*317857),
					"avatar":i%6,"score":(17-i)*10280})
		response = JSON.stringify({"ok":true,"rows":data,"me":
				{"rank":112,"score":860,"avatar":3,"name":"星火09A5JK"}})

	func submit(score: int, kills: int, seconds: float) -> void:
		uploads.append([score,kills,seconds])

	func submission() -> String:
		return "done"

	func position(x: float, y: float, w: float, h: float) -> void:
		area = Rect2(x,y,w,h)

	func take() -> String:
		var value := response
		response = ""
		return value

	func close() -> void:
		closed = true


func _initialize() -> void:
	_flow.call_deferred()


func _check(ok: bool, label: String) -> void:
	checked += 1
	if not ok:
		failed += 1
		push_error(label)


func _frame(capture := "") -> void:
	game._process(.25)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if capture != "" and "--capture" in OS.get_cmdline_user_args():
			var path := ProjectSettings.globalize_path("res://build/" + capture + ".png")
			_check(root.get_texture().get_image().save_png(path) == OK, "Save " + path)


func _tap(id: String) -> void:
	var target = game.ranks if game.ranks.visible else game.hud
	if DisplayServer.get_name() == "headless":
		game.action(id)
	else:
		_check(target._buttons.has(id), "Missing button " + id)
		if not target._buttons.has(id):
			return
		game.pointer = target._buttons[id].get_center()
		_check(target.hit(game.pointer) == id, "Wrong hit area " + id)
		game._press(1)
		game.pointer = Vector2(-100,-100)
	await _frame()


func _flow() -> void:
	game = Game.instantiate()
	game.save_path = "user://rank-test-%d.cfg" % OS.get_process_id()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.set_process_input(false)
	var wx := FakeBridge.new()
	_check(game.ranks == null, "No rankings on a normal export")
	game._install_ranks(wx)
	game.best = 5000
	await _frame("rank-home")
	await _tap("ranks")
	var board = game.ranks
	_check(board.visible and not game.hud.visible and board.state == "ready", "Home to ranks")
	_check(board.me.rank == 112 and board._pages() == 3, "Unlisted personal rank")
	await _frame("rank-preview")
	await _tap("next")
	_check(board.page == 1 and wx.requests.size() == 1, "Page uses cached results")
	await _tap("prev")
	await _tap("all")
	_check(board.period == "all" and board.page == 0, "Switch to lifetime")
	board._request("all")
	wx.response = '{"ok":true,"rows":[],"me":{"rank":0,"score":0,"avatar":1,"name":"test"}}'
	await _frame()
	_check(board.state == "ready" and board.me.rank == 0 and game.best == 5000, "Off board retains the local record")
	await _tap("friends")
	_check(board.state == "DENIED" and Rect2(0,0,1,1).encloses(wx.area), "Friend canvas bounds")
	await _tap("settings")
	_check(board.state == "ready" and wx.requests.back() == "settings", "Permission retry")
	await _tap("week")
	board._request("week")
	wx.response = '{"error":"UNAVAILABLE"}'
	await _frame()
	_check(board.rows.is_empty() and board.state == "UNAVAILABLE", "Clear old scores on failure")
	await _tap("refresh")
	_check(board.state == "ready", "Retry after network error")
	await _tap("back")
	_check(wx.closed and game.hud.visible and game.screen == game.Screen.HOME, "Back to home")
	await _tap("start")
	await _tap("launch")
	game.run.score = 860
	game.run.kills = 9
	game.run.elapsed = 45.
	game._event("over",Vector3.ZERO,0)
	game._process(1.2)
	await _frame("rank-result")
	_check(wx.uploads == [[860,9,45.]] and game.best == 5000, "Report below lifetime record")
	await _tap("ranks")
	await _tap("back")
	_check(game.screen == game.Screen.RESULT, "Back to results")
	await _tap("start")
	await _tap("launch")
	game._run_test_action("test_stage")
	game.run.score = 6000
	game._event("over",Vector3.ZERO,0)
	_check(wx.uploads.size() == 1, "Skip practice runs")
	var path: String = game.save_path
	game.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("WeChat rankings: %d checks, %d failed" % [checked, failed])
	quit(1 if failed else 0)
