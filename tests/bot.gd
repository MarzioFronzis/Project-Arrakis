class_name Bot
extends Node
## Giocatore automatico: agisce solo tramite azioni di input e orientamento della camera.

var qa: Node
var skip := false
var log_steps: Array[String] = []
var steered_during_title := false


func _w() -> World:
	return qa.w


func release() -> void:
	for a: String in Settings.ACTIONS:
		if Input.is_action_pressed(a):
			Input.action_release(a)


func _yaw_to(p: Vector3, from: Vector3) -> float:
	return atan2(-(p.x - from.x), -(p.z - from.z))


func walk(p: Vector3, r: float, sec: float, run := false) -> bool:
	var w := _w()
	var last := w.player.global_position
	var stuck := 0
	for i in int(sec * 60):
		var q := w.player.global_position
		if Vector2(p.x - q.x, p.z - q.z).length() < r:
			release()
			return true
		if w.player.mode != Player.Mode.FOOT:
			release()
			return false
		var off := 0.0
		if i % 60 == 59:
			stuck = stuck + 1 if q.distance_to(last) < 0.8 else 0
			last = q
		if stuck > 0:
			off = 1.2 if (i / 90) % 2 == 0 else -1.2
		w.camera.yaw = _yaw_to(p, q) + off
		Input.action_press("forward")
		if run:
			Input.action_press("sprint")
		await get_tree().physics_frame
	release()
	return false


func _steer(yaw: float, goal: float, dead := 0.06) -> void:
	var d := angle_difference(yaw, goal)
	if absf(d) < dead:
		Input.action_release("left")
		Input.action_release("right")
	elif d > 0:
		Input.action_release("right")
		Input.action_press("left", clampf(absf(d) * 2.2, 0.25, 1.0))
	else:
		Input.action_release("left")
		Input.action_press("right", clampf(absf(d) * 2.2, 0.25, 1.0))


func drive(p: Vector3, r: float, sec: float) -> bool:
	var w := _w()
	var v := w.vehicle
	var last := v.global_position
	var back := 0
	var side := 0.0
	var turns := 0
	for i in int(sec * 60):
		if w.player.mode != Player.Mode.DRIVING:
			release()
			return false
		var q := v.global_position
		var d := Vector2(p.x - q.x, p.z - q.z).length()
		if d < r:
			break
		if i % 90 == 89:
			if q.distance_to(last) < 1.5:
				back = 80
				turns += 1
				side = 1.3 if turns % 2 == 1 else -1.3
			last = q
		var goal := _yaw_to(p, q)
		# Aggira gli affioramenti minori lungo la rotta.
		for o: Array in w.field.rocks:
			var c := Vector2(o[0] - q.x, o[1] - q.z)
			if c.length() < o[2] + 45.0 and Vector2(p.x - o[0], p.z - o[1]).length() > o[2] + 5.0 and c.length() > o[2] * 0.6:
				var a := angle_difference(goal, atan2(-c.x, -c.y))
				var need := atan2(o[2] + 12.0, c.length())
				if absf(a) < need:
					goal += a - need if a > 0 else a + need
		if back > 0:
			back -= 1
			Input.action_release("forward")
			Input.action_press("back")
			Input.action_release("left")
			Input.action_release("right")
		else:
			Input.action_release("back")
			side = move_toward(side, 0.0, 0.0065)
			goal += side
			_steer(v.rotation.y, goal)
			var fast := absf(angle_difference(v.rotation.y, goal)) < 0.7 and (d > 45.0 or v.speed < 7.0)
			if fast or v.speed < 5.0:
				Input.action_press("forward")
			else:
				Input.action_release("forward")
		await get_tree().physics_frame
	release()
	var q2 := v.global_position
	if Vector2(p.x - q2.x, p.z - q2.z).length() >= r + 2.0:
		return false
	Input.action_press("jump")
	await qa.until(func() -> bool: return absf(v.speed) < 0.5, 4.0)
	release()
	return true


func leave_car() -> bool:
	for i in 5:
		await qa.tap("interact")
		if _w().player.mode == Player.Mode.FOOT:
			await qa.frames(15)
			return true
		await qa.frames(20)
	return false


func enter_car() -> bool:
	if not await walk(_w().vehicle.global_position, 3.2, 40.0):
		return false
	await qa.tap("interact")
	return _w().player.mode == Player.Mode.DRIVING


func call_and_mount() -> bool:
	var w := _w()
	await qa.tap("interact")
	if w.thumper == null:
		return false
	var spot := w.thumper.global_position
	# Aspetta dal lato opposto alla sabbia aperta, come insegna Iram.
	var safe := spot - w.open_direction(spot) * 14.0
	await walk(safe, 2.0, 15.0)
	if not await qa.until(func() -> bool: return w.worm.mountable and w.worm.mount_distance(w.player.global_position) < 34.0, 70.0):
		return false
	for i in 60 * 35:
		if w.can_mount():
			release()
			await qa.tap("interact")
			return await qa.until(func() -> bool: return w.player.mode == Player.Mode.RIDING, 5.0)
		# Punta al fianco, a meta' corpo.
		var best := w.worm.sample(30.0)
		for s in range(4, 20):
			var q := w.worm.sample(s * Worm.SPACING)
			if q.distance_to(w.player.global_position) < best.distance_to(w.player.global_position):
				best = q
		w.camera.yaw = _yaw_to(best, w.player.global_position)
		Input.action_press("forward")
		Input.action_press("sprint")
		await get_tree().physics_frame
	release()
	return false


## Porta il verme verso sabbia senza ostacoli prima di misurare le curve.
func clear_area() -> void:
	var w := _w()
	for i in 60 * 40:
		var q := w.worm.pos
		var free := w.field.inside(q.x, q.z, 210.0)
		for o: Array in w.field.rocks:
			if Vector2(o[0] - q.x, o[1] - q.z).length() < o[2] + 105.0:
				free = false
		if free:
			break
		_steer(w.worm.yaw, _yaw_to(Vector3(60, 0, -560) if q.x > 100 else Vector3(-60, 0, -560), q))
		await get_tree().physics_frame
	release()
	await qa.frames(60)


func ride(p: Vector3, r: float, sec: float) -> bool:
	var w := _w()
	for i in int(sec * 60):
		if w.player.mode != Player.Mode.RIDING:
			release()
			return false
		var q := w.worm.pos
		if Vector2(p.x - q.x, p.z - q.z).length() < r:
			release()
			return true
		_steer(w.worm.yaw, _yaw_to(p, q), 0.1)
		if w.worm.stability < 45.0:
			Input.action_release("left")
			Input.action_release("right")
			if w.worm.grip_cd <= 0.0:
				Input.action_press("jump")
		else:
			Input.action_release("jump")
		if w.worm.target_speed < 17.0:
			Input.action_press("forward")
		else:
			Input.action_release("forward")
		if w.mission.flags.has("title") and w.hud._title.modulate.a > 0.5 and absf(w.worm.turn) > 0.05:
			steered_during_title = true
		await get_tree().physics_frame
	release()
	return false


func dismount() -> bool:
	var w := _w()
	for i in 12:
		await qa.tap("interact")
		if w.player.mode == Player.Mode.DISMOUNTING:
			break
		await qa.frames(45)
	return await qa.until(func() -> bool: return w.player.mode in [Player.Mode.FOOT, Player.Mode.CUTSCENE], 14.0)


func _talk_done(from: String) -> bool:
	var w := _w()
	for i in 60 * 90:
		if w.mission.step != from:
			return true
		if skip and i % 12 == 0:
			await qa.tap("skip")
		await get_tree().physics_frame
	return false


func _pause_quiet() -> void:
	# Lascia finire le battute, come farebbe un giocatore attento.
	if not skip:
		await qa.until(func() -> bool: return not _w().dialogue.busy(), 40.0)


func _crest(n: String) -> bool:
	var w := _w()
	if not await drive(w.field.place(n), 9.0, 120.0):
		return _stop("guida " + n)
	if not await leave_car():
		return _stop("uscita " + n)
	if not await walk(w.field.place(n), 2.6, 40.0):
		return _stop("a piedi " + n)
	await qa.tap("interact")
	if not w.mission.flags.has(n):
		return _stop("segnavento " + n)
	await _pause_quiet()
	await qa.frames(100)
	return true


func _stop(why: String) -> bool:
	release()
	print("  FAIL bot fermo: %s (passo %s, pos %s, modo %d)" % [why, _w().mission.step, _w().player.global_position, _w().player.mode])
	return false


func play_story() -> bool:
	var w := _w()
	log_steps.clear()
	w.mission.step_changed.connect(func(s: String) -> void: log_steps.append("%s@%d" % [s, int(w.time_played)]))
	var f := w.field
	if skip:
		await qa.tap("skip")
	if not await qa.until(func() -> bool: return w.mission.step == "tessa", 40.0):
		return _stop("intro")
	if not await walk(w.mission._npc["tessa"].global_position, 2.4, 40.0):
		return _stop("verso Tessa")
	await qa.tap("interact")
	if not await _talk_done("tessa"):
		return _stop("dialogo Tessa")
	if not await walk(Props.cistern_pos(f), 3.6, 25.0):
		return _stop("verso cisterna")
	await qa.tap("interact")
	await _pause_quiet()
	await qa.frames(70)
	for n: String in ["extra-10", "extra-6"]:
		if not await walk(w.mission._npc[n].global_position, 2.4, 40.0):
			return _stop("verso " + n)
		await qa.tap("interact")
		await _pause_quiet()
		await qa.frames(80)
	if w.mission.step != "car":
		return _stop("giro dell'acqua")
	if not await enter_car():
		return _stop("salita sul mezzo")
	var r := f.place("refuge")
	if not await drive(f.at(r.x, r.z - 75.0), 12.0, 40.0):
		return _stop("uscita dal rifugio")
	for n: String in ["crest1", "crest2", "crest3"]:
		if not await _crest(n):
			return false
		if not await enter_car():
			return _stop("risalita dopo " + n)
	var a := f.place("ash")
	if not await drive(f.at(a.x - 14.0, a.z), 8.0, 120.0):
		return _stop("guida verso la Piana")
	if not await leave_car():
		return _stop("uscita alla Piana")
	for n: String in ["part1", "part3", "part2"]:
		if not await walk(w.mission._parts[n].global_position, 4.2 if n == "part3" else 2.4, 40.0):
			return _stop("verso " + n)
		await qa.tap("interact")
		if n != "part2":
			await _pause_quiet()
		await qa.frames(80)
	if w.mission.step != "flee":
		return _stop("raccolta")
	await qa.frames(80)
	if not await enter_car():
		return _stop("risalita alla Piana")
	var p := f.place("pass")
	await drive(f.at(a.x - 60.0, a.z - 40.0), 20.0, 40.0)
	if not await drive(f.at(p.x + 52.0, p.z - 1.0), 14.0, 120.0):
		return _stop("fuga")
	if not await qa.until(func() -> bool: return w.mission.step == "iram", 5.0):
		await drive(f.at(p.x + 30.0, p.z), 10.0, 20.0)
	await leave_car()
	if not await qa.until(func() -> bool: return w.mission.step == "iram", 5.0):
		return _stop("arrivo al Passo")
	if not await walk(f.at(p.x + 5.0, p.z + 2.0), 3.0, 60.0) or not await walk(w.mission._npc["iram"].global_position, 2.6, 20.0):
		return _stop("verso Iram")
	await qa.tap("interact")
	if not await _talk_done("iram"):
		return _stop("dialogo Iram")
	var c := f.place("call")
	if not await walk(f.at(p.x - 48.0, p.z), 4.0, 60.0) or not await walk(c, 14.0, 60.0):
		return _stop("verso il punto di richiamo")
	await qa.tap("interact")
	if w.mission.step != "observe":
		return _stop("primo segnalatore")
	await qa.frames(70)
	await walk(f.at(p.x - 46.0, p.z), 4.0, 40.0)
	if not await qa.until(func() -> bool: return w.mission.step == "iram2", 120.0):
		return _stop("osservazione")
	if not await walk(f.at(p.x + 3.0, p.z + 1.0), 3.0, 60.0) or not await walk(w.mission._npc["iram"].global_position, 2.6, 20.0):
		return _stop("ritorno da Iram")
	await qa.tap("interact")
	if not await _talk_done("iram2"):
		return _stop("secondo dialogo")
	if not await walk(f.at(p.x - 48.0, p.z), 4.0, 60.0) or not await walk(c, 10.0, 60.0):
		return _stop("verso la sabbia")
	await qa.until(func() -> bool: return not w.worm.active(), 20.0)
	if not await call_and_mount():
		return _stop("aggancio")
	for n: String in ["gate1", "gate2", "gate3"]:
		if not await ride(f.place(n), 50.0, 150.0):
			return _stop("cavalcata " + n)
	if not await ride(f.place("threshold"), 85.0, 120.0):
		return _stop("Soglia")
	if not await dismount():
		return _stop("discesa")
	if skip:
		await qa.frames(40)
		await qa.tap("skip")
	return await qa.until(func() -> bool: return w.mission.step == "free", 40.0)
