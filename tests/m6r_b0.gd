extends Node
## Cancello B0. --qa=gait|rover|run|edge  (parti indipendenti, eseguibili in parallelo)

var TAG: String:
	get: return "B1" if box.args["qa"].begins_with("eco") or box.args["qa"] in ["ride", "fauna", "npc"] else ("B0" if box.args["qa"] in ["gait", "rover", "run10", "edge"] else "B2")
var box: Sandbox
var fails := 0
var frame_fn := Callable()


func _ready() -> void:
	_run.call_deferred()


func check(n: String, ok: bool, info := "") -> void:
	fails += int(not ok)
	print(TAG + " ", "PASS " if ok else "FAIL ", n, "  ", info)


func phys(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func release() -> void:
	for a in ["forward", "back", "left", "right", "sprint", "jump"]:
		Input.action_release(a)


func _run() -> void:
	box.god = true
	if box.args["qa"] in ["gait", "rover", "run10"]:
		box.worm.enabled = false
	await phys(20)
	await call("_" + String(box.args["qa"]))
	print(TAG + " RESULT ", box.args["qa"], " ", "PASS" if fails == 0 else "FAIL %d" % fails)
	get_tree().quit(mini(fails, 1))


## Deriva del piede durante ogni appoggio (blocco pieno) e penetrazione della caviglia.
func _drift(n: String, from: Vector3, yaw: float, keys: Array, sneak: bool, frames: int, lim: float) -> void:
	var p := box.player
	p.teleport(box.sector.at(from.x, from.z, 0.05), yaw)
	p.sneak = sneak
	box.cam.snap(yaw)
	for k: String in keys:
		Input.action_press(k)
	await phys(60)
	var from_p := {"L": Vector3.INF, "R": Vector3.INF}
	var worst := []
	var cur := {"L": 0.0, "R": 0.0}
	var sink := 0.0
	var v := 0.0
	for i in frames:
		await get_tree().process_frame
		await RenderingServer.frame_pre_draw if DisplayServer.get_name() != "headless" else null
		v += p.speed / frames
		for s: String in ["L", "R"]:
			var a := p.body.bone_pos("foot_" + s)
			if p.body._held[s] and p.body._lw[s] >= 1.0:
				if from_p[s] == Vector3.INF:
					from_p[s] = a
					cur[s] = 0.0
				cur[s] = maxf(cur[s], Vector2(a.x - from_p[s].x, a.z - from_p[s].z).length())
				sink = maxf(sink, box.sector.height(a.x, a.z) + 0.092 - a.y)
			elif from_p[s] != Vector3.INF:
				worst.append(cur[s])
				from_p[s] = Vector3.INF
	release()
	p.sneak = false
	worst.sort()
	var m: float = worst[-1] if worst.size() else INF
	check("piede in appoggio: " + n, worst.size() > 2 and m < lim, "appoggi %d  mediana %.1f cm  max %.1f cm  affondamento %.1f cm  vel %.2f" % [worst.size(), worst[worst.size() / 2] * 100 if worst.size() else -1.0, m * 100, sink * 100, v])


func _gait() -> void:
	var a := Vector3(-38, 0, -22)
	await _drift("cammino", a, PI, ["forward"], false, 420, 0.05)
	await _drift("corsa", a, PI, ["forward", "sprint"], false, 420, 0.05)
	await _drift("andatura irregolare", a, PI, ["forward"], true, 420, 0.05)
	# Pendio: cerca il tratto piu' ripido percorribile vicino alla partenza.
	var best := Vector3.ZERO
	var bs := 1.0
	for i in 900:
		var x := -90.0 + (i % 30) * 5.0
		var z := -10.0 + (i / 30) * 4.0
		var ny: float = box.sector.normal(x, z, 1.0).y
		if ny > 0.86 and ny < bs:
			bs = ny
			best = Vector3(x, 0, z)
	var n: Vector3 = box.sector.normal(best.x, best.z, 1.0)
	var yaw := atan2(n.x, n.z)
	await _drift("salita %.0f gradi" % rad_to_deg(acos(bs)), best - Vector3(-n.x, 0, -n.z).normalized() * 3.0, yaw, ["forward"], false, 200, 0.09)
	await _drift("discesa", best, yaw + PI, ["forward"], false, 200, 0.09)


## Distanza delle mani dalle prese, del bacino dal sedile e continuita' della salita.
func _rover() -> void:
	var p := box.player
	var r := box.rover
	var ok := 0
	var tries := 0
	var hand := 0.0
	var seat := 0.0
	var foot := 0.0
	var jump := 0.0
	for k in 20:
		var sp: Array = [[-24, -30], [-6, -14], [42, -7], [-10, 6], [20, 10]][k % 5]
		r.speed = 0.0
		r.place(box.sector.at(sp[0], sp[1], 0.3), k * 1.3)
		p.teleport(box.sector.at(sp[0] + 14, sp[1], 0.1))
		await phys(50)
		var side := 1.0 if k % 2 == 0 else -1.0
		var o: Vector3 = r.global_transform * Vector3(2.3 * side, 0, [-2.4, 0.0, 2.2][k % 3])
		p.teleport(box.sector.at(o.x, o.z, 0.1), r.rotation.y)
		await phys(15)
		tries += 1
		if not p.can_enter(r):
			print("  non consentito in ", sp, " pendenza ", r._body.global_basis.y.y)
			continue
		p.enter(r)
		var last := p.body.bone_pos("hips")
		var yv := Vector3.ZERO
		for i in 700:
			await get_tree().process_frame
			var h := p.body.bone_pos("hips")
			var dt := maxf(get_process_delta_time(), 0.001)
			var v := (h - last) / dt
			if i > 0:
				jump = maxf(jump, v.length())
			yv = v
			last = h
			if p.state == Narem.S.DRIVING:
				break
		if p.state != Narem.S.DRIVING:
			print("  salita non conclusa: stato ", p.state)
			continue
		Input.action_press("forward")
		Input.action_press("left" if k % 2 else "right")
		for i in 70:
			await get_tree().process_frame
			if i < 20:
				continue
			for s: String in ["L", "R"]:
				hand = maxf(hand, p.err["hand" + s])
				foot = maxf(foot, p.err["foot" + s])
			seat = maxf(seat, p.err["seat"])
		release()
		Input.action_press("jump")
		await phys(90)
		release()
		if not p.leave():
			print("  uscita rifiutata in ", sp)
			continue
		last = p.body.bone_pos("hips")
		for i in 400:
			await get_tree().process_frame
			var h := p.body.bone_pos("hips")
			jump = maxf(jump, (h - last).length() / maxf(get_process_delta_time(), 0.001))
			last = h
			if p.state == Narem.S.FOOT and i > 60:
				break
		await phys(10)
		if p.state == Narem.S.FOOT and p.is_on_floor():
			ok += 1
	check("20 cicli sali-guida-scendi", ok >= 18, "%d completi su %d" % [ok, tries])
	check("mani sulla corona", hand < 0.03, "scarto max %.1f cm" % (hand * 100))
	check("bacino sul sedile", seat < 0.03, "scarto max %.1f cm" % (seat * 100))
	check("piedi ai pedali", foot < 0.05, "scarto max %.1f cm" % (foot * 100))
	check("nessuno scatto", jump < 6.0, "velocita' max del bacino %.1f m/s" % jump)


## Corsa casuale: dieci minuti simulati di cambi di direzione, salti e spinte contro ostacoli.
func _run10() -> void:
	var p := box.player
	seed(41)
	p.teleport(box.sector.at(-38, -31, 0.1))
	var fell := 0
	var stuck := 0
	var inside := 0
	var tele := 0.0
	var last := p.global_position
	var still := 0
	var cam_low := 0
	var keys := ["forward", "back", "left", "right"]
	for i in int(box.args.get("secs", "600")) * 60:
		if i % 24 == 0:
			release()
			Input.action_press(keys[randi() % 4])
			if randf() < 0.5:
				Input.action_press(keys[randi() % 4])
			if randf() < 0.7:
				Input.action_press("sprint")
			if randf() < 0.3:
				Input.action_press("jump")
		if i % 400 == 0:
			box.cam.yaw = randf_range(-PI, PI)
		# Ogni minuto cambia zona: dune, canyon, rifugio, mezzo.
		if i % 3600 == 0:
			var z: Array = [[-38, -31], [-20, -44], [60, -36], [0, 40], [-41, -46], [-24, -27], [120, 20], [-120, -30], [90, -44], [-80, 60]][(i / 3600) % 10]
			p.teleport(box.sector.at(z[0], z[1], 0.3))
			last = p.global_position
		await get_tree().physics_frame
		var q := p.global_position
		tele = maxf(tele, q.distance_to(last))
		still = still + 1 if q.distance_to(last) < 0.002 else 0
		if still == 600:
			stuck += 1
			print("  fermo in ", q)
		last = q
		if q.y < box.sector.height(q.x, q.z) - 0.4:
			fell += 1
		var c := box.cam.global_position
		if c.y < box.sector.height(c.x, c.z) + 0.1:
			cam_low += 1
		if i % 10 == 0:
			var ps := PhysicsPointQueryParameters3D.new()
			ps.position = c
			ps.collision_mask = 1 | 8 | 32
			inside += int(not box.get_world_3d().direct_space_state.intersect_point(ps, 1).is_empty())
	release()
	check("nessuna caduta sotto il terreno", fell == 0, "%d fotogrammi" % fell)
	check("nessun teletrasporto", tele < 0.35, "passo max %.2f m" % tele)
	check("mai bloccato 10 s", stuck == 0, "%d" % stuck)
	check("camera sopra il suolo", cam_low == 0, "%d" % cam_low)
	check("camera fuori dai solidi", inside == 0, "%d campioni" % inside)


## Casi limite: parete, lato ostruito, pendio, mezzo in moto, interruzione, ripristino, verme.
func _edge() -> void:
	var p := box.player
	var r := box.rover
	# Muro finto accanto a un lato, poi a entrambi.
	r.place(box.sector.at(-24, -30, 0.3), 0.0)
	p.teleport(box.sector.at(-21.6, -30, 0.1))
	await phys(50)
	var walls := []
	for s: float in [1.0, -1.0]:
		var w := StaticBody3D.new()
		w.collision_layer = 1
		var c := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = Vector3(0.4, 4, 5)
		c.shape = b
		w.add_child(c)
		walls.append(w)
	p.enter(r)
	await phys(500)
	check("salita dal lato libero", p.state == Narem.S.DRIVING)
	add_child(walls[0])
	walls[0].global_position = r.global_transform * Vector3(1.45, 1.4, 0)
	await phys(3)
	var okl := p.leave()
	await phys(200)
	var l := r.global_transform.affine_inverse() * p.global_position
	check("uscita dal lato opposto al muro", okl and l.x < 0.0 and p.state == Narem.S.FOOT, "x locale %.2f" % l.x)
	p.enter(r)
	await phys(500)
	add_child(walls[1])
	walls[1].global_position = r.global_transform * Vector3(-1.45, 1.4, 0)
	await phys(3)
	check("due lati ostruiti: resta a bordo", not p.leave() and p.state == Narem.S.DRIVING)
	for w: Node in walls:
		w.queue_free()
	await phys(3)
	# Interruzione a meta' avvicinamento.
	p.leave()
	await phys(200)
	p.teleport(r.global_transform * Vector3(-2.2, 0.3, -2.6))
	await phys(10)
	p.enter(r)
	await phys(12)
	var mid := p.state == Narem.S.ENTERING
	p.cancel()
	await phys(5)
	check("salita annullata: controllo restituito", mid and p.state == Narem.S.FOOT and not p._shape.disabled)
	r.speed = 6.0
	check("vietato salire in moto", not p.can_enter(r))
	r.speed = 0.0
	# Pendio.
	r.place(box.sector.at(42, -7, 0.3), 0.7)
	await phys(60)
	var o := r.global_transform * Vector3(2.0, 0, 0.2)
	p.teleport(box.sector.at(o.x, o.z, 0.1))
	await phys(15)
	if p.can_enter(r):
		p.enter(r)
		await phys(500)
		check("salita su pendio", p.state == Narem.S.DRIVING)
		p.leave()
		await phys(200)
	check("nessuna caduta su pendio", p.global_position.y > box.sector.height(p.global_position.x, p.global_position.z) - 0.1)
	# Salti contro la parete del canyon.
	p.teleport(box.sector.at(-20, -46, 0.2), 0.0)
	box.cam.snap(0.0)
	var low := INF
	for i in 600:
		Input.action_press("forward")
		if i % 40 == 0:
			Input.action_press("jump")
		elif i % 40 == 4:
			Input.action_release("jump")
		await get_tree().physics_frame
		low = minf(low, p.global_position.y - box.sector.height(p.global_position.x, p.global_position.z))
	release()
	check("salti contro la parete", low > -0.2 , "quota minima %.2f" % low)
	# Verme addosso da tre angoli: spinta senza salti.
	for z: float in [50.0, 62.0, 74.0]:
		p.teleport(box.sector.at(-8, z, 0.05))
		var w := box.worm
		w.place(Vector3(60, 0, 62), -PI / 2, -3.0)
		w.state = Creature.W.DIVE
		w.speed = 13.0
		var step := 0.0
		var last := p.global_position
		var fell := false
		for i in 3000:
			await get_tree().physics_frame
			if step < 0.6 and p.global_position.distance_to(last) > 0.6:
				print("  salto i=%d %s -> %s stato %d vel %s shove %s last_safe %s" % [i, last, p.global_position, p.state, p.velocity, p.shove, p.last_safe])
			step = maxf(step, p.global_position.distance_to(last))
			last = p.global_position
			fell = fell or last.y < box.sector.height(last.x, last.z) - 0.6
			w.goal = Vector3(-200, 0, 62)
			w.depth = -3.0
			w.t = 1.0
			if i > 720:
				break
		check("passaggio del verme z=%.0f" % z, step < 0.6 and not fell, "spostamento max per passo %.2f m" % step)