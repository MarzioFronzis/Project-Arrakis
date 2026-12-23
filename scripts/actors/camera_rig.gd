class_name CameraRig
extends Node3D
## Camera orbitale con collisione; distanze diverse per piedi, guida, cavalcata; modalita' cinematica.

const DIST := {"foot": 4.8, "drive": 9.5, "ride": 25.0}
const HEIGHT := {"foot": 1.65, "drive": 2.3, "ride": 5.0}

var world: World
var cam: Camera3D
var yaw := 0.0
var pitch := -0.18
var cinematic := false
var _dist := 4.8
var _h := 1.65
var _focus := Vector3.ZERO
var _shake := 0.0
var _idle := 0.0
var _fov_kick := 0.0
var _t := 0.0
var _shape := SphereShape3D.new()


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam = Camera3D.new()
	cam.far = 3200.0
	cam.near = 0.12
	add_child(cam)
	cam.current = true
	_shape.radius = 0.3


func kind() -> String:
	match world.player.mode:
		Player.Mode.DRIVING: return "drive"
		Player.Mode.RIDING, Player.Mode.MOUNTING, Player.Mode.DISMOUNTING: return "ride"
	return "foot"


func shake(a: float) -> void:
	_shake = minf(1.5, maxf(_shake, a) * float(Settings.get_v("shake")))


func snap(y: float) -> void:
	yaw = y
	pitch = -0.18
	_focus = _target()
	var k := kind()
	_dist = DIST[k]
	_h = HEIGHT[k]


func _target() -> Vector3:
	match world.player.mode:
		Player.Mode.DRIVING: return world.vehicle.get_global_transform_interpolated().origin
		Player.Mode.RIDING, Player.Mode.MOUNTING, Player.Mode.DISMOUNTING: return world.player.global_position
	return world.player.get_global_transform_interpolated().origin


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not cinematic:
		var s := 0.0026 * float(Settings.get_v("sens"))
		_look(-e.relative.x * s, -e.relative.y * s)


func _look(dx: float, dy: float) -> void:
	yaw = wrapf(yaw + dx, -PI, PI)
	pitch = clampf(pitch + (-dy if Settings.get_v("invert_y") else dy), -1.2, 0.55)
	_idle = 0.0


func _process(dt: float) -> void:
	_t += dt
	var j := Input.get_vector("cam_left", "cam_right", "cam_up", "cam_down")
	if j.length() > 0.05 and not cinematic:
		_look(-j.x * 2.6 * dt * float(Settings.get_v("sens")), -j.y * 1.9 * dt * float(Settings.get_v("sens")))
	_idle += dt
	_shake = maxf(0.0, _shake - dt * 1.1)
	var sh := Vector3(sin(_t * 41.0), sin(_t * 53.0 + 1.0), sin(_t * 47.0 + 2.0)) * _shake * _shake * 0.22
	cam.h_offset = sh.x
	cam.v_offset = sh.y
	if cinematic:
		return
	var k := kind()
	# Riallineamento dolce dietro al mezzo o al verme quando il mouse e' fermo.
	if _idle > 1.4 and k != "foot":
		var ty: float = world.vehicle.rotation.y if k == "drive" else world.worm.yaw
		var sp: float = absf(world.vehicle.speed) if k == "drive" else world.worm.speed
		if sp > 3.0:
			yaw = lerp_angle(yaw, ty, 1.0 - exp(-(1.8 if k == "drive" else 0.8) * dt))
			pitch = lerpf(pitch, -0.20 if k == "drive" else -0.24, 1.0 - exp(-1.0 * dt))
	_dist = lerpf(_dist, DIST[k], 1.0 - exp(-2.6 * dt))
	_h = lerpf(_h, HEIGHT[k], 1.0 - exp(-3.0 * dt))
	var tg := _target()
	var rate: float = {"foot": 22.0, "drive": 16.0, "ride": 5.0}[k]
	if _focus.distance_to(tg) > 40.0:
		_focus = tg
	_focus = _focus.lerp(tg, 1.0 - exp(-rate * dt))
	var pivot := _focus + Vector3.UP * _h
	var b := Basis.from_euler(Vector3(pitch, yaw, 0))
	var want := b.z * _dist
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _shape
	q.transform = Transform3D(Basis.IDENTITY, pivot)
	q.motion = want
	q.collision_mask = 1
	var hit := get_world_3d().direct_space_state.cast_motion(q)
	var fr: float = hit[0] if hit.size() > 0 else 1.0
	var p := pivot + want * clampf(fr, 0.06, 1.0)
	p.y = maxf(p.y, world.field.height(p.x, p.z) + 0.45)
	global_transform = Transform3D(b, p)
	var boost := 0.0
	if k == "drive":
		boost = clampf(absf(world.vehicle.speed) / 22.0, 0, 1) * 7.0
	elif k == "ride":
		boost = clampf((world.worm.speed - 10.0) / 14.0, 0, 1) * 6.0
	_fov_kick = lerpf(_fov_kick, boost, 1.0 - exp(-2.0 * dt))
	cam.fov = float(Settings.get_v("fov")) + _fov_kick


func cine(from: Vector3, look: Vector3, fov := 50.0) -> void:
	from.y = maxf(from.y, world.field.height(from.x, from.z) + 0.6)
	global_transform = Transform3D(Basis.looking_at(look - from), from)
	cam.fov = fov
