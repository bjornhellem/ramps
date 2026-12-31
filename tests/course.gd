extends Node
## Nothing may stand in the way: no platform, or the rock below it, may touch one that is not its neighbour.
func _ready() -> void:
	var bad := 0
	for m in Maps.ALL.size():
		var t := Track.new(m)
		for i in t.plats.size():
			for j in range(i + 2, t.plats.size()):
				var p: Dictionary = t.plats[i]
				var q: Dictionary = t.plats[j]
				if touching(p, q, 1.0):
					bad += 1
					print("%s: %d (%s) and %d (%s) are in each other's way, %.0f m apart in height" % [t.def.key, i, t.stages[p.stage].name, j, t.stages[q.stage].name, q.pos.y - p.pos.y])
	print("course: %d places in the way" % bad)
	get_tree().quit(1 if bad else 0)

func touching(p: Dictionary, q: Dictionary, air: float) -> bool:
	for n in [p.b.x, p.b.z, q.b.x, q.b.z]:
		var a := Vector3(n.x, 0, n.z).normalized()
		var reach: float = absf(a.dot(p.b.x)) * p.hx + absf(a.dot(p.b.z)) * p.hz + absf(a.dot(q.b.x)) * q.hx + absf(a.dot(q.b.z)) * q.hz + air
		if absf(a.dot(p.pos - q.pos)) > reach: return false
	return true
