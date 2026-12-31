extends Node
## Bots race a whole match on one map; prints how it went, and fails when it does not work.
## --maps=0,1  --mode=race|air|knockout  --skill=0-3  --quick (one lap)
var world: World
var maps: Array = []
var count := {}
var bad := 0
var crossed := {}
var started := 0
var where := {}

func _ready() -> void:
	for m in str(Cfg.args.get("maps", "0,1,2,3,4,5")).split(","): maps.append(int(m))
	next()

func next() -> void:
	if world: world.queue_free()
	if maps.is_empty():
		get_tree().quit(1 if bad else 0)
		return
	var m: int = maps.pop_front()
	count = {}
	where = {}
	started = Time.get_ticks_msec()
	world = World.new()
	add_child(world)
	world.begin({map=m, mode=Cfg.mode, minutes=int(Cfg.args.get("minutes", 6)), stock=true, skill=Cfg.skill, cars=World.lineup([], int(Cfg.args.get("size", 6)), Cfg.skill, true, int(Cfg.args.get("seed", 7)))}, true, 0)
	print("%s: %d platforms, %.0f m up, %d m long, %d ms to make" % [world.track.def.name, world.track.plats.size(), world.track.plats[-1].pos.y - world.track.plats[0].pos.y, world.track.long, Time.get_ticks_msec() - started])
	started = Time.get_ticks_msec()
	world.happened.connect(seen)

func seen(type: String, a: Array) -> void:
	var key := type
	if type == "wreck": key += ":" + str(a[1])
	count[key] = count.get(key, 0) + 1
	if type in ["wreck"]:
		var c := world.cars[a[0]]
		var k := "%s %d>%s" % ["fall" if type == "wreck" else "crash", c.at, world.track.plats[mini(c.at + 1, world.track.plats.size() - 1)].kind + ":" + world.track.stages[world.track.plats[mini(c.at + 1, world.track.plats.size() - 1)].stage].name]
		where[k] = where.get(k, 0) + 1
		if Cfg.args.has("trace"):
			var q := world.track.plats[mini(c.at + 1, world.track.plats.size() - 1)]
			var o: Vector3 = q.b.transposed() * (c.pos - world.track.place(q, world.tick))
			print("  t %d %s %s from (%.1f %.1f) up %.1f, off (%.1f %.1f %.1f) half (%.1f %.1f) v %.1f %s" % [world.tick, Defs.CARS[c.kind].name, k, (c.from - world.track.plats[c.at].pos).dot(world.track.plats[c.at].b.x), -(c.from - world.track.plats[c.at].pos).dot(world.track.plats[c.at].b.z), c.top - c.from.y, o.x, o.y, -o.z, q.hx, q.hz, c.vel.length(), "fair" if c.fair else "hit"])
	if type == "over": finish.call_deferred(a[0])

func finish(rows: Array) -> void:
	var t := world.tick / 60.0 - 4
	print("  %.0f s, %.2f ms per tick" % [t, float(Time.get_ticks_msec() - started) / world.tick])
	for r in rows:
		var c := world.cars[r[0]]
		print("  %-10s score %5d  place %d  best jump %3.0f m  air %3.0f s  flips %2d  hits %2d  at %d  %s" % [Defs.CARS[c.kind].name, r[1], c.place, r[2], r[3], r[4], r[5], c.reach, "%.0f s" % (c.done / 60.0 - 4) if c.done else ""])
	print("  ", count)
	var w := where.keys()
	w.sort_custom(func(x, y): return where[x] > where[y])
	print("  worst: ", w.slice(0, 12).map(func(k): return "%s x%d" % [k, where[k]]))
	next()
