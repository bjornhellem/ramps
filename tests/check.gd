extends Node
## Rides along in a real game for tests/run.sh. --check=host|guest --seconds=20 --worlds=2 (matches it must see)
var main: Node
var role := ""
var world: World = null
var bot: Bot
var worlds := 0
var moved := 0.0
var last := Vector3.ZERO
var fixes := PackedFloat32Array()
var before := Vector3.ZERO
var clock := 0.0
var rival := 0.0
var rival_was := Vector3.ZERO
var ended := false

func _ready() -> void:
	main = get_parent()
	role = Cfg.args.check
	process_physics_priority = 10
	Net.failed.connect(func(why): print("FAIL could not join: " + why); get_tree().quit(1))

func _physics_process(dt: float) -> void:
	clock += dt
	if main.world != world and main.world != null:
		world = main.world
		worlds += 1
		bot = Bot.new(3, worlds)
		world.command = func(): return bot.think(world.me, world, dt) if world.me and world.tick > World.START else [0, 0.0, 0.0]
		last = Vector3.ZERO
		ended = false
	if world == null or not is_instance_valid(world) or world.me == null: return give_up()
	var me := world.me
	if last != Vector3.ZERO and last.distance_to(me.pos) < 5: moved += last.distance_to(me.pos)
	last = me.pos
	for c in world.cars:
		if c != me:
			var p := world.pose(c).origin
			if rival_was != Vector3.ZERO and p.distance_to(rival_was) < 3: rival += p.distance_to(rival_was)
			rival_was = p
			break
	if not world.server and me.wreck <= 0: fixes.append(world.err.length())
	if role == "host" and worlds == 1 and clock > 13 and not ended:      # the match is over: back to the lobby, and the next one
		ended = true
		world.end()
		main.again = 2.0
	give_up()

func give_up() -> void:
	if clock < float(Cfg.args.get("seconds", 24)): return
	var a := Array(fixes)
	a.sort()
	var usual: float = a[a.size() / 2] if a else 0.0
	var bad: float = a[int(a.size() * 0.95)] if a else 0.0
	var good := worlds >= int(Cfg.args.get("worlds", 2)) and moved > 25 and rival > 10 and usual < 0.25 and bad < 2.0 and Net.online
	print("%s %s %s: %d matches, drove %.0f m, saw a rival go %.0f m, prediction off by %.2f m (worst 5%%: %.2f)" % ["PASS" if good else "FAIL", role, Cfg.player_name, worlds, moved, rival, usual, bad])
	set_physics_process(false)
	get_tree().quit(0 if good else 1)
