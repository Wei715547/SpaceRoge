extends "res://ui/hud.gd"
## WeChat only. The friend canvas is positioned in the same 592 x 800 area
## as the global scores. No friend data or image bytes cross into Godot.

const HEIGHT := 1152.
const PAGE := 8
const TABS := ["week", "all", "friends"]
const LABELS := ["全服周榜", "历史总榜", "好友榜"]
const MEDALS := [SUN, ICE, Color("ffac77")]
const SUITS := [MINT, SUN, SKY, PINK, Color("ce9dff"), Color("ffa668")]
var bridge
var period := "week"
var rows: Array = []
var me: Dictionary = {}
var page := 0
var state := ""
var _status := ""
var _poll := 0.


func fit_to(hud: Control) -> void:
	size = hud.size
	position = hud.position
	if visible and period == "friends":
		_position_canvas()


func _position_canvas() -> void:
	if not bridge:
		return
	var view := get_viewport_rect().size
	var origin := position + Vector2(64, _top() + 208)
	bridge.position(origin.x/view.x, origin.y/view.y, 592./view.x, 800./view.y)


func finish(score: int, kills: int, seconds: float, practice: bool) -> void:
	_status = ""
	if practice:
		_status = "测试局不参与排名"
	elif score > 0:
		if bridge:
			bridge.submit(score, kills, seconds)
			_status = "pending"
		else:
			_status = "本局未能上传，最高分已保存在本机"


func status_text() -> String:
	if _status == "pending" or _status == "friend_error":
		match bridge.submission():
			"done": _status = "全服成绩已提交"
			"failed": _status = "本局未能上传，最高分已保存在本机"
			"friend_error":
				_status = "friend_error"
				return "全服成绩已提交，查看历史总榜可重试好友同步"
			_: return "正在同步成绩…"
	return _status


func open() -> void:
	show()
	_request("week")


func dismiss() -> void:
	if bridge:
		bridge.close()
	hide()
	enter()


func _request(tab: String) -> void:
	enter()
	period = "friends" if tab == "settings" else tab
	page = 0
	rows = []
	me = {}
	state = "loading" if bridge else "UNAVAILABLE"
	_poll = 0.
	if bridge:
		bridge.load(tab)
		if period == "friends":
			_position_canvas()


func advance(dt: float) -> void:
	super.advance(dt)
	if state != "loading":
		return
	_poll -= dt
	if _poll > 0.:
		return
	_poll = .1
	var response: String = bridge.take()
	if response.is_empty():
		return
	var data = JSON.parse_string(response)
	state = "UNAVAILABLE"
	if not data is Dictionary:
		return
	if not data.get("ok", false):
		state = data.get("error", "UNAVAILABLE")
	elif period == "friends":
		state = "ready"
	elif data.get("rows") is Array and data.get("me") is Dictionary:
		rows = data.rows
		me = data.me
		state = "ready"


func action(id: String) -> void:
	if id in TABS:
		if id != period:
			_request(id)
	elif id == "refresh" and state != "loading":
		_request(period)
	elif id == "settings" and state == "DENIED":
		_request("settings")
	elif id in ["prev","next"] and state == "ready":
		if period == "friends":
			bridge.turn(id == "next")
		else:
			page = clampi(page + (1 if id == "next" else -1), 0, _pages()-1)


func _pages() -> int:
	return maxi(1, ceili(float(rows.size()) / PAGE))


func _top() -> float:
	return roundf((size.y - HEIGHT)*.5)


func _draw() -> void:
	_buttons.clear()
	var y := _top()
	var panel := Rect2(40,y,640,HEIGHT)
	draw_rect(Rect2(-position.x,0,get_viewport_rect().size.x,size.y), Color("060c2999"))
	box(panel.grow(7.),INK,46)
	box(Rect2(40,y+10,640,HEIGHT),Color("263363"),38)
	box(panel,PANEL,38,BORD,3)
	_round_button(Vector2(615,y+62),"back","close",33.)
	_round_button(Vector2(105,y+62),"refresh","",33.)
	var p := Vector2(105,y+62)
	draw_arc(p,15.,-.6,4.4,30,ICE,4.,true)
	poly(p+Vector2(-3,-15),8.,[-.5,-.84,.98,.1,-.73,.98],ICE)
	for side in [-1,1]:
		sparkle(Vector2(360+side*146,y+62),11.,SUN)
	txt(Vector2(360,y+62),"星际排行榜",43,MILK,.5,6)
	for i in 3:
		var r := Rect2(64.+i*200.,y+120,192,66)
		var active: bool = TABS[i] == period
		_buttons[TABS[i]] = r
		box(r,SUN if active else BLUE,22, Color("fff6bd") if active else BORD,2)
		txt(r.get_center(),LABELS[i],27,INK if active else ICE)
	if state != "ready":
		_message_view(y+581.)
		return
	if period != "friends":
		_global_rows(y+208.)
	if page > 0 or period == "friends":
		_button(Rect2(69,y+1040,164,68),"prev","上一页","",false,26)
	if page+1 < _pages() or period == "friends":
		_button(Rect2(487,y+1040,164,68),"next","下一页","",false,26)
	var tip := "每周一零点更新" if period == "week" else "历史最高分"
	txt(Vector2(360,y+1077),tip,22,SOFT)


func _message_view(y: float) -> void:
	var message := "暂时无法连接排行榜"
	match state:
		"loading": message = "正在加载排名…"
		"DENIED": message = "允许好友互动后可查看好友榜"
		"UPGRADE": message = "请更新微信后查看好友榜"
	medal(Vector2(360,y-80.),40.)
	txt(Vector2(360,y+2.),message,29,ICE)
	if state == "DENIED":
		_button(Rect2(230,y+74,260,76),"settings","打开设置","",true,29)
	elif state != "loading" and state != "UPGRADE":
		_button(Rect2(230,y+74,260,76),"refresh","重新加载","",true,29)


func _global_rows(y: float) -> void:
	if rows.is_empty():
		medal(Vector2(360,y+258.),43.)
		txt(Vector2(360,y+350.),"还没有人上榜",32)
		txt(Vector2(360,y+404.),"完成一局，拿下第一名！",25,SOFT)
	else:
		for i in mini(PAGE, rows.size()-page*PAGE):
			var at := y + 42 + 84*i
			if i%2 == 0:
				box(Rect2(64,at-39,592,78),Color("213363"),19)
			_row(at,rows[page*PAGE+i],false)
		txt(Vector2(360,y+690),"第 %d / %d 页" % [page+1,_pages()],22,SOFT)
	box(Rect2(64,y+710,592,86),Color("134960"),22,MINT,2)
	_row(y+753.,me,true)


func _row(y: float, row: Dictionary, personal: bool) -> void:
	var rank := int(row.rank)
	var accent := MINT if personal else MILK
	if rank == 0:
		txt(Vector2(111,y),"未上榜",20,SOFT)
	elif rank <= 3:
		_trophy(Vector2(108,y),rank)
	else:
		txt(Vector2(108,y),str(rank),26 if rank < 1000 else 18,accent,.5,0,counter)
	_helmet(Vector2(173,y),int(row.avatar))
	var name_text: String = row.name
	if personal:
		txt(Vector2(218,y-16),"我的排名",20,MINT,0.)
		txt(Vector2(218,y+15),name_text,22,MILK,0.)
	else:
		txt(Vector2(218,y),name_text,25,accent,0.)
	var value := str(int(row.score))
	var points := 31 if value.length() < 9 else 25
	txt(Vector2(627,y),value,points,MINT if personal else SUN,1.,0,counter)


func _trophy(p: Vector2, rank: int) -> void:
	var gold: Color = MEDALS[rank-1]
	for side in [-1,1]:
		disc(p+Vector2(16*side,-5),10.,INK,gold,3.)
	box(Rect2(p+Vector2(-4,6),Vector2(8,17)),gold,2)
	box(Rect2(p+Vector2(-14,19),Vector2(28,6)),gold,3)
	poly(p,22.,[-.88,-.78,.88,-.78,.70,.23,.4,.52,0,.63,-.4,.52,-.70,.23],gold)
	box(Rect2(p+Vector2(-21,-20),Vector2(42,5)),gold.lightened(.4),2)
	txt(p+Vector2(0,-3),str(rank),23,INK,.5,0,counter)
	if rank == 1:
		sparkle(p+Vector2(22,-19),8.,MILK)


func _helmet(p: Vector2, avatar: int) -> void:
	var tint: Color = SUITS[avatar % SUITS.size()]
	disc(p,26.,INK,tint,2.)
	disc(p+Vector2(0,-1),20.,tint)
	for side in [-1,1]:
		box(Rect2(p+Vector2(19*side-4,-5),Vector2(8,13)),MILK,3)
	box(Rect2(p+Vector2(-17,-10),Vector2(34,21)),Color("102458"),10)
	box(Rect2(p+Vector2(-11,-6),Vector2(13,4)),ICE,2)
	ln(p+Vector2(-5,15),p+Vector2(5,15),INK,3.)
