extends Node
## The rules, one by one. Every line that starts with FAIL is a broken one.
var bad := 0
var w: World
var steps: Array[Callable] = []
var wait := 0

func ok(what: String, good: bool, more = "") -> void:
	if not good: bad += 1
	print("%s %s %s" % ["PASS" if good else "FAIL", what, "" if good else str(more)])

func _ready() -> void:
	money()
	talk()
	updates()
	steps = [flight, hop, tricks, fight, fall, skip, road, knock, show_, seats, wire]

func fresh(mode := 0, many := 3) -> void:
	if w: w.free()
	w = World.new()
	add_child(w)
	w.set_physics_process(false)
	w.begin({map=1 if steps and steps[0] == hop else 0, mode=mode, minutes=6, stock=true, skill=0, cars=World.lineup([[1, "Me", 0, 0, [0, 0, 0, 0, 0]]], many, 0, true, 3)}, true, 1)

func _physics_process(_d: float) -> void:
	wait += 1
	if wait == 1: fresh(2 if steps and steps[0] == knock else (1 if steps and steps[0] == show_ else 0))
	if wait < 4: return
	wait = 0
	if steps.is_empty():
		set_physics_process(false)
		print("suite: %d broken" % bad)
		get_tree().quit(1 if bad else 0)
		return
	for c in w.cars: c.space = w.get_world_3d().direct_space_state
	(steps.pop_front() as Callable).call()

func run(ticks: int, x := [0, 0.0, 0.0], freeze := true) -> void:
	w.command = func(): return x
	for i in ticks:
		if freeze: for k in w.bots: w.cars[k].stun = 0.5
		w.host_tick()

func flight() -> void:
	run(World.START + 60)
	var c := w.me
	var y := c.pos.y
	var try := func(many: int, x: Array) -> Array:       # [highest, sank fastest, ticks of thrust]
		c.put(0)
		c.energy = 100
		c.hop_cd = 0
		run(40)
		var a := [0.0, 0.0, 0]
		for i in many:
			w.command = func(): return x
			w.host_tick()
			a[0] = maxf(a[0], c.pos.y - y)
			a[1] = minf(a[1], c.vel.y)
			a[2] += int(c.boosting)
		return a
	var full: Array = try.call(150, [Car.BOOST, 0.0, -1.0])
	ok("nose up and thrust climbs", full[0] > 6 and full[0] < 11, full)
	ok("a tank is a short burst", full[2] > 55 and full[2] < 90, full)
	ok("and does not fill in the air", c.energy < 5, c.energy)
	var space_: Array = try.call(20, [Car.HOP, 0.0, 0.0])
	ok("there is no hop", space_[0] < 0.6, space_)
	run(200)
	ok("the tank fills on the ground", c.energy >= c.full() * 0.99, c.energy)
	var sink := func(th: float) -> float:
		c.put(0)
		c.pos.y += 40
		c.vel = -Basis(c.rot).z * 15
		w.command = func(): return [0, 0.0, th]
		for i in 60: w.host_tick()
		return c.vel.y
	ok("nose down dives", sink.call(1.0) < sink.call(0.0) - 4)
	c.put(0)
	c.pos.y += 40
	c.vel = -Basis(c.rot).z * 15
	c.energy = 100
	var f := -Basis(c.rot).z
	w.command = func(): return [Car.BOOST, 1.0, -0.3]
	for i in 45: w.host_tick()
	var v := c.vel
	ok("thrust steers in the air", rad_to_deg(Vector2(f.x, f.z).angle_to(Vector2(v.x, v.z))) > 25, v)
	w.practice = true
	c.put(0)
	c.pos.y += 60
	c.energy = 0
	c.cd1 = 4
	w.command = func(): return [0, 0.0, 0.0]
	for i in 60: w.host_tick()
	ok("practice gives no fuel or abilities in the air", c.energy < 1 and c.cd1 > 2.5, [c.energy, c.cd1])
	w.practice = false

func hop() -> void:
	run(World.START + 60)
	var y := w.me.pos.y
	var top := y
	w.command = func(): return [Car.HOP, 0.0, 0.0]
	for i in 60:
		w.host_tick()
		top = maxf(top, w.me.pos.y)
	ok("the hop lifts the car", top - y > 1.6 and top - y < 5, top - y)
	run(90)
	var top2 := y
	var t0 := w.tick
	w.command = func(): return [Car.HOP | (Car.BOOST if w.tick - t0 > 10 else 0), 0.0, 0.0]
	var low := 999.0
	for i in 100:
		w.host_tick()
		low = minf(low, w.me.energy)
		top2 = maxf(top2, w.me.pos.y)
	ok("thrusters carry it higher", top2 - y > top - y + 2.5, top2 - y)
	ok("and use energy", low < w.me.def.tank * 0.6, low)
	run(300)
	ok("which comes back on the ground", w.me.energy >= w.me.def.tank * 0.99, w.me.energy)

func tricks() -> void:
	run(World.START + 30)
	var c := w.me
	var was := c.score
	c.vel = Vector3(0, 19, 0)
	c.fair = true
	var t0 := w.tick
	w.command = func(): return [Car.DRIFT if w.tick - t0 > 5 and w.tick - t0 < 5 + 62 / c.def.air else 0, 0.0, 1.0]
	for i in 260: w.host_tick()
	ok("a flip gives points", c.flips == 1 and c.score - was >= 150, [c.flips, c.score - was])

func fight() -> void:
	run(World.START + 30)
	var me := w.me
	var o := w.cars[1]
	o.put(2, 0, -8)       # not in a camp, those are safe
	me.put(2, 0, 8)
	o.ghost = 0
	me.ghost = 0
	run(20)
	me.item = 1
	var was := o.pos
	run(1, [Car.ITEM, 0.0, 0.0], false)
	run(80)
	ok("a rocket finds the car in front", me.hits == 1 and o.pos.distance_to(was) > 1, [me.hits, o.pos.distance_to(was)])

func fall() -> void:
	run(World.START + 30)
	var c := w.me
	c.at = 3
	c.reach = 3
	c.pos += Vector3(60, 40, 0)
	run(400)
	ok("who falls starts again at the last camp", c.falls == 1 and c.at == w.track.camp_of(3), [c.falls, c.at])

func skip() -> void:
	run(World.START + 30)
	var c := w.me
	var was := c.score
	for i in Car.SKIP:
		run(1, [Car.RESET, 0.0, 0.0])
		run(90)
	ok("five tries and still at the start", c.at == 0, c.at)
	run(1, [Car.RESET, 0.0, 0.0])
	run(90)
	ok("then R leads around it, without points", c.at == w.track.next_camp(0) and c.score == was, [c.at, c.score - was])
	c.at = w.track.plats.size() - 2
	c.falls = Car.SKIP
	run(1, [Car.RESET, 0.0, 0.0])
	run(90)
	ok("around the last obstacle is the summit, and it counts", c.done > 0, [c.at, c.reach])

## Tyres and weight, on a large flat floor far above the mountain.
func road() -> void:
	var b := StaticBody3D.new()
	var s := CollisionShape3D.new()
	s.shape = BoxShape3D.new()
	(s.shape as BoxShape3D).size = Vector3(190, 2, 190)
	b.add_child(s)
	b.position = Vector3(0, 300, 0)
	w.add_child(b)
	PhysicsServer3D.body_set_state(b.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, b.global_transform)
	var c := w.me
	var ride := func(v: float, st: float, th: float, mud: float, many := 75) -> Dictionary:
		c.put(0)
		c.pos = Vector3(0, 301 + c.def.wheel + c.def.travel, 0)
		c.rot = Quaternion.IDENTITY
		c.energy = 0
		for i in 50: c.step(0, 0, 0, i, 1 / 60.0)
		c.vel = Vector3(0, 0, -v)
		var from := c.pos
		var a := {nose=0.0, lean=0.0, up=1.0, turn=0.0, far=0.0}
		for i in many:
			c.muddy = mud
			c.step(0, st, th, 50 + i, 1 / 60.0)
			var t := Basis(c.rot)
			if absf(t.z.y) > absf(a.nose): a.nose = t.z.y
			if absf(t.x.y) > absf(a.lean): a.lean = t.x.y
			a.up = minf(a.up, t.y.y)
			if th < 0 and c.vel.z > -0.5: break
		a.turn = absf(Vector2(0, -1).angle_to(Vector2(c.vel.x, c.vel.z)))
		a.far = c.pos.distance_to(from)
		return a
	for k in Defs.CARS.size():
		var who: String = Defs.CARS[k].name
		c.setup(k, [0, 0, 0, 0, 0])
		var brake: Dictionary = ride.call(20.0, 0.0, -1.0, 0.0)
		var gas: Dictionary = ride.call(0.0, 0.0, 1.0, 0.0)
		var slow: Dictionary = ride.call(12.0, 1.0, 0.4, 0.0)
		var quick: Dictionary = ride.call(24.0, 1.0, 0.4, 0.0)
		var mud: Dictionary = ride.call(20.0, 0.0, -1.0, 1.0, 200)
		ok(who + ": the nose dives when braking and lifts with the gas", brake.nose > 0.02 and gas.nose < -0.02, [brake.nose, gas.nose])
		ok(who + ": leans out of a bend, and never rolls over", slow.lean > 0.03 and minf(brake.up, minf(slow.up, quick.up)) > 0.85, [slow, quick])
		ok(who + ": runs wide when too fast", quick.turn < slow.turn * 0.85, [slow.turn, quick.turn])
		ok(who + ": stops in time, and later where it is slippery", brake.far < 12 and mud.far > brake.far * 1.3, [brake.far, mud.far])
	# a hit on the corner turns a car round
	var a := w.cars[0]
	var o := w.cars[1]
	for x: Car in [a, o]:
		x.ghost = 0
		x.wreck = 0
		x.out = false
		x.rot = Quaternion.IDENTITY
		x.spin = Vector3.ZERO
	a.pos = Vector3(0, 302, 0)
	o.pos = Vector3(1.0, 302, -3.4)
	a.vel = Vector3(0, 0, -15)
	o.vel = Vector3.ZERO
	w.touch()
	ok("a hit on the corner turns the car", absf(o.spin.y) > 0.2 and o.spin.length() < 8, o.spin)

func knock() -> void:
	run(World.START + int(Defs.KNOCK * 60) + 5)
	ok("last goat: the lowest is out", w.cars.filter(func(c): return c.out).size() == 1)
	run(int(Defs.KNOCK * 60) + 5)
	ok("and the last one left wins", w.ended)

func show_() -> void:
	run(World.START + int(Defs.AIR_SHOW * 60) + 5)
	ok("the trick show ends on time", w.ended)

func seats() -> void:
	run(World.START + 30)
	ok("a late player gets a seat", w.join([77, "Late", 4, 2, [5, 5, 5, 5, 5]]) and w.cars.any(func(c): return c.peer == 77 and c.kind == 4))
	ok("without upgrades when all cars are the same", w.cars.filter(func(c): return c.peer == 77)[0].ups == [0, 0, 0, 0, 0], w.cars[1].ups)
	w.leave(77)
	ok("and a bot takes over", not w.cars.any(func(c): return c.peer == 77) and w.bots.size() == 2)

func wire() -> void:
	run(World.START + 90, [Car.HOP, 0.3, 1.0])
	var o := PackedFloat32Array()
	w.me.pack(o)
	var c := w.cars[1]
	c.unpack(o, 0)
	ok("what is sent is what arrives", o.size() == Car.SIZE and c.pos.is_equal_approx(w.me.pos) and c.reach == w.me.reach)
	w.receive(1, PackedFloat32Array([NAN, INF, -5, 9e9, 1, 2]))
	w.receive(1, PackedFloat32Array([1]))
	run(30)
	ok("nonsense from the network does no harm", w.me.pos.is_finite())

func money() -> void:
	Cfg.money = 1200
	Cfg.upgrades = {}
	ok("an upgrade costs money", Cfg.buy(2, 0) and Cfg.money == 800 and Cfg.levels(2)[0] == 1)
	ok("the next one costs more", Cfg.buy(2, 0) and Cfg.money == 0)
	ok("no money, no upgrade", not Cfg.buy(2, 1) and Cfg.levels(2)[1] == 0)
	var a := Defs.stats(0, [0, 0, 0, 0, 0])
	var b := Defs.stats(0, [5, 5, 5, 5, 5])
	ok("upgrades make a car better", b.top > a.top and b.grip > a.grip and b.hop > a.hop and b.tank > a.tank)

func talk() -> void:
	ok("strange players are made safe", Net.tidy("x")[0] == "Player" and Net.tidy(["a\n[b]", 99, -4, [9, "x"]])[1] == Defs.CARS.size() - 1)

func updates() -> void:
	ok("only real versions", Updater.parse("v1.2.3") == "1.2.3" and Updater.parse("v1.2.3/../x") == "" and Updater.parse("1.2") == "" and Updater.parse("v1.2.3\n") == "")
	ok("newer is newer", Updater.newer("0.10.0", "0.9.9") and not Updater.newer("0.1.0", "0.1.0") and not Updater.newer("0.0.9", "0.1.0"))
	ok("no key, no trust", not Updater.signed("x".to_utf8_buffer(), PackedByteArray([1, 2]), []))
	var crypto := Crypto.new()
	var good := crypto.generate_rsa(3072)
	var evil := crypto.generate_rsa(3072)
	var file := Updater.file_for("9.0.0")
	var make := func(d: Dictionary) -> PackedByteArray: return JSON.stringify(d).to_utf8_buffer()
	var sign_ := func(data: PackedByteArray, k: CryptoKey) -> PackedByteArray:
		var h := HashingContext.new()
		h.start(HashingContext.HASH_SHA256)
		h.update(data)
		return crypto.sign(HashingContext.HASH_SHA256, h.finish(), k)
	var ours := [good.save_to_string(true)]
	var d := {game=Updater.GAME, version="9.0.0", files=[{name=file, size=5, sha256="a".repeat(64)}]}
	var data: PackedByteArray = make.call(d)
	ok("our signature counts", Updater.signed(data, sign_.call(data, good), ours))
	ok("a spare key counts too", Updater.signed(data, sign_.call(data, evil), [ours[0], evil.save_to_string(true)]))
	ok("another key does not", not Updater.signed(data, sign_.call(data, evil), ours))
	ok("a changed list does not", not Updater.signed(make.call({game="x"}), sign_.call(data, good), ours))
	ok("a good list is read", Updater.read(data, "9.0.0") == "" and Updater.latest == "9.0.0" and Updater.size == 5)
	Updater.latest = ""
	ok("not under another version", Updater.read(data, "9.0.1") != "")
	d.game = "io.github.bjornhellem.bloodknuckle"
	ok("not for another game", Updater.read(make.call(d), "9.0.0") != "")
	d.game = Updater.GAME
	d.version = "0.0.1"
	ok("never backwards", Updater.read(make.call(d), "0.0.1") != "")
	ok("and nothing was accepted", Updater.latest == "")
