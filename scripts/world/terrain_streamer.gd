class_name TerrainStreamer
extends Node3D
## Streaming a chunk da 128 m: dati mesh nei worker, istanze sul main thread con budget per frame.

const SIZE := 128.0
const QUADS := [64, 32, 16]
const MAX_TASKS := 3
const COLLIDER_R := 118.0


class Chunk:
	var key: Vector2i
	var lod := -1
	var want := 0
	var busy := false
	var node: MeshInstance3D
	var pebbles: MultiMeshInstance3D
	var body: StaticBody3D
	var heights: PackedFloat32Array


class Job:
	var key: Vector2i
	var lod: int
	var id := -1
	var arrays: Array
	var heights: PackedFloat32Array
	var xf: Array[Transform3D] = []


var field: TerrainField
var focus: Node3D
var heading := Vector3.ZERO
var view := 384.0
var chunks := {}
var jobs: Array[Job] = []
var max_apply_usec := 0
var pebble_mesh: Mesh
var material: ShaderMaterial
var far_material: ShaderMaterial
var _pool: Array[Chunk] = []


func setup(f: TerrainField, mat: ShaderMaterial, pebble: Mesh) -> void:
	field = f
	material = mat
	pebble_mesh = pebble
	_build_far()


func _build_far() -> void:
	# Fondale grezzo di tutta la mappa: si abbassa vicino alla camera (vertex shader).
	var n := 72
	var span := TerrainField.HALF * 2.0 + 512.0
	var st := span / n
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()
	for j in n + 1:
		for i in n + 1:
			var x := -span / 2 + i * st
			var z := -span / 2 + j * st
			v.append(Vector3(x, field.height(x, z), z))
			nn.append(field.normal(x, z, 14.0))
			c.append(Color(field.rock(x, z), field.spice(x, z), 0))
	for j in n:
		for i in n:
			var a := j * (n + 1) + i
			idx.append_array([a, a + 1, a + n + 1, a + 1, a + n + 2, a + n + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	far_material = material.duplicate()
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = far_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 60.0
	add_child(mi)


func _lod(d: float) -> int:
	return 0 if d < 150.0 else (1 if d < 330.0 else 2)


static func key_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / SIZE), floori(p.z / SIZE))


func _dist(k: Vector2i, p: Vector3) -> float:
	return Vector2((k.x + 0.5) * SIZE - p.x, (k.y + 0.5) * SIZE - p.z).length()


func collider_ready(p: Vector3) -> bool:
	var c: Chunk = chunks.get(key_of(p))
	return c != null and c.body != null


func _process(_dt: float) -> void:
	if focus:
		update(focus.global_position)


func update(p: Vector3) -> void:
	far_material.set_shader_parameter("far_r", view)
	_collect(1)
	var r := ceili(view / SIZE)
	var ck := key_of(p)
	var wanted: Array[Chunk] = []
	for x in range(-r, r + 1):
		for z in range(-r, r + 1):
			var k := ck + Vector2i(x, z)
			var d := _dist(k, p)
			if d > view or absf((k.x + 0.5) * SIZE) > TerrainField.HALF or absf((k.y + 0.5) * SIZE) > TerrainField.HALF:
				continue
			var c: Chunk = chunks.get(k)
			if c == null:
				c = _pool.pop_back() if not _pool.is_empty() else Chunk.new()
				c.key = k
				c.lod = -1
				c.busy = false
				chunks[k] = c
			var l := _lod(d)
			# Isteresi: si scende di dettaglio solo oltre 30 m dalla soglia.
			if c.lod < 0 or l < c.lod or _lod(d - 30.0) > c.lod:
				c.want = l
			if c.want != c.lod and not c.busy:
				wanted.append(c)
			_collider(c, p)
	for k: Vector2i in chunks.keys():
		if _dist(k, p) > view + SIZE * 0.6 and not chunks[k].busy:
			_release(k)
	if wanted.is_empty() or jobs.size() >= MAX_TASKS:
		return
	var h := heading.limit_length(1.0) * 90.0
	wanted.sort_custom(func(a: Chunk, b: Chunk) -> bool: return _dist(a.key, p + h) < _dist(b.key, p + h))
	for c in wanted:
		if jobs.size() >= MAX_TASKS:
			break
		_start(c)


func _start(c: Chunk) -> void:
	var j := Job.new()
	j.key = c.key
	j.lod = c.want
	c.busy = true
	j.id = WorkerThreadPool.add_task(_generate.bind(j))
	jobs.append(j)


func _collect(budget: int) -> void:
	var i := 0
	while i < jobs.size() and budget > 0:
		var j := jobs[i]
		if WorkerThreadPool.is_task_completed(j.id):
			WorkerThreadPool.wait_for_task_completion(j.id)
			jobs.remove_at(i)
			var t := Time.get_ticks_usec()
			_apply(j)
			max_apply_usec = maxi(max_apply_usec, Time.get_ticks_usec() - t)
			budget -= 1
		else:
			i += 1


## Caricamento bloccante attorno a un punto (spawn, checkpoint).
func warm(p: Vector3, radius := 200.0) -> void:
	while not jobs.is_empty():
		WorkerThreadPool.wait_for_task_completion(jobs[0].id)
		_apply(jobs.pop_front())
	var r := ceili(radius / SIZE)
	var ck := key_of(p)
	var list: Array[Job] = []
	for x in range(-r, r + 1):
		for z in range(-r, r + 1):
			var k := ck + Vector2i(x, z)
			var d := _dist(k, p)
			if d > radius:
				continue
			var c: Chunk = chunks.get(k)
			if c == null:
				c = Chunk.new()
				c.key = k
				chunks[k] = c
			if c.lod == _lod(d):
				continue
			var j := Job.new()
			j.key = k
			j.lod = _lod(d)
			c.want = j.lod
			j.id = WorkerThreadPool.add_task(_generate.bind(j))
			list.append(j)
	for j in list:
		WorkerThreadPool.wait_for_task_completion(j.id)
		_apply(j)
	for c: Chunk in chunks.values():
		_collider(c, p)


func _generate(j: Job) -> void:
	var n: int = QUADS[j.lod]
	var st := SIZE / n
	var ox := j.key.x * SIZE
	var oz := j.key.y * SIZE
	var w := n + 3
	var g := PackedFloat32Array()
	g.resize(w * w)
	for b in w:
		for a in w:
			g[b * w + a] = field.height(ox + (a - 1) * st, oz + (b - 1) * st)
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()
	var hs := PackedFloat32Array()
	for b in n + 1:
		for a in n + 1:
			var q := (b + 1) * w + a + 1
			v.append(Vector3(a * st, g[q], b * st))
			hs.append(g[q])
			nn.append(Vector3(g[q - 1] - g[q + 1], 2.0 * st, g[q - w] - g[q + w]).normalized())
			var x := ox + a * st
			var z := oz + b * st
			c.append(Color(field.rock(x, z), field.spice(x, z), 0))
	for b in n:
		for a in n:
			var q := b * (n + 1) + a
			idx.append_array([q, q + 1, q + n + 1, q + 1, q + n + 2, q + n + 1])
	# Gonne ai bordi: nascondono le fessure fra LOD diversi.
	for side in 4:
		var base := v.size()
		for i in n + 1:
			var q := i
			match side:
				1: q = n * (n + 1) + i
				2: q = i * (n + 1)
				3: q = i * (n + 1) + n
			v.append(v[q] - Vector3(0, 2.0 + st * 0.4, 0))
			nn.append(nn[q])
			c.append(c[q])
			if i < n:
				var q2 := q + (1 if side < 2 else n + 1)
				var s := base + i
				if side == 0 or side == 3:
					idx.append_array([q, s, q2, q2, s, s + 1])
				else:
					idx.append_array([q, q2, s, q2, s + 1, s])
	j.arrays.resize(Mesh.ARRAY_MAX)
	j.arrays[Mesh.ARRAY_VERTEX] = v
	j.arrays[Mesh.ARRAY_NORMAL] = nn
	j.arrays[Mesh.ARRAY_COLOR] = c
	j.arrays[Mesh.ARRAY_INDEX] = idx
	if j.lod == 0:
		j.heights = hs
	if j.lod < 2:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([field.world_seed, j.key])
		for i in 150:
			var x := rng.randf() * SIZE
			var z := rng.randf() * SIZE
			var s := rng.randf_range(0.12, 0.55)
			var ry := rng.randf() * TAU
			if field.rock(ox + x, oz + z) > 0.35 or i < 6:
				var bs := Basis(Vector3.UP, ry).scaled(Vector3(s, s * 0.6, s))
				j.xf.append(Transform3D(bs, Vector3(x, field.height(ox + x, oz + z), z)))


func _apply(j: Job) -> void:
	var c: Chunk = chunks.get(j.key)
	if c == null:
		return
	c.busy = false
	c.lod = j.lod
	c.heights = j.heights
	if c.node == null:
		c.node = MeshInstance3D.new()
		c.node.material_override = material
		c.node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(c.node)
		c.pebbles = MultiMeshInstance3D.new()
		c.pebbles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.pebbles.visibility_range_end = 170.0
		c.node.add_child(c.pebbles)
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, j.arrays)
	c.node.mesh = m
	c.node.position = Vector3(j.key.x * SIZE, 0, j.key.y * SIZE)
	c.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if j.lod == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.node.visible = true
	c.pebbles.visible = not j.xf.is_empty()
	if not j.xf.is_empty():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = pebble_mesh
		mm.instance_count = j.xf.size()
		for i in j.xf.size():
			mm.set_instance_transform(i, j.xf[i])
		c.pebbles.multimesh = mm


func _collider(c: Chunk, p: Vector3) -> void:
	var cx := (c.key.x + 0.5) * SIZE
	var cz := (c.key.y + 0.5) * SIZE
	var d := maxf(absf(cx - p.x), absf(cz - p.z))
	if c.body == null and d < COLLIDER_R and c.lod == 0 and not c.heights.is_empty():
		var n: int = QUADS[0]
		var st := SIZE / n
		var hm := HeightMapShape3D.new()
		hm.map_width = n + 1
		hm.map_depth = n + 1
		var hs := c.heights.duplicate()
		for i in hs.size():
			hs[i] /= st
		hm.map_data = hs
		var cs := CollisionShape3D.new()
		cs.shape = hm
		cs.scale = Vector3.ONE * st
		c.body = StaticBody3D.new()
		c.body.collision_layer = 1
		c.body.collision_mask = 0
		c.body.position = Vector3(cx, 0, cz)
		c.body.add_child(cs)
		add_child(c.body)
	elif c.body and d > COLLIDER_R + 50.0:
		c.body.queue_free()
		c.body = null


func _release(k: Vector2i) -> void:
	var c: Chunk = chunks[k]
	chunks.erase(k)
	if c.body:
		c.body.queue_free()
		c.body = null
	if c.node:
		c.node.visible = false
		c.node.mesh = null
	c.heights = PackedFloat32Array()
	if _pool.size() < 24:
		_pool.append(c)
	elif c.node:
		c.node.queue_free()


func _exit_tree() -> void:
	for j in jobs:
		WorkerThreadPool.wait_for_task_completion(j.id)
	jobs.clear()
