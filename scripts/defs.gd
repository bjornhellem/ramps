class_name Defs
extends RefCounted
## Every number about cars, abilities, items, modes and upgrades, in one place.
const TITLE := "Ramps"
const VERSION := "0.2.0"
const PROTOCOL := 3
const MAX_CARS := 8
const G := 16.0
const MODES := ["Climb", "Trick show", "Last goat"]
const MODE_KEYS := ["climb", "tricks", "last"]
const MODE_TEXT := [
	"Get to the summit your own way. Points for every platform, camp, long jump and trick. Most points wins, not first to the top.",
	"Three minutes. Only jumps, flips and rings count. Use the whole mountain as your playground.",
	"Every 40 seconds the goat furthest down is out. Be the last one on the mountain."]
const SKILLS := ["Kid", "Goat", "Ram", "Mountain king"]
const AIR_SHOW := 180.0
const KNOCK := 40.0
const PLACE_POINTS := [1000, 800, 650, 500, 400, 300, 200, 100]   # for reaching the summit
const STEP_POINTS := 40
const CAMP_POINTS := 250
const CLIMB_TIMES := [6, 9, 12, 20]      # minutes

# accel, top: m/s. grip: how fast sideways sliding dies. hop: m/s upwards. body: half its size.
const CARS := [
	{name="Billy", tag="All-rounder", accel=17.0, top=39.0, grip=7.5, turn=2.0, hop=9.0, boost=20.0, air=1.0, mass=1.0, body=Vector3(0.95, 0.42, 1.75), wheel=0.46, travel=0.55, color=Color(0.93, 0.33, 0.07),
		good="Good at everything, jumps twice", bad="Best at nothing",
		a1="Second wind", a1t="More lift while in the air", a1c=4.0, a2="Headbutt", a2t="Charge ahead and knock rivals away", a2c=8.0},
	{name="Thumper", tag="Heavy", accel=15.5, top=38.0, grip=7.4, turn=1.9, hop=9.0, boost=21.0, air=0.95, mass=2.2, body=Vector3(1.1, 0.55, 1.9), wheel=0.72, travel=0.75, color=Color(0.16, 0.42, 0.75),
		good="Shoves everybody, shrugs off hits", bad="Slow to get going, slow to flip",
		a1="Belly slam", a1t="Drop like a stone; the shock wave tosses everyone near", a1c=7.0, a2="Rock toss", a2t="Throw a boulder at the car ahead", a2c=9.0},
	{name="Dragonfly", tag="Glider", accel=17.5, top=38.0, grip=7.0, turn=2.1, hop=9.0, boost=19.0, air=1.3, mass=0.65, body=Vector3(0.85, 0.36, 1.75), wheel=0.42, travel=0.5, color=Color(0.1, 0.68, 0.6),
		good="Flies for ages, quick flips", bad="So light that any hit sends it off",
		a1="Wings", a1t="Glide on the wind for three seconds", a1c=9.0, a2="Downwash", a2t="A blast of air shoves all rivals away", a2c=9.0},
	{name="Hornet", tag="Fighter", accel=16.5, top=39.5, grip=7.5, turn=2.0, hop=8.4, boost=20.0, air=0.95, mass=0.95, body=Vector3(0.95, 0.4, 1.85), wheel=0.44, travel=0.48, color=Color(0.98, 0.76, 0.08),
		good="Always has a rocket ready", bad="No help for its own jumps",
		a1="Sting rocket", a1t="A rocket that follows the car ahead", a1c=7.0, a2="Drop mine", a2t="Leaves a mine behind the car", a2c=8.0},
	{name="Hopper", tag="Leaper", accel=16.5, top=37.5, grip=6.6, turn=2.05, hop=11.0, boost=18.5, air=1.1, mass=0.8, body=Vector3(0.85, 0.4, 1.7), wheel=0.5, travel=0.9, color=Color(0.4, 0.72, 0.13),
		good="The highest jumps of all", bad="Tall and slippery in the bends",
		a1="Mega leap", a1t="Legs at full stretch: straight up and far", a1c=7.0, a2="Grapple", a2t="Hook the car ahead and swing past it", a2c=9.0},
	{name="Badger", tag="Racer", accel=18.5, top=42.0, grip=9.0, turn=2.15, hop=8.6, boost=23.0, air=1.15, mass=1.1, body=Vector3(1.0, 0.36, 1.9), wheel=0.42, travel=0.4, color=Color(0.76, 0.1, 0.16),
		good="Fastest, sticks to the road, burning jumps pay more", bad="Short springs, lower hops",
		a1="Afterburner", a1t="All thrusters at once, and the jump counts half as much again", a1c=8.0, a2="Mud spray", a2t="Mud behind the car makes rivals slide", a2c=8.0}]

const ITEMS := ["", "Rocket", "Triple mines", "Shield", "Mega spring", "Full tank"]

# What the garage sells. Every level makes the car this much better, up to MAX_UP levels.
const MAX_UP := 5
const UPS := [
	{name="Engine", text="Faster off the line and a higher top speed"},
	{name="Tyres", text="More grip in bends, on ice and in the grass"},
	{name="Springs", text="Higher hops, softer landings"},
	{name="Thrusters", text="Stronger thrust and a bigger tank"},
	{name="Gyro", text="Quicker flips, and abilities are ready sooner"}]
const PRICES := [400, 800, 1400, 2200, 3200]
const PAY := [900, 600, 450, 350, 300, 250, 200, 150]

const PAINTS := [Color(0, 0, 0, 0), Color(0.93, 0.33, 0.07), Color(0.16, 0.42, 0.75), Color(0.1, 0.68, 0.6), Color(0.98, 0.76, 0.08), Color(0.4, 0.72, 0.13), Color(0.76, 0.1, 0.16), Color(0.5, 0.24, 0.72), Color(0.92, 0.9, 0.84), Color(0.08, 0.09, 0.11), Color(0.95, 0.42, 0.62)]

## The car with its upgrades. Everything is limited here, as levels may come from another computer.
static func stats(kind: int, ups: Array) -> Dictionary:
	var d: Dictionary = CARS[clampi(kind, 0, CARS.size() - 1)].duplicate()
	var u := levels(ups)
	d.accel *= 1 + 0.035 * u[0]
	d.top *= 1 + 0.014 * u[0]
	d.grip *= 1 + 0.06 * u[1]
	d.turn *= 1 + 0.015 * u[1]
	d.hop *= 1 + 0.03 * u[2]
	d.boost *= 1 + 0.04 * u[3]
	d.tank = 100.0 + 12.0 * u[3]
	d.air *= 1 + 0.06 * u[4]
	d.cool = 1.0 - 0.05 * u[4]
	return d

static func levels(ups: Variant) -> Array:
	var out := []
	for i in UPS.size():
		var v: Variant = ups[i] if ups is Array and i < ups.size() else 0
		out.append(clampi(int(v), 0, MAX_UP) if v is int or v is float else 0)
	return out

const NAMES := ["Gruff", "Nanny Kay", "Old Beard", "Cliffhanger", "Ramona", "Butter", "Sir Bleats", "Pebbles", "Hoofdini", "Tinkle", "Vertigoat", "Mossy"]
