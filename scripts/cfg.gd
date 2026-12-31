extends Node
## Saved settings, the garage, and command line options.
const PATH := "user://settings.cfg"

var args := {}
var player_name := "Player"
var kind := 0
var paints := {}          # car -> paint
var mode := 0
var map := -1             # -1 is a new one every time
var time := 1             # which of Defs.CLIMB_TIMES
var size := 6
var skill := 1
var stock := false        # LAN: everybody without upgrades
var last_ip := ""
var volume := 0.8
var music := 0.5
var sens := 1.0
var stick := 1.0
var rumble := true
var shake := 0.6          # 0 turns every camera shake off
var sway := 1.0           # the camera leaning and stretching with speed; 0 is off
var full := false
var gfx := 2              # see gfx.gd
var custom := {}          # what was changed by hand
var fps_show := false
var fps_max := 60         # 40, 60, 120, or 0 for no limit
var vsync := true
var steady := true        # draw fewer pixels when frames come late
var news := true          # look for a new version at the start
var pad := false          # the last input came from a controller
# the garage
var money := 0
var upgrades := {}        # car -> levels
var wins := 0
var races := 0
var records := {}         # map -> best score

func _ready() -> void:
	for a in OS.get_cmdline_user_args() + (OS.get_cmdline_args() if OS.has_feature("template") else PackedStringArray()):
		var s := a.trim_prefix("--")
		args[s.get_slice("=", 0)] = s.substr(s.find("=") + 1) if "=" in s else "1"
	if OS.has_feature("dedicated_server"): args.server = "1"
	if not headless(): gfx = Gfx.guess()
	var c := ConfigFile.new()
	if not args.has("fresh") and c.load(PATH) == OK: read(c)
	if args.has("name"): player_name = clean(args.name, 16)
	if args.has("car"): kind = clampi(int(args.car), 0, Defs.CARS.size() - 1)
	if args.has("fighter"): kind = clampi(int(args.fighter), 0, Defs.CARS.size() - 1)
	if args.has("map") and Maps.find(args.map) >= 0: map = Maps.find(args.map)
	if args.has("mode"): mode = maxi(0, Defs.MODE_KEYS.find(args.mode)) if not str(args.mode).is_valid_int() else clampi(int(args.mode), 0, 2)
	if args.has("time"): time = clampi(int(args.time), 0, 3)
	if args.has("size"): size = clampi(int(args.size), 1, Defs.MAX_CARS)
	if args.has("skill"): skill = clampi(int(args.skill), 0, 3)
	if args.has("stock"): stock = true
	if args.has("gfx"):
		gfx = clampi(int(args.gfx), 0, 4)
		custom = {}
	Gfx.pace()
	Gfx.use.call_deferred(get_tree())
	window.call_deferred()

func number(c: ConfigFile, key: String, old: float, low: float, high: float) -> float:
	var v = c.get_value("g", key, old)
	return clampf(float(v), low, high) if (v is float or v is int) and is_finite(v) else old

func read(c: ConfigFile) -> void:
	player_name = clean(str(c.get_value("g", "name", player_name)), 16)
	last_ip = str(c.get_value("g", "ip", "")).left(60)
	kind = int(number(c, "car", 0, 0, Defs.CARS.size() - 1))
	mode = int(number(c, "mode", 0, 0, 2))
	map = int(number(c, "map", -1, -1, Maps.RACE - 1))
	time = int(number(c, "time", 1, 0, 3))
	size = int(number(c, "size", 6, 2, Defs.MAX_CARS))
	skill = int(number(c, "skill", 1, 0, 3))
	volume = number(c, "volume", volume, 0, 1)
	music = number(c, "music", music, 0, 1)
	sens = number(c, "sens", sens, 0.1, 4)
	stick = number(c, "stick", stick, 0.2, 3)
	shake = number(c, "shake", shake, 0, 1)
	sway = number(c, "sway", sway, 0, 1)
	gfx = int(number(c, "gfx", gfx, 0, 4))
	fps_max = int(number(c, "limit", 60, 0, 120))
	if fps_max not in [0, 40, 60, 120]: fps_max = 60
	money = int(number(c, "money", 0, 0, 9999999))
	wins = int(number(c, "wins", 0, 0, 9999999))
	races = int(number(c, "races", 0, 0, 9999999))
	for kv in [["stock", stock], ["rumble", rumble], ["full", full], ["fps", fps_show], ["vsync", vsync], ["steady", steady], ["news", news]]:
		var v = c.get_value("g", kv[0], kv[1])
		if v is bool:
			match kv[0]:
				"stock": stock = v
				"rumble": rumble = v
				"full": full = v
				"fps": fps_show = v
				"vsync": vsync = v
				"steady": steady = v
				"news": news = v
	var cu = c.get_value("g", "custom", {})
	if cu is Dictionary:
		for k in Gfx.OWN:
			if cu.has(k) and cu[k] is int: custom[k] = clampi(cu[k], 0, Gfx.OWN[k].size() - 1)
	var up = c.get_value("g", "upgrades", {})
	var pa = c.get_value("g", "paints", {})
	var re = c.get_value("g", "records", {})
	for k in Defs.CARS.size():
		if up is Dictionary and up.has(k): upgrades[k] = Defs.levels(up[k])
		if pa is Dictionary and pa.get(k) is int: paints[k] = clampi(pa[k], 0, Defs.PAINTS.size() - 1)
	for k in Maps.RACE:
		if re is Dictionary and re.get(k) is int: records[k] = maxi(0, re[k])

func save() -> void:
	if args.has("fresh") or args.has("server"): return
	var c := ConfigFile.new()
	for kv in [["name", player_name], ["ip", last_ip], ["car", kind], ["mode", mode], ["map", map], ["time", time], ["size", size], ["skill", skill], ["stock", stock], ["volume", volume], ["music", music],
			["sens", sens], ["stick", stick], ["rumble", rumble], ["shake", shake], ["sway", sway], ["full", full], ["gfx", gfx], ["custom", custom], ["fps", fps_show], ["limit", fps_max], ["vsync", vsync],
			["steady", steady], ["news", news], ["money", money], ["upgrades", upgrades], ["paints", paints], ["wins", wins], ["races", races], ["records", records]]:
		c.set_value("g", kv[0], kv[1])
	c.save(PATH)

## Our player, as others get to know it: [name, car, paint, upgrades].
func me() -> Array:
	return [player_name, kind, paints.get(kind, 0), levels(kind)]

func levels(k: int) -> Array:
	return Defs.levels(upgrades.get(k, []))

## Buys the next level. False when there is no next level or not enough money.
func buy(k: int, up: int) -> bool:
	var l := levels(k)
	if l[up] >= Defs.MAX_UP or money < Defs.PRICES[l[up]]: return false
	money -= Defs.PRICES[l[up]]
	l[up] += 1
	upgrades[k] = l
	save()
	return true

func headless() -> bool:
	return DisplayServer.get_name() == "headless"

func window() -> void:
	if headless() or args.has("shots"): return
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if full else DisplayServer.WINDOW_MODE_WINDOWED
	var is_ := DisplayServer.window_get_mode()
	if full != (is_ == DisplayServer.WINDOW_MODE_FULLSCREEN): DisplayServer.window_set_mode(want)

## Names come from other computers: drop control characters and limit the length.
static func clean(s: String, n: int) -> String:
	var out := ""
	for ch in s:
		if ch.unicode_at(0) >= 32 and ch.unicode_at(0) != 127: out += ch
	out = out.strip_edges().left(n)
	return out if out != "" else "Player"
