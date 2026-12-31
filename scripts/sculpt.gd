class_name Sculpt
extends RefCounted
## Builds meshes out of simple moves: hulls through cross-sections, pipes along a path, turned shapes, blobs.
var tools := {}          # material -> SurfaceTool
var color := Color.WHITE

func at(m: Material) -> SurfaceTool:
	if not tools.has(m):
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		tools[m] = s
	return tools[m]

func done(tangents := false) -> ArrayMesh:
	var mesh: ArrayMesh = null
	for m in tools:
		var s: SurfaceTool = tools[m]
		s.index()
		s.generate_normals()
		if tangents: s.generate_tangents()
		mesh = s.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, m)
	return mesh

func tri(m: Material, a: Vector3, b: Vector3, c: Vector3, ca := color, cb := color, cc := color, smooth := 0) -> void:
	var s := at(m)
	s.set_smooth_group(smooth)
	s.set_color(ca)
	s.set_uv(Vector2(a.x, a.z))
	s.add_vertex(a)
	s.set_color(cb)
	s.set_uv(Vector2(b.x, b.z))
	s.add_vertex(b)
	s.set_color(cc)
	s.set_uv(Vector2(c.x, c.z))
	s.add_vertex(c)

func quad(m: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3, smooth := 0) -> void:
	tri(m, a, b, c, color, color, color, smooth)
	tri(m, a, c, d, color, color, color, smooth)

## Joins rings of points, first to last, and closes the ends. Points go clockwise seen from the front of the first ring.
func skin(m: Material, rings: Array, caps := true, smooth := 0) -> void:
	var n: int = rings[0].size()
	for i in rings.size() - 1:
		for k in n:
			var j := (k + 1) % n
			quad(m, rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k], smooth)
	if caps:
		for e in [0, -1]:
			var mid := Vector3.ZERO
			for p in rings[e]: mid += p
			mid /= n
			for k in n:
				if e == 0: tri(m, mid, rings[e][(k + 1) % n], rings[e][k], color, color, color, -1)
				else: tri(m, mid, rings[e][k], rings[e][(k + 1) % n], color, color, color, -1)

## A hull along z. Sections, from the front: [z, half width, bottom, top, how square 0-1, x].
func hull(m: Material, sections: Array, n := 20) -> void:
	var rings := []
	for s in sections:
		var e := 2.0 / lerpf(2.0, 9.0, s[4])
		var ring := PackedVector3Array()
		for k in n:
			var a := TAU * (k + 0.5) / n
			ring.append(Vector3((s[5] if s.size() > 5 else 0.0) + s[1] * signf(cos(a)) * pow(absf(cos(a)), e), lerpf(s[2], s[3], 0.5 + 0.5 * signf(sin(a)) * pow(absf(sin(a)), e)), s[0]))
		rings.append(ring)
	skin(m, rings)

## A pipe through points; r is one radius or one for each point.
func pipe(m: Material, path: Array, r: Variant, n := 7) -> void:
	var rings := []
	var side := Vector3.ZERO
	for i in path.size():
		var d: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		if side == Vector3.ZERO: side = d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
		else: side = (side - d * side.dot(d)).normalized()
		var up := side.cross(d)
		var rad: float = r[i] if r is Array else r
		var ring := PackedVector3Array()
		for k in n:
			var a := -TAU * k / n
			ring.append(path[i] + (side * cos(a) + up * sin(a)) * rad)
		rings.append(ring)
	skin(m, rings)

## Turned around an axis: profile is [along, radius].
func lathe(m: Material, profile: Array, xf := Transform3D.IDENTITY, n := 20, smooth := 0) -> void:
	var rings := []
	for p in profile:
		var ring := PackedVector3Array()
		for k in n:
			var a := TAU * k / n
			ring.append(xf * Vector3(cos(a) * p[1], p[0], sin(a) * p[1]))
		rings.append(ring)
	skin(m, rings, true, smooth)

func box(m: Material, xf: Transform3D, h: Vector3) -> void:
	var p := []
	for i in 8: p.append(xf * Vector3(h.x * (1 if i & 1 else -1), h.y * (1 if i & 2 else -1), h.z * (1 if i & 4 else -1)))
	for f in [[0, 1, 3, 2], [5, 4, 6, 7], [4, 0, 2, 6], [1, 5, 7, 3], [2, 3, 7, 6], [4, 5, 1, 0]]: quad(m, p[f[3]], p[f[2]], p[f[1]], p[f[0]], -1)

## A round lump, squeezed by `h`, with `rough` bumps.
func blob(m: Material, mid: Vector3, h: Vector3, rough := 0.0, seed_ := 0, n := 12, flat := false, low := Color(0, 0, 0, 0)) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = seed_
	noise.frequency = 0.9
	var rings := []
	var half := maxi(3, n / 2)
	for i in half + 1:
		var b := PI * i / half
		var ring := PackedVector3Array()
		for k in n:
			var a := TAU * k / n
			var d := Vector3(sin(b) * cos(a), -cos(b), sin(b) * sin(a))
			ring.append(mid + d * h * (1 + rough * noise.get_noise_3dv(d * 1.6)))
		rings.append(ring)
	var keep := color
	for i in half:
		for k in n:
			var j := (k + 1) % n
			var q := [rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k]]
			var c := q.map(func(p): return keep if low.a == 0 else low.lerp(keep, clampf((p.y - mid.y + h.y) / (2 * h.y), 0, 1)))
			if i > 0: tri(m, q[0], q[1], q[2], c[0], c[1], c[2], -1 if flat else 0)
			if i < half - 1: tri(m, q[0], q[2], q[3], c[0], c[2], c[3], -1 if flat else 0)
