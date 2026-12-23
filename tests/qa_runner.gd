extends Node
## Runner QA: --qa=test --suite=X | --qa=shots | --qa=bench. Exit code non-zero se fallisce qualcosa.

var args := {}
var main: Node
var w: World
var fails := 0
var checks := 0
var bot: Bot


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	bot = Bot.new()
	bot.qa = self
	add_child(bot)
	_run.call_deferred()


func _run() -> void:
	var t := Time.get_ticks_msec()
	match args.get("qa", ""):
		"test":
			var s: String = args.get("suite", "core")
			if has_method("suite_" + s):
				await call("suite_" + s)
			else:
				ok(false, "suite inesistente: " + s)
		"shots": await load("res://tests/qa_visual.gd").new().shots(self)
		"bench": await load("res://tests/qa_visual.gd").new().bench(self)
	print("  INFO %d controlli, %d falliti, %.1f s reali" % [checks, fails, (Time.get_ticks_msec() - t) / 1000.0])
	bot.release()
	Save.wipe()
	get_tree().paused = false
	if w:
		w.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	Audio.shutdown()
	await get_tree().process_frame
	get_tree().quit(1 if fails > 0 or checks == 0 else 0)


func ok(c: bool, msg: String) -> bool:
	checks += 1
	if not c:
		fails += 1
	print(("  ok   " if c else "  FAIL ") + msg)
	return c


func info(msg: String) -> void:
	print("  INFO " + msg)


func world(d := {}) -> World:
	if w:
		w.queue_free()
		w = null
		await get_tree().process_frame
		await get_tree().process_frame
	get_tree().paused = false
	w = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	w.load_data = d
	w.set_meta("autopilot", true)
	main.add_child(w)
	await frames(3)
	return w


## Salvataggio sintetico per partire da un passo preciso.
func state(step: String, pos: Vector3, extra := {}) -> Dictionary:
	var f := TerrainField.new()
	var d := {"schema": 1, "seed": f.world_seed, "step": step, "pos": Save.arr(pos), "yaw": 0.0, "vehicle": Save.arr(pos + Vector3(3.2, 0, 0)), "vehicle_yaw": 0.0,
		"health": 100.0, "water": 100.0, "signaler": true, "gates": 0, "flags": {}, "time": 0.0}
	d.merge(extra, true)
	return d


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func until(c: Callable, sec: float) -> bool:
	for i in int(sec * 60):
		if c.call():
			return true
		await get_tree().physics_frame
	return c.call()


func tap(a: String) -> void:
	Input.action_press(a)
	await frames(2)
	Input.action_release(a)
	await frames(2)


# --- M0/M1 ----------------------------------------------------------------

func suite_negative() -> void:
	ok(false, "fixture negativa: questo fallimento e' atteso")


func suite_core() -> void:
	var a := TerrainField.new(777)
	var b := TerrainField.new(777)
	var c := TerrainField.new(778)
	var same := true
	var diff := false
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 400:
		var x := rng.randf_range(-1000, 1000)
		var z := rng.randf_range(-1000, 1000)
		same = same and a.height(x, z) == b.height(x, z) and a.rock(x, z) == b.rock(x, z)
		diff = diff or absf(a.height(x, z) - c.height(x, z)) > 0.5
	ok(same, "stesso seed, stesse quote")
	ok(diff, "seed diverso, quote diverse")
	ok(a.rocks == b.rocks, "stesso seed, stessi affioramenti")
	var f := TerrainField.new()
	var cont := true
	for r: Array in f.rocks:
		cont = cont and f.rock(r[0], r[1]) > 0.9 and f.normal(r[0], r[1]).y > 0.9
	ok(cont, "centri rocciosi solidi e pianeggianti")
	var smooth := true
	for i in 3000:
		var x := rng.randf_range(-870, 870)
		var z := rng.randf_range(-870, 870)
		smooth = smooth and absf(f.height(x + 0.5, z) - f.height(x, z)) < 0.8
	ok(smooth, "terreno interno senza gradini")
	for k: String in TerrainField.SAND:
		var p: Array = TerrainField.SAND[k]
		ok(f.rock(p[0], p[1]) < 0.01, "sabbia libera a " + k)
	ok(f.height(960, 0) - f.height(860, 0) > 40.0, "confine naturale rialzato")
	_seams(f)
	_data()
	_saves()


func _seams(f: TerrainField) -> void:
	var s := TerrainStreamer.new()
	s.field = f
	var edge := func(k: Vector2i, lod: int, east: bool) -> PackedVector3Array:
		var j := TerrainStreamer.Job.new()
		j.key = k
		j.lod = lod
		s._generate(j)
		var n: int = TerrainStreamer.QUADS[lod]
		var out := PackedVector3Array()
		var v: PackedVector3Array = j.arrays[Mesh.ARRAY_VERTEX]
		var nn: PackedVector3Array = j.arrays[Mesh.ARRAY_NORMAL]
		for i in n + 1:
			out.append(Vector3(v[i * (n + 1) + (n if east else 0)].y, nn[i * (n + 1) + (n if east else 0)].x, 0))
		return out
	for lod in 3:
		var a: PackedVector3Array = edge.call(Vector2i(1, -2), lod, true)
		var b: PackedVector3Array = edge.call(Vector2i(2, -2), lod, false)
		var m := 0.0
		for i in a.size():
			m = maxf(m, a[i].distance_to(b[i]))
		ok(m < 0.001, "bordi identici LOD%d (scarto %.5f)" % [lod, m])
	s.free()


func _data() -> void:
	var miss := []
	for id: String in Loc.lines:
		var e: Dictionary = Loc.lines[id]
		for l: String in ["it", "en"]:
			if str(e.get(l, "")) == "":
				miss.append(id + ":" + l)
			if not ResourceLoader.exists("res://assets/audio/voice/%s/%s.ogg" % [l, id]) and not ResourceLoader.exists("res://assets/m6r/voice/%s/%s.ogg" % [l, id]):
				miss.append("voce %s/%s" % [l, id])
	for q: String in Loc.sequences:
		for id: String in Loc.sequences[q]:
			if not Loc.lines.has(id):
				miss.append("sequenza %s: %s" % [q, id])
	ok(miss.is_empty(), "dialoghi IT/EN e voci completi %s" % [miss])
	miss = []
	for k: String in Loc.strings:
		if not (Loc.strings[k].has("it") and Loc.strings[k].has("en")):
			miss.append(k)
	var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/mission.json"))
	for s: Dictionary in m["steps"]:
		if s["objective"] != "" and not Loc.strings.has(s["objective"]):
			miss.append(s["objective"])
	for a: String in Settings.ACTIONS:
		if not Loc.strings.has("act_" + a):
			miss.append("act_" + a)
	ok(miss.is_empty(), "stringhe UI complete %s" % [miss])


func _saves() -> void:
	Save.wipe()
	ok(not Save.exists() and Save.read().is_empty(), "nessun salvataggio iniziale")
	ok(Save.write({"step": "car", "pos": [1, 2, 3], "seed": 1}), "scrittura atomica")
	ok(Save.write({"step": "flee", "pos": [1, 2, 3], "seed": 1}), "seconda scrittura con backup")
	ok(Save.read()["step"] == "flee", "rilettura")
	var bad := FileAccess.open(Save.path, FileAccess.WRITE)
	bad.store_string("{ rotto")
	bad.close()
	ok(Save.read().get("step") == "car", "file corrotto: si usa il backup")
	Save.write({"step": "iram", "pos": [1, 2, 3], "seed": 1})
	bad = FileAccess.open(Save.path, FileAccess.WRITE)
	bad.store_string("[]")
	bad.close()
	ok(Save.read().get("step") == "car", "un file corrotto non sovrascrive il backup")
	Save.wipe()
	bad = FileAccess.open(Save.path, FileAccess.WRITE)
	bad.store_string(JSON.stringify({"schema": 99, "step": "car", "pos": [1, 2, 3], "seed": 1}))
	bad.close()
	ok(not Save.exists(), "schema incompatibile rifiutato")
	Save.wipe()


func suite_streaming() -> void:
	await world(state("free", TerrainField.new().at(-400, 0, 0.5)))
	w.worm.enabled = false
	w.player.set_physics_process(false)
	w.player.set_mode(Player.Mode.DRIVING)
	w.vehicle.set_physics_process(false)
	w.vehicle.driver = null
	var holes := 0
	var peak := 0
	for dir: float in [1.0, -1.0]:
		for i in 60 * 40:
			w.player.global_position.x += dir * 24.0 / 60.0
			w.player.global_position.y = w.field.height_v(w.player.global_position)
			await get_tree().physics_frame
			var c: TerrainStreamer.Chunk = w.streamer.chunks.get(TerrainStreamer.key_of(w.player.global_position))
			if c == null or c.node == null or c.node.mesh == null:
				holes += 1
			peak = maxi(peak, w.streamer.chunks.size())
	ok(holes == 0, "traversata di 7,5 chunk andata/ritorno a 24 m/s senza buchi (%d)" % holes)
	ok(peak < 80, "numero di chunk limitato (%d)" % peak)
	ok(w.streamer.collider_ready(w.player.global_position), "collisione pronta all'arrivo")
	info("applicazione chunk, picco %d us" % w.streamer.max_apply_usec)
	# Quota della collisione contro la funzione di altezza.
	var err := 0.0
	var sp := w.get_world_3d().direct_space_state
	for i in 60:
		var x := w.player.global_position.x + (i % 10 - 5) * 7.3
		var z := w.player.global_position.z + (i / 10 - 3) * 8.1
		var h := w.field.height(x, z)
		var hit := sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, h + 20, z), Vector3(x, h - 20, z), 1))
		err = maxf(err, absf(hit.position.y - h) if not hit.is_empty() else 99.0)
	ok(err < 0.35, "collisione aderente al terreno (scarto %.2f m)" % err)


func suite_player() -> void:
	var f := TerrainField.new()
	await world(state("free", f.at(-100, 150, 0.5)))
	w.worm.enabled = false
	await frames(60)
	ok(w.player.is_on_floor(), "appoggio a terra")
	w.camera.yaw = 0.0
	var p := w.player.global_position
	Input.action_press("forward")
	await frames(120)
	var walk := w.player.speed
	Input.action_press("sprint")
	await frames(90)
	var run := w.player.speed
	bot.release()
	ok(w.player.global_position.z < p.z - 6.0, "avanti segue la camera")
	ok(run > walk + 2.0, "corsa piu' veloce del passo (%.1f / %.1f)" % [run, walk])
	ok(w.player.stamina < 100.0, "la corsa consuma fiato")
	await frames(60)
	var y := w.player.global_position.y
	var top := y
	Input.action_press("jump")
	for i in 30:
		await get_tree().physics_frame
		top = maxf(top, w.player.global_position.y)
	bot.release()
	ok(top - y > 0.7 and top - y < 1.6, "salto contenuto (%.2f m)" % (top - y))
	await frames(60)
	# Scavalcamento di un gradino di 1,2 m.
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(4, 4, 3)
	cs.shape = bx
	b.add_child(cs)
	w.add_child(b)
	p = w.player.global_position
	b.global_position = Vector3(p.x, p.y + 1.2 - 2.0, p.z - 2.4)
	await frames(3)
	Input.action_press("forward")
	await frames(35)
	Input.action_press("jump")
	await frames(3)
	Input.action_release("jump")
	await frames(50)
	bot.release()
	ok(w.player.global_position.y > p.y + 0.9, "scavalcamento (%.2f m)" % (w.player.global_position.y - p.y))
	b.queue_free()
	# Camera: collisione con ostacolo alle spalle.
	await frames(60)
	b = StaticBody3D.new()
	cs = CollisionShape3D.new()
	cs.shape = bx
	bx.size = Vector3(12, 12, 1)
	b.add_child(cs)
	w.add_child(b)
	w.camera.yaw = 0.0
	b.global_position = w.player.global_position + Vector3(0, 0, 2.6)
	await frames(60)
	ok(w.camera.global_position.z < b.global_position.z, "la camera non attraversa il muro")
	b.queue_free()
	# Acqua, morte e ripristino.
	w.player.water = 0.0
	w.player.health = 24.0
	await frames(60 * 6)
	ok(w.player.health >= 20.0, "la sete non uccide")
	w.player.hurt(200.0, w.player.global_position + Vector3(1, 0, 0))
	await frames(5)
	ok(w.player.mode == Player.Mode.DEAD, "salute a zero")
	ok(await until(func() -> bool: return w.player.mode == Player.Mode.FOOT, 6.0), "ripristino dal checkpoint")
	ok(w.player.health >= 70.0 and w.player.water >= 50.0, "risorse non punitive dopo il ripristino")
	w.player.global_position.y -= 30.0
	await frames(4)
	ok(w.player.global_position.y > w.field.height_v(w.player.global_position) - 0.5, "protezione contro la caduta nel vuoto")


func suite_walk10() -> void:
	await world(state("free", TerrainField.new().at(-100, 150, 0.5)))
	w.worm.enabled = false
	# Dieci minuti simulati di cammino con cambi di direzione.
	var bad := 0
	for i in 60 * 60 * 10:
		if i % 240 == 0:
			w.camera.yaw = wrapf(i * 0.0137, -PI, PI)
			Input.action_press("forward")
			if i % 720 == 0:
				Input.action_press("jump")
		elif i % 240 == 10:
			Input.action_release("jump")
		await get_tree().physics_frame
		if w.player.global_position.y < w.field.height_v(w.player.global_position) - 1.0 or not w.player.global_position.is_finite():
			bad += 1
	bot.release()
	ok(bad == 0, "10 minuti di cammino senza cadute")


# --- M2 -------------------------------------------------------------------

func suite_vehicle() -> void:
	var f := TerrainField.new()
	var p := f.at(-420, 330, 0.4)
	await world(state("free", p))
	w.worm.enabled = false
	await frames(40)
	var good := 0
	for i in 10:
		await tap("interact")
		if w.player.mode == Player.Mode.DRIVING:
			await frames(20)
			await tap("interact")
			if w.player.mode == Player.Mode.FOOT:
				await frames(20)
				if w.player.global_position.y > f.height_v(w.player.global_position) - 0.3:
					good += 1
	ok(good == 10, "ingresso/uscita 10 volte (%d)" % good)
	await tap("interact")
	var a := w.vehicle.global_position
	Input.action_press("forward")
	await frames(60 * 6)
	ok(w.vehicle.speed > 14.0, "accelerazione (%.1f m/s)" % w.vehicle.speed)
	ok(w.vehicle.global_position.distance_to(a) > 45.0, "avanzamento")
	ok(w.vehicle.vibration() > 200.0, "rumore crescente con la velocita'")
	await tap("interact")
	ok(w.player.mode == Player.Mode.DRIVING, "niente discesa in velocita'")
	Input.action_press("forward")
	var y := w.vehicle.rotation.y
	Input.action_press("left")
	await frames(40)
	ok(angle_difference(y, w.vehicle.rotation.y) > 0.2, "A sterza a sinistra")
	Input.action_release("left")
	y = w.vehicle.rotation.y
	Input.action_press("right")
	await frames(50)
	ok(angle_difference(y, w.vehicle.rotation.y) < -0.2, "D sterza a destra")
	bot.release()
	Input.action_press("jump")
	await frames(90)
	bot.release()
	ok(absf(w.vehicle.speed) < 1.0, "il freno ferma il mezzo")
	w.vehicle.flip()
	await frames(30)
	ok(w.vehicle.flipped and w.prompt() == "prompt_flip", "ribaltamento segnalato")
	await tap("reset")
	ok(not w.vehicle.flipped, "reset manuale")
	w.vehicle.flip()
	ok(await until(func() -> bool: return not w.vehicle.flipped, 5.0), "reset automatico")
	# Pausa: nessun movimento e nessun input residuo.
	Input.action_press("forward")
	await frames(60)
	w.hud.show_pause()
	a = w.vehicle.global_position
	await frames(30)
	ok(w.vehicle.global_position.is_equal_approx(a), "pausa ferma il mezzo")
	w.hud.resume()
	await frames(30)
	ok(not w.vehicle.global_position.is_equal_approx(a), "ripresa dopo la pausa")
	bot.release()
	# Controller: assi analogici simulati come eventi reali.
	await frames(200)
	var ev := InputEventJoypadMotion.new()
	ev.axis = JOY_AXIS_LEFT_Y
	ev.axis_value = -1.0
	Input.parse_input_event(ev)
	await frames(90)
	ok(w.vehicle.speed > 4.0 and Settings.using_pad, "guida con stick del controller")
	ev = InputEventJoypadMotion.new()
	ev.axis = JOY_AXIS_LEFT_Y
	ev.axis_value = 0.0
	Input.parse_input_event(ev)
	await frames(10)
	# Viaggio fra luoghi alla massima velocita'.
	var t0 := w.time_played
	var r: bool = await bot.drive(w.field.place("crest2"), 30.0, 90.0)
	r = r and await bot.drive(w.field.place("crest3"), 30.0, 90.0)
	ok(r, "viaggio fra due luoghi (%.0f s)" % (w.time_played - t0))
	ok(w.streamer.collider_ready(w.vehicle.global_position), "collisione presente a fine corsa")


# --- M3 -------------------------------------------------------------------

func suite_worm() -> void:
	var f := TerrainField.new()
	# Silenzio: nessun verme camminando.
	await world(state("free", f.at(-120, -150, 0.5)))
	w.worm.cooldown = 0.0
	w.camera.yaw = 0.6
	Input.action_press("forward")
	await frames(60 * 25)
	bot.release()
	ok(w.worm.state == Worm.State.QUIET, "camminare non attira il verme")
	ok(w.player.vibration() < 20.0, "vibrazione bassa a piedi")
	for run in 3:
		await world(state("free", f.at(-60 + run * 40, -60, 0.5)))
		w.worm.cooldown = 0.0
		await frames(20)
		w.vehicle.enter(w.player)
		var seen := {}
		var cb := func(s: int) -> void:
			if not seen.has(s):
				seen[s] = w.time_played
		w.worm.state_changed.connect(cb)
		w.camera.yaw = 0.0
		Input.action_press("forward")
		var d0 := 0.0
		for i in 60 * 60:
			Input.action_press("left")
			if i % 260 < 130:
				Input.action_release("left")
			await get_tree().physics_frame
			if w.worm.state == Worm.State.SEARCH and d0 == 0.0:
				d0 = w.worm.pos.distance_to(w.target_pos())
			if w.worm.strikes > 0:
				break
		bot.release()
		ok(d0 > 120.0, "prova %d: comparsa lontana (%.0f m)" % [run + 1, d0])
		ok(seen.has(Worm.State.APPROACH) and seen.has(Worm.State.EMERGE), "prova %d: scia e poi emersione" % (run + 1))
		if seen.has(Worm.State.EMERGE):
			ok(seen[Worm.State.EMERGE] - seen[Worm.State.SEARCH] > 4.0, "prova %d: preavviso %.1f s" % [run + 1, seen[Worm.State.EMERGE] - seen[Worm.State.SEARCH]])
	# Roccia: inseguimento interrotto, nessun danno.
	var o: Array = f.rocks[TerrainField.POI.size()]
	await world(state("free", f.at(o[0], o[1], 1.0)))
	await frames(10)
	var spot := w.worm._find_spawn(w.player.global_position, 60.0, 90.0)
	w.worm._spawn(spot, w.player.global_position)
	w.worm.set_state(Worm.State.CHASE)
	w.player.invulnerable = 0.0
	var hp := w.player.health
	var inside := 0
	for i in 60 * 20:
		await get_tree().physics_frame
		if w.worm.active() and w.field.rock(w.worm.pos.x, w.worm.pos.z) > 0.6 and w.worm.depth > -5.0:
			inside += 1
	ok(w.player.health >= hp, "la roccia protegge")
	ok(inside == 0, "il verme non entra nella roccia (%d)" % inside)
	ok(w.worm.state in [Worm.State.RETREAT, Worm.State.QUIET], "ritiro")
	ok(await until(func() -> bool: return w.worm.state == Worm.State.QUIET, 15.0) and w.worm.cooldown > 20.0, "quiete con attesa")
	# Attacco su sabbia: danno e checkpoint.
	await world(state("free", f.at(0, -150, 0.5)))
	await frames(10)
	w.worm._spawn(f.at(0, -90), w.player.global_position)
	w.worm.set_state(Worm.State.CHASE)
	w.player.invulnerable = 0.0
	ok(await until(func() -> bool: return w.player.health < 95.0, 20.0), "attacco a segno su bersaglio fermo")
	w.player.health = 5.0
	ok(await until(func() -> bool: return w.player.mode == Player.Mode.DEAD, 25.0), "sconfitta")
	ok(await until(func() -> bool: return w.player.mode == Player.Mode.FOOT, 6.0) and not w.worm.active(), "checkpoint, minaccia azzerata")
	w.atmosphere.set_mood("storm")
	await frames(60)
	ok(w.atmosphere.storm > 0.9 and w.mission.step == "free", "tempesta attiva senza bloccare la missione")
	ok(w.worm._find_spawn(f.place("refuge"), 20.0, 120.0) == Vector3.INF, "nessuna comparsa nel rifugio")


# --- M4 -------------------------------------------------------------------

func suite_ride1() -> void:
	await _ride_route(0)


func suite_ride2() -> void:
	await _ride_route(1)


func suite_ride3() -> void:
	await _ride_route(2)


func _ride_route(run: int) -> void:
	var f := TerrainField.new()
	var c := f.place("call")
	for once in 1:
		await world(state("call_place", f.at(c.x + 10, c.z + 6, 0.4), {"vehicle": Save.arr(f.place("pass"))}))
		w.worm.silence(0.0)
		await frames(20)
		if run == 0:
			ok(not w.can_mount(), "aggancio non valido senza verme")
		var m: bool = await bot.call_and_mount()
		if not ok(m, "richiamo e aggancio %d" % (run + 1)):
			continue
		ok(w.player.mode == Player.Mode.RIDING, "controllo in cavalcata")
		# Rotta: A e D producono curve opposte, W/S cambiano andatura.
		await bot.clear_area()
		var y := w.worm.yaw
		Input.action_press("left")
		await frames(150)
		bot.release()
		var dl := angle_difference(y, w.worm.yaw)
		await frames(150)
		y = w.worm.yaw
		Input.action_press("right")
		await frames(150)
		bot.release()
		var dr := angle_difference(y, w.worm.yaw)
		ok(dl > 0.3 and dr < -0.3, "rotte opposte (%.2f / %.2f rad)" % [dl, dr])
		if run == 0:
			await bot.clear_area()
			Input.action_press("back")
			await frames(200)
			bot.release()
			var slow := w.worm.speed
			await bot.clear_area()
			Input.action_press("forward")
			await frames(260)
			bot.release()
			ok(w.worm.speed > slow + 5.0, "W/S cambiano andatura (%.1f -> %.1f)" % [slow, w.worm.speed])
			ok(w.player.velocity == Vector3.ZERO and w.player.global_position.distance_to(w.worm.anchor().origin) < 0.6, "nessun doppio controllo")
			w.worm.stability = 60.0
			w.worm.grip_cd = 0.0
			await tap("jump")
			ok(w.worm.stability > 80.0 and w.worm.grip_cd > 4.0, "presa recupera stabilita' con attesa")
			var before := w.worm.stability
			w.worm.speed = 22.0
			w.worm.target_speed = 24.0
			Input.action_press("left")
			await frames(150)
			bot.release()
			ok(w.worm.stability < before, "le svolte veloci consumano stabilita'")
		# Rotta indipendente per ciascuna prova.
		var dest: Vector3 = [f.place("gate1"), f.place("gate2"), f.at(250, -760)][run]
		ok(await bot.ride(dest, 60.0, 150.0), "rotta %d raggiunta" % (run + 1))
		if run < 2:
			ok(await bot.dismount(), "discesa %d" % (run + 1))
			await frames(30)
			ok(w.player.mode == Player.Mode.FOOT and w.player.global_position.y > f.height_v(w.player.global_position) - 0.3, "a terra in sicurezza")
			ok(w.mission.step == "call_place", "discesa anticipata: richiamo di nuovo possibile (%s)" % w.mission.step)
		else:
			w.worm.stability = 0.5
			w.worm.speed = 24.0
			w.worm.target_speed = 24.0
			w.worm.turn = 0.42
			Input.action_press("left")
			ok(await until(func() -> bool: return w.player.mode == Player.Mode.DEAD, 6.0), "stabilita' esaurita: caduta")
			bot.release()
			ok(await until(func() -> bool: return w.player.mode == Player.Mode.FOOT, 8.0), "ripristino dopo la caduta")
			ok(w.mission.step == "call_place" and w.has_signaler and not w.worm.active(), "richiamo di nuovo pronto")


func suite_rideedge() -> void:
	var f := TerrainField.new()
	var c := f.place("call")
	# Confini e roccia: 4 minuti di spinta contro gli ostacoli senza penetrarli.
	await world(state("free", f.at(c.x + 10, c.z + 6, 0.4), {"vehicle": Save.arr(f.place("pass"))}))
	w.worm.silence(0.0)
	await frames(20)
	if ok(await bot.call_and_mount(), "aggancio in esplorazione libera"):
		var bad := 0
		for i in 60 * 240:
			Input.action_press("forward")
			w.worm.stability = 100.0
			await get_tree().physics_frame
			var q := w.worm.pos
			if not f.inside(q.x, q.z, -40.0) or f.rock(q.x, q.z) > 0.85:
				bad += 1
		bot.release()
		ok(bad == 0, "4 min dritto contro rocce e confini senza penetrazioni (%d)" % bad)
		ok(w.player.mode == Player.Mode.RIDING, "ancora in controllo")


# --- UI -------------------------------------------------------------------

func suite_ui() -> void:
	main.show_menu()
	await frames(10)
	ok(main.menu != null and main.menu.find_child("new_game", true, false) != null, "menu principale")
	ok((main.menu.find_child("continue", true, false) as Button).disabled, "Continua disattivato senza salvataggio")
	for p: String in ["settings", "credits", "controls_help", "root"]:
		main.menu.show_page(p)
		await frames(3)
	for l: String in ["en", "it"]:
		Settings.set_v("lang", l)
		main.menu.show_page("root")
		await frames(2)
		ok((main.menu.find_child("new_game", true, false) as Button).text == Loc.t("new_game"), "lingua " + l)
	Settings.rebind("interact", KEY_F)
	ok(Settings.key_name("interact") == "F", "rimappatura tasto")
	Settings.rebind("map", KEY_F)
	ok(Settings.key_name("map") == "F" and Settings.key_name("interact") == "M", "conflitto risolto con scambio")
	Settings.rebind("jump", JOY_BUTTON_X, true)
	ok(Settings.key_name("jump", true) == "X" and Settings.key_name("interact", true) == "A", "rimappatura controller")
	Settings.reset_binds()
	ok(Settings.key_name("interact") == "E", "comandi predefiniti")
	main._on_menu("new")
	ok(await until(func() -> bool: return main.world != null and main.world.mission != null, 5.0), "nuova partita dal menu")
	w = main.world
	w.set_meta("autopilot", true)
	await frames(20)
	ok(w.mission.in_cine(), "cinematica iniziale")
	await tap("skip")
	ok(not w.mission.in_cine() and w.mission.step == "tessa", "cinematica saltata, passo corretto")
	ok(w.player.mode == Player.Mode.FOOT, "controllo restituito")
	w.hud.toggle_map()
	await frames(5)
	ok(w.hud.modal() and w.ui_blocked(), "mappa aperta")
	w.hud.toggle_map()
	w.hud.show_pause()
	await frames(5)
	ok(get_tree().paused, "pausa")
	w.hud.resume()
	ok(not get_tree().paused, "ripresa")
	for pr: String in ["low", "medium", "high"]:
		Settings.set_v("preset", pr)
		await frames(20)
	ok(w.streamer.view > 700.0, "preset applicati al mondo")
	Settings.set_v("preset", "low")
	w.hud.show_pause()
	w.hud._on_menu("quit")
	await frames(10)
	w = null
	ok(main.menu != null and main.world == null, "ritorno al menu")
	ok(not (main.menu.find_child("continue", true, false) as Button).disabled, "Continua disponibile")
	main._on_menu("continue")
	await until(func() -> bool: return main.world != null and main.world.mission != null, 5.0)
	w = main.world
	w.set_meta("autopilot", true)
	await frames(5)
	ok(w.mission.step == "tessa", "Continua riprende il passo salvato")
	# Ogni passo della missione deve poter essere ripristinato.
	var f := TerrainField.new()
	main.world = null
	var ids: Array = w.mission.steps.map(func(s: Dictionary) -> String: return s["id"])
	var bad := []
	for id: String in ids:
		if id in ["wake", "epilogue"]:
			continue
		await world(state(id, f.at(f.place("pass").x, f.place("pass").z, 0.4), {"gates": 1 if id == "ride2" else 0}))
		await frames(25)
		if w.mission.step != id and not (id.begins_with("ride")) or w.player.mode != Player.Mode.FOOT:
			if not (id == "flee" and w.mission.step == "iram"):
				bad.append(id + ">" + w.mission.step)
	ok(bad.is_empty(), "ripristino di ogni passo %s" % [bad])


# --- M5 -------------------------------------------------------------------

func suite_story() -> void:
	Save.wipe()
	await world({})
	var ok_all: bool = await bot.play_story()
	ok(ok_all, "storia completa fino a: " + w.mission.step)
	ok(w.mission.finished, "capitolo concluso")
	ok(w.mission.flags.has("title") and bot.steered_during_title, "titolo con controllo attivo in cavalcata")
	ok(w.mission.flags.has("met"), "primo incontro con il verme")
	info("durata simulata del bot: %.1f min" % (w.time_played / 60.0))
	info("passi: " + ", ".join(bot.log_steps))
	ok(Save.read().get("step") == "free", "salvataggio finale")
	w.hud.resume()
	await world(Save.read())
	ok(w.mission.step == "free" and w.has_signaler, "Continua dopo la conclusione")


func suite_replay() -> void:
	# Seconda passata saltando dialoghi e scene: i passi non devono perdersi.
	Save.wipe()
	await world({})
	bot.skip = true
	ok(await bot.play_story(), "replay con salti fino a: " + w.mission.step)
	ok(w.mission.finished and w.mission.flags.has("title"), "flag conservati saltando")
	info("durata simulata saltando: %.1f min" % (w.time_played / 60.0))
