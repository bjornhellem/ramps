class_name Hud
extends Control
## Speed, points, abilities, the map, and messages over the picture.
var world: World
var view: Node3D
var notes: Array = []              # {text, sub, col, t, big}
var feed: Array = []               # {text, col, t}
var shown := {}                    # slot -> score as it counts up

func _init(w: World, v: Node3D) -> void:
	world = w
	view = v
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE

func say(t: String, sub := "", col := Ui.PALE, big := 1.0) -> void:
	notes = notes.filter(func(n): return n.t > 0.35)
	notes.append({text=t, sub=sub, col=col, t=1.7, big=big, age=0.0})
	if notes.size() > 3: notes.pop_front()

func tell(t: String, col := Ui.PALE) -> void:
	feed.append({text=t, col=col, t=5.0})
	if feed.size() > 5: feed.pop_front()

func _process(dt: float) -> void:
	for n in notes:
		n.t -= dt
		n.age += dt
	notes = notes.filter(func(n): return n.t > 0)
	for f in feed: f.t -= dt
	feed = feed.filter(func(f): return f.t > 0)
	for c in world.cars:
		var s: float = shown.get(c.slot, 0.0)
		shown[c.slot] = move_toward(s, c.score, maxf(60, absf(c.score - s) * 5) * dt)
	queue_redraw()

func text(p: Vector2, t: String, px: int, col: Color, where := HORIZONTAL_ALIGNMENT_LEFT, font: Font = null, wide := -1.0) -> void:
	var f := font if font else Ui.semi()
	if where != HORIZONTAL_ALIGNMENT_LEFT and wide < 0:
		var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		p.x -= w if where == HORIZONTAL_ALIGNMENT_RIGHT else w / 2
	draw_string_outline(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, wide, px, maxi(3, px / 6), Color(0.02, 0.05, 0.06, 0.75 * col.a))
	draw_string(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, wide, px, col)

func slab(r: Rect2, c: Color, lean := 0.2) -> void:
	var d := r.size.y * lean
	draw_colored_polygon(PackedVector2Array([r.position + Vector2(d, 0), r.position + Vector2(r.size.x + d, 0), r.end, r.position + Vector2(0, r.size.y)]), c)

static func th(n: int) -> String:
	return "%d%s" % [n, {1: "st", 2: "nd", 3: "rd"}.get(n, "th")]

static func clock(s: float) -> String:
	return "%d:%02d" % [int(s) / 60, int(s) % 60]

func color_of(c: Car) -> Color:
	return Defs.PAINTS[c.paint] if c.paint else Defs.CARS[c.kind].color

func _draw() -> void:
	var c: Car = view.focus
	if c == null: return
	names()
	var w := size.x
	var h := size.y
	var bold := Ui.bold()
	if not world.practice:
		# place, lap and time
		text(Vector2(34, 82), th(maxi(1, c.place)), 66, Ui.PALE if c.place > 1 else Ui.GOLD, 0, bold)
		var line := ""
		var camps := world.track.plats.filter(func(p): return p.check)
		match world.mode:
			0: line = "Camp %d of %d" % [camps.filter(func(p): return p.i <= c.reach).size() - 1, camps.size() - 1]
			1: line = "Jump, flip, collect rings"
			2: line = "%d left" % world.cars.filter(func(o): return not o.out).size()
		text(Vector2(38, 116), line, 22, Ui.SOFT)
		if world.mode == 0:
			text(Vector2(38, 142), "%s in points" % th(world.ranking().find(c) + 1), 18, Ui.GOLD if world.ranking()[0] == c else Ui.SOFT)
			var tw := bold.get_string_size(th(maxi(1, c.place)), HORIZONTAL_ALIGNMENT_LEFT, -1, 66).x
			text(Vector2(46 + tw, 80), "on the mountain", 18, Ui.SOFT)
		var t := (world.tick - World.START) / 60.0
		if world.limit > 0:
			var left := (world.limit - world.tick) / 60.0
			var last := world.mode == 2 and c.place == world.cars.filter(func(o): return not o.out).size()
			text(Vector2(w / 2, 58), ("%.1f" % left if left < 10 and left > 0 else clock(maxf(0, left))), 44, Color(1, 0.3, 0.2) if left < 10 or last else Ui.PALE, HORIZONTAL_ALIGNMENT_CENTER, bold)
			var what := "" if world.mode == 1 else ("Last place goes out" if world.mode == 2 else "Until the finish closes")
			if world.mode == 0 and world.cars.any(func(o): return o.done > 0): what = "Somebody is at the top: hurry"
			elif world.mode == 0: what = ""
			if last: what = "You are last!"
			text(Vector2(w / 2, 86), what, 18, Ui.SOFT, HORIZONTAL_ALIGNMENT_CENTER)
		elif t > 0: text(Vector2(w / 2, 50), clock(t), 30, Ui.PALE, HORIZONTAL_ALIGNMENT_CENTER, bold)
		# who is winning
		var y := 30.0
		var list := world.ranking()
		for i in list.size():
			var o: Car = list[i]
			var us := o == c
			slab(Rect2(w - 292, y, 262, 29), Color(Ui.HOT if us else Ui.DARK, 0.85 if us else 0.55))
			draw_rect(Rect2(w - 280, y + 7, 7, 15), color_of(o))
			var ink := Ui.DARK if us else (Ui.PALE if not o.out else Color(0.5, 0.55, 0.55))
			draw_string(Ui.semi(), Vector2(w - 264, y + 21), "%d  %s" % [i + 1, o.title], HORIZONTAL_ALIGNMENT_LEFT, 150, 17, ink)
			var pts := str(int(shown.get(o.slot, 0))) if world.mode != 2 else ("out" if o.out else "")
			var pw := bold.get_string_size(pts, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
			draw_string(bold, Vector2(w - 44 - pw, y + 21), pts, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, ink)
			y += 33
	# speed and tank
	var v := c.vel.length() * 3.6
	var o := Vector2(w - 150, h - 118)
	draw_arc(o, 88, 2.3, 7.1, 48, Color(Ui.DARK, 0.6), 17, true)
	var full := clampf(v / 230, 0, 1)
	draw_arc(o, 88, 2.3, lerpf(2.3, 7.1, full), 48, Ui.PALE.lerp(Ui.HOT, smoothstep(0.55, 0.9, full)), 9, true)
	text(o + Vector2(0, 14), str(int(v)), 52, Ui.PALE, HORIZONTAL_ALIGNMENT_CENTER, bold)
	text(o + Vector2(0, 40), "km/h", 17, Ui.SOFT, HORIZONTAL_ALIGNMENT_CENTER)
	var e := clampf(c.energy / c.full(), 0, 1)
	var blue := Color(0.25, 0.78, 1)
	slab(Rect2(w - 262, h - 52, 224, 20), Color(Ui.DARK, 0.7), 0.6)
	if e > 0.01: slab(Rect2(w - 259, h - 49, 218 * e, 14), blue if not c.boosting else Color(0.8, 0.97, 1), 0.6)
	text(Vector2(w - 268, h - 35), "Thrust  " + Controls.shown(Car.BOOST), 16, Ui.SOFT, HORIZONTAL_ALIGNMENT_RIGHT)
	# the flow: what the next jump is multiplied by
	if c.flow > 1:
		var k := clampf(c.flow_t / 6.5, 0, 1)
		text(Vector2(w - 262, h - 72), "x%.2f" % c.flow if fmod(c.flow, 0.5) else "x%.1f" % c.flow, 34, Ui.GOLD, HORIZONTAL_ALIGNMENT_RIGHT, bold)
		draw_rect(Rect2(w - 350, h - 66, 84 * k, 5), Ui.GOLD)
	# abilities
	var d: Dictionary = Defs.CARS[c.kind]
	power(Vector2(48, h - 132), Controls.shown(Car.A1), d.a1, c.cd1 / (d.a1c * c.def.cool), Ui.HOT)
	power(Vector2(48, h - 82), Controls.shown(Car.A2), d.a2, c.cd2 / (d.a2c * c.def.cool), Ui.HOT)
	if c.item: power(Vector2(48, h - 186), Controls.shown(Car.ITEM), Defs.ITEMS[c.item], 0.0, Ui.GOLD)
	ladder(Rect2(w - 66, 250, 10, h - 250 - 235), c)
	if c == world.me and c.falls >= Car.SKIP and c.falls < 99: text(Vector2(w / 2, h - 40), "Too hard? %s takes you to the next camp, without the points" % Controls.shown(Car.RESET), 19, Ui.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	# the jump we are in
	if c.air > 0.45 and c.fair and c.wreck <= 0:
		var far := Vector2(c.pos.x - c.from.x, c.pos.z - c.from.z).length()
		var turns := int(absf(c.flip) / (TAU * 0.8)) + int(absf(c.roll) / (TAU * 0.8))
		text(Vector2(w / 2, h - 120), "%d m" % far, 40, Ui.PALE, HORIZONTAL_ALIGNMENT_CENTER, bold)
		text(Vector2(w / 2, h - 92), "%d m up%s" % [maxf(0, c.top - c.from.y), "   %dx flip" % turns if turns else ""], 20, Ui.GOLD if turns else Ui.SOFT, HORIZONTAL_ALIGNMENT_CENTER)
	var y2 := h * 0.27
	for n in notes:
		var k := minf(1, n.t / 0.3)
		var pop := 1.0 + 0.5 * exp(-n.age * 14)
		var px := int(46 * n.big * pop)
		text(Vector2(w / 2, y2), n.text, px, Color(n.col, k), HORIZONTAL_ALIGNMENT_CENTER, bold)
		if n.sub: text(Vector2(w / 2, y2 + 30), n.sub, 21, Color(Ui.PALE, k), HORIZONTAL_ALIGNMENT_CENTER)
		y2 += 62 * n.big + (24 if n.sub else 0)
	var fy := 184.0
	for f in feed:
		text(Vector2(38, fy), f.text, 18, Color(f.col, minf(1, f.t)))
		fy += 26
	if c.wreck > 0 and not c.out:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.05, 0.06, clampf(1.3 - c.wreck, 0, 0.55)))
	if warn() and fmod(world.tick / 60.0, 0.4) < 0.25:
		text(Vector2(w / 2, 140), "Look out!", 34, Color(1, 0.3, 0.15), HORIZONTAL_ALIGNMENT_CENTER, bold)

func power(p: Vector2, key: String, name_: String, wait: float, col: Color) -> void:
	var kw := maxf(38, Ui.bold().get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 22)
	var on := wait <= 0
	slab(Rect2(p.x, p.y, 268, 40), Color(Ui.DARK, 0.62))
	if not on: slab(Rect2(p.x, p.y + 34, 268 * clampf(1 - wait, 0, 1), 6), Color(col, 0.8), 0.1)
	slab(Rect2(p.x, p.y, kw, 40), Color(col, 1.0) if on else Color(0.2, 0.27, 0.28, 0.9))
	draw_string(Ui.bold(), Vector2(p.x + 13, p.y + 27), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Ui.DARK if on else Ui.SOFT)
	draw_string(Ui.semi(), Vector2(p.x + kw + 16, p.y + 27), name_, HORIZONTAL_ALIGNMENT_LEFT, 268 - kw - 16, 19, Ui.PALE if on else Ui.SOFT)

## The whole climb from the bottom to the top, with the camps, and where everybody is.
func ladder(r: Rect2, us: Car) -> void:
	var last := float(world.track.plats.size() - 1)
	draw_rect(r.grow(4), Color(Ui.DARK, 0.6))
	draw_rect(Rect2(r.position.x, r.end.y - r.size.y * us.reach / last, r.size.x, r.size.y * us.reach / last), Color(Ui.HOT, 0.75))
	for p in world.track.plats:
		if p.check: draw_rect(Rect2(r.position.x - 4, r.end.y - r.size.y * p.i / last - 1, r.size.x + 8, 3), Ui.PALE)
	for c in world.cars:
		if c.out: continue
		var y := r.end.y - r.size.y * c.progress() / last
		var o := Vector2(r.position.x - 12, y)
		var k := 1.5 if c == us else 1.0
		draw_colored_polygon(PackedVector2Array([o + Vector2(4, 0), o + Vector2(-9 * k, -6 * k), o + Vector2(-9 * k, 6 * k)]), Ui.DARK)
		draw_colored_polygon(PackedVector2Array([o + Vector2(2, 0), o + Vector2(-7 * k, -4 * k), o + Vector2(-7 * k, 4 * k)]), Ui.HOT if c == us else color_of(c))

func names() -> void:
	var cam: Camera3D = view.cam
	for c in world.cars:
		if c == view.focus or c.out or c.wreck > 0: continue
		var p: Vector3 = view.cars[c.slot].node.position + Vector3(0, 2.3, 0)
		var far := cam.global_position.distance_to(p)
		if far > 80 or cam.is_position_behind(p): continue
		text(cam.unproject_position(p), c.title, int(clampf(400.0 / far, 12, 20)), Color(color_of(c).lerp(Color.WHITE, 0.45), clampf((80 - far) / 25, 0, 0.95)), HORIZONTAL_ALIGNMENT_CENTER)

## Something is about to hit us.
func warn() -> bool:
	var c: Car = view.focus
	if c.wreck > 0: return false
	for s in world.shots:
		if s.type == 1 and s.owner != c.slot and s.pos.distance_to(c.pos) < 45 and s.vel.normalized().dot((c.pos - s.pos).normalized()) > 0.9: return true
	for d in world.track.dangers:
		if d.type == "swing" and absi(d.at - c.at) <= 1:
			var p := world.track.swing(d, world.tick + 25)
			if p.distance_to(c.pos) < 5: return true
		elif d.type == "bombs":
			for k in Track.BOMBS:
				var x := world.track.bomb(k, world.tick)
				if x[1] > 0.1 and x[1] < 0.76 and x[0].distance_to(c.pos) < 5: return true
	return false
