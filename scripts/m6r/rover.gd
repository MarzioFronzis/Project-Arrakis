class_name Rover
extends CharacterBody3D
## Mezzo M6R: guida arcade con massa percepibile, deriva lieve, sospensioni visive e tracce sulla sabbia.

const MAX := 15.0
const REVERSE := 5.0
const GRAVITY := 20.0
const TRACK := 1.06
const BASE := 1.52
const RADIUS := 0.575
const WHEEL := Vector3(0, 1.13, -0.235)

var box: Node
var driver: Narem
var speed := 0.0
var steer := 0.0
var accel := 0.0
var occupied := false
var shove := Vector3.ZERO
var lateral: float:
	get: return -steer * absf(speed)
var hull: AnimatableBody3D
var _lat := 0.0
var _body: Node3D
var _steer_n: Node3D
var _wheels: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _off := [0.0, 0.0, 0.0, 0.0]
var _spin := 0.0
var _up := Vector3.UP
var _pitch := 0.0
var _pitch_v := 0.0
var _roll := 0.0
var _roll_v := 0.0
var _heave := 0.0
var _heave_v := 0.0
var _last := 0.0
var _dust: Array[CPUParticles3D] = []
var _tracks: Array[Track] = []


## Solco della ruota: nastro aderente al terreno, scurito e sfumato ai bordi.
class Track extends MeshInstance3D:
	const MAXP := 160
	var pts := PackedVector3Array()
	var side := PackedVector3Array()
	var dist := PackedFloat32Array()

	func _init() -> void:
		mesh = ImmediateMesh.new()
		cast_shadow = SHADOW_CASTING_SETTING_OFF
		var m := ShaderMaterial.new()
		m.shader = load("res://assets/m6r/shaders/track.gdshader")
		material_override = m

	func push(p: Vector3, s: Vector3) -> void:
		if pts.size() > 0 and pts[-1].distance_to(p) < 0.35:
			return
		if pts.size() > 0 and pts[-1].distance_to(p) > 3.0:
			pts.clear()
			side.clear()
			dist.clear()
		dist.append(fposmod(dist[-1] + pts[-1].distance_to(p), 4000.0) if pts.size() > 0 else 0.0)
		pts.append(p)
		side.append(s)
		if pts.size() > MAXP:
			pts.remove_at(0)
			side.remove_at(0)
			dist.remove_at(0)
		if pts.size() < 3:
			return
		var im: ImmediateMesh = mesh
		im.clear_surfaces()
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var n := pts.size()
		for i in n:
			var a := clampf(i / 30.0, 0.0, 1.0)
			for k: float in [-0.21, 0.21]:
				im.surface_set_color(Color(1, 1, 1, a))
				im.surface_set_uv(Vector2(signf(k) * 0.5 + 0.5, dist[i]))
				im.surface_set_normal(Vector3.UP)
				im.surface_add_vertex(pts[i] + side[i] * k)
		im.surface_end()


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1 | 8
	floor_max_angle = deg_to_rad(48)
	floor_snap_length = 0.7
	for z: float in [-0.85, 0.85]:
		var c := CollisionShape3D.new()
		var s := SphereShape3D.new()
		s.radius = 1.05
		c.shape = s
		c.position = Vector3(0, 1.05, z)
		add_child(c)
	# Sagoma per i personaggi: cabina e ruote separate, cosi' ci si puo' accostare alla portiera.
	hull = AnimatableBody3D.new()
	hull.sync_to_physics = false
	hull.collision_layer = 32
	hull.collision_mask = 0
	add_child(hull)
	for b: Array in [[Vector3(0, 1.0, 0.1), Vector3(1.30, 1.5, 3.7)], [Vector3(-TRACK, RADIUS, -BASE), Vector3(0.42, 1.15, 1.15)], [Vector3(TRACK, RADIUS, -BASE), Vector3(0.42, 1.15, 1.15)],
			[Vector3(-TRACK, RADIUS, BASE), Vector3(0.42, 1.15, 1.15)], [Vector3(TRACK, RADIUS, BASE), Vector3(0.42, 1.15, 1.15)]]:
		var hc := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = b[1]
		hc.shape = bx
		hc.position = b[0]
		hull.add_child(hc)
	var src: Node3D = (load("res://assets/m6r/rover/rover.glb") as PackedScene).instantiate()
	var mat := Fx.baked("rover/rover")
	var parts := {}
	for m: MeshInstance3D in src.find_children("*", "MeshInstance3D", true, false):
		m.material_override = mat
		parts[String(m.name)] = m.mesh
	src.free()
	_body = Node3D.new()
	add_child(_body)
	_part(_body, parts["body"], mat).rotation.y = PI
	_steer_n = Node3D.new()
	_steer_n.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(28)), WHEEL)
	_body.add_child(_steer_n)
	# Prolunga del piantone fino alla corona, portata a distanza di braccia.
	var col := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = 0.017
	cy.bottom_radius = 0.021
	cy.radial_segments = 12
	var a0 := Vector3(0, 1.075, -0.41)
	cy.height = a0.distance_to(WHEEL)
	col.mesh = cy
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(0.16, 0.14, 0.12)
	cm.metallic = 0.6
	cm.roughness = 0.55
	col.material_override = cm
	col.transform = Transform3D(Basis(Quaternion(Vector3.UP, (WHEEL - a0).normalized())), (WHEEL + a0) * 0.5)
	_body.add_child(col)
	var sw := _part(_steer_n, parts["steer"], mat)
	sw.basis = Basis(Vector3.RIGHT, 0.0) * Basis(Vector3.UP, PI)
	for i in 4:
		var sx := -1.0 if i % 2 == 0 else 1.0
		var hub := Vector3(TRACK * sx, RADIUS, -BASE if i < 2 else BASE)
		var arm := Node3D.new()
		arm.position = hub
		_body.add_child(arm)
		_part(arm, parts["arm"], mat).rotation.y = 0.0 if sx > 0 else PI
		_arms.append(arm)
		var w := Node3D.new()
		w.position = hub
		_body.add_child(w)
		_part(w, parts["wheel"], mat).rotation.y = 0.0 if sx > 0 else PI
		_wheels.append(w)
		if i >= 2:
			var d := Fx.dust(60, 2.4, 1.4, 3.8, 0.85, 0.8)
			d.position = Vector3(TRACK * sx, 0.35, BASE + 0.5)
			d.direction = Vector3(0, 0.55, 1)
			d.spread = 24.0
			d.initial_velocity_min = 1.0
			d.initial_velocity_max = 4.2
			add_child(d)
			_dust.append(d)
			var t := Track.new()
			t.top_level = true
			add_child(t)
			_tracks.append(t)


func _part(p: Node3D, m: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	p.add_child(mi)
	return mi


## Riferimenti fissi alla cassa, interpolati come la grafica.
func cabin() -> Transform3D:
	return _body.get_global_transform_interpolated()


func marker(p: Vector3) -> Vector3:
	return _body.global_transform * p


func upright() -> bool:
	return _body.global_basis.y.y > 0.86 and is_on_floor()


## Prese sulla corona: girano col volante entro un arco comodo.
func wheel_grips() -> Dictionary:
	var c := cabin() * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(28)), WHEEL)
	var o := {}
	for s: String in ["L", "R"]:
		var k := -1.0 if s == "L" else 1.0
		var a := deg_to_rad(72.0) * k - steer * 0.55
		var p := Vector3(sin(a) * 0.175, 0.0, -cos(a) * 0.155)
		var f := Vector3(sin(a) * 0.25 - k * 0.15, 0.0, -1.0)
		o[s] = c * Body.grasp(s, p, f, Vector3.DOWN)
	return o


## Colpo del verme: il mezzo salta e si gira, chi guida resta a bordo.
func toss(dir: Vector3) -> void:
	shove = Vector3(dir.x, 0, dir.z) * 9.0 + Vector3.UP * 7.5
	speed *= 0.3
	_spin_v = 2.4 * (1.0 if randf() < 0.5 else -1.0)
	_pitch_v -= 3.0


var _spin_v := 0.0


func place(p: Vector3, yaw: float) -> void:
	global_position = p
	rotation = Vector3(0, yaw, 0)
	velocity = Vector3.ZERO
	speed = 0.0
	_lat = 0.0
	_up = box.sector.normal(p.x, p.z, 1.5)
	reset_physics_interpolation()


func _physics_process(dt: float) -> void:
	var ctl: bool = driver != null and box.controls_free()
	var th := Input.get_axis("back", "forward") if ctl else 0.0
	var st := Input.get_axis("right", "left") if ctl else 0.0
	var brake: bool = ctl and Input.is_action_pressed("jump")
	if ctl and Input.is_action_just_pressed("reset"):
		place(box.sector.at(global_position.x, global_position.z, 0.6), rotation.y)
	var ground := is_on_floor()
	if ground:
		if brake or driver == null:
			speed = move_toward(speed, 0.0, 17.0 * dt)
		elif absf(th) > 0.05:
			# La sabbia della tempesta soffoca il motore.
			var tgt: float = th * (MAX * (0.55 if box.weather == "storm" else 1.0) if th > 0 else REVERSE)
			var a := lerpf(7.5, 2.2, clampf(absf(speed) / MAX, 0, 1)) if signf(th) == signf(speed) or absf(speed) < 0.5 else 14.0
			speed = move_toward(speed, tgt, a * absf(th) * dt)
		else:
			speed = move_toward(speed, 0.0, 3.2 * dt)
		if absf(speed) > 0.5 or driver != null:
			speed -= global_basis.z.dot(get_floor_normal()) * 5.5 * dt * (1.0 if absf(speed) > 0.6 else 0.0)
	steer = move_toward(steer, st, (2.6 if absf(st) > 0.05 else 4.0) * dt)
	var sp := absf(speed)
	rotation.y += steer * lerpf(1.35, 0.72, clampf(sp / MAX, 0, 1)) * clampf(sp / 5.0, 0, 1) * signf(speed) * dt * (1.0 if ground else 0.2)
	rotation.y += _spin_v * dt
	_spin_v = move_toward(_spin_v, 0.0, 2.6 * dt)
	_lat = lerpf(_lat, steer * sp * 0.20 * (1.6 if brake else 1.0) * signf(speed), 1.0 - exp(-2.6 * dt))
	var v := -global_basis.z * speed + global_basis.x * _lat
	velocity = Vector3(v.x + shove.x, velocity.y - GRAVITY * dt if not ground else -1.0 + shove.y, v.z + shove.z)
	shove = shove.move_toward(Vector3.ZERO, 30.0 * dt)
	var vy := velocity.y
	move_and_slide()
	if is_on_floor() and not ground:
		_heave_v -= clampf(-vy * 0.35, 0.0, 3.5)
		box.cam.shake(clampf(-vy * 0.05, 0.0, 0.5))
	if is_on_wall() and sp > 2.0:
		var along := Vector3(get_real_velocity().x, 0, get_real_velocity().z).dot(-global_basis.z)
		if absf(along) < sp * 0.7:
			if sp > 6.0:
				box.cam.shake(0.45)
				_pitch_v -= 1.6
			speed = along
	var p := global_position
	if absf(p.x) > 236.0 or absf(p.z) > 236.0:
		global_position = Vector3(clampf(p.x, -236.0, 236.0), p.y, clampf(p.z, -236.0, 236.0))
		speed *= 0.9
	if p.y < box.sector.height(p.x, p.z) - 2.0:
		place(box.sector.at(p.x, p.z, 0.8), rotation.y)
	_visual(dt)


func _visual(dt: float) -> void:
	var s: Sector = box.sector
	# Assetto dalle quattro impronte: niente ruote sospese o sepolte.
	var h := []
	for i in 4:
		var q: Vector3 = global_transform * Vector3(_wheels[i].position.x, 0, _wheels[i].position.z)
		h.append(s.height(q.x, q.z))
	var n := Vector3((h[0] + h[2] - h[1] - h[3]) * 0.5 / (2.0 * TRACK), 1.0, (h[0] + h[1] - h[2] - h[3]) * 0.5 / (2.0 * BASE)).normalized()
	n = global_basis * n
	_up = _up.lerp(n if is_on_floor() else Vector3.UP.lerp(_up, 0.98), 1.0 - exp(-10.0 * dt)).normalized()
	var acc := clampf((speed - _last) / dt, -20.0, 20.0)
	_last = speed
	accel = lerpf(accel, acc, 1.0 - exp(-8.0 * dt))
	# Cassa su molle smorzate: beccheggio, rollio e affondamento.
	_pitch_v += (-_pitch * 70.0 - _pitch_v * 8.5 + acc * 0.085 * 6.0) * dt
	_pitch += _pitch_v * dt
	_roll_v += (-_roll * 60.0 - _roll_v * 7.5 - steer * absf(speed) * 0.33) * dt
	_roll += _roll_v * dt
	var bump := 0.0
	for i in 4:
		bump += h[i] * 0.25
	_heave_v += (-_heave * 85.0 - _heave_v * 9.0 + sin(global_position.x * 1.7 + global_position.z * 1.3) * absf(speed) * 0.10) * dt
	_heave = clampf(_heave + _heave_v * dt, -0.16, 0.14)
	var ground_y := bump - global_position.y if is_on_floor() else 0.0
	var chassis := Basis(Quaternion(Vector3.UP, _up)) if _up.y < 0.9999 else Basis.IDENTITY
	chassis = Basis(Vector3.UP, -rotation.y) * chassis * Basis(Vector3.UP, rotation.y)
	_body.basis = chassis * Basis(Vector3.RIGHT, clampf(_pitch, -0.10, 0.10)) * Basis(Vector3.BACK, clampf(_roll, -0.10, 0.10))
	_body.position.y = clampf(ground_y, -0.6, 0.6) + _heave
	_spin -= speed * dt / RADIUS
	for i in 4:
		var hub := Vector3(_wheels[i].position.x, RADIUS, _wheels[i].position.z)
		var w := _body.global_transform * hub
		var want := clampf((s.height(w.x, w.z) + RADIUS - 0.035 - w.y) * float(is_on_floor()) - 0.12 * float(not is_on_floor()), -0.26, 0.24)
		_off[i] = lerpf(_off[i], want, 1.0 - exp(-24.0 * dt))
		var y: float = _off[i]
		_wheels[i].position.y = RADIUS + y
		_arms[i].position.y = RADIUS + y
		_arms[i].rotation.z = -y / 0.48 * signf(hub.x)
		_wheels[i].basis = Basis(Vector3.UP, steer * 0.42 if i < 2 else 0.0) * Basis(Vector3.RIGHT, _spin)
		if i < 2:
			_arms[i].rotation.y = 0.0
	_steer_n.basis = Basis(Vector3.RIGHT, deg_to_rad(28)) * Basis(Vector3.UP, steer * 0.55)
	for k in 2:
		_dust[k].emitting = is_on_floor() and absf(speed) > 2.5
		_dust[k].speed_scale = 1.0
		if is_on_floor() and absf(speed) > 0.4:
			var q := global_transform * Vector3(_wheels[k + 2].position.x, 0, BASE)
			var sd := global_basis.x
			var sl := s.normal(q.x, q.z, 0.5)
			sd = (sd - sl * sd.dot(sl)).normalized()
			_tracks[k].push(s.at(q.x, q.z, 0.035), sd)
