class_name Car
extends RefCounted
## One car and how it moves. The host and the player's own computer run the same code, so it must depend only on
## what is stored here, the command and the clock. Things that must happen once (sounds, points) go in `news`.
const HOP := 1
const BOOST := 2
const DRIFT := 4        # hand brake on the ground, tricks in the air
const A1 := 8
const A2 := 16
const ITEM := 32
const RESET := 64
const SKIP := 5         # falls before the way around opens

# who
var slot := 0
var peer := 0           # 0 is a bot
var title := ""
var kind := 0
var paint := 0
var ups: Array = [0, 0, 0, 0, 0]
var def: Dictionary
var track: Track
var space: PhysicsDirectSpaceState3D
var ray := PhysicsRayQueryParameters3D.new()
var close: Array = []   # platforms near us that move or vanish: [platform, place now, speed]
var on := -1            # what the last hit belonged to
var carry := Vector3.ZERO

# Flying, on maps with `flight`
const PUSH := 23.5      # thrust along the nose; falling is 16
const CLIMB := 1.31     # how far the nose goes up and down
const DIVE := 0.95
const DRAIN := 83.0     # a full tank is 1.2 seconds
const REST := 1.0       # wheels down this long before the tank fills again
var soaring := false
# Tyres
const TYRE := 28.0      # the most they can push, m/s2, with the car's own weight on them and ordinary rubber
const BAR := 0.5        # how much of the lean in a bend the anti-roll bar leaves

# how it moves
var pos := Vector3.ZERO
var rot := Quaternion.IDENTITY
var vel := Vector3.ZERO
var spin := Vector3.ZERO
var energy := 50.0
var cd1 := 0.0
var cd2 := 0.0
var hop_cd := 0.0
var hop_t := 0.0        # still pushing off
var coyote := 0.0       # just left the ground: a hop still counts
var glide := 0.0
var burn := 0.0         # afterburner, headbutt
var slam := false
var hot := false         # Badger: the afterburner is on, or was when this jump began
var wreck := 0.0
var stun := 0.0
var ghost := 0.0
var shield := 0.0
var muddy := 0.0
var flow := 1.0         # what jumps are multiplied by
var flow_t := 0.0
var over := 0.0         # time on the roof
var item := 0
var at := 0             # the platform we last stood on
var reach := 0          # the furthest one so far
var falls := 0          # since the last camp
var fade := 0.6         # what the same jump is worth the next time
var tries := 0          # how often we have jumped from this platform
var air := 0.0          # seconds since the wheels left the ground
var from := Vector3.ZERO
var top := 0.0
var flip := 0.0
var roll := 0.0
var twist := 0.0
var fair := false       # took off by itself: being blown up earns nothing
var held := 0
# for showing
var grounded := 0
var squash := [0.5, 0.5, 0.5, 0.5]
var steer := 0.0
var throttle := 0.0
var boosting := false
var drifting := false
var slide := 0.0
var surface := 0        # 0 road, 1 wild, 2 ice
var news: Array = []
# only the host
var score := 0
var place := 0
var done := 0           # tick of the finish
var out := false
var best := 0.0
var airtime := 0.0
var flips := 0
var hits := 0

func setup(k: int, levels: Array) -> void:
	kind = clampi(k, 0, Defs.CARS.size() - 1)
	ups = Defs.levels(levels)
	def = Defs.stats(kind, ups)
	ray.collision_mask = 1

## How much the tank holds. Upgrades count for less where fuel is all there is.
func full() -> float:
	return def.tank if not soaring else 100.0 + (def.tank - 100.0) * 0.4

func put(i: int, x := 0.0, z := 0.0) -> void:
	at = i
	var p: Dictionary = track.plats[i]
	pos = p.pos + p.b * Vector3(x, def.wheel + def.travel + 0.2, z)
	rot = Quaternion(track.look(ahead(i)))
	vel = Vector3.ZERO
	spin = Vector3.ZERO
	carry = Vector3.ZERO
	air = 0
	flip = 0
	roll = 0
	twist = 0
	slam = false
	hot = false
	stun = 0
	over = 0
	glide = 0
	burn = 0
	fair = false
	tries = 1            # a jump that was already paid for

## The heading from a platform to the next one.
func ahead(i: int) -> float:
	var a: Vector3 = track.plats[mini(i, track.plats.size() - 2)].pos
	var b: Vector3 = track.plats[mini(i, track.plats.size() - 2) + 1].pos
	return atan2(b.z - a.z, b.x - a.x)

func progress() -> float:
	return track.along(at, pos)

## In a camp nobody can hurt us.
func resting() -> bool:
	return grounded > 0 and track.plats[at].check

## A line against everything solid.
func cast() -> Dictionary:
	var hit := space.intersect_ray(ray)
	on = track.owners[hit.shape] if not hit.is_empty() else -3
	carry = Vector3.ZERO
	for c in close:
		var x := Track.cross(c[0], c[1], ray.from, ray.to)
		if x[0] > 1: continue
		var p: Vector3 = ray.from.lerp(ray.to, x[0])
		if not hit.is_empty() and p.distance_squared_to(ray.from) > ray.from.distance_squared_to(hit.position): continue
		hit = {position=p, normal=x[1]}
		on = c[0].i
		carry = c[2]
	return hit

func wrecked(why: String) -> void:
	if wreck > 0: return
	wreck = 0.85
	flow = 1
	news.append(["wreck", why])

func tell(what: String, a = 0) -> void:
	news.append([what, a])

func step(bits: int, st: float, th: float, tick: float, dt: float) -> void:
	soaring = track.def.has("flight")
	if soaring:
		if bits & HOP: bits |= BOOST
		bits &= ~HOP
	var fresh := bits & ~held
	held = bits
	cd1 = maxf(0, cd1 - dt)
	cd2 = maxf(0, cd2 - dt)
	if not soaring or grounded >= 2: hop_cd = maxf(0, hop_cd - dt)
	stun = maxf(0, stun - dt)
	ghost = maxf(0, ghost - dt)
	shield = maxf(0, shield - dt)
	muddy = maxf(0, muddy - dt)
	glide = maxf(0, glide - dt)
	burn = maxf(0, burn - dt)
	if wreck > 0:
		wreck -= dt
		if wreck <= 0: again()
		return
	if fresh & RESET:
		if falls >= SKIP: falls = 99        # had enough of this one: on to the next camp
		wrecked("reset")
		return
	if stun > 0:
		bits &= ~(HOP | A1 | A2 | BOOST)
		fresh &= ~(HOP | A1 | A2 | BOOST)
		st *= 0.3
		th *= 0.3
	steer = move_toward(steer, st, dt * 7)
	throttle = th
	var b := Basis(rot)
	var up := b.y
	var fwd := -b.z
	var was := pos
	var body: Vector3 = def.body
	close.clear()
	for p in track.live:
		if absf(pos.x - p.pos.x) < 22 and absf(pos.z - p.pos.z) < 22 and track.there(p, tick) > 0: close.append([p, track.place(p, tick), track.speed(p, tick)])
	var stood := -3
	var ground_v := Vector3.ZERO

	# --- springs ---
	var n := Vector3.ZERO
	var count := 0
	var push := Vector3.ZERO
	var turn := Vector3.ZERO
	var deep := 0.0
	var leg: float = def.travel + def.wheel
	var k: float = (Defs.G / 4) / (0.4 * def.travel)
	var c: float = sqrt(k * 4) / 4
	for w in 4:
		var local := Vector3(body.x * (1 if w & 1 else -1), -body.y * 0.3, body.z * (-0.72 if w < 2 else 0.72))
		var arm := b * local
		ray.from = pos + arm + up * 0.35
		ray.to = pos + arm - up * leg
		var hit := cast()
		if hit.is_empty():
			squash[w] = 0.0
			continue
		var gone: float = ((hit.position as Vector3) - (pos + arm)).dot(-up)
		var x := leg - gone
		squash[w] = clampf(x / def.travel, 0, 1)
		var normal: Vector3 = hit.normal
		if normal.dot(up) < 0.35: continue
		count += 1
		n += normal
		if on != -1: stood = on
		ground_v += carry
		var speed_in := -(vel - carry + spin.cross(arm)).dot(up)
		var f := maxf(0, k * minf(x, def.travel) + c * speed_in)
		push += up * f
		turn += arm.cross(up * f)
		if x > def.travel: deep = maxf(deep, x - def.travel)
	var side_i := (body.y * body.y + body.x * body.x) * 0.9
	var long_i := (body.y * body.y + body.z * body.z) * 0.55
	vel += push * dt
	var tl := b.inverse() * turn
	spin += b * Vector3(tl.x / long_i, 0, tl.z / side_i) * dt
	grounded = count
	n = n.normalized() if count else Vector3.UP
	if count: ground_v /= count
	vel -= ground_v               # on something that moves, we move with it
	if deep > 0:
		pos += n * deep * 0.6
		var into := -vel.dot(n)
		if into > 0: vel += n * into * 0.85

	# --- on the ground ---
	surface = 0
	var grip: float = def.grip * track.def.grip
	if stood >= 0 and track.plats[stood].ice:
		grip *= 0.3
		surface = 2
	if muddy > 0: grip *= 0.25
	drifting = false
	boosting = false
	var most: float = def.top
	# thrust with the nose up lifts off, also from a standstill
	var rising: bool = soaring and bits & BOOST and th < -0.3 and energy > 0
	if rising: th = 0
	if count >= 2:
		var hold := count / 4.0
		var f := (fwd - n * fwd.dot(n)).normalized()
		var r := f.cross(n)
		var speed := vel.dot(f)
		var slip := vel.dot(r)
		# all the tyres can do, for turning, braking and gas together: more when pressed down, less over a crest
		var load := clampf(push.dot(n) / Defs.G, 0.4, 2.2)
		var most_push: float = TYRE * clampf(grip / 7.5, 0.45, 1.3) * load
		var before := vel
		drifting = bits & DRIFT != 0 and speed > 9
		if th > 0: vel += f * def.accel * 0.8 * th * maxf(0, 1.0 - pow(maxf(speed, 0) / most, 2.2)) * hold * dt
		elif th < 0: vel += f * th * (26.0 if speed > 1 else 9.0 * maxf(0, 1 + speed / 11)) * hold * dt
		if th == 0 or speed > most: vel -= f * speed * (0.9 if speed <= most else 0.7) * dt
		if th == 0 and absf(speed) < 4: vel -= f * clampf(speed, -9 * dt, 9 * dt) * minf(1, grip / 5)      # stand still when asked to
		var pivot := bits & DRIFT != 0 and not drifting
		if pivot: vel -= f * clampf(speed, -24 * dt, 24 * dt)
		slide = slip
		vel -= r * slip * (1 - exp(-grip * (0.3 if drifting else 1.0) * hold * dt))
		var want: float = -steer * def.turn * (1.45 if drifting else 1.0) * clampf(speed / 9, -1, 1) / (1 + maxf(0, absf(speed) - 14) * 0.021)
		if pivot: want = -steer * 2.3         # turns on the spot
		if not pivot:                         # at speed the front slides wide before the car turns tighter
			var tight: float = most_push * (1.7 if drifting else 1.1) / maxf(absf(speed), 6.0)
			if surface == 2: tight *= 1.6        # on ice the back comes round instead
			want = clampf(want, -tight, tight)
		var yaw := spin.dot(n)
		spin += n * (want - yaw) * (1 - exp(-(5.0 + grip) * hold * dt))
		# keep the wheels down over bumps, but never on a ramp: leaving that is the point
		var pull := vel - before
		pull = pull.limit_length(most_push * dt)
		vel = before + pull
		# the road pushes at the wheels, below the middle: the nose dives, squats, and the body leans out of the bend
		var tall: float = minf(def.wheel + def.travel * 0.6, 0.95) * hold * hold      # and never over onto its nose
		spin += (-n * tall).cross(f * pull.dot(f)) / long_i * 0.6 + (-n * tall).cross(r * pull.dot(r)) / side_i * BAR
		if not rising: spin -= (spin - n * spin.dot(n)) * (1 - exp(-3.5 * dt))
		coyote = 0.13
	else:
		coyote = maxf(0, coyote - dt)
		slide = 0

	# --- in the air ---
	if count == 0:
		var want := Vector3.ZERO
		if bits & DRIFT and stun <= 0:      # tricks: full freedom
			want = b.x * -throttle * 6.6 * def.air + b.z * -steer * 6.6 * def.air
			spin = spin.lerp(want, 1 - exp(-9 * dt))
		elif stun <= 0 and soaring: soar(b, throttle, bits & BOOST != 0 and energy > 0, dt)
		elif stun <= 0:                     # nose along the path, wheels down
			var level := Vector3.UP
			if vel.y < 0: level = (Vector3.UP + Vector3.UP).normalized()
			var way := vel
			way.y = clampf(way.y, -9, 9) * 0.55
			var nose := fwd.cross(way.normalized()) if way.length() > 6 else Vector3.ZERO
			nose -= up * nose.dot(up)
			want = up.cross(level) * 4.2 + nose * 2.2 - Vector3.UP * steer * 1.7
			spin = spin.lerp(want, 1 - exp(-5.5 * def.air * dt))
			vel += b.x * steer * 5 * dt
			# the flight follows the nose, so you can aim for a small ledge
			var side := Vector3(b.x.x, 0, b.x.z)
			vel -= side * vel.dot(side) * (1 - exp(-1.3 * dt))
			# small corrections on the way, forwards and back
			var f := Vector3(fwd.x, 0, fwd.z).normalized()
			var s := vel.dot(f)
			if th > 0 and s < 13: vel += f * th * 9 * dt
			elif th < 0 and s > -7: vel += f * th * (15 if s > 0 else 8) * dt
	var ang := b.inverse() * spin
	if count == 0:
		flip += ang.x * dt
		roll += ang.z * dt
		twist += ang.y * dt

	# --- springs up, thrusters on ---
	if fresh & HOP and hop_cd <= 0 and (count >= 2 or coyote > 0):
		hop_cd = 0.3
		hop_t = 0.2
		coyote = 0
		vel += (n + Vector3.UP).normalized() * maxf(def.hop * 0.72, 0) - Vector3.UP * minf(0, vel.y) * 0.8
		fair = true
		tell("hop")
	if hop_t > 0:
		hop_t -= dt
		if bits & HOP: vel += Vector3.UP * def.hop * 2.6 * dt
		else: hop_t = 0
	if soaring:
		if bits & BOOST and energy > 0:
			boosting = true
			if rising and count >= 2:
				if fresh & BOOST and hop_t <= 0:      # the springs help a little
					vel += n * 2.5 * pow(def.hop / 9.0, 2)
					hop_t = 0.3
				spin = spin.lerp(b.x * 4.2 * sqrt(def.air), 1 - exp(-12 * dt))
				vel += ((fwd - n * fwd.dot(n)).normalized() * cos(CLIMB) + n * sin(CLIMB)) * PUSH * sqrt(def.boost / 20.0) * dt
			elif count >= 2: vel += fwd * def.boost * maxf(0, 1 - maxf(vel.dot(fwd), 0) / (def.top * 1.3)) * dt
			else: vel += fwd * PUSH * sqrt(def.boost / 20.0) * maxf(0.15, 1 - maxf(vel.dot(fwd), 0) / 52.0) * dt
			energy = maxf(0, energy - (DRAIN if count < 2 or rising else DRAIN * 0.55) * dt)
		if burn > 0:
			boosting = true
			vel += fwd * PUSH * (1.2 if kind == 5 else 0.8) * maxf(0, 1 - maxf(vel.dot(fwd), 0) / 58.0) * dt
		if bits & BOOST or air > 0.25: hop_cd = REST
		elif hop_cd <= 0 and count >= 2: energy = minf(full(), energy + 85 * dt)
	elif bits & BOOST and energy > 0 and count != 1:
		boosting = true
		energy -= (34.0 if count else 52.0) * dt
		if energy <= 0: energy = -8      # a short pause when the tank runs dry
	if burn > 0: boosting = true
	if soaring: pass
	elif boosting:
		var power: float = def.boost * (1.7 if burn > 0 else 1.0)
		if count: vel += fwd * power * maxf(0, 1 - maxf(vel.dot(fwd), 0) / (def.top * (1.75 if burn > 0 else 1.45))) * dt
		else:
			# in the air they mostly lift; the throttle decides how much goes forwards
			var f := Vector3(fwd.x, 0, fwd.z).normalized()
			vel += f * power * (0.85 if burn > 0 else clampf(th, -0.3, 1) * 0.62) * maxf(0, 1 - maxf(vel.dot(f), 0) / (def.top * 1.5)) * dt
			if vel.y < 11: vel += Vector3.UP * (Defs.G * 0.62 + def.boost * 0.1 + (Defs.G * 0.8 if vel.y < 0 else 0.0)) * dt
	elif energy < def.tank: energy = minf(def.tank, energy + (30.0 if count >= 2 else 3.0) * dt)

	# --- the car's own abilities that move it ---
	if fresh & A1 and cd1 <= 0: first(fwd, up, n, count)
	if fresh & A2 and cd2 <= 0: second(fwd)
	if fresh & ITEM and item > 0: use_item(fwd)
	if glide > 0 and count == 0:
		var fall := vel.y
		if soaring: vel.y = lerpf(fall, maxf(fall, -2.5), 1 - exp(-5 * dt))
		elif fall < 1.5: vel.y = lerpf(fall, 1.5 - clampf(30 - vel.length(), 0, 30) * 0.1, 1 - exp(-4 * dt))
		vel += fwd * 5 * dt
	vel += ground_v
	if slam: vel.y = minf(vel.y - 60 * dt, -22)
	vel.y -= Defs.G * dt
	var v := vel.length()
	vel -= vel * v * 0.00035 * dt * 60 * 0.12
	if v > 85: vel *= 85 / v
	if spin.length() > 9: spin = spin.normalized() * 9
	pos += vel * dt
	if spin.length_squared() > 1e-8: rot = (Quaternion(spin.normalized(), spin.length() * dt) * rot).normalized()

	hull(was)
	danger(tick, dt)
	flight(dt, count, up)

	# --- where are we ---
	if stood >= 0 and count >= 2 and stood != at:
		at = stood
		if at > reach:
			tries = 0
			var fresh_camp := 0
			for i in range(reach + 1, at + 1):
				if track.plats[i].check: fresh_camp += 1
			# where you fly, only what the wheels touch counts
			tell("step", [at - reach, fresh_camp] if not soaring else [1, int(track.plats[at].check)])
			reach = at
			if fresh_camp: falls = 0
	var low := minf(track.plats[at].pos.y, track.plats[mini(at + 1, track.plats.size() - 1)].pos.y)
	if pos.y < 0.4: wrecked(track.def.liquid)
	elif pos.y < low - Track.DROP: wrecked("fall")
	elif absf(pos.x) > Track.HALF - 4 or absf(pos.z) > Track.HALF - 4: wrecked("lost")
	if flow > 1:
		flow_t -= dt
		if flow_t <= 0:
			flow = 1
	# on its roof or its side, going nowhere
	if count < 2 and vel.length() < 5: over += dt
	else: over = 0
	if over > 1.1:
		over = 0
		var f := -Basis(rot).z
		rot = Quaternion(track.look(atan2(f.z, f.x)))
		pos.y += 1.0
		spin = Vector3.ZERO
		vel = Vector3(0, 5, 0)

## Flying: S lifts the nose, W drops it, A and D turn. Let go, and the car levels out by itself.
func soar(b: Basis, th: float, pushing: bool, dt: float) -> void:
	var fwd := -b.z
	var tilt := -th * (CLIMB if th < 0 else DIVE)
	if vel.y < -2 and not pushing and absf(tilt) > 0.2:        # ease the nose level just above the ground
		ray.from = pos
		ray.to = pos + Vector3(0, maxf(-3.6, vel.y * 0.22) - 0.8, 0)
		if not cast().is_empty(): tilt *= 0.15
	var flat := Vector3(fwd.x, 0, fwd.z)
	flat = flat.normalized() if flat.length() > 0.05 else -Vector3(b.y.x, 0, b.y.z).normalized() * signf(fwd.y)
	var right := flat.cross(Vector3.UP)
	var nose := flat * cos(tilt) + Vector3.UP * sin(tilt)
	var roof := (flat * -sin(tilt) + Vector3.UP * cos(tilt)).rotated(nose, steer * 0.35)
	var want := (fwd.cross(nose) + b.y.cross(roof)) * 3.2
	want = want.limit_length(4.4) * sqrt(def.air) - Vector3.UP * steer * (2.1 if pushing else 1.3)
	# what turns keeps turning for a while when nobody steers
	spin = spin.lerp(want, 1 - exp(-(9.0 if pushing or absf(th) > 0.1 or absf(steer) > 0.1 else 8.0) * dt))
	# the flight follows the nose
	vel -= right * vel.dot(right) * (1 - exp(-(2.8 if pushing else 1.2) * dt))
	if pushing: return
	if fwd.y > 0.25:       # nose up without thrust: the belly brakes
		var s := maxf(0, vel.dot(flat))
		vel -= flat * s * (1 - exp(-2.6 * fwd.y * dt))
	elif fwd.y < -0.25: vel += fwd * 14 * -fwd.y * dt        # nose down: a dive

## The body against the world.
func hull(was: Vector3) -> void:
	var body: Vector3 = def.body
	var moved := pos - was
	if moved.length() > 0.3:         # nothing is thin enough to drive through
		ray.from = was
		ray.to = pos + moved.normalized() * 0.3
		var hit := cast()
		if not hit.is_empty():
			pos = (hit.position as Vector3) + (hit.normal as Vector3) * 0.5
			bump(Vector3.ZERO, hit.normal, carry)
	var b := Basis(rot)
	for i in 10:
		var p := Vector3(body.x * (1 if i & 1 else -1), body.y * (1 if i & 2 else -0.75), body.z * (1 if i & 4 else -1))
		if i == 8: p = Vector3(0, 0, -body.z)
		elif i == 9: p = Vector3(0, body.y + 0.25, 0)
		var arm := b * p
		ray.from = pos + b.y * 0.1
		ray.to = pos + arm
		var hit := cast()
		if hit.is_empty(): continue
		var normal: Vector3 = hit.normal
		pos += normal * maxf(0, ((hit.position as Vector3) - (pos + arm)).dot(normal)) * 0.8
		bump(arm, normal, carry)

func bump(arm: Vector3, n: Vector3, moving: Vector3) -> void:
	var v := vel - moving + spin.cross(arm)
	var into := v.dot(n)
	if into >= 0: return
	var cross := arm.cross(n)
	var j := -1.15 * into / (1 + cross.length_squared() / 2.2)
	vel += n * j
	var along := v - n * into
	vel -= along.limit_length(minf(along.length(), j * 0.22))
	spin += cross * j / 2.6
	if into < (-11.0 - (ups[2] if soaring else 0)) and (n.y < 0.6 or Basis(rot).y.dot(n) < 0.3):
		stun = maxf(stun, 0.45)
		flow = 1
		fair = false
		tell("crash", -into)
	elif into < -4: tell("bump", -into)

## What the map does to cars.
func danger(tick: float, dt: float) -> void:
	for k in [at, mini(at + 1, track.plats.size() - 1)]:
		var p: Dictionary = track.plats[k]
		if p.pad and vel.y < 6 and pos.y - p.pos.y < 2.2 and pos.y > p.pos.y and Vector2(pos.x - p.pos.x, pos.z - p.pos.z).length_squared() < 7:
			vel.y = 18.5
			fair = true
			tell("bounce")
	for d in track.dangers:
		if d.type == "bombs":
			for k in Track.BOMBS:
				var x := track.bomb(k, tick)
				if x[1] >= 0.75 and x[1] < 0.8 and pos.distance_squared_to(x[0]) < 20: toss(x[0], 7, "blast")
			continue
		if absi(d.at - at) > 2: continue
		match d.type:
			"swing":
				var p := track.swing(d, tick)
				if pos.distance_squared_to(p) < 9.6: toss(p, 10, "smash")
			"geyser":
				var blow := track.geyser(d, tick)
				if blow > 0 and Vector2(pos.x - d.pos.x, pos.z - d.pos.z).length_squared() < 13 and pos.y - d.pos.y < 11:
					if vel.y < 9: tell("bounce")
					vel.y = maxf(vel.y, 16)
					fair = true
			"gust":
				if pos.distance_squared_to(d.pos) < 500: vel += track.plats[d.at].b.x * track.gust(d, tick) * (9.0 if grounded < 2 else 6.0) / sqrt(def.mass) * dt

## Thrown away from `p`. A shield takes it once.
func toss(p: Vector3, hard: float, what: String) -> void:
	if ghost > 0 or stun > 0.7 or resting(): return
	if shield > 0:
		shield = 0
		ghost = 0.6
		tell("shielded")
		return
	var way := pos - p
	way.y = 0
	var f := hard / sqrt(def.mass)
	vel = vel * 0.55 + way.normalized() * f + Vector3(0, f * 0.8, 0)
	spin += Vector3(sin(p.x * 7), sin(p.z * 5) * 0.5, sin(p.x * 3 + p.z)) * 5 / def.mass
	stun = 1.0
	ghost = 0.0
	flow = 1
	fair = false
	tell(what)

## Counts a jump, and hands out what it was worth.
func flight(dt: float, count: int, up: Vector3) -> void:
	if count == 0:
		if air == 0:
			from = pos
			top = pos.y
			flip = 0
			roll = 0
			twist = 0
			if stun <= 0: fair = true
		air += dt
		top = maxf(top, pos.y)
		return
	if air > 0:
		var far := Vector2(pos.x - from.x, pos.z - from.z).length()
		var high := top - minf(from.y, pos.y)
		if slam: tell("slam")
		if air > 0.5 and fair and up.y > 0.3 and stun <= 0:
			var turns := int(absf(flip) / (TAU * 0.8)) + int(absf(roll) / (TAU * 0.8))
			var spins := int(absf(twist) / PI)
			# the same jump again and again is worth less and less
			var worth := (maxf(0, far - 4) * 4.0 + maxf(0, high - 2) * 8.0 + turns * 150 + spins * 60) * pow(fade, tries) * (1.5 if hot else 1.0)
			tries += 1
			if worth > 30:
				tell("jump", [int(worth * flow), far, high, turns, spins, air, flow])
				if not soaring: energy = minf(def.tank, energy + 8 + far * 0.35 + turns * 22)
				flow = minf(flow + (0.5 if turns else 0.25), 4)
				flow_t = 6.5
		elif air > 0.35: tell("land", top - pos.y)
	air = 0
	slam = false
	fair = false
	if burn <= 0: hot = false

func first(fwd: Vector3, up: Vector3, n: Vector3, count: int) -> void:
	match kind:
		0:
			if count >= 2: return
			if soaring: energy = minf(full(), maxf(energy, 0) + 50)        # half a tank more, in the air
			else: vel.y = maxf(vel.y, 0) + def.hop * 1.05
			tell("hop2")
		1:
			if count >= 1: return
			slam = true
			tell("drop")
		2:
			glide = 3.0 if not soaring else 1.8
			if count: vel += (n + Vector3.UP).normalized() * 9
			tell("wings")
		3: tell("fire", 1)
		4:
			if count < 1 and coyote <= 0: return
			vel += Vector3.UP * def.hop * (1.75 if not soaring else 1.2) + fwd * (5 if not soaring else 1)
			tell("leap")
		5:
			burn = 1.3 if not soaring else 0.8
			hot = true
			tell("burn")
	fair = true
	cd1 = Defs.CARS[kind].a1c * def.cool * (1.6 if soaring and kind == 3 else 1.0)      # whoever flies is easy to hit

func second(fwd: Vector3) -> void:
	match kind:
		0:
			burn = 0.55
			vel += fwd * 7
			tell("butt")
		1: tell("fire", 2)
		2: tell("gust")
		3: tell("mine", 1)
		4: tell("hook")
		5: tell("mud")
	cd2 = Defs.CARS[kind].a2c * def.cool

func use_item(fwd: Vector3) -> void:
	match item:
		1: tell("fire", 1)
		2: tell("mine", 3)
		3:
			shield = 7
			tell("shield")
		4:
			vel += Vector3.UP * 17 + fwd * 4
			fair = true
			tell("leap")
		5:
			energy = full()
			burn = 0.8
			tell("burn")
	item = 0

## Back to the last camp. Whoever has had enough of an obstacle is let around it, without the points.
func again() -> void:
	var to := track.camp_of(at)
	if falls >= 99:
		to = track.next_camp(at)
		falls = 0
		reach = maxi(reach, to)
	else: falls = mini(falls + 1, 6)
	put(to, (slot % 3 - 1) * 3.4, 3.0)
	energy = full()
	ghost = 1.2
	wreck = 0
	tell("back")

# --- sending ----------------------------------------------------------------
const SIZE := 44
func pack(o: PackedFloat32Array) -> void:
	o.append_array([pos.x, pos.y, pos.z, rot.x, rot.y, rot.z, rot.w, vel.x, vel.y, vel.z, spin.x, spin.y, spin.z,
		energy, cd1, cd2, hop_cd, hop_t, coyote, glide, burn, wreck, stun, ghost, shield, muddy, flow, flow_t, over, air,
		from.x, from.y, from.z, top, flip, roll, twist, steer,
		at, reach, tries, score,
		int(slam) | int(fair) << 1 | int(boosting) << 2 | int(drifting) << 3 | int(out) << 4 | mini(falls, 7) << 5 | item << 8 | grounded << 12 | int(hot) << 15 | held << 16,
		done])

func unpack(s: PackedFloat32Array, o: int) -> void:
	pos = Vector3(s[o], s[o + 1], s[o + 2])
	rot = Quaternion(s[o + 3], s[o + 4], s[o + 5], s[o + 6]).normalized()
	vel = Vector3(s[o + 7], s[o + 8], s[o + 9])
	spin = Vector3(s[o + 10], s[o + 11], s[o + 12])
	energy = s[o + 13]
	cd1 = s[o + 14]
	cd2 = s[o + 15]
	hop_cd = s[o + 16]
	hop_t = s[o + 17]
	coyote = s[o + 18]
	glide = s[o + 19]
	burn = s[o + 20]
	wreck = s[o + 21]
	stun = s[o + 22]
	ghost = s[o + 23]
	shield = s[o + 24]
	muddy = s[o + 25]
	flow = s[o + 26]
	flow_t = s[o + 27]
	over = s[o + 28]
	air = s[o + 29]
	from = Vector3(s[o + 30], s[o + 31], s[o + 32])
	top = s[o + 33]
	flip = s[o + 34]
	roll = s[o + 35]
	twist = s[o + 36]
	steer = s[o + 37]
	at = clampi(int(s[o + 38]), 0, track.plats.size() - 1)
	reach = int(s[o + 39])
	tries = int(s[o + 40])
	score = int(s[o + 41])
	var f := int(s[o + 42])
	slam = f & 1
	fair = f & 2
	boosting = f & 4
	drifting = f & 8
	out = f & 16
	falls = f >> 5 & 7
	if falls == 7: falls = 99
	item = f >> 8 & 15
	grounded = f >> 12 & 7
	hot = f & 32768
	held = f >> 16
	done = int(s[o + 43])
