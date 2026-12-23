class_name Vehicle
extends CharacterBody3D
## Mezzo a quattro ruote, controller cinematico arcade: niente rigid body, sospensioni solo visive.

const MAX_SAND := 19.0
const MAX_ROCK := 15.0
const REVERSE := -6.0
const GRAVITY := 20.0
const WHEELS := [Vector3(-1.05, 0.55, -1.35), Vector3(1.05, 0.55, -1.35), Vector3(-1.05, 0.55, 1.35), Vector3(1.05, 0.55, 1.35)]

var world: World
var driver: Player
var speed := 0.0
var steer := 0.0
var flipped := false
var flip_time := 0.0
var lateral := 0.0
var _body: Node3D
var _wheels: Array[Node3D] = []
var _spin := 0.0
var _air := 0.0
var _roll := 0.0
var _hull: MeshInstance3D
var _dust: CPUParticles3D
var _up := Vector3.UP


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1
	floor_max_angle = deg_to_rad(50)
	floor_snap_length = 0.8
	var c := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = 1.15
	c.shape = s
	c.position.y = 1.15
	add_child(c)
	_body = Node3D.new()
	add_child(_body)
	_build()
	_dust = CPUParticles3D.new()
	_dust.amount = 28
	_dust.lifetime = 1.3
	_dust.local_coords = false
	_dust.position = Vector3(0, 0.3, 1.8)
	_dust.direction = Vector3(0, 0.6, 1)
	_dust.spread = 28.0
	_dust.initial_velocity_min = 1.5
	_dust.initial_velocity_max = 4.0
	_dust.gravity = Vector3(0, -0.6, 0)
	_dust.scale_amount_min = 0.6
	_dust.scale_amount_max = 1.8
	_dust.mesh = World.puff_mesh()
	_dust.color_ramp = World.puff_ramp(0.35)
	_dust.emitting = false
	add_child(_dust)


func _build() -> void:
	var k := MeshKit.new()
	var hull := Color("#8c5a35")
	var dark := Mats.INDUSTRY.lightened(0.08)
	# Scafo basso a cuneo con centina e vela parasole: silhouette propria.
	k.loft("metal", [_sec(-2.35, 0.35, 0.62, 0.80), _sec(-1.5, 0.72, 0.52, 1.02), _sec(-0.5, 0.86, 0.48, 1.10), _sec(0.9, 0.86, 0.48, 1.12), _sec(1.9, 0.62, 0.60, 1.22), _sec(2.2, 0.45, 0.75, 1.10)], hull, false)
	k.box("metal", Vector3(0, 1.13, 0.05), Vector3(1.25, 0.12, 1.5), dark)
	k.box("cloth", Vector3(0, 1.26, 0.38), Vector3(0.9, 0.18, 0.55), Color("#5b3a28"))
	k.box("cloth", Vector3(0, 1.62, 0.70), Vector3(0.85, 0.62, 0.14), Color("#5b3a28"), Vector2(0.85, 0.7))
	k.box("metal", Vector3(0, 1.35, -0.62), Vector3(1.0, 0.30, 0.14), dark, Vector2(0.8, 1))
	k.box("glow", Vector3(0, 1.42, -0.545), Vector3(0.5, 0.06, 0.02), Color("#e8a552"))
	for x: float in [-0.74, 0.74]:
		k.tube("metal", Vector3(x, 1.05, 0.95), Vector3(x * 0.92, 2.55, 0.75), 0.05, 0.04, dark, 6)
		k.tube("metal", Vector3(x, 1.05, -0.75), Vector3(x * 0.92, 2.45, -0.35), 0.045, 0.04, dark, 6)
		k.box("metal", Vector3(x * 0.62, 0.86, -2.12), Vector3(0.24, 0.13, 0.10), Color("#f4dca4"))
		k.column("metal", Vector3(x * 0.9, 1.05, 1.45), [[0, 0.21, 0.42], [0.5, 0.21, 0.42], [0.58, 0.1, 0.3]], Color("#6f7a78"), 8)
	k.quad("cloth", Vector3(-0.78, 2.47, -0.6), Vector3(0.78, 2.47, -0.6), Vector3(0.82, 2.60, 1.35), Vector3(-0.82, 2.60, 1.35), Vector3.UP, Mats.SAND)
	k.quad("cloth", Vector3(-0.78, 2.44, -0.6), Vector3(0.78, 2.44, -0.6), Vector3(0.82, 2.57, 1.35), Vector3(-0.82, 2.57, 1.35), Vector3.DOWN, Mats.SAND_DARK.darkened(0.3))
	for q: Vector3 in WHEELS:
		k.tube("metal", Vector3(signf(q.x) * 0.5, 0.75, q.z), Vector3(q.x, 0.58, q.z), 0.07, 0.07, dark, 6)
	_hull = k.instance()
	_body.add_child(_hull)
	var st := Node3D.new()
	k = MeshKit.new()
	k.tube("metal", Vector3(-0.2, 0, 0), Vector3(0.2, 0, 0), 0.03, 0.03, Color("#222222"), 6)
	st.add_child(k.instance())
	st.position = Vector3(0, 1.68, -0.42)
	_body.add_child(st)
	for q: Vector3 in WHEELS:
		var w := Node3D.new()
		w.position = q
		k = MeshKit.new()
		var sx := signf(q.x)
		k.xf = Transform3D(Basis(Vector3.BACK, PI / 2), Vector3.ZERO)
		k.column("metal", Vector3.ZERO, [[-0.23, 0.42, 0.42], [-0.17, 0.56, 0.56], [0.17, 0.56, 0.56], [0.23, 0.42, 0.42]], Color("#2b2826"), 14)
		k.column("metal", Vector3.ZERO, [[-0.25, 0.22, 0.22], [0.25, 0.22, 0.22]], Color("#8a7a5e"), 6, false)
		for i in 7:
			var a := TAU * i / 7.0
			k.box("metal", Vector3(cos(a) * 0.56, 0, sin(a) * 0.56), Vector3(0.09, 0.44, 0.12), Color("#3b3632"), Vector2.ONE, -a)
		w.add_child(k.instance())
		w.set_meta("side", sx)
		_body.add_child(w)
		_wheels.append(w)


func _sec(z: float, hw: float, y0: float, y1: float) -> PackedVector3Array:
	return PackedVector3Array([Vector3(-hw * 0.7, y0, z), Vector3(hw * 0.7, y0, z), Vector3(hw, lerpf(y0, y1, 0.55), z), Vector3(hw * 0.75, y1, z), Vector3(-hw * 0.75, y1, z), Vector3(-hw, lerpf(y0, y1, 0.55), z)])


func seat() -> Transform3D:
	return _body.get_global_transform_interpolated() * Transform3D(Basis.IDENTITY, Vector3(0, 0.42, 0.40))


func can_enter() -> bool:
	return driver == null and not flipped


func enter(p: Player) -> void:
	driver = p
	p.set_mode(Player.Mode.DRIVING)
	Audio.play("engine_start", -6.0)


## Cerca un punto libero accanto al mezzo; restituisce false se troppo veloce.
func exit() -> bool:
	if driver == null or absf(speed) > 4.0:
		return false
	var p := driver
	var sp := get_world_3d().direct_space_state
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.7
	var spot := global_position + Vector3.UP * 2.8
	for o: Vector3 in [Vector3(-2.2, 0, 0), Vector3(2.2, 0, 0), Vector3(0, 0, 3.2), Vector3(0, 0, -3.4)]:
		var c := global_position + global_basis * o
		c.y = world.field.height(c.x, c.z) + 0.15
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = cap
		q.transform = Transform3D(Basis.IDENTITY, c + Vector3.UP * 1.15)
		q.collision_mask = 1 | 4
		if sp.intersect_shape(q, 1).is_empty() and world.field.normal(c.x, c.z).y > 0.72:
			spot = c
			break
	speed = 0.0
	driver = null
	p.set_mode(Player.Mode.FOOT)
	p.teleport(spot, rotation.y)
	Audio.play("engine_stop", -8.0)
	return true


func place(p: Vector3, y: float) -> void:
	global_position = p
	rotation = Vector3(0, y, 0)
	velocity = Vector3.ZERO
	speed = 0.0
	lateral = 0.0
	flipped = false
	flip_time = 0.0
	_roll = 0.0
	_up = world.field.normal(p.x, p.z)
	reset_physics_interpolation()


## Raddrizza il mezzo su terreno sicuro vicino, conservando la direzione.
func reset() -> void:
	var p := global_position
	for i in 24:
		var r := i * 0.9
		var c := p + Vector3(cos(i * 2.4) * r, 0, sin(i * 2.4) * r)
		if world.field.normal(c.x, c.z, 2.0).y > 0.86 and world.field.inside(c.x, c.z, 6.0) and _free(c):
			p = c
			break
	place(world.field.at(p.x, p.z, 0.3), rotation.y)
	Audio.play("clank", -6.0)


func _free(c: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = 1.6
	q.shape = s
	q.transform = Transform3D(Basis.IDENTITY, world.field.at(c.x, c.z, 2.6))
	q.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func flip(dir := 1.0) -> void:
	if flipped:
		return
	flipped = true
	flip_time = 0.0
	_roll = 0.01 * dir
	speed *= 0.3
	Audio.play_at("clank", global_position)


func _physics_process(dt: float) -> void:
	var ctl := driver != null and driver.mode == Player.Mode.DRIVING and not world.ui_blocked()
	if not world.streamer.collider_ready(global_position):
		velocity = Vector3.ZERO
		speed = move_toward(speed, 0.0, 30.0 * dt)
		return
	var th := Input.get_axis("back", "forward") if ctl else 0.0
	var st := Input.get_axis("right", "left") if ctl else 0.0
	var brake := ctl and Input.is_action_pressed("jump")
	if ctl and Input.is_action_just_pressed("reset"):
		reset()
	if flipped:
		th = 0.0
		st = 0.0
		flip_time += dt
		if flip_time > 3.5:
			reset()
	var rock := world.field.on_rock(global_position)
	var top := MAX_ROCK if rock else MAX_SAND
	var grounded := is_on_floor()
	# Il chunk davanti non e' pronto: rallenta prima del bordo.
	var ahead := global_position + velocity * 1.1
	if absf(speed) > 6.0 and not world.streamer.collider_ready(ahead):
		top = 6.0
	if grounded:
		if brake:
			speed = move_toward(speed, 0.0, 26.0 * dt)
		elif absf(th) > 0.05:
			var tgt := th * (top if th > 0 else -REVERSE)
			var a := 9.0 if signf(th) == signf(speed) or absf(speed) < 0.5 else 22.0
			speed = move_toward(speed, tgt, a * absf(th) * dt)
		else:
			speed = move_toward(speed, 0.0, 5.5 * dt)
		var slope := (global_basis.z).dot(get_floor_normal())
		speed -= slope * 7.0 * dt if absf(speed) > 0.6 else 0.0
	steer = move_toward(steer, st, 4.5 * dt)
	var sp := absf(speed)
	var rate := lerpf(1.9, 0.95, clampf(sp / MAX_SAND, 0, 1)) * clampf(sp / 4.0, 0, 1) * signf(speed)
	rotation.y += steer * rate * dt * (1.0 if grounded else 0.35)
	# Deriva laterale: piu' ampia sulla sabbia.
	lateral = lerpf(lateral, steer * sp * (0.06 if rock else 0.17) * signf(speed), 1.0 - exp(-4.0 * dt))
	var fwd := -global_basis.z
	var v := fwd * speed + global_basis.x * lateral
	var vy := velocity.y
	velocity = Vector3(v.x, vy, v.z)
	if grounded:
		_air = 0.0
	else:
		_air += dt
		velocity.y -= GRAVITY * dt
	var before := velocity
	move_and_slide()
	if get_slide_collision_count() > 0:
		var real := Vector3(get_real_velocity().x, 0, get_real_velocity().z)
		var along := real.dot(fwd)
		if is_on_wall() and absf(speed) > 3.0 and absf(along) < absf(speed) * 0.6:
			if absf(speed) > 9.0:
				Audio.play_at("clank", global_position)
				world.camera.shake(0.5)
			speed = along
	if is_on_floor() and _air > 0.5 and before.y < -9.0:
		world.camera.shake(0.45)
		Audio.play_at("clank", global_position, -6.0, 0.7)
	# Ribaltamento: pendenza laterale estrema in curva.
	var n := world.field.normal(global_position.x, global_position.z, 1.6)
	if grounded and absf(n.dot(global_basis.x)) > 0.66:
		flip(signf(n.dot(global_basis.x)))
	if absf(global_position.x) > TerrainField.HALF - 60 or absf(global_position.z) > TerrainField.HALF - 60 or global_position.y < world.field.height_v(global_position) - 3.0:
		var c := global_position.limit_length(TerrainField.EDGE - 20)
		place(world.field.at(c.x, c.z, 0.5), rotation.y)
	_visual(dt, n)
	if driver and driver.mode == Player.Mode.DRIVING:
		Audio.loop("engine_loop", 0.16 + 0.24 * clampf(sp / MAX_SAND, 0, 1), 0.7 + sp / MAX_SAND * 0.9 + absf(th) * 0.12)
	else:
		Audio.loop("engine_loop", 0.0)


func _process(_dt: float) -> void:
	if driver and driver.mode == Player.Mode.DRIVING:
		driver.global_transform = seat()


func _visual(dt: float, n: Vector3) -> void:
	_up = _up.lerp(n if is_on_floor() else _up, 1.0 - exp(-9.0 * dt)).normalized()
	if flipped:
		_roll = move_toward(_roll, signf(_roll) * 2.7, 3.2 * dt)
	else:
		_roll = lerpf(_roll, steer * clampf(absf(speed) / 18.0, 0, 1) * 0.07, 1.0 - exp(-6.0 * dt))
	var lu := global_basis.inverse() * _up
	var b := Basis(Quaternion(Vector3.UP, lu.normalized())) if lu.y > 0.05 else Basis.IDENTITY
	_body.basis = b * Basis(Vector3.BACK, _roll)
	_body.position.y = 1.0 if flipped else 0.0
	_spin -= speed * dt / 0.56
	for i in 4:
		var w := _wheels[i]
		var q: Vector3 = WHEELS[i]
		var wp := _body.global_transform * q
		var off := clampf(world.field.height(wp.x, wp.z) + 0.56 - wp.y, -0.28, 0.28) if not flipped else 0.0
		w.position.y = lerpf(w.position.y, q.y + off, 1.0 - exp(-16.0 * dt))
		w.basis = Basis(Vector3.UP, steer * 0.5 if i < 2 else 0.0) * Basis(Vector3.RIGHT, _spin)
	_dust.emitting = is_on_floor() and absf(speed) > 5.0


func vibration() -> float:
	if driver == null or world.field.on_rock(global_position):
		return 0.0
	return 45.0 + absf(speed) * 14.0
