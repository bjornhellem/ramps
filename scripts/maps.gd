class_name Maps
extends RefCounted
## The maps: which obstacles the climb is made of, their dangers, and how it all looks.
## flight: no hop there; short bursts of thrust along the nose instead, see Car.soar().
## course: [obstacle, how many]. Between them there is always a safe camp to start again from. See track.gd.
const ALL := [
	{key="pinewhistle", flight=true, name="Pinewhistle Ridge", text="Pine forest, fallen logs and rock towers. A good first climb.", seed=11, liquid="water", tree="pine", grip=1.0, amp=26.0, base=8.0, rim=70.0,
		course=[["road", 4], ["steps", 4], ["wall", 1], ["jump", 1], ["stones", 4], ["downhill", 2], ["beam", 2], ["tables", 4], ["wall", 2], ["movers", 2], ["cliff", 1], ["road", 5], ["spiral", 8], ["lift", 1]],
		sun=[-38, 40, Color(1, 0.93, 0.8), 1.5], sky=[Color(0.2, 0.42, 0.72), Color(0.73, 0.83, 0.88)], fog=[Color(0.66, 0.77, 0.83), 0.0016],
		ground=[Color(0.17, 0.27, 0.07), Color(0.29, 0.34, 0.1), Color(0.35, 0.34, 0.32), Color(0.33, 0.23, 0.14)], snow=58.0, grass=1.0, blade=[Color(0.14, 0.26, 0.05), Color(0.42, 0.52, 0.16)]},
	{key="sunbreak", name="Sunbreak Canyon", text="Red towers over deep canyons. Mind the swinging boulders.", seed=23, liquid="water", tree="cactus", grip=0.95, amp=34.0, base=12.0, rim=60.0,
		course=[["wall", 1], ["jump", 1], ["tables", 4], ["swing", 2], ["cliff", 1], ["movers", 3], ["road", 5], ["wall", 2], ["stones", 5], ["downhill", 3], ["lift", 1], ["swing", 2], ["spiral", 8], ["jump", 1]],
		sun=[-46, -60, Color(1, 0.88, 0.7), 1.7], sky=[Color(0.17, 0.42, 0.74), Color(0.93, 0.8, 0.64)], fog=[Color(0.88, 0.72, 0.56), 0.0014],
		ground=[Color(0.55, 0.3, 0.15), Color(0.66, 0.42, 0.22), Color(0.52, 0.22, 0.11), Color(0.68, 0.46, 0.28)], snow=999.0, grass=0.16, blade=[Color(0.42, 0.35, 0.14), Color(0.74, 0.64, 0.33)], strata=1.0},
	{key="frostfang", name="Frostfang Pass", text="Snow and blue ice. Brakes are only a suggestion.", seed=37, liquid="ice", tree="snowpine", grip=0.72, amp=42.0, base=10.0, rim=90.0,
		course=[["downhill", 2], ["steps", 4], ["road", 4], ["beam", 2], ["jump", 1], ["wall", 2], ["blink", 3], ["cliff", 1], ["slope", 3], ["stones", 5], ["downhill", 3], ["swing", 2], ["lift", 1], ["wall", 3]], ice=[3, 9, 11],
		sun=[-24, 130, Color(1, 0.86, 0.74), 1.35], sky=[Color(0.24, 0.4, 0.68), Color(0.86, 0.8, 0.82)], fog=[Color(0.76, 0.79, 0.88), 0.0022],
		ground=[Color(0.8, 0.85, 0.92), Color(0.7, 0.77, 0.87), Color(0.25, 0.28, 0.34), Color(0.6, 0.66, 0.76)], snow=0.0, grass=0.0, blade=[Color.WHITE, Color.WHITE], air="snow"},
	{key="emberfell", name="Emberfell", text="A volcano with a temper. Red rings on the ground mean: be somewhere else.", seed=41, liquid="lava", tree="dead", grip=0.95, amp=36.0, base=9.0, rim=80.0,
		course=[["steps", 4], ["road", 4], ["geyser", 1], ["stones", 4], ["jump", 1], ["blink", 4], ["downhill", 2], ["wall", 2], ["tables", 5], ["movers", 3], ["cliff", 1], ["geyser", 2], ["blink", 4], ["spiral", 9]], bombs=true,
		sun=[-36, -20, Color(1, 0.74, 0.55), 2.3], sky=[Color(0.24, 0.17, 0.22), Color(0.86, 0.5, 0.32)], fog=[Color(0.52, 0.32, 0.26), 0.0022],
		ground=[Color(0.24, 0.2, 0.2), Color(0.33, 0.28, 0.26), Color(0.2, 0.18, 0.19), Color(0.52, 0.42, 0.36)], snow=999.0, grass=0.0, blade=[Color.BLACK, Color.BLACK], air="ash"},
	{key="galefjord", name="Gale Fjord", text="Green pillars over a cold sea. Wait for the wind to rest before you jump.", seed=53, liquid="water", tree="birch", grip=0.95, amp=24.0, base=-6.0, rim=0.0,
		course=[["road", 4], ["beam", 2], ["geyser", 1], ["cliff", 1], ["steps", 5], ["movers", 3], ["tables", 5], ["beam", 3], ["wall", 2], ["downhill", 3], ["lift", 1], ["stones", 5], ["geyser", 2], ["jump", 1]], windy=true,
		sun=[-28, 70, Color(1, 0.9, 0.76), 1.4], sky=[Color(0.22, 0.4, 0.62), Color(0.78, 0.83, 0.85)], fog=[Color(0.7, 0.78, 0.82), 0.002],
		ground=[Color(0.18, 0.31, 0.09), Color(0.3, 0.38, 0.13), Color(0.3, 0.31, 0.33), Color(0.31, 0.25, 0.19)], snow=70.0, grass=1.0, blade=[Color(0.14, 0.29, 0.07), Color(0.5, 0.58, 0.24)]},
	{key="toadstool", name="Toadstool Deep", text="Mushrooms as big as houses. Land on a red one and it throws you into the sky.", seed=67, liquid="glow", tree="mushroom", grip=1.0, amp=28.0, base=8.0, rim=75.0,
		course=[["bounce", 1], ["road", 4], ["stones", 4], ["blink", 3], ["cliff", 1], ["bounce", 2], ["tables", 5], ["spiral", 8], ["swing", 2], ["downhill", 3], ["movers", 3], ["wall", 2], ["bounce", 3], ["jump", 1]],
		sun=[-50, 30, Color(0.72, 0.84, 1), 2.0], sky=[Color(0.14, 0.17, 0.38), Color(0.42, 0.62, 0.7)], fog=[Color(0.27, 0.43, 0.5), 0.0028],
		ground=[Color(0.12, 0.3, 0.22), Color(0.2, 0.4, 0.33), Color(0.32, 0.3, 0.42), Color(0.5, 0.4, 0.46)], snow=999.0, grass=0.8, blade=[Color(0.05, 0.19, 0.15), Color(0.25, 0.62, 0.48)], air="spores"},
	{key="paddock", flight=true, name="The Paddock", text="A quiet meadow for practice. Abilities are ready at once and nobody shoots.", seed=5, liquid="water", tree="birch", grip=1.0, amp=9.0, base=11.0, rim=45.0, hidden=true,
		course=[["road", 2], ["steps", 3], ["wall", 1], ["beam", 1], ["jump", 1], ["stones", 3], ["downhill", 1], ["movers", 2], ["blink", 2], ["bounce", 1], ["cliff", 1], ["geyser", 1], ["lift", 1], ["tables", 3]],
		sun=[-42, 20, Color(1, 0.94, 0.82), 1.5], sky=[Color(0.2, 0.45, 0.78), Color(0.78, 0.87, 0.92)], fog=[Color(0.72, 0.82, 0.87), 0.0014],
		ground=[Color(0.2, 0.33, 0.08), Color(0.35, 0.41, 0.13), Color(0.38, 0.36, 0.33), Color(0.38, 0.28, 0.17)], snow=999.0, grass=1.0, blade=[Color(0.17, 0.32, 0.06), Color(0.52, 0.6, 0.2)]}]
const PADDOCK := 6
const RACE := 6          # how many maps are for racing

static func find(s: String) -> int:
	if s.is_valid_int(): return int(s) if int(s) >= 0 and int(s) < ALL.size() else -1
	for i in ALL.size():
		if s.to_lower() == ALL[i].key: return i
	return -1
