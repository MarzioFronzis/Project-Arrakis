class_name Player
extends CharacterBody3D
## Narem. Unico proprietario dello stato di controllo: ogni transizione passa da set_mode().

signal died
signal mode_changed(m: int)

enum Mode { FOOT, DRIVING, MOUNTING, RIDING, DISMOUNTING, CUTSCENE, DEAD }

const WALK := 3.4
const RUN := 6.8
const JUMP := 6.2
const GRAVITY := 18.0
const WATER_MIN_HEALTH := 20.0

var world: World
var mode := Mode.FOOT
var health := 100.0
var water := 100.0
var stamina := 100.0
var model: CharacterModel
var speed := 0.0
var invulnerable := 0.0
var _step := 0.0
var _air := 0.0
var _vault := {}
var _busy := 0.0
var _winded := false
var _shape: CollisionShape3D


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4 | 8
	floor_max_angle = deg_to_rad(48)
	floor_snap_length = 0.45
	_shape = CollisionShape3D.new()
	var c := CapsuleShape3D.new()
	c.radius = 0.34
	c.height = 1.75
	_shape.shape = c
	_shape.position.y = 0.875
	add_child(_shape)
	model = CharacterModel.new().build()
	add_child(model)


func set_mode(m: Mode) -> void:
	if m == mode:
		return
	mode = m
	velocity = Vector3.ZERO
	speed = 0.0
	_vault = {}
	var solid := m == Mode.FOOT or m == Mode.CUTSCENE or m == Mode.DEAD
	_shape.disabled = not solid
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT if solid else Node.PHYSICS_INTERPOLATION_MODE_OFF
	reset_physics_interpolation()
	match m:
		Mode.FOOT, Mode.CUTSCENE, Mode.DEAD: model.pose = "idle"
		Mode.DRIVING: model.pose = "drive"
		_: model.pose = "ride"
	mode_changed.emit(m)


func teleport(p: Vector3, yaw := 0.0) -> void:
	global_position = p
	global_rotation = Vector3(0, yaw, 0)
	velocity = Vector3.ZERO
	reset_physics_interpolation()


func controls_free() -> bool:
	return mode == Mode.FOOT and _busy <= 0.0 and _vault.is_empty()


## Breve animazione di interazione che blocca il movimento.
func act(t := 0.9) -> void:
	_busy = t


func hurt(d: float, from: Vector3) -> void:
	if mode == Mode.CUTSCENE or mode == Mode.DEAD or invulnerable > 0.0:
		return
	health = maxf(0.0, health - d)
	invulnerable = 1.2
	Audio.play("hurt", -4.0)
	world.camera.shake(0.7)
	world.hud.flash()
	if mode == Mode.FOOT:
		var k := global_position - from
		k.y = 0
		velocity += k.normalized() * 8.0 + Vector3.UP * 5.0
	if health <= 0.0:
		died.emit()


func _physics_process(dt: float) -> void:
	invulnerable = maxf(0.0, invulnerable - dt)
	_survival(dt)
	if mode == Mode.FOOT:
		_foot(dt)
	elif mode == Mode.CUTSCENE or mode == Mode.DEAD:
		velocity = Vector3(0, velocity.y - GRAVITY * dt, 0)
		if world.streamer.collider_ready(global_position):
			move_and_slide()
	if mode == Mode.FOOT or mode == Mode.CUTSCENE:
		_failsafe()


func _survival(dt: float) -> void:
	if mode == Mode.CUTSCENE or mode == Mode.DEAD:
		return
	var k := 0.085 * (1.0 + world.atmosphere.storm * 0.8)
	if speed > WALK + 0.5 and mode == Mode.FOOT:
		k *= 1.8
	water = maxf(0.0, water - k * dt)
	if water <= 0.0 and health > WATER_MIN_HEALTH:
		health = maxf(WATER_MIN_HEALTH, health - 1.0 * dt)
	elif water > 25.0:
		health = minf(100.0, health + 1.4 * dt)


## Terreno mancante o caduta sotto quota: riporta in superficie, mai softlock.
func _failsafe() -> void:
	var g := world.field.height_v(global_position)
	if global_position.y < g - 2.5:
		teleport(Vector3(global_position.x, g + 0.3, global_position.z), rotation.y)


func _foot(dt: float) -> void:
	if not world.streamer.collider_ready(global_position):
		velocity = Vector3.ZERO
		return
	if not _vault.is_empty():
		_vault.t += dt / 0.45
		var t: float = minf(_vault.t, 1.0)
		var a: Vector3 = _vault.a
		var b: Vector3 = _vault.b
		global_position = Vector3(lerpf(a.x, b.x, t * t), lerpf(a.y, b.y, sin(t * PI / 2)), lerpf(a.z, b.z, t * t))
		model.pose = "interact"
		if t >= 1.0:
			_vault = {}
		return
	_busy = maxf(0.0, _busy - dt)
	var iv := Vector2.ZERO if _busy > 0.0 else Input.get_vector("left", "right", "forward", "back")
	var dir := Basis(Vector3.UP, world.camera.yaw) * Vector3(iv.x, 0, iv.y)
	var amount := minf(dir.length(), 1.0)
	if _winded and stamina > 30.0:
		_winded = false
	var sprint := Input.is_action_pressed("sprint") and amount > 0.3 and not _winded
	if sprint:
		stamina = maxf(0.0, stamina - 9.0 * dt)
		if stamina <= 0.0:
			_winded = true
	else:
		stamina = minf(100.0, stamina + 16.0 * dt)
	var target := dir * (RUN if sprint else WALK)
	var acc := (22.0 if amount > 0.05 else 28.0) if is_on_floor() else 7.0
	var hv := Vector3(velocity.x, 0, velocity.z).move_toward(target, acc * dt)
	velocity.x = hv.x
	velocity.z = hv.z
	speed = hv.length()
	if is_on_floor():
		_air = 0.0
	else:
		_air += dt
		velocity.y -= GRAVITY * dt
	if Input.is_action_just_pressed("jump") and _busy <= 0.0:
		if _try_vault(dir):
			return
		if _air < 0.12:
			velocity.y = JUMP
			_air = 0.2
			Audio.play("step_sand", -8.0, 0.8)
	if amount > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-12.0 * dt))
	move_and_slide()
	if _busy > 0.0:
		model.pose = "interact"
	elif _air > 0.18:
		model.pose = "jump"
	else:
		model.pose = "walk" if speed > 0.3 else "idle"
	model.speed = speed
	if is_on_floor() and speed > 0.5:
		_step += speed * dt
		if _step > (2.3 if sprint else 1.6):
			_step = 0.0
			var rk := world.field.on_rock(global_position)
			Audio.play("step_rock" if rk else "step_sand", -14.0 if not sprint else -9.0, randf_range(0.88, 1.12))


## Scavalcamento semplice: ostacolo fra 0.45 e 1.7 m davanti al giocatore.
func _try_vault(dir: Vector3) -> bool:
	if dir.length() < 0.2:
		return false
	var d := dir.normalized()
	var sp := get_world_3d().direct_space_state
	var low := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.5, global_position + Vector3.UP * 0.5 + d * 1.0, 1 | 4)
	if sp.intersect_ray(low).is_empty():
		return false
	var top := global_position + d * 1.05 + Vector3.UP * 2.4
	var hit := sp.intersect_ray(PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 2.2, 1 | 4))
	if hit.is_empty() or hit.normal.y < 0.7:
		return false
	var h: float = hit.position.y - global_position.y
	if h < 0.45 or h > 1.7:
		return false
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _shape.shape
	q.transform = Transform3D(Basis.IDENTITY, hit.position + Vector3.UP * 0.95)
	q.collision_mask = 1 | 4
	if not sp.intersect_shape(q, 1).is_empty():
		return false
	_vault = {"a": global_position, "b": hit.position + Vector3.UP * 0.05, "t": 0.0}
	velocity = Vector3.ZERO
	return true


## Intensita' della vibrazione emessa: raggio di udibilita' in metri.
func vibration() -> float:
	if mode != Mode.FOOT or world.field.on_rock(global_position):
		return 0.0
	return 95.0 if speed > WALK + 0.8 else (18.0 if speed > 0.5 else 0.0)
