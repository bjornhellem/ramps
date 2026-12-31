class_name CarMesh
extends RefCounted
## The cars and the goats that drive them.
static var mats := {}
static var made := {}

static func mat(name_: String) -> Material:
	if mats.has(name_): return mats[name_]
	var m := StandardMaterial3D.new()
	match name_:
		"steel":
			m.albedo_color = Color(0.52, 0.53, 0.55)
			m.metallic = 0.85
			m.roughness = 0.38
		"black":
			m.albedo_color = Color(0.045, 0.048, 0.055)
			m.roughness = 0.6
			m.metallic = 0.3
		"rubber":
			m.albedo_color = Color(0.04, 0.038, 0.037)
			m.roughness = 0.95
		"seat":
			m.albedo_color = Color(0.2, 0.1, 0.06)
			m.roughness = 0.85
		"fur", "fur2":
			m.albedo_color = Color(0.86, 0.82, 0.74) if name_ == "fur" else Color(0.32, 0.23, 0.17)
			m.roughness = 1.0
			m.rim_enabled = true
			m.rim = 0.4
		"horn":
			m.albedo_color = Color(0.55, 0.44, 0.3)
			m.roughness = 0.55
		"spring":
			m.albedo_color = Color(0.95, 0.75, 0.1)
			m.metallic = 0.4
			m.roughness = 0.4
		"light":
			m.albedo_color = Color(1, 0.97, 0.85)
			m.emission_enabled = true
			m.emission = Color(1, 0.93, 0.75)
			m.emission_energy_multiplier = 2.2
		"tail":
			m.albedo_color = Color(0.7, 0.03, 0.02)
			m.emission_enabled = true
			m.emission = Color(1, 0.06, 0.03)
			m.emission_energy_multiplier = 1.4
		"glow":
			m.albedo_color = Color(0.1, 0.3, 0.4)
			m.emission_enabled = true
			m.emission = Color(0.2, 0.75, 1)
			m.emission_energy_multiplier = 1.6
		"glass":
			m.albedo_color = Color(0.1, 0.16, 0.19, 0.55)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.metallic = 0.4
			m.roughness = 0.06
		"wing":
			m.albedo_color = Color(0.5, 0.95, 0.95, 0.5)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.emission_enabled = true
			m.emission = Color(0.1, 0.5, 0.5)
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mats[name_] = m
	return m

static func grain() -> Texture2D:
	if not mats.has("grain"):
		var t := NoiseTexture2D.new()
		t.seamless = true
		t.generate_mipmaps = true
		var n := FastNoiseLite.new()
		n.frequency = 0.02
		n.fractal_octaves = 5
		t.noise = n
		mats.grain = t
	return mats.grain

static func paint(kind: int, choice: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/paint.gdshader")
	var c: Color = Defs.PAINTS[choice] if choice > 0 else Defs.CARS[kind].color
	m.set_shader_parameter("paint", c)
	var s := Color(0.95, 0.92, 0.85) if c.get_luminance() < 0.6 else Color(0.09, 0.1, 0.12)
	m.set_shader_parameter("second", s if kind != 2 else c.lightened(0.45))
	m.set_shader_parameter("pattern", kind)
	m.set_shader_parameter("grain", grain())
	return m

## The whole car: {node, body, wheels, springs, wings, jets}.
static func build(kind: int, choice: int) -> Dictionary:
	var d: Dictionary = Defs.CARS[kind]
	var node := Node3D.new()
	var body := MeshInstance3D.new()
	var key := "body%d" % kind
	if not made.has(key): made[key] = hull(kind)
	body.mesh = made[key]
	body.set_surface_override_material(0, paint(kind, choice))
	node.add_child(body)
	var goat := MeshInstance3D.new()
	if not made.has("goat%d" % kind): made["goat%d" % kind] = goat_mesh(kind)
	goat.mesh = made["goat%d" % kind]
	goat.position = SEAT[kind]
	node.add_child(goat)
	if not made.has("wheel%d" % kind): made["wheel%d" % kind] = wheel(d.wheel, 0.62 if kind == 1 else 0.36 if kind != 5 else 0.42)
	if not made.has("coil"): made.coil = coil()
	var out := {node=node, body=body, goat=goat, wheels=[], coils=[], arms=[], wings=null, jets=[]}
	for w in 4:
		var hub := Node3D.new()
		node.add_child(hub)
		var mesh := MeshInstance3D.new()
		mesh.mesh = made["wheel%d" % kind]
		mesh.rotation.y = 0.0 if w & 1 else PI
		hub.add_child(mesh)
		out.wheels.append([hub, mesh])
		var c := MeshInstance3D.new()
		c.mesh = made.coil
		node.add_child(c)
		out.coils.append(c)
		var arm := MeshInstance3D.new()
		if not made.has("arm"):
			var s := Sculpt.new()
			s.pipe(mat("steel"), [Vector3(0, 0, -0.14), Vector3(0, 0.02, -0.07), Vector3(0, 0, 1)], [0.045, 0.05, 0.04], 6)
			made.arm = s.done()
		arm.mesh = made.arm
		node.add_child(arm)
		out.arms.append(arm)
	for x in JETS[kind]:
		var j := MeshInstance3D.new()
		if not made.has("flame"):
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0
			cone.bottom_radius = 0.17
			cone.height = 1.9
			cone.radial_segments = 10
			cone.rings = 1
			var f := ShaderMaterial.new()
			f.shader = preload("res://shaders/flame.gdshader")
			cone.material = f
			made.flame = cone
		j.mesh = made.flame
		j.rotation.x = PI / 2
		j.position = x + Vector3(0, 0, 0.95)
		j.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		j.visible = false
		node.add_child(j)
		out.jets.append(j)
	if kind == 2:
		var w := MeshInstance3D.new()
		if not made.has("wings"):
			var s := Sculpt.new()
			for x in [-1.0, 1.0]:
				for z in [-0.35, 0.5]:
					var a := Vector3(x * 0.4, 0.55, z)
					var b := Vector3(x * 2.7, 0.95, z - 0.25)
					var c := Vector3(x * 2.9, 0.95, z + 0.18)
					var e := Vector3(x * 0.4, 0.5, z + 0.32)
					s.quad(mat("wing"), a, b, c, e)
					s.pipe(mat("steel"), [a, b], [0.04, 0.012], 5)
			made.wings = s.done()
		w.mesh = made.wings
		node.add_child(w)
		out.wings = w
	return out

const SEAT := [Vector3(0, 0.36, 0.12), Vector3(0, 0.62, 0.0), Vector3(0, 0.26, 0.0), Vector3(0, 0.3, 0.2), Vector3(0, 0.34, 0.12), Vector3(0, 0.26, 0.28)]
const JETS := [[Vector3(-0.38, 0.12, 1.82), Vector3(0.38, 0.12, 1.82)], [Vector3(-0.6, 0.35, 1.95), Vector3(0.6, 0.35, 1.95)], [Vector3(-0.55, 0.15, 1.75), Vector3(0.55, 0.15, 1.75)],
	[Vector3(-0.62, 0.2, 1.9), Vector3(0.62, 0.2, 1.9)], [Vector3(0, 0.2, 1.75)], [Vector3(-0.5, 0.08, 1.98), Vector3(0.5, 0.08, 1.98), Vector3(0, 0.12, 2.0)]]

static func hull(kind: int) -> ArrayMesh:
	var s := Sculpt.new()
	var p := StandardMaterial3D.new()        # replaced by the paint of each car; must be the first surface
	var steel := mat("steel")
	var black := mat("black")
	var light := mat("light")
	match kind:
		0:   # Billy: a stubby buggy
			s.hull(p, [[-1.8, 0.42, -0.16, 0.06, 0.3], [-1.6, 0.6, -0.24, 0.18, 0.4], [-0.95, 0.72, -0.3, 0.34, 0.5], [-0.45, 0.76, -0.32, 0.4, 0.55], [-0.38, 0.76, -0.32, 0.2, 0.7], [0.6, 0.78, -0.32, 0.18, 0.7], [0.7, 0.74, -0.32, 0.36, 0.55], [1.3, 0.68, -0.26, 0.34, 0.5], [1.7, 0.5, -0.14, 0.22, 0.4]])
			cage(s, 0.62, -0.42, 0.72, 0.3, 1.16, 1.45)
			s.pipe(steel, [Vector3(-0.6, -0.1, -1.7), Vector3(-0.42, 0.0, -1.98), Vector3(0.42, 0.0, -1.98), Vector3(0.6, -0.1, -1.7)], 0.05)
			for x in [-0.36, 0.36]: lamp(s, Vector3(x, 0.2, -1.62), 0.13)
			for x in [-0.42, 0.0, 0.42]: lamp(s, Vector3(x, 1.24, -0.32), 0.09)
			horns(s, Vector3(0, 0.22, -1.45), 0.75)
			fenders(s, p, kind, 0.13)
		1:   # Thumper: a truck on giant wheels
			s.hull(p, [[-1.95, 0.8, 0.0, 0.42, 0.7], [-1.75, 0.92, -0.05, 0.6, 0.75], [-0.8, 0.95, -0.08, 0.7, 0.75], [-0.72, 0.93, -0.08, 0.72, 0.75], [0.55, 0.95, -0.08, 0.66, 0.8], [0.62, 0.97, -0.08, 0.66, 0.85], [1.95, 0.95, 0.0, 0.62, 0.85]])
			s.hull(p, [[-0.72, 0.74, 0.6, 0.8, 0.6], [-0.4, 0.78, 0.6, 1.0, 0.6], [-0.34, 0.74, 0.6, 0.84, 0.6]])
			s.pipe(black, [Vector3(-0.78, 0.7, -0.45), Vector3(-0.68, 1.5, 0.0), Vector3(0.68, 1.5, 0.0), Vector3(0.78, 0.7, -0.45)], 0.06)
			s.pipe(black, [Vector3(-0.82, 0.62, 0.66), Vector3(-0.68, 1.52, 0.58), Vector3(0.68, 1.52, 0.58), Vector3(0.82, 0.62, 0.66)], 0.07)
			for x in [-0.68, 0.68]: s.pipe(black, [Vector3(x, 1.5, 0.0), Vector3(x, 1.52, 0.58)], 0.06)
			s.hull(p, [[-0.06, 0.66, 1.5, 1.56, 0.8], [0.62, 0.66, 1.52, 1.6, 0.8]])
			for x in [-0.86, 0.86]: s.pipe(steel, [Vector3(x, 0.5, 0.85), Vector3(x, 1.7, 0.9), Vector3(x * 1.05, 1.85, 1.0)], 0.085, 9)
			for y in [0.02, 0.25, 0.48]: s.pipe(steel, [Vector3(-0.85, y, -1.92), Vector3(-0.6, y, -2.15), Vector3(0.6, y, -2.15), Vector3(0.85, y, -1.92)], 0.05)
			for x in [-0.35, 0.35]: s.pipe(steel, [Vector3(x, -0.1, -2.12), Vector3(x, 0.6, -2.14)], 0.05)
			for x in [-0.65, 0.65]: lamp(s, Vector3(x, 0.42, -1.86), 0.14)
			for x in [-0.45, -0.15, 0.15, 0.45]: lamp(s, Vector3(x, 1.66, -0.02), 0.085)
			s.blob(steel, Vector3(0, 0.72, -1.2), Vector3(0.34, 0.2, 0.36), 0.0, 0, 12)
			s.pipe(steel, [Vector3(-0.2, 0.8, -1.35), Vector3(-0.2, 0.98, -1.2), Vector3(-0.2, 0.8, -1.05)], 0.05)
			s.pipe(steel, [Vector3(0.2, 0.8, -1.35), Vector3(0.2, 0.98, -1.2), Vector3(0.2, 0.8, -1.05)], 0.05)
			for k in 2: s.blob(mat("rubber"), Vector3(-0.35 + k * 0.7, 0.78, 1.35), Vector3(0.3, 0.2, 0.3), 0.25, k, 10, true)
		2:   # Dragonfly: a slim dart with folded wings
			s.hull(p, [[-2.0, 0.06, -0.06, 0.02, 0.0], [-1.6, 0.26, -0.18, 0.12, 0.1], [-0.9, 0.46, -0.27, 0.3, 0.2], [-0.4, 0.52, -0.28, 0.36, 0.25], [-0.32, 0.54, -0.28, 0.16, 0.5], [0.42, 0.54, -0.28, 0.16, 0.5], [0.5, 0.5, -0.26, 0.42, 0.25], [1.1, 0.4, -0.2, 0.32, 0.2], [1.8, 0.16, -0.02, 0.16, 0.1]])
			s.hull(mat("glass"), [[-0.95, 0.2, 0.2, 0.32, 0.2], [-0.5, 0.38, 0.26, 0.66, 0.2], [-0.28, 0.42, 0.26, 0.72, 0.2]])
			cage(s, 0.44, -0.25, 0.5, 0.2, 0.98, 1.1)
			for x in [-1.0, 1.0]:
				s.hull(p, [[0.55, 0.12, 0.02, 0.26, 0.2, x * 0.55], [0.8, 0.17, -0.03, 0.33, 0.2, x * 0.55], [1.5, 0.15, 0.0, 0.3, 0.2, x * 0.55], [1.7, 0.1, 0.05, 0.25, 0.2, x * 0.55]])
				s.pipe(p, [Vector3(x * 0.1, 0.2, 1.5), Vector3(x * 0.5, 0.82, 1.95)], [0.07, 0.03], 6)
				lamp(s, Vector3(x * 0.27, 0.06, -1.55), 0.1)
				s.blob(mat("glow"), Vector3(x * 0.3, 0.34, -0.85), Vector3(0.13, 0.09, 0.2), 0, 0, 10)
			fenders(s, p, kind, 0.09)
		3:   # Hornet: wedge with launchers and a sting
			s.hull(p, [[-1.95, 0.5, -0.2, -0.06, 0.5], [-1.5, 0.68, -0.27, 0.12, 0.55], [-0.6, 0.78, -0.3, 0.32, 0.6], [-0.28, 0.76, -0.3, 0.38, 0.55], [-0.2, 0.76, -0.3, 0.18, 0.7], [0.66, 0.78, -0.3, 0.2, 0.7], [0.74, 0.74, -0.3, 0.42, 0.5], [1.3, 0.62, -0.24, 0.36, 0.45], [1.8, 0.4, -0.1, 0.24, 0.3]])
			s.hull(mat("glass"), [[-0.62, 0.5, 0.28, 0.34, 0.5], [-0.2, 0.58, 0.3, 0.66, 0.4], [-0.12, 0.57, 0.3, 0.68, 0.4]])
			cage(s, 0.56, -0.1, 0.76, 0.3, 1.08, 1.3)
			for x in [-1.0, 1.0]:
				s.lathe(black, [[-0.75, 0.11], [-0.7, 0.15], [0.55, 0.15], [0.62, 0.1]], Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(x * 0.78, 0.55, 0.35)), 12)
				s.color = Color.WHITE
				s.blob(mat("tail"), Vector3(x * 0.78, 0.55, -0.42), Vector3(0.09, 0.09, 0.16), 0, 0, 8)
				s.pipe(steel, [Vector3(x * 0.6, 0.2, 0.4), Vector3(x * 0.78, 0.5, 0.4)], 0.045)
				lamp(s, Vector3(x * 0.48, 0.0, -1.68), 0.11)
				s.pipe(black, [Vector3(x * 0.2, 0.2, -1.2), Vector3(x * 0.34, 0.5, -1.65), Vector3(x * 0.5, 0.56, -1.95)], [0.03, 0.02, 0.015], 5)
			s.pipe(black, [Vector3(0, 0.3, 1.5), Vector3(0, 0.55, 1.95), Vector3(0, 0.95, 2.05), Vector3(0, 1.2, 1.85)], [0.16, 0.13, 0.08, 0.01], 8)
			fenders(s, p, kind, 0.11)
		4:   # Hopper: a small body on long legs
			s.hull(p, [[-1.6, 0.2, 0.02, 0.2, 0.1], [-1.35, 0.42, -0.08, 0.34, 0.2], [-0.8, 0.58, -0.15, 0.42, 0.3], [-0.4, 0.62, -0.17, 0.44, 0.35], [-0.32, 0.62, -0.17, 0.22, 0.6], [0.55, 0.62, -0.17, 0.22, 0.6], [0.64, 0.6, -0.17, 0.44, 0.35], [1.2, 0.46, -0.08, 0.42, 0.25], [1.62, 0.2, 0.08, 0.28, 0.1]])
			cage(s, 0.52, -0.34, 0.64, 0.32, 1.12, 1.3)
			for x in [-1.0, 1.0]:
				lamp(s, Vector3(x * 0.34, 0.36, -1.25), 0.17)
				s.pipe(p, [Vector3(x * 0.5, 0.2, 1.1), Vector3(x * 0.74, 0.8, 0.95), Vector3(x * 0.92, 0.1, 1.35)], [0.07, 0.09, 0.05], 7)
				s.pipe(black, [Vector3(x * 0.15, 0.4, -1.2), Vector3(x * 0.3, 0.85, -1.5), Vector3(x * 0.55, 1.0, -1.95)], [0.025, 0.02, 0.012], 5)
			s.pipe(steel, [Vector3(-0.45, 0.0, -1.5), Vector3(-0.3, 0.05, -1.78), Vector3(0.3, 0.05, -1.78), Vector3(0.45, 0.0, -1.5)], 0.045)
			fenders(s, p, kind, 0.09)
		5:   # Badger: low and wide
			s.hull(p, [[-2.0, 0.72, -0.22, -0.1, 0.7], [-1.7, 0.84, -0.24, 0.06, 0.65], [-0.9, 0.88, -0.25, 0.24, 0.6], [-0.35, 0.88, -0.25, 0.3, 0.6], [-0.12, 0.88, -0.25, 0.14, 0.7], [0.72, 0.9, -0.25, 0.16, 0.7], [0.8, 0.88, -0.25, 0.34, 0.6], [1.6, 0.86, -0.18, 0.32, 0.6], [1.95, 0.8, -0.05, 0.26, 0.6]])
			s.hull(mat("glass"), [[-0.7, 0.55, 0.22, 0.27, 0.5], [-0.15, 0.62, 0.22, 0.58, 0.4], [-0.05, 0.6, 0.22, 0.6, 0.4]])
			s.pipe(black, [Vector3(-0.62, 0.2, 0.74), Vector3(-0.5, 0.92, 0.7), Vector3(0.5, 0.92, 0.7), Vector3(0.62, 0.2, 0.74)], 0.055)
			for x in [-1.0, 1.0]:
				lamp(s, Vector3(x * 0.6, 0.02, -1.78), 0.1)
				lamp(s, Vector3(x * 0.38, 0.02, -1.8), 0.07)
				s.pipe(black, [Vector3(x * 0.6, 0.28, 1.6), Vector3(x * 0.62, 0.72, 1.85)], 0.04)
				s.hull(p, [[1.6, 0.03, 0.55, 0.85, 0.8, x * 0.98], [2.1, 0.03, 0.6, 0.98, 0.8, x * 0.98]], 8)
			s.hull(p, [[1.62, 0.98, 0.7, 0.75, 0.9], [1.85, 0.98, 0.74, 0.8, 0.9], [2.12, 0.98, 0.84, 0.88, 0.9]], 12)
			s.hull(black, [[-2.12, 0.86, -0.27, -0.21, 0.9], [-1.6, 0.9, -0.28, -0.22, 0.9]], 12)
			fenders(s, p, kind, 0.1)
	for x in JETS[kind]:
		s.lathe(steel, [[-0.32, 0.1], [-0.2, 0.15], [-0.02, 0.13], [0.06, 0.17], [0.06, 0.13], [-0.05, 0.08]], Transform3D(Basis(Vector3.RIGHT, PI / 2), x), 12)
	var b: Vector3 = Defs.CARS[kind].body
	s.hull(black, [[-b.z * 0.85, 0.3, -b.y - 0.02, -0.1, 0.8], [b.z * 0.85, 0.34, -b.y - 0.02, -0.1, 0.8]], 12)
	var back: float = {0: 1.62, 1: 1.96, 2: 1.5, 3: 1.62, 4: 1.45, 5: 1.95}[kind]
	for x in [-1.0, 1.0]: s.blob(mat("tail"), Vector3(x * b.x * (0.5 if kind != 1 else 0.78), 0.2 if kind != 1 else 0.5, back), Vector3(0.12, 0.05, 0.05), 0, 0, 8)
	s.lathe(black, [[0, 0.17], [0.03, 0.18], [0.05, 0.14]], Transform3D(Basis(Vector3.RIGHT, 1.15), SEAT[kind] + Vector3(0, 0.12, -0.42)), 14)
	s.hull(mat("seat"), [[SEAT[kind].z + 0.18, 0.27, SEAT[kind].y - 0.25, SEAT[kind].y + 0.38, 0.5], [SEAT[kind].z + 0.32, 0.25, SEAT[kind].y - 0.25, SEAT[kind].y + 0.42, 0.5]], 14)
	return s.done()

static func lamp(s: Sculpt, p: Vector3, r: float) -> void:
	s.lathe(mat("black"), [[-0.1, r * 0.6], [0.0, r * 1.12], [0.04, r * 1.12], [0.04, r * 0.9]], Transform3D(Basis(Vector3.RIGHT, -PI / 2), p), 12)
	s.blob(mat("light"), p + Vector3(0, 0, -0.03), Vector3(r * 0.88, r * 0.88, 0.05), 0, 0, 10)

static func cage(s: Sculpt, w: float, front: float, back: float, low: float, high: float, tail: float) -> void:
	var m := mat("black")
	for z in [front, back]:
		var lean := -0.0 if z == back else 0.28
		s.pipe(m, [Vector3(-w, low, z - lean), Vector3(-w * 0.86, high - 0.1, z), Vector3(-w * 0.7, high, z), Vector3(w * 0.7, high, z), Vector3(w * 0.86, high - 0.1, z), Vector3(w, low, z - lean)], 0.04)
	for x in [-1.0, 1.0]:
		s.pipe(m, [Vector3(x * w * 0.8, high - 0.03, front), Vector3(x * w * 0.8, high - 0.03, back)], 0.04)
		s.pipe(m, [Vector3(x * w * 0.8, high - 0.05, back), Vector3(x * w * 0.7, low + 0.05, tail)], 0.035)

static func horns(s: Sculpt, p: Vector3, size: float) -> void:
	for x in [-1.0, 1.0]:
		var path := []
		var rad := []
		for i in 9:
			var a := i * 0.36
			path.append(p + Vector3(x * (0.1 + 0.05 * i), sin(a) * 0.42, 0.04 + (1 - cos(a)) * 0.34) * size)
			rad.append(lerpf(0.11, 0.02, i / 8.0) * size * (1.0 + 0.12 * (i % 2)))
		s.pipe(mat("horn"), path, rad, 8)

static func fenders(s: Sculpt, p: Material, kind: int, thick: float) -> void:
	var d: Dictionary = Defs.CARS[kind]
	var r: float = d.wheel + 0.12
	for w in 4:
		var x: float = (d.body.x + 0.06) * (1 if w & 1 else -1)
		var z: float = d.body.z * (-0.72 if w < 2 else 0.72)
		var rings := []
		for i in 8:
			var a := lerpf(0.35, PI - 0.15, i / 7.0)
			var o := Vector3(0, sin(a) * r, -cos(a) * r)
			var out := Vector3(0, sin(a), -cos(a))
			var mid := Vector3(x, -0.1, z) + o
			var hw := 0.19
			var ring := PackedVector3Array([mid + Vector3(-hw, 0, 0) - out * 0.02, mid + Vector3(-hw * 0.8, 0, 0) + out * thick * 0.6, mid + out * thick * 0.75, mid + Vector3(hw * 0.8, 0, 0) + out * thick * 0.5, mid + Vector3(hw, 0, 0) - out * 0.03, mid])
			rings.append(ring)
		s.skin(p, rings)

static func wheel(r: float, w: float) -> ArrayMesh:
	var s := Sculpt.new()
	var turn := Transform3D(Basis(Vector3.BACK, -PI / 2), Vector3.ZERO)        # the axle points to +x
	var h := w / 2
	s.lathe(mat("rubber"), [[-h * 0.75, r * 0.56], [-h, r * 0.68], [-h * 0.98, r * 0.88], [-h * 0.7, r * 0.96], [h * 0.7, r * 0.96], [h * 0.98, r * 0.88], [h, r * 0.68], [h * 0.75, r * 0.56]], turn, 26)
	var many := 18
	for k in many:
		for x in [-1.0, 1.0]:
			var a := TAU * (k + (0.25 if x > 0 else -0.25)) / many
			var b := Basis(Vector3.RIGHT, a)
			s.box(mat("rubber"), Transform3D(b * Basis(Vector3.UP, 0.35 * x), b * Vector3(x * h * 0.55, r * 0.96, 0)), Vector3(h * 0.42, r * 0.055, r * 0.075))
	s.lathe(mat("steel"), [[h * 0.2, r * 0.05], [h * 0.45, r * 0.5], [h * 0.86, r * 0.6], [h * 0.86, r * 0.52], [h * 0.3, r * 0.46]], turn, 20)
	for k in 6:
		var b := Basis(Vector3.RIGHT, TAU * k / 6)
		s.pipe(mat("steel"), [b * Vector3(h * 0.7, r * 0.08, 0), b * Vector3(h * 0.72, r * 0.54, 0)], [r * 0.09, r * 0.065], 6)
	s.lathe(mat("spring"), [[h * 0.5, r * 0.15], [h * 0.95, r * 0.13], [h * 1.0, r * 0.05]], turn, 10)
	return s.done()

static func coil() -> ArrayMesh:       # one metre high, from 0 up
	var s := Sculpt.new()
	var path := []
	for i in 57: path.append(Vector3(cos(i * PI / 5) * 0.1, i / 56.0, sin(i * PI / 5) * 0.1))
	s.pipe(mat("spring"), path, 0.024, 5)
	s.pipe(mat("steel"), [Vector3(0, 0, 0), Vector3(0, 1, 0)], 0.04, 6)
	return s.done()

static func goat_mesh(kind: int) -> ArrayMesh:
	var s := Sculpt.new()
	var fur := mat("fur") if kind % 2 == 0 else mat("fur2")
	var other := mat("fur2") if kind % 2 == 0 else mat("fur")
	s.blob(mat("black") if kind != 4 else mat("seat"), Vector3(0, 0.12, 0.04), Vector3(0.24, 0.3, 0.18), 0, 0, 12)
	s.pipe(fur, [Vector3(0, 0.3, 0.05), Vector3(0, 0.52, -0.03)], [0.13, 0.11], 9)
	s.blob(fur, Vector3(0, 0.6, -0.05), Vector3(0.15, 0.15, 0.18), 0.12, 3, 12)
	s.hull(fur, [[-0.36, 0.055, 0.48, 0.58, 0.1], [-0.28, 0.08, 0.46, 0.63, 0.2], [-0.12, 0.12, 0.47, 0.69, 0.2]], 12)
	s.blob(mat("black"), Vector3(0, 0.54, -0.365), Vector3(0.045, 0.03, 0.02), 0, 0, 8)
	s.pipe(other, [Vector3(0, 0.47, -0.26), Vector3(0, 0.36, -0.29), Vector3(0, 0.27, -0.27)], [0.045, 0.035, 0.005], 6)
	for x in [-1.0, 1.0]:
		s.blob(mat("light"), Vector3(x * 0.1, 0.63, -0.17), Vector3(0.035, 0.04, 0.03), 0, 0, 8)
		s.blob(mat("black"), Vector3(x * 0.118, 0.63, -0.19), Vector3(0.02, 0.012, 0.018), 0, 0, 6)
		s.pipe(other, [Vector3(x * 0.12, 0.63, 0.0), Vector3(x * 0.24, 0.62, 0.03), Vector3(x * 0.32, 0.55, 0.06)], [0.03, 0.05, 0.008], 6)
		s.pipe(fur, [Vector3(x * 0.2, 0.25, 0.0), Vector3(x * 0.27, 0.1, -0.18), Vector3(x * 0.13, 0.12, -0.4)], [0.07, 0.055, 0.045], 7)
		var path := []
		var rad := []
		var long: float = [1.0, 1.25, 0.7, 0.8, 0.9, 1.1][kind]
		for i in 7:
			var a := i * 0.34 * (1.4 if kind == 1 else 1.0)
			path.append(Vector3(x * (0.06 + 0.022 * i * (2.0 if kind == 1 else 1.0)), 0.7 + sin(a) * 0.2 * long, -0.04 + (1 - cos(a)) * 0.2 * long))
			rad.append(lerpf(0.045, 0.01, i / 6.0) * (1.0 + 0.15 * (i % 2)))
		s.pipe(mat("horn"), path, rad, 7)
	# goggles
	s.pipe(mat("black"), [Vector3(-0.15, 0.66, 0.02), Vector3(-0.13, 0.7, -0.13), Vector3(0.13, 0.7, -0.13), Vector3(0.15, 0.66, 0.02)], 0.022, 5)
	return s.done()

## Puts wheels, springs and flames where the car's state says. `spin_` is how far the wheels have turned.
static func pose(m: Dictionary, kind: int, squash: Array, steer: float, spin_: float, boosting: bool, wings: float, time: float) -> void:
	var d: Dictionary = Defs.CARS[kind]
	for w in 4:
		var sx := 1.0 if w & 1 else -1.0
		var top := Vector3(d.body.x * sx * 0.55, d.body.y * 0.55, d.body.z * (-0.72 if w < 2 else 0.72))
		var y: float = -d.body.y * 0.3 - d.travel * (1 - squash[w])
		var hub := Vector3((d.body.x + 0.08) * sx, y, top.z)
		m.wheels[w][0].position = hub
		m.wheels[w][0].rotation.y = -steer * 0.5 if w < 2 else 0.0
		m.wheels[w][1].rotation.x = -spin_ if w & 1 else spin_
		var end := Vector3(d.body.x * sx * 0.78, y, top.z)
		var way := top - end
		var up := way.normalized()
		var x := up.cross(Vector3.BACK).normalized()
		m.coils[w].transform = Transform3D(Basis(x, up * way.length(), x.cross(up)), end)
		var root := Vector3(d.body.x * sx * 0.25, -d.body.y * 0.5, top.z * 0.72)
		var a := hub - root
		m.arms[w].transform = Transform3D(Basis.looking_at(-a, Vector3.UP).scaled_local(Vector3(1, 1, a.length())), root)
	for j in m.jets:
		j.visible = boosting
		if boosting: j.scale = Vector3(1, 0.75 + 0.35 * absf(sin(time * 47 + j.position.x * 5)), 1)
	if m.wings:
		m.wings.scale = Vector3(lerpf(0.22, 1, wings), 1, 1)
		m.wings.rotation.x = sin(time * 30) * 0.03 * wings
