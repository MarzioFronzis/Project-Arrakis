class_name Narem
extends CharacterBody3D
## Protagonista M6R: corsa, cammino e andatura irregolare con cicli legati alla distanza percorsa.

const WALK := 1.75
const RUN := 5.2
const SNEAK := 1.0
const STRIDE_WALK := 1.62
const STRIDE_RUN := 3.35
const STRIDE_SNEAK := 1.7
const GRAVITY := 18.0

var box: Node
var speed := 0.0
var sneak := false
var driving := false
var skeleton: Skeleton3D
var _tree: AnimationTree
var _model: Node3D
var _air := 0.0
var _slope := 0.0
var _moving := 0.0
var _sneak_k := 0.0
var _shape: CollisionShape3D
var _puff: CPUParticles3D
var _phase := 0.0


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4
	floor_max_angle = deg_to_rad(46)
	floor_snap_length = 0.4
	_shape = CollisionShape3D.new()
	var c := CapsuleShape3D.new()
	c.radius = 0.32
	c.height = 1.78
	_shape.shape = c
	_shape.position.y = 0.89
	add_child(_shape)
	_model = (load("res://assets/m6r/narem/narem.glb") as PackedScene).instantiate()
	_model.rotation.y = PI
	add_child(_model)
	var mi: MeshInstance3D = _model.find_children("*", "MeshInstance3D", true, false)[0]
	mi.material_override = Fx.baked("narem/narem", true)
	mi.custom_aabb = AABB(Vector3(-1.5, -1, -1.5), Vector3(3, 3.5, 3))
	skeleton = _model.find_children("*", "Skeleton3D", true, false)[0]
	_animate()
	_cape()
	_puff = Fx.dust(26, 1.1, 0.25, 0.7, 0.30, 0.4)
	_puff.spread = 60.0
	_puff.direction = Vector3.UP
	_puff.initial_velocity_max = 0.9
	add_child(_puff)


func _animate() -> void:
	var ap: AnimationPlayer = _model.find_children("*", "AnimationPlayer", true, false)[0]
	for n in ap.get_animation_list():
		ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR if n != "jump" else Animation.LOOP_NONE
	var bt := AnimationNodeBlendTree.new()
	var sp := AnimationNodeBlendSpace2D.new()
	sp.min_space = Vector2(0, -1)
	sp.max_space = Vector2(1, 1)
	sp.sync = true
	sp.auto_triangles = true
	for q: Array in [["walk", 0, 0], ["walk_up", 0, 1], ["walk_down", 0, -1], ["run", 1, 0], ["run_up", 1, 1], ["run_down", 1, -1]]:
		sp.add_blend_point(_clip(q[0]), Vector2(q[1], q[2]), -1, q[0])
	bt.add_node("loco", sp)
	bt.add_node("loco_t", AnimationNodeTimeScale.new())
	bt.add_node("irr", _clip("irregular"))
	bt.add_node("irr_t", AnimationNodeTimeScale.new())
	bt.add_node("idle", _clip("idle"))
	bt.add_node("drive", _clip("drive"))
	bt.add_node("jump", _clip("jump"))
	bt.add_node("m_irr", AnimationNodeBlend2.new())
	bt.add_node("m_idle", AnimationNodeBlend2.new())
	bt.add_node("m_air", AnimationNodeBlend2.new())
	bt.add_node("m_drive", AnimationNodeBlend2.new())
	bt.connect_node("loco_t", 0, "loco")
	bt.connect_node("irr_t", 0, "irr")
	bt.connect_node("m_irr", 0, "loco_t")
	bt.connect_node("m_irr", 1, "irr_t")
	bt.connect_node("m_idle", 0, "idle")
	bt.connect_node("m_idle", 1, "m_irr")
	bt.connect_node("m_air", 0, "m_idle")
	bt.connect_node("m_air", 1, "jump")
	bt.connect_node("m_drive", 0, "m_air")
	bt.connect_node("m_drive", 1, "drive")
	bt.connect_node("output", 0, "m_drive")
	_tree = AnimationTree.new()
	_tree.tree_root = bt
	_model.add_child(_tree)
	_tree.anim_player = _tree.get_path_to(ap)
	_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	_tree.active = true


func _clip(n: String) -> AnimationNodeAnimation:
	var a := AnimationNodeAnimation.new()
	a.animation = n
	return a


func _cape() -> void:
	var s := SpringBoneSimulator3D.new()
	s.setting_count = 1
	s.set_root_bone_name(0, "cape1")
	s.set_end_bone_name(0, "cape3")
	s.set_stiffness(0, 1.6)
	s.set_drag(0, 0.55)
	s.set_gravity(0, 1.2)
	s.set_radius(0, 0.04)
	skeleton.add_child(s)


func set_driving(on: bool) -> void:
	driving = on
	_shape.disabled = on
	velocity = Vector3.ZERO
	speed = 0.0
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF if on else Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	reset_physics_interpolation()


func teleport(p: Vector3, yaw := 0.0) -> void:
	global_position = p
	global_rotation = Vector3(0, yaw, 0)
	velocity = Vector3.ZERO
	reset_physics_interpolation()


func _physics_process(dt: float) -> void:
	if driving:
		return
	var iv := Input.get_vector("left", "right", "forward", "back") if box.controls_free() else Vector2.ZERO
	var dir := Basis(Vector3.UP, box.cam.yaw) * Vector3(iv.x, 0, iv.y)
	var amount := minf(dir.length(), 1.0)
	if Input.is_action_just_pressed("m6r_sneak"):
		sneak = not sneak
	var run := Input.is_action_pressed("sprint") and amount > 0.3
	if run:
		sneak = false
	var n := get_floor_normal() if is_on_floor() else Vector3.UP
	var fwd := -global_basis.z
	# Pendenza lungo la marcia: sceglie le varianti in salita e discesa e rallenta.
	var tilt := -n.dot(fwd) / maxf(n.y, 0.3)
	_slope = lerpf(_slope, clampf(tilt / tan(deg_to_rad(18)), -1.0, 1.0), 1.0 - exp(-7.0 * dt))
	var top := (RUN if run else (SNEAK if sneak else WALK)) * (1.0 - 0.28 * maxf(0.0, _slope) * float(not sneak))
	var target := dir * top
	var hv := Vector3(velocity.x, 0, velocity.z).move_toward(target, (9.0 if amount > 0.05 else 12.0) * dt)
	velocity.x = hv.x
	velocity.z = hv.z
	speed = hv.length()
	if is_on_floor():
		_air = 0.0
		if velocity.y < 0.0:
			velocity.y = 0.0
		if Input.is_action_just_pressed("jump") and box.controls_free():
			velocity.y = 5.4
			_air = 0.2
	else:
		_air += dt
		velocity.y -= GRAVITY * dt
	if amount > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-9.0 * dt))
	move_and_slide()
	var g: float = box.sector.height(global_position.x, global_position.z)
	if global_position.y < g - 1.5:
		teleport(Vector3(global_position.x, g + 0.2, global_position.z), rotation.y)
	global_position.x = clampf(global_position.x, -238.0, 238.0)
	global_position.z = clampf(global_position.z, -238.0, 238.0)


func _process(dt: float) -> void:
	var k := clampf((speed - WALK) / (RUN - WALK), 0.0, 1.0)
	_moving = move_toward(_moving, 1.0 if speed > 0.15 else 0.0, dt * 5.0)
	_sneak_k = move_toward(_sneak_k, 1.0 if sneak else 0.0, dt * 3.0)
	_tree.set("parameters/loco/blend_position", Vector2(k, _slope))
	# Cadenza = velocita' / falcata: il piede in appoggio resta fermo sul terreno.
	_tree.set("parameters/loco_t/scale", speed / lerpf(STRIDE_WALK, STRIDE_RUN, k))
	_tree.set("parameters/irr_t/scale", speed * 2.4 / STRIDE_SNEAK)
	_tree.set("parameters/m_irr/blend_amount", _sneak_k)
	_tree.set("parameters/m_idle/blend_amount", _moving)
	_tree.set("parameters/m_air/blend_amount", clampf((_air - 0.12) * 7.0, 0.0, 1.0))
	_tree.set("parameters/m_drive/blend_amount", 1.0 if driving else 0.0)
	_puff.emitting = not driving and speed > 3.0 and _air < 0.1