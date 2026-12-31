extends Node
## How fast is a busy match? Every graphics level, in the window size of the settings. --map=0
var world: World
var view: View
var level := int(Cfg.args.get("from", 0))
var clock := -3.0
var times := PackedFloat32Array()
func _ready() -> void:
	Cfg.vsync = false
	Cfg.fps_max = 0
	Cfg.steady = false
	if Cfg.args.has("full"): DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	world = World.new()
	add_child(world)
	world.begin({map=maxi(0, Cfg.map), mode=0, minutes=9, stock=true, skill=2, cars=World.lineup([[0, "You", 0, 0, [0, 0, 0, 0, 0]]], 8, 2, true, 7)}, true, 0)
	view = View.new(world)
	add_child(view)
	view.focus = world.cars[0]
	view.menu_open = true
	use()
func use() -> void:
	Cfg.gfx = level
	Cfg.custom = {}
	Gfx.use(get_tree())
	Gfx.pace()
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	clock = -2.5
	times.clear()
func _process(dt: float) -> void:
	clock += dt
	if clock < 0: return
	times.append(dt)
	if clock < 5: return
	var a := Array(times)
	a.sort()
	var n := a.size()
	print("%s %-8s %5.0f fps, slowest 1%%: %4.0f fps, %d draw calls, window %s" % [world.track.def.key, Gfx.title(), n / clock, 1.0 / a[int(n * 0.99)], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), get_window().size])
	level += 1
	if level > int(Cfg.args.get("to", 4)): get_tree().quit()
	else: use()
