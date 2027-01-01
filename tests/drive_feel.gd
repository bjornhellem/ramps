extends Node
## Measures how the cars drive, car by car: braking, bends, sliding and how far the body leans. For tuning.
var w: World
var wait := 0

func _physics_process(_d: float) -> void:
	wait += 1
	if wait == 1:
		w = World.new()
		add_child(w)
		w.set_physics_process(false)
		w.begin({map=0, mode=0, minutes=6, stock=true, skill=0, cars=World.lineup([[1, "Me", 0, 0, [0, 0, 0, 0, 0]]], 0, 0, true, 3)}, true, 1)
		# a large flat field far above everything
		var b := StaticBody3D.new()
		var s := CollisionShape3D.new()
		s.shape = BoxShape3D.new()
		(s.shape as BoxShape3D).size = Vector3(190, 2, 190)
		b.add_child(s)
		b.position = Vector3(0, 300, 0)
		add_child(b)
	if wait < 5: return
	var c := w.me
	c.space = w.get_world_3d().direct_space_state
	while c.track.owners.size() < 64: c.track.owners.append(-1)
	for k in Defs.CARS.size():
		c.setup(k, [0, 0, 0, 0, 0])
		var line := "%-10s" % Defs.CARS[k].name
		for t in [["brake from 20", 20.0, 0, 0.0, -1.0], ["bend at 12", 12.0, 0, 1.0, 0.4], ["bend at 22", 22.0, 0, 1.0, 0.4], ["slide at 20", 20.0, Car.DRIFT, 1.0, 0.6], ["gas from 0", 0.0, 0, 0.0, 1.0]]:
			line += " | %s: %s" % [t[0], ride(c, t[1], t[2], t[3], t[4])]
		print(line)
	get_tree().quit()

func ride(c: Car, v: float, bits: int, st: float, th: float) -> String:
	c.put(0)
	c.pos = Vector3(0, 301 + c.def.wheel + c.def.travel, 0)
	c.rot = Quaternion.IDENTITY
	c.energy = 0
	for i in 50: c.step(0, 0, 0, i, 1 / 60.0)
	c.vel = Vector3(0, 0, -v)
	var from := c.pos
	var lean := 0.0
	var pitch := 0.0
	var slip := 0.0
	var turned := 0.0
	var was := c.vel
	var n := 0
	for i in 75:
		c.step(bits, st, th, 50 + i, 1 / 60.0)
		n += 1
		var b := Basis(c.rot)
		lean = maxf(lean, absf(rad_to_deg(asin(clampf(b.x.y, -1, 1)))))
		pitch = maxf(pitch, absf(rad_to_deg(asin(clampf(b.z.y, -1, 1)))))
		if c.vel.length() > 2: slip = maxf(slip, absf(rad_to_deg(atan2(c.vel.dot(b.x), absf(c.vel.dot(b.z))))))
		turned += absf(Vector2(was.x, was.z).angle_to(Vector2(c.vel.x, c.vel.z))) if was.length() > 1 and c.vel.length() > 1 else 0.0
		was = c.vel
		if th < 0 and c.vel.z > -0.5: break
	return "%.1f s %.0f m turn %.0f slip %.0f lean %.0f pitch %.0f v %.0f g%d" % [n / 60.0, c.pos.distance_to(from), rad_to_deg(turned), slip, lean, pitch, c.vel.length(), c.grounded]
