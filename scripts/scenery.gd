class_name Scenery
extends Node3D
## Everything you see of a map. It only reads the track; the race works the same without it.
var track: Track
var def: Dictionary
var grain: NoiseTexture2D
var dents: NoiseTexture2D
var soft: NoiseTexture2D            # like grain, but gentle: for what you look at up close
var movers: Array = []             # [danger, node, extra]
var crates: Array = []
var rings: Array = []
var bombs: Array = []
var env: WorldEnvironment
var sun: DirectionalLight3D
var clock := 0.0

func _init(t: Track) -> void:
	track = t
	def = t.def
	grain = noise(0.018, 5, false)
	dents = noise(0.03, 4, true)
	soft = noise(0.018, 5, false)
	var g := Gradient.new()
	g.colors = [Color(0.62, 0.62, 0.62), Color.WHITE]
	soft.color_ramp = g
	weather()
	ground()
	liquid()
	forest()
	rocks()
	grass()
	built()
	dangers()
	air()

static func noise(f: float, octaves: int, bumps: bool) -> NoiseTexture2D:
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.generate_mipmaps = true
	t.as_normal_map = bumps
	t.bump_strength = 6.0
	var n := FastNoiseLite.new()
	n.frequency = f
	n.fractal_octaves = octaves
	n.seed = 3
	t.noise = n
	return t

func add(mesh: Mesh, xf := Transform3D.IDENTITY, to: Node = self) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.transform = xf
	to.add_child(m)
	return m

static func plain(c: Color, rough := 0.9, shine := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	if shine > 0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = shine
	return m

# --- light and air ----------------------------------------------------------
func weather() -> void:
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(def.sun[0], def.sun[1], 0)
	sun.light_color = def.sun[2]
	sun.light_energy = def.sun[3]
	sun.light_angular_distance = 0.6
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.4
	sun.directional_shadow_blend_splits = false
	add_child(sun)
	Gfx.mark(sun, "sun")
	env = WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/sky.gdshader")
	for kv in [["top", def.sky[0]], ["low", def.sky[1]], ["hill", def.sky[0].lerp(def.sky[1], 0.35).darkened(0.25)]]: m.set_shader_parameter(kv[0], kv[1])
	m.set_shader_parameter("grain", grain)
	m.set_shader_parameter("cloud", 0.8 if def.key in ["galefjord", "emberfell"] else 0.45)
	m.set_shader_parameter("stars", 1.0 if def.key == "toadstool" else 0.0)
	sky.sky_material = m
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 1.0 if def.liquid not in ["glow", "lava"] else 1.7
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 1.0
	e.tonemap_white = 6.0
	e.fog_enabled = true
	e.fog_light_color = def.fog[0]
	e.fog_density = def.fog[1]
	e.fog_aerial_perspective = 0.35
	e.fog_sun_scatter = 0.15
	e.fog_sky_affect = 0.0
	e.glow_intensity = 0.55
	e.glow_bloom = 0.04
	e.glow_hdr_threshold = 1.15
	e.ssao_radius = 1.4
	e.ssao_intensity = 1.8
	e.ssr_max_steps = 40
	e.volumetric_fog_density = 0.006
	e.volumetric_fog_albedo = def.fog[0]
	e.volumetric_fog_length = 90
	e.volumetric_fog_sky_affect = 0.0
	e.adjustment_enabled = true
	e.adjustment_saturation = 1.16
	e.adjustment_contrast = 1.05
	env.environment = e
	add_child(env)
	Gfx.mark(env, "env")

# --- the ground -------------------------------------------------------------
func ground() -> void:
	var n := Track.N
	var plan := ImageTexture.create_from_image(Image.create_empty(4, 4, false, Image.FORMAT_RGBA8))
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/land.gdshader")
	for kv in [["low", def.ground[0]], ["low2", def.ground[1]], ["rock", def.ground[2]], ["road", def.ground[3]]]: m.set_shader_parameter(kv[0], kv[1])
	m.set_shader_parameter("snow", def.snow)
	m.set_shader_parameter("strata", def.get("strata", 0.0))
	m.set_shader_parameter("size", Track.CELL * n)
	m.set_shader_parameter("plan", plan)
	m.set_shader_parameter("grain", grain)
	m.set_shader_parameter("dents", dents)
	if def.liquid in ["lava", "glow"]:
		m.set_shader_parameter("glow", 1.0 if def.liquid == "lava" else 0.5)
		if def.liquid == "glow": m.set_shader_parameter("glow_color", Color(0.2, 0.85, 0.75))
	var job := WorkerThreadPool.add_group_task(chunk, 256)
	WorkerThreadPool.wait_for_group_task_completion(job)
	for c in made:
		if c == null: continue
		for k in 2:
			var i := add(c[k])
			i.material_override = m
			if k == 0: i.visibility_range_end = 150
			else:
				i.visibility_range_begin = 150
				i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.clear()

var made: Array = range(256).map(func(_i): return null)
func chunk(k: int) -> void:
	made[k] = [patch(k % 16 * 32, k / 16 * 32, 1), patch(k % 16 * 32, k / 16 * 32, 4)]

## A piece of ground, 32 cells wide, with a hem that hides cracks between fine and coarse neighbours.
func patch(x0: int, z0: int, step: int) -> ArrayMesh:
	var n := Track.N
	var side := 32 / step
	var v := PackedVector3Array()
	var nor := PackedVector3Array()
	var idx := PackedInt32Array()
	var w := side + 3
	for j in range(-1, side + 2):
		for i in range(-1, side + 2):
			var x := mini(x0 + clampi(i, 0, side) * step, n - 1)
			var z := mini(z0 + clampi(j, 0, side) * step, n - 1)
			var hem := i < 0 or j < 0 or i > side or j > side
			var h := track.land[z * n + x]
			v.append(Vector3(x * Track.CELL - Track.HALF, h - (1.0 + step) * 0.5 if hem else h, z * Track.CELL - Track.HALF))
			var a := maxi(x - 1, 0)
			var b := mini(x + 1, n - 1)
			var c := maxi(z - 1, 0)
			var d := mini(z + 1, n - 1)
			nor.append(Vector3((track.land[z * n + a] - track.land[z * n + b]) / (b - a), Track.CELL, (track.land[c * n + x] - track.land[d * n + x]) / (d - c)).normalized())
	for j in side + 2:
		for i in side + 2:
			var o := j * w + i
			idx.append_array([o, o + 1, o + w, o + 1, o + w + 1, o + w])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nor
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh

func liquid() -> void:
	var p := PlaneMesh.new()
	p.size = Vector2(2600, 2600)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/liquid.gdshader")
	m.set_shader_parameter("kind", ["water", "ice", "lava", "glow"].find(def.liquid))
	m.set_shader_parameter("land", ImageTexture.create_from_image(Image.create_from_data(Track.N, Track.N, false, Image.FORMAT_RF, track.land.to_byte_array())))
	m.set_shader_parameter("grain", grain)
	m.set_shader_parameter("dents", dents)
	m.set_shader_parameter("size", Track.CELL * Track.N)
	if def.liquid == "glow":
		m.set_shader_parameter("shallow", Color(0.15, 0.6, 0.6))
		m.set_shader_parameter("deep", Color(0.05, 0.3, 0.38))
	p.material = m
	add(p).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# --- plants and stones ------------------------------------------------------
## Many copies of a mesh, in squares, so that only those near the camera are drawn.
func strew(mesh: Mesh, places: Array, square: float, what := "", shadow := true) -> void:
	var by := {}
	for t in places: by.get_or_add(Vector2i(floori(t.origin.x / square), floori(t.origin.z / square)), []).append(t)
	for k in by:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = by[k].size()
		var mid := Vector3((k.x + 0.5) * square, 0, (k.y + 0.5) * square)
		for i in by[k].size(): mm.set_instance_transform(i, Transform3D(by[k][i].basis, by[k][i].origin - mid))
		var m := MultiMeshInstance3D.new()
		m.multimesh = mm
		m.position = mid
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		if what != "": Gfx.mark(m, what)

static func leaf(sway: float, a := Color.WHITE, b := Color.WHITE, bends := 0.0, shine := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/leaf.gdshader")
	m.set_shader_parameter("sway", sway)
	m.set_shader_parameter("tint_a", a)
	m.set_shader_parameter("tint_b", b)
	m.set_shader_parameter("bends", bends)
	m.set_shader_parameter("shine", shine)
	return m

func forest() -> void:
	var where := track.trees.map(func(t): return Transform3D(Basis(Vector3.UP, t[2]).scaled(Vector3.ONE * t[1]), t[0]))
	var kinds := 3 if def.tree != "dead" else 2
	for k in kinds:
		var mine := []
		for i in range(k, where.size(), kinds): mine.append(where[i])
		strew(tree(def.tree, k, true), mine, 64, "near")
		strew(tree(def.tree, k, false), mine, 64, "far", false)

static func tree(kind: String, form: int, fine: bool) -> ArrayMesh:
	var s := Sculpt.new()
	var r := RandomNumberGenerator.new()
	r.seed = hash([kind, form])
	var bark := plain(Color.WHITE, 0.95)
	match kind:
		"pine", "snowpine":
			var high := 9.0 + form * 2.2
			s.color = Color(0.23, 0.15, 0.1)
			s.pipe(bark, [Vector3(0, -0.6, 0), Vector3(0, high * 0.5, 0), Vector3(0, high * 0.95, 0)], [0.32, 0.2, 0.04], 7 if fine else 4)
			var m := leaf(0.0035, Color(0.85, 0.95, 0.85), Color(1.15, 1.08, 0.9))
			var layers := 8 if fine else 4
			var many := 22 if fine else 8
			for l in layers:
				var k := l / float(layers - 1)
				var y := lerpf(high * 0.2, high * 0.97, k)
				var wide := lerpf(2.5, 0.35, pow(k, 0.85)) * r.randf_range(0.9, 1.1)
				var tall := high / layers * (1.75 if fine else 1.9)
				var turn := r.randf() * TAU
				var dark := Color(0.035, 0.09, 0.045)
				var tip := Color(0.13, 0.26, 0.09) if kind == "pine" else Color(0.75, 0.82, 0.9)
				var ring := []
				for i in many:
					var a := turn + TAU * i / many
					var out := wide * ((1.0 if i % 2 == 0 else 0.62) if fine else 0.95) * r.randf_range(0.88, 1.12)
					ring.append(Vector3(cos(a) * out, y - wide * 0.3 * (1.0 if i % 2 == 0 else 0.5) + r.randf_range(-0.1, 0.1), sin(a) * out))
				var top := Vector3(0, y + tall, 0)
				for i in many:
					var j := (i + 1) % many
					var high_ := dark.lerp(tip, 0.25 if kind == "pine" else 0.75)
					s.tri(m, top, ring[i], ring[j], high_, tip if i % 2 == 0 else dark, tip if j % 2 == 0 else dark, 0)
					if fine: s.tri(m, Vector3(0, y + 0.1, 0), ring[j], ring[i], dark * 0.4, dark, dark, 1)
		"birch":
			var high := 6.5 + form * 1.6
			s.color = Color(0.72, 0.7, 0.64)
			s.pipe(bark, [Vector3(0, -0.6, 0), Vector3(0.15, high * 0.4, 0.1), Vector3(-0.1, high, 0)], [0.24, 0.17, 0.05], 7 if fine else 4)
			var m := leaf(0.006, Color(0.9, 1, 0.85), Color(1.25, 1.1, 0.8))
			for i in (11 if fine else 4):
				var a := r.randf() * TAU
				var y := r.randf_range(0.42, 1.05)
				var out := (1.15 - absf(y - 0.7)) * r.randf_range(0.4, 1.7)
				var p := Vector3(cos(a) * out, high * y, sin(a) * out)
				if fine and i % 2 == 0:
					s.color = Color(0.5, 0.48, 0.44)
					s.pipe(bark, [Vector3(0, high * (y - 0.18), 0), p], [0.07, 0.02], 4)
				s.color = Color(0.3, 0.42, 0.11)
				var big := r.randf_range(0.8, 1.35) * (1.0 if fine else 1.6)
				s.blob(m, p, Vector3(big, big * 0.8, big), 0.75, r.randi() % 99, 10 if fine else 6, fine, Color(0.07, 0.14, 0.04))
		"cactus":
			var m := plain(Color.WHITE, 0.8)
			var n := 10 if fine else 5
			s.color = Color(0.2, 0.34, 0.16)
			if form < 2:
				var high := 4.2 + form * 1.8
				s.pipe(m, [Vector3(0, -0.5, 0), Vector3(0, high * 0.6, 0), Vector3(0.05, high, 0), Vector3(0.05, high + 0.3, 0)], [0.36, 0.42, 0.36, 0.1], n)
				for x in ([-1.0, 1.0] if form == 1 else [1.0]):
					var y := r.randf_range(1.4, 2.4)
					s.pipe(m, [Vector3(0, y, 0), Vector3(x * 0.8, y + 0.1, 0), Vector3(x * 1.05, y + 0.6, 0), Vector3(x * 1.05, y + 2.0, 0), Vector3(x * 1.05, y + 2.2, 0)], [0.22, 0.25, 0.26, 0.24, 0.06], n)
			else:
				s.color = Color(0.42, 0.36, 0.16)
				var g := leaf(0.02)
				for i in (26 if fine else 8):
					var a := r.randf() * TAU
					var out := Vector3(cos(a), r.randf_range(0.5, 1.5), sin(a)).normalized() * r.randf_range(0.9, 1.7)
					var side_ := out.cross(Vector3.UP).normalized() * 0.09
					s.tri(g, side_, -side_, out, Color(0.2, 0.19, 0.08), Color(0.2, 0.19, 0.08), Color(0.6, 0.52, 0.24), -1)
		"dead":
			s.color = Color(0.075, 0.062, 0.06)
			var high := 6.0 + form * 2
			var n := 7 if fine else 4
			s.pipe(bark, [Vector3(0, -0.6, 0), Vector3(0.2, high * 0.35, 0.1), Vector3(-0.15, high * 0.7, 0), Vector3(0.3, high, 0.2)], [0.42, 0.26, 0.15, 0.02], n)
			for i in (9 if fine else 4):
				var a := r.randf() * TAU
				var y := high * r.randf_range(0.35, 0.85)
				var l := r.randf_range(1.2, 2.6)
				var d := Vector3(cos(a), 0, sin(a))
				s.pipe(bark, [Vector3(0, y, 0), d * l * 0.5 + Vector3(0, y + l * 0.25, 0), d * l + Vector3(0, y + l * 0.8, 0)], [0.12, 0.07, 0.01], 5 if fine else 3)
		"mushroom":
			var high: float = [5.0, 8.5, 12.0][form]
			var wide: float = [2.6, 3.8, 5.0][form]
			var n := 20 if fine else 9
			s.color = Color(0.72, 0.68, 0.6)
			s.lathe(bark, [[-0.8, 1.0], [0.3, 0.75], [high * 0.4, 0.5], [high * 0.8, 0.45], [high * 0.96, 0.8]], Transform3D.IDENTITY, n)
			s.color = Color.WHITE
			var under := plain([Color(0.2, 0.85, 0.7), Color(0.3, 0.6, 1.0), Color(0.85, 0.4, 0.9)][form], 0.8, 0.9)
			s.lathe(under, [[high * 0.93, 0.5], [high * 0.86, wide * 0.93]], Transform3D.IDENTITY, n)
			var cap := plain([Color(0.12, 0.35, 0.42), Color(0.24, 0.2, 0.5), Color(0.42, 0.14, 0.34)][form], 0.45)
			s.lathe(cap, [[high * 0.86, wide * 0.93], [high * 0.84, wide], [high * 0.9, wide * 1.02], [high * 0.9 + wide * 0.25, wide * 0.84], [high * 0.9 + wide * 0.43, wide * 0.5], [high * 0.9 + wide * 0.5, 0.05]], Transform3D.IDENTITY, n)
			if fine:
				for i in 14:
					var a := i * 2.4
					var k := sqrt((i + 0.6) / 15.0)
					var p := Vector3(cos(a) * wide * 0.92 * k, high * 0.9 + wide * 0.5 * (1 - k * k * 0.72), sin(a) * wide * 0.92 * k)
					s.blob(under, p, Vector3(1, 0.3, 1) * wide * 0.075, 0, 0, 8)
	return s.done()

func stone_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var c: Color = def.ground[2]
	m.albedo_color = c.lightened(0.12)
	m.albedo_texture = soft
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.2
	m.normal_enabled = true
	m.normal_texture = dents
	m.normal_scale = 1.2
	m.roughness = 0.9
	return m

func rocks() -> void:
	var m := stone_mat()
	for k in 3:
		var s := Sculpt.new()
		s.blob(m, Vector3.ZERO, Vector3(1.1, 0.95, 1.05), 0.75, k + 4, 14, true)
		var mine := []
		for i in range(k, track.stones.size(), 3):
			var t: Array = track.stones[i]
			mine.append(Transform3D(Basis(Vector3.UP, t[2]).scaled(Vector3.ONE * t[1]), t[0]))
		strew(s.done(true), mine, 80)
	for t in track.things: add(log_mesh(t.r, t.len, int(t.at) % 5), t.xf)

func log_mesh(r: float, len_: float, form: int) -> ArrayMesh:
	var s := Sculpt.new()
	var bark := StandardMaterial3D.new()
	bark.albedo_color = {"emberfell": Color(0.16, 0.13, 0.12), "frostfang": Color(0.5, 0.45, 0.43), "sunbreak": Color(0.75, 0.6, 0.45)}.get(def.key, Color(0.42, 0.29, 0.19))
	bark.albedo_texture = grain
	bark.normal_enabled = true
	bark.normal_texture = dents
	bark.normal_scale = 1.6
	bark.uv1_triplanar = true
	bark.uv1_scale = Vector3(0.9, 0.12, 0.9)
	bark.roughness = 0.95
	var rings := []
	for i in 9:
		var ring := PackedVector3Array()
		for k in 14:
			var a := TAU * k / 14
			var o := r * (1.0 + 0.06 * sin(k * 5.0 + i * 1.7 + form))
			ring.append(Vector3(cos(a) * o, lerpf(-len_ / 2, len_ / 2, i / 8.0), sin(a) * o))
		rings.append(ring)
	s.skin(bark, rings, false)
	var cut := plain(Color(0.72, 0.52, 0.32))
	for y in [-1.0, 1.0]: s.lathe(cut, [[y * len_ / 2, r * 0.98], [y * (len_ / 2 + 0.02), r * 0.9]] if y > 0 else [[y * (len_ / 2 + 0.02), r * 0.9], [y * len_ / 2, r * 0.98]], Transform3D.IDENTITY, 14)
	for i in 4:
		var y := lerpf(-len_ * 0.4, len_ * 0.4, i / 3.0)
		var a := i * 1.9 + form
		if sin(a) < -0.3: continue
		s.pipe(bark, [Vector3(0, y, 0), Vector3(cos(a), 0.2, sin(a)) * r * 1.7 + Vector3(0, y, 0)], [r * 0.25, r * 0.12], 6)
	return s.done(true)

func grass() -> void:
	if def.grass <= 0: return
	var s := Sculpt.new()
	var r := RandomNumberGenerator.new()
	r.seed = 2
	var m := leaf(0.22, Color(0.8, 0.88, 0.8), Color(1.2, 1.12, 0.95), 1.0, 0.25 if def.key == "toadstool" else 0.0)
	var a: Color = def.blade[0]
	var b: Color = def.blade[1]
	for i in 9:
		var t := r.randf() * TAU
		var root := Vector3(cos(t * 3), 0, sin(t * 2)) * r.randf_range(0.0, 0.34)
		var tall := r.randf_range(0.35, 0.8)
		var lean := Vector3(cos(t), 0, sin(t)) * tall * r.randf_range(0.2, 0.55)
		var side_ := Vector3(-sin(t), 0, cos(t)) * 0.035
		var mid := root + lean * 0.35 + Vector3(0, tall * 0.6, 0)
		var c := a.lerp(b, 0.55)
		s.tri(m, root - side_, root + side_, mid + side_ * 0.7, a, a, c, 0)
		s.tri(m, root - side_, mid + side_ * 0.7, mid - side_ * 0.7, a, c, c, 0)
		s.tri(m, mid - side_ * 0.7, mid + side_ * 0.7, root + lean + Vector3(0, tall, 0), c, c, b, 0)
	var spots := []
	var rng := track.rng
	for p in track.plats + track.extras:
		if p.kind in ["raft", "crystal", "beam"] or p.has("bare"): continue
		var many := int((p.hx + p.hz) * 9 * def.grass)
		for i in many:
			var x: float = rng.randf_range(-1, 1)
			var z: float = rng.randf_range(-1, 1)
			if rng.randf() < 0.75:             # mostly along the edges, so the middle is easy to read
				if rng.randf() < p.hz / (p.hx + p.hz): x = signf(x) * rng.randf_range(0.82, 0.98)
				else: z = signf(z) * rng.randf_range(0.86, 0.98)
			var size := rng.randf_range(0.6, 1.2)
			spots.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size, size, size)), p.pos + p.b * Vector3(x * p.hx, 0, z * p.hz)))
	for i in int(34000 * def.grass):
		var at := track.plats[rng.randi() % track.plats.size()]
		var a_ := rng.randf() * TAU
		var far := 3 + rng.randf() * 30
		var q := Vector3(at.pos.x + cos(a_) * far, 0, at.pos.z + sin(a_) * far)
		if absf(q.x) > Track.HALF - 4 or absf(q.z) > Track.HALF - 4: continue
		q.y = track.height(q.x, q.z)
		if q.y < 0.7 or q.y > def.snow - 4 or track.normal(q.x, q.z).y < 0.78: continue
		var size := rng.randf_range(0.8, 1.7)
		spots.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size, size, size)), q))
	strew(s.done(), spots, 32, "grass", false)

# --- made by goats ----------------------------------------------------------
func flag(p: Vector3, c: Color, tall := 3.2) -> void:
	if not made_flags.has(c):
		var s := Sculpt.new()
		s.pipe(plain(Color(0.5, 0.36, 0.22)), [Vector3(0, -1, 0), Vector3(0, 1, 0)], 0.05, 6)
		var m := leaf(0.5)
		s.color = c
		for i in 4:
			var x := i * 0.35
			var y := i / 4.0
			s.quad(m, Vector3(x, 0.94 - y * 0.2, 0), Vector3(x, 0.5 + y * 0.2, 0), Vector3(x + 0.35, 0.55 + y * 0.2, 0), Vector3(x + 0.35, 0.89 - y * 0.2, 0))
		made_flags[c] = s.done()
	add(made_flags[c], Transform3D(Basis(Vector3.UP, 0.6).scaled(Vector3(1.6, tall / 2, 1.6)), p + Vector3(0, tall / 2, 0)))
var made_flags := {}

## The top of a platform: earth, grass, snow or ice, painted by the corner.
func top_color(p: Dictionary) -> Color:
	if p.ice: return Color(0.55, 0.8, 0.95)
	if p.kind in ["runway", "road"]: return def.ground[3].lightened(0.12)
	return (def.ground[1] if def.liquid != "lava" else def.ground[3]).lightened(0.12)

## A platform on a pillar of rock, all the way down to the ground.
func pillar(p: Dictionary) -> void:
	var s := Sculpt.new()
	var r := RandomNumberGenerator.new()
	r.seed = hash([p.i, def.seed, p.pos.x])
	var stone := stone_mat()
	var top := top_mat(p)
	var flat: bool = p.tilt == 0
	var deep: float = clampf(p.pos.y - track.height(p.pos.x, p.pos.z) + 4, 4, 70) if flat else 3.4
	var n := 28
	var ring := func(y: float, out: float, wild: float) -> PackedVector3Array:
		var o := PackedVector3Array()
		for i in n:
			var a := TAU * (i + 0.5) / n
			# a square with cut corners at the top, rounder further down
			var e := lerpf(5.5, 2.2, clampf(-y / 14, 0, 1))
			var c := cos(a)
			var z := sin(a)
			var l := pow(pow(absf(c), e) + pow(absf(z), e), -1.0 / e)
			var k := out * (1 + wild * (rough_at(a, y, p.i)))
			var hx: float = lerpf(p.hx, minf(p.hx, p.hz) * 1.05, clampf(-y / 16, 0, 1))
			var hz: float = lerpf(p.hz, minf(p.hx, p.hz * 0.8 + 1), clampf(-y / 16, 0, 1)) if p.hz < 14 else p.hz * lerpf(1.0, 0.72, clampf(-y / 16, 0, 1))
			o.append(Vector3(c * l * hx * k, y, z * l * hz * k))
		return o
	s.skin(top, [ring.call(-0.75, 1.0, 0.0), ring.call(-0.12, 1.012, 0.0), ring.call(0.0, 0.985, 0.0)], true, 0)
	var rings := []
	var y := -0.55
	while y > -deep:
		rings.push_front(ring.call(y, 0.97 - 0.2 * clampf(-y / 9.0, 0, 1) + 0.012 * maxf(0, -y - 14), 0.12 if y < -0.8 else 0.02))
		y -= 1.3 + -y * 0.16
	rings.push_front(ring.call(-deep, (0.8 if flat else 0.45) + 0.012 * maxf(0, deep - 14), 0.16))
	s.skin(stone, rings, true, 0)
	add(s.done(true), Transform3D(p.b, p.pos))
	if p.ramp > 0: ramp(p)

func rough_at(a: float, y: float, i: int) -> float:
	return track.rough.get_noise_3d(cos(a) * 30 + i * 50, y * 3.4, sin(a) * 30) * 1.7

var tops := {}
func top_mat(p: Dictionary) -> StandardMaterial3D:
	var key := str(top_color(p), p.ice)
	if not tops.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = top_color(p).lightened(0.18)
		m.albedo_texture = soft
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE * 0.16
		m.normal_enabled = true
		m.normal_texture = dents
		m.normal_scale = 0.15 if p.ice else 0.9
		m.roughness = 0.06 if p.ice else 0.95
		m.metallic_specular = 0.7 if p.ice else 0.25
		tops[key] = m
	return tops[key]

func ramp(p: Dictionary) -> void:
	var s := Sculpt.new()
	var w: float = p.hx * 0.8
	var many := 15
	for k in many:
		var f := (k + 0.5) / many
		var z: float = -p.hz + Track.RAMP * (1 - f)
		var y: float = p.ramp * f
		s.color = Color(0.56, 0.39, 0.22) * (0.8 + 0.35 * fposmod(sin((k + p.i) * 12.9) * 43.7, 1.0))
		if k >= many - 2: s.color = Color(1, 0.42, 0.08) if k % 2 else Color(0.95, 0.9, 0.8)
		s.color.a = 1
		s.box(timber, Transform3D(Basis(Vector3.RIGHT, atan2(p.ramp, Track.RAMP)), Vector3(sin(k * 7.0) * 0.08, y - 0.03, z)), Vector3(w, 0.07, Track.RAMP / many * 0.49))
	s.color = Color(0.4, 0.28, 0.17)
	for x in [-1.0, -0.33, 0.33, 1.0]:
		s.pipe(timber, [Vector3(x * w * 0.96, -0.1, -p.hz + Track.RAMP), Vector3(x * w * 0.96, p.ramp - 0.32, -p.hz + 0.1)], 0.18, 7)
		for z in [0.2, 4.0, 8.0]: s.pipe(timber, [Vector3(x * w * 0.96, -0.3, -p.hz + z), Vector3(x * w * 0.96, p.ramp * (1 - z / Track.RAMP) - 0.2, -p.hz + z)], 0.15, 6)
	add(s.done(), Transform3D(p.b, p.pos))
	for x in [-1.0, 1.0]: flag(p.pos + p.b * Vector3(x * (w + 0.4), 0, -p.hz + 0.5), Color(1, 0.36, 0.08), 5.4)

func planks(p: Dictionary) -> ArrayMesh:
	var s := Sculpt.new()
	var many := maxi(4, int(p.hz * 2 / 0.95))
	for k in many:
		s.color = Color(0.58, 0.41, 0.24) * (0.78 + 0.4 * fposmod(sin((k * 3 + p.i) * 12.9) * 43.7, 1.0))
		s.color.a = 1
		s.box(timber, Transform3D(Basis.IDENTITY, Vector3(0, -0.12, lerpf(-p.hz, p.hz, (k + 0.5) / many))), Vector3(p.hx, 0.12, p.hz / many * 0.96))
	s.color = Color(0.36, 0.25, 0.15)
	var t: float = p.thick
	for x in [-0.72, 0.0, 0.72]: s.pipe(timber, [Vector3(x * p.hx, -t * 0.55, -p.hz * 1.02), Vector3(x * p.hx, -t * 0.55, p.hz * 1.02)], t * 0.28, 9)
	return s.done()

func built() -> void:
	for p in track.plats + track.extras:
		match p.kind:
			"beam":
				add(planks(p), Transform3D(p.b, p.pos))
				var s := Sculpt.new()
				s.color = Color(0.36, 0.25, 0.15)
				for z in [-0.8, 0.8]:
					var foot: Vector3 = p.pos + p.b * Vector3(0, 0, z * p.hz)
					var deep := foot.y - track.height(foot.x, foot.z) + 2
					for x in [-1.0, 1.0]: s.pipe(timber, [Vector3(x * p.hx * 0.6, -0.8, z * p.hz), Vector3(x * (p.hx * 0.6 + deep * 0.1), -deep, z * p.hz)], [0.22, 0.34], 7)
				add(s.done(), Transform3D(p.b, p.pos))
			"raft":
				var n := add(planks(p), Transform3D(p.b, p.pos))
				var s := Sculpt.new()        # hangs under a glowing stone that floats
				var glow := plain(Color(1, 0.62, 0.15), 0.4, 1.6)
				for x in [-1.0, 1.0]:
					for z in [-1.0, 1.0]: s.blob(glow, Vector3(x * p.hx * 0.9, 0.12, z * p.hz * 0.92), Vector3(0.28, 0.22, 0.28), 0.2, 3, 8, true)
				s.blob(glow, Vector3(0, -2.2, 0), Vector3(1.5, 1.5, 1.5), 0.6, p.i, 9, true)
				add(s.done(), Transform3D.IDENTITY, n)
				movers.append([{type="raft", plat=p}, n, null])
			"crystal":
				var s := Sculpt.new()
				var m := StandardMaterial3D.new()
				m.albedo_color = Color(0.35, 0.85, 1.0, 0.75)
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				m.emission_enabled = true
				m.emission = Color(0.1, 0.6, 0.9)
				m.roughness = 0.15
				s.hull(m, [[-p.hz, p.hx, -p.thick, 0.0, 0.95], [p.hz, p.hx, -p.thick, 0.0, 0.95]], 24)
				s.blob(m, Vector3(0, -p.thick, 0), Vector3(p.hx * 0.7, 2.6, p.hz * 0.7), 0.6, p.i, 9, true)
				movers.append([{type="crystal", plat=p}, add(s.done(), Transform3D(p.b, p.pos)), m])
			_: pillar(p)
		if p.check and p.kind != "start": camp(p)
	var summit := track.plats[-1]
	gate(summit)
	var ring := Sculpt.new()
	var gold := plain(Color(1, 0.72, 0.15), 0.3, 1.5)
	var path := []
	for i in 29: path.append(Vector3(cos(TAU * i / 28) * 2.3, sin(TAU * i / 28) * 2.3, 0))
	ring.pipe(gold, path, 0.13, 8)
	var ring_mesh := ring.done()
	for r in track.rings:
		var m := add(ring_mesh, Transform3D(Basis.looking_at(r.dir, Vector3.UP), r.pos))
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rings.append(m)
	var crate := Sculpt.new()
	var plank := plain(Color(0.62, 0.42, 0.22))
	crate.box(plank, Transform3D.IDENTITY, Vector3.ONE * 0.62)
	var rim := plain(Color(1, 0.5, 0.08), 0.5, 0.7)
	for a in [Vector3.UP, Vector3.RIGHT, Vector3.BACK]:
		for x in [-1.0, 1.0]:
			for y in [-1.0, 1.0]:
				var u := Vector3(a.y, a.z, a.x)
				var v := Vector3(a.z, a.x, a.y)
				crate.pipe(rim, [(-a + u * x + v * y) * 0.64, (a + u * x + v * y) * 0.64], 0.085, 6)
	var crate_mesh := crate.done()
	for c in track.crates: crates.append(add(crate_mesh, Transform3D(Basis.IDENTITY, c.pos)))
	var pad := Sculpt.new()
	pad.color = Color(0.9, 0.84, 0.75)
	pad.lathe(plain(Color.WHITE), [[-0.6, 0.9], [0.25, 0.7]], Transform3D.IDENTITY, 14)
	pad.color = Color.WHITE
	pad.lathe(plain(Color(0.85, 0.09, 0.06), 0.35, 0.25), [[0.18, 0.6], [0.1, 2.5], [0.24, 2.55], [0.5, 2.1], [0.7, 1.2], [0.75, 0.05]], Transform3D.IDENTITY, 22)
	for i in 9:
		var a := i * 2.4
		var k := sqrt((i + 0.4) / 9.0) * 0.85
		pad.blob(plain(Color(1, 0.95, 0.85), 0.5, 0.35), Vector3(cos(a) * 2.4 * k, 0.75 - k * k * 0.5, sin(a) * 2.4 * k), Vector3(0.28, 0.08, 0.28), 0, 0, 8)
	var pad_mesh := pad.done()
	for p in track.plats:
		if p.pad: add(pad_mesh, Transform3D(Basis.IDENTITY, p.pos))

## Somewhere to rest: banners that light up when you have been there, and a fire.
func camp(p: Dictionary) -> void:
	var s := Sculpt.new()
	s.color = Color(0.45, 0.31, 0.19)
	for x in [-1.0, 1.0]: s.pipe(timber, [Vector3(x * (p.hx - 0.7), -0.5, p.hz - 1.2), Vector3(x * (p.hx - 0.7), 5.4, p.hz - 1.2)], [0.22, 0.16], 8)
	s.pipe(timber, [Vector3(-p.hx + 0.1, 5.2, p.hz - 1.2), Vector3(p.hx - 0.1, 5.2, p.hz - 1.2)], 0.15, 8)
	for a in 5: s.pipe(timber, [Vector3(p.hx - 1.3 + cos(a * 1.26) * 0.6, 0.1, -p.hz + 1.6 + sin(a * 1.26) * 0.6), Vector3(p.hx - 1.3, 0.55, -p.hz + 1.6)], 0.1, 5)
	s.color = Color.WHITE
	s.blob(plain(Color(1, 0.45, 0.08), 0.9, 3.0), Vector3(p.hx - 1.3, 0.6, -p.hz + 1.6), Vector3(0.3, 0.6, 0.3), 0.5, 2, 8, true)
	add(s.done(), Transform3D(p.b, p.pos))
	var banner := Sculpt.new()
	var m := leaf(0.02)
	banner.color = Color.WHITE
	for i in 7:
		var x := lerpf(-p.hx + 1.6, p.hx - 1.6, i / 6.0)
		banner.tri(m, Vector3(x - 0.55, 5.1, p.hz - 1.2), Vector3(x + 0.55, 5.1, p.hz - 1.2), Vector3(x, 3.9, p.hz - 1.2))
	add(banner.done(), Transform3D(p.b, p.pos))
	banners[p.i] = m
	m.set_shader_parameter("tint_a", Color(0.5, 0.55, 0.55))
	m.set_shader_parameter("tint_b", Color(0.5, 0.55, 0.55))
var banners := {}

func reached(at: int) -> void:
	for i in banners:
		if i <= at:
			banners[i].set_shader_parameter("tint_a", Color(1, 0.4, 0.06))
			banners[i].set_shader_parameter("tint_b", Color(1, 0.4, 0.06))
			banners[i].set_shader_parameter("shine", 0.5)

var timber: StandardMaterial3D = plain(Color.WHITE)
var cloth := {}

func gate(p: Dictionary) -> void:
	var s := Sculpt.new()
	var wood := plain(Color(0.42, 0.28, 0.16))
	var w: float = p.hx - 1
	for x in [-1.0, 1.0]:
		s.pipe(wood, [Vector3(x * w, -1, 0), Vector3(x * w, 7.4, 0)], [0.42, 0.32], 9)
		s.pipe(wood, [Vector3(x * w, 5.2, 0), Vector3(x * (w - 2.0), 7.0, 0)], 0.15, 6)
	s.pipe(wood, [Vector3(-w - 1, 7.0, 0), Vector3(0, 7.25, 0), Vector3(w + 1, 7.0, 0)], 0.32, 9)
	var n := 18
	for y in 3:
		for i in n:
			var c := plain(Color(0.96, 0.94, 0.88)) if (i + y) % 2 else plain(Color(0.06, 0.07, 0.08))
			var a := lerpf(-w + 1, w - 1, i / float(n))
			var b := lerpf(-w + 1, w - 1, (i + 1) / float(n))
			s.quad(cloth.get_or_add((i + y) % 2, c), Vector3(a, 6.7 - y * 0.5, 0.05), Vector3(a, 6.2 - y * 0.5, 0.05), Vector3(b, 6.2 - y * 0.5, 0.05), Vector3(b, 6.7 - y * 0.5, 0.05), -1)
	CarMesh.horns(s, Vector3(0, 7.4, 0), 6.0)
	for m in cloth.values(): m.cull_mode = BaseMaterial3D.CULL_DISABLED
	add(s.done(), Transform3D(p.b, p.pos))

func dangers() -> void:
	for d in track.dangers:
		match d.type:
			"swing":
				var s := Sculpt.new()
				s.blob(stone_mat(), Vector3.ZERO, Vector3.ONE * 1.75, 0.3, 5, 16, true)
				for a in 5: s.lathe(CarMesh.mat("steel"), [[1.5, 0.3], [2.0, 0.05]], Transform3D(Basis(Vector3(cos(a * 1.3), 0, sin(a * 1.3)), a * 1.25), Vector3.ZERO), 8)
				var ball := add(s.done(true))
				var rope := Sculpt.new()
				rope.pipe(plain(Color(0.4, 0.3, 0.2)), [Vector3.ZERO, Vector3(0, 1, 0)], 0.09, 6)
				var post := Sculpt.new()
				var wood := plain(Color(0.36, 0.25, 0.16))
				var w := 14.5
				for x in [-1.0, 1.0]: post.pipe(wood, [Vector3(x * (w + 5), -32, 0), Vector3(x * w, 13.6, 0)], [0.5, 0.3], 8)
				post.pipe(wood, [Vector3(-w - 1, 13.5, 0), Vector3(w + 1, 13.5, 0)], 0.35, 8)
				add(post.done(), Transform3D(Track.look(track.plats[d.at].turn), d.pos))
				movers.append([d, ball, add(rope.done())])
			"geyser":
				var s := Sculpt.new()
				s.color = Color.WHITE
				s.lathe(stone_mat(), [[-0.5, 4.2], [0.22, 3.0], [0.3, 2.5], [-0.05, 2.0], [-0.4, 0.3]], Transform3D.IDENTITY, 18)
				add(s.done(true), Transform3D(Basis.IDENTITY, d.pos))
				var p := Fx.spray(240, 1.0, Color(1, 0.4, 0.06, 0.9) if def.liquid == "lava" else Color(0.85, 0.95, 1, 0.65), 1.5, def.liquid == "lava")
				var pm: ParticleProcessMaterial = p.process_material
				pm.direction = Vector3.UP
				pm.spread = 9
				pm.initial_velocity_min = 17
				pm.initial_velocity_max = 25
				pm.gravity = Vector3(0, -20, 0)
				pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
				pm.emission_sphere_radius = 1.2
				p.position = d.pos
				p.visibility_aabb = AABB(Vector3(-9, -2, -9), Vector3(18, 26, 18))
				add_child(p)
				movers.append([d, p, null])
			"gust":
				var p := Fx.spray(110, 1.3, Color(1, 1, 1, 0.5), 0.35, false)
				var pm: ParticleProcessMaterial = p.process_material
				pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
				pm.emission_box_extents = Vector3(12, 4, 16)
				pm.direction = track.plats[d.at].b.x * d.dir
				pm.spread = 4
				pm.initial_velocity_min = 24
				pm.initial_velocity_max = 34
				pm.gravity = Vector3.ZERO
				p.draw_pass_1 = Fx.streak()
				p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
				p.position = d.pos - track.plats[d.at].b.x * d.dir * 14 + Vector3(0, 2.5, 0)
				p.visibility_aabb = AABB(Vector3(-50, -10, -50), Vector3(100, 20, 100))
				add_child(p)
				flag(d.pos + track.plats[d.at].b * Vector3(track.plats[d.at].hx, 0, track.plats[d.at].hz - 1), Color(0.3, 0.75, 1), 4.6)
				movers.append([d, p, null])
			"bombs":
				var rock := Sculpt.new()
				rock.blob(plain(Color(0.9, 0.25, 0.03), 0.9, 2.5), Vector3.ZERO, Vector3.ONE * 0.9, 0.5, 3, 10, true)
				var ball := rock.done()
				var flat := Sculpt.new()
				var path := []
				for i in 25: path.append(Vector3(cos(TAU * i / 24), 0, sin(TAU * i / 24)))
				flat.pipe(plain(Color(1, 0.12, 0.03), 0.9, 3.0), path, 0.045, 5)
				var circle := flat.done()
				for k in Track.BOMBS:
					var a := add(circle)
					var b := add(ball)
					a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					bombs.append([a, b, 0.0])

func air() -> void:
	var what: String = def.get("air", "")
	if what == "": return
	var p := Fx.spray({"snow": 900, "ash": 500, "spores": 420}[what], 6.0, {"snow": Color(1, 1, 1, 0.9), "ash": Color(1, 0.45, 0.12, 0.9), "spores": Color(0.45, 1, 0.8, 0.8)}[what], {"snow": 0.09, "ash": 0.07, "spores": 0.1}[what], what != "snow")
	var pm: ParticleProcessMaterial = p.process_material
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(42, 15, 42)
	pm.direction = Vector3(0.4, -1 if what == "snow" else 1, 0.2)
	pm.spread = 40
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 3.0
	pm.gravity = Vector3(0.6, -0.7 if what == "snow" else 0.25, 0)
	pm.scale_curve = null
	p.name = "Air"
	p.preprocess = 5
	p.emitting = true
	p.visibility_aabb = AABB(Vector3(-60, -40, -60), Vector3(120, 80, 120))
	add_child(p)
	Gfx.mark(p, "air")

func tick(t: float, dt: float, eye: Vector3, world: World) -> void:
	clock += dt
	if has_node("Air"): get_node("Air").position = eye
	for m in movers:
		var d: Dictionary = m[0]
		match d.type:
			"raft": m[1].position = track.place(d.plat, t)
			"crystal":
				var k := track.there(d.plat, t)
				m[1].visible = k > 0
				m[2].emission_energy_multiplier = 0.7 if k >= 1 else 1.5 + 1.5 * sin(clock * 24)
				m[1].position = d.plat.pos + (Vector3.ZERO if k >= 1 else Vector3(sin(clock * 50), 0, cos(clock * 43)) * 0.05)
			"swing":
				var p := track.swing(d, t)
				var top: Vector3 = d.pos + Vector3(0, 13.5, 0)
				var up := (top - p).normalized()
				var b := Basis(up.cross(track.plats[d.at].b.z).normalized(), up, track.plats[d.at].b.z).orthonormalized()
				m[1].transform = Transform3D(b, p)
				m[2].transform = Transform3D(b * Basis.from_scale(Vector3(1, top.distance_to(p), 1)), p)
			"geyser":
				var g := track.geyser(d, t)
				var on: bool = g >= 0 or (g > -1.0 and fmod(clock, 0.25) < 0.05)
				if on and g >= 0 and not m[1].emitting and eye.distance_to(d.pos) < 90: Sfx.play("geyser", d.pos)
				m[1].emitting = on
				m[1].speed_scale = 1.0 if g >= 0 else 0.4
			"gust": m[1].emitting = absf(track.gust(d, t)) > 0.1
	for k in bombs.size():
		var x := track.bomb(k, t)
		var a: float = x[1]
		var shown: bool = a < 0.75 and x[0].y > -50
		bombs[k][0].visible = shown
		bombs[k][1].visible = a > 0.42 and shown
		if shown:
			bombs[k][0].transform = Transform3D(Basis.from_scale(Vector3(1, 4, 1) * (4.5 - 1.0 * absf(sin(clock * 9)))), x[0] + Vector3(0, 0.35, 0))
			bombs[k][1].position = x[0] + Vector3(14, 60, 6) * (0.75 - a) / 0.33
		elif bombs[k][2] < 0.75 and a >= 0.75 and eye.distance_to(x[0]) < 140: world.happened.emit("boom", [x[0], 0])
		bombs[k][2] = a
	for i in rings.size():
		var r: MeshInstance3D = rings[i]
		var got: float = r.get_meta("got", 0.0)
		if got > 0:
			r.set_meta("got", got - dt)
			r.scale = Vector3.ONE * (1 + (1 - got) * 1.6) if got > 0.6 else Vector3.ONE * 0.001
			if got - dt <= 0: r.scale = Vector3.ONE
		r.rotate_object_local(Vector3.BACK, dt)
	for i in crates.size():
		var c: MeshInstance3D = crates[i]
		c.visible = world.crate_back[i] <= world.tick
		c.rotation = Vector3(0.4, clock * 1.6 + i, 0.3)
		c.position.y = track.crates[i].pos.y + sin(clock * 2 + i) * 0.15
