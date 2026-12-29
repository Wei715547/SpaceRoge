extends "res://ui/portrait_menus.gd"
## The HUD is centered in a 720-unit column. Steering spans the entire screen.

const SKILL_BOTTOM := 106.
const SKILL_HIT_RADIUS := 80.

var _capsule_bottom := 0.


func _ready() -> void:
	super._ready()
	if OS.has_feature("wechat"):
		resized.connect(_measure_capsule)
		_measure_capsule()


func _measure_capsule() -> void:
	# Both WeChat measurements use logical pixels. The portrait HUD spans
	# the full height of the viewport even on wide tablet screens.
	_capsule_bottom = 0.
	var bridge := JavaScriptBridge.get_interface("godotMiniGameBridgeV1")
	if not bridge:
		return
	var menu = JSON.parse_string(bridge.getMenuButtonRect())
	var info = JSON.parse_string(bridge.getWindowInfo())
	if menu is Dictionary and info is Dictionary:
		var height := float(info.get("windowHeight", 0.))
		var bottom := float(menu.get("bottom", 0.))
		if height > 0. and bottom > 0. and bottom < height * .25:
			_capsule_bottom = bottom * size.y / height


func hit(p: Vector2) -> String:
	var id := super.hit(p)
	if id == "dash" or id == "nuke":
		var rect: Rect2 = _buttons[id]
		if p.distance_to(rect.get_center()) > rect.size.x*.5:
			return ""
	return id


func _home() -> void:
	super._home()
	if game._can_resize():
		_rotation_button(Vector2(452,_tools_y()),35.,false)


func _notice() -> void:
	var y := size.y*.44-237. if game.screen == game.Screen.ACTIVE else size.y-90.
	var w := minf(680.,strong.get_string_size(_message,HORIZONTAL_ALIGNMENT_LEFT,-1,26).x+54.)
	box(Rect2(360.-w*.5,y-28.,w,56),Color("111634f5"),28,BORD,2)
	txt(Vector2(360,y),_message,26,MILK)


func _header_y() -> float:
	return maxf(71.+clampf(size.y-1280.,0.,320.)*.33, _capsule_bottom + 38. + 14.)


func _info_y() -> float:
	return _header_y()+clampf(62.+(size.y-1280.)*.08,62.,80.)


func can_steer(p: Vector2) -> bool:
	# Only the initial press is restricted. Reserve the whole skill row, including gaps.
	var top := _info_y()+48.
	var bottom := size.y-SKILL_BOTTOM-SKILL_HIT_RADIUS-24.
	return p.y >= top and p.y < bottom and p.x >= -position.x and p.x < size.x+position.x


func _fit_counter(value: String, px: int, available: float) -> int:
	var width := counter.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	return px if width <= available else maxi(1,floori(px*available/width))


func _cockpit(run: Sim) -> void:
	var extra := clampf(size.y-1280.,0.,320.)
	var y := _header_y()
	var info_y := _info_y()
	if not run.over and game.stick.owner != game.stick.NONE:
		_pad()
	box(Rect2(32,y-28,115,56),Color("101740dc"),28,BORD,2)
	heart(Vector2(64,y),19.)
	txt(Vector2(111,y-2),str(run.lives),32,MILK,.5,0,counter)
	var testing: bool = game.test_buttons_enabled()
	var gems := str(run.gems)
	var gem_px := _fit_counter(gems,30,80.) if testing else 30
	var width := maxf(135.,counter.get_string_size(gems,HORIZONTAL_ALIGNMENT_LEFT,-1,gem_px).x+80.)
	box(Rect2(158,y-28,width,56),Color("101740dc"),28,BORD,2)
	gem(Vector2(189,y),19.)
	txt(Vector2(218,y-2),gems,gem_px,MILK,0.,0,counter)
	if testing:
		_round_button(Vector2(362,y),"test_gems","test_gems",38.)
		_round_button(Vector2(458,y),"test_stage","test_stage",38.)
	var score_px := 41
	if run.shields > 0:
		var shield := Vector2(195.+width,y)
		if testing:
			# Move the shield count next to the clock to keep touch targets fixed.
			shield = Vector2(446,info_y)
			score_px = _fit_counter(str(run.score),41,160.)
		reward_icon(shield,"shield",20.)
		txt(shield+Vector2(27,-1),str(run.shields),27,SKY,0.,4,counter)
	_round_button(Vector2(554,y),"shop","shop",38.)
	_round_button(Vector2(650,y),"pause","pause",38.)
	volley(Vector2(60,info_y),22.)
	txt(Vector2(95,info_y),"散弹 Lv.%d"%run.level,27,MILK,0.,4)
	txt(Vector2(360,info_y-2),_clock(run.elapsed),30,SKY,.5,5,counter)
	txt(Vector2(683,info_y-4),str(run.score),score_px,MILK,1.,5,counter)
	if run.over:
		return
	_lock(run)
	_status(run,info_y+minf(76.,61.+extra*.05))
	_skills(run)


func _status(run: Sim, y: float) -> void:
	if run.boss:
		draw_set_transform(Vector2(360.-640.,y-667.))
		_draw_boss_meter(run)
		draw_set_transform(Vector2.ZERO)
		return
	var t := run.cycle_time()
	var rain := t < Sim.RAIN_START + Sim.RAIN_TIME
	var left := (Sim.RAIN_START if rain else Sim.CYCLE_TIME)-t
	if run.rain_active:
		left += Sim.RAIN_TIME
	if (left > 0. and left <= 5.) or run.rain_active:
		var label := ("陨石雨" if run.rain_active else "陨石雨来袭") if rain else "首领来袭"
		var tint := SUN if rain else PINK
		box(Rect2(219,y-30.,282.,60.),Color("101538f4"),30,tint,2)
		if rain:
			for i in 3:
				var head := Vector2(255.+8.*(i-1),y+9.-7.*absf(i-1))
				ln(head,head+Vector2(9,-16),Color("ff8241"),5.)
				disc(head,5. if i == 1 else 3.5,SUN)
		else:
			_crown(Vector2(255,y),18.)
		txt(Vector2(289,y),label,25,MILK,0.)
		txt(Vector2(474,y),"%ds"%ceili(left),28,tint,1.,0,counter)
	elif run.elapsed < 5.:
		txt(Vector2(360,y),"按住战斗区拖动，飞船自动开火",25,Color(ICE,minf(1.,5.-run.elapsed)),.5,5)


func _lock(run: Sim) -> void:
	var b: Sim.Body = game.auto_aim.target
	if b == null or run.dash_left > 0.:
		return
	var n := run.frame.transposed()*b.pos
	var stage = game.stage
	var p: Vector2 = stage.cam.unproject_position(n*stage.R)-position
	var r: float = b.radius*stage.focal_px*stage.R/(stage.cam.position.z-n.z*stage.R)+7.
	var alpha := smoothstep(36.,95.,p.distance_to(Vector2(360,size.y*.44)))
	for i in 4:
		var a := PI*.5*i + .18*sin(run.elapsed*3.)
		draw_arc(p,r,a-.28,a+.28,12,Color(INK,alpha*.85),5.,true)
		draw_arc(p,r,a-.28,a+.28,12,Color(MINT,alpha),2.5,true)


func _pad() -> void:
	var pad = game.stick
	var p: Vector2 = pad.base
	var v: Vector2 = pad.value
	# Stroke the rims separately so their opacity doesn't stack under the entire fill.
	disc(p,pad.RADIUS,Color("101c4d42"))
	arc(p,pad.RADIUS,1.,Color("94c2ff75"),3.)
	arc(p,81.,1.,Color("9bc9ff2b"),2.)
	for i in 4:
		var d := Vector2.UP.rotated(i*PI*.5)
		var c := p+d*92.
		var color := Color(MINT,.85) if d.dot(v) > .55 else Color("bad9ff85")
		draw_polyline(PackedVector2Array([c-d.orthogonal()*9.-d*6.,c,c+d.orthogonal()*9.-d*6.]),color,4.,true)
	if v.length_squared() > .04:
		var a := v.angle()
		draw_arc(p,pad.RADIUS-1.,a-.58,a+.58,30,Color(MINT,.82),6.,true)
	var knob: Vector2 = p+v*pad.REACH
	disc(knob,44.,Color("327fc27a"))
	arc(knob,45.,1.,Color(MINT,.76),3.)
	draw_arc(knob,36.,PI*1.1,PI*1.72,18,Color("ffffff58"),3.,true)


func _skills(run: Sim) -> void:
	var row := Vector2(360.,size.y-SKILL_BOTTOM)
	var nuke := row+Vector2.LEFT*140.
	var dash := row+Vector2.RIGHT*140.
	var radius := Vector2.ONE*SKILL_HIT_RADIUS
	_buttons["nuke"] = Rect2(nuke-radius,radius*2.)
	_buttons["dash"] = Rect2(dash-radius,radius*2.)
	var ready := run.bombs > 0
	_skill_ring(nuke,Color("261e4bef"),SUN if ready else BORD,1.)
	bomb(nuke+Vector2(0,-16),26.)
	txt(nuke+Vector2(0,28),"核弹×%d"%run.bombs,22,MILK if ready else SOFT,.5,3)
	_skill_ring(dash,Color("102458eb"),SKY,run.charge)
	bolt(dash+Vector2(0,-16),27.)
	var caption := "冲刺" if run.charge >= 1. else "%d%%"%floori(100.*run.charge)
	txt(dash+Vector2(0,28),caption,24,MILK,.5,3)


func _skill_ring(p: Vector2, fill: Color, tint: Color, charge: float) -> void:
	disc(p+Vector2(0,5),71.,INK)
	disc(p,70.,fill,INK,4.)
	arc(p,66.,1.,Color("34497a"),6.)
	arc(p,66.,charge,tint,6.)
	if charge >= 1.:
		draw_arc(p,61.,PI*1.1,PI*1.65,18,Color("ffffff85"),2.5,true)
