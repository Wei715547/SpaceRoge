extends "res://ui/portrait_menus.gd"
## Touch controls and HUD use local points in a centered 720-unit column.

func _home() -> void:
	super._home()
	if game._can_resize():
		_rotation_button(Vector2(452,_tools_y()),35.,false)


func _notice() -> void:
	var y := size.y*.44-237. if game.screen == game.Screen.ACTIVE else size.y-90.
	var w := minf(680.,strong.get_string_size(_message,HORIZONTAL_ALIGNMENT_LEFT,-1,26).x+54.)
	box(Rect2(360.-w*.5,y-28.,w,56),Color("111634f5"),28,BORD,2)
	txt(Vector2(360,y),_message,26,MILK)


func _cockpit(run: Sim) -> void:
	var y := 87.+clampf((size.y-1280.)*.31,0.,88.)
	box(Rect2(32,y-28,115,56),Color("101740dc"),28,BORD,2)
	heart(Vector2(64,y),19.)
	txt(Vector2(111,y-2),str(run.lives),32,MILK,.5,0,counter)
	var gems := str(run.gems)
	var width := maxf(135.,counter.get_string_size(gems,HORIZONTAL_ALIGNMENT_LEFT,-1,30).x+80.)
	box(Rect2(158,y-28,width,56),Color("101740dc"),28,BORD,2)
	gem(Vector2(189,y),19.)
	txt(Vector2(218,y-2),gems,30,MILK,0.,0,counter)
	if run.shields > 0:
		reward_icon(Vector2(195.+width,y),"shield",20.)
		txt(Vector2(222.+width,y-1),str(run.shields),27,SKY,0.,4,counter)
	_round_button(Vector2(554,y),"shop","shop",38.)
	_round_button(Vector2(650,y),"pause","pause",38.)
	volley(Vector2(60,y+80),22.)
	txt(Vector2(95,y+80),"散弹 Lv.%d"%run.level,27,MILK,0.,4)
	txt(Vector2(360,y+78),_clock(run.elapsed),30,SKY,.5,5,counter)
	txt(Vector2(683,y+76),str(run.score),41,MILK,1.,5,counter)
	if run.over:
		return
	_lock(run)
	_status(run)
	_pad()
	_skills(run)


func _status(run: Sim) -> void:
	var y := size.y-340.
	if run.boss:
		draw_set_transform(Vector2(360.-640.*1.14,y-667.*1.14),0.,Vector2.ONE*1.14)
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
		txt(Vector2(360,y),"拖动摇杆移动，飞船自动开火",25,Color(ICE,minf(1.,5.-run.elapsed)),.5,5)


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
	var pressed: bool = pad.owner != pad.NONE
	disc(p,107.,Color("101c4d99"),Color("759af18c"),3.)
	arc(p,81.,1.,Color("79adff36"),2.)
	for i in 4:
		var d := Vector2.UP.rotated(i*PI*.5)
		var c := p+d*92.
		var color := MINT if d.dot(v) > .55 else Color("bad9ff9f")
		draw_polyline(PackedVector2Array([c-d.orthogonal()*9.-d*6.,c,c+d.orthogonal()*9.-d*6.]),color,4.,true)
	if v.length_squared() > .04:
		var a := v.angle()
		draw_arc(p,106.,a-.58,a+.58,30,MINT,6.,true)
	var knob: Vector2 = p+v*pad.REACH
	disc(knob+Vector2(0,5),45.,Color("0b143bcf"))
	disc(knob,44.,Color("276ba4") if pressed else Color("37508e"),MINT if pressed else Color("99c6ff"),3.)
	disc(knob,34.,Color("327fc2") if pressed else Color("4b67a9"))
	draw_arc(knob,36.,PI*1.1,PI*1.72,18,Color("ffffff65"),3.,true)


func _skills(run: Sim) -> void:
	var dash := Vector2(573,size.y-215.)
	var nuke := Vector2(402,size.y-139.)
	_buttons["dash"] = Rect2(dash-Vector2(89,89),Vector2(178,178))
	_buttons["nuke"] = Rect2(nuke-Vector2(72,72),Vector2(144,144))
	disc(dash+Vector2(0,5),83.,INK)
	disc(dash,82.,Color("102458eb"),INK,4.)
	arc(dash,78.,1.,Color("34497a"),7.)
	arc(dash,78.,run.charge,SKY,7.)
	if run.charge >= 1.:
		draw_arc(dash,73.,PI*1.1,PI*1.65,18,Color("c9fcffbf"),3.,true)
	bolt(dash+Vector2(0,-15),33.)
	var caption := "冲刺" if run.charge >= 1. else "%d%%"%floori(100.*run.charge)
	txt(dash+Vector2(0,36),caption,26,MILK,.5,3)
	var ready := run.bombs > 0
	disc(nuke+Vector2(0,5),65.,INK)
	disc(nuke,64.,Color("261e4bef"),INK,4.)
	arc(nuke,60.,1.,SUN if ready else BORD,5.)
	bomb(nuke+Vector2(0,-15),23.)
	txt(nuke+Vector2(0,25),"核弹×%d"%run.bombs,21,MILK if ready else SOFT,.5,3)
