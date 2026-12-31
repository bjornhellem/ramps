class_name Menu
extends CanvasLayer
## Every page of the menus.
var main: Node
var panel: Control = null
var people: VBoxContainer = null
var lobby_was := []
var stage_map := -1

func _init(m: Node) -> void:
	main = m
	layer = 5
	process_mode = PROCESS_MODE_ALWAYS

# --- building blocks --------------------------------------------------------
func label(to: Node, t: String, px := 18, col := Ui.PALE, font: Font = null) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	l.add_theme_font_override("font", font if font else Ui.semi())
	if to is VBoxContainer: l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	to.add_child(l)
	return l

func heading(to: Node, t: String, px := 44, col := Ui.PALE) -> Label:
	var l := label(to, t, px, col, Ui.bold())
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return l

func button(to: Node, t: String, f: Callable, px := 20) -> Button:
	var b := Button.new()
	b.text = t
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", px)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(func(): Sfx.play("click", null, -2); f.call())
	to.add_child(b)
	return b

func row(to: Node, t: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	to.add_child(h)
	if t: 
		var l := label(h, t, 18, Ui.SOFT)
		l.custom_minimum_size.x = 150
	return h

func choices(to: Node, t: String, names: Array, now: int, f: Callable, columns := 0, px := 17) -> Array:
	var h: Container = row(to, t)
	if columns:
		var g := GridContainer.new()
		g.columns = columns
		g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_theme_constant_override("h_separation", 12)
		g.add_theme_constant_override("v_separation", 8)
		h.add_child(g)
		h = g
	var group := ButtonGroup.new()
	var out := []
	for i in names.size():
		var b := button(h, str(names[i]), func(): f.call(i), px)
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == now
		out.append(b)
	return out

func slider(to: Node, t: String, low: float, high: float, now: float, f: Callable, words: Callable, step := 0.05) -> HSlider:
	var h := row(to, t)
	var s := HSlider.new()
	s.min_value = low
	s.max_value = high
	s.step = step
	s.value = now
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(s)
	var l := label(h, words.call(now), 17)
	l.custom_minimum_size.x = 90
	s.value_changed.connect(func(v): f.call(v); l.text = words.call(v))
	return s

func check(to: Node, t: String, now: bool, f: Callable) -> CheckButton:
	var b := CheckButton.new()
	b.text = t
	b.button_pressed = now
	b.add_theme_font_size_override("font_size", 17)
	b.toggled.connect(f)
	to.add_child(b)
	return b

func close() -> void:
	if panel: panel.queue_free()
	panel = null
	people = null

func sheet(dim: Color) -> Control:
	close()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var bg := ColorRect.new()
	bg.color = dim
	bg.theme = Ui.theme()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	panel = bg
	focus.call_deferred()
	return bg

func focus() -> void:
	if panel and Cfg.pad:
		for b in panel.find_children("*", "BaseButton", true, false):
			if b.visible and not b.disabled:
				b.grab_focus()
				return

func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton and e.pressed and panel:
		Cfg.pad = true
		if get_viewport().gui_get_focus_owner() == null:
			focus()
			get_viewport().set_input_as_handled()

func column(to: Control, left: float, wide: float, gap := 12) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	v.offset_left = left
	v.offset_right = left + wide
	v.offset_top = 36
	v.offset_bottom = -36
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", gap)
	to.add_child(v)
	return v

func board(to: Node, wide: float, gap := 10) -> VBoxContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size.x = wide
	to.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	p.add_child(v)
	return v

## A page in front of the mountain and the car.
func page(close_up := false) -> Control:
	var map: int = Cfg.map if Cfg.map >= 0 else 0
	if main.world: main.clear()
	if not Cfg.headless():
		if main.stage and stage_map != map:
			main.stage.free()
			main.stage = null
		if main.stage == null:
			stage_map = map
			main.stage = Stage.new(map)
			main.add_child(main.stage)
		main.stage.want_close = 1.0 if close_up else 0.0
		Sfx.music("menu")
	var bg := sheet(Color(0, 0, 0, 0))
	bg.add_child(Ui.shade(Vector2(0, 0), Vector2(0.62, 0), 0.88))
	return bg

## A page over the match, or over the menu.
func middle(t: String, wide := 760.0) -> VBoxContainer:
	var bg := sheet(Color(0.02, 0.05, 0.06, 0.62))
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(c)
	var v := board(c, wide)
	heading(v, t, 42)
	return v

# --- the pages --------------------------------------------------------------
func title(why := "") -> void:
	var bg := page()
	var v := column(bg, 90, 430)
	var name_ := heading(v, "RAMPS", 128, Ui.HOT)
	name_.add_theme_constant_override("outline_size", 14)
	name_.add_theme_color_override("font_outline_color", Ui.DARK)
	label(v, "Four wheels, two horns, one very tall mountain", 20, Ui.PALE)
	v.add_child(Control.new())
	button(v, "Play", play, 30)
	button(v, "Play together", together, 30)
	button(v, "Practice", main.practice, 30)
	button(v, "Garage", garage, 30)
	button(v, "Settings", settings, 30)
	var more := HBoxContainer.new()
	more.add_theme_constant_override("separation", 14)
	v.add_child(more)
	button(more, "Update", update, 18)
	button(more, "About", about, 18)
	button(more, "Quit", func(): Cfg.save(); get_tree().quit(), 18)
	if why: label(v, why, 18, Ui.GOLD)
	var news := label(v, "Version %s" % Defs.VERSION, 14, Ui.SOFT)
	if Cfg.news and Updater.finished_build() and not Cfg.args.has("fresh"):
		if Updater.latest == "" and not Updater.asked: await Updater.check()
		if Updater.latest and is_instance_valid(news):
			news.text = "Version %s is ready. Choose Update to get it." % Updater.latest
			news.add_theme_color_override("font_color", Ui.GOLD)

func match_choices(v: VBoxContainer, changed: Callable) -> void:
	var about_ := []
	choices(v, "Game", Defs.MODES, Cfg.mode, func(i): Cfg.mode = i; about_[0].text = Defs.MODE_TEXT[i]; changed.call())
	about_.append(label(v, Defs.MODE_TEXT[Cfg.mode], 16, Ui.SOFT))
	about_[0].custom_minimum_size.y = 46
	var maps := ["Surprise me"] + Maps.ALL.slice(0, Maps.RACE).map(func(m): return m.name)
	choices(v, "Mountain", maps, Cfg.map + 1, func(i):
		Cfg.map = i - 1
		about_[1].text = map_text(Maps.ALL[Cfg.map]) if i else "A new mountain every time."
		changed.call(), 3, 16)
	about_.append(label(v, map_text(Maps.ALL[Cfg.map]) if Cfg.map >= 0 else "A new mountain every time.", 16, Ui.SOFT))
	choices(v, "Climb time", Defs.CLIMB_TIMES.map(func(m): return "%d min" % m), Cfg.time, func(i): Cfg.time = i; changed.call())
	choices(v, "Goats", range(2, 9), Cfg.size - 2, func(i): Cfg.size = i + 2; changed.call())
	choices(v, "Bots", Defs.SKILLS, Cfg.skill, func(i): Cfg.skill = i; changed.call())

func play() -> void:
	var bg := page()
	var v := column(bg, 90, 780)
	heading(v, "Play")
	var b := board(v, 780)
	match_choices(b, func(): pass)
	car_row(b, func(): pass)
	button(v, "Start", func(): Cfg.save(); main.alone(), 32)
	button(v, "Back", title)

func car_row(v: VBoxContainer, changed: Callable) -> void:
	var words := []
	choices(v, "Car", Defs.CARS.map(func(c): return c.name), Cfg.kind, func(i): Cfg.kind = i; words[0].text = car_text(i); changed.call(), 0, 16)
	words.append(label(v, car_text(Cfg.kind), 16, Ui.SOFT))

static func car_text(k: int) -> String:
	var c: Dictionary = Defs.CARS[k]
	return "%s. %s. %s.\n%s: %s.  %s: %s." % [c.tag, c.good, c.bad, c.a1, c.a1t, c.a2, c.a2t]

# --- LAN ---
func together(why := "") -> void:
	var bg := page()
	var v := column(bg, 90, 640)
	heading(v, "Play together")
	var b := board(v, 640)
	var h := row(b, "Your name")
	var n := LineEdit.new()
	n.text = Cfg.player_name
	n.max_length = 16
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.text_changed.connect(func(t): Cfg.player_name = Cfg.clean(t, 16))
	h.add_child(n)
	button(b, "Host a game", func(): Cfg.save(); main.host(), 26)
	label(b, "Games on this network", 18, Ui.SOFT)
	var list := VBoxContainer.new()
	list.custom_minimum_size.y = 130
	b.add_child(list)
	var h2 := row(b, "Address")
	var ip := LineEdit.new()
	ip.text = Cfg.last_ip
	ip.placeholder_text = "192.168.1.20"
	ip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h2.add_child(ip)
	ip.text_submitted.connect(func(t): join(t))
	button(h2, "Join", func(): join(ip.text))
	var said := label(b, why, 17, Ui.GOLD)
	button(v, "Back", title)
	if Net.blocked():
		said.text = "macOS keeps this game off your network. Open System Settings, Privacy & Security, Local Network, and turn it on for this app. Then come back here."
	while is_instance_valid(list) and list.is_inside_tree():
		var games := await Net.find_games()
		if not is_instance_valid(list): return
		for c in list.get_children(): c.queue_free()
		if games.is_empty(): label(list, "Looking...", 17, Ui.SOFT)
		for g in games:
			var x := button(list, "%s   %s   %d here%s" % [g.name, Defs.MODES[g.mode], g.players, "" if g.same else "   (other version)"], join.bind(g.address))
			x.disabled = not g.same
		await get_tree().create_timer(1.5).timeout

func join(address: String) -> void:
	Cfg.last_ip = address.strip_edges().left(60)
	Cfg.save()
	var v := middle("Joining")
	label(v, address, 20, Ui.SOFT)
	button(v, "Cancel", func(): Net.close(); together())
	if Net.join(address) != OK: together("That address does not look right.")

func lobby() -> void:
	var l: Dictionary = Net.lobby
	var now := [l.mode, l.map, l.time, l.size, l.skill, l.stock, l.playing]
	if people and is_instance_valid(people) and (now == lobby_was or Net.is_server()):
		show_people()
		return
	lobby_was = now
	if not Net.is_server(): Cfg.map = clampi(int(l.map), -1, Maps.RACE - 1)
	var bg := page()
	var v := column(bg, 90, 780, 6)
	heading(v, "Lobby", 34)
	var b := board(v, 780, 5)
	people = VBoxContainer.new()
	people.custom_minimum_size.y = 34
	b.add_child(people)
	show_people()
	if Net.is_server():
		match_choices(b, lobby_changed)
		check(b, "Same cars for all: nobody uses upgrades", Cfg.stock, func(on): Cfg.stock = on; lobby_changed())
	else:
		label(b, "%s on %s. %s" % [Defs.MODES[l.mode], Maps.ALL[l.map].name if l.map >= 0 else "a surprise", Defs.MODE_TEXT[l.mode]], 18)
		label(b, "The host starts the game." if not l.playing else "A match is going on. You join when a seat is free.", 17, Ui.GOLD)
	car_row(b, Net.choose)
	if Net.is_server():
		button(v, "Start", func(): Cfg.save(); main.start_lobby(), 24)
		var ips := Array(IP.get_local_addresses()).filter(func(a): return a.begins_with("192.168.") or a.begins_with("10."))
		label(v, "Friends find this game by themselves. If not, they can join %s" % (ips[0] if ips else "your address"), 16, Ui.SOFT)
	button(v, "Leave", func(): main.leave())

func lobby_changed() -> void:
	if Net.lobby.is_empty(): return
	for k in [["mode", Cfg.mode], ["map", Cfg.map], ["time", Cfg.time], ["size", Cfg.size], ["skill", Cfg.skill], ["stock", Cfg.stock]]: Net.lobby[k[0]] = k[1]
	Net.tell()

func show_people() -> void:
	for c in people.get_children(): c.queue_free()
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 34)
	people.add_child(g)
	for p in Net.lobby.players: label(g, "%s   %s%s" % [p[1], Defs.CARS[p[2]].name, "   (host)" if p[0] == 1 else ""], 20, Ui.HOT if p[0] == Net.my_id() else Ui.PALE)

# --- the garage ---
func garage(note := "") -> void:
	var bg := page(true)
	var v := column(bg, 70, 640, 10)
	var top := HBoxContainer.new()
	v.add_child(top)
	heading(top, "Garage").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading(top, "%d kr" % Cfg.money, 40, Ui.GOLD)
	var b := board(v, 640, 9)
	choices(b, "", Defs.CARS.map(func(c): return c.name), Cfg.kind, func(i): Cfg.kind = i; garage(), 3)
	label(b, car_text(Cfg.kind), 16, Ui.SOFT)
	var mine := Cfg.levels(Cfg.kind)
	for i in Defs.UPS.size():
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		b.add_child(h)
		var words := VBoxContainer.new()
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.add_theme_constant_override("separation", 0)
		h.add_child(words)
		label(words, Defs.UPS[i].name, 20)
		label(words, Defs.UPS[i].text, 14, Ui.SOFT)
		var dots := HBoxContainer.new()
		dots.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(dots)
		for k in Defs.MAX_UP:
			var d := Panel.new()
			d.custom_minimum_size = Vector2(20, 20)
			d.add_theme_stylebox_override("panel", Ui.board(Ui.HOT if k < mine[i] else Color(0.2, 0.28, 0.29), Color(0, 0, 0, 0), 0.2))
			dots.add_child(d)
		var full: bool = mine[i] >= Defs.MAX_UP
		var x := button(h, "Full" if full else "%d kr" % Defs.PRICES[mine[i]], func():
			if Cfg.buy(Cfg.kind, i):
				Sfx.play("buy")
				garage(), 18)
		x.size_flags_horizontal = Control.SIZE_SHRINK_END
		x.custom_minimum_size.x = 130
		x.disabled = full or Cfg.money < Defs.PRICES[mine[i]]
	var paint := HBoxContainer.new()
	paint.add_theme_constant_override("separation", 7)
	b.add_child(paint)
	label(paint, "Paint", 18, Ui.SOFT).custom_minimum_size.x = 70
	for i in Defs.PAINTS.size():
		var c: Color = Defs.PAINTS[i] if i else Defs.CARS[Cfg.kind].color
		var x := Button.new()
		x.custom_minimum_size = Vector2(38, 34)
		x.tooltip_text = "As it came" if i == 0 else ""
		var on: bool = Cfg.paints.get(Cfg.kind, 0) == i
		for s in ["normal", "hover", "pressed"]: x.add_theme_stylebox_override(s, Ui.board(c if s != "hover" else c.lightened(0.2), Ui.PALE if on else Color(0, 0, 0, 0.5), 0.14, 0, Vector2(4, 4)))
		x.pressed.connect(func(): Cfg.paints[Cfg.kind] = i; Sfx.play("click"); Cfg.save(); garage())
		paint.add_child(x)
	label(v, note if note else "Win matches to earn money. Even the last goat gets a little. %d wins in %d matches." % [Cfg.wins, Cfg.races], 16, Ui.SOFT)
	button(v, "Back", func(): Cfg.save(); title())

# --- settings ---
func settings(in_game := false) -> void:
	var bg := sheet(Color(0.02, 0.05, 0.06, 0.72))
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(c)
	var all := VBoxContainer.new()
	all.add_theme_constant_override("separation", 14)
	c.add_child(all)
	heading(all, "Settings")
	var two := HBoxContainer.new()
	two.add_theme_constant_override("separation", 18)
	all.add_child(two)
	var g := board(two, 700, 8)
	heading(g, "Picture", 26, Ui.HOT)
	var own := {}
	var level := []
	var refresh := func():
		level[0].text = Gfx.title()
		for k in own: own[k][Gfx.get_(k)].button_pressed = true
	var s := slider(g, "Quality", 0, 4, Cfg.gfx, func(v):
		Cfg.gfx = int(v)
		Cfg.custom = {}
		Gfx.use(get_tree())
		refresh.call(), func(_v): return "", 1.0)
	level.append(s.get_parent().get_child(-1))
	for k in Gfx.OWN:
		var what: String = k
		own[k] = choices(g, Gfx.TITLES[k], Gfx.OWN[k], Gfx.get_(k), func(i):
			Cfg.custom[what] = i
			if Gfx.OWN.keys().all(func(x): return Gfx.get_(x) == Gfx.LEVELS[Cfg.gfx][x]): Cfg.custom = {}
			Gfx.use(get_tree())
			level[0].text = Gfx.title(), 5 if k == "effects" else 0, 14)
	refresh.call()
	var limits := [40, 60, 120, 0]
	choices(g, "FPS limit", ["40", "60", "120", "None"], limits.find(Cfg.fps_max), func(i): Cfg.fps_max = limits[i]; Gfx.pace(), 0, 14)
	var h := GridContainer.new()
	h.columns = 2
	h.add_theme_constant_override("h_separation", 30)
	g.add_child(h)
	check(h, "Show FPS", Cfg.fps_show, func(on): Cfg.fps_show = on)
	check(h, "Keep it smooth by itself", Cfg.steady, func(on): Cfg.steady = on)
	check(h, "VSync", Cfg.vsync, func(on): Cfg.vsync = on; Gfx.pace())
	check(h, "Full screen", Cfg.full, func(on): Cfg.full = on; Cfg.window())
	var r := board(two, 560, 8)
	heading(r, "Sound", 26, Ui.HOT)
	var percent := func(v): return "%d%%" % roundi(v * 100) if v > 0 else "Off"
	slider(r, "Sounds", 0, 1, Cfg.volume, func(v): Cfg.volume = v; Sfx.volume(), percent)
	slider(r, "Music", 0, 1, Cfg.music, func(v): Cfg.music = v; Sfx.volume(), percent)
	heading(r, "Camera", 26, Ui.HOT)
	slider(r, "Shaking", 0, 1, Cfg.shake, func(v): Cfg.shake = v, percent)
	slider(r, "Speed effects", 0, 1, Cfg.sway, func(v): Cfg.sway = v, percent)
	heading(r, "Controls", 26, Ui.HOT)
	slider(r, "Mouse", 0.1, 3, Cfg.sens, func(v): Cfg.sens = v, percent)
	slider(r, "Right stick", 0.2, 3, Cfg.stick, func(v): Cfg.stick = v, percent)
	check(r, "Vibration", Cfg.rumble, func(on): Cfg.rumble = on)
	button(r, "Keys and buttons", func(): controls(in_game))
	check(r, "Look for updates at the start", Cfg.news, func(on): Cfg.news = on)
	button(all, "Back", func():
		Cfg.save()
		if in_game: pause()
		else: title(), 24)

## While flying is being tried out, say which mountains still have the hop.
func map_text(m: Dictionary) -> String:
	return m.text + ("" if m.has("flight") else " HOP: the old jump and thrusters.")

func controls(in_game := false) -> void:
	var v := middle("Keys and buttons", 900)
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 40)
	g.add_theme_constant_override("v_separation", 7)
	v.add_child(g)
	for r in [["", "Keyboard and mouse", "Controller"], ["Drive, brake, reverse", "W  S", "Right and left trigger"], ["Steer", "A  D", "Left stick"],
		["Thrusters: push where the nose points", "Space or Shift", "A or B"], ["In the air: nose up, nose down", "S  W", "Left stick"],
		["On the ground: brake, and turn on the spot", "C or right mouse button", "LB"], ["In the air: hold and steer to flip and roll", "C or right mouse button", "LB"],
		["Your car's two abilities", "Q  E", "X  Y"], ["Use what you picked up", "F or left mouse button", "RB"], ["Back to the last camp", "R", "Back"], ["Look around", "Mouse", "Right stick"], ["Pause", "Esc", "Start"]]:
		for i in 3: label(g, r[i], 18, Ui.HOT if r[0] == "" else (Ui.PALE if i else Ui.SOFT))
	label(v, "A wall in front of you? Stop a car's length away, hold S and the thrusters, and let go of S when you are above the edge. The tank fills again after a second on the ground. Mountains marked HOP still have the old jump on Space, and thrusters on Shift.", 18, Ui.GOLD)
	button(v, "Back", func(): settings(in_game))

func pause() -> void:
	var v := middle("Paused" if not Net.online else "Menu", 520)
	button(v, "Go on", main.resume, 26)
	if main.world.practice:
		choices(v, "Car", Defs.CARS.map(func(c): return c.name), Cfg.kind, func(i): Cfg.kind = i, 3)
		button(v, "Drive it", func(): Cfg.save(); main.practice())
	button(v, "Settings", settings.bind(true))
	button(v, "Leave the mountain", func(): Cfg.save(); main.leave())

func loading(m: Dictionary) -> void:
	var bg := sheet(Color(0.03, 0.065, 0.075, 1))
	var v := column(bg, 90, 900)
	heading(v, m.name, 74, Ui.HOT)
	label(v, m.text, 24)

func results() -> void:
	var w: World = main.world
	main.view.open_menu(true)
	var bg := sheet(Color(0.02, 0.05, 0.06, 0.35))
	bg.add_child(Ui.shade(Vector2(0, 0), Vector2(0.9, 0), 0.85))
	var v := column(bg, 90, 860)
	var rank := 0
	var pay := 0
	for i in main.result.size():
		if w.me and main.result[i][0] == w.me.slot:
			rank = i + 1
			pay = main.result[i][6]
	heading(v, "You won!" if rank == 1 else ("%s place" % Hud.th(rank) if rank else "The match is over"), 64, Ui.GOLD if rank == 1 else Ui.PALE)
	var b := board(v, 860)
	var g := GridContainer.new()
	g.columns = 7
	g.add_theme_constant_override("h_separation", 26)
	g.add_theme_constant_override("v_separation", 6)
	b.add_child(g)
	for t in ["", "Goat", "Points", "Longest jump", "Time in the air", "Flips", "Hits"]: label(g, t, 16, Ui.SOFT)
	for i in main.result.size():
		var r: Array = main.result[i]
		var c := w.cars[r[0]]
		var col := Ui.HOT if c == w.me else Ui.PALE
		for t in [str(i + 1), c.title, str(int(r[1])), "%d m" % r[2], "%d s" % r[3], str(int(r[4])), str(int(r[5]))]: label(g, t, 20, col, Ui.bold() if c == w.me else null)
	if rank: heading(v, "+%d kr" % pay, 40, Ui.GOLD)
	if Net.online:
		if Net.is_server(): button(v, "Back to the lobby", main.to_lobby, 26)
		else: label(v, "The host takes everybody back to the lobby in a moment.", 18, Ui.SOFT)
		button(v, "Leave", func(): main.leave())
	else:
		button(v, "Climb again", main.alone, 28)
		button(v, "Garage", garage)
		button(v, "Main menu", func(): main.leave())

func update() -> void:
	var v := middle("Update")
	var words := label(v, "Looking for a new version...", 20)
	words.custom_minimum_size.y = 90
	var go := button(v, "Download and restart", func(): pass, 24)
	go.visible = false
	var back := button(v, "Back", func():
		if Updater.busy: Updater.cancel()
		else: title())
	if not Updater.finished_build():
		words.text = "This copy runs from the source code. Get new versions with git pull."
		return
	var why := await Updater.check()
	if not is_instance_valid(words): return
	if why:
		words.text = why
		return
	words.text = "Version %s is out, %d MB.\n\n%s" % [Updater.latest, maxi(1, Updater.size >> 20), Updater.notes]
	go.visible = true
	var show := func(t: String): if is_instance_valid(words): words.text = t
	go.pressed.connect(func():
		go.visible = false
		back.text = "Stop"
		Updater.progress.connect(show)
		var said := await Updater.install()
		Updater.progress.disconnect(show)
		if said == "":
			Cfg.save()
			Updater.restart()
		elif is_instance_valid(words):
			words.text = said
			back.text = "Back")

func about() -> void:
	var v := middle("About Ramps")
	label(v, "Co-programmed by bjornhellem and Claude.", 20)
	label(v, "The mountains, cars, goats, sounds and music were made for this game, by code. It runs on Godot Engine, which is free software under the MIT license: godotengine.org/license", 18, Ui.SOFT)
	label(v, "No goats were flipped in the making of this game. They did it themselves.", 18, Ui.SOFT)
	button(v, "Back", title)
