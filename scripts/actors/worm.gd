class_name Worm
extends Node3D
## Creatura unica con stati autonomi (quiete..ritiro), richiamo e cavalcata.
## Il corpo segue la scia percorsa dalla testa: nessuna fisica per segmento.

signal state_changed(s: int)
signal threw_rider

enum State { QUIET, SEARCH, APPROACH, EMERGE, CHASE, RETREAT, CALLED, RIDE }

const RADIUS := 4.6
const SPACING := 3.9
const SEGMENTS := 30
const STEP := 1.5
const ANCHOR := 17.0
const DEEP := -9.5
const SURFACE := 1.6
const RIDE_MIN := 9.0
const RIDE_MAX := 24.0
const TURN := 0.42

var world: World
var state := State.QUIET
var enabled := false
var pos := Vector3.ZERO
var yaw := 0.0
var speed := 0.0
var depth := DEEP
var turn := 0.0
var target_speed := 14.0
var stability := 100.0
var grip_cd := 0.0
var alert := 0.0
var cooldown := 0.0
var time_in := 0.0
var called_spot := Vector3.ZERO
var mountable := false
var strikes := 0
var _heard := Vector3.ZERO
var _tick := 0.0
var _last_heard := 0.0
var _attack := -1.0
var _attack_cd := 0.0
var _rock_t := 0.0
var _y := 0.0
var _trail := PackedVector3Array()
var _acc := 0.0
var _t := 0.0
var _mm: MultiMesh
var _body: MultiMeshInstance3D
var _head: Node3D
var _jaw: Node3D
var _mounds: MultiMesh
var _dust: CPUParticles3D
var _spray: CPUParticles3D
var _dist_run := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_build()
	_hide()


func _build() -> void:
	var skin := Color("#a88a66")
	var k := MeshKit.new()
	# Anello: sezione a placca dorsale asimmetrica, bordo posteriore svasato.
	var rs := []
	for p: Array in [[-0.55, 0.88], [-0.30, 0.99], [0.25, 1.05], [0.52, 1.0], [0.60, 0.86]]:
		rs.append(_section(p[0] * SPACING, p[1] * RADIUS))
	k.loft("worm", rs, skin, true, false)
	k.loft("worm", [_section(0.40 * SPACING, RADIUS * 1.07, true), _section(0.60 * SPACING, RADIUS * 1.10, true)], skin.darkened(0.22), false, false)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.mesh = k.mesh()
	_mm.instance_count = SEGMENTS
	_body = MultiMeshInstance3D.new()
	_body.multimesh = _mm
	_body.custom_aabb = AABB(Vector3(-2000, -200, -2000), Vector3(4000, 500, 4000))
	add_child(_body)
	# Testa a scudo: vomere largo e basso, pettini filtranti sotto, nessuna bocca circolare.
	_head = Node3D.new()
	k = MeshKit.new()
	k.loft("worm", [_shield(2.4, 1.0, 1.0), _shield(-1.0, 1.06, 0.98), _shield(-4.2, 1.10, 0.78), _shield(-7.0, 0.92, 0.48), _shield(-8.8, 0.55, 0.20)], skin.lightened(0.05), false)
	for i in 5:
		var a := (i - 2) * 0.42
		k.xf = Transform3D(Basis(Vector3.BACK, a), Vector3.ZERO)
		k.box("worm", Vector3(0, RADIUS * 0.98, -1.4), Vector3(0.7, 0.9, 6.5 - absf(i - 2) * 1.2), skin.darkened(0.28), Vector2(0.4, 0.75))
	k.xf = Transform3D.IDENTITY
	_head.add_child(k.instance())
	_jaw = Node3D.new()
	k = MeshKit.new()
	k.loft("worm", [_scoop(1.5, 0.92), _scoop(-3.0, 0.90), _scoop(-6.4, 0.55)], skin.darkened(0.30), false)
	for i in 13:
		var x := (i - 6) * 0.55
		k.tube("worm", Vector3(x, -1.2, -5.2 + absf(i - 6) * 0.3), Vector3(x * 0.92, 0.5, -5.8 + absf(i - 6) * 0.32), 0.16, 0.05, Color("#d9c39a"), 5)
	_jaw.add_child(k.instance())
	_jaw.position = Vector3(0, -1.0, 0)
	_head.add_child(_jaw)
	add_child(_head)
	# Scia sotto la sabbia: dossi che si gonfiano e si spianano.
	k = MeshKit.new()
	k.column("mound", Vector3.ZERO, [[-0.35, 1.0, 1.0], [0.05, 0.82, 0.82], [0.24, 0.52, 0.52], [0.33, 0.2, 0.2], [0.35, 0.02, 0.02]], Color(0, 0, 0), 12)
	_mounds = MultiMesh.new()
	_mounds.transform_format = MultiMesh.TRANSFORM_3D
	_mounds.mesh = k.mesh()
	_mounds.instance_count = 16
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mounds
	mi.custom_aabb = _body.custom_aabb
	add_child(mi)
	_dust = _particles(46, 2.6, 5.0, 7.0, 0.5)
	_spray = _particles(40, 1.7, 9.0, 4.0, 0.8)


func _particles(n: int, life: float, vel: float, size: float, alpha: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = n
	p.lifetime = life
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = RADIUS
	p.direction = Vector3.UP
	p.spread = 55.0
	p.initial_velocity_min = vel * 0.4
	p.initial_velocity_max = vel
	p.gravity = Vector3(0, -5.0, 0)
	p.scale_amount_min = size * 0.5
	p.scale_amount_max = size
	p.mesh = World.puff_mesh()
	p.color_ramp = World.puff_ramp(alpha)
	p.emitting = false
	add_child(p)
	return p


func _section(z: float, r: float, dorsal := false) -> PackedVector3Array:
	var a := PackedVector3Array()
	var n := 16
	for i in n:
		var t := TAU * i / n
		var q := r * (1.0 + 0.045 * cos(t * 5.0) + 0.03 * sin(t * 3.0))
		var y := sin(t) * q * 0.94
		if dorsal and sin(t) < 0.1:
			q *= 0.93
			y = sin(t) * q * 0.94
		a.append(Vector3(cos(t) * q, y, z))
	return a


func _shield(z: float, w: float, h: float) -> PackedVector3Array:
	var a := PackedVector3Array()
	for i in 12:
		var t := PI * i / 11.0
		a.append(Vector3(cos(t) * RADIUS * w * 1.04, sin(t) * RADIUS * h * 0.98 - 0.6 * (1.0 - h), z))
	return a


func _scoop(z: float, w: float) -> PackedVector3Array:
	var a := PackedVector3Array()
	for i in 9:
		var t := PI + PI * i / 8.0
		a.append(Vector3(cos(t) * RADIUS * w, sin(t) * RADIUS * 0.72 * w + 0.6, z))
	return a


func _hide() -> void:
	_body.visible = false
	_head.visible = false
	_dust.emitting = false
	_spray.emitting = false
	for i in _mounds.instance_count:
		_mounds.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.001), Vector3(0, -500, 0)))
	depth = DEEP


func set_state(s: State) -> void:
	state = s
	time_in = 0.0
	mountable = false
	_attack = -1.0
	state_changed.emit(s)


func active() -> bool:
	return state != State.QUIET


func threatening() -> bool:
	return state in [State.APPROACH, State.EMERGE, State.CHASE]


func silence(cd := 45.0) -> void:
	set_state(State.QUIET)
	cooldown = cd
	alert = 0.0
	_hide()


func _spawn(p: Vector3, toward: Vector3) -> void:
	pos = p
	var d := toward - p
	yaw = atan2(-d.x, -d.z)
	depth = DEEP
	turn = 0.0
	_y = world.field.height(p.x, p.z)
	_trail.clear()
	var back := Vector3(sin(yaw), 0, cos(yaw))
	for i in int(SEGMENTS * SPACING / STEP) + 12:
		_trail.append(Vector3(p.x, _y, p.z) + back * i * STEP)


## Punto su sabbia, dentro i confini, lontano dal rifugio e dal bersaglio.
func _find_spawn(around: Vector3, dmin: float, dmax: float, prefer := INF) -> Vector3:
	var best := Vector3.INF
	var bs := -INF
	var rf := world.field.place("refuge")
	for i in 32:
		var a := TAU * i / 32.0
		var d := lerpf(dmin, dmax, fmod(i * 0.618, 1.0))
		var c := around + Vector3(cos(a) * d, 0, sin(a) * d)
		if not world.field.inside(c.x, c.z, 20.0) or world.field.rock(c.x, c.z) > 0.05 or c.distance_to(rf) < 170.0:
			continue
		var clear := 0.0
		for j in range(1, 6):
			var m := around.lerp(c, j / 6.0)
			clear -= world.field.rock(m.x, m.z)
		var s := clear * 4.0 + fmod(i * 0.377, 1.0) * 0.5
		if prefer != INF:
			s -= absf(angle_difference(a, prefer)) * 0.6
		if s > bs:
			bs = s
			best = c
	return best


## Il segnalatore pulsa: arriva un verme che costeggia il punto e rallenta.
func call_to(spot: Vector3) -> bool:
	if state == State.RIDE:
		return false
	var sp := _find_spawn(spot, 210.0, 250.0)
	if sp == Vector3.INF:
		return false
	called_spot = spot
	_spawn(sp, spot)
	speed = 17.0
	set_state(State.CALLED)
	return true


func forward() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_t += dt
	time_in += dt
	cooldown = maxf(0.0, cooldown - dt)
	_attack_cd = maxf(0.0, _attack_cd - dt)
	_tick += dt
	if _tick >= 0.15:
		_sense(_tick)
		_tick = 0.0
	if state == State.QUIET:
		Audio.loop("worm_loop", 0.0)
		return
	match state:
		State.SEARCH: _search(dt)
		State.APPROACH: _approach(dt)
		State.EMERGE: _emerge(dt)
		State.CHASE: _chase(dt)
		State.RETREAT: _retreat(dt)
		State.CALLED: _called(dt)
		State.RIDE: _ride(dt)
	if state == State.QUIET:
		return
	_advance(dt)
	_draw_body()
	_proxy()
	var d := pos.distance_to(world.listener())
	Audio.loop("worm_loop", clampf(1.0 - d / 260.0, 0.0, 1.0) * 0.75, 0.75 + speed * 0.018)
	if d < 60.0 and state != State.RIDE:
		world.camera.shake((1.0 - d / 60.0) * 0.42)


## Sensore ~7 Hz: confronta la distanza col raggio delle vibrazioni attive.
func _sense(step: float) -> void:
	if not enabled or world.thumper or state in [State.CALLED, State.RIDE, State.RETREAT, State.EMERGE]:
		return
	var v := world.vibration()
	var r: float = v[1]
	if state == State.QUIET:
		if cooldown > 0.0:
			return
		# Quiete: il rumore prolungato accumula attenzione.
		alert = maxf(0.0, alert + (r / 200.0 - 0.18) * step)
		if alert > 5.0:
			alert = 0.0
			var a := atan2(-world.travel_dir().z, -world.travel_dir().x)
			var sp := _find_spawn(v[0], 190.0, 240.0, a)
			if sp != Vector3.INF:
				_heard = v[0]
				_last_heard = 0.0
				_spawn(sp, v[0])
				set_state(State.SEARCH)
		return
	_last_heard += step
	if r > 0.0 and pos.distance_to(v[0]) < r + 60.0:
		_heard = v[0]
		_last_heard = 0.0


## Sterzo limitato con deviazione dalle rocce.
func _steer(goal: Vector3, dt: float, rate: float) -> void:
	var d := goal - pos
	var want := angle_difference(yaw, atan2(-d.x, -d.z))
	var look := 16.0 + speed * 1.4
	var l := _probe(0.5, look)
	var r := _probe(-0.5, look)
	var c := _probe(0.0, look)
	if c > 0.2 or l > 0.3 or r > 0.3:
		want = -1.2 if l > r else 1.2
	turn = move_toward(turn, clampf(want * 1.5, -1, 1) * rate, rate * 2.4 * dt)
	yaw = wrapf(yaw + turn * dt, -PI, PI)


func _probe(a: float, d: float) -> float:
	var f := Vector3(-sin(yaw + a), 0, -cos(yaw + a))
	return maxf(world.field.rock(pos.x + f.x * d, pos.z + f.z * d), world.field.rock(pos.x + f.x * d * 0.5, pos.z + f.z * d * 0.5))


func _search(dt: float) -> void:
	speed = move_toward(speed, 11.0, 6.0 * dt)
	depth = move_toward(depth, -6.2, 2.5 * dt)
	_steer(_heard, dt, 0.7)
	if time_in > 3.0 and _last_heard < 0.5:
		set_state(State.APPROACH)
		Audio.play("worm_call", -3.0)
	elif time_in > 22.0:
		set_state(State.RETREAT)


func _approach(dt: float) -> void:
	speed = move_toward(speed, 18.0, 6.0 * dt)
	depth = move_toward(depth, -5.6, 2.0 * dt)
	_steer(_heard, dt, 0.8)
	if _last_heard > 7.0 or time_in > 45.0:
		set_state(State.RETREAT)
	elif pos.distance_to(world.target_pos()) < 46.0 and not world.field.on_rock(world.target_pos()):
		set_state(State.EMERGE)
		Audio.play_at("worm_roar", pos, 6.0)
		world.camera.shake(0.8)


func _emerge(dt: float) -> void:
	speed = move_toward(speed, 9.0, 8.0 * dt)
	depth = move_toward(depth, SURFACE, 3.6 * dt)
	_steer(world.target_pos(), dt, 0.7)
	if time_in > 2.6:
		set_state(State.CHASE)


func _chase(dt: float) -> void:
	var tp := world.target_pos()
	var safe := world.field.on_rock(tp)
	_rock_t = _rock_t + dt if safe else 0.0
	depth = move_toward(depth, SURFACE - (1.2 if _attack < 0.0 else -1.0), 3.0 * dt)
	var d := pos.distance_to(tp)
	# Appena piu' lento del mezzo su sabbia: la fuga e' sempre possibile.
	var top := 16.2 if world.player.mode == Player.Mode.DRIVING else 7.6
	if _attack >= 0.0:
		_attack += dt
		speed = move_toward(speed, top * 1.15, 12.0 * dt)
		if _attack > 1.25:
			_attack = -1.0
			_attack_cd = 4.5
			strikes += 1
			world.camera.shake(1.0)
			Audio.play_at("worm_hit", pos, 4.0)
			var mouth := pos + forward() * 6.0
			if Vector2(mouth.x - tp.x, mouth.z - tp.z).length() < 9.0 and not safe:
				world.player.hurt(34.0, pos)
				if world.player.mode == Player.Mode.DRIVING:
					world.vehicle.speed *= 0.6
	else:
		speed = move_toward(speed, top if _attack_cd <= 0.0 else top * 0.45, 7.0 * dt)
		_steer(tp, dt, 0.75)
		if d < 17.0 and _attack_cd <= 0.0 and not safe:
			# Preavviso leggibile: ruggito e testa sollevata per 1.25 s.
			_attack = 0.0
			Audio.play_at("worm_roar", pos, 5.0, 1.2)
	if _rock_t > 2.2 or time_in > 50.0 or d > 230.0 or world.near_refuge(pos):
		set_state(State.RETREAT)


func _retreat(dt: float) -> void:
	speed = move_toward(speed, 13.0, 5.0 * dt)
	depth = move_toward(depth, DEEP, 2.2 * dt)
	var away := pos + (pos - world.target_pos()).normalized() * 80.0
	_steer(away, dt, 0.6)
	if time_in > 9.0:
		silence(45.0)


func _called(dt: float) -> void:
	# Costeggia il segnalatore dal lato della sabbia aperta.
	var safe := world.field.place("pass")
	var open := called_spot - safe
	open.y = 0
	var lane := called_spot + open.normalized() * 13.0
	var d := Vector2(pos.x - lane.x, pos.z - lane.z).length()
	var ahead := (lane - pos).dot(forward())
	if d < 95.0 and depth < SURFACE - 0.1:
		if depth < -5.0 and not _spray.emitting:
			Audio.play_at("worm_roar", pos, 4.0, 0.85)
		depth = move_toward(depth, SURFACE, 3.0 * dt)
	elif d >= 95.0 and ahead > 0.0:
		depth = move_toward(depth, -5.6, 2.0 * dt)
	if ahead > 6.0:
		_steer(lane, dt, 0.6)
		speed = move_toward(speed, clampf(d * 0.22, 5.0, 18.0), 7.0 * dt)
	else:
		# Superato il punto: scorre piano offrendo il fianco, poi riparte.
		_steer(pos + forward() * 50.0, dt, 0.3)
		speed = move_toward(speed, 3.6 if time_past(lane) < 88.0 else 13.0, 5.0 * dt)
	mountable = depth > SURFACE - 1.0 and speed < 8.0
	if ahead < 0.0 and time_past(lane) > 118.0:
		set_state(State.RETREAT)
		Audio.play("worm_call", -6.0)


func time_past(lane: Vector3) -> float:
	return maxf(0.0, (pos - lane).dot(forward()))


## Distanza orizzontale dal fianco nella zona utile del corpo.
func mount_distance(p: Vector3) -> float:
	var best := INF
	for i in range(2, 22):
		var q := sample(i * SPACING)
		best = minf(best, Vector2(q.x - p.x, q.z - p.z).length() - RADIUS)
	return best


func begin_ride() -> void:
	stability = 100.0
	grip_cd = 0.0
	target_speed = 12.0
	_dist_run = 0.0
	set_state(State.RIDE)


func grip() -> bool:
	if grip_cd > 0.0 or state != State.RIDE:
		return false
	stability = minf(100.0, stability + 28.0)
	grip_cd = 6.0
	Audio.play("grip", -4.0)
	return true


func _ride(dt: float) -> void:
	var riding := world.player.mode == Player.Mode.RIDING and not world.ui_blocked()
	var st := Input.get_axis("right", "left") if riding else 0.0
	var th := Input.get_axis("back", "forward") if riding else 0.0
	grip_cd = maxf(0.0, grip_cd - dt)
	if riding and Input.is_action_just_pressed("jump"):
		grip()
	target_speed = clampf(target_speed + th * 6.5 * dt, RIDE_MIN, RIDE_MAX)
	if world.player.mode == Player.Mode.DISMOUNTING:
		target_speed = 4.0
	var goal := target_speed
	# Roccia davanti: il verme rallenta e devia da solo, scuotendo chi lo cavalca.
	var look := 20.0 + speed * 1.6
	var l := _probe(0.45, look)
	var r := _probe(-0.45, look)
	var c := _probe(0.0, look)
	var refuse := 0.0
	if maxf(c, maxf(l, r)) > 0.25:
		refuse = 1.0 if r >= l else -1.0
		goal = minf(goal, 8.0)
	if not world.streamer.chunks.has(TerrainStreamer.key_of(pos + forward() * 60.0)):
		goal = minf(goal, 8.0)
	speed = move_toward(speed, goal, 4.0 * dt)
	var want := (st if refuse == 0.0 else refuse) * lerpf(TURN * 1.15, TURN * 0.72, (speed - RIDE_MIN) / (RIDE_MAX - RIDE_MIN))
	turn = lerpf(turn, want, 1.0 - exp(-(1.5 if refuse == 0.0 else 3.0) * dt))
	yaw = wrapf(yaw + turn * dt, -PI, PI)
	depth = lerpf(depth, SURFACE, 1.0 - exp(-1.5 * dt))
	# Stabilita': cala con velocita' angolare x velocita', rifiuti e tempesta.
	var stress := absf(turn) * speed
	var loss := maxf(0.0, stress - 4.2) * 3.1 + absf(refuse) * 9.0 + world.atmosphere.storm * 2.5 + maxf(0.0, speed - 21.0) * 0.9
	if loss > 0.4:
		stability -= loss * dt
	else:
		stability += 7.0 * dt
	stability = clampf(stability, 0.0, 100.0)
	if stability <= 0.0 and world.player.mode == Player.Mode.RIDING:
		threw_rider.emit()


func _advance(dt: float) -> void:
	var np := pos + forward() * speed * dt
	# Mai dentro la roccia, qualunque sia lo stato.
	if world.field.rock(np.x, np.z) > 0.4 and depth > DEEP + 1.0:
		var best := yaw
		var bv := INF
		for i in 16:
			var a := yaw + (i - 8) * 0.35
			var q := pos - Vector3(sin(a), 0, cos(a)) * 9.0
			var v := world.field.rock(q.x, q.z) + absf(i - 8) * 0.03
			if v < bv:
				bv = v
				best = a
		yaw = rotate_toward(yaw, best, 1.6 * dt)
		np = pos - Vector3(sin(best), 0, cos(best)) * speed * dt
	pos.x = np.x
	pos.z = np.z
	var f := forward()
	var g := (world.field.height(pos.x, pos.z) * 2.0 + world.field.height(pos.x + f.x * 9, pos.z + f.z * 9) + world.field.height(pos.x - f.x * 9, pos.z - f.z * 9)) * 0.25
	_y = lerpf(_y, g, 1.0 - exp(-3.0 * dt))
	pos.y = _y + depth
	_dist_run += speed * dt
	_acc += speed * dt
	if _trail.is_empty():
		_trail.append(pos)
	_trail[0] = pos
	while _acc >= STEP:
		_acc -= STEP
		_trail.insert(1, pos - f * _acc)
	var maxn := int(SEGMENTS * SPACING / STEP) + 14
	if _trail.size() > maxn:
		_trail.resize(maxn)


## Posizione lungo il corpo a distanza s dalla testa.
func sample(s: float) -> Vector3:
	if _trail.size() < 3:
		return pos
	if s <= _acc:
		return _trail[0].lerp(_trail[1], s / maxf(_acc, 0.001))
	var u := (s - _acc) / STEP + 1.0
	var i := mini(int(u), _trail.size() - 2)
	return _trail[i].lerp(_trail[i + 1], clampf(u - i, 0, 1))


func _wave(s: float) -> float:
	var a := 0.75 * clampf((depth + 5.0) / 6.0, 0, 1)
	return sin((_dist_run - s) * 0.115) * a + sin((_dist_run - s) * 0.05 + 1.0) * a * 0.7


func body_xf(s: float) -> Transform3D:
	var p := sample(s) + Vector3.UP * _wave(s)
	var a := sample(maxf(s - 3.0, 0.0)) + Vector3.UP * _wave(maxf(s - 3.0, 0.0))
	var b := sample(s + 3.0) + Vector3.UP * _wave(s + 3.0)
	var d := a - b
	if d.length_squared() < 0.01:
		d = forward()
	return Transform3D(Basis.looking_at(d.normalized()), p)


## Aggancio del cavaliere sulla porzione anteriore.
func anchor() -> Transform3D:
	var x := body_xf(ANCHOR)
	var up := x.basis.y.lerp(Vector3.UP, 0.4).normalized()
	var z := x.basis.z
	var b := Basis(up.cross(z).normalized(), up, z).orthonormalized()
	return Transform3D(b, x.origin + x.basis.y * RADIUS * 0.99)


func _draw_body() -> void:
	var shown := depth > -7.0
	_body.visible = shown
	_head.visible = shown
	for i in SEGMENTS:
		var s := 4.0 + i * SPACING
		var x := body_xf(s)
		var tt := float(i) / SEGMENTS
		var k := 1.0 - 0.72 * pow(maxf(0.0, (tt - 0.45) / 0.55), 1.7)
		k *= 1.0 + 0.03 * sin(_dist_run * 0.45 - i * 0.9)
		x.basis = x.basis.scaled_local(Vector3(k, k, 1.0))
		_mm.set_instance_transform(i, x)
	var h := body_xf(1.5)
	var lift := 0.0
	if _attack >= 0.0:
		lift = sin(clampf(_attack / 1.25, 0, 1) * PI) * 0.55
	elif state == State.EMERGE:
		lift = 0.35 * sin(clampf(time_in / 2.6, 0, 1) * PI)
	h.basis = h.basis * Basis(Vector3.RIGHT, lift + sin(_t * 0.8) * 0.03)
	h.origin.y += lift * 5.0
	_head.global_transform = h
	_jaw.rotation.x = -lift * 0.75 - 0.05 - 0.03 * sin(_t * 1.6)
	# Dossi della scia, visibili soprattutto quando e' sommerso.
	var vis := clampf((depth - DEEP) / 3.0, 0, 1)
	for i in _mounds.instance_count:
		var p := sample(i * 6.5)
		var gy := world.field.height(p.x, p.z)
		var kk := vis * (1.0 - float(i) / _mounds.instance_count) * (1.0 + 0.15 * sin(_t * 3.0 + i))
		if world.field.rock(p.x, p.z) > 0.3:
			kk = 0.0
		var w := maxf(0.001, 9.0 * (0.45 + 0.55 * kk) * minf(kk * 4.0, 1.0))
		_mounds.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(w, maxf(0.001, 11.0 * kk), w)), Vector3(p.x, gy - 0.1, p.z)))
	_dust.global_position = world.field.at(pos.x, pos.z, 1.0) + forward() * 3.0
	_dust.emitting = speed > 3.0 and vis > 0.2
	_spray.global_position = world.field.at(sample(26.0).x, sample(26.0).z, 0.5)
	_spray.emitting = depth > -4.0 and speed > 3.0


## Collisione semplificata: testa che travolge, corpo che respinge chi e' a piedi.
func _proxy() -> void:
	if world.player.mode != Player.Mode.FOOT or depth < -3.0:
		return
	var p := world.player.global_position
	for i in range(0, SEGMENTS - 4, 2):
		var q := sample(i * SPACING)
		var d := Vector3(p.x - q.x, 0, p.z - q.z)
		if d.length() < RADIUS and p.y < q.y + RADIUS:
			if i < 3 and speed > 4.0:
				world.player.hurt(25.0, q)
			var o := q + d.normalized() * (RADIUS + 0.1)
			if d.length() < 0.05:
				o = q + Vector3(RADIUS + 0.1, 0, 0)
			world.player.global_position.x = o.x
			world.player.global_position.z = o.z
			world.player.global_position.y = maxf(p.y, world.field.height(o.x, o.z) + 0.05)
			return
