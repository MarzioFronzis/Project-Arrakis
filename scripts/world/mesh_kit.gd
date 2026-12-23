class_name MeshKit
extends RefCounted
## Costruttore di mesh a basso dettaglio, una superficie per materiale, colore nei vertici.


class Surf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()


var xf := Transform3D.IDENTITY
var _s := {}


func _surf(m: String) -> Surf:
	if not _s.has(m):
		_s[m] = Surf.new()
	return _s[m]


## Triangolo orientato verso `out`. Godot considera frontale il verso orario.
func tri(m: String, a: Vector3, b: Vector3, c: Vector3, out: Vector3, col: Color, normals: Array = []) -> void:
	a = xf * a
	b = xf * b
	c = xf * c
	var o := xf.basis * out
	var cr := (b - a).cross(c - a)
	if cr.length_squared() < 1e-12:
		return
	var s := _surf(m)
	var flip := cr.dot(o) > 0.0
	var fn := cr.normalized() * (1.0 if flip else -1.0)
	var na := fn
	var nb := fn
	var nc := fn
	if normals.size() == 3:
		na = (xf.basis * (normals[0] as Vector3)).normalized()
		nb = (xf.basis * (normals[1] as Vector3)).normalized()
		nc = (xf.basis * (normals[2] as Vector3)).normalized()
	if flip:
		s.v.append_array([a, c, b])
		s.n.append_array([na, nc, nb])
	else:
		s.v.append_array([a, b, c])
		s.n.append_array([na, nb, nc])
	for i in 3:
		s.c.append(col)


func quad(m: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, col: Color) -> void:
	tri(m, a, b, c, out, col)
	tri(m, a, c, d, out, col)


## Solido per sezioni: ogni anello ha lo stesso numero di punti.
func loft(m: String, rings: Array, col: Color, smooth := true, caps := true) -> void:
	var cen: Array[Vector3] = []
	for r: PackedVector3Array in rings:
		var s := Vector3.ZERO
		for p in r:
			s += p
		cen.append(s / r.size())
	var k: int = rings[0].size()
	for i in rings.size() - 1:
		var axis := cen[i + 1] - cen[i]
		for j in k:
			var a: Vector3 = rings[i][j]
			var b: Vector3 = rings[i][(j + 1) % k]
			var c: Vector3 = rings[i + 1][(j + 1) % k]
			var d: Vector3 = rings[i + 1][j]
			var mid := (a + b + c + d) * 0.25
			var out := mid - (cen[i] + cen[i + 1]) * 0.5
			if axis.length_squared() > 1e-6:
				out -= axis.normalized() * out.dot(axis.normalized()) * 0.6
			if smooth:
				var na := a - cen[i]
				var nb := b - cen[i]
				var nc := c - cen[i + 1]
				var nd := d - cen[i + 1]
				if na.length_squared() < 1e-8: na = -axis
				if nb.length_squared() < 1e-8: nb = -axis
				if nc.length_squared() < 1e-8: nc = axis
				if nd.length_squared() < 1e-8: nd = axis
				tri(m, a, b, c, out, col, [na, nb, nc])
				tri(m, a, c, d, out, col, [na, nc, nd])
			else:
				tri(m, a, b, c, out, col)
				tri(m, a, c, d, out, col)
	if caps:
		for e in 2:
			var idx := 0 if e == 0 else rings.size() - 1
			var o := cen[0] - cen[1] if e == 0 else cen[-1] - cen[-2]
			if o.length_squared() < 1e-8:
				o = Vector3.DOWN if e == 0 else Vector3.UP
			for j in k:
				tri(m, cen[idx], rings[idx][j], rings[idx][(j + 1) % k], o, col)


static func ring(c: Vector3, rx: float, rz: float, k := 10, rot := 0.0) -> PackedVector3Array:
	var r := PackedVector3Array()
	for i in k:
		var a := TAU * i / k + rot
		r.append(c + Vector3(cos(a) * rx, 0, sin(a) * rz))
	return r


## Colonna rastremata verticale: profilo come lista [y, rx, rz].
func column(m: String, base: Vector3, prof: Array, col: Color, k := 10, smooth := true) -> void:
	var rs := []
	for p: Array in prof:
		rs.append(ring(base + Vector3(0, p[0], 0), p[1], p[2], k))
	loft(m, rs, col, smooth)


func tube(m: String, a: Vector3, b: Vector3, ra: float, rb: float, col: Color, k := 8) -> void:
	var d := (b - a).normalized()
	var u := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
	var w := d.cross(u)
	var r1 := PackedVector3Array()
	var r2 := PackedVector3Array()
	for i in k:
		var t := TAU * i / k
		var o := u * cos(t) + w * sin(t)
		r1.append(a + o * ra)
		r2.append(b + o * rb)
	loft(m, [r1, r2], col)


## Parallelepipedo con sommita' scalata (muri in terra cruda, carrozzerie).
func box(m: String, c: Vector3, s: Vector3, col: Color, top := Vector2.ONE, rot := 0.0) -> void:
	var b := Basis(Vector3.UP, rot)
	var h := s * 0.5
	var r1 := PackedVector3Array()
	var r2 := PackedVector3Array()
	for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		r1.append(c + b * Vector3(q.x * h.x, -h.y, q.y * h.z))
		r2.append(c + b * Vector3(q.x * h.x * top.x, h.y, q.y * h.z * top.y))
	loft(m, [r1, r2], col, false)


## Roccia stratificata: gradoni, base larga, profilo irregolare.
func rock(m: String, c: Vector3, size: Vector3, sd: int, col: Color, k := 11, levels := 8) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	var ang := PackedFloat32Array()
	for i in k:
		ang.append(rng.randf_range(0.72, 1.12))
	var lean := Vector2(rng.randf_range(-0.22, 0.22), rng.randf_range(-0.22, 0.22))
	var rs := []
	var cut := 1.0
	for l in levels:
		var t := float(l) / (levels - 1)
		if l % 2 == 1:
			cut *= rng.randf_range(0.8, 0.96)
		var over := 1.05 if l % 2 == 0 and l > 0 else 1.0
		var rad := cut * over * (1.0 - 0.28 * t * t)
		var r := PackedVector3Array()
		for i in k:
			var a := TAU * i / k + 0.15 * sin(l * 1.7)
			var q := rad * ang[i] * rng.randf_range(0.94, 1.06)
			var y := t * size.y * (1.0 + 0.10 * sin(a * 2.0 + sd))
			if l == 0:
				y = -size.y * 0.25 - 1.0
			r.append(c + Vector3((cos(a) * q + lean.x * t) * size.x * 0.5, y, (sin(a) * q + lean.y * t) * size.z * 0.5))
		rs.append(r)
	for l in levels - 1:
		var shade := col.lightened(0.10) if l % 2 == 0 else col.darkened(0.14)
		loft(m, [rs[l], rs[l + 1]], shade, false, false)
	var topc := Vector3.ZERO
	for p: Vector3 in rs[-1]:
		topc += p / k
	for i in k:
		tri(m, topc + Vector3(0, size.y * 0.04, 0), rs[-1][i], rs[-1][(i + 1) % k], Vector3.UP, col.lightened(0.18))


func mesh() -> ArrayMesh:
	var am := ArrayMesh.new()
	for m: String in _s:
		var s: Surf = _s[m]
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = s.v
		a[Mesh.ARRAY_NORMAL] = s.n
		a[Mesh.ARRAY_COLOR] = s.c
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		am.surface_set_material(am.get_surface_count() - 1, Mats.get_mat(m))
	return am


func instance(shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh()
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Istanza con collisione trimesh statica (layer 1).
func solid() -> MeshInstance3D:
	var mi := instance()
	var faces := PackedVector3Array()
	for s: Surf in _s.values():
		faces.append_array(s.v)
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = sh
	var b := StaticBody3D.new()
	b.collision_mask = 0
	b.add_child(cs)
	mi.add_child(b)
	return mi
