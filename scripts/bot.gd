class_name Bot
extends RefCounted
## Climbs: stops, turns, waits for the right moment, hops, and steers the flight to the next platform.
## The skill decides how patient, how exact and how showy it is.
var skill := 1
var trick := 0.0
var trick_way := 1.0
var show := 0.0
var showed := -1
var wait := 1.0
var pause := 0.0
var hop := 0.0
var leap := false                # in the air because it wanted to be
var why := ""                     # for tests
var low := false                 # only over a log
var gentle := false              # hop straight up, without gas
var slip := Vector3.ZERO         # how far off it aims
var aimed := -1
var stuck := 0.0
var rng := RandomNumberGenerator.new()

func _init(s: int, seed_: int) -> void:
	skill = s
	rng.seed = seed_

func think(c: Car, w: World, dt: float) -> Array:
	var t := c.track
	var bits := 0
	var v := c.vel.length()
	wait -= dt
	hop -= dt
	pause -= dt
	stuck += dt
	if c.at >= t.plats.size() - 1: return [0, 0.0, 0.0]
	if aimed != c.at:
		aimed = c.at
		stuck = 0
		var off: float = [1.5, 1.0, 0.55, 0.25][skill]
		slip = Vector3(rng.randf_range(-off, off), 0, rng.randf_range(-off, off))
		pause = rng.randf_range(0.0, [1.1, 0.6, 0.3, 0.1][skill])
	if c.falls >= Car.SKIP and rng.randf() < 0.05: return [Car.RESET, 0.0, 0.0]
	if stuck > 24:
		stuck = 0
		return [Car.RESET, 0.0, 0.0]
	var p := t.plats[c.at]
	var q := t.plats[c.at + 1]
	var goal := t.place(q, w.tick + 45) + slip * minf(1, q.hx / 5)
	var qd: Vector3 = -q.b.z
	goal -= qd * maxf(0, q.hz - 5.0)             # a little way in from the near edge
	if q.tilt != 0: goal += Vector3(0, 0, 0)
	var to := goal - c.pos
	var fwd := -Basis(c.rot).z
	var flat := Vector3(to.x, 0, to.z)
	var angle := Vector3(fwd.x, 0, fwd.z).signed_angle_to(flat, Vector3.UP) if flat.length() > 0.3 else 0.0
	var jets: bool = t.def.has("flight")
	if c.grounded == 0: return fly(c, w, p, q, dt) if not jets else pilot(c, w, p, q, dt)
	if hop <= 0:
		leap = false
		low = false
	trick = 0
	var steer := clampf(-angle * 2.6, -1, 1)
	var ground := t.place(p, w.tick)
	var way := flat.normalized()
	var edge: float = to_edge(p, ground, c.pos, way) - c.def.body.z - 0.3
	var over := to_edge(q, t.place(q, w.tick + 45), c.pos, -way, true)          # where the next one begins
	var gap: float = flat.length() - over - edge - c.def.body.z
	var rise: float = goal.y - c.pos.y + c.def.wheel + 0.2
	if wait <= 0:
		wait = rng.randf_range(0.6, 1.8) * (4 - skill) / 2.0
		bits |= powers(c, w)
	if hop > 0: leap = true
	if hop > 0 and jets: return [bits | Car.BOOST, 0.0, -1.0]
	if hop > 0: return [bits | Car.HOP | (Car.BOOST if show > 0 else 0), 0.0, 0.0 if show > 0 or gentle else 1.0]
	# a little something for the crowd
	if not jets and p.check and showed != c.at and c.at > 0 and v < 3 and c.energy > c.def.tank * 0.95:
		showed = c.at
		if rng.randf() < 0.22 * skill:
			show = 2.0
			hop = 0.3
			return [bits | Car.HOP | Car.BOOST, 0.0, 0.0]
	show = 0
	gentle = false
	# a log in the way
	for o in t.things:
		if o.at == p.i or o.at == q.i:
			var d: Vector3 = o.xf.origin - c.pos
			var in_front := d.dot(way)
			if in_front > 0 and in_front < (2.6 + v * 0.2 if not jets else 3.5 + v * 0.45) and absf(d.dot(way.cross(Vector3.UP))) < o.len / 2 + 1.5:
				hop = 0.16 if not jets else 0.32
				low = jets
	if jets and c.energy > c.full() * (0.3 if c.grounded < 3 else 0.7) and gap > 0.5 and c.grounded >= 2 and (edge < -0.8 and v < 6 or p.blink > 0 and c.energy > 45 and t.there(p, w.tick + 25) <= 0):      # hanging over the edge: up and away
		hop = 0.35
		leap = true
		return [bits | Car.BOOST, steer, -1.0]
	# along a beam to its end before anything else: the sides are close
	if p.kind == "beam" and hop <= 0 and not t.dangers.any(func(d): return d.type == "swing" and d.at == p.i):
		var r: Vector3 = p.b.transposed() * (c.pos - ground)
		if -r.z < p.hz - 3.2 and absf(r.x) < p.hx + 0.5:
			var d: Vector3 = p.b * Vector3(-r.x, 0, -maxf(3.5, p.hz - 1.0 + r.z) if absf(r.x) < 0.8 else -4.0)
			var a := Vector3(fwd.x, 0, fwd.z).signed_angle_to(Vector3(d.x, 0, d.z), Vector3.UP)
			why = "beam %.2f" % a
			if absf(a) > 0.5 and v < 3: return [bits | Car.DRIFT, clampf(-a * 2.6, -1, 1), 0.0]
			return [bits, clampf(-a * 2.6, -1, 1), 1.0 if v < 4.5 else (-1.0 if v > 7 else 0.0)]
	# joined together: just drive
	if gap < 1.5 and rise < 0.9 and p.kind != "beam" and q.kind != "beam" and not (jets and (p.kind == "rock" or q.kind == "rock")):
		var fast: float = [10.0, 13.0, 15.0, 17.0][skill] * clampf(1.15 - absf(angle) * 1.6, 0.45, 1.0)
		if absf(angle) > 0.8 and v > 7: return [bits, steer, -1.0]
		var icy: bool = p.ice or q.ice           # braking takes twice as long there
		if icy: fast = minf(fast, 11.0)
		return [bits, steer, 1.0 if v < fast else (-1.0 if icy and v > fast + 2 else 0.0)]
	# turn on the spot first
	why = "turn %.2f edge %.1f gap %.1f rise %.1f" % [angle, edge, gap, rise]
	if absf(angle) > 0.16 and stuck > 2.5 and fmod(stuck, 2.5) < 0.6 and v < 2.5: return [bits, 0.0, -0.7]      # the bumper is against something
	if absf(angle) > 0.16 and edge < 9 and v < 4: return [bits | Car.DRIFT, steer, 0.0]
	if absf(angle) > 0.35 and edge < 12: return [bits | (Car.DRIFT if v < 9 else 0), steer, -1.0 if v > 3 else 0.0]
	if p.ramp > 0:            # everything it has
		if c.kind == 5 and edge < 9 and edge > 3 and gap > 28 and c.vel.dot(way) < 25: bits |= Car.A1
		return [bits | (Car.BOOST if not jets and edge < 26 and c.vel.dot(way) < 33 else 0), steer, 1.0]
	if p.pad:                 # onto the mushroom
		var m: Vector3 = p.pos - c.pos
		var a := Vector3(fwd.x, 0, fwd.z).signed_angle_to(Vector3(m.x, 0, m.z), Vector3.UP)
		if absf(a) > 2.0: return [bits, 0.0, -0.5]
		return [bits, clampf(-a * 2.5, -1, 1), 0.6 if v < 4 else 0.0]
	var lift: float = c.def.hop * 1.2
	var g := Defs.G
	var need_jet: bool = rise > lift * lift / (2 * g) * 0.8 or gap > 9
	var air: float = (lift + sqrt(maxf(0, lift * lift - 2 * g * minf(rise, lift * lift / (2 * g))))) / g + (0.7 if need_jet else 0.0)
	if jets:
		need_jet = true
		air = 1.0 + gap * 0.05
	var geyser := false
	for d in t.dangers:
		if d.type == "geyser" and d.at == p.i:
			geyser = true
			var m: Vector3 = d.pos - c.pos
			m.y = 0
			if m.length() > 2.0:
				var a := Vector3(fwd.x, 0, fwd.z).signed_angle_to(m, Vector3.UP)
				var s := c.vel.dot(fwd)
				if absf(a) < 1.6: return [bits, clampf(-a * 2.5, -1, 1), 0.5 if s < 3.5 else -1.0]
				return [bits, clampf(a * 2.5, -1, 1) if s < 0 else 0.0, -0.6 if s > -3.5 else 0.3]
	if geyser: return [bits | (Car.DRIFT if v < 2 else 0), steer if absf(angle) > 0.1 else 0.0, 0.0]
	why = "wait " + why
	if not clear(c.pos, t, p, q, w.tick, air, rise) or pause > 0 or (need_jet and c.energy < c.full() * 0.93):
		if edge < 0.2 and v < 2: return [bits, 0.0, -0.4]          # back from the edge, handbrake off
		return [bits | Car.DRIFT, 0.0, 0.0]
	why = "go " + why
	var pace := clampf((gap + 4.5) / air, 3.0, 16.0)
	var wall: bool = rise > 3.2 and gap < 3.6      # straight up from close by
	if wall: pace = 2.5
	if jets:
		var face: float = flat.length() - over - c.def.body.z - 0.3
		if wall: pace = 3.0 if face > 5.5 else 0.0       # stop, then straight up
		if wall and face < 5.5 and v > 0.7: return [bits | Car.DRIFT, 0.0, 0.0]
		if edge < 2.4 + v * 0.22 or face < (5.5 if wall else (4.5 if rise > 1.2 else 1.5)):
			hop = 0.35
			leap = true
			if c.kind == 4 and rise > 2.8: bits |= Car.A1        # legs first, thrust after
			return [bits | Car.BOOST, steer, -1.0]
	if minf(edge, flat.length() - over - c.def.body.z - 0.3) < (1.7 if wall else 0.6 + v * 0.07):
		gentle = wall
		hop = 0.24
		return [bits | Car.HOP, steer, 0.0 if wall else 1.0]
	var gas := 1.0 if v < pace else (-1.0 if v > pace + 2 else 0.0)
	return [bits, steer, gas if v > 1 or pace > 4 else 0.5]

## How far it is from `at` to the edge of a platform, going `way`.
static func to_edge(p: Dictionary, mid: Vector3, at: Vector3, way: Vector3, from_middle := false) -> float:
	var o: Vector3 = Vector3.ZERO if from_middle else p.b.transposed() * (at - mid)
	if from_middle: o.z = maxf(0, p.hz - 5.0)
	var d: Vector3 = p.b.transposed() * way
	var x: float = (p.hx - o.x * signf(d.x)) / maxf(absf(d.x), 0.001)
	var z: float = (p.hz - o.z * signf(d.z)) / maxf(absf(d.z), 0.001)
	return minf(x, z)

## Is this a good moment to go?
func clear(at: Vector3, t: Track, p: Dictionary, q: Dictionary, tick: int, air: float, rise: float) -> bool:
	var then := tick + air * 60
	if q.blink > 0 and (t.there(q, then) < 1 or t.there(q, then + 50) <= 0): return false
	if q.move.y != 0 and t.place(q, then).y - p.pos.y > 1.2: return false
	if p.move.y != 0 and rise > 1.6: return false
	for d in t.dangers:
		if d.type == "swing" and d.at == p.i and skill > 0:       # the boulder crosses the middle of this one
			var left: float = (at - p.pos).dot(p.b.z)
			if left > 4.0 and left < 9:
				for k in 4:
					if absf((t.swing(d, tick + left / 7.0 * 60 + k * 14 - 18) - d.pos).dot(p.b.x)) < 4.2: return false
		elif d.type == "gust" and absi(d.at - q.i) <= 1 and skill > 0:
			if absf(t.gust(d, tick + 10)) > 0.15 or absf(t.gust(d, then)) > 0.3: return false
	return true

func fly(c: Car, w: World, p: Dictionary, q: Dictionary, dt: float) -> Array:
	var bits := Car.HOP if hop > 0 else 0
	var g := Defs.G
	why = "fly"
	# just set down, or bumped: wait for the ground
	var home := c.track.place(p, w.tick)
	if c.air < 0.04 and hop <= 0: leap = false
	if hop <= 0 and not leap and show <= 0:
		if to_edge(p, home, c.pos, Vector3(c.vel.x, 0, c.vel.z).normalized() if c.vel.length() > 0.5 else -p.b.z) > 0 and p.ramp == 0 and not p.pad and c.pos.y - home.y < 3.5:
			return [0, 0.0, 0.0]
		leap = true
	# already beyond it: the one after that
	for k in 2:
		if q.i + 1 >= c.track.plats.size() or q.move != Vector3.ZERO: break
		if (c.pos - q.pos).dot(-q.b.z) < q.hz - 1.5: break
		q = c.track.plats[q.i + 1]
	if show > 0:
		show -= dt
		if show > 1.35: return [bits | Car.HOP | Car.BOOST, 0.0, 0.0]
		if show > 1.35 - 1.02 / c.def.air: return [Car.DRIFT, 0.0, 1.0]
		return [0, 0.0, 0.0]
	# where will it be when we come down?
	var qd: Vector3 = -q.b.z
	var guess := 0.5
	var goal := Vector3.ZERO
	for i in 2:
		goal = c.track.place(q, w.tick + guess * 60) + slip * minf(1, q.hx / 5)
		var h: float = goal.y + c.def.wheel + 0.35 - c.pos.y
		guess = clampf((c.vel.y + sqrt(maxf(0, c.vel.y * c.vel.y - 2 * g * h))) / g, 0.1, 3)
	# anywhere along a long one will do
	var rel := (c.pos + c.vel * guess - goal).dot(qd)
	goal += qd * clampf(rel, -maxf(0, q.hz - 5.0), 0.0 if q.hz > 15 else maxf(0, q.hz - 5.0))       # with room left to brake
	var to := goal - c.pos
	var fwd := -Basis(c.rot).z
	var flat := Vector3(to.x, 0, to.z)
	var angle := Vector3(fwd.x, 0, fwd.z).signed_angle_to(flat, Vector3.UP) if flat.length() > 0.3 else 0.0
	var up: float = to.y + c.def.wheel + 0.35       # how much higher the wheels must be
	var room := c.vel.y * c.vel.y - 2 * g * up
	var short := room < 1.0
	var t := (c.vel.y + sqrt(maxf(0, room))) / g
	var way := flat.normalized()
	var speed := c.vel.dot(way)
	var need := flat.length() / maxf(t, 0.25)
	# far to go and time to spare: a trick
	if trick <= 0 and t > 1.5 / c.def.air and c.air > 0.1 and c.air < 0.35 and p.ramp > 0 and not short and rng.randf() < 0.03 + 0.05 * skill:
		trick = 1.03 / c.def.air
		trick_way = 1.0 if rng.randf() < 0.5 else -1.0
	if trick > 0:
		trick -= dt
		return [Car.DRIFT | (Car.BOOST if need > speed + 2 else 0), 0.0, trick_way]
	var gas := clampf((need - speed) * 0.6, -1, 1)
	if absf(angle) > 1.2: gas = -0.4 if absf(angle) > 2.2 and speed > -4 else 0.0
	var wall: float = flat.length() - to_edge(q, goal, c.pos, -way, true) - c.def.body.z
	if up > 0 and wall < 1.6: gas = 0.0 if speed < 0.5 else -1.0
	if wall < -0.6 and up < 0.8:               # about to land
		var fast := c.vel.dot(way)
		return [0, 0.0, -1.0 if fast > 8 and flat.length() < 4 else 0.0]
	# going too far, or already past it: turn nothing, just brake
	var past := (c.pos + c.vel * minf(guess, t) - goal).dot(Vector3(c.vel.x, 0, c.vel.z).normalized())
	if absf(angle) > 1.0 and flat.length() < 14 and c.vel.dot(fwd) > 2:
		return [bits | (Car.BOOST if short else 0), 0.0, -1.0]
	if past > 1.5 and c.vel.dot(fwd) > 2: gas = -1.0
	why = "fly q%d up %.1f flat %.1f need %.1f speed %.1f ang %.1f wall %.1f %s" % [q.i, up, flat.length(), need, speed, angle, wall, "short" if short else ""]
	if short or (need > speed + 5 and absf(angle) < 0.8): bits |= Car.BOOST
	if c.vel.y < 0 and up > -0.5 and wall > -0.6: bits |= Car.BOOST
	if c.kind == 0 and c.vel.y < 2 and (short or need > speed + 4): bits |= Car.A1
	if c.kind == 2 and c.vel.y < 0 and need > speed + 6 and up < 0 and wall > 6: bits |= Car.A1
	return [bits, clampf(-angle * 2.0, -1, 1) if flat.length() > 2.5 else 0.0, gas]

## Flying where the thrusters push along the nose: height first, then distance, then brake with the belly.
func pilot(c: Car, w: World, p: Dictionary, q: Dictionary, dt: float) -> Array:
	var g := Defs.G
	why = "pilot"
	var home := c.track.place(p, w.tick)
	if hop <= 0 and not leap:
		if to_edge(p, home, c.pos, Vector3(c.vel.x, 0, c.vel.z).normalized() if c.vel.length() > 0.5 else -p.b.z) > 0 and p.ramp == 0 and not p.pad and c.pos.y - home.y < 3.5: return [0, 0.0, 0.0]
		leap = true
	if low:
		var d: Vector3 = q.pos - c.pos
		var f := -Basis(c.rot).z
		var turn := Vector3(f.x, 0, f.z).signed_angle_to(Vector3(d.x, 0, d.z), Vector3.UP)
		return [Car.BOOST if hop > 0 else 0, clampf(-turn * 1.5, -1, 1), -0.6 if hop > 0 else 0.0]
	for k in 2:
		if q.i + 1 >= c.track.plats.size() or q.move != Vector3.ZERO: break
		if (c.pos - q.pos).dot(-q.b.z) < q.hz - 1.5: break
		q = c.track.plats[q.i + 1]
	var qd: Vector3 = -q.b.z
	var guess := 0.5
	var goal := Vector3.ZERO
	for i in 2:
		goal = c.track.place(q, w.tick + guess * 60) + slip * minf(1, q.hx / 5)
		var h: float = goal.y + c.def.wheel + 0.35 - c.pos.y
		guess = clampf((c.vel.y + sqrt(maxf(0, c.vel.y * c.vel.y - 2 * g * h))) / g, 0.1, 3)
	var rel := (c.pos + c.vel * guess - goal).dot(qd)
	goal += qd * clampf(rel, -maxf(0, q.hz - 4.0), 0.0 if q.hz > 6 else 0.5)
	var to := goal - c.pos
	var fwd := -Basis(c.rot).z
	var flat := Vector3(to.x, 0, to.z)
	var angle := Vector3(fwd.x, 0, fwd.z).signed_angle_to(flat, Vector3.UP) if flat.length() > 0.3 else 0.0
	var way := flat.normalized()
	var up: float = to.y + c.def.wheel + 0.35
	var wall: float = flat.length() - to_edge(q, goal, c.pos, -way, true) - c.def.body.z
	var room := c.vel.y * c.vel.y - 2 * g * up
	var t := (c.vel.y + sqrt(maxf(0, room))) / g
	var speed := c.vel.dot(way)
	var need := flat.length() / maxf(t, 0.2)
	var steer := clampf(-angle * 1.8, -1, 1) if flat.length() > 2.0 and absf(angle) < 2.4 else 0.0
	why = "pilot q%d up %.1f flat %.1f need %.1f speed %.1f ang %.1f wall %.1f" % [q.i, up, flat.length(), need, speed, angle, wall]
	if trick <= 0 and p.ramp > 0 and t > 1.5 / c.def.air and c.air > 0.1 and c.air < 0.35 and need < speed + 4 and rng.randf() < 0.03 + 0.05 * skill:
		trick = 1.03 / c.def.air
		trick_way = 1.0 if rng.randf() < 0.5 else -1.0
	if trick > 0:
		trick -= dt
		return [Car.DRIFT, 0.0, trick_way]
	if wall < -0.5 and up < 0.4 and c.vel.y <= 1:                          # above it: come down
		return [Car.BOOST if c.vel.y < -13 else 0, 0.0, -1.0 if speed > maxf(4.0, need + 1.0) or c.vel.y < -13 else 0.0]
	var bits := 0
	if c.kind == 0 and c.energy < 20 and (room < 4 or need > speed + 3): bits |= Car.A1
	if c.kind == 2 and c.energy < 10 and c.vel.y < 0 and need > speed + 2: bits |= Car.A1
	if c.kind == 5 and c.energy < 10 and absf(angle) < 0.4 and fwd.y > 0.3 and (room < 0 or need > speed + 5): bits |= Car.A1
	var spare: float = 14.0 if wall > 0 else 3.0                             # a little higher than the edge
	var fast: bool = speed > 7.0 + maxf(0, wall) * 0.7               # height buys time without more speed
	if room < spare:
		var lean := 1.0 if fast or wall < 3.5 and up > 0 else clampf(0.55 + (speed - 8) * 0.05 + maxf(0, up) * 0.12, 0.55, 1.0)
		return [bits | Car.BOOST, steer, -lean]
	if need > speed + 1.5 and absf(angle) < 0.7: return [bits | Car.BOOST, steer, -1.0 if fast else -0.5]
	if need < speed - 1.5 or absf(angle) > 1.2: return [bits, steer, -1.0]
	return [bits, steer, 0.0]

func powers(c: Car, w: World) -> int:
	if c.resting(): return 0
	var ahead := w.ahead(c, 90) != null
	var close := false
	for o in w.cars:
		if o != c and not o.out and o.wreck <= 0 and not o.resting() and o.pos.distance_to(c.pos) < 10: close = true
	var bits := 0
	match c.kind:
		1:
			if ahead: bits |= Car.A2
		2:
			if close: bits |= Car.A2
		3:
			if ahead: bits |= Car.A1
			if c.at % 3 == 1: bits |= Car.A2
	if c.item == 1 and ahead or c.item == 2 and c.at % 3 == 1 or c.item == 3 and close: bits |= Car.ITEM
	return bits
