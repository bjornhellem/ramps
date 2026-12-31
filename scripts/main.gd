extends Node
## Starting and leaving matches, alone, over LAN, and as a dedicated server. The pages are in menu.gd.
var world: World = null
var view: View = null
var stage: Stage = null
var menu: Menu
var fps: Label
var again := 0.0                 # dedicated server and lobby: seconds until what comes next
var result := []

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS          # Esc must work in a pause too
	if Cfg.args.has("server"):
		Server.new(self)
		return
	Net.joined.connect(func(info): begin(info, false))
	Net.lobby_changed.connect(on_lobby)
	Net.failed.connect(func(why): leave(why))
	Net.lost.connect(func(why): leave(why))
	menu = Menu.new(self)
	add_child(menu)
	var top := CanvasLayer.new()
	top.layer = 20
	add_child(top)
	fps = menu.label(top, "", 17, Color(0.75, 1, 0.75))
	fps.position = Vector2(12, 4)
	fps.add_theme_constant_override("outline_size", 6)
	fps.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	if not Cfg.headless(): add_child(Pace.new())
	var beat := Timer.new()
	beat.wait_time = 0.5
	beat.autostart = true
	beat.process_mode = PROCESS_MODE_ALWAYS
	beat.timeout.connect(func():
		fps.visible = Cfg.fps_show
		fps.text = "%d FPS" % Engine.get_frames_per_second())
	add_child(beat)
	if Cfg.args.has("rehearse-update"):
		Updater.rehearse()
		return
	if Cfg.args.has("host"): host()
	elif Cfg.args.has("join") or Cfg.args.has("connect"): menu.join(Cfg.args.get("join", Cfg.args.get("connect", "")))
	elif Cfg.args.has("practice"): practice()
	elif Cfg.args.has("play"): alone()
	else: menu.title()
	if Cfg.args.has("check"): add_child(load("res://tests/check.gd").new())

static func pick_map(want: int, last := -1) -> int:
	if want >= 0: return want
	var m := randi() % Maps.RACE
	return m if m != last else (m + 1) % Maps.RACE

func make(players: Array, d: Dictionary) -> Dictionary:
	return {map=pick_map(d.map, world.info.map if world else -1), mode=d.mode, minutes=Defs.CLIMB_TIMES[d.time], stock=d.stock, skill=d.skill, cars=World.lineup(players, maxi(d.size, 1), d.skill, d.stock, randi())}

func alone() -> void:
	begin(make([[1] + Cfg.me()], {map=Cfg.map, mode=Cfg.mode, time=Cfg.time, stock=false, skill=Cfg.skill, size=Cfg.size}), true)

func practice() -> void:
	begin({map=Maps.PADDOCK, mode=0, minutes=99, stock=false, skill=0, practice=true, cars=[[1] + Cfg.me()]}, true)

func begin(info: Dictionary, server: bool) -> void:
	if not Cfg.headless():
		menu.loading(Maps.ALL[clampi(int(info.map), 0, Maps.ALL.size() - 1)])
		await get_tree().process_frame
		await get_tree().process_frame
	clear()
	result = []
	info.map = clampi(int(info.map), 0, Maps.ALL.size() - 1)
	world = World.new()
	world.process_mode = PROCESS_MODE_PAUSABLE
	add_child(world)
	world.begin(info, server, Net.my_id())
	Net.world = world
	world.happened.connect(event)
	if Cfg.headless():
		if world.me: world.command = func(): return [0, 0.0, 0.0]
	else:
		view = View.new(world)
		view.process_mode = PROCESS_MODE_PAUSABLE
		add_child(view)
		Sfx.music("race")
		view.open_menu(false)
	menu.close()

func clear() -> void:
	get_tree().paused = false
	for n in [view, world, stage]:
		if n: n.free()
	view = null
	world = null
	stage = null
	Net.world = null

func leave(why := "") -> void:
	Net.close()
	clear()
	menu.title(why)

func event(type: String, a: Array) -> void:
	if type != "over" or world.practice: return
	result = a[0]
	for i in result.size():
		var r: Array = result[i]
		if world.me and r[0] == world.me.slot:
			Cfg.races += 1
			if i == 0: Cfg.wins += 1
			Cfg.money += clampi(int(r[6]), 0, 3000)
			if world.mode == 0: Cfg.records[world.info.map] = maxi(Cfg.records.get(world.info.map, 0), int(r[1]))
			Cfg.save()
			Sfx.play("win" if i < 3 else "go")
	again = 25.0 if Net.online else 0.0
	await get_tree().create_timer(2.0).timeout
	if world and view and world.ended: menu.results()

func _process(dt: float) -> void:
	if again > 0:
		again -= dt
		if again <= 0 and Net.online and Net.is_server(): to_lobby()

# --- LAN --------------------------------------------------------------------
func host() -> void:
	if Net.host() != OK:
		menu.together("Could not host: another game is already using port %d." % Net.port)
		return
	Net.lobby_changed.emit()

func start_lobby() -> void:
	var l: Dictionary = Net.lobby
	l.playing = true
	Net.tell()
	var info := make(l.players, l)
	await begin(info, true)
	for p in l.players:
		if p[0] > 1 and p[0] in Net.multiplayer.get_peers(): Net.welcome.rpc_id(p[0], world.now())

func to_lobby() -> void:
	again = 0
	if Net.lobby.is_empty(): return
	Net.lobby.playing = false
	Net.tell()

func on_lobby() -> void:
	var l: Dictionary = Net.lobby
	if l.is_empty(): return
	if world:
		if l.playing: return
		clear()
	if Net.is_server() and not l.playing and l.players.size() >= int(Cfg.args.get("go", 99)):       # tests: start by itself
		start_lobby()
		return
	menu.lobby()

func _unhandled_input(e: InputEvent) -> void:
	if not world or not view or result: return
	if (e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_ESCAPE) or (e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_START):
		if menu.panel: resume()
		else: pause()
		get_viewport().set_input_as_handled()

func pause() -> void:
	view.open_menu(true)
	if not Net.online: get_tree().paused = true
	menu.pause()

func resume() -> void:
	get_tree().paused = false
	menu.close()
	view.open_menu(false)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and view and menu.panel == null and not Cfg.args.has("check") and not Cfg.args.has("perf"): pause()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST: Cfg.save()
