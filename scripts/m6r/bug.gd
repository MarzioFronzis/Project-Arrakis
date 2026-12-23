class_name Bug
extends CharacterBody3D
## Fauna a sei zampe. Ogni piede resta piantato e fa un passo solo quando serve: niente cicli prefabbricati.

enum B {IDLE, WANDER, ALERT, FLEE, HIDDEN, LUNGE, RECOVER}

const SPEC := {
	"scarab": {"scale": 1.0, "hip": 0.115, "speed": 0.45, "fast": 2.6, "step": 0.075, "lift": 0.045, "radius": 0.16, "a": 0.115, "b": 0.150,
		"hips": [Vector3(0.075, -0.02, 0.135), Vector3(0.095, -0.025, 0.045), Vector3(0.085, -0.02, -0.05)], "feet": [Vector3(0.17, 0, 0.22), Vector3(0.23, 0, 0.05), Vector3(0.19, 0, -0.16)]},
	"sferza": {"scale": 1.0, "hip": 0.50, "speed": 0.9, "fast": 6.2, "step": 0.30, "lift": 0.16, "radius": 0.42, "a": 0.40, "b": 0.50,
		"hips": [Vector3(0.115, -0.03, 0.27), Vector3(0.145, -0.04, 0.09), Vector3(0.125, -0.03, -0.10)], "feet": [Vector3(0.44, 0, 0.62), Vector3(0.58, 0, 0.10), Vector3(0.50, 0, -0.46)]},
}

signal bit(who: Bug)

var box: Node
var kind := "scarab"
var home := Vector3.ZERO
var range_r := 9.0
var state := B.IDLE
var t := 0.0
var provoked := 0.0
var _s: Dictionary
var _vis: Node3D
var _head: Node3D
var _abd: Node3D
var _jaw: Array[Node3D] = []
var _tail: Array[Node3D] = []
var _legs: Array = []
var _goal := Vector3.ZERO
var _yaw := 0.0
var _v := 0.0
var _y := 0.0
var _up := Vector3.UP
var _drop := 0.0                           # quanto e' accucciato o interrato
var _cool := 0.0
var _hitdone := false
var _far := false
var _rng := RandomNumberGenerator.new()
var _puff: CPUParticles3D
var _clock := 0.0
var _acc := 0.0

static var _cache := {}


static func parts(id: String) -> Array:
	if not _cache.has(id):
		var s: Node = (load("res://assets/m6r/things/%s.glb" % id) as PackedScene).instantiate()
		var d := {}
		for m: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
			d[String(m.name)] = m.mesh
		_cache[id] = [d, Fx.baked("things/" + id)]
		s.free()
	return _cache[id]


func _mesh(p: Node3D, n: String) -> MeshInstance3D:
	var c := parts(kind)
	var m := MeshInstance3D.new()
	m.mesh = c[0][n]
	m.material_override = c[1]
	m.visibility_range_end = 45.0 if kind == "scarab" else 130.0
	p.add_child(m)
	return m


func _ready() -> void:
	_s = SPEC[kind]
	_rng.seed = hash(kind) + int(home.x * 13.0 + home.z * 7.0)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	collision_layer = 16 if kind == "sferza" else 0
	collision_mask = 1 | 32 | (16 if kind == "sferza" else 0)
	floor_max_angle = deg_to_rad(58)
	floor_snap_length = 0.4
	var c := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = _s.radius
	c.shape = sh
	c.position.y = _s.radius
	add_child(c)
	_vis = Node3D.new()
	_vis.top_level = true
	add_child(_vis)
	if kind == "scarab":
		_mesh(_vis, "body").position.y = -0.105
	else:
		_mesh(_vis, "thorax")
		_abd = _mesh(_vis, "abdomen")
		_abd.position = Vector3(0, 0.0, -0.06)
		_head = _mesh(_vis, "head")
		_head.position = Vector3(0, 0.055, 0.40)
		for j: String in ["jaw_L", "jaw_R"]:
			_jaw.append(_mesh(_head, j))
		var p: Node3D = _abd
		for i in 6:
			var n := _mesh(p, "tail" if i < 5 else "sting")
			n.position = Vector3(0, 0.09, -0.70) if i == 0 else Vector3(0, 0, -0.118)
			if i > 0:
				n.scale = Vector3.ONE * 0.94
			_tail.append(n)
			p = n
	for i in 6:
		var k := i / 2
		var side := 1.0 if i % 2 == 0 else -1.0
		var hp: Vector3 = _s.hips[k]
		var fp: Vector3 = _s.feet[k]
		var a := _mesh(_vis, "leg_a")
		var b := _mesh(_vis, "leg_b")
		a.top_level = true
		b.top_level = true
		_legs.append({"hip": Vector3(hp.x * side, hp.y, hp.z), "rest": Vector3(fp.x * side, 0, fp.z), "foot": Vector3.INF, "from": Vector3.ZERO, "to": Vector3.ZERO, "u": 1.0, "grp": (k + (0 if side > 0 else 1)) % 2, "a": a, "b": b})
	_puff = Fx.dust(16, 1.1, 0.2 if kind == "scarab" else 0.6, 0.7 if kind == "scarab" else 1.8, 0.5, 0.4)
	_puff.direction = Vector3.UP
	_puff.spread = 70.0
	_puff.initial_velocity_max = 1.0
	add_child(_puff)
	respawn()


func respawn() -> void:
	var a := _rng.randf() * TAU
	var r := _rng.randf() * range_r * 0.7
	var x := home.x + cos(a) * r
	var z := home.z + sin(a) * r
	global_position = Vector3(x, _floor(x, z) + 0.05, z)
	_yaw = _rng.randf() * TAU
	_y = global_position.y
	velocity = Vector3.ZERO
	state = B.IDLE
	t = _rng.randf() * 3.0
	for l: Dictionary in _legs:
		l.foot = Vector3.INF


func _floor(x: float, z: float) -> float:
	var h: float = box.sector.height(x, z)
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, h + 2.2, z), Vector3(x, h - 0.5, z), 1)
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	return maxf(h, (r.position as Vector3).y) if r else h


func _go(s: B) -> void:
	state = s
	t = 0.0


func threat() -> Vector3:
	return box.rover.global_position if box.player.driving and absf(box.rover.speed) > 1.0 else box.player.global_position


func _physics_process(dt: float) -> void:
	if not box.ready_done:
		return
	var cam: Vector3 = box.cam.global_position
	var dc := cam.distance_to(global_position)
	_far = dc > (60.0 if kind == "scarab" else 150.0)
	if _far:
		_acc = 0.0
		return
	# Lontano dalla camera ragiona un fotogramma su tre.
	_acc += dt
	if dc > 35.0 and Engine.get_physics_frames() % 3 != get_instance_id() % 3:
		return
	dt = _acc
	_acc = 0.0
	t += dt
	_clock += dt
	_cool = maxf(0.0, _cool - dt)
	provoked = maxf(0.0, provoked - dt * 0.12)
	if kind == "scarab":
		_scarab(dt)
	else:
		_sferza(dt)
	_move(dt)


func _pick(r: float) -> void:
	for i in 6:
		var a := _rng.randf() * TAU
		var d := sqrt(_rng.randf()) * r
		var g := home + Vector3(cos(a) * d, 0, sin(a) * d)
		if box.sector.normal(g.x, g.z, 0.6).y > 0.78:
			_goal = g
			return
	_goal = home


func _worm_near() -> bool:
	return box.worm.visible and box.worm.nearest(global_position, 0.0, 100.0).y < 55.0


## Scarabeo d'ombra: timido, cerca il lato in ombra, scappa e si interra.
func _scarab(dt: float) -> void:
	var p := threat()
	var d := global_position.distance_to(p)
	var quiet: bool = box.player.sneak or box.player.speed < 0.3
	var danger: bool = _worm_near() or box.weather == "storm"
	var near := 2.0 if quiet else 5.0
	match state:
		B.IDLE:
			_v = 0.0
			if danger or d < near:
				_go(B.FLEE)
			elif d < near + 4.0:
				_go(B.ALERT)
			elif t > 4.0:
				_pick(range_r)
				_go(B.WANDER)
		B.WANDER:
			_v = _s.speed
			if danger or d < near:
				_go(B.FLEE)
			elif d < near + 3.0:
				_go(B.ALERT)
			elif _flat(_goal - global_position).length() < 0.3 or t > 14.0:
				_go(B.IDLE)
				t = _rng.randf() * 2.5
		B.ALERT:
			# Si ferma, si abbassa e si orienta verso chi arriva.
			_v = 0.0
			_face(_flat(p - global_position), dt, 3.0)
			_drop = lerpf(_drop, 0.35, 1.0 - exp(-8.0 * dt))
			if danger or d < near:
				_go(B.FLEE)
			elif t > 3.0 and d > near + 3.0:
				_go(B.IDLE)
		B.FLEE:
			_v = _s.fast
			_goal = global_position + _flat(global_position - p).normalized().rotated(Vector3.UP, sin(_clock * 5.0) * 0.5) * 3.0
			if t > 1.3:
				_go(B.HIDDEN)
				_puff.restart()
				_puff.emitting = true
		B.HIDDEN:
			_v = 0.0
			_drop = move_toward(_drop, 2.4, dt * 3.0)
			if t > 0.8:
				_puff.emitting = false
			_vis.visible = _drop < 2.3
			if t > 14.0 and not danger and d > near + 6.0:
				respawn()
				_vis.visible = true
				_drop = 2.2
	if state not in [B.ALERT, B.HIDDEN]:
		_drop = lerpf(_drop, 0.0, 1.0 - exp(-3.0 * dt))


## Sferza di gola: difende un territorio. Avverte sempre prima di colpire; chi si allontana e' lasciato stare.
func _sferza(dt: float) -> void:
	var p := threat()
	var to := _flat(p - global_position)
	var d := to.length()
	var foot: bool = box.player.state == Narem.S.FOOT
	var danger: bool = _worm_near() or box.weather == "storm" or (box.player.driving and d < 14.0 and absf(box.rover.speed) > 3.0)
	var edge := _flat(global_position - home).length()
	var quiet: bool = box.player.sneak
	match state:
		B.IDLE, B.WANDER:
			_v = _s.speed if state == B.WANDER else 0.0
			_drop = lerpf(_drop, 0.0, 1.0 - exp(-3.0 * dt))
			if danger:
				_go(B.FLEE)
			elif d < (8.0 if quiet else 15.0) and foot and _flat(p - home).length() < range_r + 10.0:
				_go(B.ALERT)
			elif state == B.IDLE and t > 3.5:
				_pick(range_r)
				_go(B.WANDER)
			elif state == B.WANDER and (_flat(_goal - global_position).length() < 0.8 or t > 16.0):
				_go(B.IDLE)
				t = _rng.randf() * 2.0
		B.ALERT:
			# Coda alzata, mandibole aperte, passo di lato: l'avviso dura almeno un secondo e mezzo.
			_face(to, dt, 4.0)
			_v = 0.0
			_drop = lerpf(_drop, 0.22, 1.0 - exp(-4.0 * dt))
			if danger:
				_go(B.FLEE)
			elif d > 19.0 or not foot or _flat(p - home).length() > range_r + 14.0:
				_go(B.IDLE)
			elif t > 1.6 and _cool <= 0.0 and (d < 5.5 or (t > 6.0 and d < 9.0) or provoked > 0.5):
				_go(B.LUNGE)
				_hitdone = false
		B.LUNGE:
			_face(to, dt, 5.0 if t < 0.55 else 1.2)
			if t < 0.55:
				_v = 0.0
				_drop = lerpf(_drop, 0.45, 1.0 - exp(-14.0 * dt))
			else:
				_drop = lerpf(_drop, 0.05, 1.0 - exp(-20.0 * dt))
				_v = _s.fast * 1.25 if d > 1.1 else 0.5
				_goal = p
				if d < 1.35 and foot and not _hitdone and _fwd().dot(to.normalized()) > 0.6:
					_hitdone = true
					bit.emit(self)
					box.hurt(0.26, _fwd() * 5.0)
				if t > 1.25 or _hitdone and t > 0.9:
					_cool = 3.4
					_go(B.RECOVER)
		B.RECOVER:
			# Arretra fuori portata: qui si puo' scappare.
			_face(to, dt, 3.0)
			_v = -1.3 if t < 1.3 else 0.0
			_drop = lerpf(_drop, 0.1, 1.0 - exp(-4.0 * dt))
			if t > 2.0:
				_go(B.ALERT if d < 15.0 and foot else B.IDLE)
		B.FLEE:
			_v = _s.fast * 0.8
			_goal = home
			if edge < 1.6:
				_go(B.HIDDEN)
			elif t > 9.0:
				_go(B.IDLE)
		B.HIDDEN:
			_v = 0.0
			_drop = lerpf(_drop, 0.62, 1.0 - exp(-3.0 * dt))
			if t > 10.0 and not danger:
				_go(B.IDLE)


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


func _fwd() -> Vector3:
	return Vector3(sin(_yaw), 0, cos(_yaw))


func _face(to: Vector3, dt: float, rate: float) -> void:
	if to.length() > 0.1:
		_yaw += clampf(wrapf(atan2(to.x, to.z) - _yaw, -PI, PI), -rate * dt, rate * dt)


func _move(dt: float) -> void:
	var dir := _fwd()
	if state in [B.WANDER, B.FLEE]:
		_face(_flat(_goal - global_position), dt, 2.2 if state == B.WANDER else 7.0)
	var hv := _flat(velocity).lerp(dir * _v, 1.0 - exp(-7.0 * dt))
	velocity = Vector3(hv.x, velocity.y - 18.0 * dt if not is_on_floor() else 0.0, hv.z)
	if hv.length() > 0.02 or not is_on_floor():
		# Il ramo a frequenza ridotta copre piu' tempo con un solo spostamento.
		var k := dt * Engine.physics_ticks_per_second
		velocity.x *= k
		velocity.z *= k
		move_and_slide()
		velocity.x /= k
		velocity.z /= k
		if is_on_wall() and state == B.WANDER:
			_pick(range_r)
	var g: float = box.sector.height(global_position.x, global_position.z)
	if global_position.y < g - 0.3:
		global_position.y = g + 0.05


func _process(dt: float) -> void:
	_vis.visible = not _far and _drop < 2.3
	for l: Dictionary in _legs:
		l.a.visible = _vis.visible
		l.b.visible = _vis.visible
	if not _vis.visible or not box.ready_done:
		return
	var p := global_position
	_y = lerpf(_y, p.y, 1.0 - exp(-12.0 * dt)) if absf(_y - p.y) < 1.0 else p.y
	# Assetto dai piedi piantati: il corpo si inclina con il terreno e respira.
	var n := get_floor_normal() if is_on_floor() else Vector3.UP
	_up = _up.lerp(n, 1.0 - exp(-7.0 * dt)).normalized()
	var f := (_fwd() - _up * _fwd().dot(_up)).normalized()
	var b := Basis(_up.cross(f).normalized(), _up, f)
	var hh: float = _s.hip * (1.0 - _drop)
	var bob: float = sin(_clock * 2.1) * 0.012 * _s.hip + sin(_clock * (18.0 if kind == "scarab" else 11.0)) * 0.02 * _s.hip * clampf(_flat(velocity).length() / float(_s.fast), 0.0, 1.0)
	_vis.global_transform = Transform3D(b, Vector3(p.x, _y, p.z) + _up * (hh + bob))
	_step(dt, b)
	if kind == "sferza":
		_expr(dt)


func _expr(dt: float) -> void:
	var arm := 1.0 if state in [B.ALERT, B.LUNGE] else 0.0
	_ar = lerpf(_ar, arm, 1.0 - exp(-6.0 * dt))
	var to := _flat(threat() - global_position)
	var a := clampf(wrapf(atan2(to.x, to.z) - _yaw, -PI, PI), -0.7, 0.7) if arm > 0.5 else sin(_clock * 0.6) * 0.35
	_hd = lerpf(_hd, a, 1.0 - exp(-5.0 * dt))
	_head.rotation = Vector3(-0.15 * _ar + 0.05 * sin(_clock * 1.3), _hd, 0)
	var open := 0.05 + 0.30 * _ar + (0.06 * sin(_clock * 23.0) * _ar)
	_jaw[0].rotation.y = open
	_jaw[1].rotation.y = -open
	_abd.rotation = Vector3(0.10 + 0.20 * _ar, -_hd * 0.25, 0)
	for i in _tail.size():
		var lash := sin(_clock * (2.0 + 6.0 * _ar) - i * 0.7) * (0.10 + 0.07 * _ar)
		_tail[i].rotation = Vector3(0.20 + 0.24 * _ar, lash, 0)


var _ar := 0.0
var _hd := 0.0


func _step(dt: float, b: Basis) -> void:
	var v := _flat(velocity)
	var sp := v.length()
	var dur: float = clampf(0.20 if kind == "sferza" else 0.13, 0.05, 0.16 + 0.10 / maxf(sp, 0.4))
	if kind == "sferza":
		dur = lerpf(0.26, 0.12, clampf(sp / 5.0, 0.0, 1.0))
	else:
		dur = lerpf(0.16, 0.05, clampf(sp / 2.0, 0.0, 1.0))
	var swing := [0, 0]
	for l: Dictionary in _legs:
		if l.u < 1.0:
			swing[l.grp] += 1
	var o := Vector3(global_position.x, 0, global_position.z)
	var yb := Basis(Vector3.UP, _yaw)
	for l: Dictionary in _legs:
		var w: Vector3 = o + yb * (l.rest as Vector3)
		if l.foot == Vector3.INF:
			w.y = _floor(w.x, w.z)
			l.foot = w
		var e := _flat((l.foot as Vector3) - w).length()
		if l.u >= 1.0 and swing[1 - int(l.grp)] == 0 and e > float(_s.step) * (0.45 if sp < 0.05 else 1.0) or (l.u >= 1.0 and e > float(_s.step) * 3.2):
			var to: Vector3 = w + v * dur * 1.15 + v.normalized() * float(_s.step) * 0.8 * clampf(sp, 0.0, 1.0)
			to.y = _floor(to.x, to.z)
			l.from = l.foot
			l.to = to
			l.u = 0.0
			swing[l.grp] += 1
		if l.u < 1.0:
			l.u = minf(1.0, l.u + dt / dur)
			var k: float = smoothstep(0.0, 1.0, l.u)
			l.foot = (l.from as Vector3).lerp(l.to, k) + Vector3.UP * float(_s.lift) * sin(PI * l.u)
		var hip: Vector3 = _vis.global_transform * (l.hip as Vector3)
		_limb(l, hip, l.foot, b)


## Due segmenti rigidi, ginocchio verso l'alto e l'esterno.
func _limb(l: Dictionary, h: Vector3, f: Vector3, b: Basis) -> void:
	var A: float = _s.a
	var C: float = _s.b
	var d := f - h
	var L := clampf(d.length(), absf(A - C) + 0.01, (A + C) * 0.995)
	var u := d.normalized()
	var pole := b.y * 1.0 + b.x * signf((l.hip as Vector3).x) * 0.35
	pole = (pole - u * pole.dot(u)).normalized()
	var ca := clampf((A * A + L * L - C * C) / (2.0 * A * L), -1.0, 1.0)
	var k := h + u * (A * ca) + pole * (A * sqrt(1.0 - ca * ca))
	(l.a as Node3D).global_transform = _seg(h, k, pole)
	(l.b as Node3D).global_transform = _seg(k, h + u * L, pole)


func _seg(a: Vector3, b: Vector3, out: Vector3) -> Transform3D:
	var y := (a - b).normalized()
	var z := (out - y * out.dot(y)).normalized()
	return Transform3D(Basis(y.cross(z), y, z), a)