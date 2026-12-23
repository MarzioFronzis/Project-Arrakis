class_name Creature
extends Node3D
## Verme M6R: corpo unico su 40 ossa che ripercorre la scia della testa. Autonomo: pattuglia, ascolta, si avvicina,
## caccia, perde il bersaglio sulla roccia. Puo' essere richiamato con il segnalatore e cavalcato.

enum W {ROAM, NEAR, HUNT, STRIKE, DIVE, CALLED, RIDDEN}

const LENGTH := 118.0
const BONES := 40
const STEP := LENGTH / BONES
const HIST := 190
const NAMES := ["pattuglia", "si avvicina", "caccia", "colpo", "si allontana", "richiamato", "cavalcato"]

signal struck(point: Vector3)

var box: Node
var enabled := true
var state := W.ROAM
var pos := Vector3(120, 0, 190)            # testa sul piano
var yaw := 0.0
var speed := 7.0
var depth := -13.0                         # asse rispetto al suolo
var head := 0.0
var goal := Vector3.ZERO
var turn := 0.0
var t := 0.0
var strike_at := Vector3.INF
var slow := 0.0                            # finestra di presa residua
var call_side := 1.0
var hits := 0
## Corpo scoperto, abbastanza da attirare lo sguardo.
var exposed: bool:
	get: return visible and _peak > -3.6
var active: bool:
	get: return depth > -9.5 or _peak > -9.5

var _hist := PackedVector3Array()          # x, quota relativa, z ogni metro; ultimo = testa
var _frac := 0.0
var _sk: Skeleton3D
var _rest: Array[Transform3D] = []
var _mesh: MeshInstance3D
var _dust: Array[CPUParticles3D] = []
var _burst: CPUParticles3D
var _prox: Array[AnimatableBody3D] = []
var _top: Array = []
var _peak := -13.0
var _lost := 0.0
var _armed := false
var _show := 0.0
var _fresh := 0
var _solid := []
var _phase := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	process_priority = 5
	_rng.seed = 7
	_top = (JSON.parse_string(FileAccess.get_file_as_string("res://assets/m6r/worm/top.json")) as Dictionary).top
	var m: Node3D = (load("res://assets/m6r/worm/worm.glb") as PackedScene).instantiate()
	add_child(m)
	_sk = m.find_children("*", "Skeleton3D", true, false)[0]
	_mesh = m.find_children("*", "MeshInstance3D", true, false)[0]
	_mesh.material_override = Fx.baked("worm/worm")
	_mesh.custom_aabb = AABB(Vector3(-400, -60, -400), Vector3(800, 160, 800))
	for i in BONES:
		_rest.append(Transform3D(_sk.get_bone_global_rest(i).basis, Vector3.ZERO))
	for i in 5:
		var d := Fx.dust(70 if i == 0 else 44, 3.8, 5.0, 13.0, 0.75, 3.0)
		d.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		d.emission_box_extents = Vector3(5.5, 0.4, 3.0 if i == 0 else 9.0)
		d.direction = Vector3(0, 1, 0)
		d.spread = 55.0
		d.initial_velocity_min = 1.5
		d.initial_velocity_max = 7.0 if i == 0 else 4.0
		d.gravity = Vector3(0.8, -1.6, 0.3)
		add_child(d)
		_dust.append(d)
	_burst = Fx.dust(90, 3.2, 3.0, 9.0, 0.8, 3.0)
	_burst.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_burst.emission_sphere_radius = 5.0
	_burst.direction = Vector3.UP
	_burst.spread = 38.0
	_burst.initial_velocity_min = 3.0
	_burst.initial_velocity_max = 10.0
	_burst.gravity = Vector3(0.4, -4.0, 0.2)
	add_child(_burst)
	# Sagome solide lungo la schiena, attive soltanto dove il corpo emerge.
	for i in 20:
		var b := AnimatableBody3D.new()
		b.sync_to_physics = false
		b.collision_layer = 0
		b.collision_mask = 0
		b.top_level = true
		var c := CollisionShape3D.new()
		var s := CapsuleShape3D.new()
		s.radius = 4.6
		s.height = 12.0
		c.shape = s
		c.rotation.x = PI / 2
		b.add_child(c)
		add_child(b)
		_prox.append(b)
		_solid.append(false)
	place(pos, PI)


## Colloca il verme sepolto, corpo disteso dietro la testa.
func place(p: Vector3, y: float, d := -13.0) -> void:
	pos = Vector3(p.x, 0, p.z)
	yaw = y
	depth = d
	_hist.clear()
	var f := _fwd()
	for i in HIST:
		var q := pos - f * float(HIST - 1 - i)
		_hist.append(Vector3(q.x, d, q.z))
	_frac = 0.0
	_fresh = 4
	for b in _prox:
		b.collision_layer = 0
	turn = 0.0
	goal = pos + f * 60.0
	state = W.ROAM
	t = 0.0
	visible = d > -9.5


## Passaggio diretto (scene, riprese, misure): avanza dritto a quota e velocita' fisse finche' hold non torna NAN.
func stage(p: Vector3, y: float, d := -1.5, v := 13.0) -> void:
	place(p, y, d)
	enabled = true
	hold = d
	speed = v
	_pose()


func unstage() -> void:
	hold = NAN
	place(_roam(), 0.0)
	_effects(0.0)


var hold := NAN


func _fwd() -> Vector3:
	return Vector3(sin(yaw), 0, cos(yaw))


## --- Geometria del corpo ---------------------------------------------------------------

func _raw(d: float) -> Vector3:
	# d = metri dietro la testa.
	if d <= 0.0:
		var q := pos + _fwd() * -d
		return Vector3(q.x, depth, q.z)
	if d < _frac:
		return _hist[-1].lerp(Vector3(pos.x, depth, pos.z), 1.0 - d / maxf(_frac, 0.001))
	var k := d - _frac
	var i := int(k)
	if i >= HIST - 1:
		return _hist[0]
	return _hist[HIST - 1 - i].lerp(_hist[HIST - 2 - i], k - i)


func profile(d: float) -> float:
	return _raw(d).y


func ground(p: Vector3) -> float:
	var s: Sector = box.sector
	return (s.height(p.x, p.z) * 2.0 + s.height(p.x + 7, p.z) + s.height(p.x - 7, p.z) + s.height(p.x, p.z + 7) + s.height(p.x, p.z - 7)) / 6.0


func point(d: float) -> Vector3:
	var r := _raw(d)
	return Vector3(r.x, ground(r) + r.y, r.z)


## Telaio del corpo a d metri dalla punta: x destra, y dorso, z avanti.
func frame(d: float) -> Transform3D:
	var p := point(d)
	var f := (point(d - 2.0) - point(d + 2.0)).normalized()
	var ph := (head - d) * 0.055 + head * 0.02
	var r := Vector3.UP.cross(f).normalized()
	p += r * 0.9 * sin(ph) * clampf(d / 17.0, 0.0, 1.0)
	var up := f.cross(r).normalized().rotated(f, 0.16 * sin((head - d) * 0.045 + 1.0))
	r = up.cross(f)
	return Transform3D(Basis(r, up, f), p)


## Punto sulla pelle: d dalla punta, x di lato dalla carena.
func skin(d: float, x: float) -> Vector3:
	# Le ossa sono rigide: si interpola fra le due vicine, come fa la mesh.
	var u := d / STEP - 0.5
	var i := clampi(int(floor(u)), 0, BONES - 2)
	var w := clampf(u - i, 0.0, 1.0)
	w = w * w * (3.0 - 2.0 * w)
	var row: Array = _top[clampi(int(d * 2.0), 0, _top.size() - 1)]
	var xs := [0.0, 0.4, 0.8, 1.4, 2.4, 3.6]
	var a := absf(x)
	var h: float = row[5]
	for k in 5:
		if a <= xs[k + 1]:
			h = lerpf(row[k], row[k + 1], (a - xs[k]) / (xs[k + 1] - xs[k]))
			break
	var fa := frame(i * STEP)
	var fb := frame((i + 1) * STEP)
	var pa := fa * Vector3(x, h, i * STEP - d)
	var pb := fb * Vector3(x, h, (i + 1) * STEP - d)
	return pa.lerp(pb, w)


## Punto del corpo piu' vicino a p sul piano: Vector2(d, distanza).
func nearest(p: Vector3, d0 := 6.0, d1 := 100.0) -> Vector2:
	var best := Vector2(0, INF)
	var d := d0
	while d <= d1:
		var r := _raw(d)
		var l := Vector2(r.x - p.x, r.z - p.z).length()
		if l < best.y:
			best = Vector2(d, l)
		d += 2.0
	return best


## --- Comportamento -----------------------------------------------------------------------

func _target() -> Vector3:
	return box.player.global_position


func _go(s: W) -> void:
	if s == state:
		return
	state = s
	t = 0.0
	if s == W.NEAR:
		_show = 0.0
		_armed = active
	if box.eco.log_on:
		print("  verme: %s  allarme %.2f  distanza %.0f m" % [NAMES[s], box.eco.heat, Vector2(pos.x - _target().x, pos.z - _target().z).length()])


func call_to(p: Vector3) -> void:
	goal = p
	_go(W.CALLED)
	slow = 0.0


func _process(dt: float) -> void:
	if not box.ready_done or not enabled:
		return
	dt = minf(dt, 0.05)
	t += dt
	if is_nan(hold):
		_think(dt)
	_advance(dt)
	_peak = -20.0
	for i in range(0, 118, 6):
		_peak = maxf(_peak, _raw(i).y)
	visible = _peak > -9.5
	if visible:
		_pose()
	_effects(dt)
	if box.player.state in [Narem.S.MOUNTING, Narem.S.RIDING, Narem.S.DISMOUNTING]:
		box.player.ride_update(dt)


func _think(dt: float) -> void:
	var e: Ecology = box.eco
	var p := _target()
	var to := Vector3(p.x - pos.x, 0, p.z - pos.z)
	var dist := to.length()
	var safe: bool = e.on_rock or box.player.state in [Narem.S.RIDING, Narem.S.CUTSCENE, Narem.S.DEAD]
	_lost = _lost + dt if safe else 0.0
	var want_d := -13.0
	var want_v := 7.0
	match state:
		W.ROAM:
			if Vector2(goal.x - pos.x, goal.z - pos.z).length() < 25.0 or t > 40.0 or (dist < 85.0 and t > 6.0):
				goal = _roam()
				t = 0.0
			if e.thump != Vector3.INF:
				call_to(e.thump)
			elif e.heat > Ecology.HEAR and not safe:
				_go(W.NEAR)
		W.NEAR:
			# Gira largo attorno al rumore: solco visibile, ancora a distanza.
			var side := to.normalized().cross(Vector3.UP) * (52.0 if sin(_phase) > 0.0 else -52.0)
			goal = e.heard + side * clampf(1.6 - e.heat * 1.4, 0.3, 1.0)
			# Chi si muove in fretta lo vede attraversare la rotta davanti a se', non alle spalle.
			var tv: Vector3 = box.rover.velocity if box.player.state == Narem.S.DRIVING else box.player.velocity
			tv.y = 0.0
			if tv.length() > 3.0:
				# Lo affianca a una cinquantina di metri, un po' avanti: corre con lui prima di decidere.
				var r := tv.normalized().cross(Vector3.UP)
				var flank := signf(r.dot(-to)) if absf(r.dot(to)) > 6.0 else 1.0
				goal = p + tv * 1.6 + tv.normalized() * 42.0 + r * flank * 50.0
				want_v = clampf(tv.length() + 9.0, 16.0, 25.0)
				# Dorso scoperto quando e' di fianco: l'incontro si vede, non si indovina.
				if _armed and dist > 30.0 and dist < 120.0 and tv.dot(-to) > -0.45 * tv.length() * dist and t > 5.0:
					_show = 5.0

			want_v = maxf(want_v, 17.0 if dist > 110.0 else 12.0)
			want_d = -13.0 if dist > 190.0 else -7.9
			# Mai emergere sotto i piedi: se il rumore lo sorprende vicino, prima si allontana in profondita'.
			if not _armed:
				_armed = dist > 95.0 or t > 12.0
				goal = pos - to.normalized() * 60.0
				want_v = 18.0
				want_d = -13.0
				t = minf(t, 12.0)
			_show = maxf(0.0, _show - dt)
			if _show > 0.0 and _armed:
				want_d = -2.6
			if e.thump != Vector3.INF:
				call_to(e.thump)
			elif e.heat > Ecology.HUNT and not safe and t > 4.0:
				_go(W.HUNT)
			elif e.heat < 0.22 or _lost > 9.0:
				_go(W.DIVE)
		W.HUNT:
			goal = e.heard
			var hv: Vector3 = box.rover.velocity if box.player.state == Narem.S.DRIVING else box.player.velocity
			hv.y = 0.0
			goal += hv * 2.0
			want_v = clampf(hv.length() + 6.0, 15.5, 24.0)
			want_d = -6.3 if dist > 60.0 else -7.2
			if _lost > 5.0 or e.heat < 0.40:
				_go(W.DIVE)
			elif dist < 46.0 and t > 3.0 and _facing(to) > 0.75:
				var o: CharacterBody3D = box.rover if box.player.state == Narem.S.DRIVING else box.player
				var v := Vector3(o.velocity.x, 0, o.velocity.z)
				var q := p + (v * 1.4).limit_length(20.0)
				if box.sector.rock_dist(q.x, q.z) > 13.0:
					strike_at = Vector3(q.x, box.sector.height(q.x, q.z), q.z)
					_go(W.STRIKE)
					struck.emit(strike_at)
		W.STRIKE:
			# Preavviso: la sabbia ribolle nel punto del colpo prima che la testa emerga.
			goal = strike_at + _fwd() * 30.0
			var ds := Vector2(strike_at.x - pos.x, strike_at.z - pos.z).length()
			var ahead := _fwd().dot(Vector3(strike_at.x - pos.x, 0, strike_at.z - pos.z)) > 0.0
			want_v = clampf(ds / maxf(1.9 - t, 0.25), 11.0, 26.0) if ahead else 14.0
			want_d = -8.4 if ahead and ds > 27.0 else (6.0 if ahead or ds < 34.0 else -9.0)
			if t < 9.0 and depth > -4.0 and hits == 0:
				_try_hit()
			if (not ahead and ds > 62.0) or t > 11.0:
				e.heat *= 0.55
				_go(W.DIVE)
		W.DIVE:
			strike_at = Vector3.INF
			hits = 0
			want_v = 11.0
			if t < 0.1:
				goal = _roam()
			if t > 14.0:
				_go(W.ROAM)
				goal = _roam()
			if e.thump != Vector3.INF and t > 3.0:
				call_to(e.thump)
		W.CALLED:
			_called(dt, dist)
			return
		W.RIDDEN:
			return
	_phase += dt * 0.12
	_steer(dt, want_v, want_d)


func _facing(to: Vector3) -> float:
	return _fwd().dot(to.normalized())


## Meta di pattuglia: sabbia aperta, mai addosso al giocatore.
func _roam() -> Vector3:
	var p := _target()
	var best := pos
	var bs := -INF
	for i in 14:
		var q := Vector3(_rng.randf_range(-205, 205), 0, _rng.randf_range(-20, 205))
		var d := Vector2(q.x - p.x, q.z - p.z).length()
		var s := -absf(d - 150.0) - (400.0 if box.sector.rock_dist(q.x, q.z) < 24.0 else 0.0) + _rng.randf() * 40.0
		if s > bs:
			bs = s
			best = q
	return best


## Richiamo: passa di fianco al segnalatore, rallenta e ascolta. E' la finestra per salire.
func _called(dt: float, _dist: float) -> void:
	var e: Ecology = box.eco
	if e.thump == Vector3.INF and slow <= 0.0:
		_go(W.DIVE)
		return
	var c := e.thump if e.thump != Vector3.INF else goal
	var to := Vector3(c.x - pos.x, 0, c.z - pos.z)
	var d := to.length()
	var v := 15.0
	var dd := -7.6 if d < 200.0 else -12.0
	if slow > 0.0:
		slow -= dt
		v = 4.2
		dd = -1.9
		goal = pos + _fwd() * 40.0
		if slow <= 0.0:
			_go(W.DIVE)
			e.thump = Vector3.INF
	else:
		# Mira a un punto otto metri a lato del segnalatore.
		var s := to.normalized().cross(Vector3.UP)
		goal = c + s * 8.5 * call_side
		if d < 75.0:
			dd = -5.4
			v = 9.0
		if d < 30.0:
			dd = -1.9
			v = 6.5
		if d < 11.0:
			slow = 17.0
	_steer(dt, v, dd)


func _steer(dt: float, v: float, d: float) -> void:
	var to := Vector3(goal.x - pos.x, 0, goal.z - pos.z)
	var want := atan2(to.x, to.z) if to.length() > 3.0 else yaw
	want = _avoid(want)
	var lim := clampf(speed / 24.0, 0.18, 0.75)
	turn = lerpf(turn, clampf(wrapf(want - yaw, -PI, PI) * 1.3, -lim, lim), 1.0 - exp(-2.2 * dt))
	yaw = wrapf(yaw + turn * dt, -PI, PI)
	speed = move_toward(speed, v, 6.5 * dt)
	# La salita non supera mai la pendenza che il corpo puo' seguire.
	depth = move_toward(depth, d, clampf(speed * 0.72, 1.5, 12.0) * dt)


## Devia dalla roccia e dai confini guardando avanti a due distanze.
func _avoid(want: float) -> float:
	var s: Sector = box.sector
	var best := want
	var cost := INF
	for k in [0.0, 0.35, -0.35, 0.75, -0.75, 1.3, -1.3, 2.0, -2.0]:
		var a: float = want + k
		var c := absf(k) * 6.0 + absf(wrapf(a - yaw, -PI, PI)) * 1.5
		for l: float in [14.0, 30.0, 48.0]:
			var q := pos + Vector3(sin(a), 0, cos(a)) * l
			var r := s.rock_dist(q.x, q.z)
			c += clampf(15.0 - r, 0.0, 15.0) * (3.0 if l < 20.0 else 1.6)
			c += maxf(0.0, maxf(absf(q.x), absf(q.z)) - 226.0) * 2.0
		if c < cost:
			cost = c
			best = a
	return best


func _advance(dt: float) -> void:
	var st := speed * dt
	pos += _fwd() * st
	pos.x = clampf(pos.x, -250.0, 250.0)
	pos.z = clampf(pos.z, -90.0, 250.0)
	head += st
	_frac += st
	while _frac >= 1.0:
		_frac -= 1.0
		var q := pos - _fwd() * _frac
		_hist.remove_at(0)
		_hist.append(Vector3(q.x, depth, q.z))


func _try_hit() -> void:
	var o: CharacterBody3D = box.rover if box.player.state == Narem.S.DRIVING else box.player
	if box.player.state in [Narem.S.RIDING, Narem.S.CUTSCENE, Narem.S.DEAD, Narem.S.MOUNTING]:
		return
	var p := o.global_position
	var n := nearest(p, 0.0, 16.0)
	if n.y < 6.8 and absf(p.y - point(n.x).y) < 8.0 and not box.eco.on_rock:
		hits += 1
		box.struck_by_worm(o, _fwd())


## --- Cavalcata ---------------------------------------------------------------------------

## Finestra di presa: verme lento, dorso basso, fianco vicino.
func grab(p: Vector3) -> Vector2:
	if state != W.CALLED or slow <= 0.0 or speed > 6.0:
		return Vector2(0, INF)
	return nearest(p, 14.0, 44.0)


func ride_begin() -> void:
	_go(W.RIDDEN)
	box.eco.thump = Vector3.INF
	slow = 0.0
	hits = 0


func ride_end() -> void:
	_go(W.DIVE)
	goal = _roam()


## Guida con inerzia: st -1..1, th -1..1.
func ride_steer(st: float, th: float, dt: float) -> void:
	var s: Sector = box.sector
	var a := yaw - st * 0.9
	var av := _avoid(a)
	var push := clampf(wrapf(av - a, -PI, PI), -1.0, 1.0)
	var q := pos + _fwd() * 34.0
	var near := s.rock_dist(q.x, q.z)
	var v := lerpf(11.5, 17.5, clampf(th, 0.0, 1.0)) if th >= 0.0 else lerpf(11.5, 4.2, -th)
	if near < 14.0:
		v = minf(v, 5.0)
	var w := -st * clampf(speed / 32.0, 0.16, 0.40) + push * 0.5
	turn = lerpf(turn, w, 1.0 - exp(-1.5 * dt))
	yaw = wrapf(yaw + turn * dt, -PI, PI)
	speed = move_toward(speed, v, 3.4 * dt)
	depth = move_toward(depth, -1.5 + 0.7 * sin(head * 0.045), 1.6 * dt)


## --- Aspetto -----------------------------------------------------------------------------

func _pose() -> void:
	var inv := _sk.global_transform.affine_inverse()
	for i in BONES:
		_sk.set_bone_global_pose(i, inv * frame(i * STEP) * _rest[i])


func _effects(dt: float) -> void:
	var show := _peak > -9.5
	if show:
		var tr := PackedVector4Array()
		for i in 24:
			var d := -9.0 + i * 6.2
			var p := _raw(d)
			var pr := p.y
			var up := remap(clampf(pr, -9.5, -4.5), -9.5, -4.5, 0.0, 2.7) if pr < -4.5 else 1.7
			up *= clampf(i / 2.5, 0.05, 1.0)
			if d > LENGTH:
				up = -0.45 * clampf((pr + 9.5) * 0.5, 0.0, 1.0)
			tr.append(Vector4(p.x, p.z, up, 7.4 if pr < -4.5 else 8.6))
		for m: ShaderMaterial in box.sector.sand:
			m.set_shader_parameter("trail", tr)
			m.set_shader_parameter("trail_n", 24)
	elif _shown:
		for m: ShaderMaterial in box.sector.sand:
			m.set_shader_parameter("trail_n", 0)
	_shown = show
	for i in 5:
		var d := 3.0 + i * 24.0
		var p := point(d)
		var q := point(d - 3.0) - p
		_dust[i].global_position = Vector3(p.x, ground(p) + 0.6, p.z)
		_dust[i].rotation.y = atan2(q.x, q.z)
		_dust[i].emitting = profile(d) > -8.3 and speed > 2.0
	_burst.emitting = state == W.STRIKE and strike_at != Vector3.INF and t < 2.6
	if _burst.emitting:
		_burst.global_position = strike_at + Vector3.UP * 0.4
	# Tremore: si sente prima di vedere.
	var cp: Vector3 = box.cam.global_position
	var near := nearest(cp, 0.0, 110.0).y
	tremor = clampf(1.0 - near / 150.0, 0.0, 1.0) * clampf((_peak + 13.5) / 5.0, 0.0, 1.0)
	if state == W.STRIKE and strike_at != Vector3.INF:
		tremor = maxf(tremor, clampf(1.1 - strike_at.distance_to(cp) / 60.0, 0.0, 1.0))
	if tremor > 0.05:
		box.cam.shake(tremor * tremor * (0.30 if state == W.RIDDEN else 0.46))


var _shown := false
var tremor := 0.0


func _physics_process(_dt: float) -> void:
	# Dopo un riposizionamento le sagome restano spente finche' sono ferme al loro posto: niente velocita' fittizie.
	_fresh = maxi(0, _fresh - 1)
	for i in _prox.size():
		var d := (i * 2 + 1) * STEP
		var on := visible and profile(d) > -5.2 and state != W.RIDDEN
		_prox[i].collision_layer = 8 if on and _fresh == 0 and _solid[i] else 0
		_solid[i] = on
		if on:
			var f := frame(d)
			_prox[i].global_transform = Transform3D(Basis.looking_at(f.basis.z), f.origin)
	if visible and state != W.RIDDEN and box.player.state in [Narem.S.FOOT, Narem.S.DRIVING]:
		_push(box.rover if box.player.state == Narem.S.DRIVING else box.player)


## Chi si trova sul percorso viene scostato dalla fisica, senza spostamenti istantanei.
func _push(o: Node3D) -> void:
	var p := o.global_position
	var n := nearest(p, 0.0, 114.0)
	if n.y > 8.0 or profile(n.x) < -5.5:
		return
	var b := point(n.x)
	if absf(p.y - b.y) > 9.0:
		return
	var k := Vector3(p.x - b.x, 0, p.z - b.z)
	k = k.normalized() if k.length() > 0.1 else _fwd().cross(Vector3.UP)
	o.shove = k * minf((8.0 - n.y) * 5.0, 14.0)