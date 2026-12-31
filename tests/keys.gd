extends Node
## Plays with real key presses, through the menus and the controls, as a person would.
var main: Node
func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await wait(60)
	Cfg.map = 0
	main.practice()
	await wait(60)
	while main.world == null or main.world.tick < World.START + 40: await wait(5)
	var c: Car = main.world.me
	var from := c.pos
	key(KEY_W, true)
	await wait(60)
	print("%s W drives, %.1f m" % ["PASS" if c.pos.distance_to(from) > 4 else "FAIL", c.pos.distance_to(from)])
	key(KEY_W, false)
	c.put(0)      # it may have rolled off by now
	await wait(70)
	key(KEY_S, true)
	key(KEY_SPACE, true)
	var y := c.pos.y
	var top := y
	for i in 45:
		await wait(1)
		top = maxf(top, c.pos.y)
	print("%s S and Space climb, %.1f m" % ["PASS" if top - y > 2 and c.wreck <= 0 and top - y < 9 else "FAIL", top - y])
	key(KEY_SPACE, false)
	key(KEY_S, false)
	await wait(200)
	key(KEY_SHIFT, true)
	await wait(20)
	print("%s Shift thrusts" % ["PASS" if c.boosting else "FAIL"])
	key(KEY_SHIFT, false)
	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	await wait(5)
	print("%s Esc pauses" % ["PASS" if main.menu.panel != null and get_tree().paused else "FAIL"])
	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	await wait(5)
	print("%s and goes on" % ["PASS" if main.menu.panel == null and not get_tree().paused else "FAIL"])
	get_tree().quit()
func wait(n: int) -> void:
	for i in n: await get_tree().physics_frame
func key(k: Key, on: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = on
	Input.parse_input_event(e)
