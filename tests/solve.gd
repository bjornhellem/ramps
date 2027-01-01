extends Node
## Can every car get past every obstacle? One bot at a time, alone, on every map, with no upgrades.
## Prints each platform where a car gave up, and fails if any car had to skip one or never got to the top.
## Bots have bad days, so a car that gave up somewhere tries that climb again with other luck, up to three times.
## --maps=0,1 --kinds=0,1 --trace=platform
var bad := 0
var jobs := []
var w: World = null
var falls := {}
var skips := []
var kind := 0
var first := 3
var luck := 0
var unsolved := {}

func _ready() -> void:
	for m in str(Cfg.args.get("maps", "0")).split(","):
		for k in str(Cfg.args.get("kinds", "0,1,2,3,4,5")).split(","): jobs.append([int(m), int(k), 0])

func _physics_process(_d: float) -> void:
	if w == null:
		if jobs.is_empty():
			get_tree().quit(1 if bad else 0)
			return
		var j: Array = jobs.pop_front()
		kind = j[1]
		luck = j[2]
		falls = {}
		skips = []
		w = World.new()
		add_child(w)
		w.set_physics_process(false)
		w.begin({map=j[0], mode=0, minutes=9, stock=true, skill=3, cars=[[0, "Solo", kind, 0, [0, 0, 0, 0, 0]]]}, true, 0)
		w.happened.connect(seen)
		if luck: w.bots[0].rng.seed = luck * 1000 + kind
		first = 3
		return
	first -= 1
	if first > 0: return
	var c := w.cars[0]
	c.space = w.get_world_3d().direct_space_state
	for i in 600:
		w.host_tick()
		if Cfg.args.has("trace") and c.at == int(Cfg.args.trace) and w.tick % 6 == 0:
			var p := w.track.plats[c.at]
			var r: Vector3 = p.b.transposed() * (c.pos - w.track.place(p, w.tick))
			print("   t%d (%.1f %.1f %.1f) half %.1f %.1f v %.1f vy %.1f up %.1f g%d e%.0f falls %d ang %s" % [w.tick, r.x, r.y, -r.z, p.hx, p.hz, c.vel.length(), c.vel.y, Basis(c.rot).y.y, c.grounded, c.energy, c.falls, w.bots.values()[0].why if w.bots is Dictionary else w.bots[0].why])
		if c.done or w.ended or w.tick > World.START + 9 * 3600:
			finish(c)
			return

func seen(type: String, a: Array) -> void:
	if type != "wreck": return
	var c := w.cars[0]
	if a[1] == "reset" and c.falls >= Car.SKIP: skips.append(c.at)
	falls[c.at] = falls.get(c.at, 0) + 1

func finish(c: Car) -> void:
	var key := [w.info.map, kind]
	var still := skips.filter(func(x): return luck == 0 or x in unsolved.get(key, []))
	unsolved[key] = still
	if still or not c.done:
		if luck < 3: jobs.append([w.info.map, kind, luck + 1])
		else: bad += 1
	var worst := falls.keys()
	worst.sort_custom(func(x, y): return falls[x] > falls[y])
	var name_at := func(x): return "%d>%s" % [x, w.track.stages[w.track.plats[x + 1].stage].name]
	print(("" if luck == 0 else "again: ") + "%s %s: %s, %d falls, skipped %s; worst %s" % [w.track.def.key, Defs.CARS[kind].name, "%d s" % (c.done / 60 - 4) if c.done else "STOPPED at %d of %d" % [c.reach, w.track.plats.size() - 1], falls.values().reduce(func(x, y): return x + y, 0), skips.map(name_at), worst.slice(0, 4).map(func(x): return "%s x%d" % [name_at.call(x), falls[x]])])
	w.free()
	w = null
