class_name View
extends Node3D
## The picture and the sound of a match, seen from behind one car. It never changes the match itself.
var world: World
var scenery: Scenery
var cam := Camera3D.new()
var hud: Hud
var controls := Controls.new()
var layer := CanvasLayer.new()
var cars: Array = []                # what CarMesh.build gives, and more
var focus: Car = null
var shots := {}                     # id -> node
var way := Vector3.FORWARD
var shake := 0.0
var fov := 70.0
var back := 6.0
var lean := 0.0
var engine: Array = []
var wind_: AudioStreamPlayer
var menu_open := false
var orbit := 0.0
var speed_lines: GPUParticles3D
var mark: MeshInstance3D              # where we would land

func _init(w: World) -> void:
	world = w
	focus = w.me if w.me else w.cars[0]

func _ready() -> void:
	scenery = Scenery.new(world.track)
	add_child(scenery)
	add_child(cam)
	cam.far = 1400
	cam.near = 0.15
	cam.current = true
	for c in world.cars: cars.append(dress(c))
	add_child(layer)
	hud = Hud.new(world, self)
	layer.add_child(hud)
	world.happened.connect(event)
	world.command = func(): return controls.command(world.me, World.DT) if not menu_open else [0, 0.0, 0.0]
	if not Sfx.off:
		wind_ = AudioStreamPlayer.new()
		wind_.stream = Sfx.bank.wind
		Sfx.loop(wind_.stream)
		wind_.bus = "Sound"
		wind_.volume_db = -60
		add_child(wind_)
		wind_.play()
	speed_lines = Fx.spray(70, 0.35, Color(1, 1, 1, 0.28), 0.2, false)
	speed_lines.draw_pass_1 = Fx.streak()
	speed_lines.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	var pm: ParticleProcessMaterial = speed_lines.process_material
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.BACK
	pm.emission_ring_radius = 6
	pm.emission_ring_inner_radius = 3.4
	pm.emission_ring_height = 10
	pm.direction = Vector3.BACK
	pm.spread = 1
	pm.initial_velocity_min = 45
	pm.initial_velocity_max = 70
	pm.gravity = Vector3.ZERO
	speed_lines.local_coords = true
	speed_lines.position = Vector3(0, 0, -16)
	cam.add_child(speed_lines)
	mark = MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 1.25
	t.outer_radius = 1.5
	t.rings = 28
	t.ring_segments = 4
	mark.mesh = t
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.albedo_color = Color(1, 0.85, 0.3, 0.9)
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mark.material_override = mm
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.visible = false
	add_child(mark)
	way = -Basis(focus.rot).z
	cam.position = focus.pos - way * 9 + Vector3(0, 4, 0)

func dress(c: Car) -> Dictionary:
	var d := CarMesh.build(c.kind, c.paint)
	add_child(d.node)
	d.spin = 0.0
	d.wing = 0.0
	d.squash = [0.5, 0.5, 0.5, 0.5]
	var g: Color = world.track.def.ground[3]
	d.dust = Fx.dust(Color(g.lightened(0.25), 0.5))
	d.node.add_child(d.dust)
	d.dust.position = Vector3(0, -0.4, 1.6)
	var bubble := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 2.4
	s.height = 4.2
	bubble.mesh = s
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/shield.gdshader")
	bubble.material_override = m
	bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bubble.visible = false
	d.node.add_child(bubble)
	d.bubble = bubble
	d.kind = c.kind
	d.paint = c.paint
	if not Sfx.off:
		var p := AudioStreamPlayer3D.new()
		p.stream = Sfx.bank["engine_big" if c.kind == 1 else "engine"]
		Sfx.loop(p.stream)
		p.bus = "Sound"
		p.unit_size = 7 if c != focus else 9
		p.max_distance = 110
		p.volume_db = -7 if c != focus else -8
		d.node.add_child(p)
		p.play(randf() * 0.5)
		d.engine = p
		var j := AudioStreamPlayer3D.new()
		j.stream = Sfx.bank.jet
		Sfx.loop(j.stream)
		j.bus = "Sound"
		j.unit_size = 10
		j.max_distance = 110
		j.volume_db = -60
		d.node.add_child(j)
		j.play()
		d.jet = j
	return d

func _unhandled_input(e: InputEvent) -> void:
	if not menu_open: controls.event(e)

func open_menu(on: bool) -> void:
	menu_open = on
	controls.clear()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED

func _process(dt: float) -> void:
	controls.turn(dt)
	if focus.out:
		for c in world.ranking():
			if not c.out:
				focus = c
				break
	var t := world.show_tick()
	scenery.tick(t, dt, cam.global_position, world)
	for c in world.cars: move(c, dt)
	missiles(dt)
	chase(dt)
	if wind_:
		var v := focus.vel.length()
		wind_.volume_db = linear_to_db(clampf((v - 12) / 45, 0.001, 0.8) * (1.4 if focus.grounded == 0 else 0.8)) - 7
		wind_.pitch_scale = 0.8 + v / 90

func move(c: Car, dt: float) -> void:
	var d: Dictionary = cars[c.slot]
	if d.kind != c.kind or d.paint != c.paint:        # somebody took over the wheel
		d.node.queue_free()
		d = dress(c)
		cars[c.slot] = d
	d.node.visible = c.wreck <= 0 and not c.out and (c.ghost <= 0 or fmod(world.tick, 10) < 6)
	d.node.transform = world.pose(c)
	var v := c.vel.dot(-Basis(c.rot).z)
	d.spin = fmod(d.spin + v / Defs.CARS[c.kind].wheel * dt * (1.0 if c.grounded else 0.7), TAU)
	d.wing = move_toward(d.wing, 1.0 if c.glide > 0 else 0.0, dt * 5)
	var real: bool = world.server or c == world.me
	for w in 4:
		var want: float = c.squash[w] if real else (0.4 if c.grounded else 0.0)
		d.squash[w] = lerpf(d.squash[w], want, 1 - exp(-26 * dt))
	CarMesh.pose(d, c.kind, d.squash, c.steer, d.spin, c.boosting, d.wing, world.tick / 60.0)
	d.goat.rotation = Vector3(clampf(-c.vel.y * 0.012, -0.25, 0.25), -c.steer * 0.3, -c.steer * 0.12)
	d.dust.emitting = d.node.visible and c.grounded >= 2 and c.vel.length() > 9
	d.dust.amount_ratio = clampf(c.vel.length() / 40 * (1.0 if c.drifting or c.surface == 1 else 0.6), 0.1, 1)
	d.bubble.visible = c.shield > 0
	if d.has("engine"):
		var on: bool = d.node.visible
		var gear := fmod(absf(v), 13.0) / 13.0 if absf(v) < 39 else 0.6 + (absf(v) - 39) / 60
		var pitch := 0.65 + gear * 0.55 + absf(v) * 0.009 + (0.25 if c.grounded == 0 and c.held else 0.0)
		d.engine.pitch_scale = lerpf(d.engine.pitch_scale, pitch, 1 - exp(-9 * dt))
		d.engine.volume_db = (-9.0 if c != focus else -11.0) if on else -70.0
		d.jet.volume_db = lerpf(d.jet.volume_db, -5.0 if c.boosting and on else -60.0, 1 - exp(-(18 if c.boosting else 6) * dt))

func missiles(dt: float) -> void:
	var seen := {}
	for s in world.shots:
		seen[s.id] = true
		if not shots.has(s.id):
			var n := Node3D.new()
			add_child(n)
			n.add_child(model(s.type))
			if s.type == 1:
				var p := Fx.spray(50, 0.6, Color(1, 0.6, 0.25, 0.9), 0.75, true)
				(p.process_material as ParticleProcessMaterial).gravity = Vector3.ZERO
				p.emitting = true
				n.add_child(p)
			n.position = s.pos
			n.scale = Vector3.ONE * (0.1 if s.type > 2 else 1.0)
			shots[s.id] = n
		var n: Node3D = shots[s.id]
		if s.type <= 2:
			n.position = n.position.lerp(s.pos + s.vel * Engine.get_physics_interpolation_fraction() / 60, 1 - exp(-30 * dt)) + s.vel * dt * 0.5
			if s.type == 1 and s.vel.length() > 1: n.basis = Basis.looking_at(s.vel, Vector3.UP if absf(s.vel.normalized().y) < 0.95 else Vector3.RIGHT)
			else: n.rotate_x(dt * 6)
		else: n.scale = n.scale.lerp(Vector3.ONE, 1 - exp(-10 * dt))
	for id in shots.keys():
		if not seen.has(id):
			shots[id].queue_free()
			shots.erase(id)

func model(type: int) -> MeshInstance3D:
	var s := Sculpt.new()
	match type:
		1:
			s.lathe(CarMesh.mat("tail"), [[0.35, 0.16], [0.75, 0.02]], Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3.ZERO), 10)
			s.lathe(CarMesh.mat("steel"), [[-0.6, 0.12], [-0.5, 0.16], [0.35, 0.16]], Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3.ZERO), 10)
			for a in 4: s.box(CarMesh.mat("spring"), Transform3D(Basis(Vector3.BACK, a * PI / 2), Vector3(0, 0, 0.5)) * Transform3D(Basis.IDENTITY, Vector3(0, 0.25, 0)), Vector3(0.02, 0.13, 0.14))
		2: s.blob(Scenery.plain(Color(0.4, 0.38, 0.36)), Vector3.ZERO, Vector3.ONE * 1.0, 0.6, 3, 12, true)
		3:
			s.lathe(CarMesh.mat("black"), [[-0.1, 0.65], [0.14, 0.6], [0.24, 0.35]], Transform3D.IDENTITY, 16)
			s.blob(CarMesh.mat("tail"), Vector3(0, 0.26, 0), Vector3(0.24, 0.16, 0.24), 0, 0, 10)
			for a in 6: s.pipe(CarMesh.mat("steel"), [Vector3(cos(a * TAU / 6), 0.1, sin(a * TAU / 6)) * 0.55, Vector3(cos(a * TAU / 6) * 1.6, 0.32, sin(a * TAU / 6) * 1.6) * 0.55], [0.08, 0.01], 6)
		4:
			var m := Scenery.plain(Color(0.17, 0.1, 0.05), 0.15)
			s.blob(m, Vector3(0, -0.12, 0), Vector3(3.2, 0.22, 3.2), 0.6, 8, 20)
	var i := MeshInstance3D.new()
	i.mesh = s.done()
	return i

func chase(dt: float) -> void:
	var xf := world.pose(focus)
	var v := focus.vel
	var fwd := -xf.basis.z
	var want := fwd
	var flat := Vector3(v.x, 0, v.z)
	if flat.length() > 5 and (focus.grounded == 0 or flat.normalized().dot(fwd) > 0.2): want = flat.normalized().lerp(fwd, 0.35 if focus.grounded else 0.0)
	want.y = 0
	if want.length() > 0.1: way = way.slerp(want.normalized(), 1 - exp(-(7.5 if focus.grounded else 4.0) * dt)).normalized() if way.dot(want.normalized()) > -0.98 else want.normalized()
	var fast := clampf(v.length() / 55, 0, 1.2)
	var sway := Cfg.sway
	var big := 1.18 if focus.kind == 1 else 1.0
	back = lerpf(back, (6.3 + fast * 1.1 * sway + (1.6 if focus.air > 0.4 else 0.0)) * big, 1 - exp(-4 * dt))
	fov = lerpf(fov, 68 + (fast * 14 + (8.0 if focus.boosting else 0.0)) * sway, 1 - exp(-5 * dt))
	cam.fov = fov
	if world.ended and Cfg.args.get("shots", "") == "": orbit += dt * 0.25
	else: orbit = 0
	var dir := way.rotated(Vector3.UP, controls.look.x + orbit)
	var tilt := 0.42 + controls.look.y * 0.7
	var eye := xf.origin + Vector3(0, 0.9, 0) - dir * back * cos(tilt) + Vector3(0, back * sin(tilt), 0)
	eye.y -= clampf(v.y * 0.05, -0.8, 1.2) * sway
	var ground := world.track.height(eye.x, eye.z) + 0.9
	if eye.y < ground: eye.y = ground
	cam.position = eye
	var aim := xf.origin + Vector3(0, 1.35, 0) + dir * 4.5
	cam.look_at(aim, Vector3.UP)
	lean = lerpf(lean, -focus.steer * fast * 0.045 * sway, 1 - exp(-5 * dt))
	cam.rotate_object_local(Vector3.BACK, lean)
	shake = maxf(0, shake - dt * 2.2)
	if shake > 0 and Cfg.shake > 0:
		var s := shake * shake * Cfg.shake * 0.35
		var t := world.tick / 60.0
		cam.position += cam.basis * Vector3(sin(t * 71) * s, sin(t * 83 + 1) * s, 0)
		cam.rotate_object_local(Vector3.BACK, sin(t * 59) * s * 0.1)
	speed_lines.emitting = v.length() > 34 and Cfg.sway > 0
	RenderingServer.global_shader_parameter_set("pusher", Vector4(xf.origin.x, xf.origin.y, xf.origin.z, 0))

## A ring straight below the car: without it nobody can tell where they are in the air.
func _physics_process(_d: float) -> void:
	var c := focus
	mark.visible = c.air > 0.15 and c.wreck <= 0 and not c.out
	if not mark.visible: return
	var from := c.pos
	var to := from - Vector3(0, 45, 0)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
	var y: float = hit.position.y if not hit.is_empty() else -99.0
	var id: int = world.track.owners[hit.shape] if not hit.is_empty() else -1
	for p in world.track.live:
		if world.track.there(p, world.tick) <= 0 or absf(p.pos.x - from.x) > 20 or absf(p.pos.z - from.z) > 20: continue
		var x := Track.cross(p, world.track.place(p, world.tick), from, to)
		if x[0] <= 1 and from.y - 45 * x[0] > y:
			y = from.y - 45 * x[0]
			id = p.i
	mark.position = Vector3(from.x, y + 0.12, from.z)
	mark.material_override.albedo_color = Color(0.45, 1, 0.5, 0.95) if id >= 0 or id == -2 else Color(1, 0.25, 0.15, 0.9)

func jolt(k: float, where: Vector3) -> void:
	shake = maxf(shake, k * clampf(1.4 - where.distance_to(focus.pos) / 35, 0, 1))

func event(type: String, a: Array) -> void:
	match type:
		"count":
			hud.say(str(a[0]), "", Ui.PALE, 1.6)
			Sfx.play("count")
			return
		"go":
			hud.say("Go!", "", Ui.HOT, 1.8)
			Sfx.play("go")
			return
		"boom":
			Fx.boom(self, a[0], 1.0 if a[1] else 1.4)
			Sfx.play("boom", a[0], 2)
			jolt(0.8, a[0])
			return
		"over", "seat": return
	if a.is_empty() or not a[0] is int: return
	if type == "crate": a = [a[1], a[2], a[0]]
	var c := world.cars[a[0]]
	var us := c == focus
	var p: Vector3 = cars[c.slot].node.position
	match type:
		"hop", "hop2", "leap", "bounce":
			Sfx.play({"hop": "hop", "hop2": "hop2", "leap": "leap", "bounce": "bounce"}[type], p, 0 if us else -4)
			Fx.burst(self, p - Vector3(0, 0.6, 0), 14, 0.6, Color(world.track.def.ground[3].lightened(0.3), 0.55), 1.5, 5, false, 0)
			if us: Sfx.rumble(0.3, 0.1, 0.1)
		"land":
			Sfx.play("land", p, clampf(a[1] - 6, -8, 3))
			if us:
				jolt(clampf(a[1] / 14.0, 0.1, 0.8), p)
				Sfx.rumble(0.2, 0.5, 0.15)
			Fx.burst(self, p - Vector3(0, 0.5, 0), 20, 0.8, Color(world.track.def.ground[3].lightened(0.3), 0.55), 2.0, 7, false, 0)
		"jump":
			var j: Array = a[1]
			Sfx.play("land", p, -2)
			Fx.burst(self, p - Vector3(0, 0.5, 0), 26, 0.9, Color(world.track.def.ground[3].lightened(0.3), 0.55), 2.2, 9, false, 0)
			if us:
				var words := "%d m long, %d m high" % [j[1], j[2]]
				if j[3]: words += ", %s" % ["", "flip", "double flip", "triple flip"][mini(j[3], 3)] if j[3] < 4 else ", %d flips" % j[3]
				if j[4]: words += ", %d° spin" % (j[4] * 180)
				hud.say("+%d" % j[0], words, Ui.GOLD if j[0] > 250 else Ui.PALE, 1.0 if j[0] < 400 else 1.35)
				Sfx.play("points", null, -5, 0.85 + minf(j[0] / 1200.0, 0.8))
				jolt(clampf(j[2] / 12.0, 0.15, 0.8), p)
				Sfx.rumble(0.3, 0.7, 0.2)
		"ring":
			var r: MeshInstance3D = scenery.rings[a[1]]
			r.set_meta("got", 1.0)
			Sfx.play("ring", p, 0 if us else -8)
			Fx.burst(self, r.position, 26, 0.7, Color(1, 0.8, 0.3), 0.35, 14, true, -5)
			if us: hud.say("+%d" % a[2], "Ring", Ui.GOLD, 0.7)
		"crash":
			Sfx.play("crash", p)
			Fx.burst(self, p, 24, 0.5, Color(1, 0.75, 0.35), 0.16, 16, true, -14)
			if us: jolt(0.9, p); Sfx.rumble(0.6, 1.0, 0.3)
		"bump":
			Sfx.play("bump", p, clampf(a[1] - 14, -14, 0))
			if us: jolt(clampf(a[1] / 22.0, 0, 0.5), p)
		"smash", "blast":
			Sfx.play("crash", p, 2, 0.8)
			Fx.burst(self, p, 30, 0.6, Color(1, 0.7, 0.3), 0.2, 18, true, -14)
			if us: jolt(1.1, p); Sfx.rumble(1, 1, 0.4)
		"wreck":
			var hot: bool = a[1] == "lava"
			if a[1] in ["water", "ice", "glow", "lava"]:
				Fx.burst(self, Vector3(p.x, 0.3, p.z), 60, 1.1, Color(1, 0.4, 0.08) if hot else Color(0.85, 0.95, 1, 0.8), 0.9, 17, hot, -18)
				Fx.wave(self, Vector3(p.x, 0.3, p.z), 8, Color(1, 0.5, 0.2, 0.6) if hot else Color(0.7, 0.9, 1, 0.5))
				Sfx.play("sizzle" if hot else "splash", p, 2)
			if us:
				var words: String = {"water": "Splash!", "ice": "Brrr!", "lava": "Well done. Very well done.", "glow": "That glows inside now", "fall": ["Gravity: 1", "Goats land on their feet. Usually.", "So close", "Down is the easy way"][randi() % 4], "lost": "Wrong mountain", "reset": "Back to camp"}.get(a[1], "Oops")
				hud.say(words, "", Color(0.7, 0.9, 1) if not hot else Ui.HOT)
				jolt(0.7, p)
		"back":
			if us: way = -Basis(c.rot).z
		"shield": Sfx.play("shield", p)
		"shielded":
			Sfx.play("shield", p, 2, 1.4)
			Fx.wave(self, p, 5, Color(0.4, 0.8, 1, 0.8))
		"burn", "butt": Sfx.play("burn", p, 2)
		"wings": Sfx.play("wings", p)
		"drop": Sfx.play("whoosh", p, 2, 0.7)
		"slam":
			Sfx.play("boom", p, 3, 0.7)
			Fx.wave(self, p - Vector3(0, 0.6, 0), 14, Color(1, 0.7, 0.35, 0.9))
			Fx.burst(self, p, 50, 1.0, Color(world.track.def.ground[3].lightened(0.3), 0.7), 3.0, 18, false, 0)
			jolt(1.2, p)
		"gust":
			Sfx.play("whoosh", p, 4)
			Fx.wave(self, p, 17, Color(0.6, 1, 0.95, 0.7))
		"fire": Sfx.play("rocket" if a[1] == 1 else "whoosh", p, 2)
		"mine": Sfx.play("click", p, 6)
		"mud", "muddy":
			Sfx.play("mud", p)
			Fx.burst(self, p - Vector3(0, 0.4, 0), 22, 0.7, Color(0.2, 0.12, 0.06, 0.9), 0.5, 9, false, -14)
			if us and type == "muddy": hud.say("Mud!", "", Color(0.75, 0.55, 0.35), 0.8)
		"rope":
			Sfx.play("hook", p)
			rope(cars[c.slot].node, cars[a[1]].node)
		"miss":
			if us: hud.say("Nobody to hook", "", Ui.SOFT, 0.6)
		"crate":
			Sfx.play("crate", p, 0 if us else -8)
			Fx.burst(self, world.track.crates[a[2]].pos, 22, 0.6, Color(1, 0.6, 0.2), 0.3, 12, true, -9)
			if us: hud.say(Defs.ITEMS[a[1]], "Press " + Controls.shown(Car.ITEM), Ui.GOLD, 0.8)
		"hit":
			var o := world.cars[a[1]]
			if us:
				hud.say("+100", "You hit %s" % o.title, Ui.HOT, 0.8)
				Sfx.play("points", null, -4, 0.7)
			hud.tell("%s hit %s" % [c.title, o.title], Ui.HOT if us or o == focus else Ui.SOFT)
		"step":
			if us:
				scenery.reached(c.at)
				if a[1][1] and world.mode == 0:
					hud.say("Camp", "+%d" % (a[1][1] * Defs.CAMP_POINTS), Ui.HOT)
					Sfx.play("go", null, -6)
				else: Sfx.play("points", null, -10, 1.0 + c.at % 8 * 0.09)
		"finish":
			hud.tell("%s finished %s" % [c.title, Hud.th(a[1])], Ui.GOLD)
			if us:
				hud.say(Hud.th(a[1]) + " at the summit", "+%d" % Defs.PLACE_POINTS[a[1] - 1], Ui.GOLD, 1.3)
				Sfx.play("win" if a[1] <= 3 else "go")
		"out":
			hud.tell("%s is out" % c.title, Ui.HOT)
			Fx.boom(self, p, 1.4)
			Sfx.play("boom", p)
			if c == world.me: hud.say("You are out", "%s of %d" % [Hud.th(a[1]), world.cars.size()], Ui.HOT, 1.3)

func rope(a: Node3D, b: Node3D) -> void:
	var m := MeshInstance3D.new()
	var s := Sculpt.new()
	s.pipe(CarMesh.mat("spring"), [Vector3.ZERO, Vector3(0, 0, -1)], 0.05, 5)
	m.mesh = s.done()
	add_child(m)
	var t := create_tween()
	t.tween_method(func(_k: float):
		if not is_instance_valid(a) or not is_instance_valid(b): return
		var d := b.position - a.position
		if d.length() > 0.5: m.transform = Transform3D(Basis.looking_at(d, Vector3.UP if absf(d.normalized().y) < 0.98 else Vector3.RIGHT).scaled_local(Vector3(1, 1, d.length())), a.position), 0.0, 1.0, 0.5)
	t.tween_callback(m.queue_free)
