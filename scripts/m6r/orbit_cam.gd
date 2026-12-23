class_name OrbitCam
extends Node3D
## Camera orbitale con collisione, ritardo morbido e respiro di velocita'.

var box: Node
var cam: Camera3D
var yaw := 0.0
var pitch := -0.12
var _dist := 3.4
var _h := 1.5
var _focus := Vector3.ZERO
var _shake := 0.0
var _idle := 0.0
var _t := 0.0
var _kick := 0.0
var _mix := 0.0                            # 0 a piedi, 1 sul mezzo
var _pull := 1.0
var _shape := SphereShape3D.new()


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	process_priority = 10
	cam = Camera3D.new()
	cam.near = 0.08
	cam.far = 9000.0
	add_child(cam)
	cam.current = true
	_shape.radius = 0.22


func shake(a: float) -> void:
	_shake = minf(1.0, maxf(_shake, a * float(Settings.get_v("shake"))))


func snap(y: float) -> void:
	yaw = y
	pitch = -0.12
	_mix = 1.0 if _aboard() else 0.0
	_pull = 1.0
	_focus = _target()


func _target() -> Vector3:
	var a: Vector3 = box.player.get_global_transform_interpolated().origin
	return a.lerp(box.rover.get_global_transform_interpolated().origin, smoothstep(0.0, 1.0, _mix)) if _mix > 0.0 else a


func _aboard() -> bool:
	return box.player.state == Narem.S.DRIVING or (box.player.state == Narem.S.ENTERING and box.rover.occupied)


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look(-e.relative.x * 0.0024 * float(Settings.get_v("sens")), -e.relative.y * 0.0024 * float(Settings.get_v("sens")))


func _look(dx: float, dy: float) -> void:
	yaw = wrapf(yaw + dx, -PI, PI)
	pitch = clampf(pitch + (-dy if Settings.get_v("invert_y") else dy), -1.2, 0.5)
	_idle = 0.0


## Lo sguardo cede di lato quando il verme emerge vicino. Vale solo se il giocatore non sta muovendo la visuale.
func _glance() -> float:
	var w: Creature = box.worm
	var o: Vector3 = box.rover.global_position
	if not w.exposed:
		return 0.0
	var n := w.nearest(o, 0.0, 70.0)
	if n.y > 130.0:
		return 0.0
	var q := w.point(n.x) - o
	var r := wrapf(atan2(-q.x, -q.z) - box.rover.rotation.y, -PI, PI)
	return clampf(r, -0.85, 0.85) if absf(r) < 2.4 else 0.0


func _process(dt: float) -> void:
	_t += dt
	var j := Input.get_vector("cam_left", "cam_right", "cam_up", "cam_down")
	if j.length() > 0.05:
		_look(-j.x * 2.4 * dt, -j.y * 1.7 * dt)
	_idle += dt
	_mix = move_toward(_mix, 1.0 if _aboard() else 0.0, dt / 1.5)
	var dr := _aboard()
	var rd: bool = box.player.state in [Narem.S.MOUNTING, Narem.S.RIDING, Narem.S.DISMOUNTING]
	if rd and _idle > 1.5 and box.player.state == Narem.S.RIDING:
		yaw = lerp_angle(yaw, box.worm.yaw + PI, 1.0 - exp(-1.1 * dt))
		pitch = lerpf(pitch, -0.20, 1.0 - exp(-0.8 * dt))
	var sp: float = absf(box.rover.speed) if dr else 0.0
	if dr and _idle > 1.2 and sp > 2.0:
		yaw = lerp_angle(yaw, box.rover.rotation.y + _glance(), 1.0 - exp(-2.0 * dt))
		pitch = lerpf(pitch, -0.16, 1.0 - exp(-1.0 * dt))
	_dist = lerpf(_dist, 11.5 + box.worm.speed * 0.15 if rd else 6.6 + sp * 0.07 if dr else 3.3 + box.player.speed * 0.12, 1.0 - exp(-3.0 * dt))
	_h = lerpf(_h, 2.6 if rd else 1.75 if dr else 1.48, 1.0 - exp(-4.0 * dt))
	var tg := _target()
	_focus = tg if _focus.distance_to(tg) > 20.0 else Vector3(tg.x, lerpf(_focus.y, tg.y, 1.0 - exp(-14.0 * dt)), tg.z)
	var b := Basis.from_euler(Vector3(pitch, yaw, 0))
	var pivot := _focus + Vector3.UP * _h + b.x * 0.35 * (1.0 - _mix)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _shape
	q.collision_mask = 1 | (0 if rd else 8) | (0 if box.player.driving else 32)
	var sp3 := get_world_3d().direct_space_state
	# Prima lo scarto della spalla, poi il braccio: il perno stesso non deve finire in un muro.
	var core := _focus + Vector3.UP * _h
	q.transform = Transform3D(Basis.IDENTITY, core)
	q.motion = pivot - core
	pivot = core + (pivot - core) * sp3.cast_motion(q)[0]
	q.transform = Transform3D(Basis.IDENTITY, pivot)
	q.motion = b.z * _dist
	var hit: float = sp3.cast_motion(q)[0]
	_pull = hit if hit < _pull else lerpf(_pull, hit, 1.0 - exp(-3.5 * dt))
	var p := pivot + b.z * _dist * maxf(_pull, 0.03)
	# Troppo vicina: il corpo lascia libera la vista invece di essere attraversato.
	box.player.body.visible = p.distance_to(core) > 0.62
	p.y = maxf(p.y, box.sector.height(p.x, p.z) + 0.3)
	global_transform = Transform3D(b, p)
	_shake = maxf(0.0, _shake - dt * 0.9)
	var a := _shake * _shake * 0.35
	cam.h_offset = a * sin(_t * 37.0)
	cam.v_offset = a * sin(_t * 49.0 + 1.0)
	_kick = lerpf(_kick, clampf(sp / 17.0, 0, 1) * 8.0 + clampf(box.player.speed / 5.0, 0, 1) * 2.0, 1.0 - exp(-2.0 * dt))
	cam.fov = 58.0 + _kick