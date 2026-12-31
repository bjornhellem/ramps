class_name Controls
extends RefCounted
## Turns keyboard, mouse and controller into one command per tick. Quick taps are remembered for a moment, so
## pressing slightly too early still works.
const KEEP := {Car.HOP: 0.14, Car.A1: 0.3, Car.A2: 0.3, Car.ITEM: 0.2, Car.RESET: 0.05}
const KEYS := {KEY_SPACE: Car.HOP, KEY_Q: Car.A1, KEY_E: Car.A2, KEY_F: Car.ITEM, KEY_R: Car.RESET}
const BUTTONS := {JOY_BUTTON_A: Car.HOP, JOY_BUTTON_X: Car.A1, JOY_BUTTON_Y: Car.A2, JOY_BUTTON_RIGHT_SHOULDER: Car.ITEM, JOY_BUTTON_BACK: Car.RESET}
# bit -> [keyboard, controller], for the screen
const SHOWN := {Car.HOP: ["Space", "A"], Car.BOOST: ["Shift", "B"], Car.DRIFT: ["C / RMB", "LB"], Car.A1: ["Q", "X"], Car.A2: ["E", "Y"], Car.ITEM: ["F / LMB", "RB"], Car.RESET: ["R", "Back"]}
var early := {}
var held := {}
var axes := {}
var joy := {}
var steer := 0.0
var look := Vector2.ZERO          # turning the camera around the car
var look_t := 0.0
var last := 0
var tired := false                # W was held for driving when the wheels left the ground: it does not mean dive
static var flying := false        # this map has no hop, Space is thrust

static func shown(bit: int) -> String:
	if flying and bit == Car.BOOST: return "A" if Cfg.pad else "Space"
	return SHOWN[bit][1 if Cfg.pad else 0]

func clear() -> void:
	early.clear()
	held.clear()
	axes.clear()
	joy.clear()
	steer = 0

func event(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			look.x = clampf(look.x - e.relative.x * 0.003 * Cfg.sens, -PI, PI)
			look.y = clampf(look.y + e.relative.y * 0.002 * Cfg.sens, -0.35, 0.9)
			look_t = 1.0
	elif e is InputEventKey:
		if e.echo: return
		Cfg.pad = false
		held[e.physical_keycode] = e.pressed
		if e.pressed and KEYS.has(e.physical_keycode): early[KEYS[e.physical_keycode]] = KEEP[KEYS[e.physical_keycode]]
	elif e is InputEventMouseButton:
		Cfg.pad = false
		held["m%d" % e.button_index] = e.pressed
		if e.pressed and e.button_index == MOUSE_BUTTON_LEFT: early[Car.ITEM] = KEEP[Car.ITEM]
	elif e is InputEventJoypadButton:
		Cfg.pad = true
		joy[e.button_index] = e.pressed
		if e.pressed and BUTTONS.has(e.button_index): early[BUTTONS[e.button_index]] = KEEP[BUTTONS[e.button_index]]
	elif e is InputEventJoypadMotion:
		axes[e.axis] = e.axis_value
		if absf(e.axis_value) > 0.4: Cfg.pad = true

func down(keys: Array) -> bool:
	return keys.any(func(k): return held.get(k, false))

func turn(dt: float) -> void:
	var v := Vector2(axes.get(JOY_AXIS_RIGHT_X, 0.0), axes.get(JOY_AXIS_RIGHT_Y, 0.0))
	if v.length() > 0.2:
		look.x = clampf(look.x - v.x * 3.0 * Cfg.stick * dt, -PI, PI)
		look.y = clampf(look.y + v.y * 1.5 * Cfg.stick * dt, -0.35, 0.9)
		look_t = 0.5
	look_t -= dt
	if look_t <= 0: look = look.lerp(Vector2.ZERO, 1 - exp(-4 * dt))

func command(c: Car, dt: float) -> Array:
	var bits := 0
	var want := 0.0
	if down([KEY_A, KEY_LEFT]): want -= 1
	if down([KEY_D, KEY_RIGHT]): want += 1
	var x: float = axes.get(JOY_AXIS_LEFT_X, 0.0)
	if absf(x) > 0.12: want = signf(x) * pow((absf(x) - 0.12) / 0.88, 1.4)
	steer = want
	var gas := 0.0
	if down([KEY_W, KEY_UP]): gas += 1
	if down([KEY_S, KEY_DOWN]): gas -= 1
	gas += maxf(0, axes.get(JOY_AXIS_TRIGGER_RIGHT, 0.0)) - maxf(0, axes.get(JOY_AXIS_TRIGGER_LEFT, 0.0))
	if down([KEY_SHIFT]) or joy.get(JOY_BUTTON_B, false): bits |= Car.BOOST
	flying = c != null and c.track.def.has("flight")
	if flying:
		var y: float = axes.get(JOY_AXIS_LEFT_Y, 0.0)
		if c.grounded == 0:
			if Cfg.pad: gas = -y if absf(y) > 0.2 else 0.0        # the stick tilts, the triggers rest
			elif gas <= 0: tired = false
			elif tired: gas = 0
		else:
			tired = gas > 0
			if Cfg.pad and y > 0.3 and (bits & Car.BOOST or joy.get(JOY_BUTTON_A, false)): gas = -y
	var trick: bool = down([KEY_C, KEY_CTRL, "m2"]) or joy.get(JOY_BUTTON_LEFT_SHOULDER, false)
	if trick:
		bits |= Car.DRIFT
		# in the air the left stick turns the car over
		var y: float = axes.get(JOY_AXIS_LEFT_Y, 0.0)
		if c and c.grounded == 0 and absf(y) > 0.2: gas = -y
	if down([KEY_SPACE]) or joy.get(JOY_BUTTON_A, false): bits |= Car.HOP
	if flying:
		if bits & Car.HOP: bits = bits & ~Car.HOP | Car.BOOST
		early.erase(Car.HOP)
	for b in early.keys():
		# a button counts when it goes down, so an early press is let go for a tick and pressed again when it can work
		var ready_ := true
		if c:
			match b:
				Car.HOP: ready_ = c.grounded >= 2 or c.coyote > 0
				Car.A1: ready_ = c.cd1 <= 0
				Car.A2: ready_ = c.cd2 <= 0
		if ready_ and not last & b:
			bits |= b
			early.erase(b)
			continue
		if b == Car.HOP: bits &= ~b
		early[b] -= dt
		if early[b] <= 0: early.erase(b)
	last = bits
	return [bits, clampf(steer, -1, 1), clampf(gas, -1, 1)]
