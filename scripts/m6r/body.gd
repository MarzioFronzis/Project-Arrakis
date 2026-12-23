class_name Body
extends Node3D
## Corpo animato: motion matching su riprese reali, transizioni inerziali, piedi bloccati al suolo, IK di mani e piedi.
## Lo spazio del modello guarda verso +Z; il nodo si pone gia' ruotato rispetto all'attore.

const NB := 21
const O := NB * 4
const DIR := "res://assets/m6r/narem/"
const ANKLE := 0.092
const SEARCH := 0.1
const HAND := Vector3(0.3029, -0.8746, 0.3786)   # polso -> dita nella posa di riposo, mano sinistra
const BLEND := 0.30

static var _d := PackedFloat32Array()
static var _f := PackedFloat32Array()
static var _scale := PackedFloat32Array()
static var _clips: Array = []
static var _names := PackedStringArray()
static var _stride := 98

var sk: Skeleton3D
var mesh: MeshInstance3D
var ground: Callable                      # (x, z) -> quota
var mode := "loco"                         # loco | clip | free
var group := "loco"
var frame := 0.0
var clip_speed := 1.0
var clip_loop := false
var clip_end := 0.0
var clip_start := 0.0
var clip_hip := true                       # false: la quota del bacino segue la fisica (salto)
var plant := 1.0                           # peso dell'appoggio al terreno
var lean := Vector2.ZERO                   # rollio, beccheggio aggiuntivi del busto
var look := Vector2.ZERO                   # imbardata e beccheggio della testa
var pose_fn: Callable                      # modalita' free: riempie q[] e hip
var hands := {"L": null, "R": null}        # Transform3D mondo del palmo o null
var hand_w := {"L": 0.0, "R": 0.0}
var feet := {"L": null, "R": null}
var feet_w := {"L": 0.0, "R": 0.0}
var knee := {"L": Vector3.ZERO, "R": Vector3.ZERO}
var grip := 0.35                           # chiusura delle dita
var switches := 0
var slip := 0.0
var q: Array[Quaternion] = []
var hip := Vector3.ZERO
var ix := {}

var _bone := PackedInt32Array()
var _off: Array[Quaternion] = []
var _hoff := Vector3.ZERO
var _bt := 1.0
var _timer := 0.0
var _last: Array[Quaternion] = []
var _lhip := Vector3.ZERO
signal stepped(side: String, pos: Vector3)

var _lock := {"L": Vector3.ZERO, "R": Vector3.ZERO}
var _lw := {"L": 0.0, "R": 0.0}
var _held := {"L": false, "R": false}
var _pelvis := 0.0
var _len := {}
var _fing := []
var _root := Transform3D.IDENTITY


static func db() -> void:
	if not _d.is_empty():
		return
	_d = FileAccess.get_file_as_bytes(DIR + "motion.bin").to_float32_array()
	_f = FileAccess.get_file_as_bytes(DIR + "motion_feat.bin").to_float32_array()
	var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "motion.json"))
	_stride = int(j.stride)
	_clips = j.clips
	_names = PackedStringArray(j.bones)
	_scale = PackedFloat32Array(j.scale)


func setup(model: PackedScene, mat: Material) -> void:
	db()
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var m: Node3D = model.instantiate()
	add_child(m)
	mesh = m.find_children("*", "MeshInstance3D", true, false)[0]
	mesh.material_override = mat
	mesh.custom_aabb = AABB(Vector3(-1.5, -1, -1.5), Vector3(3, 3.5, 3))
	sk = m.find_children("*", "Skeleton3D", true, false)[0]
	for a: Node in m.find_children("*", "AnimationPlayer", true, false):
		a.free()
	for i in NB:
		ix[_names[i]] = i
		_bone.append(sk.find_bone(_names[i]))
		q.append(sk.get_bone_rest(_bone[i]).basis.get_rotation_quaternion())
		_off.append(Quaternion.IDENTITY)
	_root = sk.get_bone_global_rest(sk.get_bone_parent(_bone[0])).affine_inverse()
	_last = q.duplicate()
	for s: String in ["L", "R"]:
		_len["leg" + s] = _bl("thigh_" + s, "shin_" + s, "foot_" + s)
		_len["arm" + s] = _bl("arm_" + s, "fore_" + s, "hand_" + s)
		for n: String in ["fing1_" + s, "fing2_" + s]:
			var b := sk.find_bone(n)
			if b >= 0:
				_fing.append([b, sk.get_bone_rest(b).basis.get_rotation_quaternion(), sk.get_bone_global_rest(b).basis, s])
	frame = clip("idle").a


func _bl(a: String, b: String, c: String) -> Vector2:
	var p := sk.get_bone_global_rest(sk.find_bone(a)).origin
	var r := sk.get_bone_global_rest(sk.find_bone(b)).origin
	return Vector2(p.distance_to(r), r.distance_to(sk.get_bone_global_rest(sk.find_bone(c)).origin))


static func clip(g: String, take := "") -> Dictionary:
	for c: Dictionary in _clips:
		if c.g == g and (take == "" or c.t == take):
			return c
	return _clips[0]


## Avvia una ripresa singola; from/to in secondi.
func play(g: String, from := 0.0, to := -1.0, speed := 1.0, loop := false, keep_hip := true) -> void:
	var c := clip(g)
	mode = "clip"
	clip_start = c.a + from * 30.0
	clip_end = c.a + (minf(to * 30.0, c.n - 2.0) if to > 0.0 else c.n - 2.0)
	clip_speed = speed
	clip_loop = loop
	clip_hip = keep_hip
	_jump(clip_start)


func loco(g := "loco") -> void:
	if mode != "loco" or group != g:
		mode = "loco"
		group = g
		_timer = 0.0
		_bt = 0.0


func free_pose(fn: Callable) -> void:
	mode = "free"
	pose_fn = fn
	_mark()


func done() -> bool:
	return mode == "clip" and not clip_loop and frame >= clip_end - 0.5


## Riparte dalla posa mostrata: la differenza si spegne in BLEND secondi.
func _jump(f: float) -> void:
	frame = f
	_mark()


func _mark() -> void:
	_bt = 0.0
	_need = true


var _need := false


func _sample(f: float) -> void:
	var a := int(f)
	var t := f - a
	var i := a * _stride
	var j := mini(i + _stride, _d.size() - _stride)
	for k in NB:
		var x := Quaternion(_d[i], _d[i + 1], _d[i + 2], _d[i + 3])
		var y := Quaternion(_d[j], _d[j + 1], _d[j + 2], _d[j + 3])
		q[k] = x.normalized().slerp(y.normalized(), t)
		i += 4
		j += 4
	hip = Vector3(_d[i], _d[i + 1], _d[i + 2]).lerp(Vector3(_d[j], _d[j + 1], _d[j + 2]), t)


func at(f: float, k: int) -> float:
	return _d[int(f) * _stride + O + k]


## Cerca il fotogramma piu' adatto. vel e want in spazio modello; turn = angolo verso la direzione voluta.
func _search(vel: Vector3, want: Vector3, turn: float, accel: float) -> void:
	var u := PackedFloat32Array()
	u.resize(26)
	var p := Vector3.ZERO
	var v := vel
	var a := 0.0
	for k in 18:
		v = v.lerp(want, 1.0 - exp(-accel / 30.0))
		a = lerpf(a, turn, 1.0 - exp(-accel * 1.2 / 30.0))
		p += v / 30.0
		if k % 6 == 5:
			var n := k / 6
			u[n * 2] = p.x
			u[n * 2 + 1] = p.z
			u[6 + n * 2] = sin(a)
			u[7 + n * 2] = cos(a)
	var c := int(frame) * _stride + O
	var e := mini(c + _stride, _d.size() - 1)
	for k in 6:
		u[12 + k] = _d[c + 8 + k]
		u[18 + k] = (_d[mini(c + _stride + 8 + k, _d.size() - 1)] - _d[c + 8 + k]) * 30.0
	u[24] = vel.x
	u[25] = vel.z
	for k in 26:
		u[k] *= _scale[k]
	var best := 1e9
	var bf := -1
	var cur := int(frame)
	for cl: Dictionary in _clips:
		if cl.g != group:
			continue
		var s: int = cl.a
		var z: int = s + int(cl.n)
		var fr := s + (cur & 1)
		while fr < z:
			var w := fr * 26
			var d := _f[w] - u[0]
			var co := d * d
			for k in [4, 5, 10, 24, 25, 1, 2, 3]:
				d = _f[w + k] - u[k]
				co += d * d
			if co < best:
				for k in [6, 7, 8, 9, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23]:
					d = _f[w + k] - u[k]
					co += d * d
				# Preferisce continuare la ripresa in corso.
				if absi(fr - cur) < 5:
					co *= 0.72
				if co < best:
					best = co
					bf = fr
			fr += 2
	if bf >= 0 and absi(bf - cur) >= 5:
		switches += 1
		_jump(bf)
	elif bf < 0:
		_jump(clip("idle").a)


func update(dt: float, xf: Transform3D, vel := Vector3.ZERO, want := Vector3.ZERO, turn := 0.0, accel := 3.5) -> void:
	global_transform = xf
	match mode:
		"loco":
			var c := _clip_of(frame)
			_timer -= dt
			var ended: bool = c.g != group or frame >= c.a + c.n - 3
			if _timer <= 0.0 or ended:
				_timer = SEARCH
				if ended:
					frame = minf(frame, _d.size() / _stride - 3.0)
				_search(vel, want, turn, accel)
			var cs := Vector2(at(frame, 3), at(frame, 4)).length()
			var rate := clampf(vel.length() / cs, 0.75, 1.3) if cs > 0.4 and vel.length() > 0.4 else 1.0
			frame += dt * 30.0 * rate
		"clip":
			frame += dt * 30.0 * clip_speed
			if frame >= clip_end:
				if clip_loop:
					_jump(clip_start)
				else:
					frame = clip_end
	if mode == "free":
		pose_fn.call(self)
	else:
		_sample(clampf(frame, 0.0, _d.size() / _stride - 2.0))
		if mode == "clip" and not clip_hip:
			# In volo la quota la decide la fisica: dalla ripresa resta solo la posa.
			hip.y = minf(hip.y, 0.95)
	if _need:
		_need = false
		for i in NB:
			_off[i] = _last[i] * q[i].inverse()
			if _off[i].w < 0.0:
				_off[i] = -_off[i]
		_hoff = _lhip - hip
	_bt = minf(_bt + dt / BLEND, 1.0)
	var w := 1.0 - smoothstep(0.0, 1.0, _bt)
	if w > 0.0:
		for i in NB:
			q[i] = (Quaternion.IDENTITY.slerp(_off[i], w) * q[i]).normalized()
		hip += _hoff * w
	for i in NB:
		_last[i] = q[i]
	_lhip = hip
	_apply(dt)


func _clip_of(f: float) -> Dictionary:
	for c: Dictionary in _clips:
		if f >= c.a and f < c.a + c.n:
			return c
	return _clips[0]


func _g(n: String) -> Transform3D:
	return sk.get_bone_global_pose(_bone[ix[n]])


func _apply(dt: float) -> void:
	for i in NB:
		sk.set_bone_pose_rotation(_bone[i], q[i])
	var bh := _bone[0]
	sk.set_bone_pose_position(bh, _root * hip)
	if lean != Vector2.ZERO:
		_tilt("spine", Vector3.BACK, lean.x * 0.5)
		_tilt("chest", Vector3.BACK, lean.x * 0.5)
		_tilt("spine", Vector3.RIGHT, lean.y * 0.6)
		_tilt("chest", Vector3.RIGHT, lean.y * 0.4)
	if look != Vector2.ZERO:
		_tilt("neck", Vector3.UP, look.x * 0.4)
		_tilt("head", Vector3.UP, look.x * 0.6)
		_tilt("head", Vector3.RIGHT, look.y)
	_legs(dt)
	for s: String in ["L", "R"]:
		if hands[s] != null and hand_w[s] > 0.001:
			_arm(s, sk.global_transform.affine_inverse() * (hands[s] as Transform3D), hand_w[s])
	for f: Array in _fing:
		# Le dita si chiudono verso il palmo attorno all'asse trasversale della mano.
		var ax: Vector3 = f[2].inverse() * Vector3(0.35 if f[3] == "L" else -0.35, 0, 1).normalized()
		sk.set_bone_pose_rotation(f[0], (f[1] as Quaternion) * Quaternion(ax.normalized(), (-grip if f[3] == "L" else grip) * 1.3))
	_skirt()


## Ruota un osso attorno a un asse dello spazio modello.
func _tilt(n: String, axis: Vector3, a: float) -> void:
	var b := _bone[ix[n]]
	var g := sk.get_bone_global_pose(b).basis.get_rotation_quaternion()
	_set_g(b, Quaternion(axis, a) * g)


func _set_g(b: int, g: Quaternion) -> void:
	var p := sk.get_bone_global_pose(sk.get_bone_parent(b)).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(b, (p.inverse() * g).normalized())


func _legs(dt: float) -> void:
	var inv := sk.global_transform.affine_inverse()
	var foot := {}
	var tgt := {}
	var up := {}
	var low := 0.0
	for s: String in ["L", "R"]:
		foot[s] = _g("foot_" + s)
		var w: Vector3 = sk.global_transform * (foot[s] as Transform3D).origin
		var lift: float = maxf(w.y - global_position.y - ANKLE, -0.04)
		var con := plant > 0.5 and mode != "free" and at(frame, 6 if s == "L" else 7) > 0.5
		# Dopo un riposizionamento l'appoggio vecchio non vale piu': altrimenti la gamba si ripiega per inseguirlo.
		if Vector2(w.x - _lock[s].x, w.z - _lock[s].z).length() > 0.8:
			_lock[s] = w
			_lw[s] = 0.0
			_held[s] = false
		# In appoggio il piede resta dove ha toccato; si libera se il corpo si allontana troppo.
		if con and not _held[s]:
			_held[s] = true
			stepped.emit(s, w)
			_lock[s] = w + (_lock[s] - w) * _lw[s]
		elif not con and _held[s]:
			_held[s] = false
		if _held[s]:
			var d := Vector2(w.x - _lock[s].x, w.z - _lock[s].z).length()
			if d > 0.22:
				_held[s] = false
			_lw[s] = move_toward(_lw[s], 1.0, dt * 14.0)
		else:
			_lw[s] = move_toward(_lw[s], 0.0, dt * 6.0)
		var k: float = _lw[s]
		k = k * k * (3.0 - 2.0 * k)
		var t := Vector3(lerpf(w.x, _lock[s].x, k), w.y, lerpf(w.z, _lock[s].z, k))
		var n := Vector3.UP
		if ground.is_valid() and plant > 0.0:
			var g: float = ground.call(t.x, t.z)
			var e := 0.10
			n = Vector3(ground.call(t.x - e, t.z) - ground.call(t.x + e, t.z), 2.0 * e, ground.call(t.x, t.z - e) - ground.call(t.x, t.z + e)).normalized()
			t.y = lerpf(w.y, g + ANKLE + lift, plant)
			if lift < 0.12:
				low = minf(low, g - global_position.y)
			n = Vector3.UP.lerp(n, plant * clampf(1.0 - lift * 5.0, 0.0, 1.0)).normalized()
		if feet[s] != null and feet_w[s] > 0.0:
			t = t.lerp((feet[s] as Transform3D).origin, feet_w[s])
		tgt[s] = t
		up[s] = n
	# Se la gamba d'appoggio non arriva al punto bloccato, il bacino scende quanto basta.
	var need := 0.0
	for s: String in ["L", "R"]:
		if _held[s]:
			var j: Vector3 = sk.global_transform * _g("thigh_" + s).origin
			var o: Vector3 = tgt[s]
			var l: Vector2 = _len["leg" + s]
			var reach := (l.x + l.y) * 0.995
			var hd := Vector2(o.x - j.x, o.z - j.z).length()
			if hd < reach:
				need = minf(need, sqrt(reach * reach - hd * hd) - (j.y - o.y))
	var pl := maxf(clampf(low, -0.42, 0.0) * plant, -0.42)
	pl = minf(pl, clampf(need, -0.10 + pl, 0.0) * plant)
	_pelvis = lerpf(_pelvis, pl, 1.0 - exp(-12.0 * dt))
	if absf(_pelvis) > 0.001:
		sk.set_bone_pose_position(_bone[0], _root * (hip + Vector3(0, _pelvis, 0)))
	for s: String in ["L", "R"]:
		var t: Vector3 = inv * (tgt[s] as Vector3)
		var fr: Quaternion = (foot[s] as Transform3D).basis.get_rotation_quaternion()
		if feet[s] != null and feet_w[s] > 0.0:
			fr = fr.slerp((inv.basis * (feet[s] as Transform3D).basis).get_rotation_quaternion() * sk.get_bone_global_rest(_bone[ix["foot_" + s]]).basis.get_rotation_quaternion(), feet_w[s])
		var ln: Vector3 = inv.basis * (up[s] as Vector3)
		fr = Quaternion(Vector3.UP, ln.normalized()) * fr if ln.y < 0.9999 else fr
		_limb("thigh_" + s, "shin_" + s, "foot_" + s, t, _len["leg" + s], knee[s])
		_set_g(_bone[ix["foot_" + s]], fr)


## IK a due ossa che conserva il piano di piegatura della ripresa (o segue pole, in spazio modello).
func _limb(a: String, b: String, c: String, t: Vector3, l: Vector2, pole := Vector3.ZERO) -> void:
	var A := _g(a)
	var B := _g(b)
	var C := _g(c)
	var d := t - A.origin
	var L := clampf(d.length(), 0.15, (l.x + l.y) * 0.9985)
	var u := d.normalized()
	var p := B.origin - A.origin
	if pole != Vector3.ZERO:
		p = pole
	else:
		# Riporta il piano di piegatura originale sulla nuova direzione.
		var u0 := (C.origin - A.origin).normalized()
		p = p - u0 * p.dot(u0)
		if p.length() < 0.012:
			p = A.basis.get_rotation_quaternion() * Vector3.ZERO + (global_basis.inverse() * global_basis.z)
		p = Quaternion(u0, u) * p if u0.dot(u) > -0.99 else p
	p = (p - u * p.dot(u)).normalized()
	var ca := clampf((l.x * l.x + L * L - l.y * l.y) / (2.0 * l.x * L), -1.0, 1.0)
	var k := A.origin + u * (l.x * ca) + p * (l.x * sqrt(1.0 - ca * ca))
	var e := A.origin + u * L
	_set_g(_bone[ix[a]], Quaternion((B.origin - A.origin).normalized(), (k - A.origin).normalized()) * A.basis.get_rotation_quaternion())
	var B2 := _g(b)
	var C2 := _g(c)
	_set_g(_bone[ix[b]], Quaternion((C2.origin - B2.origin).normalized(), (e - B2.origin).normalized()) * B2.basis.get_rotation_quaternion())


func _arm(s: String, t: Transform3D, w: float) -> void:
	var h := _g("hand_" + s)
	var o := h.origin.lerp(t.origin, w)
	var side := 1.0 if s == "L" else -1.0
	var hr := h.basis.get_rotation_quaternion()
	_limb("arm_" + s, "fore_" + s, "hand_" + s, o, _len["arm" + s], Vector3(0.55 * side, -0.8, -0.35))
	var want := t.basis.get_rotation_quaternion() * sk.get_bone_global_rest(_bone[ix["hand_" + s]]).basis.get_rotation_quaternion()
	_set_g(_bone[ix["hand_" + s]], hr.slerp(want, w))


## Le falde seguono le cosce: davanti la piu' avanzata, dietro la piu' arretrata.
func _skirt() -> void:
	var hb := _g("hips").basis.get_rotation_quaternion()
	var hr := sk.get_bone_global_rest(_bone[0]).basis.get_rotation_quaternion()
	var base := hb * hr.inverse()
	for s: String in ["L", "R"]:
		var a := _g("thigh_" + s).origin
		var k := _g("shin_" + s).origin
		var d := base.inverse() * (k - a).normalized()
		var pitch := atan2(d.z, -d.y)
		var out := clampf(atan2(d.x, -d.y), -0.50, 0.50)
		for f: Array in [["skf_", maxf(minf(pitch * 0.92, 1.38) + 0.06, -0.04)], ["skb_", minf(pitch * 0.75 - 0.03, 0.05)]]:
			var b := sk.find_bone(f[0] + s)
			var g := base * Quaternion(Vector3.RIGHT, -f[1]) * Quaternion(Vector3.BACK, out * 0.6) * sk.get_bone_global_rest(b).basis.get_rotation_quaternion()
			_set_g(b, g)


## Presa: punto afferrato, direzione delle dita e verso del palmo; restituisce il telaio del polso.
static func grasp(s: String, p: Vector3, fingers: Vector3, palm: Vector3) -> Transform3D:
	var f := fingers.normalized()
	var n := (palm - f * palm.dot(f)).normalized()
	var u := HAND
	var o := Vector3(-1, 0, 0)
	if s == "R":
		u.x = -u.x
		o.x = 1.0
	o = (o - u * o.dot(u)).normalized()
	var b := Basis(f, n, f.cross(n)) * Basis(u, o, u.cross(o)).transposed()
	return Transform3D(b, p - f * 0.095 - n * 0.040)


func bone_pos(n: String) -> Vector3:
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(n)).origin