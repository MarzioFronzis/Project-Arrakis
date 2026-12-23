class_name Person
extends AnimatableBody3D
## Abitante: stesso corpo animato di Narem, abiti ricolorati, routine a tappe e reazioni a voce, tempesta e verme.

const LOCAL := Basis(Vector3.UP, PI)

var box: Node
var id := ""
var tint := {}                             # capo -> colore
var hide := []                             # capi assenti
var tall := 1.0
var stoop := 0.0
var routine: Array = []                    # [pos, yaw gradi, gesto, secondi, da, a]
var shelter := Vector3.INF
var held := {}                             # "L"/"R" -> nome dell'oggetto in kit
var body: Body
var talking := 0.0
var at := 0
var busy_t := 0.0
var moving := false
var _yaw := 0.0
var _vel := Vector3.ZERO
var _y := 0.0
var _items: Array = []
var _look := Vector2.ZERO
var _alarm := false
var _turn := 0.0


func _ready() -> void:
	sync_to_physics = false
	collision_layer = 16
	collision_mask = 0
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var c := CollisionShape3D.new()
	var s := CapsuleShape3D.new()
	s.radius = 0.32
	s.height = 1.75
	c.shape = s
	c.position.y = 0.9
	add_child(c)
	body = Body.new()
	add_child(body)
	body.setup(load("res://assets/m6r/narem/narem.glb"), _outfit())
	body.ground = func(x: float, z: float) -> float: return box.sector.height(x, z)
	body.mesh.visibility_range_end = 160.0
	for h: String in held:
		var a := BoneAttachment3D.new()
		body.sk.add_child(a)
		a.bone_name = "hand_" + h
		var m := MeshInstance3D.new()
		m.mesh = Bug.parts("kit")[0][held[h]]
		m.material_override = Bug.parts("kit")[1]
		# L'oggetto resta dritto nello spazio del corpo: si annulla solo la rotazione di riposo dell'osso.
		var r := body.sk.get_bone_global_rest(body.sk.find_bone("hand_" + h)).basis.orthonormalized()
		m.transform = Transform3D(r.inverse(), r.inverse() * (Body.HAND * Vector3(1.0 if h == "L" else -1.0, 1, 1) * 0.10))
		a.add_child(m)
		_items.append(m)
	at = 0
	var q: Array = routine[0]
	set_at(q[0], deg_to_rad(q[1]))


func _outfit() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/m6r/shaders/outfit.gdshader")
	for k: Array in [["alb", "alb.jpg"], ["orm", "orm.jpg"], ["nor", "nor.png"]]:
		m.set_shader_parameter(k[0], load("res://assets/m6r/narem/narem_" + k[1]))
	var t := PackedColorArray()
	for i in 16:
		var c: Color = tint.get(i, Color.WHITE)
		c.a = 0.0 if i in hide else 1.0
		t.append(c)
	m.set_shader_parameter("tint", t)
	return m


func set_at(p: Vector3, yaw: float) -> void:
	global_position = Vector3(p.x, box.sector.height(p.x, p.z), p.z)
	_yaw = yaw
	_y = global_position.y
	_vel = Vector3.ZERO
	moving = false
	busy_t = 0.0
	body.loco()


func say(sec: float) -> void:
	talking = sec


func _process(dt: float) -> void:
	if not box.ready_done:
		return
	var cam: Vector3 = box.cam.global_position
	body.visible = cam.distance_to(global_position) < 170.0
	if not body.visible:
		return
	talking = maxf(0.0, talking - dt)
	var danger: bool = shelter != Vector3.INF and (box.weather == "storm" or (box.worm.visible and box.worm.nearest(global_position, 0.0, 100.0).y < 70.0))
	if danger != _alarm:
		_alarm = danger
		moving = true
	var r: Array = routine[at]
	var goal: Vector3 = shelter if _alarm else r[0]
	var face := deg_to_rad(r[1])
	var d := Vector3(goal.x - global_position.x, 0, goal.z - global_position.z)
	var p: Vector3 = box.player.global_position
	var near := Vector2(p.x - global_position.x, p.z - global_position.z).length()
	var want := Vector3.ZERO
	if moving and talking <= 0.0:
		var top := 2.3 if _alarm else 1.12
		want = d.normalized() * minf(top, 0.35 + d.length() * 1.4)
		# Si ferma se il giocatore gli sbarra il passo.
		if near < 1.1 and want.dot(p - global_position) > 0.0:
			want = Vector3.ZERO
		if d.length() < 0.16:
			moving = false
			busy_t = 0.0
			want = Vector3.ZERO
	_vel = _vel.lerp(want, 1.0 - exp(-4.0 * dt))
	if want == Vector3.ZERO and _vel.length() < 0.05:
		_vel = Vector3.ZERO
	var aim := _yaw
	if _vel.length() > 0.15:
		aim = atan2(-_vel.x, -_vel.z)
	elif talking > 0.0 and near < 9.0:
		aim = atan2(global_position.x - p.x, global_position.z - p.z)
	elif not moving:
		aim = face
	_turn = wrapf(aim - _yaw, -PI, PI)
	_yaw += clampf(_turn * (1.0 - exp(-5.0 * dt)), -3.0 * dt, 3.0 * dt)
	global_position += _vel * dt
	var gy: float = box.sector.height(global_position.x, global_position.z)
	_y = lerpf(_y, gy, 1.0 - exp(-14.0 * dt))
	global_position.y = _y
	global_rotation = Vector3(0, _yaw, 0)
	# Gesti: riprese diverse per tappa, sospese quando qualcuno parla.
	if not moving and _vel == Vector3.ZERO and absf(_turn) < 0.25 and not _alarm:
		busy_t += dt
		if talking > 0.0:
			if body.mode == "clip" and _gest != "idle":
				_play("idle", 0.0, 7.0)
			elif body.mode == "loco" and busy_t > 0.6:
				_play("idle", 0.0, 7.0)
		elif body.mode == "loco" or body.done() or _gest == "idle" and r[2] != "idle":
			_play(r[2], r[4] if r.size() > 4 else 0.0, r[5] if r.size() > 5 else -1.0)
		if busy_t > float(r[3]) and talking <= 0.0 and routine.size() > 1:
			at = (at + 1) % routine.size()
			moving = true
			busy_t = 0.0
	if moving or _vel != Vector3.ZERO or _alarm:
		body.loco()
	var see := near < 5.0 or talking > 0.0
	var la := clampf(wrapf(atan2(global_position.x - p.x, global_position.z - p.z) - _yaw, -PI, PI), -1.0, 1.0) if see else 0.0
	_look = _look.lerp(Vector2(la, 0.0), 1.0 - exp(-4.0 * dt))
	body.look = _look
	body.lean = Vector2(0, stoop)
	var b := Basis(Vector3.UP, _yaw) * LOCAL
	if held.get("R", "") == "staff":
		_lean_on(b, dt)
	elif held.values().has("bucket"):
		for m: MeshInstance3D in _items:
			m.global_basis = Basis(Vector3.UP, _yaw)
	var inv := b.inverse()
	body.update(dt, Transform3D(b.scaled(Vector3.ONE * tall), global_position), inv * _vel, inv * want, _turn)


## Bastone piantato a terra, mano stretta sull'impugnatura.
func _lean_on(b: Basis, _dt: float) -> void:
	var foot := global_position + b * Vector3(-0.36, 0.0, 0.26)
	foot.y = box.sector.height(foot.x, foot.z)
	var top := global_position + b * Vector3(-0.30, 1.04, 0.24)
	var ax := (top - foot).normalized()
	var m: MeshInstance3D = _items[0]
	m.global_transform = Transform3D(Basis(ax.cross(b.z).normalized(), ax, ax.cross(b.z).normalized().cross(ax)), foot + ax * 1.09)
	body.hands["R"] = Body.grasp("R", top, b * Vector3(0.35, 0.05, 1.0), b * Vector3(1.0, 0.0, -0.2))
	body.hand_w["R"] = 1.0
	body.grip = 1.0


var _gest := ""


func _play(g: String, a: float, b: float) -> void:
	_gest = g
	body.play(g, a, b)