class_name Server
extends Node
## The dedicated server: no screen, no host player. Matches follow each other by themselves, bots fill the empty seats.
const HELP := """%s dedicated server %s

  --port=N          UDP port for the game (%d)
  --name=TEXT       what players see in the list
  --map=NAME        %s, or "any" (any)
  --mode=NAME       %s (climb)
  --time=N          minutes for a climb: %s (9)
  --bots=N          bots fill the match up to N cars, 1-8 (6)
  --skill=N         how good bots are, 0-3 (1)
  --max-players=N   1-8 (8)
  --stock           nobody may use upgrades from the garage
  --help            this text
"""
const KNOWN := ["server", "port", "name", "map", "mode", "time", "bots", "skill", "max-players", "stock", "help", "fresh", "headless", "rounds"]
var main: Node
var had := 0

func _init(m: Node) -> void:
	main = m
	name = "Server"
	m.add_child.call_deferred(self)

func fail(why: String) -> void:
	printerr(why + "\nTry --help.")
	get_tree().quit(2)

func whole(key: String, low: int, high: int) -> bool:
	if not Cfg.args.has(key): return true
	var s: String = Cfg.args[key]
	if s.is_valid_int() and int(s) >= low and int(s) <= high: return true
	fail("--%s must be a number from %d to %d, not \"%s\"." % [key, low, high, s])
	return false

func _ready() -> void:
	var a: Dictionary = Cfg.args
	if a.has("help"):
		print(HELP % [Defs.TITLE, Defs.VERSION, Net.PORT, ", ".join(Maps.ALL.slice(0, Maps.RACE).map(func(m): return m.key)), ", ".join(Defs.MODE_KEYS), ", ".join(Defs.CLIMB_TIMES)])
		get_tree().quit()
		return
	for k in a:
		if k not in KNOWN and not k.begins_with("res:") and not k.begins_with("-"): return fail("There is no option --%s." % k)
	if not (whole("port", 1, 65535) and whole("bots", 1, 8) and whole("skill", 0, 3) and whole("max-players", 1, 8)): return
	if a.has("map") and a.map != "any" and (Maps.find(a.map) < 0 or Maps.find(a.map) >= Maps.RACE): return fail("There is no map called \"%s\"." % a.map)
	if a.has("mode") and a.mode not in Defs.MODE_KEYS: return fail("There is no mode called \"%s\"." % a.mode)
	if a.has("time"):
		if not a.time.is_valid_int() or int(a.time) not in Defs.CLIMB_TIMES: return fail("--time must be one of %s." % ", ".join(Defs.CLIMB_TIMES))
		Cfg.time = Defs.CLIMB_TIMES.find(int(a.time))
	Cfg.map = -1 if a.get("map", "any") == "any" else Maps.find(a.map)
	Cfg.size = int(a.get("bots", 6))
	Cfg.skill = int(a.get("skill", 1))
	Cfg.mode = maxi(0, Defs.MODE_KEYS.find(a.get("mode", "climb")))
	Cfg.stock = a.has("stock")
	Cfg.player_name = Cfg.clean(a.get("name", "Ramps server"), 24)
	Engine.max_fps = 60
	var err := Net.host(true)
	if err != OK:
		printerr("Cannot open UDP port %d: %s. Is another server running? Choose another with --port." % [Net.port, error_string(err)])
		get_tree().quit(1)
		return
	Net.lobby_changed.connect(people)
	next()
	print("%s %s server ready on UDP port %d%s" % [Defs.TITLE, Defs.VERSION, Net.port, ", found by players through port %d" % Net.DISCOVERY if Net.beacon else ". Players must join by address"])
	if Updater.finished_build() and not a.has("fresh"):
		if await Updater.check() == "": print("Version %s is out: download it from https://github.com/%s/releases" % [Updater.latest, Updater.REPO])

func next() -> void:
	var l: Dictionary = Net.lobby
	l.playing = true
	Net.tell()
	var info: Dictionary = main.make(l.players, l)
	main.clear()
	main.world = World.new()
	main.add_child(main.world)
	main.world.dedicated = true
	main.world.begin(info, true, 0)
	Net.world = main.world
	main.world.happened.connect(event)
	for p in l.players:
		if p[0] in Net.multiplayer.get_peers(): Net.welcome.rpc_id(p[0], main.world.now())
	print("Now playing %s on %s" % [Defs.MODES[info.mode], Maps.ALL[info.map].name])

func people() -> void:
	var n: int = Net.lobby.players.size()
	if had == 0 and n > 0 and main.world.tick > World.START + 300: next.call_deferred()      # a fresh start for the first one
	had = n
	Engine.max_fps = 60 if n else 15          # nobody here: rest

func event(type: String, a: Array) -> void:
	if type != "over": return
	print("%s won" % main.world.cars[a[0][0][0]].title)
	await get_tree().create_timer(12.0).timeout
	next()
