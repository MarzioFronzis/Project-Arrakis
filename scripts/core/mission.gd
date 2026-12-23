class_name Mission
extends Node
## Regia del capitolo I: macchina a passi con ID stabili, checkpoint ed eventi idempotenti.

signal step_changed(id: String)

const RIDE := ["ride1", "ride2", "ride3", "arrive"]

var world: World
var steps: Array = []
var index := -1
var step := ""
var flags := {}
var checkpoint := {}
var gates := 0
var ship: Node3D
var ship_t := -1.0
var finished := false
var _t := 0.0
var _npc := {}
var _cine := {}
var _markers := {}
var _parts := {}
var _safe_t := 0.0
var _far_warn := 0.0


func _ready() -> void:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/mission.json"))
	steps = v["steps"]
	_populate()


func _populate() -> void:
	var f := world.field
	var r := f.place("refuge")
	_npc["tessa"] = _make_npc("tessa", f.at(r.x + 8.2, r.z - 5.0), {"robe": Color("#5f7376"), "sash": Color("#c08a4a"), "under": Color("#3d3a38"), "tall": 0.97})
	var p := f.place("pass")
	_npc["iram"] = _make_npc("iram", f.at(p.x + 4.0, p.z + 5.6), {"robe": Color("#7a4a36"), "sash": Color("#c9b48a"), "under": Color("#40342c"), "elder": true, "tall": 1.0})
	# Figure di sfondo del rifugio.
	for q: Array in [[-10.5, -3.0, "#94784f"], [11.5, 8.0, "#6d5140"], [-6.0, 18.5, "#a58a62"]]:
		_npc["extra%d" % int(q[0])] = _make_npc("extra%d" % int(q[0]), f.at(r.x + q[0], r.z + q[1]), {"robe": Color(q[2] as String), "tall": 0.94 + 0.004 * absf(q[0])})
	for n: String in ["crest1", "crest2", "crest3"]:
		var m := Props.wind_marker(f, n)
		world.add_child(m)
		_markers[n] = m
		world.add_interactable(n, m, 3.4, "prompt_marker", _raise.bind(n), func() -> bool: return step == n)
	# Il segnalatore si e' rotto: tre pezzi fra le lastre, in qualunque ordine.
	var a := f.place("ash")
	for q: Array in [["part1", -5.0, 17.0, 0.0], ["part2", 9.0, -16.0, 0.0], ["part3", 0.0, 0.0, 0.8]]:
		var d := Props.signaler_part(q[0])
		d.position = f.at(a.x + q[1], a.z + q[2], q[3])
		world.add_child(d)
		_parts[q[0]] = d
		world.add_interactable(q[0], d, 4.6 if q[3] > 0.0 else 3.0, "prompt_take", _take.bind(q[0]), func() -> bool: return step == "signaler" and not flags.has(q[0]))
	for q: Array in [["mirsa", "extra-10"], ["dorel", "extra-6"]]:
		world.add_interactable(q[0], _npc[q[1]], 3.0, "prompt_give", _give.bind(q[0]), func() -> bool: return step == "deliver" and not flags.has(q[0]))
	world.add_interactable("tessa", _npc["tessa"], 3.0, "prompt_talk", _talk_tessa, func() -> bool: return step == "tessa" and not world.dialogue.busy())
	world.add_interactable("iram", _npc["iram"], 3.2, "prompt_talk", _talk_iram, func() -> bool: return step in ["iram", "iram2"] and not world.dialogue.busy())
	for at: String in ["refuge", "pass"]:
		var c := Node3D.new()
		c.position = Props.cistern_pos(f, at)
		world.add_child(c)
		world.add_interactable("water_" + at, c, 3.9, "prompt_water", _drink, func() -> bool: return world.player.water < 97.0 or step == "water")


func _make_npc(n: String, p: Vector3, d: Dictionary) -> Node3D:
	var m := CharacterModel.new()
	for k: String in d:
		m.set(k, d[k])
	m.build()
	m.position = p
	m.name = n
	m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	world.add_child(m)
	var b := StaticBody3D.new()
	b.collision_layer = 1
	b.collision_mask = 0
	var c := CollisionShape3D.new()
	var s := CapsuleShape3D.new()
	s.radius = 0.35
	s.height = 1.75
	c.shape = s
	c.position.y = 0.9
	b.add_child(c)
	m.add_child(b)
	var o := world.field.place("refuge") if p.x < 0 else p + Vector3(-1, 0, -0.6)
	m.rotation.y = atan2(-(o.x - p.x), -(o.z - p.z))
	return m


# --- Avvio, salvataggio, ripristino ---------------------------------------

func start(d: Dictionary) -> void:
	var id: String = d.get("step", "")
	if id == "" or _index(id) < 0:
		_place_start()
		_goto("wake")
		save()
		return
	restore(d)


func _place_start() -> void:
	var f := world.field
	var r := f.place("refuge")
	world.player.health = 100.0
	world.player.water = 70.0
	_put_player(f.at(r.x - 10.0, r.z + 1.0, 0.1), -PI * 0.42)
	world.vehicle.place(f.at(r.x + 2.0, r.z - 27.0, 0.3), 0.0)


func _put_player(p: Vector3, y: float) -> void:
	world.streamer.warm(p)
	world.vehicle.driver = null
	world.player.set_mode(Player.Mode.FOOT)
	world.player.teleport(p, y)
	world.camera.snap(y)


func save() -> void:
	var f := world.field
	var p := world.player.global_position
	if world.player.mode != Player.Mode.FOOT and world.player.mode != Player.Mode.CUTSCENE:
		p = _anchor_pos()
	checkpoint = {
		"seed": f.world_seed, "step": _safe_step(), "pos": Save.arr(p), "yaw": world.camera.yaw,
		"vehicle": Save.arr(world.vehicle.global_position), "vehicle_yaw": world.vehicle.rotation.y,
		"health": world.player.health, "water": world.player.water, "signaler": world.has_signaler,
		"gates": gates, "flags": flags.duplicate(), "time": world.time_played, "finished": finished,
	}
	if Save.write(checkpoint.duplicate(true)):
		world.hud.saved()
	else:
		world.hud.toast("toast_save_fail")


## Durante richiamo e cavalcata si riparte sempre dalla posa del segnalatore.
func _safe_step() -> String:
	if step == "observe":
		return "observe_place"
	if step == "mount" or step in RIDE:
		return "call_place"
	if step == "epilogue":
		return "free"
	return step


func _anchor_pos() -> Vector3:
	var f := world.field
	if step == "mount" or step in RIDE:
		var c := f.place("call")
		var p := f.place("pass")
		var d := (p - c).normalized()
		return f.at(c.x + d.x * 22.0, c.z + d.z * 22.0, 0.2)
	if world.player.mode == Player.Mode.DRIVING:
		return world.vehicle.global_position + world.vehicle.global_basis.x * 2.6 + Vector3.UP
	return world.player.global_position


func restore(d: Dictionary) -> void:
	checkpoint = d.duplicate(true)
	var f := world.field
	flags = (d.get("flags", {}) as Dictionary).duplicate()
	gates = int(d.get("gates", 0))
	finished = bool(d.get("finished", false))
	world.has_signaler = bool(d.get("signaler", false))
	world.time_played = float(d.get("time", 0.0))
	world.cancel_mount()
	world.clear_thumper()
	world.worm.silence(20.0)
	_end_cine(false)
	if world.dialogue.busy():
		world.dialogue._cb = Callable()
		world.dialogue.stop()
	var p := Save.v3(d.get("pos"), f.place("refuge", 0.3))
	if not f.inside(p.x, p.z):
		p = f.place("refuge", 0.3)
	p.y = maxf(p.y, f.height(p.x, p.z) + 0.1)
	_put_player(p, float(d.get("yaw", 0.0)))
	world.player.health = maxf(70.0, float(d.get("health", 100.0)))
	world.player.water = maxf(50.0, float(d.get("water", 100.0)))
	world.player.stamina = 100.0
	world.player.invulnerable = 3.0
	var v := Save.v3(d.get("vehicle"), p)
	v.y = f.height(v.x, v.z) + 0.3
	world.vehicle.place(v, float(d.get("vehicle_yaw", 0.0)))
	for n: String in _markers:
		(_markers[n].get_node("Pole") as Node3D).rotation.z = 0.0 if flags.has(n) else 1.15
	for n: String in _parts:
		(_parts[n] as Node3D).visible = not (flags.has(n) or world.has_signaler)
	_goto(d["step"], true)


func respawn() -> void:
	restore(checkpoint)
	world.hud.fade(0.0, 0.9)


func _index(id: String) -> int:
	for i in steps.size():
		if steps[i]["id"] == id:
			return i
	return -1


func def() -> Dictionary:
	return steps[index] if index >= 0 else {}


func advance(from: String) -> void:
	if step == from and index + 1 < steps.size():
		_goto(steps[index + 1]["id"])


func _goto(id: String, restoring := false) -> void:
	index = _index(id)
	step = id
	_t = 0.0
	_safe_t = 0.0
	world.hud.objective(def().get("objective", ""))
	step_changed.emit(id)
	_enter(restoring)
	if def().get("checkpoint", false) and not restoring:
		save()


## Destinazione corrente per bussola e mappa.
func target() -> Vector3:
	var f := world.field
	match def().get("target", ""):
		"": return Vector3.INF
		"tessa": return _npc["tessa"].global_position
		"iram": return _npc["iram"].global_position
		"cistern": return Props.cistern_pos(f)
		"vehicle": return world.vehicle.global_position
		"deliver": return _nearest({"mirsa": _npc["extra-10"], "dorel": _npc["extra-6"]})
		"parts": return _nearest(_parts) if _near("ash", 60.0) else f.place("ash")
		"gate": return f.place("gate%d" % (gates + 1)) if gates < 3 else f.place("threshold")
		var n: return f.place(n)
	return Vector3.INF


## Il piu' vicino fra gli elementi non ancora completati.
func _nearest(d: Dictionary) -> Vector3:
	var best := Vector3.INF
	for n: String in d:
		var p: Vector3 = (d[n] as Node3D).global_position
		if not flags.has(n) and (best == Vector3.INF or p.distance_to(world.target_pos()) < best.distance_to(world.target_pos())):
			best = p
	return best


func may_call(p: Vector3) -> bool:
	if step == "observe_place":
		return p.distance_to(world.field.place("call")) < 45.0
	return step in ["call_place", "free"]


func may_mount() -> bool:
	return step in ["mount", "free"]


func wants_dismount() -> bool:
	return step == "free" or (step == "arrive" and _near("threshold", 125.0))


func _near(n: String, r: float) -> bool:
	var p := world.field.place(n)
	var q := world.target_pos()
	return Vector2(p.x - q.x, p.z - q.z).length() < r


# --- Ingressi di passo ----------------------------------------------------

func _enter(restoring: bool) -> void:
	var w := world
	var at := w.atmosphere
	w.worm.enabled = step in ["flee", "free"]
	match step:
		"wake":
			at.set_mood("dawn")
			Audio.music("refuge")
			_intro()
		"tessa", "water", "deliver", "car":
			at.set_mood("dawn")
			Audio.music("refuge")
		"crest1", "crest2":
			at.set_mood("day", 0.0 if restoring else 60.0)
			Audio.music("desert")
		"crest3":
			at.set_mood("day", 0.0 if restoring else 30.0)
			Audio.music("desert")
		"signaler":
			at.set_mood("front", 0.0 if restoring else 45.0)
			Audio.music("desert")
		"flee":
			at.set_mood("storm", 0.0 if restoring else 14.0)
			Audio.music("")
			w.worm.cooldown = 0.0
			w.worm.alert = 0.0
			w.dialogue.play("storm")
		"iram":
			at.set_mood("storm")
			w.worm.silence(9999.0)
		"observe_place":
			at.set_mood("amber", 0.0 if restoring else 40.0)
			Audio.music("refuge")
		"observe":
			w.dialogue.play("observe")
		"iram2":
			pass
		"call_place":
			at.set_mood("amber", 0.0 if restoring else 20.0)
			Audio.music("refuge")
		"mount":
			w.dialogue.play("call")
		"ride1":
			at.set_mood("amber")
			Audio.music("ride")
			if not flags.has("ride_talk"):
				flags["ride_talk"] = true
				w.dialogue.play("ride_start")
			while gates > 0 and step in ["ride1", "ride2", "ride3"] and _index(step) - _index("ride1") < gates:
				index += 1
				step = steps[index]["id"]
			w.hud.objective(def().get("objective", ""))
			if gates >= 2:
				_start_ship()
		"arrive":
			w.dialogue.play("ride_end")
		"epilogue":
			_epilogue()
		"free":
			w.worm.cooldown = 40.0
			at.set_mood("amber")
			Audio.music("desert")


func event(e: String) -> void:
	match e:
		"enter_vehicle": advance("car")
		"placed":
			if step == "observe_place": advance("observe_place")
			elif step == "call_place": advance("call_place")
		"mounted":
			if step == "mount":
				advance("mount")
			elif step == "free":
				Audio.music("ride")
		"dismounted":
			if step == "arrive" and _near("threshold", 140.0):
				advance("arrive")
			elif step in RIDE:
				world.hud.toast("toast_again")
				_goto("call_place")
			elif step == "free":
				Audio.music("desert")
		"call_over":
			if step == "observe":
				advance("observe")
			elif step == "mount" and world.player.mode == Player.Mode.FOOT:
				world.hud.toast("toast_again")
				_goto("call_place")


func _process(dt: float) -> void:
	_t += dt
	if not _cine.is_empty():
		_run_cine(dt)
	_ship(dt)
	var w := world
	match step:
		"flee":
			# Il primo incontro e' garantito, ma sempre a distanza di fuga.
			if _t > 6.0 and w.worm.state == Worm.State.QUIET and not flags.has("met") and w.player.mode == Player.Mode.DRIVING and absf(w.vehicle.speed) > 5.0:
				w.worm.cooldown = 0.0
				w.worm.alert = maxf(w.worm.alert, 4.6)
			if w.worm.state == Worm.State.APPROACH and not flags.has("met"):
				flags["met"] = true
				w.dialogue.play("worm_seen")
			if _near("pass", 64.0) and w.field.on_rock(w.target_pos()):
				_safe_t += dt
				if _safe_t > 0.8:
					advance("flee")
		"signaler":
			if _near("ash", 160.0) and not flags.has("ash_seen"):
				flags["ash_seen"] = true
				w.dialogue.play("ash")
		"ride1", "ride2", "ride3":
			var n := "gate%d" % (gates + 1)
			if gates < 3 and _near(n, 55.0):
				gates += 1
				Audio.play("gate", -4.0)
				if gates == 2:
					_start_ship()
				if gates == 1:
					w.dialogue.play("ride_mid")
				advance(step)
		"arrive":
			if _near("threshold", 125.0) and not flags.has("hint_off"):
				flags["hint_off"] = true
				w.hud.toast("toast_dismount")
	# Regione lontana dall'obiettivo durante la cavalcata: solo un avviso, mai blocchi.
	_far_warn = maxf(0.0, _far_warn - dt)
	for n: String in ["tessa", "iram"]:
		var m: CharacterModel = _npc[n]
		var d := w.player.global_position - m.global_position
		if d.length() < 9.0:
			m.rotation.y = lerp_angle(m.rotation.y, atan2(-d.x, -d.z), 1.0 - exp(-3.0 * dt))


# --- Azioni ---------------------------------------------------------------

func _talk_tessa() -> void:
	world.dialogue.play("tessa", func() -> void: advance("tessa"), true)


func _drink() -> void:
	world.player.water = 100.0
	world.player.act(1.0)
	Audio.play("water", -3.0)
	if step == "water":
		world.dialogue.play("water")
		advance("water")


func _raise(n: String) -> void:
	if flags.has(n):
		return
	flags[n] = true
	world.player.act(1.5)
	Audio.play("clank", -10.0, 0.8)
	var pole := _markers[n].get_node("Pole") as Node3D
	create_tween().tween_property(pole, "rotation:z", 0.0, 1.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	world.dialogue.play(n)
	advance(n)


func _give(n: String) -> void:
	if flags.has(n):
		return
	flags[n] = true
	world.player.act(1.2)
	Audio.play("water", -5.0, 1.1)
	world.dialogue.play(n)
	if flags.has("mirsa") and flags.has("dorel"):
		advance("deliver")


func _take(n: String) -> void:
	if flags.has(n):
		return
	flags[n] = true
	world.player.act(1.2)
	(_parts[n] as Node3D).visible = false
	Audio.play("pickup", -3.0)
	var got := _parts.keys().filter(func(k: String) -> bool: return flags.has(k)).size()
	if got >= _parts.size():
		world.has_signaler = true
		advance("signaler")
	else:
		world.dialogue.play("part%d" % got)
		save()


func _talk_iram() -> void:
	var s := step
	world.dialogue.play("iram" if s == "iram" else "iram2", func() -> void: advance(s), true)


# --- Nave e titolo --------------------------------------------------------

func _start_ship() -> void:
	if ship:
		return
	ship = Props.ship()
	ship.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	world.add_child(ship)
	ship_t = 0.0
	ship.position = Vector3(-1900, 1150, -1250)
	ship.rotation.y = 0.9
	Audio.play("ship", 2.0)


func _ship(dt: float) -> void:
	if ship == null or ship_t < 0.0:
		return
	ship_t += dt
	var k := clampf(ship_t / 75.0, 0, 1)
	# Discesa lenta oltre l'orizzonte sud-ovest della Soglia.
	ship.position = Vector3(-1900, lerpf(1150.0, 190.0, 1.0 - pow(1.0 - k, 2.2)), -1250)
	ship.rotation.y = 0.9 + k * 0.25
	world.camera.shake(0.12 if ship_t < 9.0 else 0.0)
	if ship_t > 7.0 and not flags.has("ship_talk"):
		flags["ship_talk"] = true
		world.dialogue.play("ship")
	if ship_t > 17.0 and not flags.has("title"):
		flags["title"] = true
		world.hud.title_card()


# --- Cinematiche in-engine ------------------------------------------------

func play_cine(shots: Array, cb: Callable) -> void:
	_cine = {"shots": shots, "i": 0, "t": 0.0, "cb": cb}
	world.player.set_mode(Player.Mode.CUTSCENE)
	world.camera.cinematic = true
	world.hud.letterbox(true)


func _run_cine(dt: float) -> void:
	if Input.is_action_just_pressed("skip") or Input.is_action_just_pressed("jump"):
		_end_cine(true)
		return
	var s: Dictionary = _cine.shots[_cine.i]
	_cine.t += dt
	var k := smoothstep(0.0, 1.0, clampf(_cine.t / s.dur, 0, 1))
	world.camera.cine((s.a as Vector3).lerp(s.b, k), (s.la as Vector3).lerp(s.lb, k), s.get("fov", 48.0))
	if _cine.t >= s.dur:
		_cine.i += 1
		_cine.t = 0.0
		if _cine.i >= _cine.shots.size():
			_end_cine(true)


func _end_cine(run_cb: bool) -> void:
	if _cine.is_empty():
		return
	var cb: Callable = _cine.cb
	_cine = {}
	world.camera.cinematic = false
	world.hud.letterbox(false)
	world.player.set_mode(Player.Mode.FOOT)
	world.camera.snap(world.player.rotation.y)
	if run_cb:
		cb.call()


func in_cine() -> bool:
	return not _cine.is_empty()


func _intro() -> void:
	var r := world.field.place("refuge")
	var p := world.player.global_position
	world.hud.fade(1.0, 0.0)
	world.hud.fade(0.0, 2.5)
	world.dialogue.play("intro")
	play_cine([
		{"a": r + Vector3(-95, 42, -150), "b": r + Vector3(-45, 34, -120), "la": r + Vector3(0, 8, 0), "lb": r + Vector3(0, 6, 0), "dur": 7.0, "fov": 46.0},
		{"a": r + Vector3(16, 5, -14), "b": r + Vector3(9, 3.4, -9), "la": p + Vector3(0, 1.5, 0), "lb": p + Vector3(0, 1.4, 0), "dur": 5.5, "fov": 44.0},
		{"a": p + Vector3(2.4, 1.7, -2.0), "b": p + Vector3(1.6, 1.6, -2.4), "la": p + Vector3(0, 1.45, 0), "lb": p + Vector3(0, 1.5, 0), "dur": 4.0, "fov": 40.0},
	], func() -> void:
		if world.dialogue.busy():
			world.dialogue.stop()
		advance("wake"))


func _epilogue() -> void:
	var r := world.field.place("threshold")
	_start_ship()
	ship_t = maxf(ship_t, 45.0)
	var p := world.player.global_position
	var away := (ship.position - p)
	away.y = 0
	away = away.normalized()
	world.dialogue.play("epilogue")
	play_cine([
		{"a": p - away * 7.0 + Vector3(2.5, 2.4, 0), "b": p - away * 10.0 + Vector3(3.5, 4.5, 0), "la": p + away * 60.0 + Vector3(0, 14, 0), "lb": p + away * 60.0 + Vector3(0, 16, 0), "dur": 9.0, "fov": 52.0},
		{"a": r + Vector3(30, 20, 30), "b": r + Vector3(44, 34, 42), "la": r + away * 200.0 + Vector3(0, 40, 0), "lb": r + away * 200.0 + Vector3(0, 46, 0), "dur": 9.0, "fov": 50.0},
	], func() -> void:
		if world.dialogue.busy():
			world.dialogue.stop()
		finished = true
		advance("epilogue")
		save()
		world.hud.show_conclusion())
