class_name Fx
extends RefCounted
## Dust, smoke, sparks and explosions.
static var kept := {}

static func dot() -> Texture2D:
	if not kept.has("dot"):
		var g := Gradient.new()
		g.colors = [Color.WHITE, Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)]
		g.offsets = [0.0, 0.45, 1.0]
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(0.5, 0.0)
		t.width = 64
		t.height = 64
		kept.dot = t
	return kept.dot

static func card(size: float, add: bool) -> Mesh:
	var key := "card%s%s" % [size, add]
	if not kept.has(key):
		var q := QuadMesh.new()
		q.size = Vector2.ONE * size
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if add else BaseMaterial3D.SHADING_MODE_PER_VERTEX
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if add else BaseMaterial3D.BLEND_MODE_MIX
		m.albedo_texture = dot()
		m.vertex_color_use_as_albedo = true
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		q.material = m
		kept[key] = q
	return kept[key]

static func streak() -> Mesh:
	if not kept.has("streak"):
		var q := QuadMesh.new()
		q.size = Vector2(0.07, 3.2)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_texture = dot()
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		q.material = m
		kept.streak = q
	return kept.streak

## Particles that wait to be switched on.
static func spray(amount: int, life: float, c: Color, size: float, add: bool, once := false) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = Gfx.many(amount) if not Cfg.headless() else 1
	p.lifetime = life
	p.one_shot = once
	p.explosiveness = 0.95 if once else 0.0
	p.emitting = false
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.draw_pass_1 = card(size, add)
	var m := ParticleProcessMaterial.new()
	m.color = c
	m.angle_max = 360
	m.scale_min = 0.6
	m.scale_max = 1.3
	var g := Gradient.new()
	g.colors = [Color(1, 1, 1, 0), Color.WHITE, Color(1, 1, 1, 0)]
	g.offsets = [0.0, 0.08, 1.0]
	var t := GradientTexture1D.new()
	t.gradient = g
	m.color_ramp = t
	var cu := Curve.new()
	cu.add_point(Vector2(0, 0.35))
	cu.add_point(Vector2(1, 1))
	var ct := CurveTexture.new()
	ct.curve = cu
	m.scale_curve = ct
	p.process_material = m
	return p

static func dust(c: Color) -> GPUParticles3D:
	var p := spray(46, 0.9, c, 2.0, false)
	var m: ParticleProcessMaterial = p.process_material
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(0.9, 0.1, 0.3)
	m.direction = Vector3.UP
	m.spread = 60
	m.initial_velocity_min = 1
	m.initial_velocity_max = 3.5
	m.gravity = Vector3(0, 0.6, 0)
	return p

## Something that happens once, at one place, and then goes away.
static func burst(to: Node, at: Vector3, amount: int, life: float, c: Color, size: float, fast: float, add: bool, pull := -8.0) -> void:
	var p := spray(amount, life, c, size, add, true)
	var m: ParticleProcessMaterial = p.process_material
	m.direction = Vector3.UP
	m.spread = 85
	m.initial_velocity_min = fast * 0.3
	m.initial_velocity_max = fast
	m.gravity = Vector3(0, pull, 0)
	m.damping_min = fast * 0.4
	m.damping_max = fast * 0.8
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = size * 0.4
	to.add_child(p)
	p.global_position = at
	p.emitting = true
	to.get_tree().create_timer(life + 0.3).timeout.connect(p.queue_free)

static func boom(to: Node, at: Vector3, big := 1.0) -> void:
	burst(to, at, 26, 0.45, Color(1, 0.75, 0.3), 2.6 * big, 9 * big, true, 0)
	burst(to, at, 30, 0.7, Color(1, 0.35, 0.08), 0.28, 22 * big, true, -14)
	burst(to, at, 22, 1.4, Color(0.16, 0.15, 0.14, 0.7), 3.4 * big, 7 * big, false, 1.5)
	var l := OmniLight3D.new()
	l.light_color = Color(1, 0.6, 0.25)
	l.light_energy = 7
	l.omni_range = 16
	to.add_child(l)
	l.global_position = at + Vector3(0, 1, 0)
	var t := l.create_tween()
	t.tween_property(l, "light_energy", 0.0, 0.35)
	t.tween_callback(l.queue_free)

## A ring that runs out over the ground.
static func wave(to: Node, at: Vector3, reach: float, c: Color) -> void:
	var m := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.86
	t.outer_radius = 1.0
	t.rings = 32
	t.ring_segments = 6
	m.mesh = t
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = c
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	to.add_child(m)
	m.global_position = at
	m.scale = Vector3.ONE * 0.5
	var tw := m.create_tween().set_parallel()
	tw.tween_property(m, "scale", Vector3(reach, 2.5, reach), 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.4)
	tw.chain().tween_callback(m.queue_free)
