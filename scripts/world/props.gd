class_name Props
extends RefCounted
## Costruzione dei luoghi persistenti: rifugio, creste, deposito, passo, soglia, porte, affioramenti.

const TOP := 0.0


static func build_all(w: Node3D, f: TerrainField) -> void:
	_refuge(w, f)
	for i in 3:
		_crest(w, f, "crest%d" % (i + 1), i)
	_ash(w, f)
	_pass(w, f)
	_threshold(w, f)
	for i in 3:
		_gate(w, f, "gate%d" % (i + 1), i)
	_outcrops(w, f)


static func _ringrocks(k: MeshKit, f: TerrainField, c: Vector3, r: float, n: int, hmin: float, hmax: float, gaps: Array, sd: int, origin: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	for i in n:
		var a := TAU * i / n + rng.randf_range(-0.08, 0.08)
		var skip := false
		for g: Array in gaps:
			if absf(angle_difference(a, g[0])) < g[1]:
				skip = true
		if skip:
			continue
		var x := c.x + cos(a) * r * rng.randf_range(0.94, 1.08)
		var z := c.z + sin(a) * r * rng.randf_range(0.94, 1.08)
		var h := rng.randf_range(hmin, hmax)
		var wd := TAU * r / n * rng.randf_range(1.25, 1.7)
		k.rock("rock", f.at(x, z) - origin, Vector3(wd, h, wd * rng.randf_range(0.75, 1.1)), sd + i * 31, Mats.ROCK.lightened(rng.randf_range(0.12, 0.30)))


static func _add(w: Node3D, k: MeshKit, o: Vector3, solid := true, vis := 0.0) -> MeshInstance3D:
	var mi := k.solid() if solid else k.instance()
	mi.position = o
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if vis > 0.0:
		mi.visibility_range_end = vis
	w.add_child(mi)
	return mi


static func _refuge(w: Node3D, f: TerrainField) -> void:
	var o := f.place("refuge")
	var k := MeshKit.new()
	# Uscita verso nord (-Z), in direzione della prima cresta.
	_ringrocks(k, f, o, 47.0, 19, 13, 25, [[-PI / 2, 0.30]], 501, o)
	_add(w, k, o)
	k = MeshKit.new()
	var ad := Mats.ADOBE
	# Case scavate: volumi rastremati con nicchie d'ombra come porte e finestre.
	for b: Array in [[-24.0, 10.0, 15.0, 7.0, 12.0, 0.35], [-27.0, -9.0, 12.0, 5.5, 13.0, 0.15], [3.0, 29.0, 20.0, 8.0, 11.0, 0.0], [25.0, 14.0, 13.0, 6.5, 14.0, -0.3], [27.0, -8.0, 11.0, 5.0, 10.0, -0.1]]:
		var c := f.at(o.x + b[0], o.z + b[1]) - o
		var rot: float = b[5]
		k.box("adobe", c + Vector3(0, b[3] / 2 - 0.6, 0), Vector3(b[2], b[3] + 1.2, b[4]), ad, Vector2(0.86, 0.86), rot)
		k.box("adobe", c + Vector3(0, b[3] + 0.25, 0), Vector3(b[2] * 0.9, 0.5, b[4] * 0.9), ad.lightened(0.12), Vector2(0.96, 0.96), rot)
		k.column("adobe", c + Basis(Vector3.UP, rot) * Vector3(b[2] * 0.22, b[3], 0), [[0, 1.6, 1.6], [1.0, 1.5, 1.5], [1.9, 0.9, 0.9], [2.2, 0.2, 0.2]], ad.lightened(0.06), 10)
		# Porta e finestre rivolte al cortile.
		var dir := Vector3(-b[0], 0, -b[1]).normalized()
		var ax := Basis(Vector3.UP, rot)
		var loc := ax.inverse() * dir
		var face := Vector3(signf(loc.x), 0, 0) if absf(loc.x) * b[4] > absf(loc.z) * b[2] else Vector3(0, 0, signf(loc.z))
		var depth: float = (b[2] if face.x != 0 else b[4]) * 0.5
		var side := Vector3(face.z, 0, -face.x)
		var turn := rot + (PI / 2 if face.x != 0 else 0.0)
		var wall := func(h: float) -> float: return depth * lerpf(1.0, 0.86, (h + 1.2) / (b[3] + 1.2))
		k.box("adobe", c + ax * (face * (wall.call(1.3) - 0.05)) + Vector3(0, 1.2, 0), Vector3(1.7, 2.6, 0.5), Color("#2b1e17"), Vector2(0.8, 1.0), turn)
		k.box("adobe", c + ax * (face * (wall.call(2.7) + 0.05)) + Vector3(0, 2.7, 0), Vector3(2.4, 0.3, 0.7), ad.darkened(0.3), Vector2.ONE, turn)
		for s: float in [-0.32, 0.32]:
			k.box("adobe", c + ax * (face * (wall.call(b[3] * 0.62) - 0.05) + side * (b[2] * s)) + Vector3(0, b[3] * 0.62, 0), Vector3(0.7, 1.0, 0.35), Color("#2b1e17"), Vector2(0.7, 1.0), turn)
	# Pilastri e tende del cortile.
	for a: Array in [[-12.0, -4.0, Mats.SPICE], [11.0, 6.0, Color("#8397A1").darkened(0.15)], [-7.0, 17.0, Mats.SAND_DARK]]:
		var c := f.at(o.x + a[0], o.z + a[1]) - o
		var p: Array[Vector3] = []
		for q: Vector2 in [Vector2(-3, -2.4), Vector2(3, -2.4), Vector2(3, 2.4), Vector2(-3, 2.4)]:
			var base := f.at(o.x + a[0] + q.x, o.z + a[1] + q.y) - o
			k.tube("adobe", base - Vector3(0, 0.4, 0), base + Vector3(0, 3.0, 0), 0.13, 0.09, Color("#5a4231"), 6)
			p.append(base + Vector3(q.x * 0.08, 2.9 + q.y * 0.12, q.y * 0.08))
		var mid := c + Vector3(0, 2.35, 0)
		for i in 4:
			var col: Color = a[2]
			k.tri("cloth", p[i], p[(i + 1) % 4], mid, Vector3.UP, col.darkened(0.06 * i))
			k.tri("cloth", p[i] - Vector3(0, 0.03, 0), p[(i + 1) % 4] - Vector3(0, 0.03, 0), mid - Vector3(0, 0.03, 0), Vector3.DOWN, col.darkened(0.3))
		k.box("cloth", c + Vector3(0, 0.12, 0), Vector3(3.6, 0.10, 2.6), Mats.SPICE.darkened(0.25))
		k.column("adobe", c + Vector3(1.8, 0, 0.6), [[0, 0.3, 0.3], [0.35, 0.42, 0.42], [0.65, 0.3, 0.3], [0.8, 0.18, 0.18], [0.9, 0.24, 0.24]], Mats.SPICE.lightened(0.1), 10)
	# Cisterna comune.
	var cs := cistern_pos(f) - o
	_cistern(k, cs, ad)
	# Captatori di vento sulle rocce: vele di tessuto su pali.
	for q: Array in [[-38.0, 26.0, 16.0], [36.0, 30.0, 18.0], [-42.0, -20.0, 15.0]]:
		var b := Vector3(q[0], 0, q[1])
		k.tube("metal", b, b + Vector3(0, q[2] + 9.0, 0), 0.22, 0.12, Color("#5b524a"), 6)
		for i in 3:
			var y: float = q[2] + 8.4 - i * 2.0
			for up: Vector3 in [Vector3.BACK, Vector3.FORWARD]:
				k.tri("cloth", b + Vector3(0, y, 0), b + Vector3(0, y - 1.7, 0), b + Vector3(3.4 - i * 0.5, y - 1.0, 0.5), up, Mats.SAND.darkened(0.1 * i))
	_add(w, k, o)


static func _cistern(k: MeshKit, c: Vector3, ad: Color) -> void:
	k.column("adobe", c, [[-0.6, 2.1, 2.1], [0.9, 1.95, 1.95], [1.05, 2.05, 2.05], [1.06, 1.6, 1.6], [0.75, 1.55, 1.55]], ad.lightened(0.1), 14)
	k.column("glass", c, [[0.70, 1.55, 1.55], [0.78, 1.5, 1.5]], Color("#2f5560"), 14)
	k.box("adobe", c + Vector3(0, 1.2, 1.9), Vector3(1.2, 3.0, 0.7), ad.darkened(0.1), Vector2(0.7, 0.8))
	k.tube("metal", c + Vector3(0, 2.2, 1.7), c + Vector3(0, 1.9, 0.6), 0.08, 0.06, Color("#8a7a5e"))


static func cistern_pos(f: TerrainField, at := "refuge") -> Vector3:
	var p := f.place(at)
	match at:
		"refuge": return f.at(p.x + 5.0, p.z - 7.0)
		"pass": return f.at(p.x - 9.0, p.z + 7.0)
	return p


static func _crest(w: Node3D, f: TerrainField, n: String, i: int) -> void:
	var o := f.place(n)
	var k := MeshKit.new()
	var cs := [[Vector3(8, 0, 3), Vector3(9, 15, 7)], [Vector3(6, 0, 9), Vector3(6, 9, 6)], [Vector3(11, 0, -4), Vector3(5, 6, 6)]]
	for j in cs.size():
		var q: Vector3 = cs[j][0]
		var s: Vector3 = cs[j][1]
		k.rock("rock", f.at(o.x + q.x, o.z + q.z) - o, s + Vector3(0, i * 2.5, 0), 900 + i * 17 + j, Mats.ROCK.lightened(0.22))
	_add(w, k, o)


## Segnavento: asta e vela. Si rialza quando il giocatore lo sistema.
static func wind_marker(f: TerrainField, n: String) -> Node3D:
	var root := Node3D.new()
	root.position = f.place(n)
	var pole := Node3D.new()
	pole.name = "Pole"
	pole.rotation.z = 1.15
	root.add_child(pole)
	var k := MeshKit.new()
	k.tube("metal", Vector3(0, -0.5, 0), Vector3(0, 7.5, 0), 0.11, 0.06, Color("#6d5a45"), 6)
	for s: Vector3 in [Vector3.BACK, Vector3.FORWARD]:
		k.tri("cloth", Vector3(0, 7.3, 0), Vector3(0, 5.3, 0), Vector3(2.8, 6.0, 0.4), s, Mats.SPICE.lightened(0.08))
		k.tri("cloth", Vector3(0, 5.1, 0), Vector3(0, 3.9, 0), Vector3(1.8, 4.3, 0.3), s, Mats.SAND)
	pole.add_child(k.instance())
	k = MeshKit.new()
	k.column("rock", Vector3.ZERO, [[-0.4, 1.0, 1.0], [0.3, 0.8, 0.85], [0.7, 0.35, 0.4]], Mats.ROCK.lightened(0.25), 7, false)
	root.add_child(k.instance())
	return root


static func _ash(w: Node3D, f: TerrainField) -> void:
	var o := f.place("ash")
	var k := MeshKit.new()
	_ringrocks(k, f, o, 33.0, 13, 6, 15, [[PI, 0.55], [-PI * 0.6, 0.45]], 611, o)
	# Deposito antico: anello di lastre inclinate attorno al basamento.
	for i in 7:
		var a := TAU * i / 7.0 + 0.4
		if absf(angle_difference(a, PI)) < 0.5:
			continue
		var c := f.at(o.x + cos(a) * 13.0, o.z + sin(a) * 13.0) - o
		k.box("rock", c + Vector3(0, 2.0, 0), Vector3(3.2, 5.5 + (i % 3) * 1.4, 1.1), Color("#5d5652"), Vector2(0.65, 0.7), -a + PI / 2 + 0.12 * (i % 2))
	k.column("rock", Vector3.ZERO, [[-0.8, 3.4, 3.4], [0.35, 3.2, 3.2], [0.36, 2.3, 2.3], [0.8, 2.2, 2.2]], Color("#6a625c"), 9, false)
	_add(w, k, o)


## Segnalatore a pulsazione: treppiede con massa oscillante.
static func signaler() -> Node3D:
	var root := Node3D.new()
	var k := MeshKit.new()
	for i in 3:
		var a := TAU * i / 3.0
		k.tube("metal", Vector3(cos(a) * 0.55, 0, sin(a) * 0.55), Vector3(cos(a) * 0.1, 1.15, sin(a) * 0.1), 0.05, 0.05, Color("#4a4640"), 6)
	k.column("metal", Vector3.ZERO, [[1.0, 0.16, 0.16], [1.1, 0.26, 0.26], [1.45, 0.26, 0.26], [1.6, 0.1, 0.1]], Color("#7c6a4c"), 8)
	k.column("glow", Vector3.ZERO, [[1.24, 0.27, 0.27], [1.31, 0.27, 0.27]], Color("#ffb35a"), 8)
	root.add_child(k.instance())
	var h := Node3D.new()
	h.name = "Hammer"
	k = MeshKit.new()
	k.column("metal", Vector3.ZERO, [[0.15, 0.10, 0.10], [0.28, 0.18, 0.18], [0.55, 0.18, 0.18], [0.60, 0.05, 0.05], [1.1, 0.04, 0.04]], Color("#9a8a6a"), 8)
	h.add_child(k.instance())
	root.add_child(h)
	return root


## Pezzi sparsi del segnalatore, con una fascia luminosa per ritrovarli.
static func signaler_part(n: String) -> Node3D:
	var root := Node3D.new()
	var k := MeshKit.new()
	match n:
		"part1":
			for i in 3:
				var z := (i - 1) * 0.22
				k.tube("metal", Vector3(-0.7, 0.06, z), Vector3(0.6, 0.30 - 0.08 * i, z * 0.4), 0.05, 0.05, Color("#4a4640"), 6)
			k.box("glow", Vector3(0.55, 0.28, 0), Vector3(0.10, 0.10, 0.24), Color("#ffb35a"))
		"part2":
			k.column("metal", Vector3.ZERO, [[0.0, 0.22, 0.22], [0.36, 0.22, 0.22], [0.42, 0.06, 0.06], [0.95, 0.05, 0.05]], Color("#9a8a6a"), 8)
			k.column("glow", Vector3.ZERO, [[0.15, 0.23, 0.23], [0.21, 0.23, 0.23]], Color("#ffb35a"), 8)
		_:
			k.column("metal", Vector3.ZERO, [[0.0, 0.16, 0.16], [0.1, 0.28, 0.28], [0.45, 0.28, 0.28], [0.6, 0.1, 0.1]], Color("#7c6a4c"), 8)
			k.column("glow", Vector3.ZERO, [[0.22, 0.29, 0.29], [0.30, 0.29, 0.29]], Color("#ffb35a"), 8)
	root.add_child(k.instance())
	return root


static func _pass(w: Node3D, f: TerrainField) -> void:
	var o := f.place("pass")
	var k := MeshKit.new()
	# Canyon: due pareti alte con corridoio est-ovest, pietre isolate al bordo ovest.
	for s: float in [-1.0, 1.0]:
		for i in 6:
			var x := -36.0 + i * 15.0
			var z := s * (20.0 + 5.0 * sin(i * 1.9 + s))
			k.rock("rock", f.at(o.x + x, o.z + z) - o, Vector3(24, 27 + 9 * sin(i * 2.3 + s), 18), 700 + i * 13 + int(s * 5), Mats.ROCK.lightened(0.16 + 0.05 * (i % 3)))
	k.rock("rock", f.at(o.x - 51, o.z - 10) - o, Vector3(7, 6, 7), 777, Mats.ROCK.lightened(0.25))
	k.rock("rock", f.at(o.x - 50, o.z + 17) - o, Vector3(9, 8, 7), 778, Mats.ROCK.lightened(0.2))
	k.rock("rock", f.at(o.x + 53, o.z + 27) - o, Vector3(13, 17, 12), 779, Mats.ROCK.lightened(0.2))
	# Campo di Iram.
	var c := f.at(o.x + 4, o.z + 4) - o
	for q: float in [-2.4, 2.4]:
		k.tube("adobe", c + Vector3(q, -0.3, 2.0), c + Vector3(q, 2.6, 2.0), 0.09, 0.07, Color("#5a4231"), 6)
	k.quad("cloth", c + Vector3(-2.6, 2.6, 2.0), c + Vector3(2.6, 2.6, 2.0), c + Vector3(3.0, 0.3, 5.2), c + Vector3(-3.0, 0.3, 5.2), Vector3.UP, Mats.SPICE)
	k.quad("cloth", c + Vector3(-2.6, 2.57, 2.0), c + Vector3(2.6, 2.57, 2.0), c + Vector3(3.0, 0.27, 5.2), c + Vector3(-3.0, 0.27, 5.2), Vector3.DOWN, Mats.SPICE.darkened(0.35))
	k.box("cloth", c + Vector3(0, 0.10, 3.2), Vector3(4.0, 0.12, 2.6), Mats.SAND_DARK)
	_cistern(k, cistern_pos(f, "pass") - o, Mats.ADOBE)
	_add(w, k, o)


static func _threshold(w: Node3D, f: TerrainField) -> void:
	var o := f.place("threshold")
	var k := MeshKit.new()
	_ringrocks(k, f, o, 46.0, 14, 9, 22, [[0.5, 1.15]], 821, o)
	# Arco naturale: due pilastri e un architrave di roccia.
	for s: float in [-1.0, 1.0]:
		k.rock("rock", f.at(o.x - 8, o.z + s * 12.0) - o, Vector3(11, 24, 10), 840 + int(s), Mats.ROCK.lightened(0.24))
	var y := f.at(o.x - 8, o.z).y - o.y
	k.xf = Transform3D(Basis.from_euler(Vector3(0.05, 0, 0.04)), Vector3(-8, y + 21.0, 0))
	k.rock("rock", Vector3.ZERO, Vector3(12, 7, 37), 845, Mats.ROCK.lightened(0.28))
	k.xf = Transform3D.IDENTITY
	_add(w, k, o)


## Porta della cavalcata: due stele alte ai lati del varco. Nessuna collisione: sono fuori dal corridoio.
static func _gate(w: Node3D, f: TerrainField, n: String, i: int) -> void:
	var o := f.place(n)
	var prev := f.place("call" if i == 0 else "gate%d" % i)
	var next := f.place("threshold" if i == 2 else "gate%d" % (i + 2))
	var d := (next - prev)
	d.y = 0
	var side := d.normalized().cross(Vector3.UP)
	var k := MeshKit.new()
	for s: float in [-1.0, 1.0]:
		var p := f.at(o.x + side.x * s * 38.0, o.z + side.z * s * 38.0) - o
		k.column("rock", p, [[-4.0, 4.2, 3.4], [6.0, 3.4, 2.8], [14.0, 2.7, 2.2], [20.0, 2.9, 2.3], [23.0, 1.0, 0.8]], Mats.ROCK.lightened(0.2), 6, false)
		k.column("glow", p, [[15.6, 2.72, 2.22], [16.2, 2.74, 2.24]], Color("#f0b06a"), 6, false)
	_add(w, k, o)


static func _outcrops(w: Node3D, f: TerrainField) -> void:
	for i in range(TerrainField.POI.size(), f.rocks.size()):
		var r: Array = f.rocks[i]
		var o := Vector3(r[0], f.height(r[0], r[1]), r[1])
		var rng := RandomNumberGenerator.new()
		rng.seed = f.world_seed + i * 101
		var k := MeshKit.new()
		for j in 4:
			var a := TAU * j / 4.0 + rng.randf()
			var d: float = r[2] * rng.randf_range(0.35, 0.7)
			var s := rng.randf_range(0.35, 0.8) * float(r[2])
			k.rock("rock", f.at(o.x + cos(a) * d, o.z + sin(a) * d) - o, Vector3(s, s * rng.randf_range(0.6, 1.5), s), i * 53 + j, Mats.ROCK.lightened(rng.randf_range(0.12, 0.3)))
		_add(w, k, o)


## Ciottolo a basso dettaglio per i MultiMesh.
static func pebble() -> Mesh:
	var k := MeshKit.new()
	k.column("rock", Vector3.ZERO, [[-0.3, 0.7, 0.6], [0.35, 0.8, 0.62], [0.8, 0.35, 0.4]], Mats.ROCK.lightened(0.28), 5, false)
	return k.mesh()


## Nave originale: tre lame verticali unite da un ponte, luci lungo le costole. Circa 420 m.
static func ship() -> Node3D:
	var root := Node3D.new()
	var k := MeshKit.new()
	var base := Color("#a59a90")
	for i in 3:
		var x := (i - 1) * 86.0
		var h := 250.0 if i == 1 else 185.0
		var rs := []
		for p: Array in [[-h * 0.55, 5.0, 26.0], [-h * 0.2, 15.0, 80.0], [h * 0.15, 21.0, 118.0], [h * 0.38, 17.0, 96.0], [h * 0.45, 7.0, 46.0]]:
			var r := PackedVector3Array()
			for q: Vector2 in [Vector2(-0.5, -1), Vector2(0.5, -1), Vector2(1, 0), Vector2(0.5, 1), Vector2(-0.5, 1), Vector2(-1, 0)]:
				r.append(Vector3(x + q.x * p[1], p[0], q.y * p[2] * 0.5))
			rs.append(r)
		k.loft("far", rs, base.darkened(0.08 * absf(i - 1)), false)
		for j in 7:
			var y := lerpf(-h * 0.45, h * 0.36, j / 6.0)
			k.box("far_glow", Vector3(x, y, 0), Vector3(12.0 + 26.0 * (1.0 - absf(j - 4) / 5.0), 1.6, lerpf(40, 100, 1.0 - absf(j - 4) / 5.0)), Color("#ffe0a8"))
	k.box("far", Vector3(0, 48, 0), Vector3(210, 20, 40), base.darkened(0.2), Vector2(0.8, 0.6))
	k.box("far", Vector3(0, 12, 0), Vector3(190, 8, 26), base.darkened(0.3))
	k.box("far_glow", Vector3(0, 6, 0), Vector3(150, 2, 10), Color("#fff2d0"))
	root.add_child(k.instance(false))
	return root
