class_name World
extends Node3D
## One match. On the host it moves every car, decides hits and hands out points. On other computers it only moves
## the player's own car ahead of time, and shows what the host says about the rest.
signal happened(type: String, a: Array)

const DT := 1.0 / 60
const START := 240                  # ticks before the start signal
const LATE := 7.0                   # other cars are shown this many ticks ago, so there is always a next place to move to
## News that the player's own computer already knows, as it drives that car itself.
const KNOWN := ["hop", "hop2", "leap", "land", "bump", "crash", "wings", "burn", "butt", "drop", "bounce", "smash", "blast", "wreck", "back", "slam", "shielded", "shield"]

var info := {}
var track: Track
var cars: Array[Car] = []
var bots := {}                      # slot -> Bot
var server := true
var dedicated := false
var practice := false
var me: Car = null
var command := Callable()           # gives [bits, steer, throttle] for our own car
var tick := 0
var limit := 0                      # the tick when it ends at the latest, 0 if nobody knows yet
var ended := false
var mode := 0
var minutes := 9
var shots: Array = []
var next_id := 1
var crate_back: Array = []
var ring_got := {}
var queue := {}                     # peer -> commands that wait
var acked := {}
var was_pos := PackedVector3Array()
var was_rot: Array[Quaternion] = []
var rng := RandomNumberGenerator.new()
var ready_ := 0
# the player's own computer, in a LAN game
var seq := 0
var mine: Array = []                # commands the host has not answered
var fresh := PackedFloat32Array()
var snaps: Array = []
var clock := 0.0
var err := Vector3.ZERO

static func lineup(players: Array, size: int, skill: int, stock: bool, seed_: int) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var names := Defs.NAMES.duplicate()
	var out := []
	for p in players: out.append([p[0], p[1], p[2], p[3], [0, 0, 0, 0, 0] if stock else p[4]])
	var kinds := range(Defs.CARS.size())
	var usual: Array = out.map(func(p): return p[2])
	kinds = kinds.filter(func(k): return k not in usual) + kinds
	while out.size() < size:
		var k: int = kinds[(out.size() - players.size()) % kinds.size()]
		var up := [] if stock else [0, 1, 2, 3, 4].map(func(_i): return r.randi_range(0, skill))
		out.append([0, names.pop_at(r.randi() % names.size()), k, 1 + r.randi() % (Defs.PAINTS.size() - 1) if usual.has(k) or out.size() > 5 else 0, up])
	return out

func begin(i: Dictionary, host: bool, my_id: int) -> void:
	info = i
	server = host
	mode = i.mode
	minutes = i.minutes
	practice = i.get("practice", false)
	rng.randomize()
	track = Track.new(i.map)
	add_child(track)
	for k in i.cars.size():
		var car := Car.new()
		car.slot = k
		car.track = track
		cars.append(car)
		seat(k, i.cars[k])
		car.fade = 0.6 if mode != 1 else 0.88
		car.put(0, -2.7 if k % 2 else 2.7, -8.5 + (k / 2) * 6.2)
		car.tries = 0
		car.cd1 = 0.0 if practice else 8.0       # a few seconds of peace after the start
		car.cd2 = car.cd1
		was_pos.append(car.pos)
		was_rot.append(car.rot)
		if car.peer == my_id and my_id > 0: me = car
	crate_back.resize(track.crates.size())
	crate_back.fill(0)
	tick = i.get("tick", 0)
	clock = tick
	limit = i.get("limit", START + [minutes * 3600, int(Defs.AIR_SHOW * 60), 0][mode])
	if practice: limit = 0

func seat(k: int, r: Array) -> void:
	var car := cars[k]
	car.peer = int(r[0])
	car.title = Cfg.clean(str(r[1]), 16)
	car.paint = clampi(int(r[3]), 0, Defs.PAINTS.size() - 1)
	car.setup(int(r[2]), r[4])
	info.cars[k] = [car.peer, car.title, car.kind, car.paint, car.ups]
	if car.peer == 0 and server: bots[k] = Bot.new(int(info.skill), hash([k, info.map, rng.randi()]))
	else: bots.erase(k)

func going() -> bool:
	return tick >= START and not ended

func emit(type: String, a: Array) -> void:
	happened.emit(type, a)
	if server and Net.online: Net.tell_all(type, a)

func _physics_process(_d: float) -> void:
	ready_ += 1
	if ready_ < 3: return           # the solid things need a moment to exist
	if dedicated and cars.all(func(c): return c.peer == 0): return
	var space := get_world_3d().direct_space_state
	for c in cars: c.space = space
	if server: host_tick()
	else: guest_tick()

# --- the host ---------------------------------------------------------------
func host_tick() -> void:
	tick += 1
	var go := tick >= START
	for k in cars.size():
		var c := cars[k]
		was_pos[k] = c.pos
		was_rot[k] = c.rot
		if c.out: continue
		var todo := [[0, 0.0, 0.0]]
		if c.peer == 0 or c.done > 0 or ended:
			if go: todo = [auto(c)]
		elif c == me:
			if command.is_valid(): todo = [command.call()]
		else: todo = waiting(c.peer)
		for x in todo: c.step(x[0] if go else 0, x[1], x[2] if go else 0.0, tick, DT)
		report(c)
	touch()
	fly()
	pick_up()
	if go and not ended: rules()
	if tick == START: emit("go", [])
	elif tick < START and tick % 60 == 0: emit("count", [(START - tick) / 60])
	if Net.online and tick % 2 == 0: send()

func auto(c: Car) -> Array:
	if not bots.has(c.slot): bots[c.slot] = Bot.new(1, c.slot)
	var x: Array = bots[c.slot].think(c, self, DT)
	if c.done > 0 or ended: x = [Car.DRIFT, 0.0, 0.0]
	return x

## Commands from another computer: one per tick, or two when they pile up. Missing ones repeat the last.
func waiting(id: int) -> Array:
	var q: Array = queue.get(id, [])
	var out := []
	for i in (2 if q.size() > 5 else 1):
		if q.is_empty(): break
		var x: Array = q.pop_front()
		acked[id] = x[0]
		out.append([x[1], x[2], x[3]])
		set_meta("last%d" % id, out[-1])
	return out if out else [get_meta("last%d" % id, [0, 0.0, 0.0])]

func receive(id: int, list: PackedFloat32Array) -> void:
	if list.size() % 4 or list.size() > 24: return
	var q: Array = queue.get_or_add(id, [])
	var last: int = q[-1][0] if q else acked.get(id, 0)
	for i in range(0, list.size(), 4):
		for v in 4:
			if not is_finite(list[i + v]): return
		if int(list[i]) <= last or int(list[i]) > last + 100000: continue
		last = int(list[i])
		q.append([last, int(list[i + 1]) & 127, clampf(list[i + 2], -1, 1), clampf(list[i + 3], -1, 1)])
	while q.size() > 20: q.pop_front()

func report(c: Car) -> void:
	for x in c.news:
		var what: String = x[0]
		match what:
			"fire": fire(c, x[1])
			"mine": mines(c, x[1])
			"mud": mud(c)
			"gust": blow(c, 17, 15, 5, 0.0)
			"slam": blow(c, 14, 9, 10, 0.6)
			"hook": hook(c)
			"jump":
				if going() and c.done == 0:
					c.score += x[1][0]
					c.best = maxf(c.best, x[1][1])
					c.airtime += x[1][5]
					c.flips += x[1][3]
			"back":      # let around the last obstacle: that is the summit too
				if mode == 0 and going() and not practice and c.reach >= track.plats.size() - 1 and c.done == 0: finish(c)
			"step":
				if going() and c.done == 0 and mode != 1 and not practice: c.score += x[1][0] * Defs.STEP_POINTS + x[1][1] * Defs.CAMP_POINTS
				if mode == 0 and going() and not practice and c.reach >= track.plats.size() - 1 and c.done == 0: finish(c)
		emit(what, [c.slot, x[1]])
	c.news.clear()

func finish(c: Car) -> void:
	c.done = tick
	var nr := cars.filter(func(o): return o.done > 0).size()
	c.score += Defs.PLACE_POINTS[nr - 1]
	c.place = nr
	emit("finish", [c.slot, nr])
	if nr == 1: limit = mini(limit, tick + 120 * 60)

## Who is highest on the way up.
func order() -> Array:
	var o := cars.duplicate()
	o.sort_custom(func(a, b):
		if a.out != b.out: return b.out
		if a.done != b.done and (a.done > 0 or b.done > 0): return a.done > b.done if a.out else (a.done > 0 and (b.done == 0 or a.done < b.done))
		return maxf(a.reach, a.progress()) > maxf(b.reach, b.progress()))
	return o

## Who is winning.
func ranking() -> Array:
	if mode == 2: return order()
	var o := cars.duplicate()
	o.sort_custom(func(a, b): return a.score > b.score if a.score != b.score else a.slot < b.slot)
	return o

func rules() -> void:
	if practice: return
	var o := order()
	for i in o.size():
		if o[i].done == 0: o[i].place = i + 1
	match mode:
		0:
			if cars.all(func(c): return c.done > 0) or tick >= limit: end()
			elif limit > tick + 900 and cars.any(func(c): return c.peer > 0) and cars.all(func(c): return c.done > 0 or c.peer == 0):
				limit = tick + 900           # only bots are left on the way
		1:
			if tick >= limit: end()
		2:
			var alive := o.filter(func(c): return not c.out)
			if (tick - START) % int(Defs.KNOCK * 60) == 0 and tick > START:
				var c: Car = alive[-1]
				c.out = true
				c.done = tick
				c.score += Defs.PLACE_POINTS[alive.size() - 1]
				emit("out", [c.slot, alive.size()])
				if alive.size() <= 2:
					alive[0].score += Defs.PLACE_POINTS[0]
					end()
			limit = START + int(ceil((tick - START + 1) / (Defs.KNOCK * 60)) * Defs.KNOCK * 60)

func end() -> void:
	ended = true
	var rows := []
	var r := ranking()
	for i in r.size():
		var c: Car = r[i]
		var pay := int(Defs.PAY[i] * [0.7, 1.0, 1.25, 1.5][info.skill]) + mini(c.score / 25, 600)
		rows.append([c.slot, c.score, c.best, c.airtime, c.flips, c.hits, pay])
	emit("over", [rows])

# --- cars against cars ------------------------------------------------------
func touch() -> void:
	for i in cars.size():
		var a := cars[i]
		if a.out or a.wreck > 0 or a.ghost > 0: continue
		for j in range(i + 1, cars.size()):
			var b := cars[j]
			if b.out or b.wreck > 0 or b.ghost > 0 or a.pos.distance_squared_to(b.pos) > 26: continue
			var af: Vector3 = Basis(a.rot).z * a.def.body.z * 0.55
			var bf: Vector3 = Basis(b.rot).z * b.def.body.z * 0.55
			for s in [[af, bf], [af, -bf], [-af, bf], [-af, -bf]]:
				var d: Vector3 = b.pos + s[1] - a.pos - s[0]
				var need: float = a.def.body.x + b.def.body.x + 0.15
				var l := d.length()
				if l >= need or l < 0.01: continue
				var n := d / l
				var am: float = b.def.mass / (a.def.mass + b.def.mass)
				a.pos -= n * (need - l) * am
				b.pos += n * (need - l) * (1 - am)
				var into := (a.vel - b.vel).dot(n)
				if into <= 0: continue
				a.vel -= n * into * 1.35 * am
				b.vel += n * into * 1.35 * (1 - am)
				# a knock away from the middle turns the car
				a.spin += (s[0] as Vector3).cross(-n * into * 1.35 * am) / 3.0
				b.spin += (s[1] as Vector3).cross(n * into * 1.35 * (1 - am)) / 3.0
				if a.kind == 0 and a.burn > 0: ram(a, b)
				elif b.kind == 0 and b.burn > 0: ram(b, a)
				elif into > 5: emit("bump", [a.slot, into])

func ram(a: Car, b: Car) -> void:
	credit(a, b)
	b.toss(a.pos, 13, "smash")

func credit(a: Car, b: Car) -> void:
	if a == b or b.stun > 0.7 or b.ghost > 0 or b.shield > 0 or b.resting(): return
	a.hits += 1
	if going() and a.done == 0: a.score += 100
	emit("hit", [a.slot, b.slot])

func blow(c: Car, reach: float, hard: float, up: float, stun: float) -> void:
	for o in cars:
		if o == c or o.out or o.wreck > 0 or o.ghost > 0 or o.resting(): continue
		var d := o.pos - c.pos
		if d.length() > reach: continue
		credit(c, o)
		if o.shield > 0:
			o.shield = 0
			continue
		d.y = 0
		o.vel += (d.normalized() * hard + Vector3(0, up, 0)) / sqrt(o.def.mass)
		o.stun = maxf(o.stun, stun)
		o.flow = 1
		o.fair = false

func ahead(c: Car, reach: float) -> Car:
	var found: Car = null
	var low := reach
	for o in cars:
		if o == c or o.out or o.wreck > 0: continue
		var d := o.pos - c.pos
		if d.length() < low and d.normalized().dot(-Basis(c.rot).z) > 0.55:
			low = d.length()
			found = o
	return found

func hook(c: Car) -> void:
	var o := ahead(c, 70)
	if o == null:
		c.cd2 = 1.0
		emit("miss", [c.slot])
		return
	var d := (o.pos - c.pos).normalized()
	c.vel = d * maxf(c.vel.length(), o.vel.length() + 13) + Vector3(0, 7, 0)
	c.fair = true
	emit("rope", [c.slot, o.slot])

# --- rockets, boulders, mines and mud ---------------------------------------
func fire(c: Car, type: int) -> void:
	var f := -Basis(c.rot).z
	var o := ahead(c, 110)
	var s := {id=next_id, type=type, pos=c.pos + f * 2.8 + Vector3(0, 0.5, 0), vel=f * maxf(58, c.vel.length() + 26), owner=c.slot, target=o.slot if o else -1, life=3.2}
	if type == 2:
		var t := 1.1
		var goal := (o.pos + o.vel * t) if o else c.pos + f * 45
		s.pos = c.pos + Vector3(0, 1.6, 0)
		s.vel = (goal - s.pos) / t + Vector3(0, Defs.G * t / 2, 0)
		s.life = 4.0
	next_id += 1
	shots.append(s)

func mines(c: Car, many: int) -> void:
	var b := Basis(c.rot)
	for k in many: drop(3, c, c.pos + b.z * 3.2 + b.x * (k - (many - 1) / 2.0) * 3.2, 40.0)

func mud(c: Car) -> void:
	for k in 3: drop(4, c, c.pos + Basis(c.rot).z * (3.5 + k * 4.5), 9.0)

func drop(type: int, c: Car, p: Vector3, life: float) -> void:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1, 0), p - Vector3(0, 5, 0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty(): return
	shots.append({id=next_id, type=type, pos=hit.position + Vector3(0, 0.25, 0), vel=Vector3.ZERO, owner=c.slot, target=-1, life=life})
	next_id += 1
	if shots.size() > 40: shots.pop_front()

func fly() -> void:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.new()
	for s in shots:
		s.life -= DT
		if s.type <= 2:
			if s.type == 2: s.vel.y -= Defs.G * DT
			elif s.target >= 0 and cars[s.target].wreck <= 0:
				var want: Vector3 = (cars[s.target].pos - s.pos).normalized()
				s.vel = (s.vel.normalized().slerp(want, 0.075) if s.vel.normalized().dot(want) > -0.95 else want) * s.vel.length()
			else:
				var low: float = track.height(s.pos.x, s.pos.z) + 1.0
				if s.pos.y < low + 0.5: s.vel.y += 40 * DT
			q.from = s.pos
			q.to = s.pos + s.vel * DT
			var hit := space.intersect_ray(q)
			s.pos += s.vel * DT
			if not hit.is_empty():
				s.pos = hit.position
				s.life = 0
			for c in cars:
				if s.life > 0 and c.slot != s.owner and not c.out and c.wreck <= 0 and c.pos.distance_squared_to(s.pos) < 6.5: s.life = 0
			if s.life <= 0: boom(s, 5.0)
		else:
			for c in cars:
				if c.out or c.wreck > 0 or (c.slot == s.owner and s.life > (37.0 if s.type == 3 else 7.5)): continue
				var d: float = c.pos.distance_squared_to(s.pos)
				if s.type == 3 and d < 7:
					s.life = 0
					boom(s, 4.2)
					break
				elif s.type == 4 and d < 14 and c.grounded > 0 and c.muddy <= 0.2:
					c.muddy = 1.6
					emit("muddy", [c.slot, 0])
	shots = shots.filter(func(s): return s.life > 0)

func boom(s: Dictionary, reach: float) -> void:
	emit("boom", [s.pos, s.type])
	for c in cars:
		if c.out or c.wreck > 0 or c.pos.distance_to(s.pos) > reach or (c.slot == s.owner and s.type != 3): continue
		credit(cars[s.owner], c)
		c.toss(s.pos - cars[s.owner].vel * 0.02, 12, "blast")

func pick_up() -> void:
	for i in track.crates.size():
		if crate_back[i] > tick: continue
		for c in cars:
			if c.item == 0 and c.wreck <= 0 and not c.out and c.pos.distance_squared_to(track.crates[i].pos) < 6.5:
				crate_back[i] = tick + 600
				# those behind get the better toys
				var behind := float(c.place) / cars.size()
				c.item = [1, 1, 4, 5, 5][rng.randi() % 5] if rng.randf() < behind else [2, 3, 3, 4, 1][rng.randi() % 5]
				emit("crate", [i, c.slot, c.item, crate_back[i]])
				break
	for c in cars:
		if c.wreck > 0 or c.out: continue
		for i in track.rings.size():
			var r: Dictionary = track.rings[i]
			if c.pos.distance_squared_to(r.pos) > 9.5: continue
			var key := c.slot * 100 + i
			if ring_got.get(key, 0) > tick: continue
			ring_got[key] = tick + (900 if mode == 1 or practice else 1 << 30)
			var worth := int((300 if r.gold else 75) * c.flow)
			if going() and c.done == 0: c.score += worth
			c.energy = minf(c.full(), c.energy + (25 if not c.soaring else 20))
			emit("ring", [c.slot, i, worth])
	if practice and me and (not me.soaring or me.grounded >= 2):      # never a way to stay in the air
		me.cd1 = minf(me.cd1, 0.8)
		me.cd2 = minf(me.cd2, 0.8)
		if not me.soaring: me.energy = maxf(me.energy, 35)

# --- coming and going -------------------------------------------------------
## Somebody joins in the middle of a match: a bot hands over the wheel.
func join(p: Array) -> bool:
	for c in cars:
		if c.peer == 0 and not c.out and c.done == 0:
			seat(c.slot, [p[0], p[1], p[2], p[3], [0, 0, 0, 0, 0] if info.stock else p[4]])
			emit("seat", [c.slot, info.cars[c.slot]])
			return true
	return false

func leave(id: int) -> void:
	for c in cars:
		if c.peer == id:
			seat(c.slot, [0, c.title, c.kind, c.paint, c.ups])
			emit("seat", [c.slot, info.cars[c.slot]])
	queue.erase(id)
	acked.erase(id)

func now() -> Dictionary:
	var i := info.duplicate(true)
	i.tick = tick
	i.limit = limit
	return i

func send() -> void:
	var o := PackedFloat32Array([tick, 0, limit, cars.size(), shots.size()])
	for c in cars: c.pack(o)
	for s in shots: o.append_array([s.id, s.type, s.pos.x, s.pos.y, s.pos.z, s.vel.x, s.vel.y, s.vel.z, s.owner])
	for id in Net.multiplayer.get_peers():
		if cars.any(func(c): return c.peer == id):
			o[1] = acked.get(id, 0)
			Net.snap.rpc_id(id, o)

# --- everybody else ---------------------------------------------------------
func on_snap(s: PackedFloat32Array) -> void:
	if server or s.size() < 5 or int(s[3]) != cars.size() or s.size() != 5 + cars.size() * Car.SIZE + int(s[4]) * 9: return
	fresh = s
	snaps.append(s)
	if snaps.size() > 12: snaps.pop_front()

func on_event(type: String, a: Array) -> void:
	if server: return
	if type == "seat":
		seat(a[0], a[1])
		if cars[a[0]].peer == Net.my_id(): me = cars[a[0]]
	elif type == "crate": crate_back[a[0]] = a[3]
	elif type == "over": ended = true
	elif type in KNOWN and me and a[0] == me.slot and me.done == 0 and not ended: return
	happened.emit(type, a)

func guest_tick() -> void:
	if fresh.size(): settle()
	if snaps.is_empty(): return
	tick += 1
	if me == null or me.done > 0 or me.out or ended: return
	seq += 1
	var x: Array = command.call() if command.is_valid() else [0, 0.0, 0.0]
	mine.append([seq, x[0], x[1], x[2]])
	if mine.size() > 90: mine.pop_front()
	var out := PackedFloat32Array()
	for k in range(maxi(0, mine.size() - 4), mine.size()): out.append_array(mine[k])
	Net.commands.rpc_id(1, out)
	was_pos[me.slot] = me.pos
	was_rot[me.slot] = me.rot
	go_on(me, x, tick)
	for n in me.news:
		if n[0] in KNOWN: happened.emit(n[0], [me.slot, n[1]])
	me.news.clear()

func go_on(c: Car, x: Array, t: int) -> void:
	var go := t >= START
	c.step(x[0] if go else 0, x[1], x[2] if go else 0.0, t, DT)

## Takes over what the host says, and drives our own car again from there.
func settle() -> void:
	var s := fresh
	fresh = PackedFloat32Array()
	limit = int(s[2])
	var before := me.pos if me else Vector3.ZERO
	for i in cars.size(): cars[i].unpack(s, 5 + i * Car.SIZE)
	shots.clear()
	for i in int(s[4]):
		var o := 5 + cars.size() * Car.SIZE + i * 9
		shots.append({id=int(s[o]), type=int(s[o + 1]), pos=Vector3(s[o + 2], s[o + 3], s[o + 4]), vel=Vector3(s[o + 5], s[o + 6], s[o + 7]), owner=int(s[o + 8])})
	tick = int(s[0])
	var list := order()
	for i in list.size(): list[i].place = i + 1
	if me == null or me.done > 0 or me.out or ended: return
	mine = mine.filter(func(m): return m[0] > int(s[1]))
	for m in mine:
		tick += 1
		go_on(me, [m[1], m[2], m[3]], tick)
	me.news.clear()
	err += before - me.pos
	if err.length() > 6: err = Vector3.ZERO

func _process(dt: float) -> void:
	err *= exp(-9 * dt)
	if server or snaps.is_empty(): return
	clock += dt * 60
	var last: float = snaps[-1][0]
	clock = last if absf(clock - last) > 30 else lerpf(clock, last, 1 - exp(-3 * dt))

## Where to draw a car right now.
func pose(c: Car) -> Transform3D:
	var f := Engine.get_physics_interpolation_fraction()
	var ours := c == me and c.done == 0 and not c.out and not ended
	if server or ours:
		var a := was_pos[c.slot]
		if a.distance_squared_to(c.pos) > 25: return Transform3D(Basis(c.rot), c.pos)
		return Transform3D(Basis(was_rot[c.slot].slerp(c.rot, f)), a.lerp(c.pos, f) + (err if ours else Vector3.ZERO))
	var t := clock - LATE
	for i in range(snaps.size() - 1, 0, -1):
		if snaps[i - 1][0] <= t or i == 1:
			var a: PackedFloat32Array = snaps[i - 1]
			var b: PackedFloat32Array = snaps[i]
			var k := clampf((t - a[0]) / maxf(1, b[0] - a[0]), 0, 1.5)
			var o := 5 + c.slot * Car.SIZE
			var p := Vector3(a[o], a[o + 1], a[o + 2])
			var q := Vector3(b[o], b[o + 1], b[o + 2])
			if p.distance_squared_to(q) > 60: k = roundf(clampf(k, 0, 1))
			return Transform3D(Basis(Quaternion(a[o + 3], a[o + 4], a[o + 5], a[o + 6]).normalized().slerp(Quaternion(b[o + 3], b[o + 4], b[o + 5], b[o + 6]).normalized(), minf(k, 1))), p.lerp(q, k))
	return Transform3D(Basis(c.rot), c.pos)

func show_tick() -> float:
	return tick + Engine.get_physics_interpolation_fraction() - 1.0
