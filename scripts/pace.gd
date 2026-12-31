class_name Pace
extends Node
## Keeps the frame rate steady: when frames keep arriving late, the 3D picture is drawn a little smaller. Text stays
## sharp. A window in the background draws slowly, so it does not slow down the one in front.
const STEPS := [1.0, 0.9, 0.8, 0.7, 0.6]
var step := 0
var clock := 0.0
var frames := 0
var late := 0
var calm := 0.0
var patience := 12.0
var away := false

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS

func set_step(i: int) -> void:
	step = i
	Gfx.less = STEPS[i]
	Gfx.resolution(get_viewport())

func _process(dt: float) -> void:
	var out := not DisplayServer.window_is_focused() and not Cfg.args.has("perf") and not Cfg.args.has("shots")
	if out != away:
		away = out
		if away: Engine.max_fps = 30 if Net.online else 12
		else: Gfx.pace()
	if away or not Cfg.steady:
		if step > 0 and not Cfg.steady: set_step(0)
		clock = 0
		frames = 0
		late = 0
		return
	var goal := 1.0 / (40 if Cfg.fps_max == 40 else 60)
	clock += dt
	frames += 1
	if dt > goal * 1.3: late += 1
	if clock < 1.2: return
	var share := maxf(float(late) / frames, 1.0 - frames * goal / clock)
	if share > 0.12 and step < STEPS.size() - 1:
		if calm > 0 and calm < 8: patience = minf(patience * 2, 120)      # going sharper was premature
		calm = 0
		set_step(step + 1)
	elif share < 0.03:
		calm += clock
		if step > 0 and calm > patience:
			calm = 0.01
			set_step(step - 1)
	clock = 0
	frames = 0
	late = 0
