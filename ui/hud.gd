extends "res://ui/paint.gd"

const LOGO := preload("res://ui/logo.svg")
const Sim := preload("res://game/simulation.gd")
const SCREEN := Rect2(0,0,1280,720)
const CENTER := Vector2(640,360)
var game
var _buttons := {}
var _hover := ""
var _time := 0.
var _message := ""
var _left := 0.
var _picked := ""
var _pop := 0.
var _boss_bar_top := false

func advance(dt: float) -> void:
	_time += dt
	_left = maxf(0.,_left-dt)
	_pop = maxf(0.,_pop-dt)
	var target := hit(game.pointer)
	if _hover != target:
		_hover = target
		if _hover not in ["","music_volume","sfx_volume"] and game.screen != game.Screen.ACTIVE:
			game.sound.play("hover")
	queue_redraw()

func enter() -> void:
	_hover = ""
	_buttons.clear()
	_left = 0.
	_pop = 0.
	queue_redraw()

func notice(s: String, seconds := 1.1) -> void:
	_left = seconds
	_message = s

func purchased(id: String) -> void:
	_picked = id
	_pop = .28

func hit(p: Vector2) -> String:
	for id: String in _buttons:
		if _buttons[id].has_point(p):
			return id
	return ""

func _draw() -> void:
	if not game:
		return
	_buttons.clear()
	if game.audio_open:
		_audio_settings()
	else:
		_draw_screen()
	if _left > 0.:
		_notice()

func _draw_screen() -> void:
	match game.screen:
		game.Screen.HOME:
			_home()
		game.Screen.GUIDE:
			_manual()
		game.Screen.EQUIP, game.Screen.SHOP:
			_shop(game.run)
		game.Screen.ACTIVE, game.Screen.EXPLODING:
			_cockpit(game.run)
		game.Screen.PAUSE:
			_paused()
		game.Screen.RESULT:
			_results(game.run)

func _notice() -> void:
	var y := 602.0 if game.screen == game.Screen.ACTIVE else 670.
	if game.screen == game.Screen.ACTIVE and _boss_bar_top:
		y = 118.
	var width := FACE.get_string_size(_message,HORIZONTAL_ALIGNMENT_LEFT,-1,22).x+68.
	box(Rect2(640.-width/2.,y-20,width,42), Color("111634ef"),21,BORD,2)
	txt(Vector2(640,y),_message,21,MILK)

func _round_button(p: Vector2, id: String, symbol: String, r := 23.) -> void:
	_buttons[id] = Rect2(p-Vector2.ONE*(r+4),Vector2.ONE*(r+4)*2.)
	var hot := id == _hover
	disc(p+Vector2.DOWN*3.,r+2.,INK)
	disc(p,r,BLUE if not hot else Color("395994"),MINT if hot else BORD,2.)
	icon(p,symbol,r*.68,MILK)

func _button(r: Rect2, id: String, s: String, tag := "", primary := false, px := 27) -> void:
	_buttons[id] = r
	var hot := id == _hover
	var c := SUN if primary else Color("344985")
	var side := Color("e67427") if primary else Color("1b285e")
	var line := Color("fff9b2") if primary else Color("6984cc")
	var fg := INK if primary else MILK
	if hot:
		r.position.y -= 3.
		c = Color("ffec6b") if primary else Color("465fac")
		line = MILK
	var curve := int(r.size.y*.40)
	box(r.grow(4),INK,curve+4)
	var bottom := r
	bottom.size.y += 7.
	box(bottom.grow(4.),INK,curve+4)
	box(bottom,side,curve)
	box(r,c,curve,line,3)
	ln(r.position+Vector2(curve,5), Vector2(r.end.x-curve,r.position.y+5),Color(1,1,1,.23),2.5)
	var mid := r.get_center()
	if tag != "":
		var m := strong.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
		icon(mid-Vector2(m*.5+12,0),tag,px*.55,fg)
		mid.x += px*.54
	txt(mid+Vector2.UP,s,px,fg)
	if hot and primary:
		sparkle(Vector2(r.end.x-29.,mid.y-2.),9.,MILK)

func _home() -> void:
	var motion := _time
	var cx := 975.
	_menu_comets()
	draw_texture_rect(LOGO,Rect2(cx-241,73+3.2*sin(motion*1.9),482,294),false)
	_button(Rect2(cx-151,389,302,68),"start","继续游戏" if game.active_run else "开始游戏","play",true,34)
	_button(Rect2(cx-151,487,302,61),"guide","操作说明","manual",false,28)
	medal(Vector2(cx-86,624),16.)
	txt(Vector2(cx-53,624),"最高分",22,ICE,0.,4)
	txt(Vector2(cx+30,623),str(game.best),27,SUN,0.,4,counter)
	_round_button(Vector2(1151,48),"audio","mute" if game.muted else "sliders")
	_round_button(Vector2(1220,48),"quit","exit")
	_wallet(Vector2(36,36),game.bank)
	if game._can_resize():
		_rotation_button(Vector2(1082,48),23.,true)

func _rotation_button(p: Vector2, r: float, tall: bool) -> void:
	_round_button(p,"rotate","",r)
	var dims := Vector2(.7,1.17)*r if tall else Vector2(1.24,.78)*r
	box(Rect2(p-dims*.5,dims),INK,5,MILK,2)
	ln(p+Vector2(-r*.11,dims.y*.28),p+Vector2(r*.11,dims.y*.28),MINT,2.5)

func _menu_comets() -> void:
	# Twin jet ribbons start just beyond the two exhaust nozzles and curve
	# towards the bottom left. The ship moves on a gentle bank above them.
	var ship: Node3D = game.stage.ship
	var camera: Camera3D = game.stage.cam
	for side in [-1.,1.]:
		var start := camera.unproject_position(ship.to_global(Vector3(side*.535,-1.14,.043)))
		var path := PackedVector2Array()
		var colors := PackedColorArray()
		for i in 32:
			var v := float(i)/31.
			path.append(start+Vector2(-327*v-156*v*v,244*v-101*v*v+16*v*sin(_time+2.*v)))
			colors.append(Color(.33,.92,1.,.71*(1.-v)*(1.-v)))
		draw_polyline_colors(path,colors,6.,true)
		draw_polyline_colors(path,colors,18.,true)
		for j in 9:
			var u := fmod(j*.11+_time*.64,1.)
			var pos := path[mini(int(u*31.),31)] + Vector2(4.,21.)*sin(167.*j+side)
			sparkle(pos,(1.-u)*5.+1., Color(.88,1.,1.,1.-u))
	for i in 5:
		var p: Vector2 = [Vector2(124,205),Vector2(689,103),Vector2(714,545),Vector2(141,551),Vector2(740,305)][i]
		sparkle(p,8.+2.7*cos(_time*2.3+i*1.7),MILK if i%2 else SUN)

func _wallet(p: Vector2, amount: int) -> void:
	var width := maxf(122.,counter.get_string_size(str(amount),HORIZONTAL_ALIGNMENT_LEFT,-1,28).x+73)
	box(Rect2(p.x,p.y-10,width,46),Color("0d173fdb"),22,Color("44548c"),2)
	gem(p+Vector2(24,13),17.)
	txt(p+Vector2(50,13),str(amount),28,MILK,0.,0,counter)

func _overlay(r: Rect2, title: String, close := true) -> void:
	draw_rect(SCREEN,Color("060c29a8"))
	var shadow := r
	shadow.size.y += 9
	box(shadow.grow(5),Color("0a0d2a"),38)
	box(shadow,Color("263363"),34)
	box(r,PANEL,34,BORD,3)
	var p := Vector2(r.get_center().x,r.position.y+52)
	txt(p,title,39,MILK,.5,5)
	var tw := strong.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,39).x*.5+28.
	for x in [-1,1]:
		sparkle(p+Vector2(x*tw,0),10.,SUN)
	if close:
		_round_button(r.position+Vector2(r.size.x-42,42),"back","close",18.)

func _audio_settings() -> void:
	_overlay(Rect2(380,151,520,418),"音量设置")
	_volume_slider(310.,"music_volume","背景音乐",game.music_volume,MINT)
	_volume_slider(414.,"sfx_volume","音效",game.sfx_volume,SUN)
	_mute_button(Rect2(512,473,256,54),26)

func _mute_button(r: Rect2, px: int) -> void:
	_button(r,"mute","取消静音" if game.muted else "全部静音",
			"speaker" if game.muted else "mute",game.muted,px)

func _volume_width() -> float:
	return 500. if game.portrait else 400.

func volume_at(x: float) -> float:
	return clampf(.5 + (x-size.x*.5)/_volume_width(),0.,1.)

func _volume_slider(y: float, id: String, label: String, value: float, tint: Color) -> void:
	var width := _volume_width()
	var x := (size.x-width)*.5
	var radius := 22. if game.portrait else 16.
	var px := 32 if game.portrait else 25
	var caption_y := y-(57. if game.portrait else 42.)
	var color := SOFT if game.muted else tint
	icon(Vector2(x+radius,caption_y),"music" if id == "music_volume" else "speaker",radius,color)
	txt(Vector2(x+radius*2.8,caption_y),label,px,MILK,0.)
	txt(Vector2(x+width,caption_y),"%d%%"%roundi(value*100.),px,color,1.,0,counter)

	# Leave space to grab the knob even at either end of the track.
	var bar := Rect2(x,y-radius*.5,width,radius)
	_buttons[id] = bar.grow(radius*1.35)
	box(bar.grow(4.),INK,16,color if _hover == id else BORD,2)
	box(bar,Color("2c3d74"),12)
	if value > 0.:
		bar.size.x *= value
		box(bar,color,12)
	var knob := Vector2(x+value*width,y)
	disc(knob+Vector2.DOWN*2.,radius+3.,INK)
	disc(knob,radius,MILK,INK,2.)
	disc(knob,radius*.65,color)

func _cycle_hint() -> String:
	return "每轮 %s 陨石雨，%s 首领战，击败后进入下一轮" % [_clock(Sim.RAIN_START), _clock(Sim.CYCLE_TIME)]

func _manual() -> void:
	_overlay(Rect2(274,32,732,646),"操作说明")
	var table := [
		["WASD","绕星球移动"], ["鼠标","瞄准方向"], ["左键","按住连续开火"],
		["右键","引爆范围核弹"], ["空格","锁定方向冲刺"], ["B","打开补给站"],
		["Esc","暂停或继续"], ["F11","切换全屏"]]
	for i in table.size():
		var p := Vector2(389+(i%2)*311,162+floori(i*.5)*53)
		box(Rect2(p-Vector2(51,20),Vector2(102,40)),BLUE,12,BORD,2)
		txt(p,table[i][0],20,MINT,.5,0,counter if i in [0,5,6,7] else strong)
		txt(p+Vector2(70,0),table[i][1],21,MILK,0.)
	ln(Vector2(330,364),Vector2(950,364),Color("415580"))
	txt(Vector2(640,383),"击碎小陨石后靠近晶石即可收集。冲刺能撞碎小怪、抵消弹幕。",18,ICE)
	txt(Vector2(640,410),_cycle_hint()+"。冲刺可穿过首领。",18,SUN)
	box(Rect2(310,426,660,148),Color("101b40"),21)
	txt(Vector2(640,453),"击碎紫光陨石必掉一枚徽章，本局内一直保留到拾取。",20,Color("efcbff"))
	for i in 4:
		var p := Vector2(430+(i%2)*303,498+floori(i*.5)*46)
		var kind: String = ["points","upgrade","nuke","shield"][i]
		var caption: String = ["得分 +%d"%Sim.POINTS_BONUS,"散弹升一级","核弹 +1","破盾免伤并自动核爆"][i]
		reward_icon(p+Vector2(-33,0),kind,14.)
		txt(p,caption,19,REWARD_COLORS[kind],0.)
	_button(Rect2(523,598,234,49),"home","知道了","",true,24)

func _gun_tip(run: Sim, preview: bool) -> String:
	var full := run.level >= Sim.MAX_LEVEL
	var target := run.level + int(preview and not full)
	var steps := run.speed_steps(target)
	if run.pellets(target) > run.pellets():
		var tip := "下一级齐射 %d 发" % run.pellets(target)
		if steps > 0 and steps == run.speed_steps():
			tip += "，射速和弹速不变"
		return tip
	var label := "已满级" if full else ("下一级" if preview else "当前散弹")
	return "%s  %d 发  伤害 %d  射速 +%d%%  弹速 +%d%%" % [
		label, run.pellets(target), run.damage(target),
		roundi(steps*Sim.FIRE_RATE_STEP*100.), roundi(steps*Sim.BULLET_SPEED_STEP*100.)]


func _shop(run: Sim) -> void:
	var prep: bool = game.screen == game.Screen.EQUIP
	_overlay(Rect2(243,91,794,515),"出击准备" if prep else "补给站")
	_wallet(Vector2(270,131),run.gems)
	for i in 3:
		var id: String = ["gun","bomb","life"][i]
		var px := 399.+241.*i
		var color: Color = [MINT,SUN,PINK][i]
		var y := 0.
		if _pop > 0. and _picked == id:
			y = -8.*sin(_pop/.28*PI)
		var p := Vector2(px,249+y)
		var hot := _hover == id
		var base := Rect2(px-111,194+y,222,264)
		box(base,Color("253666") if not hot else Color("2c4178"),23,color if hot else Color("43578b"),2)
		disc(p,39.,Color("131f4a"),Color(color,.56),2.)
		match id:
			"gun": volley(p,24.)
			"bomb": bomb(p,26.)
			"life": heart(p,25.)
		var value := ""
		var hint := ""
		var full := run.level >= Sim.MAX_LEVEL and id == "gun"
		match id:
			"gun":
				value = "散弹  Lv.%d" % run.level
				hint = "%d 发齐射  ·  伤害 %d" % [run.pellets(),run.damage()]
				for j in Sim.MAX_LEVEL:
					box(Rect2(px-79+j*16,353+y,13,6), color if run.level>j else INK,2)
			"bomb":
				value = "核弹 × %d" % run.bombs
				hint = "清除周围 1/3 球面"
			"life":
				value = "生命 × %d" % run.lives
				hint = "增加一次复活"
		txt(p+Vector2(0,70),value,26,MILK)
		txt(p+Vector2(0,125),hint,18,ICE)
		var cost: int = [Sim.GUN_COST, Sim.BOMB_COST, Sim.LIFE_COST][i]
		var can_buy := run.gems >= cost and not full
		var buy_area := Rect2(px-89,395+y,178,43)
		_buttons[id] = buy_area
		box(buy_area.grow(2),INK,17)
		box(buy_area,Color("117989") if can_buy else Color("34406c"),15, MINT if can_buy else BORD,2)
		var fg := MILK if can_buy else SOFT
		var mid := buy_area.get_center()
		if full:
			txt(mid,"已满级",20,MINT)
		else:
			txt(mid+Vector2(-51,0),"升级" if i==0 else "购买",20,fg)
			gem(mid+Vector2(7,0),11.)
			txt(mid+Vector2(46,0),str(cost),21,fg,.5,0,counter)
	var tip := "装备本局有效，剩余晶石会保留到下一局"
	if _hover == "gun" or run.speed_steps() > 0:
		tip = _gun_tip(run, _hover == "gun")
	txt(Vector2(640,489),tip,18,ICE)
	_button(Rect2(502,522,276,54),"launch" if prep else "resume","出发" if prep else "继续战斗","play",true,28)

func _paused() -> void:
	_overlay(Rect2(409,111,462,490),"游戏暂停")
	_round_button(Vector2(458,154),"audio","mute" if game.muted else "sliders",19.)
	_button(Rect2(495,222,290,58),"resume","继续战斗","play",true)
	_button(Rect2(495,309,290,58),"shop","补给站","shop")
	_button(Rect2(495,396,290,58),"home","返回主菜单","back")
	var small := "本次游戏会保留到关闭窗口"
	txt(Vector2(640,531),small,18,SOFT)

func _results(run: Sim) -> void:
	_overlay(Rect2(363,83,554,539),"飞行结束",false)
	txt(Vector2(640,201),"刷新最高分" if game.new_record else "本局得分",23,SUN)
	txt(Vector2(640,259),str(run.score),60,MILK,.5,6,counter)
	ln(Vector2(419,311),Vector2(861,311),Color("3a497e"))
	for i in 3:
		var p := Vector2(484+156*i,354)
		var value: String = [_clock(run.elapsed),str(run.kills),"+%d" % game.earned][i]
		var title: String = ["存活时间","击破数量","收集晶石"][i]
		txt(p,title,20,SOFT)
		txt(p+Vector2(0,40),value,30,MINT if i==2 else MILK,.5,0,counter)
	_button(Rect2(498,449,284,56),"start","再来一局","play",true)
	_button(Rect2(498,533,284,49),"home","返回主菜单","",false,23)

func _clock(time: float) -> String:
	var secs := floori(time+.000001)
	return "%02d:%02d" % [floori(secs/60.),secs%60]


func _cockpit(run: Sim) -> void:
	# Screen corners leave the orbital surface unobstructed.
	box(Rect2(30,26,105,46),Color("101740db"),22,Color("4b5689"),2)
	heart(Vector2(57,50),16.)
	txt(Vector2(98,49),str(run.lives),28,MILK,.5,0,counter)
	_wallet(Vector2(150,36),run.gems)
	if run.shields > 0:
		box(Rect2(30,81,105,40),Color("0b2353ea"),20,Color("468bc8"),2)
		reward_icon(Vector2(57,101),"shield",13.)
		txt(Vector2(98,101),str(run.shields),24,SKY,.5,0,counter)
	txt(Vector2(1169,45),str(run.score),37,MILK,1.,5,counter)
	txt(Vector2(1168,83),_clock(run.elapsed),22,SKY,1.,4,counter)
	_round_button(Vector2(1226,51),"pause","pause",23.)
	var pos := Vector2(73,233)
	for i in 3:
		var tone: Color = [MINT,SKY,SUN][i]
		var p := pos+Vector2(0,i*125.)
		disc(p,34.,Color("0f1844e9"),INK,4.)
		arc(p,31.,1.,Color("394878"),4.)
		var filled: float = [run.level*.1,run.charge,minf(run.bombs,1.)][i]
		arc(p,31.,filled,tone,4.)
		match i:
			0: volley(p,18.)
			1: bolt(p,18.)
			2: bomb(p,18.)
		var s: String = ["散弹 Lv.%d"%run.level,"冲刺 %d%%"%int(run.charge*100.),"核弹 × %d"%run.bombs][i]
		txt(p+Vector2(0,53),s,20,MILK,.5,4)
	if not run.over:
		_encounter(run)
	if run.elapsed < 5. and _left <= 0.:
		var fade := minf(1.,(5.-run.elapsed)*1.4)
		var keys := ["WASD","左键","右键","空格","B"]
		var verbs := ["移动","射击","核弹","冲刺","补给"]
		for i in 5:
			var p := Vector2(1129,285+i*43)
			box(Rect2(p-Vector2(42,16),Vector2(84,32)),Color(.06,.09,.25,.92*fade),10,Color(BORD,fade),1)
			txt(p,keys[i],17,Color(MINT,fade),.5,0,counter if i in [0,4] else strong)
			txt(p+Vector2(79,0),verbs[i],19,Color(ICE,fade),.5,3)
	if game.screen == game.Screen.ACTIVE:
		var pt: Vector2 = game.pointer
		var d := CENTER.direction_to(pt)
		if pt.distance_to(CENTER) > 65. and run.dash_left <= 0.:
			for i in 4:
				var length := 47.+12.*i
				if pt.distance_to(CENTER) > length+17.:
					disc(CENTER+d*length,2.,MILK,Color(INK,.65),1.)
		arc(pt,12.,1.,INK,5.)
		arc(pt,12.,1.,MILK,2.2)
		for i in 4:
			var v := Vector2.RIGHT.rotated(i*PI*.5)
			ln(pt+v*8,pt+v*18,INK,5.)
			ln(pt+v*8,pt+v*18,MILK,2.)
		disc(pt,2.6,SUN,INK,1.5)


func _encounter(run: Sim) -> void:
	if run.boss:
		_boss_bar(run)
		return
	if _left <= 0.:
		_boss_bar_top = false
	var t := run.cycle_time()
	var rain := t < Sim.RAIN_START + Sim.RAIN_TIME
	var left := (Sim.RAIN_START if rain else Sim.CYCLE_TIME)-t
	if run.rain_active:
		left += Sim.RAIN_TIME
	elif left <= 0. or left > 5.:
		return
	var tint := SUN if rain else PINK
	var at := Vector2(1065,135)
	box(Rect2(1037,112,212,46),Color("101538f2"),23,tint,2)
	if rain:
		for i in 3:
			var head := at+Vector2((i-1)*7.,7.-6.*absf(i-1))
			ln(head,head+Vector2(7,-12),Color("ff8241"),4.)
			disc(head,3.8 if i == 1 else 2.8,SUN)
		txt(Vector2(1094,134),"陨石雨" if run.rain_active else "陨石雨来袭",20,MILK,0.)
	else:
		_crown(at,14.)
		txt(Vector2(1094,134),"首领来袭",20,MILK,0.)
	txt(Vector2(1226,134),"%ds" % ceili(left),22,tint,1.,0,counter)


func _crown(p: Vector2, r: float) -> void:
	poly(p,r,[-1,-.54,-.42,-.2,0,-.84,.42,-.2,1,-.54,.74,.49,-.74,.49],SUN,INK,2.)
	ln(p+Vector2(-.6,.67)*r,p+Vector2(.6,.67)*r,Color("ff9740"),r*.16)
	poly(p,r,[0,-.36,.2,0,0,.32,-.2,0],Color("f63168"))


func _boss_bar(run: Sim) -> void:
	var b := run.boss
	# Move the gauge out of the line of fire. Separate thresholds prevent
	# the bar from flickering between edges as the player's aim moves.
	var height := run.frame.y.dot(b.pos)
	if height < -.37:
		_boss_bar_top = true
	elif height > -.14:
		_boss_bar_top = false
	if _boss_bar_top:
		draw_set_transform(Vector2(0,-614))
	_draw_boss_meter(run)
	if _boss_bar_top:
		draw_set_transform(Vector2.ZERO)

func _draw_boss_meter(run: Sim) -> void:
	var b := run.boss
	var intro := b.warning > 0.
	var hp := clampf(float(b.hp)/run.boss_max_hp,0.,1.)
	var fill := smoothstep(0.,.86,1.-b.warning/Sim.BOSS_INTRO) if intro else hp
	var badge := Vector2(400,667)
	box(Rect2(403,643,510,48),INK,24,Color("934976"),2)
	disc(badge,30.,INK,Color("ffae53"),2.)
	disc(badge,25.,Color("6e234d"))
	_crown(badge,19.)
	var accent := SKY if b.family == Sim.TIDE else SUN
	txt(Vector2(442,666),run.boss_name,21,accent,0.)
	var width := 284.
	var start := Vector2(540,657)
	box(Rect2(start,Vector2(width,20)),Color("42234a"),9)
	if fill > .002:
		var w := width*fill
		var base := Color("ff3860")
		if b.family == Sim.BEETLE:
			base = SUN if b.action == "exposed" else Color("ff6926")
		elif b.family == Sim.TIDE:
			base = Color("ed44b5")
		var color := base.lerp(Color("ffbd7f"),.46*b.flash)
		box(Rect2(start,Vector2(w,20)),color,9)
		if w > 10.:
			box(Rect2(start+Vector2(4,2),Vector2(w-8.,5)),Color("ff9880"),3)
	for i in range(1,10):
		var tick := start + Vector2(width*i*.1,0)
		ln(tick,tick+Vector2(0,20),Color(INK,.56),2.)
	if intro:
		txt(Vector2(865,666),"跃迁中",17,SKY)
	elif b.action == "exposed":
		txt(Vector2(865,666),"伤害×1.5",16,SUN)
	else:
		txt(Vector2(865,666),"%d%%" % ceili(hp*100.-.000001),20,MILK,.5,0,counter)
