extends Node
## Pictures of every page. --shots=folder
var main: Node
func _ready() -> void:
	DisplayServer.window_set_size(Vector2i(1600, 900))
	Cfg.money = 2650
	Cfg.upgrades = {0: [3, 1, 5, 0, 2]}
	Cfg.map = 0
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await wait(80)
	var m: Menu = main.menu
	await shot("title")
	for p in ["play", "together", "garage", "settings", "controls", "about", "update"]:
		m.call(p)
		await wait(70 if p in ["garage", "together"] else 12)
		await shot(p)
	m.title()
	main.host()
	await wait(20)
	await shot("lobby")
	main.leave()
	Cfg.map = 4
	Cfg.size = 6
	await main.begin(main.make([[1] + Cfg.me()], {map=4, mode=0, time=1, stock=false, skill=2, size=6}), true)
	await wait(60)
	main.pause()
	await wait(10)
	await shot("pause")
	main.resume()
	for i in 1500: main.world.host_tick()
	main.world.end()
	await wait(150)
	await shot("results")
	get_tree().quit()

func wait(n: int) -> void:
	for i in n: await get_tree().process_frame

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	var dir: String = Cfg.args.get("shots", "shots")
	DirAccess.make_dir_recursive_absolute(dir)
	var img := get_viewport().get_texture().get_image()
	img.resize(1600, 900)
	img.save_jpg("%s/menu-%s.jpg" % [dir, n], 0.88)
