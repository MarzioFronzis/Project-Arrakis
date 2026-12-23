class_name Narem
extends CharacterBody3D
## Protagonista: un solo stato per volta, passaggi espliciti, corpo animato da Body.

enum S {FOOT, ENTERING, DRIVING, EXITING, MOUNTING, RIDING, DISMOUNTING, INTERACTION, CUTSCENE, DEAD}

const WALK := 1.4
const RUN := 4.1
const SNEAK := 0.75
const GRAVITY := 18.0
const ENTER_T := 2.5
const EXIT_T := 2.2
const LOCAL := Basis(Vector3.UP, PI)
# Istanti delle riprese: stacco, contatto, recupero.
const JUMP_UP := [1.33, 1.84, 2.5]
const IDLES := [["idle", 0.0, 7.0], ["wait", 0.0, 5.0], ["idle", 1.0, 5.0], ["drink", 0.0, 4.2]]
const JUMP_RUN := [0.98, 1.36]

signal state_changed(s: int)

var box: Node
var state := S.FOOT
var body: Body
var speed := 0.0
var sneak := false
var shove := Vector3.ZERO                  # spinta esterna, risolta dalla fisica
var script_move := Vector3.INF             # destinazione guidata (interazioni, scene)
var script_speed := WALK
var driving: bool:
	get: return state in [S.ENTERING, S.DRIVING, S.EXITING]
var skeleton: Skeleton3D:
	get: return body.sk
var last_safe := Vector3.ZERO

var _shape: CollisionShape3D
var _puff: CPUParticles3D
var _cape: SpringBoneSimulator3D
var _want := Vector3.ZERO
var _face := 0.0
var _air := 0.0
var _jumped := false
var _land := 0.0
var _y := 0.0
var _t := 0.0
var _side := 1.0
var _from := Transform3D.IDENTITY
var _lean := Vector2.ZERO
var _way: Array[Vector3] = []
var _rover: Rover
var _timeout := 0.0
var _after := Callable()
var _turn := 0.0
var _still := 0.0
var _idle_k := 0
var err := {}


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 8 | 32
	floor_max_angle = deg_to_rad(46)
	floor_snap_length = 0.45
	safe_margin = 0.02
	_shape = CollisionShape3D.new()
	var c := CapsuleShape3D.new()
	c.radius = 0.34
	c.height = 1.80
	_shape.shape = c
	_shape.position.y = 0.90
	add_child(_shape)
	body = Body.new()
	add_child(body)
	body.setup(load("res://assets/m6r/narem/narem.glb"), Fx.baked("narem/narem", true))
	body.ground = _ground
	_springs()
	_puff = Fx.dust(26, 1.1, 0.3, 0.8, 0.5, 0.4)
	_puff.spread = 60.0
	_puff.direction = Vector3.UP
	_puff.initial_velocity_max = 0.9
	add_child(_puff)


func _springs() -> void:
	_cape = SpringBoneSimulator3D.new()
	_cape.setting_count = 1
	_cape.set_root_bone_name(0, "cape1")
	_cape.set_end_bone_name(0, "cape3")
	_cape.set_stiffness(0, 1.4)
	_cape.set_drag(0, 0.5)
	_cape.set_gravity(0, 2.2)
	_cape.set_radius(0, 0.05)
	body.sk.add_child(_cape)
	# Il mantello non entra nella schiena ne' nelle gambe.
	for d: Array in [["chest", 0.150, 0.22, Vector3(0, 0.05, 0.01)], ["hips", 0.155, 0.20, Vector3(0, 0.0, 0.0)], ["thigh_L", 0.095, 0.36, Vector3(0, 0.2, 0)], ["thigh_R", 0.095, 0.36, Vector3(0, 0.2, 0)]]:
		var k := SpringBoneCollisionCapsule3D.new()
		k.bone_name = d[0]
		k.radius = d[1]
		k.height = maxf(d[2], d[1] * 2.0 + 0.02)
		k.position_offset = d[3]
		_cape.add_child(k)


func _ground(x: float, z: float) -> float:
	return box.sector.height(x, z)


func set_state(s: S) -> void:
	if s == state:
		return
	state = s
	_t = 0.0
	velocity = Vector3.ZERO if s != S.FOOT else velocity
	# Il corpo fisico si spegne soltanto quando il personaggio e' dentro o sopra qualcosa.
	_shape.set_deferred("disabled", s in [S.DRIVING, S.EXITING, S.RIDING, S.DISMOUNTING, S.MOUNTING] or (s == S.ENTERING and _way.is_empty()))
	state_changed.emit(s)


func busy() -> bool:
	return state != S.FOOT


## Riposizionamento esplicito: avvio, ripristino, scene. Mai durante il gioco normale.
func teleport(p: Vector3, yaw := 0.0) -> void:
	if _rover:
		_rover.driver = null
		_rover = null
	_way.clear()
	script_move = Vector3.INF
	state = S.FOOT
	_shape.set_deferred("disabled", false)
	global_position = p
	global_rotation = Vector3(0, yaw, 0)
	velocity = Vector3.ZERO
	shove = Vector3.ZERO
	speed = 0.0
	_want = Vector3.ZERO
	_face = yaw
	_y = p.y
	last_safe = p
	for s: String in ["L", "R"]:
		body.hand_w[s] = 0.0
		body.feet_w[s] = 0.0
		body.knee[s] = Vector3.ZERO
	body.plant = 1.0
	body.loco()
	reset_physics_interpolation()
	state_changed.emit(state)


## --- Movimento a piedi -----------------------------------------------------------------

func _physics_process(dt: float) -> void:
	_t += dt
	match state:
		S.FOOT, S.CUTSCENE, S.INTERACTION, S.DEAD:
			_walk(dt)
		S.ENTERING:
			_entering(dt)
		S.DRIVING:
			global_transform = _rover.global_transform
		S.EXITING:
			global_transform = _rover.global_transform


func _input_dir() -> Vector3:
	if state != S.FOOT or not box.controls_free():
		return Vector3.ZERO
	var iv := Input.get_vector("left", "right", "forward", "back")
	return Basis(Vector3.UP, box.cam.yaw) * Vector3(iv.x, 0, iv.y)


func _walk(dt: float) -> void:
	var dir := _input_dir()
	var amount := minf(dir.length(), 1.0)
	var free: bool = state == S.FOOT and box.controls_free()
	if free and Input.is_action_just_pressed("m6r_sneak"):
		sneak = not sneak
	var run := free and Input.is_action_pressed("sprint") and amount > 0.3
	if run:
		sneak = false
	var top := RUN if run else (SNEAK if sneak else WALK)
	if script_move != Vector3.INF and state != S.DEAD:
		var d := script_move - global_position
		d.y = 0.0
		top = script_speed
		amount = clampf(d.length() / 0.5, 0.35, 1.0)
		dir = d.normalized() * amount
		if d.length() < 0.10:
			script_move = Vector3.INF
			dir = Vector3.ZERO
			amount = 0.0
	var n := get_floor_normal() if is_on_floor() else Vector3.UP
	var up := -n.dot(dir.normalized()) / maxf(n.y, 0.3) if amount > 0.05 else 0.0
	if not sneak:
		top *= 1.0 - 0.45 * clampf(up, 0.0, 0.7)
	_want = dir * top
	var hv := Vector3(velocity.x, 0, velocity.z)
	var k := 3.6 if amount > 0.05 else 5.0
	if not is_on_floor():
		k = 0.6
	if _land > 0.0:
		_land -= dt
		k *= 1.3
		_want *= 0.55
	hv = hv.lerp(_want, 1.0 - exp(-k * dt))
	if hv.length() < 0.06 and amount < 0.05:
		hv = Vector3.ZERO
	velocity.x = hv.x + shove.x
	velocity.z = hv.z + shove.z
	if is_on_floor():
		if _air > 0.32:
			_landing()
		_air = 0.0
		_jumped = false
		if velocity.y < 0.0:
			velocity.y = 0.0
		velocity.y += shove.y
		if free and Input.is_action_just_pressed("jump") and _land <= 0.0:
			velocity.y = 5.2
			_air = 0.05
			_jumped = true
			_takeoff()
	else:
		_air += dt
		velocity.y -= GRAVITY * dt
	shove = shove.move_toward(Vector3.ZERO, 30.0 * dt)
	# Il corpo gira verso la marcia con una velocita' angolare finita.
	if amount > 0.05:
		_face = atan2(-dir.x, -dir.z)
	var da := wrapf(_face - rotation.y, -PI, PI)
	_turn = da
	rotation.y += clampf(da * (1.0 - exp(-6.5 * dt)), -6.0 * dt, 6.0 * dt)
	var before := velocity
	move_and_slide()
	speed = Vector2(get_real_velocity().x, get_real_velocity().z).length()
	# Contro un ostacolo la velocita' desiderata si riallinea a quella vera: le gambe non corrono a vuoto.
	if is_on_wall() and before.length() > 0.5:
		var rv := get_real_velocity()
		velocity.x = rv.x
		velocity.z = rv.z
	velocity.x -= shove.x
	velocity.z -= shove.z
	_bounds()


func _bounds() -> void:
	var p := global_position
	var lim: float = box.limit
	if absf(p.x) > lim or absf(p.z) > lim:
		global_position = Vector3(clampf(p.x, -lim, lim), p.y, clampf(p.z, -lim, lim))
	var g: float = _ground(p.x, p.z)
	if p.y < g - 1.5:
		teleport(Vector3(last_safe.x, _ground(last_safe.x, last_safe.z) + 0.1, last_safe.z), rotation.y)
	elif is_on_floor() and get_floor_normal().y > 0.8:
		last_safe = p


func _takeoff() -> void:
	if speed > 1.8:
		body.play("jumprun", JUMP_RUN[0], JUMP_RUN[1], 1.0, false, false)
	else:
		body.play("jumpup", JUMP_UP[0], JUMP_UP[1], 1.0, false, false)


func _landing() -> void:
	_land = 0.34 if speed < 1.0 else 0.16
	if _jumped or _air > 0.45:
		if speed > 1.2:
			body.loco("sneak" if sneak else "loco")
		else:
			body.play("jumpup", JUMP_UP[1], JUMP_UP[2], 1.0)


## --- Mezzo -----------------------------------------------------------------------------

const MARK := Vector3(1.06, 0, 0.12)


func can_enter(r: Rover) -> bool:
	return state == S.FOOT and is_on_floor() and absf(r.speed) < 0.4 and global_position.distance_to(r.global_position) < 3.6 and r.upright() and _pick_side(r) != 0.0


func _free_at(p: Vector3, exclude: Array[RID]) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var c := CapsuleShape3D.new()
	c.radius = 0.30
	c.height = 1.5
	q.shape = c
	q.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * 1.12)
	q.collision_mask = 1 | 8 | 16
	q.exclude = exclude
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Lato valido: punto libero, suolo quasi in piano rispetto al mezzo, percorso sgombro.
func side_ok(r: Rover, s: float) -> bool:
	var p := r.marker(Vector3(MARK.x * s, 0, MARK.z))
	var g := _ground(p.x, p.z)
	if absf(g - p.y) > 0.45 or box.sector.normal(p.x, p.z, 0.6).y < 0.80:
		return false
	return _free_at(Vector3(p.x, g, p.z), [get_rid(), r.get_rid()])


func _pick_side(r: Rover) -> float:
	var l := r.global_transform.affine_inverse() * global_position
	var pref := 1.0 if l.x > 0.0 else -1.0
	for s: float in [pref, -pref]:
		if side_ok(r, s) and not _route(r, s, l).is_empty():
			return s
	return 0.0


## Tappe attorno al mezzo: prima di fianco, poi alla portiera. Vuoto se un ostacolo sbarra la strada.
func _route(r: Rover, s: float, l: Vector3) -> Array[Vector3]:
	var w: Array[Vector3] = []
	if l.x * s < 0.9:
		var ze := 2.9 if l.z > 0.0 else -2.9
		if l.x * s < -0.9:
			w.append(Vector3(-1.9 * s, 0, ze))
		w.append(Vector3(1.9 * s, 0, ze))
	if absf(l.z - MARK.z) > 0.7 or not w.is_empty():
		w.append(Vector3(1.85 * s, 0, MARK.z))
	w.append(Vector3(MARK.x * s, 0, MARK.z))
	var o: Array[Vector3] = []
	var a := global_position + Vector3.UP * 0.9
	for q in w:
		var p := r.marker(q)
		p.y = _ground(p.x, p.z)
		var ray := PhysicsRayQueryParameters3D.create(a, p + Vector3.UP * 0.9, 1 | 8)
		if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			return []
		a = p + Vector3.UP * 0.9
		o.append(p)
	return o


func enter(r: Rover) -> void:
	_side = _pick_side(r)
	if _side == 0.0 or not can_enter(r):
		return
	_rover = r
	_way = _route(r, _side, r.global_transform.affine_inverse() * global_position)
	_timeout = 7.0
	set_state(S.ENTERING)


func cancel() -> void:
	if state == S.ENTERING and not _way.is_empty():
		_way.clear()
		_rover = null
		set_state(S.FOOT)


func _entering(dt: float) -> void:
	if not _way.is_empty():
		# Avvicinamento camminando davvero, con collisioni attive.
		_timeout -= dt
		var last := _way.size() == 1
		var d := _way[0] - global_position
		d.y = 0.0
		var sp := WALK * 1.15 if not last else clampf(d.length() * 2.6, 0.45, WALK)
		_want = d.normalized() * sp
		var hv := Vector3(velocity.x, 0, velocity.z).lerp(_want, 1.0 - exp(-6.0 * dt))
		velocity = Vector3(hv.x, velocity.y - GRAVITY * dt if not is_on_floor() else 0.0, hv.z)
		var goal := atan2(-d.x, -d.z)
		if last and d.length() < 0.5:
			goal = _rover.global_rotation.y + (PI / 2 if _side > 0.0 else -PI / 2)
		_turn = wrapf(goal - rotation.y, -PI, PI)
		rotation.y += clampf(_turn * (1.0 - exp(-8.0 * dt)), -6.0 * dt, 6.0 * dt)
		move_and_slide()
		speed = Vector2(get_real_velocity().x, get_real_velocity().z).length()
		if d.length() < (0.12 if last else 0.4):
			_way.pop_front()
			if _way.is_empty():
				_board()
		elif _timeout <= 0.0 or absf(_rover.speed) > 1.0:
			cancel()
		return
	if _t >= ENTER_T:
		_rover.driver = self
		set_state(S.DRIVING)


func _board() -> void:
	_t = 0.0
	velocity = Vector3.ZERO
	speed = 0.0
	_shape.set_deferred("disabled", true)
	_from = body.global_transform
	_rover.occupied = true
	body.free_pose(_cabin_pose)


## Ripresa di un salvataggio o prova: gia' a bordo, senza animazione.
func put_in(r: Rover) -> void:
	_rover = r
	_way.clear()
	r.occupied = true
	r.driver = self
	body.free_pose(_cabin_pose)
	set_state(S.DRIVING)


func leave() -> bool:
	if state != S.DRIVING or absf(_rover.speed) > 1.2 or not _rover.is_on_floor():
		return false
	for s: float in [_side, -_side]:
		if side_ok(_rover, s):
			_side = s
			_rover.driver = null
			set_state(S.EXITING)
			return true
	return false


## Curve della salita, in coordinate del mezzo per il lato destro: [istante 0..1, posizione].
const HIP := [[0.0, Vector3(1.06, 0.94, 0.12)], [0.16, Vector3(1.03, 0.90, 0.11)], [0.40, Vector3(0.84, 1.20, 0.10)], [0.58, Vector3(0.52, 1.28, 0.14)], [0.80, Vector3(0.14, 1.00, 0.20)], [1.0, Vector3(0.0, 0.845, 0.25)]]
const YAW := [[0.0, 90.0], [0.30, 82.0], [0.58, 52.0], [0.82, 14.0], [1.0, 0.0]]
const BEND := [[0.0, 0.05], [0.18, 0.30], [0.42, 0.50], [0.62, 0.62], [0.82, 0.30], [1.0, 0.06]]
const LEAD := [[0.04, Vector3(1.02, 0.09, -0.04)], [0.17, Vector3(0.92, 0.80, -0.07)], [0.27, Vector3(0.68, 0.955, -0.07)], [0.46, Vector3(0.66, 0.955, -0.07)], [0.58, Vector3(0.40, 1.02, -0.18)], [0.74, Vector3(0.20, 0.66, -0.42)], [0.90, Vector3(0.13, 0.62, -0.58)]]
const TRAIL := [[0.36, Vector3(1.08, 0.09, 0.26)], [0.50, Vector3(0.98, 0.72, 0.18)], [0.64, Vector3(0.70, 1.06, 0.02)], [0.78, Vector3(0.24, 0.96, -0.24)], [0.93, Vector3(-0.13, 0.62, -0.58)]]
const POST := Vector3(0.545, 1.52, -0.50)
const REAR := Vector3(0.545, 1.62, 0.79)


static func curve(c: Array, t: float) -> Variant:
	if t <= c[0][0]:
		return c[0][1]
	for i in range(1, c.size()):
		if t <= c[i][0]:
			var u: float = (t - c[i - 1][0]) / (c[i][0] - c[i - 1][0])
			var a: Variant = c[maxi(i - 2, 0)][1]
			var b: Variant = c[i - 1][1]
			var d: Variant = c[i][1]
			var e: Variant = c[mini(i + 1, c.size() - 1)][1]
			if b is Vector3:
				# Tangenti dimezzate: curva morbida senza superare i punti.
				return (b as Vector3).cubic_interpolate(d, (b as Vector3).lerp(a, 0.5), (d as Vector3).lerp(e, 0.5), u)
			return lerpf(b, d, smoothstep(0.0, 1.0, u))
	return c[-1][1]


func _cabin_u() -> float:
	match state:
		S.ENTERING: return clampf(_t / ENTER_T, 0.0, 1.0)
		S.EXITING: return clampf(1.0 - _t / EXIT_T, 0.0, 1.0)
	return 1.0


## Posa di salita, guida e discesa: bacino e busto lungo le curve, mani e piedi sui punti del mezzo.
func _cabin_pose(b: Body) -> void:
	var u := _cabin_u()
	var bend: float = curve(BEND, u)
	b._sample(Body.clip("idle").a + 30.0)
	var h: Vector3 = curve(HIP, u)
	b.hip = Vector3(0, h.y, 0)
	var i := b.ix
	var r := func(n: String, a: float) -> void: b.q[i[n]] = b.q[i[n]] * Quaternion(Vector3.RIGHT, a)
	r.call("hips", bend * 0.35)
	r.call("spine", bend * 0.45)
	r.call("chest", bend * 0.35)
	r.call("neck", -bend * 0.35)
	r.call("head", -bend * 0.45)


func _cabin(dt: float) -> void:
	var u := _cabin_u()
	var m := Transform3D(Basis.IDENTITY.scaled(Vector3(_side, 1, 1)), Vector3.ZERO)
	var rt := _rover.cabin()
	var h: Vector3 = curve(HIP, u)
	var yaw := deg_to_rad(curve(YAW, u)) * _side
	var seated := smoothstep(0.86, 1.0, u)
	var acc := _rover.accel * seated
	var xf := rt * Transform3D(Basis(Vector3.UP, yaw + PI), Vector3(h.x * _side, 0, h.z))
	if state == S.ENTERING and _t < 0.4:
		xf = _from.interpolate_with(xf, smoothstep(0.0, 0.4, _t))
	var lead := "R" if _side > 0.0 else "L"
	var trail := "L" if _side > 0.0 else "R"
	var ent := smoothstep(0.0, 0.08, u) if state != S.DRIVING else 1.0
	body.plant = 0.0
	for e: Array in [[lead, LEAD], [trail, TRAIL]]:
		var p: Vector3 = curve(e[1], u)
		var w: Vector3 = rt * (m * p)
		var on := 1.0 - smoothstep(0.09, 0.30, p.y)
		w.y = lerpf(w.y, _ground(w.x, w.z) + Body.ANKLE, on)
		var pitch := lerpf(0.0, -0.75, smoothstep(0.80, 0.95, u)) + 0.35 * sin(PI * clampf((p.y - 0.1) / 0.8, 0, 1)) * (1.0 - seated)
		body.feet[e[0]] = Transform3D((rt.basis * Basis(Vector3.UP, yaw + PI) * Basis(Vector3.RIGHT, pitch)).orthonormalized(), w)
		body.feet_w[e[0]] = ent
		var out := (0.45 if e[0] == "L" else -0.45)
		body.knee[e[0]] = Vector3(out * lerpf(0.35, 0.75, seated), lerpf(0.25, 0.9, seated), 1.0)
	var sw := _rover.wheel_grips()
	for e: Array in [[lead, POST, Vector3(-1, 0.1, 0), Vector3(0, 0, 1), 0.08, 0.24, 0.60, 0.80], [trail, REAR, Vector3(-1, 0.2, 0), Vector3(0, 0, -1), 0.12, 0.30, 0.60, 0.84]]:
		var bar := rt * Body.grasp(e[0], m * (e[1] as Vector3), m * (e[2] as Vector3), m * (e[3] as Vector3))
		var gw: Transform3D = sw[e[0]]
		var k := smoothstep(e[6], e[7], u)
		var t := bar.interpolate_with(gw, k)
		# Fra montante e volante la mano passa alta, non attraverso il telaio.
		t.origin += rt.basis.x * _side * -0.10 * sin(PI * k)
		body.hands[e[0]] = t
		body.hand_w[e[0]] = smoothstep(e[4], e[5], u)
	body.grip = lerpf(body.grip, 1.0 if u > 0.2 else 0.35, 1.0 - exp(-8.0 * dt))
	body.lean = Vector2(clampf(_rover.lateral * 0.018, -0.16, 0.16), clampf(-acc * 0.012, -0.10, 0.12)) * seated
	body.look = Vector2(_rover.steer * 0.45, 0.0) * seated
	body.update(dt, xf.orthonormalized())
	# Scarti reali rispetto alle prese, letti sulla posa appena composta.
	for s: String in ["L", "R"]:
		err["hand" + s] = body.bone_pos("hand_" + s).distance_to((body.hands[s] as Transform3D).origin)
		err["foot" + s] = body.bone_pos("foot_" + s).distance_to((body.feet[s] as Transform3D).origin)
	err["seat"] = body.bone_pos("hips").distance_to(rt * Vector3(h.x * _side, h.y, h.z))


## --- Aggiornamento visivo --------------------------------------------------------------

func _process(dt: float) -> void:
	if state in [S.DRIVING, S.EXITING] or (state == S.ENTERING and _way.is_empty()):
		_cabin(dt)
		_puff.emitting = false
		if state == S.EXITING and _t >= EXIT_T:
			_step_out()
		return
	if state in [S.MOUNTING, S.RIDING, S.DISMOUNTING]:
		return
	for s: String in ["L", "R"]:
		body.hand_w[s] = move_toward(body.hand_w[s], 0.0, dt * 4.0)
		body.feet_w[s] = move_toward(body.feet_w[s], 0.0, dt * 6.0)
		if body.feet_w[s] <= 0.0:
			body.knee[s] = Vector3.ZERO
	body.grip = lerpf(body.grip, 0.35, 1.0 - exp(-5.0 * dt))
	var it := get_global_transform_interpolated()
	# Quota filtrata: i gradini piccoli non scuotono il corpo.
	_y = it.origin.y if absf(it.origin.y - _y) > 0.5 or not is_on_floor() else lerpf(_y, it.origin.y, 1.0 - exp(-22.0 * dt))
	it.origin.y = _y
	var air := _air > 0.12 and not is_on_floor()
	body.plant = move_toward(body.plant, 0.0 if air else 1.0, dt * (12.0 if air else 7.0))
	if air and body.mode != "clip":
		body.play("jumpup", JUMP_UP[0] + 0.12, JUMP_UP[1], 0.8, false, false)
	elif body.mode == "clip" and state == S.FOOT and not air and _still <= 2.5 and (body.done() or (speed > 0.6 and _land <= 0.0 and is_on_floor() and _air <= 0.0)):
		body.loco("sneak" if sneak else "loco")
	# Da fermi: riprese d'attesa diverse, interrotte appena c'e' un comando.
	if state == S.FOOT and speed < 0.05 and _want == Vector3.ZERO and not sneak and absf(_turn) < 0.1:
		_still += dt
		if _still > 2.5 and (body.mode == "loco" or body.done()):
			_idle_k = (_idle_k + 1) % IDLES.size()
			var k: Array = IDLES[_idle_k]
			body.play(k[0], k[1], k[2])
	else:
		if _still > 2.5 and body.mode == "clip" and not air:
			body.loco("sneak" if sneak else "loco")
		_still = 0.0
	if body.mode == "loco":
		body.loco("sneak" if sneak and state == S.FOOT else "loco")
	var inv := (it.basis * LOCAL).inverse()
	var v := Vector3(velocity.x, 0, velocity.z)
	var tilt := 0.0
	if is_on_floor() and v.length() > 0.4:
		var n := get_floor_normal()
		tilt = clampf(-n.dot(v.normalized()) / maxf(n.y, 0.3), -0.5, 0.6)
	_lean = _lean.lerp(Vector2(clampf(-_turn * speed * 0.035, -0.14, 0.14), tilt * 0.30), 1.0 - exp(-5.0 * dt))
	body.lean = _lean
	body.look = body.look.lerp(Vector2(clampf(_turn, -0.7, 0.7) * 0.7, 0.0), 1.0 - exp(-6.0 * dt))
	body.update(dt, Transform3D(it.basis * LOCAL, it.origin), inv * v, inv * _want, _turn)
	_puff.emitting = speed > 3.0 and not air


func _step_out() -> void:
	var p := _rover.marker(Vector3(MARK.x * _side, 0, MARK.z))
	var yaw := _rover.global_rotation.y + (PI / 2 if _side > 0.0 else -PI / 2)
	_rover.occupied = false
	_rover = null
	# L'attore riprende il corpo fisico esattamente dove la posa ha appoggiato i piedi.
	global_position = Vector3(p.x, _ground(p.x, p.z) + 0.02, p.z)
	global_rotation = Vector3(0, yaw, 0)
	_face = yaw
	_y = global_position.y
	_want = Vector3.ZERO
	reset_physics_interpolation()
	body.plant = 1.0
	body.loco()
	set_state(S.FOOT)