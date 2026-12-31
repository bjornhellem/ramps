extends Node
## Measures flying, car by car: how high and how far a tank carries. The obstacles are sized from this.
## --show=car prints the flight step by step.
var w: World
var wait := 0

func _physics_process(_d: float) -> void:
	wait += 1
	if wait == 1:
		w = World.new()
		add_child(w)
		w.set_physics_process(false)
		w.begin({map=0, mode=0, minutes=6, stock=true, skill=0, cars=World.lineup([[1, "Me", 0, 0, [0, 0, 0, 0, 0]]], 0, 0, true, 3)}, true, 1)
	if wait < 4: return
	var c := w.me
	c.space = w.get_world_3d().direct_space_state
	for k in Defs.CARS.size():
		var line := "%-10s" % Defs.CARS[k].name
		for x in [["tap", 0.2, 0.0, -1.0], ["half", 0.6, 0.0, -1.0], ["full", 9.0, 0.0, -1.0], ["lean", 9.0, 0.0, -0.6], ["fast", 9.0, 14.0, -0.6], ["with ability", 9.0, 14.0, -0.7]]:
			var r := flight(c, k, x[1], x[2], x[3], str(Cfg.args.get("show", "")) == str(k), x[0] == "with ability")
			line += " | %s up %.1f far %.1f at +3 %.1f %.1fs" % [x[0], r[0], r[1], r[2], r[3]]
		print(line)
	get_tree().quit()

## Stand (or roll at `v`), thrust for `t` seconds with the stick at `th`, then let go.
func flight(c: Car, k: int, t: float, v: float, th: float, show_: bool, all := false) -> Array:
	c.setup(k, [0, 0, 0, 0, 0])
	c.put(0, 0, 0)
	c.wreck = 0
	c.energy = 100
	c.hop_cd = 0
	c.cd1 = 0
	c.glide = 0
	c.burn = 0
	for i in 60: c.step(0, 0, 0, i, 1 / 60.0)
	c.energy = 100
	c.vel = -Basis(c.rot).z * v
	var a := c.pos
	var top := 0.0
	var far := 0.0
	var high := 0.0
	var time := 0.0
	for i in 400:
		c.step((Car.BOOST if i < t * 60 else 0) | (Car.A1 if all and c.energy <= 0 and i % 2 else 0), 0, th if i < t * 60 and (c.energy > 0 or c.burn > 0) else 0.0, 60 + i, 1 / 60.0)
		var d := Vector2(c.pos.x - a.x, c.pos.z - a.z).length()
		var y := c.pos.y - a.y
		if show_ and i % 6 == 0: print("  %.1f s up %.1f far %.1f nose %.0f v %.1f vy %.1f e %.0f g%d stun %.1f" % [i / 60.0, y, d, rad_to_deg(asin(-Basis(c.rot).z.y)), c.vel.length(), c.vel.y, c.energy, c.grounded, c.stun])
		top = maxf(top, y)
		if y > 3: high = d
		far = d
		time = i / 60.0
		if i > 30 and (y < 0.05 or c.grounded > 1) or c.wreck > 0: break
	return [top, far, high, time]
