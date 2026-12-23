class_name Chapter
extends Node3D
## Capitolo I. Passi con ID stabili letti da data/m6r.json; ogni passo ha una sola condizione di uscita, idempotente.
## Non tocca l'ecologia: verme e fauna reagiscono solo al rumore e alla vicinanza.

const WELL := Vector3(35, 0, -189)
const DEVICE := Vector3(-75, 0, 180)
const CISTERN := Vector3(-30, 0, -44)
const RECEIVER := Vector3(-34.6, 0, -46.6)
const FLAG := Vector3(55, 0, 61)
const GATES := [Vector3(60, 0, 135), Vector3(112, 0, 182), Vector3(186, 0, 150)]
const GATE_YAW := [0.15, 0.95, 2.45]
const MARKERS := [Vector3(-52, 0, 4), Vector3(-60, 0, 58), Vector3(-66, 0, 112)]
const WRECK := Vector3(-113, 0, 31)
const IRAM_A := Vector3(80, 0, 38)
const IRAM_B := Vector3(143, 0, 103)
const SHIP_DIR := Vector3(-0.52, 0, 0.854)

signal step_done(id: String)
signal line_shown(id: String)

var box: Node
var hud: M6RHud
var data := {}
var steps: Array = []
var i_step := 0
var flags := {}
var running := false
var free := false
var cine := false
var cine_log: Array = []
var save_path := "user://m6r_capitolo1.json"
var log_on := false
var time := 0.0
var step_time := 0.0
var step: Dictionary:
	get: return steps[i_step]

var _spots := {}
var _queue: Array = []
var _line_t := 0.0
var _gap := 0.0
var _voice: AudioStreamPlayer
var _speaker := ""
var _sneak := 0.0
var _noisy := 0.0
var _gate := 0
var _seen := false
var _obj := ""
var _fell := false
var _sig: Node3D
var _hammer: Node3D
var _sig_t := 0.0
var _ship: Node3D
var _cam: Camera3D
var _skip := false
var _marks: Array[Node3D] = []
var _busy := false
var _ride_seen := 0.0
var _heard_worm := false


func _ready() -> void:
	data = JSON.parse_string(FileAccess.get_file_as_string("res://data/m6r.json"))
	steps = data.steps
	Save.path = save_path
	_voice = AudioStreamPlayer.new()
	_voice.bus = "Voice"
	add_child(_voice)
	hud = M6RHud.new()
	hud.box = box
	hud.ch = self
	add_child(hud)
	_cam = Camera3D.new()
	_cam.near = 0.1
	_cam.far = 9000.0
	add_child(_cam)
	_build()


func _build() -> void:
	var l: Life = box.life
	l.prop("cistern", "cistern", CISTERN, 0.5, true, 0.06)
	l.prop("cistern", "cistern", WELL, 2.2, true, 0.06)
	l.prop("signaler", "base", RECEIVER, 0.4, true, 0.10)
	l.prop("signaler", "hammer", RECEIVER, 0.4, false, 0.10)
	l.props["dev"] = l.prop("signaler", "base", DEVICE, 1.2, true, 0.10)
	l.props["dev2"] = l.prop("signaler", "hammer", DEVICE, 1.2, false, 0.10)
	l.prop("wreck", "wreck", WRECK, 2.1, true, 0.12)
	for k in 3:
		_marks.append(_flag(MARKERS[k], k * 1.9))
		_lean(k, 1.12)
	_flag(FLAG, 0.8)
	for k in 3:
		var s := Basis(Vector3.UP, GATE_YAW[k]) * Vector3(17, 0, 0)
		_flag(GATES[k] + s, GATE_YAW[k])
		_flag(GATES[k] - s, GATE_YAW[k])
	_sig = Node3D.new()
	add_child(_sig)
	for p: String in ["base", "hammer"]:
		var m := MeshInstance3D.new()
		m.mesh = Bug.parts("signaler")[0][p]
		m.material_override = Bug.parts("signaler")[1]
		_sig.add_child(m)
		if p == "hammer":
			_hammer = m
	_sig.visible = false
	_ship = MeshInstance3D.new()
	(_ship as MeshInstance3D).mesh = Bug.parts("ship")[0]["ship"]
	(_ship as MeshInstance3D).material_override = Bug.parts("ship")[1]
	_ship.visible = false
	add_child(_ship)
	for k in 7:
		var g := MeshInstance3D.new()
		var q := SphereMesh.new()
		q.radius = 2.4
		q.height = 4.8
		g.mesh = q
		var e := StandardMaterial3D.new()
		e.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		e.albedo_color = Color(4.0, 2.7, 1.5)
		e.disable_fog = true
		g.material_override = e
		g.position = Vector3(16 * sin(k * 2.1), -22, 300 - k * 100)
		_ship.add_child(g)
	_spots = {
		"tessa": {"who": "tessa", "r": 2.6, "label": "u_talk"},
		"dorel": {"who": "dorel", "r": 2.6, "label": "u_talk"},
		"mirsa": {"who": "mirsa", "r": 2.6, "label": "u_talk"},
		"iram": {"who": "iram", "r": 2.8, "label": "u_talk"},
		"receiver": {"at": RECEIVER, "r": 1.9, "label": "u_receiver", "act": ["look", 0.0, 3.2]},
		"water": {"at": CISTERN, "r": 3.1, "label": "u_water", "act": ["pickup", 0.4, 4.4]},
		"device": {"at": DEVICE, "r": 2.9, "label": "u_device", "act": ["wrench", 1.2, 6.8]},
		"wreck": {"at": WRECK, "r": 3.4, "label": "u_wreck", "act": ["look", 0.0, 3.0]},
		"well": {"at": WELL, "r": 3.1, "label": "u_well", "act": ["pickup", 0.4, 4.4]},
		"signaler": {"node": _sig, "r": 2.0, "label": "u_signaler", "act": ["pickup", 0.6, 3.0]},
	}
	for k in 3:
		_spots["m%d" % k] = {"at": MARKERS[k], "r": 2.4, "label": "u_marker", "act": ["pickup", 0.6, 4.0]}


func _flag(p: Vector3, yaw: float) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	n.global_transform = Transform3D(Basis(Vector3.UP, yaw), box.sector.at(p.x, p.z, -0.04))
	for k: String in ["pole", "flag"]:
		var m := MeshInstance3D.new()
		m.mesh = Bug.parts("marker")[0][k]
		m.material_override = Bug.parts("marker")[1]
		n.add_child(m)
	return n


## Il segnavento caduto ruota attorno alla base finche' non viene rialzato.
func _lean(k: int, a: float) -> void:
	_marks[k].basis = Basis(Vector3.UP, k * 1.9) * Basis(Vector3.RIGHT, a)
	_marks[k].position.y = box.sector.height(MARKERS[k].x, MARKERS[k].z) + 0.10 * a


## --- Avvio, salvataggio, ripresa ---------------------------------------------------------

func begin(id := "", quiet := false) -> void:
	hush()
	free = false
	running = true
	flags = {}
	i_step = _index(id) if id != "" else 0
	_apply(true)
	if id == "":
		box.rover.place(box.sector.at(-24, -30, 0.3), deg_to_rad(-150))
		box.player.teleport(box.sector.at(-38, -31, 0.1), PI)
		box.cam.snap(deg_to_rad(-160))
		if not quiet:
			await _opening()
	checkpoint()


func explore() -> void:
	free = true
	running = true
	flags = {"signaler": true}
	i_step = _index("free")
	_apply(true)


func resume() -> bool:
	hush()
	var d := Save.read()
	if d.is_empty() or _index(String(d.step)) < 0:
		return false
	free = false
	running = true
	i_step = _index(String(d.step))
	flags = (d.get("flags", {}) as Dictionary).duplicate()
	_gate = clampi(int(d.get("gate", 0)), 0, 2)
	_apply(true)
	var p := Save.v3(d.pos)
	var y := float(d.get("yaw", 0.0))
	box.player.teleport(box.sector.at(p.x, p.z, 0.1), y)
	box.cam.snap(y)
	box.safe_spot = p
	var r: Array = d.get("rover", [])
	if r.size() == 3:
		box.rover.place(box.sector.at(r[0], r[1], 0.4), float(r[2]))
	return true


func _index(id: String) -> int:
	for k in steps.size():
		if steps[k].id == id:
			return k
	return -1


func checkpoint() -> void:
	if free or not running:
		return
	var p: Vector3 = box.player.global_position
	var y: float = box.player.global_rotation.y
	if not box.player.state in [Narem.S.FOOT, Narem.S.CUTSCENE, Narem.S.INTERACTION] or not box.eco.on_rock:
		p = box.safe_spot
		y = box._safe_yaw
	var r: Rover = box.rover
	Save.write({"step": step.id, "pos": Save.arr(p), "yaw": y, "seed": 7, "flags": flags, "gate": _gate,
		"rover": [r.global_position.x, r.global_position.z, r.rotation.y]})


## Porta il mondo allo stato previsto dal passo: vale per avvio, ripresa e salto. Ripetibile senza effetti doppi.
func _apply(hard := false) -> void:
	step_time = 0.0
	_sneak = 0.0
	_seen = false
	_heard_worm = false
	var id: String = step.id
	var at := func(a: String) -> bool: return i_step >= _index(a)
	var w := "day"
	if id == "c3_escape":
		w = "storm"
	elif at.call("c4_iram") and not free:
		w = "sunset"
	if box.weather != w:
		if hard:
			box.set_light(w)
		else:
			_weather(w)
	var dev: bool = at.call("c3_escape") or free
	for k: String in ["dev", "dev2"]:
		box.life.props[k].visible = not dev
	for c in box.life.props["dev"].get_children():
		(c as StaticBody3D).collision_layer = 0 if dev else 1
	if at.call("c4_iram"):
		flags["signaler"] = true
	for k in 3:
		_lean(k, 0.0 if flags.has("m%d" % k) else 1.12)
	var ir: Person = box.life.people["iram"]
	if (at.call("c5_threshold") or (id == "c4_gates" and _gate >= 2)) and not free:
		if ir.global_position.distance_to(box.sector.at(IRAM_B.x, IRAM_B.z)) > 5.0:
			ir.routine[0] = [IRAM_B, 150.0, "idle", 1e9, 0.0, 7.0]
			ir.set_at(IRAM_B, deg_to_rad(150))
	elif hard:
		ir.routine[0] = [IRAM_A, 200.0, "idle", 1e9, 0.0, 7.0]
		ir.set_at(IRAM_A, deg_to_rad(200))
	_ship.visible = flags.has("ship")
	if _ship.visible:
		_ship_at(1.0)
	_objective()


func _weather(w: String) -> void:
	hud.dust(1.5, 4.0)
	await get_tree().create_timer(1.65).timeout
	box.set_light(w)


func _advance() -> void:
	var id: String = step.id
	if log_on:
		print("  passo %s completato a %.0f s (durata %.0f s)" % [id, time, step_time])
	var q: String = step.quest
	step_done.emit(id)
	if i_step < steps.size() - 1:
		i_step += 1
	_apply()
	checkpoint()
	if step.quest != q and step.id != "free":
		hud.title(Loc.t(step.quest), "", 2.4)


## --- Ciclo -------------------------------------------------------------------------------

func _process(dt: float) -> void:
	if not running or get_tree().paused:
		return
	time += dt
	step_time += dt
	_talk(dt)
	_signaler(dt)
	if cine:
		return
	_ambient()
	_check(dt)
	_objective()


func _check(dt: float) -> void:
	var pl: Narem = box.player
	var p := pl.global_position
	if step.has("near") and not _busy:
		var n: Array = step.near
		if Vector2(p.x - n[0], p.z - n[1]).length() < n[2] and (not step.get("rock", false) or box.eco.on_rock) and (not step.get("foot", false) or (pl.state == Narem.S.FOOT and pl.is_on_floor())):
			match step.id:
				"c2_reach":
					play("k_site")
				"c3_escape":
					flags["loud"] = _heard_worm
					play("k_safe_loud" if _heard_worm else "k_safe_quiet")
				"c5_threshold":
					_ship_scene()
					return
			_advance()
			return
	match step.id:
		"c4_gait":
			if not box.eco.on_rock and pl.state == Narem.S.FOOT:
				if pl.sneak:
					_sneak += pl.speed * dt
				_noisy = _noisy + dt if box.eco.noise > 0.18 else 0.0
				if _noisy > 1.2:
					_noisy = -8.0
					_sneak = 0.0
					play("k_gait_no")
			if Vector2(p.x - FLAG.x, p.z - FLAG.z).length() < 5.0:
				if _sneak > 9.0:
					play("k_gait_ok")
					_advance()
				elif step_time > 4.0 and _sneak < 1.0:
					box.say(Loc.t("gait_again"), 0.5)
		"c4_ride":
			if pl.state == Narem.S.RIDING:
				flags["rode"] = true
				play("k_ride")
				_advance()
		"c4_gates":
			_fell = pl.state == Narem.S.FOOT
			var g: Vector3 = GATES[_gate]
			if Vector2(p.x - g.x, p.z - g.z).length() < 24.0:
				_gate += 1
				if _gate == 1:
					play("k_ride2") if pl.state == Narem.S.RIDING else null
				if _gate >= 3:
					_gate = 2
					play("k_arrive")
					_advance()
				else:
					_apply()
					checkpoint()


func _objective() -> void:
	var o: String = step.obj
	var g := Vector3.INF
	if step.has("near"):
		g = Vector3(step.near[0], 0, step.near[1])
	elif step.has("at"):
		g = Vector3(step.at[0], 0, step.at[1])
	elif step.has("use"):
		g = _where(step.use)
	match step.id:
		"c1_kit":
			g = _where("water") if not flags.has("water") else _where("dorel")
		"c4_ride":
			if box.worm.slow > 0.0 and box.worm.state == Creature.W.CALLED:
				o = "o_grab"
			elif box.eco.thump != Vector3.INF:
				o = "o_wait"
			g = _sig.global_position if _sig.visible else g
		"c4_gates":
			g = GATES[_gate]
			if _fell:
				o = "o_gates_fell"
	hud.goal = g
	var opt := ""
	hud.side = Vector3.INF
	if flags.has("well"):
		opt = "o_well_back"
		hud.side = _where("mirsa")
	elif flags.has("well_known"):
		opt = "o_well"
		hud.side = WELL
	hud.objective(step.quest, o, opt)


## Battute d'ambiente: una volta sola, legate a cio' che il giocatore vede davvero.
func _ambient() -> void:
	var p: Vector3 = box.player.global_position
	var once := func(f: String, seq: String) -> void:
		if not flags.has(f):
			flags[f] = true
			play(seq)
	if step.id == "c2_reach":
		for k in 3:
			if p.distance_to(box.sector.at(MARKERS[k].x, MARKERS[k].z)) < 26.0:
				once.call("a_crest", "k_crest")
		if Vector2(p.x + 63, p.z - 84).length() < 16.0 or Vector2(p.x + 90, p.z - 90).length() < 16.0:
			once.call("a_track", "k_track")
	var w: Creature = box.worm
	if not free and i_step >= _index("c2_reach") and w.exposed and w.nearest(p, 0.0, 110.0).y < 140.0 and w.state in [Creature.W.NEAR, Creature.W.HUNT, Creature.W.STRIKE]:
		_heard_worm = true
		if i_step <= _index("c3_escape"):
			once.call("a_worm", "k_worm")
	if step.id == "c4_ride" and w.state == Creature.W.CALLED and w.visible:
		once.call("a_obs", "k_observe")


## --- Interazioni ---------------------------------------------------------------------------

func _where(k: String) -> Vector3:
	var s: Dictionary = _spots[k]
	if s.has("who"):
		return box.life.people[s.who].global_position
	if s.has("node"):
		return (s.node as Node3D).global_position
	return box.sector.at(s.at.x, s.at.z)


func _can(k: String) -> bool:
	var at := func(a: String) -> bool: return i_step >= _index(a)
	match k:
		"receiver": return step.id == "c1_receiver"
		"water": return step.id == "c1_kit" and not flags.has("water")
		"device": return step.id == "c2_device"
		"wreck": return not flags.has("wreck") and not free
		"well": return flags.has("well_known") and not flags.has("well")
		"signaler": return _sig.visible
		"iram": return at.call("c4_iram") and not free
		"m0", "m1", "m2": return not flags.has(k) and not free
	return true


## Punto d'uso raggiungibile adesso, il piu' vicino.
func current() -> String:
	if not running or cine or _busy or box.player.state != Narem.S.FOOT or not box.player.is_on_floor():
		return ""
	var best := ""
	var bd := INF
	for k: String in _spots:
		if not _can(k):
			continue
		var q := _where(k)
		var p: Vector3 = box.player.global_position
		var d := Vector2(q.x - p.x, q.z - p.z).length()
		if d < float(_spots[k].r) and d < bd and absf(q.y - p.y) < 3.0:
			best = k
			bd = d
	return best


func prompt() -> String:
	var k := current()
	if k == "" or talking():
		return ""
	var s: Dictionary = _spots[k]
	return "%s  %s%s" % [Settings.hint("interact"), Loc.t(s.label), " · " + String(box.life.people[s.who].id).capitalize() if s.has("who") else ""]


func use() -> bool:
	var k := current()
	if k == "":
		return false
	var s: Dictionary = _spots[k]
	if s.has("act"):
		_busy = true
		await box.player.act(s.act[0], s.act[1], s.act[2], _where(k))
		_busy = false
		if box.player.state == Narem.S.DEAD:
			return true
	_used(k)
	return true


func _used(k: String) -> void:
	match k:
		"tessa":
			if step.id == "c1_tessa":
				play("k_tessa")
				_advance()
			else:
				_chat("k_tessa_idle")
		"receiver":
			play("k_receiver")
			_advance()
		"water":
			flags["water"] = true
			play("k_water")
			_kit()
		"dorel":
			if step.id == "c1_kit" and not flags.has("wrench"):
				flags["wrench"] = true
				play("k_dorel")
				_kit()
			else:
				_chat("k_dorel_idle")
		"mirsa":
			if flags.has("well"):
				flags.erase("well")
				flags.erase("well_known")
				flags["rope"] = true
				play("k_mirsa2")
				box.say(Loc.t("rope_gift"), 6.0)
				checkpoint()
			elif not flags.has("well_known") and not flags.has("rope"):
				flags["well_known"] = true
				play("k_mirsa")
			else:
				_chat("k_mirsa_idle")
		"iram":
			if step.id == "c4_iram":
				play("k_iram_loud" if flags.get("loud", false) else "k_iram_quiet")
				_advance()
			else:
				_chat("k_iram_idle")
		"device":
			play("k_device")
			_advance()
		"wreck":
			flags["wreck"] = true
			play("k_wreck")
		"well":
			flags["well"] = true
			play("k_well")
			checkpoint()
		"signaler":
			_sig.visible = false
			box.eco.thump = Vector3.INF
		"m0", "m1", "m2":
			flags[k] = true
			var j := int(k.substr(1))
			create_tween().tween_method(func(a: float) -> void: _lean(j, a), 1.12, 0.0, 1.6).set_trans(Tween.TRANS_SINE)
			var n := 0
			for q in 3:
				n += int(flags.has("m%d" % q))
			play("k_m%d" % n)


func _kit() -> void:
	if flags.has("water") and flags.has("wrench"):
		play("k_go")
		_advance()


func _chat(seq: String) -> void:
	if _queue.is_empty() and _line_t <= 0.0:
		play(seq)


## --- Segnalatore -------------------------------------------------------------------------

func plant() -> void:
	if not running or cine or _busy or not flags.has("signaler") or box.player.state != Narem.S.FOOT or not box.player.is_on_floor():
		return
	if not free and i_step < _index("c4_ride"):
		return
	var f: Vector3 = -box.player.global_basis.z
	var p: Vector3 = box.player.global_position + f * 0.9
	if box.sector.rock_dist(p.x, p.z) < 12.0:
		box.say(Loc.t("on_rock"), 2.5)
		return
	_busy = true
	await box.player.act("pickup", 0.6, 3.4, p)
	_busy = false
	if box.player.state != Narem.S.FOOT:
		return
	_sig.global_transform = Transform3D(Basis.IDENTITY, box.sector.at(p.x, p.z, -0.10))
	_sig.visible = true
	_sig_t = 80.0
	box.eco.thump = _sig.global_position
	if step.id == "c4_ride" and not flags.has("a_call"):
		flags["a_call"] = true
		play("k_call")


func _signaler(dt: float) -> void:
	if not _sig.visible:
		return
	_sig_t -= dt
	var on: bool = _sig_t > 0.0 and box.eco.thump != Vector3.INF
	var u := fposmod(time, 1.15) / 1.15
	var y := 0.0
	if on:
		y = 0.10 * smoothstep(0.0, 0.7, u) * (1.0 - smoothstep(0.80, 0.86, u))
	_hammer.position.y = lerpf(_hammer.position.y, y, 1.0 - exp(-30.0 * dt))
	if on and u < 0.86 and u + dt / 1.15 >= 0.86 and box.sound:
		box.sound.thump(_sig.global_position)
	if _sig_t <= 0.0 and box.eco.thump != Vector3.INF and box.worm.slow <= 0.0:
		box.eco.thump = Vector3.INF
	# Passaggio finito senza presa: Iram rassicura, si puo' ripiantare subito.
	if step.id == "c4_ride" and not on and box.player.state == Narem.S.FOOT and box.worm.state == Creature.W.DIVE and not flags.has("a_miss"):
		flags["a_miss"] = true
		play("k_miss")


## --- Dialoghi -----------------------------------------------------------------------------

func play(seq: String) -> void:
	for id: String in data.sequences[seq]:
		_queue.append(id)


func voice(id: String) -> AudioStream:
	var p := "res://assets/m6r/voice/%s/%s.ogg" % [Loc.lang(), id]
	return load(p) if ResourceLoader.exists(p) else null


func _talk(dt: float) -> void:
	if _line_t > 0.0:
		_line_t -= dt
		if _line_t <= 0.0:
			hud.subtitle("", "")
			_gap = 0.35
		return
	if _gap > 0.0:
		_gap -= dt
		return
	if _queue.is_empty():
		return
	var id: String = _queue.pop_front()
	say_line(id)


func say_line(id: String) -> void:
	var e: Dictionary = Loc.lines[id]
	var s := voice(id)
	var t := Loc.line(id)
	_line_t = s.get_length() + 0.25 if s else 1.3 + t.length() * 0.058
	hud.subtitle(Loc.speaker(id), t)
	if s:
		_voice.stream = s
		_voice.play()
	line_shown.emit(id)
	var who: String = e.speaker
	if who != "narem" and e.get("style", "") != "radio":
		var q: Person = box.life.people[who]
		if q.global_position.distance_to(box.player.global_position) < 14.0:
			q.say(_line_t + 0.3)


func talking() -> bool:
	return _line_t > 0.0 or not _queue.is_empty()


func hush() -> void:
	_queue.clear()
	_line_t = 0.0
	_voice.stop()
	hud.subtitle("", "")


## --- Scene -----------------------------------------------------------------------------------

func _unhandled_input(e: InputEvent) -> void:
	if not running:
		return
	if cine and (e.is_action_pressed("skip") or e.is_action_pressed("interact")):
		_skip = true
		get_viewport().set_input_as_handled()
	elif e.is_action_pressed("map") and not cine:
		hud.toggle_map()
	elif e.is_action_pressed("m6r_plant"):
		plant()


## shots: [posizione a, b, sguardo a, b, fov a, b, secondi, sequenza]
func _film(shots: Array) -> void:
	cine = true
	_skip = false
	hud.bars = 1.0
	_cam.make_current()
	for s: Array in shots:
		if s[7] != "":
			play(s[7])
		# L'inquadratura attende la fine della battuta: mai una voce tagliata dal montaggio.
		var dur: float = s[6]
		var say := 0.0
		for id: String in _queue:
			var v := voice(id)
			say += v.get_length() + 0.65 if v else 0.0
		dur = maxf(dur, say + 0.5)
		var t := 0.0
		while t < dur and not _skip:
			var u := smoothstep(0.0, 1.0, t / dur)
			_cam.fov = lerpf(s[4], s[5], u)
			var p: Vector3 = (s[0] as Vector3).lerp(s[1], u)
			# Respiro minimo della mano: mai un binario perfetto.
			p += Vector3(sin(time * 0.7), sin(time * 0.93 + 1.0), sin(time * 0.61 + 2.0)) * 0.012
			p.y = maxf(p.y, box.sector.height(p.x, p.z) + 0.35)
			_cam.global_position = p
			_cam.look_at((s[2] as Vector3).lerp(s[3], u))
			if _ship.visible and _ship_u >= 0.0:
				_ship_u = minf(1.0, _ship_u + get_process_delta_time() / 22.0)
				_ship_at(_ship_u)
			await get_tree().process_frame
			t += get_process_delta_time()
		if _skip:
			break
	if _skip:
		hush()
	cine_log.append({"skipped": _skip})
	hud.bars = 0.0
	box.cam.cam.make_current()
	cine = false


var _ship_u := -1.0


func _opening() -> void:
	var pl: Narem = box.player
	pl.set_state(Narem.S.CUTSCENE)
	box._fade(0.0, 2.2)
	var g := func(x: float, y: float, z: float) -> Vector3: return box.sector.at(x, z, y)
	pl.teleport(box.sector.at(-27, 12, 0.1), PI)
	pl.set_state(Narem.S.CUTSCENE)
	var tessa: Person = box.life.people["tessa"]
	tessa.set_at(CISTERN + Vector3(-1.9, 0, 1.6), deg_to_rad(-130))
	tessa.routine[0] = [CISTERN + Vector3(-1.9, 0, 1.6), -130.0, "look", 60.0, 0.0, 6.0]
	get_tree().create_timer(6.0).timeout.connect(func() -> void:
		if cine:
			pl.script_move = box.sector.at(-34, -12))
	hud.title(Loc.t(data.chapter), Loc.t("chapter_one"), 3.2)
	await _film([
		[g.call(6, 13, 34), g.call(-4, 8, 22), g.call(-36, 3, -48), g.call(-36, 2, -48), 50.0, 44.0, 7.5, ""],
		[g.call(-25.6, 1.7, 15.8), g.call(-25.9, 1.65, 14.9), g.call(-30, 1.5, 0), g.call(-34, 1.3, -20), 40.0, 40.0, 7.0, "k_open1"],
		[g.call(-26.4, 1.75, -39.6), g.call(-27.0, 1.6, -40.0), g.call(-31.6, 1.35, -42.6), g.call(-31.6, 1.35, -42.6), 38.0, 34.0, 6.5, "k_open2"],
		[g.call(-41.5, 2.4, -27.0), g.call(-39.6, 2.1, -27.6), g.call(-33, 1.0, -14), g.call(-36, 1.0, -26), 46.0, 50.0, 6.0, ""]])
	pl.script_move = Vector3.INF
	pl.teleport(box.sector.at(-36, -26, 0.1), 0.0)
	box.cam.snap(0.0)


func _ship_at(u: float) -> void:
	var o: Vector3 = Vector3(158, 0, 108) + SHIP_DIR * 1750.0
	var h := lerpf(760.0, 330.0, 1.0 - pow(1.0 - u, 2.2))
	_ship.global_transform = Transform3D(Basis(Vector3.UP, 0.35), Vector3(o.x, h, o.z))


func _ship_scene() -> void:
	_busy = true
	flags["ship"] = true
	var pl: Narem = box.player
	pl.set_state(Narem.S.CUTSCENE)
	var ir: Person = box.life.people["iram"]
	var look := atan2(-SHIP_DIR.x, -SHIP_DIR.z)
	# Campo libero a sud-ovest della Soglia: i due guardano l'orizzonte insieme.
	var spot := _overlook()
	var r := SHIP_DIR.cross(Vector3.UP)
	box._fade(1.0, 0.5)
	await get_tree().create_timer(0.6).timeout
	pl.teleport(spot + Vector3.UP * 0.1, look)
	pl.set_state(Narem.S.CUTSCENE)
	var q := spot + r * 1.55 - SHIP_DIR * 0.2
	ir.routine[0] = [q, rad_to_deg(look), "idle", 1e9, 0.0, 7.0]
	ir.set_at(q, look)
	_ship.visible = true
	_ship_u = 0.0
	_ship_at(0.0)
	box._fade(0.0, 0.9)
	var b := func(s: float, up: float, d: float) -> Vector3:
		var p := spot + r * s + SHIP_DIR * d
		return Vector3(p.x, spot.y + up, p.z)
	var far := spot + SHIP_DIR * 1750.0
	var hi := Vector3(far.x, 620, far.z)
	var lo := Vector3(far.x, 330, far.z)
	await _film([
		[b.call(3.6, 1.45, 4.6), b.call(3.0, 1.5, 4.2), b.call(0.6, 1.45, 0.0), b.call(0.6, 1.5, 0.0), 40.0, 38.0, 5.5, "k_ship1"],
		[b.call(0.8, 1.9, -4.6), b.call(0.7, 1.8, -4.0), Vector3(far.x, 420, far.z), hi * 0.35 + lo * 0.65, 52.0, 48.0, 7.5, "k_ship2"],
		[b.call(-6, 3.0, 12), b.call(-4, 3.2, 16), hi * 0.4 + lo * 0.6, lo, 24.0, 21.0, 7.5, "k_ship3"],
		[b.call(-1.6, 1.0, -3.4), b.call(-2.6, 1.6, -6.2), b.call(0, 1.9, 6) * 0.8 + lo * 0.2, b.call(0, 1.9, 6) * 0.86 + lo * 0.14, 50.0, 54.0, 8.5, "k_ship4"]])
	_ship_u = 1.0
	_ship_at(1.0)
	pl.teleport(spot + Vector3.UP * 0.1, look)
	box.cam.snap(look)
	_busy = false
	_advance()
	hud.title(Loc.t("q5"), Loc.t("chapter_end"), 5.0)


func _overlook() -> Vector3:
	var best := Vector3(143, 0, 103)
	var bs := -INF
	for x in range(130, 172, 3):
		for z in range(96, 142, 3):
			if box.sector.rock_dist(x, z) > 0.5 or box.sector.normal(x, z, 1.5).y < 0.95 or not box._clear(Vector3(x, 0, z), 1.4):
				continue
			# Vista sgombra verso la nave e quota alta.
			var s: float = box.sector.height(x, z)
			var free_view := true
			for d: float in [4.0, 9.0, 16.0, 28.0]:
				var q := Vector3(x, 0, z) + SHIP_DIR * d
				if box.sector.height(q.x, q.z) > s + 1.0 or (d < 20.0 and not box._clear(q, 1.0)):
					free_view = false
			if free_view and s > bs:
				bs = s
				best = Vector3(x, 0, z)
	return box.sector.at(best.x, best.z)