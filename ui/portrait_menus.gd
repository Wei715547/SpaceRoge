extends "res://ui/hud.gd"
## Phone menus share the landscape button actions, wallet and combat state.
## The portrait HUD centers this 720-unit column in the available viewport.

func _home() -> void:
	var extra := size.y - 1280.
	var planet_y := size.y*.485
	_jet_ribbons()
	var logo_width := minf(506.,402.+extra*.27)
	var logo_y := 122.+extra*.15+3.2*sin(_time*1.9)
	draw_texture_rect(LOGO,Rect2(360.-logo_width*.5,logo_y,logo_width,logo_width*294./482.),false)
	for i in 4:
		var p: Vector2 = [Vector2(86,planet_y-208),Vector2(638,planet_y-156),
			Vector2(65,planet_y+128),Vector2(585,planet_y+244)][i]
		sparkle(p,9.+2.6*cos(_time*2.3+i*1.7),MILK if i%2 else SUN)
	var top := planet_y+306.+extra*.18
	_button(Rect2(151,top,418,92),"start","继续游戏" if game.active_run else "开始游戏","play",true,40)
	if game.ranks:
		_button(Rect2(113,top+122,244,80),"guide","操作说明","manual",false,30)
		_button(Rect2(383,top+122,224,80),"ranks","排行榜","ranks",false,30)
	else:
		_button(Rect2(175,top+122,370,80),"guide","操作说明","manual",false,33)
	var y := top+260.+minf(42.,extra*.09)
	var score_width := counter.get_string_size(str(game.best),HORIZONTAL_ALIGNMENT_LEFT,-1,34).x
	var x := 360.-(156.+score_width)*.5
	medal(Vector2(x+14.,y),21.)
	txt(Vector2(x+48.,y),"最高分",29,ICE,0.,5)
	txt(Vector2(x+156.,y),str(game.best),34,SUN,0.,5,counter)
	var tools_y := _tools_y()
	_wallet(Vector2(35,tools_y-15.),game.bank)
	# Leave the upper right clear for the host's capsule on phones.
	var desktop := OS.has_feature("pc") and not OS.has_feature("web")
	var audio_x := 549. if desktop else maxf(225.,_buttons_wallet_end()+60.)
	_round_button(Vector2(audio_x,tools_y),"audio","mute" if game.muted else "sliders",35.)
	if desktop:
		_round_button(Vector2(646,tools_y),"quit","exit",35.)


func _tools_y() -> float:
	return 75.+clampf((size.y-1280.)*.15,0.,54.)


func _buttons_wallet_end() -> float:
	return 35.+maxf(122.,counter.get_string_size(str(game.bank),HORIZONTAL_ALIGNMENT_LEFT,-1,28).x+73.)


func _jet_ribbons() -> void:
	var ship: Node3D = game.stage.ship
	var camera: Camera3D = game.stage.cam
	for side in [-1.,1.]:
		var start := camera.unproject_position(ship.to_global(Vector3(side*.535,-1.14,.043)))
		start.x -= (get_viewport_rect().size.x-720.)*.5
		var path := PackedVector2Array()
		var colors := PackedColorArray()
		for i in 28:
			var u := i/27.
			path.append(start+Vector2(-251.*u-126.*u*u,182.*u-86.*u*u+12.*u*sin(_time+2.*u)))
			colors.append(Color(.33,.92,1.,.68*(1.-u)*(1.-u)))
		draw_polyline_colors(path,colors,5.,true)
		draw_polyline_colors(path,colors,15.,true)
		for j in 6:
			var v := fmod(j/6.+_time*.64,1.)
			sparkle(path[int(v*27.)]+Vector2(0,13)*sin(6.*j+side),5.-4.*v,Color(.88,1.,1.,1.-v))


func _dialog_top(title: String, height: float, close := true) -> float:
	var y := roundf((size.y-height)*.5)
	var r := Rect2(40,y,640,height)
	draw_rect(Rect2(-size.x,0,3.*size.x,size.y),Color("060c29b8"))
	var shadow := r
	shadow.size.y += 10
	box(shadow.grow(6),INK,44)
	box(shadow,Color("263363"),38)
	box(r,PANEL,38,BORD,3)
	var p := Vector2(360,y+68)
	txt(p,title,44,MILK,.5,6)
	var half := strong.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,44).x*.5+34.
	for side in [-1.,1.]:
		sparkle(p+Vector2(side*half,0),12.,SUN)
	if close:
		_round_button(Vector2(616,y+68),"back","close",35.)
	return y


func _audio_settings() -> void:
	var y := _dialog_top("音量设置",566.)
	_volume_slider(y+211.,"music_volume","背景音乐",game.music_volume,MINT)
	_volume_slider(y+355.,"sfx_volume","音效",game.sfx_volume,SUN)
	_mute_button(Rect2(180,y+429,360,82),33)


func _manual() -> void:
	var y := _dialog_top("操作说明",1008)
	var steps := [
		["按住战斗区，拖动摇杆","松手即停，飞船自动瞄准开火。"],
		["右下角点冲刺","冲刺时无敌，能撞碎小怪、穿过首领。"],
		["左下角点核弹","清除附近的敌人和弹幕，对首领造成伤害。"],
		["靠近晶石拾取","点上方补给站升级散弹、购买核弹和生命。"]]
	for i in steps.size():
		var p := Vector2(130,y+180.+104.*i)
		disc(p,38.,INK,BORD,2.)
		match i:
			0:
				arc(p,25.,1.,SKY,3.)
				disc(p+Vector2(6,-7),15.,MINT)
				disc(p+Vector2(2,-12),4.,MILK)
			1: bolt(p,23.)
			2: bomb(p,24.)
			3: gem(p,22.)
		txt(p+Vector2(61,-21),steps[i][0],30,MILK,0.)
		txt(p+Vector2(61,21),steps[i][1],24,ICE,0.)
	box(Rect2(74,y+554,572,210),Color("101b40"),26)
	txt(Vector2(360,y+596),"击碎紫光陨石，徽章会保留到拾取",26,Color("efcbff"))
	for i in 4:
		var p := Vector2(124+264*(i%2),y+659+62*floori(i*.5))
		var kind: String = ["points","upgrade","nuke","shield"][i]
		var caption: String = ["得分 +%d"%Sim.POINTS_BONUS,"散弹升一级","核弹 +1","护盾挡伤并核爆"][i]
		reward_icon(p,kind,20.)
		txt(p+Vector2(35,0),caption,25,REWARD_COLORS[kind],0.)
	txt(Vector2(360,y+817),_cycle_hint(),23,SUN)
	_button(Rect2(169,y+872,382,84),"home","知道了","",true,34)


func _shop(run: Sim) -> void:
	var prep: bool = game.screen == game.Screen.EQUIP
	var y := _dialog_top("出击准备" if prep else "补给站",948)
	var width := maxf(122.,counter.get_string_size(str(run.gems),HORIZONTAL_ALIGNMENT_LEFT,-1,28).x+73.)
	_wallet(Vector2(360.-width*.5,y+132),run.gems)
	var edge := 360.-width*.5-22.
	ln(Vector2(92,y+145),Vector2(edge,y+145),BORD)
	ln(Vector2(720.-edge,y+145),Vector2(628,y+145),BORD)
	for i in 3:
		var id: String = ["gun","bomb","life"][i]
		var title: String = ["散弹  Lv.%d" % run.level,"核弹 × %d" % run.bombs,"生命 × %d" % run.lives][i]
		var detail: String = ["齐射 %d 发  伤害 %d" % [run.pellets(),run.damage()],"范围覆盖 1/3 球面","增加一次复活"][i]
		var cost: int = [Sim.GUN_COST, Sim.BOMB_COST, Sim.LIFE_COST][i]
		var tint: Color = [MINT,SUN,PINK][i]
		var top: float = y+[200.,426.,586.][i]
		var row := Rect2(72,top,576,210. if i == 0 else 144.)
		var hot := _hover == id
		box(row,Color("2c4178") if hot else Color("253666"),26,tint if hot else Color("43578b"),2)
		var p := Vector2(141,top+72)
		var lift := 8.*sin(_pop/.28*PI) if _picked == id and _pop > 0. else 0.
		var at := p - Vector2(0,lift)
		disc(at,44.,Color("131f4a"),Color(tint,.64),2.)
		match id:
			"gun": volley(at,28.)
			"bomb": bomb(at,30.)
			"life": heart(at,29.)
		txt(p+Vector2(65,-23),title,32,MILK,0.)
		txt(p+Vector2(65,23),detail,23,ICE,0.)
		var full := id == "gun" and run.level >= Sim.MAX_LEVEL
		var can_buy := run.gems >= cost and not full
		var area := Rect2(452,top+25,172,94)
		_buttons[id] = area
		box(area.grow(3),INK,25)
		box(area,Color("117989") if can_buy else Color("34406c"),22,MINT if can_buy else BORD,2)
		var fg := MILK if can_buy else SOFT
		var mid := area.get_center()
		if full:
			txt(mid,"已满级",27,MINT)
		else:
			txt(mid+Vector2(0,-18),"升级" if i==0 else "购买",26,fg)
			gem(mid+Vector2(-37,19),15.)
			txt(mid+Vector2(14,19),str(cost),28,fg,.5,0,counter)
		if i == 0:
			for j in Sim.MAX_LEVEL:
				box(Rect2(96+j*53,top+132,49,8),MINT if j < run.level else INK,4)
			txt(Vector2(360,top+173),_gun_tip(run,true),24,MINT)
	txt(Vector2(360,y+771),"装备本局有效，剩余晶石带入下一局",25,SOFT)
	_button(Rect2(156,y+813,408,86),"launch" if prep else "resume","出发" if prep else "继续战斗","play",true,36)


func _paused() -> void:
	var y := _dialog_top("游戏暂停",652)
	_round_button(Vector2(104,y+68),"audio","mute" if game.muted else "sliders",35.)
	_button(Rect2(151,y+158,418,88),"resume","继续战斗","play",true,35)
	_button(Rect2(151,y+282,418,84),"shop","补给站","shop",false,32)
	_button(Rect2(151,y+402,418,84),"home","返回主菜单","back",false,32)
	txt(Vector2(360,y+567),"关闭游戏前，可从主菜单继续本局",25,SOFT)


func _results(run: Sim) -> void:
	var y := _dialog_top("飞行结束",752,false)
	txt(Vector2(360,y+165),"刷新最高分" if game.new_record else "本局得分",30,SUN)
	txt(Vector2(360,y+243),str(run.score),74,MILK,.5,6,counter)
	box(Rect2(74,y+324,572,136),Color("101b40"),25)
	for i in 3:
		var p := Vector2(175+185*i,y+367)
		var value: String = [_clock(run.elapsed),str(run.kills),"+%d" % game.earned][i]
		var title: String = ["存活时间","击破数量","收集晶石"][i]
		txt(p,title,25,SOFT)
		txt(p+Vector2(0,54),value,33,MINT if i==2 else MILK,.5,0,counter)
	_button(Rect2(158,y+505,404,86),"start","再来一局","play",true,35)
	if game.ranks:
		_button(Rect2(105,y+621,256,80),"home","返回主菜单","back",false,29)
		_button(Rect2(385,y+621,230,80),"ranks","排行榜","ranks",false,30)
		txt(Vector2(360,y+810),game.ranks.status_text(),24,ICE,.5,4)
	else:
		_button(Rect2(158,y+621,404,80),"home","返回主菜单","back",false,31)
