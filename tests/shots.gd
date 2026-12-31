extends Node
## Takes pictures of a bot. --map=0 --at=6,14 (seconds), or --plats=3,9 (starts there, --after=ticks) --gfx=4 --shots=folder
var world: World
var view: View
var times: Array = []
var plats: Array = []
var name_ := ""
var busy := false

func _ready() -> void:
	DisplayServer.window_set_size(Vector2i(1600, 900))
	world = World.new()
	add_child(world)
	var p := [[0, "You", Cfg.kind, 0, [0, 0, 0, 0, 0]]]
	world.begin({map=maxi(0, Cfg.map), mode=Cfg.mode, minutes=9, stock=true, skill=3, cars=World.lineup(p, int(Cfg.args.get("size", 6)), 2, true, 7)}, true, 0)
	view = View.new(world)
	add_child(view)
	view.focus = world.cars[0]
	view.menu_open = true
	if Cfg.args.has("plats"):
		for t in str(Cfg.args.plats).split(","): plats.append(int(t))
		times.append(World.START + 30)
		name_ = "start"
	else:
		for t in str(Cfg.args.get("at", "7,16,30")).split(","): times.append(int(float(t) * 60) + World.START)

## Hurries to just before the next picture.
func _physics_process(_d: float) -> void:
	if times and world.ready_ > 3:
		for i in 11:
			if world.tick < times[0] - 40: world.host_tick()

func _process(_d: float) -> void:
	if busy: return
	if times.is_empty():
		if plats.is_empty(): get_tree().quit()
		else:
			var i: int = plats.pop_front()
			name_ = "p%02d-%s" % [i, world.track.stages[world.track.plats[i].stage].name]
			world.cars[0].wreck = 0
			world.cars[0].put(i, 0, world.track.plats[i].hz * 0.3)
			world.cars[0].reach = i
			view.scenery.reached(i)
			times.append(world.tick + int(Cfg.args.get("after", 60)))
		return
	if world.tick >= times[0]:
		busy = true
		var t: int = times.pop_front()
		await RenderingServer.frame_post_draw
		var dir: String = Cfg.args.get("shots", "shots")
		DirAccess.make_dir_recursive_absolute(dir)
		var img := get_viewport().get_texture().get_image()
		img.resize(1600, 900)
		img.save_jpg("%s/%s-%d-g%d-%s.jpg" % [dir, world.track.def.key, Cfg.kind, Cfg.gfx, name_ if name_ else str((t - World.START) / 60)], 0.85)
		busy = false
