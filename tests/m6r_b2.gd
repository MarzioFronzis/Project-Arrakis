extends "res://tests/m6r_b1.gd"
## Cancello B2. --qa=ch_a|ch_b|ch_c|ch_foot|ch_quiet|ch_save|ch_skip|ch_well  Il pilota usa solo i comandi del giocatore.

var ch: Chapter


func _run() -> void:
	ch = box.chapter
	ch.log_on = true
	Save.wipe()
	await phys(10)
	await call("_" + String(box.args["qa"]))
	release()
	Save.wipe()
	print("B2 RESULT ", box.args["qa"], " ", "PASS" if fails == 0 else "FAIL %d" % fails)
	get_tree().quit(mini(fails, 1))


func wait(cond: Callable, sec: float) -> bool:
	for f in int(sec * 60):
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()


## Percorso a tappe; si ferma se viene respinto a un riparo e riparte dalla tappa piu' vicina.
func go(path: Array, run := false, near := 3.0, sec := 120.0, stop := Callable()) -> bool:
	var i := 0
	var last := box.player.global_position
	var stuck := 0.0
	for f in int(sec * 60):
		await get_tree().physics_frame
		if stop.is_valid() and stop.call():
			release()
			return true
		if box.player.state == Narem.S.DEAD:
			release()
			continue
		if drive_to(path[i], run, near):
			i += 1
			if i >= path.size():
				release()
				return true
		if f % 60 == 59:
			var p := box.player.global_position
			if p.distance_to(last) > 60.0:
				print("  respinto al riparo a %.0f s" % (f / 60.0))
				i = 0
				for k in path.size():
					if path[k].distance_to(p) < path[i].distance_to(p):
						i = k
			stuck = stuck + 1.0 if p.distance_to(last) < 0.4 else 0.0
			if stuck > 4.0:
				# Come farebbe chiunque: indietro e di lato.
				release()
				_key("back", true)
				_key("right", true)
				await phys(80)
				release()
				stuck = 0.0
			last = p
	release()
	for c in box.player.get_slide_collision_count():
		var k := box.player.get_slide_collision(c)
		print("   tocca %s %s normale %s a %s" % [k.get_collider(), (k.get_collider() as Node).get_parent(), k.get_normal(), k.get_position()])
	print("  percorso interrotto: tappa %d %s, posizione %s, stato %d, vel %.1f" % [i, path[i], box.player.global_position, box.player.state, box.player.speed])
	return false


var _grid: AStarGrid2D
var _held: Array[Vector2i] = []


## Volume del corpo appena sopra il suolo: vede anche i sassi bassi che fermano il passo.
func _free(x: float, z: float) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := CapsuleShape3D.new()
	s.radius = 0.5
	s.height = 1.5
	q.shape = s
	q.collision_mask = 1 | 16
	for o: Vector2 in [Vector2.ZERO, Vector2(0.7, 0), Vector2(-0.7, 0), Vector2(0, 0.7), Vector2(0, -0.7)]:
		q.transform.origin = box.sector.at(x + o.x, z + o.y, 1.15)
		if not box.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
			return false
	return true


## Percorso fra i massi, come lo vedrebbe una persona: celle di due metri.
func route(a: Vector3, b: Vector3) -> Array:
	if _grid == null:
		_grid = AStarGrid2D.new()
		_grid.region = Rect2i(-120, -120, 240, 240)
		_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
		_grid.update()
		for x in range(-120, 120):
			for z in range(-120, 120):
				if box.sector.normal(x * 2, z * 2, 1.0).y < 0.76 or not _free(x * 2, z * 2):
					_grid.set_point_solid(Vector2i(x, z))
		var big: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/m6r/sector/rocks.json"))
		big.clear()
		for r: Array in big:
			var q := float(r[7]) * 1.05 + 0.5
			if r[7] < 0.35:
				continue
			for x in range(floori((r[1] - q) / 2), ceili((r[1] + q) / 2) + 1):
				for z in range(floori((r[3] - q) / 2), ceili((r[3] + q) / 2) + 1):
					if Vector2(x * 2 - r[1], z * 2 - r[3]).length() < q and _grid.is_in_bounds(x, z):
						_grid.set_point_solid(Vector2i(x, z))
	# Il mezzo parcheggiato si aggira.
	for c: Vector2i in _held:
		_grid.set_point_solid(c, false)
	_held.clear()
	var rp := box.rover.global_position
	for x in range(-2, 3):
		for z in range(-2, 3):
			var c := Vector2i(roundi(rp.x / 2) + x, roundi(rp.z / 2) + z)
			if Vector2(c.x * 2 - rp.x, c.y * 2 - rp.z).length() < 3.0 and not _grid.is_point_solid(c):
				_grid.set_point_solid(c)
				_held.append(c)
	var o := []
	var i0 := Vector2i(roundi(a.x / 2), roundi(a.z / 2))
	_grid.set_point_solid(i0, false)
	for c in _grid.get_id_path(i0, Vector2i(roundi(b.x / 2), roundi(b.z / 2)), true).slice(1):
		o.append(Vector3(c.x * 2, 0, c.y * 2))
	o.append(b)
	return o


func walk(b: Vector3, run := false, near := 1.2, sec := 90.0) -> bool:
	return await go(route(box.player.global_position, b), run, near, sec)


## Raggiunge una persona che si muove e le parla.
func talk_to(id: String) -> void:
	var q: Person = box.life.people[id]
	await go(route(box.player.global_position, q.global_position), false, 1.4, 60.0, func() -> bool: return ch.current() == id)
	for f in 60 * 20:
		await get_tree().physics_frame
		if ch.current() == id:
			break
		drive_to(q.global_position, false, 0.8)
	release()
	if ch.current() != id:
		print("  %s non raggiunto: %s da %s, stato %d" % [id, box.player.global_position, q.global_position, box.player.state])
	await press_use()


func press_use() -> void:
	await phys(8)
	box.interact()


func stop_rover() -> void:
	release()
	await wait(func() -> bool:
		_key("jump", true)
		return absf(box.rover.speed) < 0.5, 6.0)
	release()
	await phys(10)
	box.interact()
	if not await wait(func() -> bool: return box.player.state == Narem.S.FOOT, 5.0):
		var r := box.rover
		print("  non scende: ", box._msg, " posizione ", r.global_position, " vel %.2f a terra %s" % [r.speed, r.is_on_floor()])
		for s: float in [1.0, -1.0]:
			var q := r.marker(Vector3(1.06 * s, 0, 0.12))
			print("   lato %.0f: scarto %.2f, pendenza %.2f, libero %s" % [s, box.sector.height(q.x, q.z) - q.y, box.sector.normal(q.x, q.z, 0.6).y, box.player._free_at(box.sector.at(q.x, q.z), [box.player.get_rid(), r.get_rid()])])


func _ch_a() -> void:
	ch.begin("", true)
	await phys(30)
	check("inizio", ch.step.id == "c1_tessa")
	await talk_to("tessa")
	check("dialogo con Tessa", ch.step.id == "c1_receiver")
	await go([Chapter.RECEIVER + Vector3(0.6, 0, 1.3)], false, 0.8, 40.0)
	await press_use()
	await phys(260)
	check("ricevitore", ch.step.id == "c1_kit")
	await go([Vector3(-31, 0, -41.0)], false, 0.8, 40.0)
	await press_use()
	await phys(300)
	check("acqua", ch.flags.has("water"))
	await go([Vector3(-42, 0, -36)], false, 1.2, 60.0)
	await talk_to("dorel")
	check("chiave: parte il viaggio", ch.step.id == "c2_reach", "passo %s" % ch.step.id)
	await go([Vector3(-30, 0, -32), Vector3(-25.5, 0, -28)], true, 1.6, 40.0)
	await press_use()
	check("sale sul mezzo", await wait(func() -> bool: return box.player.state == Narem.S.DRIVING, 9.0))
	await go([Vector3(-30, 0, 20), Vector3(-44, 0, 70), Vector3(-50, 0, 120), Vector3(-50, 0, 165), Vector3(-62, 0, 186)], false, 8.0, 100.0)
	await phys(20)
	check("strada breve: sito raggiunto", ch.step.id == "c2_device", "a %.0f s, vita %.2f" % [ch.time, box.player.hp])
	await stop_rover()
	await walk(Vector3(-73.4, 0, 181), false, 1.0, 40.0)
	await press_use()
	print("  al dispositivo: %s, punto %s, stato %d, vicino %s, busy %s" % [box.player.global_position, box.sector.at(-75, 180), box.player.state, ch.current(), ch._busy])
	await phys(480)
	check("segnalatore smontato, tempesta", ch.step.id == "c3_escape" and box.weather == "storm", "%s %s" % [ch.step.id, box.weather])
	check("battute d'ambiente", ch.flags.has("a_crest") or ch.flags.has("a_track") or ch.flags.has("a_worm"), str(ch.flags.keys()))


func _ch_b() -> void:
	ch.begin("c3_escape", true)
	box.player.teleport(box.sector.at(-73, 176, 0.1), 0.0)
	box.safe_spot = box.player.global_position
	box.rover.place(box.sector.at(-60, 186, 0.4), -1.6)
	await phys(20)
	box.player.put_in(box.rover)
	await go([Vector3(-30, 0, 170), Vector3(10, 0, 120), Vector3(45, 0, 60), Vector3(70, 0, 52), Vector3(79, 0, 43)], false, 3.5, 110.0)
	await phys(90)
	check("fuga in mezzo fino alla roccia", ch.step.id == "c4_iram", "a %.0f s, passo %s, vita %.2f, verme visto %s" % [ch.time, ch.step.id, box.player.hp, ch.flags.get("loud")])
	await stop_rover()
	await talk_to("iram")
	check("Iram", ch.step.id == "c4_gait")
	await wait(func() -> bool: return box.weather == "sunset", 8.0)
	check("la tempesta passa", box.weather == "sunset")
	# Prima sbaglia: cammina a ritmo, viene ripreso; poi rifa' con il passo irregolare.
	await go([Vector3(74, 0, 48), Vector3(60, 0, 56)], false, 2.0, 40.0)
	check("passo ritmico non basta", ch.step.id == "c4_gait")
	box.player.sneak = true
	await go([Vector3(66, 0, 50), Vector3(55, 0, 58)], false, 2.5, 90.0)
	check("passo irregolare accettato", ch.step.id == "c4_ride", "metri %.1f" % ch._sneak)
	box.player.sneak = false


func _ch_c() -> void:
	ch.begin("c4_ride", true)
	var p := box.player
	var w := box.worm
	p.teleport(box.sector.at(44, 74, 0.1), PI)
	await phys(20)
	ch.plant()
	await phys(260)
	check("segnalatore piantato", ch._sig.visible and box.eco.thump != Vector3.INF)
	# Primo passaggio lasciato andare apposta.
	await wait(func() -> bool: return w.slow > 0.0, 70.0)
	check("il verme arriva e rallenta", w.slow > 0.0, "a %.0f s" % ch.step_time)
	await wait(func() -> bool: return w.state == Creature.W.DIVE, 30.0)
	await phys(60)
	check("occasione mancata: nessun blocco", ch.step.id == "c4_ride" and ch.flags.has("a_miss"))
	var got := false
	for tries in 3:
		ch.plant()
		await phys(260)
		for f in 60 * 80:
			await get_tree().physics_frame
			if w.slow > 0.0 and w.slow < 15.5:
				var n := w.nearest(p.global_position, 14.0, 44.0)
				if n.y < 8.3:
					release()
					await phys(4)
					Input.action_press("jump")
					await phys(3)
					release()
					if p.state == Narem.S.MOUNTING:
						got = true
						break
				else:
					drive_to(w.point(n.x), false, 1.0)
			elif w.state == Creature.W.DIVE and f > 300:
				break
		release()
		if got:
			break
	check("presa", got)
	await wait(func() -> bool: return ch.step.id == "c4_gates", 8.0)
	check("in sella", ch.step.id == "c4_gates")
	var goals := Chapter.GATES + [Vector3(172, 0, 108)]
	for k in goals.size():
		var g: Vector3 = goals[k]
		for f in 60 * 60:
			await get_tree().physics_frame
			var d := Vector3(g.x - w.pos.x, 0, g.z - w.pos.z)
			var e := wrapf(atan2(d.x, d.z) - w.yaw, -PI, PI)
			_key("left", e > 0.12)
			_key("right", e < -0.12)
			_key("jump", p.stability < 0.45)
			if p.state != Narem.S.RIDING or (k < 3 and (ch._gate > k or ch.step.id == "c5_threshold")) or (k == 3 and d.length() < 26.0):
				break
		release()
		print("  porta %d: passo %s porta %d stato %d presa %.2f" % [k + 1, ch.step.id, ch._gate, p.state, p.stability])
	check("tre porte attraversate", ch.step.id == "c5_threshold")
	Input.action_press("back")
	await wait(func() -> bool: return p.state == Narem.S.RIDING and w.speed < 6.0 and p.dismount(), 15.0)
	release()
	await wait(func() -> bool: return p.state == Narem.S.FOOT, 6.0)
	check("discesa", p.state == Narem.S.FOOT, "a %.0f m dalla Soglia" % p.global_position.distance_to(box.sector.at(158, 108)))
	await go([Vector3(160, 0, 108)], true, 3.0, 60.0, func() -> bool: return ch.cine)
	check("scena della nave", await wait(func() -> bool: return ch.cine, 6.0))
	var t := ch.time
	await wait(func() -> bool: return ch.step.id == "free", 50.0)
	check("durata della scena 20-40 s", ch.time - t > 20.0 and ch.time - t < 40.0, "%.1f s" % (ch.time - t))
	check("fine capitolo, controllo libero", ch.step.id == "free" and p.state == Narem.S.FOOT and box.cam.cam.current)
	var o := p.global_position
	box.cam.yaw = 0.0
	Input.action_press("forward")
	await phys(90)
	release()
	check("si puo' camminare", p.global_position.distance_to(o) > 0.8)


## Strada lunga a piedi, lungo la roccia: nessun mezzo, nessun blocco.
func _ch_foot() -> void:
	ch.begin("c2_reach", true)
	box.player.teleport(box.sector.at(-52, -34, 0.1), 1.6)
	var ok: bool = await go([Vector3(-75, 0, -36), Vector3(-100, 0, -20), Vector3(-107, 0, 26), Vector3(-108, 0, 60), Vector3(-98, 0, 110), Vector3(-90, 0, 160), Vector3(-84, 0, 180)], true, 3.5, 200.0)
	check("strada lunga a piedi", ok and ch.step.id == "c2_device", "a %.0f s, passo %s, vita %.2f, allarme %.2f" % [ch.time, ch.step.id, box.player.hp, box.eco.heat])


## Fuga silenziosa: a piedi, passo irregolare a tratti.
func _ch_quiet() -> void:
	ch.begin("c3_escape", true)
	var p := box.player
	p.teleport(box.sector.at(-20, 120, 0.1), -1.0)
	box.eco.heat = 0.0
	p.sneak = true
	var ok: bool = await go([Vector3(20, 0, 85), Vector3(60, 0, 58), Vector3(79, 0, 41)], false, 1.6, 260.0)
	await phys(30)
	check("fuga silenziosa", ok and ch.step.id == "c4_iram" and not ch.flags.get("loud", true), "a %.0f s, allarme %.2f, loud %s" % [ch.time, box.eco.heat, ch.flags.get("loud")])


## Ogni passo: salva, azzera, riprende, stesso stato; riprendere due volte non cambia nulla.
func _ch_save() -> void:
	for s: Dictionary in ch.steps:
		ch.begin(s.id, true)
		await phys(4)
		ch.flags["m1"] = true
		ch.checkpoint()
		var d := Save.read()
		check("salvataggio " + s.id, d.get("step") == s.id)
		ch.explore()
		await phys(2)
		check("ripresa " + s.id, ch.resume() and ch.step.id == s.id and ch.flags.has("m1") and not ch.free)
		var f1 := str(ch.flags)
		ch.resume()
		check("ripresa ripetuta " + s.id, str(ch.flags) == f1 and ch.step.id == s.id)
		await phys(20)
		var p := box.player.global_position
		check("posizione valida " + s.id, p.y > box.sector.height(p.x, p.z) - 0.3)
	var g := FileAccess.open(Save.path, FileAccess.WRITE)
	g.store_string("{rotto")
	g.close()
	check("file rovinato: riparte dalla copia", ch.resume())
	# Colpito durante la missione: ritorno al riparo, passo intatto.
	ch.begin("c3_escape", true)
	box.player.teleport(box.sector.at(-20, 100, 0.1), 0.0)
	box.safe_spot = box.sector.at(-73, 176)
	await phys(10)
	var h: float = box.eco.heat
	box.hurt(2.0, Vector3.ZERO)
	await phys(200)
	check("colpito: riparo e passo conservati", ch.step.id == "c3_escape" and box.player.global_position.distance_to(box.sector.at(-73, 176)) < 6.0 and box.player.state == Narem.S.FOOT)
	check("mezzo vicino dopo la ripresa", box.rover.global_position.distance_to(box.player.global_position) < 46.0, "%.0f m" % box.rover.global_position.distance_to(box.player.global_position))
	# Ripreso lontano mentre era fermo: le gambe non inseguono l'appoggio vecchio.
	var worst := 0.0
	for q: Vector3 in [Vector3(0, 0, 20), Vector3(143, 0, 103), Vector3(-42, 0, -30)]:
		box.player.teleport(box.sector.at(q.x, q.z, 0.1), 1.0)
		await phys(200)
		for b: String in ["foot_L", "foot_R"]:
			var v: Vector3 = box.player.skeleton.global_transform * box.player.skeleton.get_bone_global_pose(box.player.skeleton.find_bone(b)).origin
			worst = maxf(worst, v.y - box.sector.height(v.x, v.z))
	check("piedi a terra dopo ogni ripresa", worst < 0.2, "caviglia al massimo a %.2f m" % worst)
	# La missione non altera l'ecologia: stessi parametri con e senza capitolo.
	check("ecologia indipendente", h <= 0.05 and box.worm.state in [Creature.W.ROAM, Creature.W.DIVE])


func _ch_skip() -> void:
	ch.begin()
	await phys(90)
	check("apertura in corso", ch.cine)
	var e := InputEventAction.new()
	e.action = "skip"
	e.pressed = true
	Input.parse_input_event(e)
	await phys(20)
	check("apertura saltata", not ch.cine and ch.step.id == "c1_tessa" and box.player.state == Narem.S.FOOT and box.cam.cam.current)
	check("salvato dopo l'apertura", Save.read().get("step") == "c1_tessa")
	e = InputEventAction.new()
	e.action = "skip"
	e.pressed = false
	Input.parse_input_event(e)
	ch.begin("c5_threshold", true)
	box.player.teleport(box.sector.at(163, 110, 0.1), 0.0)
	await wait(func() -> bool: return ch.cine, 5.0)
	await phys(40)
	e = InputEventAction.new()
	e.action = "skip"
	e.pressed = true
	Input.parse_input_event(e)
	await phys(30)
	check("nave saltata, stato coerente", ch.step.id == "free" and ch.flags.has("ship") and ch._ship.visible and box.player.state == Narem.S.FOOT)
	check("nave salvata", ch.resume() and ch._ship.visible)
	for l: String in ["it", "en"]:
		Settings.data["lang"] = l
		var bad := []
		for k: String in ch.data.sequences:
			for id: String in ch.data.sequences[k]:
				if not Loc.lines.has(id) or Loc.line(id) == id:
					bad.append(id)
		for s: Dictionary in ch.steps:
			if Loc.t(s.obj) == s.obj or Loc.t(s.quest) == s.quest:
				bad.append(s.id)
		check("testi completi " + l, bad.is_empty(), str(bad))
	Settings.data["lang"] = "it"


func _ch_well() -> void:
	ch.begin("c2_reach", true)
	ch.play("k_go")
	var p := box.player
	var m: Person = box.life.people["mirsa"]
	p.teleport(m.global_position + Vector3(1.0, 0.1, 1.5), 0.0)
	await phys(10)
	ch._used("mirsa")
	check("Mirsa indica la cisterna", ch.flags.has("well_known"))
	p.teleport(box.sector.at(12, -100, 0.1), 0.0)
	var hits := [0]
	for b: Bug in box.life.bugs:
		if b.kind == "sferza":
			b.bit.connect(func(_b: Bug) -> void: hits[0] += 1)
	await walk(Vector3(34, 0, -140), false, 1.0, 60.0)
	p.sneak = true
	var ok: bool = await walk(Vector3(37.6, 0, -188), false, 1.0, 90.0)
	check("cisterna raggiunta", ok, "morsi %d, vita %.2f" % [hits[0], p.hp])
	await go([Chapter.WELL], false, 2.7, 6.0)
	print("  al pozzo: distanza %.2f, dislivello %.2f, vicino %s" % [Vector2(p.global_position.x - 35.0, p.global_position.z + 189.0).length(), p.global_position.y - box.sector.height(35, -189), ch.current()])
	await press_use()
	await phys(300)
	check("acqua attinta", ch.flags.has("well"), "vita %.2f" % p.hp)
	p.teleport(m.global_position + Vector3(1.0, 0.1, 1.5), 0.0)
	await phys(20)
	box.interact()
	await phys(10)
	check("ricompensa", ch.flags.has("rope") and not ch.flags.has("well"))
	ch._used("mirsa")
	check("non ripetibile", not ch.flags.has("well_known"))