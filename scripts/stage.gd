class_name Stage
extends Node3D
## Behind the menus: the chosen car at the foot of the chosen mountain.
var map := 0
var world: World
var scenery: Scenery
var cam := Camera3D.new()
var car: Dictionary = {}
var shown := []
var close := 0.0            # 1 in the garage
var want_close := 0.0
var time := 0.0

func _init(m: int) -> void:
	map = m
	world = World.new()
	add_child(world)
	world.begin({map=m, mode=0, minutes=9, stock=true, skill=1, practice=true, cars=[[1] + Cfg.me()]}, true, 1)
	scenery = Scenery.new(world.track)
	add_child(scenery)
	add_child(cam)
	cam.current = true
	cam.far = 1400
	cam.fov = 50

func _process(dt: float) -> void:
	time += dt
	var me := Cfg.me()
	if shown != [me[1], me[2]]:
		shown = [me[1], me[2]]
		if car: car.node.queue_free()
		car = CarMesh.build(me[1], me[2])
		add_child(car.node)
		world.cars[0].setup(me[1], me[3])
	var c := world.cars[0]
	car.node.transform = world.pose(c)
	CarMesh.pose(car, c.kind, c.squash, sin(time * 0.5) * 0.4, 0, false, 0.5 + 0.5 * sin(time), time)
	scenery.tick(world.show_tick(), dt, cam.position, world)
	close = lerpf(close, want_close, 1 - exp(-4 * dt))
	var a := c.ahead(0) + PI + 0.62 + sin(time * 0.12) * 0.16 + close * 1.9
	var far := lerpf(9.5, 6.6, close)
	cam.position = car.node.position + Vector3(cos(a) * far, lerpf(2.6, 2.0, close), sin(a) * far)
	var to: Vector3 = car.node.position + Vector3(0, 0.9, 0)
	cam.look_at(to)
	cam.h_offset = -1.2 * (1 - close)
