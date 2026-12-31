class_name Track
extends Node3D
## A map as the simulation sees it: a climb from platform to platform, the land below, and the dangers.
## It is worked out from maps.gd in the same way on every computer; nothing here is drawn (see scenery.gd).
## Platforms that move or vanish follow the clock and are not in the physics engine: a guest has to look at them
## at several moments within one tick, when it drives its car again from an older state.
const CELL := 1.25
const N := 512                      # height samples along each side
const HALF := CELL * (N - 1) / 2.0
const REACH := 44.0
const DROP := 10.0                  # fall this far below the course and you start again

var def: Dictionary
## {i, pos (middle of the top), b, hx, hz, thick, kind, stage, check, move, time, off, blink, ice, pad, ramp}
var plats: Array[Dictionary] = []
var extras: Array[Dictionary] = []  # off the course: hard to reach, worth it
var live: Array[Dictionary] = []    # those that move or vanish
var stages: Array = []              # {name, first} for each obstacle
var land := PackedFloat32Array()
var dist := PackedFloat32Array()    # from each height sample to the course
var rings: Array = []               # {pos, dir, gold}
var things: Array = []              # logs lying in the way: {at, xf, r, len, z}
var crates: Array = []              # {pos}
var dangers: Array = []             # {type, at, pos, ...}
var trees: Array = []               # [pos, scale, turn]
var stones: Array = []
var body: StaticBody3D
var owners := PackedInt32Array()    # which platform each solid shape belongs to
var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var rough := FastNoiseLite.new()
var rows: Array = []
# the pen that draws the course
var pen := Vector3.ZERO
var heading := 0.0
var long := 0.0
var hard := 0.0
var stage := 0

func _init(map: int) -> void:
	def = Maps.ALL[map]
	rng.seed = def.seed
	noise.seed = def.seed
	noise.frequency = 0.0055
	noise.fractal_octaves = 4
	rough.seed = def.seed + 1
	rough.frequency = 0.05
	rough.fractal_octaves = 3
	course()
	shape()
	solid()
	scatter()

# --- the course -------------------------------------------------------------
## Which way the climb goes on from here: around the mountain, slowly inwards.
func onward() -> float:
	var r := Vector2(pen.x, pen.z).length()
	var want := lerpf(222, 62, clampf(long / 1750, 0, 1))
	var a := atan2(pen.z, pen.x)
	return a + PI / 2 + clampf((r - want) / 45, -0.7, 0.7)

static func look(a: float) -> Basis:           # a heading to a basis with -z along it
	return Basis.looking_at(Vector3(cos(a), 0, sin(a)), Vector3.UP)

## Adds a platform: `gap` metres from the last edge, `rise` metres up.
func add(kind: String, gap: float, rise: float, hx: float, hz: float, more := {}) -> Dictionary:
	heading = more.get("heading", onward() + more.get("turn", 0.0))
	# A turned platform has a corner that sticks back. Keep it from growing into the one before.
	if gap > 0 and plats: gap = maxf(gap, hx * absf(sin(wrapf(heading - plats[-1].turn, -PI, PI))) + 0.7)
	var d := Vector3(cos(heading), 0, sin(heading))
	var tilt: float = more.get("tilt", 0.0)
	var up := sin(tilt) * hz
	var p := {i=plats.size(), pos=pen + d * (gap + hz * cos(tilt)) + Vector3(0, rise + up, 0), b=look(heading) * Basis(Vector3.RIGHT, tilt), hx=hx, hz=hz, thick=1.6, kind=kind, stage=stage,
		check=false, move=Vector3.ZERO, time=0.0, off=0.0, blink=0.0, ice=false, pad=false, ramp=0.0, tilt=tilt, turn=heading}
	p.merge(more, true)
	plats.append(p)
	pen = p.pos + d * hz * cos(tilt) + Vector3(0, up, 0)
	long += gap + hz * 2
	if p.move != Vector3.ZERO or p.blink > 0: live.append(p)
	return p

func ring(p: Vector3, a: float, gold := false) -> void:
	rings.append({pos=p, dir=Vector3(cos(a), 0, sin(a)), gold=gold})

func camp() -> Dictionary:
	var p := add("camp", 4.0, 0.8, 6.5, 7.0, {check=true})
	for x in [-1.0, 1.0]: crates.append({pos=p.pos + p.b * Vector3(x * 4.6, 1.1, 1.0)})
	return p

func course() -> void:
	pen = Vector3(222, 24, 0)
	add("start", 0, 0, 8.5, 15, {check=true})
	stages.append({name="start", first=0})
	var list: Array = def.course
	for k in list.size():
		stage = k + 1
		hard = 0.12 if def.has("hidden") else clampf(0.1 + k / float(list.size()) * 0.9, 0, 1)
		stages.append({name=list[k][0], first=plats.size()})
		var from := plats.size()
		obstacle(list[k][0], list[k][1])
		if k + 1 in def.get("ice", []):
			for i in range(from, plats.size()): plats[i].ice = true
		if k < list.size() - 1: camp()
		if k % 3 == 1: bonus(plats[-1])
	stage = list.size() + 1
	stages.append({name="summit", first=plats.size()})
	add("summit", 4.0, 1.5, 10, 11, {check=true})
	if def.has("bombs"): dangers.append({type="bombs", at=0, pos=Vector3.ZERO, off=0.0})

func obstacle(what: String, many: int) -> void:
	var soar: float = 0.6 if def.has("flight") else 0.0      # landing from a flight takes a little more room
	var tight := lerpf(1.0, 0.74, hard)             # platforms shrink on the way up
	match what:
		"steps":      # hop from a standstill
			for k in many: add("rock", lerpf(3.0, 5.0, hard), rng.randf_range(1.5, 1.9) + hard * 0.4, 5.2 * tight, 5.0 * tight, {turn=rng.randf_range(-0.3, 0.3)})
		"wall":       # straight up: hop, then thrusters
			for k in many:
				add("rock", 1.0, lerpf(4.4, 5.6, hard), 6.0, 7.5 * tight)
				if k == many - 1: ring(plats[-1].pos + Vector3(0, 4.5, 0), heading)
		"jump":       # room to run, a ramp, and a long way over
			var a := add("runway", 3.0, 0.5, 6.0, 24, {ramp=3.2})
			var gap := lerpf(26, 38, hard)
			var d := Vector3(cos(heading), 0, sin(heading))
			ring(pen + d * gap * 0.35 + Vector3(0, 7.5, 0), heading)
			ring(pen + d * gap * 0.75 + Vector3(0, 6.5, 0), heading)
			add("runway", gap, -1.0, 7.0, 21, {heading=a.turn})
			ring(plats[-1].pos + Vector3(0, 5.0, 0) + d * 6, heading, true)       # for those who fly much too far
		"road":       # room to drive, with something in the way
			var bend := 1.0 if rng.randf() < 0.5 else -1.0
			for k in many:
				var p := add("road", 2.5 if k == 0 else -2.2, 0.4 if k == 0 else 0.0, 6.5, 11, {turn=bend * (0.3 if k % 4 < 2 else -0.3)})
				if k > 0:
					var half: bool = rng.randf() < 0.4
					var x := (3.4 * (1 if rng.randf() < 0.5 else -1)) if half else 0.0
					things.append({at=p.i, r=0.6, len=6.0 if half else 13.0, x=x, xf=Transform3D(p.b * Basis(Vector3.BACK, PI / 2), p.pos + p.b * Vector3(x, 0.35, -2.0))})
		"downhill":   # let it run, and off the end
			for k in many: add("road", 2.5 if k == 0 else -0.6, 0.0, 6.0, 15, {tilt=-lerpf(0.14, 0.2, hard)})
			add("runway", -0.6, 0.0, 6.0, 9, {heading=heading, ramp=2.2})
			var d := Vector3(cos(heading), 0, sin(heading))
			ring(pen + d * 13 + Vector3(0, 6, 0), heading)
			add("runway", lerpf(24, 32, hard), -2.0, 7.0, 20, {heading=heading})
		"cliff":      # the way on is far below
			add("runway", 3.0, 0.5, 6.0, 20, {ramp=3.0})
			var d := Vector3(cos(heading), 0, sin(heading))
			for x in [0.3, 0.75, 1.15]: ring(pen + d * 34 * x + Vector3(0, 7.5 - x * x * 11, 0), heading, x > 1)
			add("runway", 30, -lerpf(11, 15, hard), 8.0, 24, {heading=heading})
		"tables":     # one after the other, at full speed
			for k in many:
				add("runway", 3.0 if k == 0 else lerpf(9, 14, hard), 0.3 if k == 0 else 0.0, 5.0, 8.5, {turn=rng.randf_range(-0.08, 0.08)})
				if k % 2: ring(plats[-1].pos - Vector3(cos(heading), 0, sin(heading)) * 14 + Vector3(0, 3.6, 0), heading)
		"stones":     # small, and never straight ahead
			for k in many: add("rock", lerpf(4.0, 5.6, hard), rng.randf_range(0.5, 1.3), 4.3 * tight + soar, 4.3 * tight + soar, {turn=(0.75 if k % 2 else -0.75) * rng.randf_range(0.7, 1.15)})
		"beam":       # as wide as the car, almost
			for k in many: add("beam", 2.2, 0.5, lerpf(2.1, 1.65, hard) + soar, lerpf(8, 11, hard), {turn=(0.35 if k % 2 else -0.35) if many > 1 else 0.0, thick=1.2})
			if def.has("windy"): dangers.append({type="gust", at=plats[-1].i, pos=plats[-1].pos, off=rng.randf() * 5, dir=1.0 if rng.randf() < 0.5 else -1.0})
		"movers":     # slide from side to side
			for k in many:
				var p := add("raft", lerpf(4.5, 6.5, hard), 0.7, 4.8 * tight + soar, 4.8 * tight + soar, {time=lerpf(7.5, 5.8, hard), off=k * 1.7})
				p.move = p.b.x * lerpf(4.0, 6.5, hard)
				live.append(p)
		"lift":       # up and down, to a ledge nobody can hop to
			for k in many:
				add("raft", 2.5, 4.6, 4.8, 4.8, {move=Vector3(0, 4.6, 0), time=8.0, off=k * 2.0})
				add("rock", 2.5, 4.4, 5.5, 6.0)
		"blink":      # there, and then not
			for k in many: add("crystal", lerpf(3.8, 5.2, hard), 0.9, 4.6 * tight, 4.6 * tight, {blink=6.0, off=k * 1.5, thick=0.9})
		"spiral":     # a staircase that winds one way and then the other
			var a := onward()
			for k in many: add("rock", 2.6, 1.5 + hard * 0.4, 4.2, 4.0, {heading=a + 0.95 * sin((k + 1.0) / (many + 1.0) * TAU), spiral=true})
		"bounce":     # a mushroom that throws you to the next ledge
			for k in many:
				add("rock", 3.5, 0.6, 5.0, 5.0, {pad=true})
				add("rock", 3.5, lerpf(5.6, 7.0, hard), 5.5, 6.0)
				ring(plats[-1].pos + Vector3(0, 4.0, 0), heading)
		"geyser":
			for k in many:
				var p := add("rock", 3.5, 0.6, 5.0, 5.0)
				dangers.append({type="geyser", at=p.i, pos=p.pos, off=rng.randf() * 5})
				add("rock", 3.0, lerpf(7.5, 9.0, hard), 5.5, 6.0)
		"slope":      # steep, and hard to stand still on
			for k in many: add("rock", 3.0, 0.0, 4.8, 8.0, {tilt=lerpf(0.3, 0.42, hard)})
		"swing":      # a boulder on a rope sweeps the way
			for k in many:
				var p := add("beam", 2.5, 0.6, lerpf(3.4, 2.7, hard), 11, {thick=1.2})
				dangers.append({type="swing", at=p.i, pos=p.pos, off=rng.randf() * 6})

## A ledge off to the side, out of reach for a plain hop, with something nice on it.
func bonus(p: Dictionary) -> void:
	var s := 1.0 if rng.randf() < 0.5 else -1.0
	var e: Dictionary = p.duplicate()
	e.pos = p.pos + p.b * Vector3(s * 16.0, 0, 0) + Vector3(0, 7.0, 0)
	e.hx = 4.0
	e.hz = 4.0
	e.check = false
	e.kind = "rock"
	e.extra = true
	extras.append(e)
	rings.append({pos=e.pos + Vector3(0, 2.4, 0), dir=-p.b.x, gold=true})
	crates.append({pos=e.pos + Vector3(0, 1.1, 2.5)})

## Where a platform is at a moment.
func place(p: Dictionary, tick: float) -> Vector3:
	if p.move == Vector3.ZERO: return p.pos
	return p.pos + p.move * sin(TAU * (tick / 60.0 + p.off) / p.time)

func speed(p: Dictionary, tick: float) -> Vector3:
	if p.move == Vector3.ZERO: return Vector3.ZERO
	return p.move * cos(TAU * (tick / 60.0 + p.off) / p.time) * TAU / p.time

## 1 is solid, between 1 and 0 it is about to go, 0 is gone.
func there(p: Dictionary, tick: float) -> float:
	if p.blink <= 0: return 1.0
	var t: float = fposmod(tick / 60.0 + p.off, p.blink) / p.blink
	return 1.0 if t < 0.55 else (1.0 - (t - 0.55) / 0.2 * 0.7 if t < 0.75 else 0.0)

## A line against a platform that is not in the physics engine. Returns how far along it the hit is, or 2.
static func cross(p: Dictionary, at: Vector3, a: Vector3, b: Vector3) -> Array:
	var inv: Basis = p.b.transposed()
	var mid: Vector3 = at - p.b.y * p.thick * 0.5
	var o := inv * (a - mid)
	var d := inv * (b - a)
	var h := Vector3(p.hx, p.thick * 0.5, p.hz)
	var enter := -1.0
	var leave := 2.0
	var axis := -1
	for i in 3:
		if absf(d[i]) < 1e-6:
			if absf(o[i]) > h[i]: return [2.0]
			continue
		var t1 := (-h[i] - o[i]) / d[i]
		var t2 := (h[i] - o[i]) / d[i]
		if minf(t1, t2) > enter:
			enter = minf(t1, t2)
			axis = i
		leave = minf(leave, maxf(t1, t2))
	if enter > leave or enter < 0 or enter > 1 or axis < 0: return [2.0]
	var n := Vector3.ZERO
	n[axis] = -signf(d[axis])
	return [enter, p.b * n]

# --- the land ---------------------------------------------------------------
func shape() -> void:
	for p in plats + extras:
		var d: Vector3 = -p.b.z
		var steps := maxi(1, int(p.hz * 2 / 5))
		for k in steps + 1: mark(p.pos + d * lerpf(-p.hz, p.hz, k / float(steps)), p.hx)
	for i in plats.size() - 1:          # the gaps, too
		var a: Vector3 = plats[i].pos
		var b: Vector3 = plats[i + 1].pos
		if a.distance_to(b) > 40:
			for k in range(1, 8): mark(a.lerp(b, k / 8.0), 5.0)
	l_base = def.base
	l_amp = def.amp
	l_rim = def.rim
	l_flat = def.has("strata")
	rows.resize(N)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(row, N))
	for r in rows:
		land.append_array(r[0])
		dist.append_array(r[1])
	rows.clear()

## Everything from here to nature() runs on many threads at once, and may only use values with a fixed type: Godot
## prepares sums with other values the first time they run, and two threads doing that together crash the game.
var l_base := 0.0
var l_amp := 0.0
var l_rim := 0.0
var l_flat := false
var mark_at := PackedVector3Array()
var mark_r := PackedFloat32Array()

func mark(at: Vector3, r: float) -> void:
	mark_at.append(at)
	mark_r.append(r)

func row(j: int) -> void:
	var z := j * CELL - HALF
	var h := PackedFloat32Array()
	var near := PackedFloat32Array()
	h.resize(N)
	near.resize(N)
	near.fill(99)
	for x in N: h[x] = nature(x * CELL - HALF, z)
	for m in mark_at.size():
		var p := mark_at[m]
		var wide := mark_r[m]
		var dz := z - p.z
		if absf(dz) > REACH: continue
		var w := sqrt(REACH * REACH - dz * dz)
		for x in range(maxi(0, ceili((p.x - w + HALF) / CELL)), mini(N - 1, floori((p.x + w + HALF) / CELL)) + 1):
			var dx := x * CELL - HALF - p.x
			var d: float = maxf(0, sqrt(dx * dx + dz * dz) - wide)
			near[x] = minf(near[x], d)
			h[x] = minf(h[x], p.y - DROP - 1.5 + pow(maxf(0, d - 7), 1.45) * 0.5)
	for x in N: h[x] += rough.get_noise_2d(x * CELL, z) * 0.9
	rows[j] = [h, near]

func nature(x: float, z: float) -> float:
	var v := noise.get_noise_2d(x, z)
	var ridge := 1.0 - absf(noise.get_noise_2d(x + 900, z - 400)) * 2.4
	var out := maxf(absf(x), absf(z)) / HALF
	var r := sqrt(x * x + z * z)
	var h: float = l_base + v * l_amp * 1.4 + maxf(0, ridge) * l_amp * 0.5
	h += 78.0 * exp(-r * r / 6200.0) * (1.0 + v * 0.7)                       # the mountain in the middle
	h += l_rim * smoothstep(0.76, 1.0, out) * (0.75 + v * 0.8)
	if l_rim <= 0: h = lerpf(h, -9, smoothstep(0.82, 0.97, out))
	if l_flat: h = lerpf(h, snappedf(h, 9.0) + sin(h * 0.7) * 0.8, 0.75)       # flat-topped rocks
	return h

func height(x: float, z: float) -> float:
	var fx := clampf((x + HALF) / CELL, 0, N - 1.001)
	var fz := clampf((z + HALF) / CELL, 0, N - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var o := iz * N + ix
	return lerpf(lerpf(land[o], land[o + 1], fx - ix), lerpf(land[o + N], land[o + N + 1], fx - ix), fz - iz)

func normal(x: float, z: float) -> Vector3:
	return Vector3(height(x - 1.2, z) - height(x + 1.2, z), 2.4, height(x, z - 1.2) - height(x, z + 1.2)).normalized()

# --- everything solid -------------------------------------------------------
func solid() -> void:
	body = StaticBody3D.new()
	add_child(body)
	var h := HeightMapShape3D.new()
	h.map_width = N
	h.map_depth = N
	var small := land.duplicate()
	for i in small.size(): small[i] /= CELL
	h.map_data = small
	put(h, Transform3D(Basis.from_scale(Vector3.ONE * CELL), Vector3.ZERO), -1)
	for p in plats + extras:
		if p in live: continue
		var b := BoxShape3D.new()
		b.size = Vector3(p.hx * 2, p.thick, p.hz * 2)
		var id: int = p.i if not p.has("extra") else -2
		put(b, Transform3D(p.b, p.pos - p.b.y * p.thick * 0.5), id)
		if p.ramp > 0:
			var c := ConvexPolygonShape3D.new()
			c.points = ramp_points(p)
			put(c, Transform3D(p.b, p.pos), id)
		if p.kind in ["rock", "camp", "runway", "road", "start", "summit"] and p.tilt == 0:       # the pillar below
			var pillar := CylinderShape3D.new()
			pillar.radius = minf(p.hx, p.hz) * 0.72
			pillar.height = 22
			put(pillar, Transform3D(Basis.IDENTITY, p.pos - Vector3(0, 11 + p.thick, 0)), -1)

	for t in things:
		var log_ := CylinderShape3D.new()
		log_.radius = t.r
		log_.height = t.len
		put(log_, t.xf, t.at)

const RAMP := 15.0
## The ramp at the end of a runway: a bend made of flat pieces would shake the car, so it is one steady slope.
static func ramp_points(p: Dictionary) -> PackedVector3Array:
	var o := PackedVector3Array()
	var w: float = p.hx * 0.8
	for x in [-w, w]: o.append_array([Vector3(x, 0, -p.hz + RAMP), Vector3(x, 0, -p.hz), Vector3(x, p.ramp, -p.hz)])
	return o

func put(s: Shape3D, xf: Transform3D, id: int) -> void:
	var c := CollisionShape3D.new()
	c.shape = s
	c.transform = xf
	body.add_child(c)
	owners.append(id)

func scatter() -> void:
	var tries: int = {"pine": 5600, "snowpine": 4200, "birch": 3200, "cactus": 1700, "dead": 1300, "mushroom": 1500}[def.tree]
	var patch := FastNoiseLite.new()
	patch.seed = def.seed + 9
	patch.frequency = 0.012
	for k in tries + 900:
		var x := rng.randf_range(-HALF + 6, HALF - 6)
		var z := rng.randf_range(-HALF + 6, HALF - 6)
		var turn := rng.randf() * TAU
		var luck := rng.randf()
		var from := dist[int((z + HALF) / CELL) * N + int((x + HALF) / CELL)]
		var y := height(x, z)
		if k >= tries:
			var size := rng.randf_range(0.5, 1.2) * rng.randf_range(0.6, 3.0)
			if y > -3: stones.append([Vector3(x, y + size * 0.1, z), size, turn])
			continue
		if from < 7 or y < 1.2 or normal(x, z).y < 0.72 or patch.get_noise_2d(x, z) < -0.12 + luck * 0.2: continue
		trees.append([Vector3(x, y - 0.15, z), rng.randf_range(0.7, 1.35) * (1.0 if from > 14 else 0.7), turn])

# --- dangers: all of them follow the clock, so every computer sees the same --
func beat(d: Dictionary, tick: float, seconds: float) -> float:
	return fposmod(tick / 60.0 + d.off, seconds) / seconds

func swing(d: Dictionary, tick: float) -> Vector3:
	var a := sin((tick / 60.0 + d.off) * 1.55) * 1.0
	return d.pos + Vector3(0, 13.5, 0) + (plats[d.at].b.x * sin(a) + Vector3.DOWN * cos(a)) * 11.8

## -1 to 0: hissing, a warning. 0 to 1: blowing. Otherwise -2.
func geyser(d: Dictionary, tick: float) -> float:
	var t := beat(d, tick, 5.0) * 5.0
	if t < 1.3: return t / 1.3 - 1.0
	return (t - 1.3) / 1.2 if t < 2.5 else -2.0

func gust(d: Dictionary, tick: float) -> float:
	var t := beat(d, tick, 6.0) * 6.0
	return sin(clampf(t / 2.4, 0, 1) * PI) * d.dir

const BOMBS := 12
const BOMB_TIME := 150              # ticks; the first three quarters are the warning
func bomb(k: int, tick: float) -> Array:         # [place, time in its round 0 to 1]
	var shifted := int(tick) + k * 37
	var h := hash(Vector3i(k, shifted / BOMB_TIME, def.seed))
	var p := plats[h % plats.size()]
	if p.check or p.move != Vector3.ZERO or p.blink > 0: return [Vector3(0, -99, 0), 0.0]
	return [p.pos + p.b * Vector3(((h >> 12) % 100 / 50.0 - 1) * p.hx * 0.6, 0.1, ((h >> 20) % 100 / 50.0 - 1) * p.hz * 0.6), fposmod(tick + k * 37, BOMB_TIME) / BOMB_TIME]

## How far along the climb a car is: whole numbers are platforms.
func along(at: int, p: Vector3) -> float:
	if at >= plats.size() - 1: return at
	var a: Vector3 = plats[at].pos
	var b: Vector3 = plats[at + 1].pos
	return at + clampf((p - a).dot(b - a) / (b - a).length_squared(), 0, 0.95)

func camp_of(at: int) -> int:
	while at > 0 and not plats[at].check: at -= 1
	return at

func next_camp(at: int) -> int:
	at += 1
	while at < plats.size() - 1 and not plats[at].check: at += 1
	return mini(at, plats.size() - 1)
