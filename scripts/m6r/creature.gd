class_name Creature
extends Node3D
## Verme M6R: corpo unico deformato da 40 ossa lungo un percorso, con quota ricavata dal terreno.
## In M6R-A attraversa soltanto il corridoio fra le dune: percezione e caccia appartengono a M6R-B.

const LENGTH := 118.0
const BONES := 40
const STEP := LENGTH / BONES
const SPEED := 13.0

var box: Node
var active := false
var head := 0.0
var wait := 22.0
var _curve := Curve3D.new()
var _total := 0.0
var _sk: Skeleton3D
var _rest: Array[Transform3D] = []
var _mesh: MeshInstance3D
var _dust: Array[CPUParticles3D] = []
var _dir := 1
var _prox: Array[AnimatableBody3D] = []


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var m: Node3D = (load("res://assets/m6r/worm/worm.glb") as PackedScene).instantiate()
	add_child(m)
	_sk = m.find_children("*", "Skeleton3D", true, false)[0]
	_mesh = m.find_children("*", "MeshInstance3D", true, false)[0]
	_mesh.material_override = Fx.baked("worm/worm")
	_mesh.custom_aabb = AABB(Vector3(-400, -60, -400), Vector3(800, 160, 800))
	for i in BONES:
		var r := _sk.get_bone_global_rest(i)
		_rest.append(Transform3D(r.basis, Vector3.ZERO))
	_route()
	for i in 5:
		var d := Fx.dust(70 if i == 0 else 44, 3.8, 5.0, 13.0, 0.75, 3.0)
		d.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		d.emission_box_extents = Vector3(5.5, 0.4, 3.0 if i == 0 else 9.0)
		d.direction = Vector3(0, 1, 0)
		d.spread = 55.0
		d.initial_velocity_min = 1.5
		d.initial_velocity_max = 7.0 if i == 0 else 4.0
		d.gravity = Vector3(0.8, -1.6, 0.3)
		add_child(d)
		_dust.append(d)
	visible = false
	# Sagome solide lungo la schiena, attive soltanto dove il corpo emerge.
	for i in 20:
		var b := AnimatableBody3D.new()
		b.sync_to_physics = false
		b.collision_layer = 0
		b.collision_mask = 0
		b.top_level = true
		var c := CollisionShape3D.new()
		var s := CapsuleShape3D.new()
		s.radius = 4.6
		s.height = 12.0
		c.shape = s
		c.rotation.x = PI / 2
		b.add_child(c)
		add_child(b)
		_prox.append(b)


func _physics_process(_dt: float) -> void:
	for i in _prox.size():
		var d := head - (i * 2 + 1) * STEP
		var on := active and profile(d) > -5.2
		_prox[i].collision_layer = 8 if on else 0
		if on:
			var p := point(d)
			_prox[i].global_transform = Transform3D(Basis.looking_at(point(d + 3.0) - p), p)
	if active:
		_push(box.rover if box.player.state == Narem.S.DRIVING else box.player)


func _route() -> void:
	_curve.clear_points()
	_curve.bake_interval = 1.0
	var pts := PackedVector3Array()
	for i in range(-6, 7):
		var x := i * 46.0 * _dir
		pts.append(Vector3(x, 0, 62.0 + 16.0 * sin(x / 95.0) + 6.0 * sin(x / 31.0)))
	for i in pts.size():
		var t := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]) / 6.0
		_curve.add_point(pts[i], -t, t)
	_total = _curve.get_baked_length()


## Quota dell'asse rispetto al suolo: sepolto, dorso in superficie, un'emersione alta a meta' corsa.
func profile(d: float) -> float:
	var h := -8.6
	h += 9.2 * exp(-pow((d - 165.0) / 34.0, 2.0))
	h += 10.4 * exp(-pow((d - 292.0) / 30.0, 2.0))
	h += 8.6 * exp(-pow((d - 405.0) / 36.0, 2.0))
	return h


func ground(p: Vector3) -> float:
	var s: Sector = box.sector
	return (s.height(p.x, p.z) * 2.0 + s.height(p.x + 7, p.z) + s.height(p.x - 7, p.z) + s.height(p.x, p.z + 7) + s.height(p.x, p.z - 7)) / 6.0


func point(d: float) -> Vector3:
	var p := _curve.sample_baked(clampf(d, 0.0, _total), true)
	if d < 0.0:
		p += (_curve.sample_baked(0.0) - _curve.sample_baked(4.0)).normalized() * -d
	elif d > _total:
		p += (_curve.sample_baked(_total) - _curve.sample_baked(_total - 4.0)).normalized() * (d - _total)
	p.y = ground(p) + profile(d)
	return p


func call_pass() -> void:
	if not active:
		wait = 0.0


func _process(dt: float) -> void:
	if not active:
		wait -= dt
		if wait <= 0.0:
			_dir = -_dir
			_route()
			active = true
			head = 0.0
			visible = true
		return
	head += SPEED * dt
	pose()
	if head > _total + LENGTH * 0.4:
		active = false
		visible = false
		wait = 40.0
		for m: ShaderMaterial in box.sector.sand:
			m.set_shader_parameter("trail_n", 0)
		for d in _dust:
			d.emitting = false


## Dispone ossa, rialzo della sabbia e polvere per la posizione corrente della testa.
func pose() -> void:
	var prev := point(head + 2.0)
	var inv := _sk.global_transform.affine_inverse()
	for i in BONES:
		var d := head - i * STEP
		var p := point(d)
		var f := (prev - point(d - 2.0)).normalized()
		prev = point(d - STEP + 2.0)
		# Ondeggiamento lento e torsione: massa viva, non un tubo su rotaia.
		var ph := d * 0.055 + head * 0.02
		var r := Vector3.UP.cross(f).normalized()
		p += r * 0.9 * sin(ph) * clampf(i / 6.0, 0.0, 1.0)
		var up := f.cross(r).normalized().rotated(f, 0.16 * sin(d * 0.045 + 1.0))
		r = up.cross(f)
		_sk.set_bone_global_pose(i, inv * Transform3D(Basis(r, up, f), p) * _rest[i])
	var tr := PackedVector4Array()
	for i in 24:
		var d := head + 9.0 - i * 6.2
		var p := point(d)
		var pr := profile(d)
		var up := remap(clampf(pr, -8.6, -4.5), -8.6, -4.5, 1.1, 2.7) if pr < -4.5 else 1.7
		up *= clampf(i / 2.5, 0.05, 1.0)
		if d < head - LENGTH:
			up = -0.45
		tr.append(Vector4(p.x, p.z, up, 7.4 if pr < -4.5 else 8.6))
	for m: ShaderMaterial in box.sector.sand:
		m.set_shader_parameter("trail", tr)
		m.set_shader_parameter("trail_n", 24)
	for i in 5:
		var d := head - 3.0 - i * 24.0
		var p := point(d)
		var g := ground(p)
		var q := point(d + 3.0) - p
		_dust[i].global_position = Vector3(p.x, g + 0.6, p.z)
		_dust[i].rotation.y = atan2(q.x, q.z)
		_dust[i].emitting = profile(d) > -8.0 and d > 5.0 and d < _total
	var cp: Vector3 = box.cam.global_position
	var near := INF
	for i in range(0, 40, 4):
		near = minf(near, point(head - i * STEP).distance_to(cp))
	if active:
		box.cam.shake(clampf(0.42 - near / 220.0, 0.0, 0.38))


## Chi si trova sul percorso viene scostato, senza danni: in questa prova non c'e' combattimento.
func _push(o: Node3D) -> void:
	for i in range(0, 40, 2):
		var d := head - i * STEP
		if profile(d) < -6.0:
			continue
		var b := point(d)
		var k := Vector3(o.global_position.x - b.x, 0, o.global_position.z - b.z)
		if k.length() < 8.0 and absf(o.global_position.y - b.y) < 9.0:
			# Spinta come velocita': la risolve move_and_slide contro terreno e ostacoli.
			o.shove = k.normalized() * minf((8.0 - k.length()) * 5.0, 14.0)
			return