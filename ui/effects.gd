extends "res://ui/paint.gd"
## Combat art drawn on top of the 3D stage. Positions are stored on the unit
## sphere, so bursts and trails stay attached to the world during a dash.

const Stage := preload("res://game/stage.gd")
const Sim := preload("res://game/simulation.gd")
const ORANGE := Color("ff7634")
const PLASMA := Color("ff65ed")
const CYAN := Color("2ee4ff")
const AMBER := Color("ffb52d")
const CREAM := Color("fff3a8")
const ROSE := Color("ff43ac")
const DURATIONS := {
	"hit": .17, "impact": .32, "break": .71, "gem": .64, "dash": Sim.DASH_TIME + .2,
	"magma_pop": .36, "ram": .24,
	"bubble_pop": Stage.RIPPLE_TIME, "tide_pop": Stage.RIPPLE_TIME,
	"bomb": .73, "death": .81, "barrage": .32, "ready": .29,
	"boss_defeated": 1.28, "boss_ready": .6,
	"upgrade": .97, "points": .92, "nuke": .97, "shield": .97, "shield_break": .6,
}

class Burst:
	var kind: String
	var pos: Vector3
	var dir: Vector3
	var value: int
	var age := 0.
	var duration: float
	var phase: float
	var text_at: Vector2
	var stamp: float

var stage: Stage
var run: Sim
var _bursts: Array[Burst] = []
var _free: Array[Burst] = []
var _muzzle := 0.
var _facing := Basis.IDENTITY
var _center := Stage.FOCUS
var _px := 1.
var _limb := 0.
var _chips := PackedVector2Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()
const GLINT := [Vector2(0,-1.3),Vector2(.22,-.27),Vector2(1,0),Vector2(.22,.23),
	Vector2(0,1.3),Vector2(-.22,.25),Vector2(-1,0),Vector2(-.22,-.27)]

func reset() -> void:
	_free.append_array(_bursts)
	_bursts.clear()
	_muzzle = 0.
	queue_redraw()

func on_event(id: String, pos: Vector3, value: int) -> void:
	if id == "shoot":
		_muzzle = .083
		return
	if not DURATIONS.has(id):
		return
	var point := run.frame.transposed() * pos
	if point.z < -.55:
		return
	# Multiple pellets can hit one rock in the same physics tick.
	if id == "hit" or id == "gem":
		for e in _bursts:
			if e.kind != id:
				continue
			if id == "hit" and e.age < .043 and e.pos.dot(pos) > .999:
				return
			if id == "gem" and e.age < .32:
				e.value += value
				e.age = 0.
				e.pos = pos
				return
	var event: Burst = Burst.new() if _free.is_empty() else _free.pop_back()
	event.age = 0.
	event.pos = pos
	event.dir = run.frame.x * run.heading.x - run.frame.y * run.heading.y
	event.kind = id
	event.phase = fmod(run.elapsed*23.4 + pos.x*13., TAU)
	event.stamp = run.elapsed
	event.value = value
	event.duration = DURATIONS[id]
	event.text_at = stage.cam.unproject_position(point * Stage.R)
	if id == "gem":
		event.text_at = _center + Vector2(-89. if run.heading.x > 0. else 45., -23.)
	_bursts.append(event)

func advance(dt: float) -> void:
	_muzzle = maxf(0., _muzzle-dt)
	for i in range(_bursts.size()-1,-1,-1):
		var e := _bursts[i]
		e.age += dt
		if e.age >= e.duration:
			_bursts.remove_at(i)
			if _free.size() < 96:
				_free.append(e)
	queue_redraw()

func _draw() -> void:
	if not stage or not run:
		return
	_facing = run.frame.transposed()
	_center = _project(Vector3.BACK)
	_px = stage.focal_px*Stage.R
	_limb = Stage.R/stage.cam.position.z
	for b in run.bodies:
		if b.action == "ram" and b.ram_left > 0.:
			_charge_path(b)
		elif b.shot == "magma" and b.age >= Sim.MAGMA_LIFE-Sim.MAGMA_FLASH:
			_magma_warning(_facing*b.pos,Sim.MAGMA_LIFE-b.age)
		if b.warning <= 0. and b.windup <= 0.:
			continue
		var n := _facing * b.pos
		if n.z < -.55:
			continue
		var scale_px := _px / (stage.cam.position.z - n.z*Stage.R)
		if b.windup > 0.:
			if b.family == Sim.ORIGINAL:
				_windup(b,n,scale_px)
			else:
				_family_cue(b,n,scale_px)
		elif b.rain:
			_rain_warning(b,n,b.radius*scale_px)
		elif b != run.boss:
			_warning(b, _project(n), b.radius*scale_px)
	if run.boss and not run.over:
		_boss_direction(_facing*run.boss.pos)
	for e in _bursts:
		_draw_burst(e)
	_flush_chips()
	if run.invulnerable > 0.:
		_shield()
	var row := 0
	for i in range(_bursts.size()-1,-1,-1):
		var e := _bursts[i]
		if e.kind == "break" or e.kind == "gem":
			_reward(e)
		elif REWARD_COLORS.has(e.kind):
			_pickup_label(e,row)
			row += 1
	if _muzzle > .001 and not run.over and run.dash_left <= 0.:
		var h := run.heading
		var radius := 15.*sqrt(_muzzle/.083)
		for side: float in [-1.,1.]:
			var p := _center + (h*.51 + h.orthogonal()*.535*side) * 32.
			sparkle(p, radius, SUN)
			sparkle(p, radius*.68, MILK)

func _project(n: Vector3) -> Vector2:
	return stage.cam.unproject_position(n * Stage.R)

func _flush_chips() -> void:
	if not _indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _indices, _chips, _colors)
		_chips.clear()
		_colors.clear()
		_indices.clear()

# Only project the remaining arc of this charge. The second warning starts
# at the first endpoint with a freshly locked tangent.
func _charge_path(b: Sim.Body) -> void:
	var start := _facing*b.pos
	var forward := _facing*b.dir
	var flank := start.cross(forward)
	var edge := flank*sin(b.radius)
	var offset := cos(b.radius)
	var strength := .8 if b.windup <= 0. else 1.
	var sections := ceili(b.ram_left/.037)
	var lines := PackedVector2Array()
	var a := start*offset + edge
	var c := start*offset - edge
	for i in range(1,sections+1):
		var angle := minf(.037*i,b.ram_left)
		var center := start*cos(angle) + forward*sin(angle)
		var u := center*offset + edge
		var v := center*offset - edge
		if maxf(u.z,v.z) > _limb:
			var p := _project(a)
			var q := _project(c)
			var r := _project(u)
			var s := _project(v)
			# Darken the grass without washing out the ship under the ribbon.
			var opacity := smoothstep(_limb,_limb+.24,center.z)*strength
			var fill := Color(.63,.16,.014,opacity*(.14+.15*smoothstep(.04,.22,angle)))
			if opacity > 0.:
				_chip(p,q,r,fill)
				_chip(r,q,s,fill)
			if i%2:
				if u.z > _limb:
					lines.append(p)
					lines.append(r)
				if v.z > _limb:
					lines.append(q)
					lines.append(s)
		a = u
		c = v
	_flush_chips()
	if lines.size() > 0:
		draw_multiline(lines,Color(INK,.73*strength),5.,true)
		draw_multiline(lines,Color(AMBER,strength),2.4,true)
	# Leave space on top of the ship and the charging enemy.
	var spacing := TAU/30.
	var angle := b.radius+.055+fposmod(run.elapsed*.51,spacing)
	while angle < b.ram_left-.02:
		var point := start*cos(angle)+forward*sin(angle)
		if point.z > _limb:
			var p := _project(point)
			var k := smoothstep(_limb,_limb+.28,point.z)*smoothstep(29.,55.,p.distance_to(_center))
			if k > .01:
				var back := start*cos(angle-.038)+forward*sin(angle-.038)
				var arrow := PackedVector2Array([_project(back+flank*.038),p,_project(back-flank*.038)])
				draw_polyline(arrow,Color(INK,.8*k),8.,true)
				draw_polyline(arrow,Color(CREAM,k),4.,true)
		angle += spacing

# Small circles on the shell. Clip at the tangent to the camera, before
# projecting: a screen-space circle here would lie about the danger area.
func _blast_ring(n: Vector3, radius: float, hue: Color, alpha: float, meter: float, fired := false) -> void:
	var r := sin(radius)
	var axis := Vector3.BACK.slide(n)
	var reach := r*axis.length()
	var center := n*cos(radius)
	if center.z+reach <= _limb:
		return
	var clipped := center.z-reach < _limb
	var limit := acos(clampf((_limb-center.z)/reach,-1.,1.)) if clipped else PI
	axis = axis.normalized() if reach > .00001 else Vector3.RIGHT
	var around := axis.cross(n)
	var p := _project(n)
	var contour := PackedVector2Array()
	var inner := PackedVector2Array()
	var steps := 36 if radius > .14 else 24
	for i in steps+1:
		var a := lerpf(-limit,limit,float(i)/steps)
		var q := _project(center+(axis*cos(a)+around*sin(a))*r)
		contour.append(q)
		if meter > .07:
			inner.append(p.lerp(q,meter))
	if not clipped:
		draw_colored_polygon(contour.slice(0,steps),Color(hue,(.52 if fired else .16)*alpha))
	draw_polyline(contour,Color(INK,.8*alpha),5.,true)
	draw_polyline(contour,Color(hue,alpha),2.8,true)
	if not inner.is_empty():
		draw_polyline(inner,Color(MILK,.84*alpha),2.,true)

func _magma_warning(n: Vector3, left: float) -> void:
	if n.z < _limb-sin(Sim.MAGMA_BLAST):
		return
	var k := smoothstep(_limb-.11,_limb+.14,n.z)
	var urgency := 1.-smoothstep(.0,.58,left)
	var flash := urgency*(.5+.5*cos(left*38.))
	_blast_ring(n,Sim.MAGMA_BLAST,AMBER.lerp(MILK,flash*.9),.98*k,clampf(left/Sim.MAGMA_FLASH,0.,.92))

func _family_cue(b: Sim.Body, n: Vector3, scale_px: float) -> void:
	var p := _project(n)
	var beetle := b.family == Sim.BEETLE
	var tint := AMBER if beetle else ROSE
	var progress := 1.-b.windup/maxf(.001,b.windup_total)
	var radius := b.radius*scale_px
	# Alternate the queen's arm jewels, then light the crown for the core.
	if b.action == "tide":
		var layer := -1
		for mark in run.bubbles:
			if mark.owner_uid == b.uid:
				layer = mark.tide_layer
				break
		if layer < 0:
			return
		var pearl := Vector3(0.,.37,.43)
		if layer != Sim.TIDE_EDGES.size()-2:
			pearl = Vector3(-.71 if layer%2==0 else .71,.11,.19)
		var source := stage.cam.unproject_position(stage.tyrant.to_global(pearl))
		var pulse := .5+.5*cos(run.elapsed*17.)
		arc(source,radius*(.16+.04*pulse),1.,MILK,2.)
		sparkle(source,radius*(.1+.11*pulse),MILK)
		return
	var ring := radius*(1.39-.29*progress)
	var alpha := .63+.37*progress
	arc(p,ring,1.,Color(INK,.7),5.)
	arc(p,ring,progress,Color(tint,alpha),3.)
	if b.action == "ram":
		return
	var count := 3 if b.action == "spiral" else (2 if b.action == "weave" else 1)
	for i in count:
		var angle := (.36 if i else -.36) if count == 2 else TAU*i/count
		var tangent := (_facing*b.dir).rotated(n,angle)
		var bearing := p.direction_to(_project(n+tangent*.16))
		var mark := p + bearing*ring
		disc(mark,2.+progress*2.,Color(MILK,alpha),tint,2.)
		if b.action == "spiral":
			var tip := mark+bearing*(10.+14.*progress)
			ln(mark,tip,INK,4.)
			ln(mark,tip,tint,2.)

func _boss_direction(n: Vector3) -> void:
	# An edge indicator helps find the boss again after crossing the globe.
	if n.z > -.24:
		return
	var d := Vector2(n.x,-n.y).normalized()
	if d == Vector2.ZERO:
		d = Vector2.UP
	var p := _center + d*(256.+4.*cos(run.elapsed*5.))
	var side := d.orthogonal()*12.
	var arrow := PackedVector2Array([p+14.*d,p-8.*d+side,p-3.*d,p-8.*d-side,p+14.*d])
	draw_polyline(arrow,INK,6.,true)
	draw_colored_polygon(arrow.slice(0,4),PINK)
	txt(p-30.*d,"BOSS",16,SUN,.5,5,counter)

func _rain_warning(b: Sim.Body, n: Vector3, radius: float) -> void:
	var p := _project(n)
	var left := b.warning
	var out := _center.direction_to(p)
	var distance := _center.distance_to(p)
	var tilt := .33*smoothstep(76.,350.,distance)
	var alpha := .38+.62*smoothstep(27.,65.,distance)
	var closing := 1.-left/Sim.RAIN_WARNING
	var r := radius*(1.08-.21*closing)
	var path := PackedVector2Array()
	for i in 7:
		var d := Vector2.UP.rotated(i*TAU/6.)*r
		path.append(p + d - out*d.dot(out)*tilt)
	var gold := Color("ffe448").lerp(MILK, smoothstep(.65,1.,closing))
	draw_colored_polygon(path.slice(0,6),Color(.35,.12,.05,.44*alpha))
	draw_polyline(path,Color(ORANGE,.47*alpha),10.,true)
	draw_polyline(path,Color(INK,.9*alpha),5.5,true)
	draw_polyline(path,Color(gold,alpha),3.,true)
	if left > .10:
		disc(p,2.6+1.7*closing,Color(MILK,alpha),Color(SUN,alpha),1.5)
	if left < Stage.RAIN_FALL and n.z > 0.:
		var fall := Stage.rain_fall(left)
		var head := stage.cam.unproject_position(n*(Stage.R+Stage.RAIN_HEIGHT*fall))
		var tail := head + out*(40.+68.*fall)
		var streak := PackedVector2Array([head+out*radius*.45,tail])
		var fade := alpha*smoothstep(.0,.08,left)*smoothstep(0.,.1,Stage.RAIN_FALL-left)
		draw_polyline_colors(streak,PackedColorArray([Color(ORANGE,.92*fade),Color(ORANGE,0.)]),11.,true)
		draw_polyline_colors(streak,PackedColorArray([Color(MILK,fade),Color(SUN,0.)]),3.,true)

func _windup(b: Sim.Body, n: Vector3, scale_px: float) -> void:
	var center := _project(n)
	var leader := b == run.boss
	var count := Sim.BOSS_COUNT if leader else Sim.BARRAGE_COUNT
	var progress := 1.-b.windup/(Sim.BOSS_WINDUP if leader else Sim.WINDUP_TIME)
	var r := b.radius*scale_px
	var ring := r*(1.32-.28*progress) if leader else r*(1.76-.57*progress)
	var alpha := .48 + .5*progress
	arc(center,ring,1., Color(INK,.78), 5.)
	arc(center,ring,progress, Color(PLASMA,alpha), 3.)
	for i in count:
		var tangent := (_facing*b.dir).rotated(n,TAU*i/count)
		var bearing := _project(n+tangent*.17)-center
		var point := center+bearing.normalized()*ring
		var to := point + bearing*(.13+.22*progress)
		ln(point,to,Color(INK,.85),4.)
		ln(point,to,Color(PLASMA,alpha),2.)
		disc(point,2.+progress*1.3,MILK,PLASMA,1.5)
	if not leader:
		sparkle(center, r*.42*progress, Color(MILK,alpha))

func _warning(b: Sim.Body, p: Vector2, radius: float) -> void:
	var left := b.warning
	var falling := left < .64
	var pulse := .5+.5*cos(left*17.)
	var r := maxf(31.,radius*1.13 + 9.)*(1.+.065*pulse)
	r *= 1.+.18*(1.-smoothstep(0.,.15,b.age))
	var hue := PLASMA if b.kind == "elite" else (PINK if b.kind == "spike" else ORANGE)
	var light := Color("91faff") if b.kind == "elite" else (Color("ffb6ce") if b.kind == "spike" else Color("ffe569"))
	if b.family == Sim.BEETLE:
		hue = ORANGE if b.kind == "elite" else AMBER
		light = CREAM
	elif b.family == Sim.TIDE:
		hue = ROSE if b.kind == "elite" else Color("986afa")
		light = Color("a3ffff")
	if b.glowing:
		hue = Color("ce70ff")
		light = Color("fff3ff")
	var path := PackedVector2Array()
	var meter := PackedVector2Array()
	var ratio := 6.*left/Sim.WARNING_TIME
	var outward := _center.direction_to(p)
	var tilt := smoothstep(86.,394.,p.distance_to(_center))*.38
	var stretch := 1.-tilt
	var axis_x := Vector2.RIGHT-outward*outward.x*tilt
	var axis_y := Vector2.DOWN-outward*outward.y*tilt
	var ellipse := Transform2D(axis_x,axis_y,p)
	# Foreshorten the hexagon at the limb but keep the glyph upright.
	for i in 7:
		var v := ellipse * (Vector2.UP.rotated(i*TAU/6.) * r)
		path.append(v)
		if i <= ratio:
			meter.append(v)
		elif i-1 < ratio:
			meter.append(path[i-1].lerp(v, ratio-(i-1)))
	if not falling:
		draw_colored_polygon(path.slice(0,6),Color(INK,.54))
		draw_colored_polygon(path.slice(0,6),Color(hue,.21+.22*pulse))
		# Keep the glyph readable at either edge on narrow phones.
		var glyph := minf(r*stretch,maxf(10.,(minf(p.y, size.y-p.y)+r*stretch-9.)*.79))
		var at := p.clamp(Vector2(.14,.56)*glyph+Vector2.ONE*3.,size-Vector2(.14,.51)*glyph-Vector2.ONE*3.)
		poly(at,glyph,[-.131,-.55,.131,-.55,.088,.12,-.088,.12],light,INK,2.)
		disc(at+Vector2.DOWN*.374*glyph, glyph*.127, light, INK, 2.)
	draw_polyline(path, Color(hue,.28),16.,true)
	draw_polyline(path, Color(INK,.87),10.,true)
	draw_polyline(path, hue,6.,true)
	if meter.size() > 1:
		draw_polyline(meter, light, 5.,true)
		disc(meter[-1],3.9,MILK)
	if falling:
		for i in 3:
			var d := Vector2.UP.rotated(i*TAU/3. + left*2.2)
			var t := d.orthogonal()
			var c := ellipse*(d*(r+6.+10.*left))
			draw_colored_polygon(PackedVector2Array([c,c+8.*d+6.*t,c+8.*d-6.*t]),light)

func _pickup_label(e: Burst, row: int) -> void:
	var t := e.age / e.duration
	var alpha := 1.-smoothstep(.64,1.,t)
	var words := ""
	match e.kind:
		"points": words = "+%d" % e.value
		"upgrade": words = "散弹 Lv.%d" % e.value
		"shield": words = "护盾 +1"
		"nuke": words = "核弹 +1"
	var tint: Color = REWARD_COLORS[e.kind]
	var q := _center - Vector2(0.,72.+30.*row+34.*sqrt(t))
	txt(q,words,24,Color(tint,alpha),.5,6)

func _reward(e: Burst) -> void:
	var t := e.age / e.duration
	var alpha := 1.-smoothstep(.62,1.,t)
	if e.kind == "gem":
		var q := e.text_at + Vector2(0.,-44.*t)
		if t < .78:
			gem(q,9.*minf(1.,(.8-t)*5.))
		txt(q+Vector2(12.,0.),"+"+str(e.value),20,Color(MINT,alpha),0.,5,counter)
	else:
		var q := e.text_at + Vector2(8.*sin(e.phase),-32.-48.*t)
		q.y = clampf(q.y,18.,size.y-20.)
		q.x = clampf(q.x,30.,size.x-30.)
		txt(q,"+"+str(e.value),21 if e.value > 20 else 17,Color(MILK,alpha),.5,5,counter)

func _draw_burst(e: Burst) -> void:
	var t := e.age / e.duration
	if REWARD_COLORS.has(e.kind):
		var tint: Color = REWARD_COLORS[e.kind]
		if t < .62:
			var u := t/.62
			arc(_center,24.+39.*sqrt(u),1.,Color(tint,.85*(1.-u)),3.)
			_spray(_center,u,76.,10,e.phase,tint)
		return
	match e.kind:
		"shield_break":
			arc(_center,47.+68.*sqrt(t),1.,Color(SKY,1.-t),5.)
			_spray(_center,t,141.,16,e.phase,CYAN)
			return
		"dash":
			_dash(e)
			return
		"death":
			_death(t)
			return
		"bomb":
			# Large wave is drawn on the shell. Keep the central flash short.
			if t < .39:
				_pop(_project(_facing*e.pos),46.+185.*t,t/.39,.23,PLASMA)
			return
		"ready":
			arc(_center,37.+16.*t,1.,Color(CYAN, .72*(1.-t)),2.)
			return
	var n := _facing*e.pos
	if n.z < -.55:
		return
	var p := _project(n)
	match e.kind:
		"hit":
			_spray(p, t, 39., 4, e.phase, SUN)
			if t < .98:
				sparkle(p,19.*(1.-t),MILK)
		"boss_ready":
			arc(p,84.+108.*sqrt(t),1.,Color(CYAN,.86*(1.-t)),8.*(1.-t))
			_spray(p,t,159.,16,e.phase,SKY)
		"boss_defeated":
			arc(p,74.+177.*sqrt(t),1.,Color(PLASMA,.9*(1.-t)),10.*(1.-t))
			_spray(p,t,211.,26,e.phase,SUN)
			for i in 5:
				var u := (t-i*.095)/.48
				if u >= 0. and u < 1.:
					var q := p+Vector2.UP.rotated(i*2.4+e.phase)*sin(i*1.43)*72.
					var tint := PLASMA if i%2 else ORANGE
					_pop(q,65.+26.*sqrt(u),u,e.phase+i,tint)
					_spray(q,u,111.,8,e.phase+i,tint)
		"bubble_pop", "tide_pop":
			if e.kind == "tide_pop" and e.value < Sim.TIDE_EDGES.size()-2:
				_tide_spray(e,t)
			elif n.z > _limb:
				var r: float = e.value*.001 if e.kind == "bubble_pop" else Sim.TIDE_EDGES[e.value]
				_spray(p,t,r*_px/(stage.cam.position.z-n.z*Stage.R)*1.23,13,e.phase,PLASMA)
		"magma_pop":
			var tint := AMBER
			var radius := e.value*.001
			var reach := radius*_px/(stage.cam.position.z-n.z*Stage.R)
			_blast_ring(n,radius,tint.lerp(MILK,.93*(1.-t)),1.-t,0.,true)
			if n.z > _limb:
				_spray(p,t,reach*1.24,11,e.phase,tint)
				if t < .5 and p.distance_to(_center)>36.:
					_pop(p,reach*.44,t*2.,e.phase,tint)
		"ram":
			var r := 69. if e.value == 1 else 42.
			arc(p,r+39.*t,1.,Color(AMBER,1.-t),5.*(1.-t)+.5)
			_spray(p,t,r*1.63,9,e.phase,ORANGE)
		"barrage":
			if e.value < Sim.BARRAGE_COUNT:
				var tint := ROSE if e.value == 3 else AMBER
				var r := 20.+6.*e.value
				arc(p,r+28.*sqrt(t),1.,Color(tint,.76*(1.-t)),3.*(1.-t)+.5)
				_spray(p,t,r+20.,5,e.phase,tint)
				return
			var start := 77. if e.value == Sim.BOSS_COUNT else 31.
			arc(p,start+44.*sqrt(t),1.,Color(PLASMA,.75*(1.-t)),6.*(1.-t)+.5)
			_spray(p,t,start+23.,8,e.phase,PLASMA)
		"impact":
			var small := e.value == 1
			arc(p,(16.+22.*sqrt(t)) if small else (33.+42.*sqrt(t)),1.,Color(SUN,.94*(1.-t)),5.*(1.-t))
			_spray(p,t,35. if small else 66.,4 if small else 7,e.phase,ORANGE)
		"gem":
			if t < .59:
				_spray(p,t/.59,38.,5,e.phase,MINT)
		"break":
			if t < .62:
				var u := t/.62
				var radius := 68. if e.value > 20 else 42.
				var tint := PLASMA if e.value == Sim.REWARDS.elite else (PINK if e.value == Sim.REWARDS.spike else ORANGE)
				_spray(p,u,radius,9,e.phase,tint)
				if u < .47:
					_pop(p,radius*(.48+.14*sin(u*PI/.47)),u/.47,e.phase,tint)

func _pop(p: Vector2, r: float, t: float, phase: float, tint: Color) -> void:
	var path := PackedVector2Array()
	for i in 16:
		var a := i*TAU/16. + phase + t*.26
		path.append(p+Vector2.UP.rotated(a)*r*(1. if i%2==0 else .52))
	draw_colored_polygon(path,Color(tint,1.-t))
	draw_circle(p,.49*r,Color(SUN,1.-t))
	sparkle(p,r*.69,Color(MILK,1.-t))

# Shards lift off the same latitude as the flash and drift with the world.
func _tide_spray(e: Burst, t: float) -> void:
	var inner: float = Sim.TIDE_EDGES[e.value+1]
	var outer: float = Sim.TIDE_EDGES[e.value]
	var count := roundi(outer*48.)
	var pole := Vector3.UP if absf(e.pos.y) < .99 else Vector3.RIGHT
	var axis := pole.slide(e.pos).normalized()
	var n := _facing*e.pos
	for i in count:
		var seed := .5+.5*sin(i*13.41+e.phase)
		var d := _facing*axis.rotated(e.pos,e.phase+(i+seed*.64)*TAU/count)
		var angle := lerpf(inner,outer,.23+.51*seed)+.14*t*seed
		var at := n*cos(angle)+d*sin(angle)
		if at.z < _limb:
			continue
		var p := _project(at*(1.+sin(PI*t)*(.04+.09*seed)))
		var fade := (1.-t)*smoothstep(24.,54.,p.distance_to(_center))
		var length := (6.+10.*seed)*fade
		if length < 1.:
			continue
		var dir := _project(at).direction_to(p).rotated(.44*sin(i*3.7+t*4.))
		var tip := p+dir*length
		var base := p-dir*length*.72
		var side := dir.orthogonal()*length*.26
		_chip(tip,p-side,base,Color(MILK,fade))
		_chip(tip,p+side,base,Color(PLASMA if i%2 else CYAN,fade))

func _spray(p: Vector2, t: float, reach: float, count: int, phase: float, tint: Color) -> void:
	var fade := 1.-t
	for i in count:
		var dir := Vector2.RIGHT.rotated(phase + i*TAU/count + .15*sin(i*11.))
		var q := p+dir*reach*(1.-.69*fade*fade)*(.91+.21*cos(phase+i*7.))
		var width := reach*.073*sqrt(fade)
		if width < .45:
			continue
		if i%3 == 0:
			var first := _chips.size()
			var white := Color(MILK,fade)
			_chips.append(q)
			_colors.append(white)
			for j in GLINT.size():
				_chips.append(q + GLINT[j]*(width*2.))
				_colors.append(white)
				_indices.append(first)
				_indices.append(first+1+j)
				_indices.append(first+1+(j+1)%8)
		else:
			var u := dir.rotated(t*(1.4 if i%2 else -1.2))
			var v := u.orthogonal()*width
			var tip := q+u*width*2.
			var tail := q-u*width*1.32
			_chip(tip,q-v,tail,Color(tint,fade))
			_chip(tip,q+v,tail,Color(tint.lerp(MILK,.81),fade))

func _chip(a: Vector2, b: Vector2, c: Vector2, color: Color) -> void:
	var first := _chips.size()
	_chips.append(a)
	_chips.append(b)
	_chips.append(c)
	for i in 3:
		_colors.append(color)
		_indices.append(first+i)

func _death(t: float) -> void:
	var tint := PINK
	var fade := (1.-t)*(1.-t)
	var r := 24. + 635.*(1.-pow(1.-t,1.6))
	draw_rect(Rect2(Vector2.ZERO,size),Color(tint,.29*fade))
	arc(_center,r,1.,Color(tint,fade),27.*fade+1.)
	arc(_center,r+9.*fade,1.,Color(MILK,1.-t),6.*fade+1.)
	arc(_center,r*.82,1.,Color(tint,fade),5.*fade+1.)
	for i in 16:
		var d := Vector2.UP.rotated(i*TAU/16.)
		var q := _center+d*r
		ln(q-d*r*(.13+.07*cos(i*5.)),q,Color(MILK,fade),4.*fade+1.)
	_spray(_center,t,188.,17,.5,tint)
	if t < .36:
		_pop(_center,73.+92.*t,t/.36,.28,tint)

func _dash(e: Burst) -> void:
	# Follow the roll of each nozzle on the same eased arc as the ship.
	var age := run.elapsed-e.stamp
	var last := minf(age,Sim.DASH_TIME)
	var first := maxf(0.,age-.34)
	if first >= last or age <= .0:
		return
	var fade := 1.-smoothstep(Sim.DASH_TIME-.06,Sim.DASH_TIME+.19,age)
	var right := e.dir.cross(e.pos)
	for side: float in [-1.,1.]:
		var jet := PackedVector2Array()
		var glow := PackedColorArray()
		var core := PackedColorArray()
		var mist := PackedColorArray()
		for i in 19:
			var u := i/18.
			var seconds := lerpf(first,last,u)
			var a := Sim.dash_arc(seconds)-.074
			var spin := TAU*smoothstep(0.,1.,seconds/Sim.DASH_TIME)
			var normal := e.pos*cos(a) + e.dir*sin(a)
			var n := normal*(1. - side*.034*sin(spin)) + right*side*.034*cos(spin)
			jet.append(_project(_facing*n))
			glow.append(Color(CYAN,.64*fade*u))
			core.append(Color(MILK,.97*fade*u))
			mist.append(Color(SKY,.18*fade*u))
		draw_polyline_colors(jet,mist,32.,true)
		draw_polyline_colors(jet,glow,11.,true)
		draw_polyline_colors(jet,core,3.3,true)
	if run.dash_left > 0.:
		var h := run.heading
		draw_arc(_center,40.,h.angle()-1.2,h.angle()+1.2,29,Color(CYAN,fade),4.,true)
		draw_arc(_center,45.,h.angle()-.84,h.angle()+.84,28,Color(MILK,fade),2.,true)
		for i in 24:
			var lateral := h.orthogonal()*(1. if i%2 else -1.)
			var q := _center + lateral*(68.+390.*absf(sin(i*8.))) + h*(fposmod(726.+143.*i-age*1360.,870.)-363.)
			var alpha := fade*(.17+.28*absf(cos(8.*i+age*15.)))
			ln(q,q-h*(43.+float(i%5)*23.),Color(SKY if i%3 else MILK,alpha),1.7)

func _shield() -> void:
	var r := 44. + 2.*sin(run.elapsed*7.)
	var alpha := smoothstep(0.,.4,run.invulnerable)
	disc(_center,r,Color(CYAN,.12*alpha))
	arc(_center,r,1.,Color(INK,.56*alpha),4.5)
	arc(_center,r,1.,Color(MINT,.84*alpha),2.6)
	for i in 3:
		var a := run.elapsed*1.93+i*TAU/3.
		draw_arc(_center,r+4.,a,a+1.38,23,Color(SKY,alpha),2.5,true)
		sparkle(_center + Vector2.RIGHT.rotated(a)*r,5.,Color(MILK,alpha))
