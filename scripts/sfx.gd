extends Node
## Plays sounds, in the world or flat, the music, and rumbles the controller.
const LIMIT := 28
var bank := {}
var live := 0
var off := false
var missing := {}
var tune: AudioStreamPlayer
var tune_name := ""

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	off = Cfg.headless() or Cfg.args.has("shots")
	for b in ["Sound", "Music"]:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
	if off: return
	for f in ResourceLoader.list_directory("res://sounds"):
		if f.ends_with(".wav"): bank[f.get_basename()] = load("res://sounds/" + f)
	tune = AudioStreamPlayer.new()
	tune.bus = "Music"
	add_child(tune)
	volume()

func volume() -> void:
	for kv in [["Sound", Cfg.volume], ["Music", Cfg.music * 0.7]]:
		var i := AudioServer.get_bus_index(kv[0])
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(0.0001, kv[1])))
		AudioServer.set_bus_mute(i, kv[1] <= 0.0)

func music(n: String) -> void:
	if off or n == tune_name or not bank.has(n): return
	tune_name = n
	var s: AudioStreamWAV = bank[n]
	loop(s)
	tune.stream = s
	tune.play()

func loop(s: AudioStreamWAV) -> void:
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = int(s.get_length() * s.mix_rate)

## `at` is a place in the world, or null for sounds that belong to the player.
func play(n: String, at = null, db := 0.0, pitch := 1.0) -> void:
	if off or live >= LIMIT: return
	if not bank.has(n):
		if not missing.has(n): push_error("No sound called " + n)
		missing[n] = true
		return
	var p: Node
	if at == null: p = AudioStreamPlayer.new()
	else:
		p = AudioStreamPlayer3D.new()
		p.unit_size = 14
		p.max_distance = 160
		p.max_db = 3
	p.bus = "Sound"
	p.stream = bank[n]
	p.volume_db = db
	p.pitch_scale = pitch * randf_range(0.94, 1.06)
	add_child(p)
	if at != null: p.global_position = at
	live += 1
	p.finished.connect(func(): live -= 1; p.queue_free())
	p.play()

func rumble(weak: float, strong: float, time: float) -> void:
	if Cfg.rumble and Cfg.pad and not off:
		for d in Input.get_connected_joypads(): Input.start_joy_vibration(d, weak, strong, time)
