class_name Gfx
extends RefCounted
## The graphics slider and the choices below it. Everything changes at once, also in the middle of a race.
## Nothing here changes how far anyone can see: the fog, the road and the dangers are the same for all.
const NAMES := ["Lowest", "Low", "Medium", "High", "Highest"]
# What a player can set by hand: the names of the steps.
const OWN := {
	scale=["50%", "60%", "70%", "80%", "100%"],
	shadow=["Off", "Low", "Medium", "High", "Best"],
	smooth=["Off", "FXAA", "MSAA 2x", "MSAA 4x"],
	effects=["Off", "Glow", "+ Contact shadows", "+ Reflections", "+ Light shafts"],
	plants=["Few", "Some", "Many", "Dense", "Wild"],
	bits=["Few", "Some", "Many", "All"]}
const TITLES := {scale="Resolution", shadow="Shadows", smooth="Smooth edges", effects="Effects", plants="Plants", bits="Particles"}
const LEVELS := [
	{scale=0, shadow=0, smooth=0, effects=0, plants=0, bits=0},
	{scale=1, shadow=1, smooth=0, effects=0, plants=1, bits=1},
	{scale=2, shadow=2, smooth=1, effects=1, plants=2, bits=2},
	{scale=3, shadow=3, smooth=2, effects=2, plants=3, bits=3},
	{scale=4, shadow=4, smooth=3, effects=4, plants=4, bits=3}]
const SCALE := [0.5, 0.6, 0.7, 0.8, 1.0]
const PLANTS := [0.06, 0.22, 0.45, 0.75, 1.0]
const BITS := [0.25, 0.5, 0.8, 1.0]
static var less := 1.0          # pace.gd draws fewer pixels when it must

static func get_(what: String) -> int:
	return Cfg.custom.get(what, LEVELS[Cfg.gfx][what])

static func title() -> String:
	return "Custom" if Cfg.custom else NAMES[Cfg.gfx]

## A first guess for this computer. The player can move the slider afterwards.
static func guess() -> int:
	var card := RenderingServer.get_video_adapter_name().to_lower()
	if "apple" in card: return 3 if "max" in card or "ultra" in card or "pro" in card else 2
	match RenderingServer.get_video_adapter_type():
		RenderingDevice.DEVICE_TYPE_DISCRETE_GPU: return 4 if "rtx" in card or "rx 7" in card or "rx 9" in card else 3
		RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU: return 1
	return 0

static func resolution(vp: Viewport) -> void:
	# The slider thinks in pixels of a 1600 x 1000 picture, so a sharp laptop screen is not punished for being sharp.
	var size := Vector2(vp.get_window().size) if vp.get_window() else Vector2(1600, 900)
	var many := sqrt(size.x * size.y / 2.6e6)
	var s: float = SCALE[get_("scale")]
	if get_("scale") < 4: s = s / maxf(1.0, many)
	s = clampf(s * less, 0.3, 1.0)
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if s < 0.99 and get_("scale") > 0 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = s
	vp.fsr_sharpness = 0.35

static func use(tree: SceneTree) -> void:
	if Cfg.headless(): return
	var vp := tree.root
	resolution(vp)
	var aa := get_("smooth")
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][aa]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if aa == 1 else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.positional_shadow_atlas_size = 0 if get_("shadow") < 3 else 2048
	vp.mesh_lod_threshold = [5.0, 3.0, 2.0, 1.2, 1.0][get_("plants")]
	RenderingServer.directional_shadow_atlas_set_size([256, 1024, 2048, 4096, 6144][get_("shadow")], true)
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][get_("shadow")])
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_LOW if get_("effects") < 4 else RenderingServer.ENV_SSAO_QUALITY_MEDIUM, true, 0.5, 2, 60, 200)
	RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_LOW, true, 0.5, 4, 50, 200)
	for n in tree.get_nodes_in_group("gfx"): fit(n)

static func pace() -> void:
	Engine.max_fps = Cfg.fps_max
	if Cfg.headless(): return
	# waiting for a 60 Hz screen would turn 40 into 30
	var hz := roundi(DisplayServer.screen_get_refresh_rate())
	var even := Cfg.fps_max == 0 or Cfg.fps_max >= hz or hz % Cfg.fps_max == 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if Cfg.vsync and even else DisplayServer.VSYNC_DISABLED)

## Marks a node as something the slider changes, and sets it for the level we have.
static func mark(n: Node, what: String) -> void:
	n.set_meta("gfx", what)
	n.add_to_group("gfx")
	fit(n)

static func many(count: int) -> int:
	return maxi(1, int(count * BITS[get_("bits")]))

static func fit(n: Node) -> void:
	match str(n.get_meta("gfx")):
		"sun":
			var s: DirectionalLight3D = n
			var q := get_("shadow")
			s.shadow_enabled = q > 0
			s.directional_shadow_max_distance = [10, 50, 80, 120, 170][q]
			s.directional_shadow_mode = [DirectionalLight3D.SHADOW_ORTHOGONAL, DirectionalLight3D.SHADOW_ORTHOGONAL, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS][q]
			s.directional_shadow_split_1 = 0.2 if q < 4 else 0.08
		"env":
			var e: Environment = (n as WorldEnvironment).environment
			var q := get_("effects")
			e.glow_enabled = q > 0
			e.ssao_enabled = q > 1
			e.ssr_enabled = q > 2
			e.ssil_enabled = q > 3
			e.volumetric_fog_enabled = q > 3
		"grass":
			var m: MultiMeshInstance3D = n
			m.multimesh.visible_instance_count = ceili(m.multimesh.instance_count * PLANTS[get_("plants")])
			m.visibility_range_end = [45, 60, 75, 95, 125][get_("plants")]
		"near": (n as GeometryInstance3D).visibility_range_end = [40, 60, 90, 130, 180][get_("plants")]
		"far": (n as GeometryInstance3D).visibility_range_begin = [40, 60, 90, 130, 180][get_("plants")]
		"extra": n.visible = get_("plants") > 1
		"light": n.visible = get_("effects") > 0
		"air":
			var p: GPUParticles3D = n
			p.amount_ratio = BITS[get_("bits")]
