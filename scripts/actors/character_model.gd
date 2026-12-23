class_name CharacterModel
extends Node3D
## Figura originale a strati con rig gerarchico e animazione procedurale (idle/walk/run/jump/interact/mount/ride/drive).

var robe := Color("#8d7350")
var under := Color("#4d3c30")
var sash := Color("#7f4a30")
var skin := Color("#8a5a3c")
var tall := 1.0
var elder := false

var pose := "idle"
var speed := 0.0
var phase := 0.0
var _t := 0.0
var _j := {}
var _cur := {}


func build() -> CharacterModel:
	scale = Vector3.ONE * tall
	var hips := _joint("hips", self, Vector3(0, 0.95, 0))
	var k := MeshKit.new()
	k.column("cloth", Vector3.ZERO, [[-0.10, 0.17, 0.13], [0.05, 0.19, 0.14], [0.12, 0.165, 0.125]], under, 10)
	k.column("cloth", Vector3.ZERO, [[0.04, 0.20, 0.155], [0.12, 0.185, 0.145]], sash, 10)
	hips.add_child(k.instance())

	var chest := _joint("chest", hips, Vector3(0, 0.12, 0))
	k = MeshKit.new()
	k.column("cloth", Vector3.ZERO, [[-0.02, 0.165, 0.125], [0.16, 0.20, 0.145], [0.34, 0.235, 0.15], [0.43, 0.20, 0.125], [0.49, 0.075, 0.075]], robe, 12)
	# Mantella asimmetrica su una spalla e zaino basso per l'acqua.
	k.loft("cloth", [_half(0.47, 0.13, 0.12), _half(0.40, 0.27, 0.19), _half(0.24, 0.31, 0.225), _half(0.10, 0.29, 0.235)], robe.lightened(0.16), true, false)
	k.box("cloth", Vector3(0.02, 0.17, 0.20), Vector3(0.27, 0.30, 0.13), under.lightened(0.08), Vector2(0.85, 0.8))
	k.tube("metal", Vector3(-0.10, 0.36, 0.21), Vector3(0.13, 0.36, 0.21), 0.05, 0.05, Color("#7d7468"))
	k.tube("cloth", Vector3(0.17, 0.42, -0.08), Vector3(-0.14, 0.02, -0.14), 0.025, 0.025, sash, 5)
	chest.add_child(k.instance())

	var head := _joint("head", chest, Vector3(0, 0.50, 0))
	k = MeshKit.new()
	k.column("skin", Vector3(0, 0, -0.01), [[-0.03, 0.055, 0.055], [0.05, 0.06, 0.065], [0.08, 0.085, 0.10], [0.17, 0.10, 0.115], [0.25, 0.085, 0.10], [0.29, 0.03, 0.04]], skin, 10)
	k.box("skin", Vector3(0, 0.145, -0.128), Vector3(0.025, 0.05, 0.03), skin.darkened(0.08), Vector2(0.6, 0.6))
	for x: float in [-0.04, 0.04]:
		k.box("skin", Vector3(x, 0.175, -0.112), Vector3(0.034, 0.016, 0.02), Color("#1c1613"))
		k.box("skin", Vector3(x, 0.198, -0.115), Vector3(0.045, 0.010, 0.02), Color("#b9b2a4") if elder else Color("#2a1d17"))
	if elder:
		k.column("cloth", Vector3(0, 0, -0.07), [[-0.10, 0.02, 0.015], [0.02, 0.06, 0.04], [0.11, 0.07, 0.05]], Color("#b9b2a4"), 8)
	else:
		k.column("cloth", Vector3(0, 0, -0.012), [[-0.05, 0.10, 0.10], [0.05, 0.10, 0.115], [0.10, 0.09, 0.115]], sash, 10)
	k.loft("cloth", [_hood(-0.06, 0.15, 0.14, 0.9), _hood(0.08, 0.125, 0.14, 1.0), _hood(0.20, 0.125, 0.14, 1.0), _hood(0.29, 0.085, 0.10, 1.0), _hood(0.325, 0.02, 0.03, 1.0)], robe.lightened(0.08), true, false)
	head.add_child(k.instance())

	for s: float in [-1.0, 1.0]:
		var n := "l" if s < 0 else "r"
		var ua := _joint("arm_" + n, chest, Vector3(0.235 * s, 0.39, 0))
		k = MeshKit.new()
		k.column("cloth", Vector3.ZERO, [[-0.28, 0.055, 0.06], [-0.12, 0.07, 0.075], [0.03, 0.075, 0.08], [0.055, 0.03, 0.03]], robe.darkened(0.06), 8)
		ua.add_child(k.instance())
		var la := _joint("fore_" + n, ua, Vector3(0, -0.27, 0))
		k = MeshKit.new()
		k.column("cloth", Vector3.ZERO, [[-0.23, 0.045, 0.045], [-0.10, 0.058, 0.058], [0.02, 0.055, 0.058]], sash.darkened(0.1), 8)
		k.column("skin", Vector3(0, -0.27, -0.005), [[-0.06, 0.018, 0.03], [-0.02, 0.028, 0.045], [0.05, 0.028, 0.032]], skin, 7)
		la.add_child(k.instance())
		var ul := _joint("leg_" + n, hips, Vector3(0.095 * s, -0.04, 0))
		k = MeshKit.new()
		k.column("cloth", Vector3.ZERO, [[-0.44, 0.065, 0.07], [-0.2, 0.085, 0.095], [0.03, 0.095, 0.10]], under, 8)
		ul.add_child(k.instance())
		var ll := _joint("shin_" + n, ul, Vector3(0, -0.43, 0))
		k = MeshKit.new()
		k.column("cloth", Vector3.ZERO, [[-0.40, 0.055, 0.06], [-0.18, 0.072, 0.08], [0.03, 0.066, 0.072]], under.lightened(0.12), 8)
		k.box("skin", Vector3(0, -0.445, -0.045), Vector3(0.105, 0.085, 0.25), Color("#3a2c22"), Vector2(0.85, 0.7))
		ll.add_child(k.instance())
	# Falde della tunica: quattro pannelli incernierati ai fianchi.
	for q: Array in [["skirt_f", Vector3(0, 0.02, -0.12), 0.0], ["skirt_b", Vector3(0, 0.02, 0.12), PI], ["skirt_l", Vector3(-0.15, 0.02, 0), PI / 2], ["skirt_r", Vector3(0.15, 0.02, 0), -PI / 2]]:
		var j := _joint(q[0], hips, q[1])
		k = MeshKit.new()
		k.xf = Transform3D(Basis(Vector3.UP, q[2]), Vector3.ZERO)
		var len := 0.62 if elder else (0.50 if q[0] != "skirt_f" else 0.42)
		k.box("cloth", Vector3(0, -len / 2, -0.03), Vector3(0.34, len, 0.022), robe.darkened(0.10), Vector2(0.78, 1.0))
		j.add_child(k.instance())
	return self


func _half(y: float, rx: float, rz: float) -> PackedVector3Array:
	var r := PackedVector3Array()
	for i in 12:
		var a := TAU * i / 12.0
		var drop := 0.06 * sin(a) + (0.05 if cos(a) > 0 else -0.03)
		r.append(Vector3(cos(a) * rx, y - drop, sin(a) * rz))
	return r


func _hood(y: float, rx: float, rz: float, open: float) -> PackedVector3Array:
	var r := PackedVector3Array()
	for i in 11:
		var a := lerpf(-PI * 0.28, PI * 1.28, i / 10.0)
		r.append(Vector3(cos(a) * rx, y, sin(a) * rz * open + 0.01))
	return r


func _joint(n: String, parent: Node3D, pos: Vector3) -> Node3D:
	var j := Node3D.new()
	j.name = n
	j.position = pos
	parent.add_child(j)
	_j[n] = j
	_cur[n] = Vector3.ZERO
	return j


func joint(n: String) -> Node3D:
	return _j[n]


func _process(dt: float) -> void:
	_t += dt
	var g := {}
	var bob := 0.0
	var br := sin(_t * 1.7) * 0.02
	match pose:
		"walk":
			phase += dt * (3.0 + speed * 1.55)
			var run := clampf((speed - 3.2) / 3.5, 0.0, 1.0)
			var amp := lerpf(0.42, 0.85, run) * clampf(speed / 1.5, 0.3, 1.0)
			var s := sin(phase)
			var c := cos(phase)
			g = {
				"leg_l": Vector3(s * amp, 0, 0), "leg_r": Vector3(-s * amp, 0, 0),
				"shin_l": Vector3(-maxf(0.0, c) * amp * 1.5 - 0.08, 0, 0), "shin_r": Vector3(-maxf(0.0, -c) * amp * 1.5 - 0.08, 0, 0),
				"arm_l": Vector3(-s * amp * 0.75, 0, -0.10), "arm_r": Vector3(s * amp * 0.75, 0, 0.10),
				"fore_l": Vector3(lerpf(0.25, 1.25, run), 0, 0), "fore_r": Vector3(lerpf(0.25, 1.25, run), 0, 0),
				"chest": Vector3(-lerpf(0.05, 0.22, run), s * 0.10, 0), "hips": Vector3(0, -s * 0.08, 0),
				"head": Vector3(lerpf(0.02, 0.14, run), -s * 0.06, 0),
				"skirt_f": Vector3(maxf(absf(s) * amp, 0.05), 0, 0), "skirt_b": Vector3(-maxf(absf(s) * amp * 0.9, 0.08) - run * 0.2, 0, 0),
				"skirt_l": Vector3(0, 0, -0.08), "skirt_r": Vector3(0, 0, 0.08),
			}
			bob = absf(c) * lerpf(0.02, 0.06, run)
		"jump":
			g = {
				"leg_l": Vector3(0.7, 0, 0), "leg_r": Vector3(-0.25, 0, 0), "shin_l": Vector3(-0.9, 0, 0), "shin_r": Vector3(-0.5, 0, 0),
				"arm_l": Vector3(0.5, 0, -0.7), "arm_r": Vector3(0.3, 0, 0.7), "fore_l": Vector3(0.5, 0, 0), "fore_r": Vector3(0.5, 0, 0),
				"skirt_f": Vector3(0.6, 0, 0), "skirt_b": Vector3(-0.5, 0, 0), "skirt_l": Vector3(0, 0, -0.3), "skirt_r": Vector3(0, 0, 0.3),
			}
		"interact":
			g = {
				"chest": Vector3(-0.55, 0, 0), "head": Vector3(0.1, 0, 0), "arm_l": Vector3(1.0, 0, 0.1), "arm_r": Vector3(1.15 + sin(_t * 7) * 0.12, 0, -0.1),
				"fore_l": Vector3(0.4, 0, 0), "fore_r": Vector3(0.5, 0, 0), "leg_l": Vector3(0.75, 0, 0), "shin_l": Vector3(-1.1, 0, 0),
				"leg_r": Vector3(0.1, 0, 0), "shin_r": Vector3(-0.8, 0, 0), "skirt_f": Vector3(0.7, 0, 0),
			}
			bob = -0.20
		"drive":
			g = {
				"leg_l": Vector3(1.35, 0, 0), "leg_r": Vector3(1.35, 0, 0), "shin_l": Vector3(-0.75, 0, 0), "shin_r": Vector3(-0.75, 0, 0),
				"arm_l": Vector3(0.85, 0, 0.12), "arm_r": Vector3(0.85, 0, -0.12), "fore_l": Vector3(0.65, 0, 0), "fore_r": Vector3(0.65, 0, 0),
				"skirt_f": Vector3(1.35, 0, 0), "skirt_b": Vector3(0.25, 0, 0), "chest": Vector3(0.10, 0, 0),
			}
		"ride", "mount":
			var sw := sin(_t * 2.1) * 0.05
			g = {
				"leg_l": Vector3(0.75, 0, -0.22), "leg_r": Vector3(0.15, 0, 0.26), "shin_l": Vector3(-1.05, 0, 0), "shin_r": Vector3(-0.75, 0, 0),
				"arm_l": Vector3(0.95 + sw, 0, -0.35), "arm_r": Vector3(0.95 - sw, 0, 0.35), "fore_l": Vector3(0.35, 0, 0), "fore_r": Vector3(0.35, 0, 0),
				"chest": Vector3(-0.38 + sw, sw, 0), "head": Vector3(0.30, 0, 0), "skirt_f": Vector3(0.7, 0, 0),
				"skirt_b": Vector3(-0.65 + sw * 3.0, 0, 0), "skirt_l": Vector3(0, 0, -0.35), "skirt_r": Vector3(0, 0, 0.35),
			}
			bob = -0.20
		_:
			g = {
				"chest": Vector3(br - (0.16 if elder else 0.0), 0, 0), "head": Vector3(-br + (0.1 if elder else 0.0), sin(_t * 0.5) * 0.12, 0),
				"arm_l": Vector3(0.04, 0, -0.10), "arm_r": Vector3(0.04, 0, 0.10), "fore_l": Vector3(0.18, 0, 0), "fore_r": Vector3(0.18, 0, 0),
				"skirt_l": Vector3(0, 0, -0.05), "skirt_r": Vector3(0, 0, 0.05), "skirt_f": Vector3(0.04, 0, 0), "skirt_b": Vector3(-0.05 + br, 0, 0),
			}
	var w := 1.0 - exp(-14.0 * dt)
	for n: String in _j:
		_cur[n] = (_cur[n] as Vector3).lerp(g.get(n, Vector3.ZERO), w)
		(_j[n] as Node3D).rotation = _cur[n]
	var h: Node3D = _j["hips"]
	h.position.y = lerpf(h.position.y, 0.95 + bob, w)
