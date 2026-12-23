class_name Sector
extends Node3D
## Settore M6R-A: dati di quota, mesh del terreno con LOD, collisioni, pareti e rocce.
## Dati di gioco (near.bin), grafica (mesh, shader) e collisioni sono separati.

const DIR := "res://assets/m6r/"
const NEAR := 512.0
const FAR := 6144.0
const N := 1025

var h := PackedFloat32Array()
var hf := PackedFloat32Array()
var mats: Array[ShaderMaterial] = []
var sand: Array[ShaderMaterial] = []
var _cache := {}
var _rock := PackedByteArray()
var _near_sun: Texture2D
var _far_sun: Texture2D


func _ready() -> void:
	h = FileAccess.get_file_as_bytes(DIR + "sector/near.bin").to_float32_array()
	hf = FileAccess.get_file_as_bytes(DIR + "sector/far.bin").to_float32_array()
	_near_sun = load(DIR + "sector/near_sun.png")
	_far_sun = load(DIR + "sector/far_sun.png")
	_terrain()
	_collision()
	_walls()
	_rocks()


func height(x: float, z: float) -> float:
	var fx := clampf((x + 256.0) * 2.0, 0.0, 1023.99)
	var fz := clampf((z + 256.0) * 2.0, 0.0, 1023.99)
	var i := int(fx)
	var j := int(fz)
	fx -= i
	fz -= j
	var k := j * N + i
	return lerpf(lerpf(h[k], h[k + 1], fx), lerpf(h[k + N], h[k + N + 1], fx), fz)


func normal(x: float, z: float, e := 1.0) -> Vector3:
	return Vector3(height(x - e, z) - height(x + e, z), 2.0 * e, height(x, z - e) - height(x, z + e)).normalized()


## Metri dalla roccia che ripara dal verme; zero sopra di essa.
func rock_dist(x: float, z: float) -> float:
	if _rock.is_empty():
		_rock = FileAccess.get_file_as_bytes(DIR + "sector/rock.bin")
	var fx := clampf((x + 256.0) / 4.0 - 0.5, 0.0, 126.99)
	var fz := clampf((z + 256.0) / 4.0 - 0.5, 0.0, 126.99)
	var i := int(fx)
	var j := int(fz)
	fx -= i
	fz -= j
	var k := j * 128 + i
	return lerpf(lerpf(_rock[k], _rock[k + 1], fx), lerpf(_rock[k + 128], _rock[k + 129], fx), fz)


func at(x: float, z: float, up := 0.0) -> Vector3:
	return Vector3(x, height(x, z) + up, z)


func set_param(k: String, v: Variant) -> void:
	for m in mats:
		m.set_shader_parameter(k, v)


func _tex(p: String) -> Texture2D:
	return load(DIR + p)


func _sand_mat(tag: String, ext: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(DIR + "shaders/sand.gdshader")
	m.set_shader_parameter("nor_map", _tex("sector/%s_nor.png" % tag))
	m.set_shader_parameter("mask_map", _tex("sector/%s_mask.png" % tag))
	m.set_shader_parameter("ripples", _tex("sector/ripples.png"))
	m.set_shader_parameter("grain_nor", _tex("mat/dense_sand_nor.jpg"))
	m.set_shader_parameter("grain_diff", _tex("mat/dense_sand_diff.jpg"))
	m.set_shader_parameter("gravel_diff", _tex("mat/gravelly_sand_diff.jpg"))
	m.set_shader_parameter("rock_diff", _tex("mat/cliff_side_diff.jpg"))
	m.set_shader_parameter("rock_nor", _tex("mat/cliff_side_nor.jpg"))
	m.set_shader_parameter("near_sun", _near_sun)
	m.set_shader_parameter("far_sun", _far_sun)
	m.set_shader_parameter("extent", ext)
	mats.append(m)
	sand.append(m)
	return m


func _terrain() -> void:
	var mn := _sand_mat("near", NEAR)
	var mf := _sand_mat("far", FAR)
	for cz in 8:
		for cx in 8:
			_chunk(h, 2, cx * 128, cz * 128, 1.0, 256.0, 0.5, mn, false)
			_chunk(hf, 2, cx * 128, cz * 128, 12.0, 3072.0, 6.0, mf, true)


## Blocco 64x64 celle con gonne e tre livelli di dettaglio scelti dal motore.
func _chunk(src: PackedFloat32Array, step: int, i0: int, j0: int, cell: float, half: float, unit: float, mat: Material, ring: bool) -> void:
	var c := 65
	var v := PackedVector3Array()
	var o := Vector3((i0 + 64) * unit - half, 0, (j0 + 64) * unit - half)
	v.resize(c * c + c * 4)
	for j in c:
		for i in c:
			v[j * c + i] = Vector3(i * cell - 32.0 * cell, src[(j0 + j * step) * N + i0 + i * step], j * cell - 32.0 * cell)
	var drop := Vector3(0, 2.0 * cell, 0)
	for i in c:
		v[c * c + i] = v[i] - drop
		v[c * c + c + i] = v[(c - 1) * c + i] - drop
		v[c * c + 2 * c + i] = v[i * c] - drop
		v[c * c + 3 * c + i] = v[i * c + c - 1] - drop
	var lods := {}
	var base := PackedInt32Array()
	for l in 4:
		var s := 1 << l
		var id := PackedInt32Array()
		for j in range(0, 64, s):
			for i in range(0, 64, s):
				if ring:
					# Il settore vicino copre il centro.
					var x0 := o.x + (i - 32) * cell
					var z0 := o.z + (j - 32) * cell
					if x0 >= -253.0 and z0 >= -253.0 and x0 + s * cell <= 253.0 and z0 + s * cell <= 253.0:
						continue
				var a := j * c + i
				var b := a + s
				var d := a + s * c
				var e := d + s
				id.append_array([a, b, d, b, e, d])
		for i in range(0, 64, s):
			var t := c * c
			# Nessuna gonna lontana dentro il settore vicino: spunterebbe dalla sabbia.
			var along := maxf(absf(o.x + (i - 32) * cell), absf(o.x + (i + s - 32) * cell)) <= 260.0
			var alongz := maxf(absf(o.z + (i - 32) * cell), absf(o.z + (i + s - 32) * cell)) <= 260.0
			var hide_x := ring and along
			var hide_z := ring and alongz
			if not (hide_x and absf(o.z - 32.0 * cell) < 260.0):
				id.append_array([i, t + i, i + s, i + s, t + i, t + i + s])
			var q := (c - 1) * c
			if not (hide_x and absf(o.z + 32.0 * cell) < 260.0):
				id.append_array([q + i, q + i + s, t + c + i, q + i + s, t + c + i + s, t + c + i])
			if not (hide_z and absf(o.x - 32.0 * cell) < 260.0):
				id.append_array([i * c, (i + s) * c, t + 2 * c + i, (i + s) * c, t + 2 * c + i + s, t + 2 * c + i])
			var r := i * c + c - 1
			if not (hide_z and absf(o.x + 32.0 * cell) < 260.0):
				id.append_array([r, t + 3 * c + i, r + s * c, r + s * c, t + 3 * c + i, t + 3 * c + i + s])
		if l == 0:
			base = id
		elif not (ring and absf(o.x) < 400.0 and absf(o.z) < 400.0):
			lods[[0.0, 0.10, 0.35, 1.0][l] * cell] = id
	if base.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	var nr := PackedVector3Array()
	nr.resize(v.size())
	nr.fill(Vector3.UP)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nr
	arr[Mesh.ARRAY_INDEX] = base
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], lods)
	m.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.position = o
	mi.extra_cull_margin = 8.0
	# Le ombre lontane sono precalcolate: solo il settore vicino proietta.
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if ring else GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	add_child(mi)


func _collision() -> void:
	var s := HeightMapShape3D.new()
	var d := PackedFloat32Array()
	d.resize(513 * 513)
	for j in 513:
		for i in 513:
			d[j * 513 + i] = h[j * 2 * N + i * 2]
	s.map_width = 513
	s.map_depth = 513
	s.map_data = d
	_body(s, Transform3D.IDENTITY)


func _body(s: Shape3D, t: Transform3D) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	b.collision_mask = 0
	var c := CollisionShape3D.new()
	c.shape = s
	b.add_child(c)
	b.transform = t
	add_child(b)


func _rock_mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(DIR + "shaders/rock.gdshader")
	m.set_shader_parameter("near_sun", _near_sun)
	m.set_shader_parameter("far_sun", _far_sun)
	mats.append(m)
	return m


func _walls() -> void:
	var m := _rock_mat()
	m.set_shader_parameter("wall", true)
	m.set_shader_parameter("avg", 0.112)
	m.set_shader_parameter("diff", _tex("mat/cliff_side_diff.jpg"))
	m.set_shader_parameter("nor", _tex("mat/cliff_side_nor.jpg"))
	m.set_shader_parameter("diff2", _tex("mat/rock_face_03_diff.jpg"))
	m.set_shader_parameter("nor2", _tex("mat/rock_face_03_nor.jpg"))
	m.set_shader_parameter("nor_k", 1.3)
	var s: Node = (load(DIR + "rocks/walls.glb") as PackedScene).instantiate()
	add_child(s)
	for n: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
		n.material_override = m
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		_body(n.mesh.create_trimesh_shape(), n.global_transform)


## Restituisce [mesh, materiale, forma di collisione] di una scansione.
func rock(id: String) -> Array:
	if not _cache.has(id):
		var s: Node = (load(DIR + "rocks/%s.glb" % id) as PackedScene).instantiate()
		var mi: MeshInstance3D = s.find_children("*", "MeshInstance3D", true, false)[0]
		var m := _rock_mat()
		var avg: float = {"namaqualand_boulder_05": 0.275, "mountainside": 0.107}.get(id, 0.10)
		m.set_shader_parameter("avg", avg)
		m.set_shader_parameter("diff", _tex("rocks/%s_diff.jpg" % id))
		m.set_shader_parameter("nor", _tex("rocks/%s_nor_gl.jpg" % id))
		m.set_shader_parameter("arm", _tex("rocks/%s_arm.jpg" % id))
		_cache[id] = [mi.mesh, m, mi.mesh.create_trimesh_shape()]
		s.free()
	return _cache[id]


func place_rock(id: String, t: Transform3D, solid := true) -> void:
	var r := rock(id)
	var mi := MeshInstance3D.new()
	mi.mesh = r[0]
	mi.material_override = r[1]
	mi.transform = t
	add_child(mi)
	if solid:
		var b := StaticBody3D.new()
		b.collision_layer = 1
		b.collision_mask = 0
		var c := CollisionShape3D.new()
		# Scala uniforme applicata alla forma: il corpo resta non scalato.
		var sc := t.basis.get_scale().x
		var sh := ConcavePolygonShape3D.new()
		var f: PackedVector3Array = (r[2] as ConcavePolygonShape3D).get_faces()
		for i in f.size():
			f[i] *= sc
		sh.set_faces(f)
		c.shape = sh
		b.add_child(c)
		b.transform = Transform3D(t.basis.orthonormalized(), t.origin)
		add_child(b)


func _rocks() -> void:
	if not FileAccess.file_exists(DIR + "sector/rocks.json"):
		return
	for r: Array in JSON.parse_string(FileAccess.get_file_as_string(DIR + "sector/rocks.json")):
		var b := Basis.from_euler(Vector3(r[5], r[4], r[6])).scaled(Vector3.ONE * float(r[7]))
		place_rock(r[0], Transform3D(b, Vector3(r[1], r[2], r[3])), float(r[7]) > 0.7)