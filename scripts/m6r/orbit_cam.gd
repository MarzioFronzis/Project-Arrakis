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
var _shape := SphereShape3D.new()


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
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
	_focus = _target()


func _target() -> Vector3:
	return box.rover.get_global_transform_interpolated().origin if box.player.driving else box.player.get_global_transform_interpolated().origin


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look(-e.relative.x * 0.0024 * float(Settings.get_v("sens")), -e.relative.y * 0.0024 * float(Settings.get_v("sens")))


func _look(dx: float, dy: float) -> void:
	yaw = wrapf(yaw + dx, -PI, PI)
	pitch = clampf(pitch + (-dy if Settings.get_v("invert_y") else dy), -1.2, 0.5)
	_idle = 0.0


func _process(dt: float) -> void:
	_t += dt
	var j := Input.get_vector("cam_left", "cam_right", "cam_up", "cam_down")
	if j.length() > 0.05:
		_look(-j.x * 2.4 * dt, -j.y * 1.7 * dt)
	_idle += dt
	var dr: bool = box.player.driving
	var sp: float = absf(box.rover.speed) if dr else 0.0
	if dr and _idle > 1.2 and sp > 2.0:
		yaw = lerp_angle(yaw, box.rover.rotation.y, 1.0 - exp(-2.0 * dt))
		pitch = lerpf(pitch, -0.16, 1.0 - exp(-1.0 * dt))
	_dist = lerpf(_dist, 6.6 + sp * 0.07 if dr else 3.3 + box.player.speed * 0.12, 1.0 - exp(-3.0 * dt))
	_h = lerpf(_h, 1.75 if dr else 1.48, 1.0 - exp(-4.0 * dt))
	var tg := _target()
	_focus = tg if _focus.distance_to(tg) > 20.0 else Vector3(tg.x, lerpf(_focus.y, tg.y, 1.0 - exp(-14.0 * dt)), tg.z)
	var b := Basis.from_euler(Vector3(pitch, yaw, 0))
	var pivot := _focus + Vector3.UP * _h + (b.x * 0.35 if not dr else Vector3.ZERO)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _shape
	q.transform = Transform3D(Basis.IDENTITY, pivot)
	q.motion = b.z * _dist
	q.collision_mask = 1
	var hit := get_world_3d().direct_space_state.cast_motion(q)
	var p := pivot + b.z * _dist * clampf(hit[0], 0.08, 1.0)
	p.y = maxf(p.y, box.sector.height(p.x, p.z) + 0.3)
	global_transform = Transform3D(b, p)
	_shake = maxf(0.0, _shake - dt * 0.9)
	var a := _shake * _shake * 0.35
	cam.h_offset = a * sin(_t * 37.0)
	cam.v_offset = a * sin(_t * 49.0 + 1.0)
	_kick = lerpf(_kick, clampf(sp / 17.0, 0, 1) * 8.0 + clampf(box.player.speed / 5.0, 0, 1) * 2.0, 1.0 - exp(-2.0 * dt))
	cam.fov = 58.0 + _kick