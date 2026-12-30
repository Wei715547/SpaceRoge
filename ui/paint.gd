extends Control
## Small hand drawn insignia, shared by the cockpit, shop and flight manual.

const REWARD_COLORS := preload("res://art/models.gd").REWARD_COLORS
const FACE := preload("res://ui/dive.ttf")
const INK := Color("101437")
const BLUE := Color("212e64")
const PANEL := Color("182451")
const BORD := Color("5769ac")
const ICE := Color("d5ecff")
const SOFT := Color("a8bfeb")
const MILK := Color("fffcf2")
const SUN := Color("ffda49")
const MINT := Color("5bffe1")
const PINK := Color("ff6284")
const SKY := Color("66d8ff")
var strong := FontVariation.new()
var counter := FontVariation.new()
var _boxes: Dictionary[Vector4i, StyleBoxFlat] = {}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(1280,720)
	strong.base_font = FACE
	strong.variation_embolden = .48
	var numeric := SystemFont.new()
	numeric.font_names = PackedStringArray(["Segoe UI Black","Arial Black","Noto Sans"])
	numeric.font_weight = 900
	numeric.fallbacks = [FACE]
	counter.base_font = numeric
	counter.variation_embolden = .18
	counter.variation_transform = Transform2D(Vector2(1.02,0), Vector2(-.08,1), Vector2.ZERO)

func txt(p: Vector2, s: String, px: int, col := MILK, align := .5, outline := 0, face: Font = strong) -> void:
	var w := face.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	p = (p+Vector2(-w*align, (face.get_ascent(px)-face.get_descent(px))*.5)).round()
	if outline:
		draw_string_outline(face,p+Vector2(0,1),s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,outline,Color(INK,col.a))
	draw_string(face,p,s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,col)

func box(r: Rect2, fill: Color, radius: int, border := Color.TRANSPARENT, edge := 0) -> void:
	var key := Vector4i(fill.to_rgba32(),border.to_rgba32(),radius,edge)
	var style: StyleBoxFlat = _boxes.get(key)
	if not style:
		style = StyleBoxFlat.new()
		style.bg_color = fill
		style.set_corner_radius_all(radius)
		style.corner_detail = 10
		if edge:
			style.set_border_width_all(edge)
			style.border_color = border
		# One-off fades shouldn't expand the cache indefinitely.
		if _boxes.size() < 80:
			_boxes[key] = style
	draw_style_box(style, r)

func ln(a: Vector2, b: Vector2, col: Color, w := 2.) -> void:
	draw_line(a,b,col,w,true)

func disc(p: Vector2, radius: float, fill: Color, border := Color.TRANSPARENT, edge := 0.) -> void:
	if edge > 0.:
		draw_circle(p, radius+edge, border, true,-1.,true)
	draw_circle(p,radius,fill,true,-1.,true)

func arc(p: Vector2, r: float, ratio: float, color: Color, w: float) -> void:
	if ratio > .0:
		draw_arc(p,r,-PI*.5,TAU*ratio-PI*.5,64,color,w,true)

func poly(p: Vector2, r: float, xy: Array, color: Color, line := Color.TRANSPARENT, w := 0.) -> void:
	var path := PackedVector2Array()
	for i in range(0,xy.size(),2):
		path.append(p+Vector2(xy[i],xy[i+1])*r)
	draw_colored_polygon(path,color)
	if w > 0.:
		path.append(path[0])
		draw_polyline(path,line,w,true)

func sparkle(p: Vector2, r: float, c: Color) -> void:
	poly(p,r,[0,-1.3,.22,-.27,1,0,.22,.23,0,1.3,-.22,.25,-1,0,-.22,-.27],c)

func gem(p: Vector2, r: float) -> void:
	poly(p,r,[-.98,-.22,-.54,-.83,.5,-.83,.98,-.22,0,1.04],Color("18d5be"),INK,r*.21)
	poly(p,r,[-.91,-.21,-.51,-.76,.47,-.76,.9,-.21],Color("6bffde"))
	poly(p,r,[-.91,-.21,-.37,-.21,0,.94],Color("00a1ab"))
	poly(p,r,[-.38,-.21,.42,-.21,0,.92],Color("4cffd4"))
	poly(p,r,[-.36,-.21,.03,-.76,.42,-.21],MILK)
	poly(p,r,[.42,-.21,.91,-.21,0,.93],Color("078ab1"))

func heart(p: Vector2, r: float) -> void:
	var path := PackedVector2Array()
	for i in 49:
		var t := TAU*i/48.
		path.append(p+r*Vector2(pow(sin(t),3),(-13*cos(t)+5*cos(2*t)+2*cos(3*t)+cos(4*t))/16.-.15))
	draw_colored_polygon(path,Color("ff496c"))
	draw_polyline(path,INK,r*.16,true)
	poly(p,r,[-.87,-.27,-.68,-.69,-.43,-.78,-.15,-.66,.04,-.41,-.34,-.36,-.66,.03],Color("ff8191"))
	disc(p+Vector2(-.48,-.52)*r,r*.14,Color("ffe6e2"))

func bomb(p: Vector2, r: float) -> void:
	disc(p,r*.94,SUN,INK,r*.12)
	disc(p,r*.81,Color("282144"))
	disc(p,.155*r,SUN)
	for i in 3:
		var a := TAU*i/3.-PI*.5
		draw_arc(p,.47*r,a-.5,a+.5,16,SUN,r*.42,true)

func reward_icon(p: Vector2, kind: String, r: float) -> void:
	var tint: Color = REWARD_COLORS[kind]
	disc(p, r, INK, tint, 2.)
	match kind:
		"points":
			poly(p, r, [0,-.89,.22,-.29,.84,-.26,.36,.11,.53,.74,0,.39,-.53,.74,-.36,.11,-.84,-.26,-.22,-.29], tint)
		"upgrade":
			for y: float in [-.29,.25]:
				poly(p+Vector2(0,r*y),r,[-.54,-.04,0,-.37,.54,-.04,.54,.3,0,-.01,-.54,.3],tint)
		"nuke": bomb(p,r*.89)
		"shield":
			poly(p,r,[0,-.84,.7,-.55,.6,.21,.4,.55,0,.88,-.4,.55,-.6,.21,-.7,-.55],tint)
			poly(p,r,[0,-.59,.46,-.4,.37,.16,.28,.33,0,.58,-.28,.33,-.37,.16,-.46,-.4],Color("366dff"))
			poly(p,r,[0,-.84,0,-.59,-.46,-.4,-.37,.16,-.6,.21,-.7,-.55],MILK)

func volley(p: Vector2, r: float) -> void:
	for i in [-1.,0.,1.]:
		var dir := Vector2.UP.rotated(i*.55)
		var a := p+dir*r*.76+Vector2.DOWN*.32*r
		var b := a+dir*r*(.54-absf(i)*.24)
		ln(p+Vector2.DOWN*.77*r, a, Color("0db3ca"), r*.15)
		ln(a,b,MINT,r*.32)
		disc(b,r*.19,MILK)
		disc(a,r*.16,MINT)
	disc(p+Vector2.DOWN*r*.78,r*.2,MILK)

func bolt(p: Vector2,r: float) -> void:
	poly(p,r,[.26,-1.06,-.78,.17,-.12,.17,-.41,1.08,.81,-.33,.11,-.33,.43,-1.06],SKY,INK,.14*r)
	poly(p,r,[.25,-.99,-.61,.09,-.05,.09,.32,-.99],MILK)

func medal(p: Vector2, r: float) -> void:
	for side in [-1,1]:
		draw_arc(p+Vector2(side*.55,-.24)*r,r*.35,-PI,PI,20,SUN,.17*r,true)
	poly(p,r,[-.64,-.77,.64,-.77,.51,-.02,.14,.3,.14,.61,.51,.7,.51,.87,-.51,.87,-.51,.7,-.14,.61,-.14,.3,-.51,-.02], SUN)
	ln(p+Vector2(-.35,-.57)*r, p+Vector2(-.27,-.14)*r, MILK, .13*r)

func icon(p: Vector2, kind: String, r: float, c: Color) -> void:
	match kind:
		"ranks": medal(p,r*1.18)
		"test_gems":
			gem(p-Vector2(.16,.15)*r,r*.84)
			var plus := p+Vector2(.54,.49)*r
			for axis in [Vector2.RIGHT,Vector2.UP]:
				ln(plus-axis*r*.44,plus+axis*r*.44,INK,r*.45)
			for axis in [Vector2.RIGHT,Vector2.UP]:
				ln(plus-axis*r*.42,plus+axis*r*.42,c,r*.25)
		"test_stage":
			for x in [-.93,-.05]:
				poly(p+Vector2.RIGHT*x*r,r,[0,-.74,.95,0,0,.74],SUN,SUN,r*.08)
		"play":
			poly(p,r,[-.48,-.8,.82,0,-.48,.8],c,c,r*.17)
		"pause":
			for x in [-.41,.41]:
				box(Rect2(p + Vector2(x-.18,-.75)*r,Vector2(.36,1.5)*r),c,2)
		"back":
			ln(p+Vector2(.44,-.7)*r,p+Vector2(-.34,0)*r,c,r*.29)
			ln(p+Vector2(.44,.7)*r,p+Vector2(-.34,0)*r,c,r*.29)
		"close":
			for side in [1,-1]:
				var k := Vector2(.58,.58*side)*r
				ln(p-k,p+k,c,r*.28)
		"sliders":
			for i in 3:
				var row := p+Vector2(0,(i-1)*.61*r)
				ln(row+Vector2.LEFT*.84*r,row+Vector2.RIGHT*.84*r,c,r*.16)
				disc(row+Vector2.RIGHT*(.34 if i == 1 else -.34)*r,r*.25,c)
		"music":
			poly(p,r,[-.54,-.6,.78,-.91,.78,.42,.58,.42,.58,-.41,-.34,-.2,-.34,.66,-.54,.66],c)
			disc(p+Vector2(-.69,.62)*r,r*.35,c)
			disc(p+Vector2(.43,.38)*r,r*.35,c)
		"speaker","mute":
			poly(p,r,[-.89,-.34,-.52,-.34,0,-.77,0,.77,-.52,.34,-.89,.34],c)
			if kind == "mute":
				for side in [-1.,1.]:
					ln(p+Vector2(.3,.25*side)*r,p+Vector2(.85,-.25*side)*r,c,r*.14)
			else:
				for rad in [.47,.84]:
					draw_arc(p,r*rad,-.86,.86,10,c,r*.14,true)
		"exit":
			draw_arc(p+Vector2.DOWN*1.5,r*.75,-.98,PI+.98,36,c,r*.2,true)
			ln(p+Vector2.UP*.9*r,p,c,r*.2)
		"manual":
			for side in [-1.,1.]:
				poly(p,r,[0,-.53,.32*side,-.69,.93*side,-.69,.93*side,.55,.3*side,.55,0,.72],c)
			ln(p+Vector2.UP*r*.61,p+Vector2.DOWN*r*.8,INK,r*.13)
		"shop":
			box(Rect2(p+Vector2(-.75,-.41)*r,Vector2(1.5,1.17)*r),c,4)
			draw_arc(p+Vector2.UP*.4*r,.39*r,PI,TAU,16,c,.18*r,true)
			ln(p+Vector2(-.38,.18)*r,p+Vector2(.38,.18)*r,INK,r*.14)
			ln(p+Vector2(0,-.2)*r,p+Vector2(0,.56)*r,INK,r*.14)
