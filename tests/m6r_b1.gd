extends "res://tests/m6r_b0.gd"
## Cancello B1. --qa=eco_drive|eco_run|eco_walk|eco_sneak|eco_rock|ride|fauna|npc

const LOOP := [Vector3(0, 0, 60), Vector3(-20, 0, 120), Vector3(20, 0, 200), Vector3(150, 0, 190), Vector3(180, 0, 70), Vector3(60, 0, 80)]
var _wp := 0


## Pilota automatico: agisce solo su comandi e camera, come un giocatore.
func drive_to(p: Vector3, run := false, near := 3.0) -> bool:
	var pl := box.player
	var o: Vector3 = pl.global_position
	var d := Vector3(p.x - o.x, 0, p.z - o.z)
	if d.length() < near:
		release()
		return true
	var a := atan2(-d.x, -d.z)
	if pl.state == Narem.S.DRIVING:
		var e := wrapf(a - box.rover.rotation.y, -PI, PI)
		_key("left", e > 0.10)
		_key("right", e < -0.10)
		_key("forward", absf(e) < 1.3 or box.rover.speed < 5.0)
	else:
		box.cam.yaw = a
		_key("forward", true)
		_key("sprint", run)
	return false


func _key(a: String, on: bool) -> void:
	if on:
		Input.action_press(a)
	elif Input.is_action_pressed(a):
		Input.action_release(a)


func _eco(mode: String) -> Dictionary:
	var p := box.player
	var w := box.worm
	box.god = true
	box.eco.log_on = true
	box.eco.heat = 0.0
	w.place(Vector3(120, 0, 195), PI)
	var path := LOOP
	if mode == "rock":
		path = [Vector3(-118, 0, 24), Vector3(-108, 0, 6), Vector3(-126, 0, 2), Vector3(-129, 0, 16)]
	p.teleport(box.sector.at(path[0].x, path[0].z, 0.1))
	if mode == "drive":
		box.rover.place(box.sector.at(0, 60, 0.4), PI)
		p.put_in(box.rover)
	p.sneak = mode == "sneak"
	var r := {"near": -1.0, "seen": -1.0, "hunt": -1.0, "strike": -1.0, "hits": 0, "min": 1e9, "heat": 0.0, "trail": 0.0, "body": 0.0}
	var i := 1
	for f in 120 * 60:
		await get_tree().physics_frame
		var s := f / 60.0
		if drive_to(path[i % path.size()], mode in ["run", "rock"], 7.0 if mode == "drive" else 2.5):
			i += 1
		# Cio' che il giocatore vede: solco o corpo dentro l'inquadratura, con il terreno che puo' coprirlo.
		if f % 6 == 0 and w.visible:
			var best := 0.0
			for q in range(0, 112, 8):
				var pr := w.profile(q)
				if pr < -7.9:
					continue
				var pt := w.point(q) + Vector3.UP * 3.5
				var c := box.cam.cam
				if not c.is_position_in_frustum(pt) or c.global_position.distance_to(pt) > 170.0:
					continue
				if not box.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(c.global_position, pt, 1)).is_empty():
					continue
				best = maxf(best, 2.0 if pr > -3.5 else 1.0)
			if best > 0.0:
				r.trail += 0.1
			if best > 1.0:
				r.body += 0.1
		r.heat = maxf(r.heat, box.eco.heat)
		var d := w.nearest(p.global_position, 0.0, 110.0).y
		if w.visible:
			r.min = minf(r.min, d)
		if r.near < 0.0 and w.state == Creature.W.NEAR:
			r.near = s
		if r.seen < 0.0 and w.visible and d < 130.0:
			r.seen = s
		if r.hunt < 0.0 and w.state == Creature.W.HUNT:
			r.hunt = s
		if r.strike < 0.0 and w.state == Creature.W.STRIKE:
			r.strike = s
		if r.strike > 0.0 and s > r.strike + 14.0:
			break
	release()
	print("  %s: in vista solco %.1f s, corpo %.1f s" % [mode, r.trail, r.body])
	print("  %s: segnali %.0f s, visibile %.0f s, caccia %.0f s, colpo %.0f s, allarme max %.2f, distanza min %.0f m" % [mode, r.near, r.seen, r.hunt, r.strike, r.heat, r.min])
	return r


func _eco_drive() -> void:
	var r: Dictionary = await _eco("drive")
	check("guida continua: segnali in 15-30 s", r.near > 8.0 and r.near < 30.0, "%.0f s" % r.near)
	check("guida continua: incontro in 30-60 s", r.seen > 15.0 and r.seen < 60.0 and r.hunt > 0.0 and r.hunt < 60.0, "visibile %.0f, caccia %.0f" % [r.seen, r.hunt])
	check("guida continua: il verme si vede davvero", r.trail > 4.0 and r.body > 2.0, "solco %.1f s, corpo %.1f s nell'inquadratura" % [r.trail, r.body])
	check("il colpo arriva dopo un preavviso", r.strike < 0.0 or r.strike - r.seen > 3.0, "%.0f s dopo l'avvistamento" % (r.strike - r.seen))
	# Fuga sulla roccia: perde il bersaglio e si allontana.
	var p := box.player
	box.rover.place(box.sector.at(60, 40, 0.4), 0.0)
	p.put_in(box.rover)
	box.eco.heat = 0.9
	for f in 600:
		await get_tree().physics_frame
		if drive_to(Vector3(77, 0, 38), false, 6.0):
			break
	release()
	p.teleport(box.sector.at(76, 38, 0.1))
	var gone := -1.0
	for f in 60 * 40:
		await get_tree().physics_frame
		if box.worm.state in [Creature.W.DIVE, Creature.W.ROAM] and gone < 0.0:
			gone = f / 60.0
			break
	check("sulla roccia perde il bersaglio", gone >= 0.0 and gone < 30.0, "%.0f s" % gone)


func _eco_run() -> void:
	var r: Dictionary = await _eco("run")
	check("corsa: richiama il verme", r.near > 8.0 and r.hunt > 0.0, "segnali %.0f s, caccia %.0f s" % [r.near, r.hunt])


func _eco_walk() -> void:
	var r: Dictionary = await _eco("walk")
	check("cammino ritmico: rischio medio", r.near > 40.0 and r.near < 110.0, "segnali %.0f s" % r.near)


func _eco_sneak() -> void:
	var r: Dictionary = await _eco("sneak")
	check("passo irregolare: nessun richiamo", r.near < 0.0 and r.heat < 0.05, "allarme max %.2f" % r.heat)


func _eco_rock() -> void:
	var r: Dictionary = await _eco("rock")
	check("corsa sulla roccia: nessun richiamo", r.near < 0.0 and r.heat < 0.15, "allarme max %.2f" % r.heat)


## Tre percorsi: richiamo, presa, guida, discesa; poi presa mancata e perdita di presa.
func _ride() -> void:
	var p := box.player
	var w := box.worm
	box.god = true
	var hand := 0.0
	var foot := 0.0
	var step := 0.0
	var su := 0.0
	var routes := [[Vector3(40, 0, 80), Vector3(150, 0, 90), 0.0], [Vector3(0, 0, 130), Vector3(110, 0, 185), 1.0], [Vector3(-60, 0, 70), Vector3(-10, 0, 160), -1.0]]
	for k in 3:
		var c: Vector3 = routes[k][0]
		w.place(c + Vector3(150 if k != 0 else -20, 0, 60 if k == 0 else 20), PI)
		w.pos.z = clampf(w.pos.z + (90.0 if k == 0 else 0.0), -20, 210)
		w.place(w.pos, PI)
		p.teleport(box.sector.at(c.x + 1.0, c.z + 1.0, 0.1))
		box.eco.thump = c
		var got := -1.0
		for f in 60 * 70:
			await get_tree().physics_frame
			# Si tiene di fianco al corpo, a distanza di presa.
			if w.slow > 0.0 and w.slow < 15.0:
				var n := w.nearest(p.global_position, 14.0, 44.0)
				if n.y < 8.3:
					release()
					await phys(6)
					Input.action_press("jump")
					await phys(3)
					Input.action_release("jump")
					if p.state == Narem.S.MOUNTING:
						got = f / 60.0
						break
				else:
					drive_to(w.point(n.x), false, 1.0)
		release()
		check("percorso %d: presa" % (k + 1), got > 0.0, "dopo %.0f s" % got)
		if got < 0.0:
			continue
		var last := p.body.bone_pos("hips")
		for f in 60 * 5:
			await get_tree().process_frame
			var h := p.body.bone_pos("hips")
			if k == 0 and f < 40 and f % 3 == 0:
				pass
			if h.distance_to(last) > 0.40:
				print("  k%d t %.3f verme %.1f passo %.2f laterale %.2f quota %.2f avanti %.2f" % [k, p._t, w.speed, h.distance_to(last), w.frame(p.ride_d).basis.x.dot(h - w.frame(p.ride_d).origin), h.y - box.sector.height(h.x, h.z), w.frame(p.ride_d).basis.z.dot(h - w.frame(p.ride_d).origin)])
			if h.distance_to(last) > step:
				step = h.distance_to(last)
				su = p._t
			last = h
		check("percorso %d: in sella" % (k + 1), p.state == Narem.S.RIDING)
		var y0 := w.yaw
		var a0 := w.pos
		var t: Vector3 = routes[k][1]
		for f in 60 * 40:
			await get_tree().process_frame
			var d := Vector3(t.x - w.pos.x, 0, t.z - w.pos.z)
			var e := wrapf(atan2(d.x, d.z) - w.yaw, -PI, PI)
			_key("left", e > 0.15)
			_key("right", e < -0.15)
			_key("jump", p.stability < 0.5)
			for s: String in ["L", "R"]:
				hand = maxf(hand, p.err["hand" + s])
				foot = maxf(foot, p.err["foot" + s])
			if d.length() < 34.0 or p.state != Narem.S.RIDING:
				break
		release()
		check("percorso %d: guida" % (k + 1), w.pos.distance_to(a0) > 40.0 and p.state == Narem.S.RIDING, "spostamento %.0f m, svolta %.0f gradi, stabilita' %.2f" % [w.pos.distance_to(a0), rad_to_deg(absf(wrapf(w.yaw - y0, -PI, PI))), p.stability])
		Input.action_press("back")
		for f in 60 * 12:
			await get_tree().process_frame
			if w.speed < 6.0 and p.dismount():
				break
		release()
		await phys(170)
		var g := box.sector.height(p.global_position.x, p.global_position.z)
		check("percorso %d: discesa" % (k + 1), p.state == Narem.S.FOOT and absf(p.global_position.y - g) < 1.2, "stato %d, quota dal suolo %.2f" % [p.state, p.global_position.y - g])
	check("mani e piedi in sella", hand < 0.06 and foot < 0.06, "mani %.1f cm, piedi %.1f cm" % [hand * 100, foot * 100])
	check("salita senza scatti", step < 0.45, "passo max %.2f m a t=%.2f" % [step, su])
	# Presa mancata: troppo lontano, il verme prosegue e si puo' riprovare.
	w.place(Vector3(60, 0, 200), PI)
	p.teleport(box.sector.at(40, 80, 0.1))
	check("presa fuori portata rifiutata", not p.try_grab() and p.state == Narem.S.FOOT)
	# Perdita di presa: caduta senza blocco.
	w.ride_begin()
	w.depth = -1.5
	p.ride_d = 20.0
	p.body.free_pose(p._ride_pose)
	p.set_state(Narem.S.MOUNTING)
	await phys(200)
	p.stability = 0.0
	p.dismount(true)
	await phys(200)
	check("caduta: controllo restituito", p.state == Narem.S.FOOT and p.global_position.y > box.sector.height(p.global_position.x, p.global_position.z) - 0.3)


func _fauna() -> void:
	var p := box.player
	box.worm.enabled = false
	var sc: Bug = null
	var sf: Bug = null
	for b: Bug in box.life.bugs:
		if b.kind == "scarab" and b.home.x < -100.0 and sc == null:
			sc = b
		if b.kind == "sferza" and b.home.x > 100.0:
			sf = b
	check("due specie presenti", sc != null and sf != null, "%d animali" % box.life.bugs.size())
	# Scarabeo: a distanza gira, da vicino scappa e si interra.
	p.teleport(box.sector.at(sc.home.x + 16, sc.home.z + 14, 0.1))
	box.cam.snap(0.0)
	var seen := {}
	var a := sc.global_position
	var moved := 0.0
	for f in 60 * 14:
		await get_tree().physics_frame
		seen[sc.state] = true
		moved = maxf(moved, sc.global_position.distance_to(a))
	check("scarabeo pattuglia", seen.has(Bug.B.WANDER) and moved > 0.5, "%.1f m" % moved)
	p.teleport(box.sector.at(sc.global_position.x + 2.2, sc.global_position.z, 0.1))
	for f in 60 * 5:
		_key("forward", f % 40 < 20)
		await get_tree().physics_frame
		seen[sc.state] = true
	release()
	check("scarabeo scappa e si interra", seen.has(Bug.B.FLEE) and seen.has(Bug.B.HIDDEN))
	# Sferza: avviso, poi colpo; se ci si allontana smette.
	var bites := [0]
	sf.bit.connect(func(_b: Bug) -> void: bites[0] += 1)
	p.teleport(box.sector.at(sf.global_position.x + 4.0, sf.global_position.z + 1.0, 0.1))
	var warn := -1.0
	var bite := -1.0
	for f in 60 * 14:
		await get_tree().physics_frame
		if warn < 0.0 and sf.state == Bug.B.ALERT:
			warn = f / 60.0
		if bite < 0.0 and bites[0] > 0:
			bite = f / 60.0
	check("sferza avverte prima di colpire", warn >= 0.0 and bite - warn > 1.4, "avviso %.1f s, colpo %.1f s" % [warn, bite])
	check("colpo limitato da pausa", bites[0] >= 1 and bites[0] <= 4 and p.hp > 0.0, "%d colpi in 14 s" % bites[0])
	p.teleport(box.sector.at(sf.home.x + 34, sf.home.z + 6, 0.1))
	await phys(60 * 5)
	check("sferza lascia andare chi si allontana", sf.state in [Bug.B.IDLE, Bug.B.WANDER, Bug.B.RECOVER], "stato %d" % sf.state)
	p.teleport(box.sector.at(sf.home.x + 24, sf.home.z + 6, 0.1))
	box.set_light("storm")
	await phys(60 * 12)
	check("tempesta: la sferza si ritira", sf.state in [Bug.B.HIDDEN, Bug.B.FLEE], "stato %d" % sf.state)
	box.set_light("day")
	# Piedi: ogni zampa piantata sta sul terreno.
	var gap := 0.0
	for l: Dictionary in sf._legs:
		if l.u >= 1.0:
			gap = maxf(gap, absf((l.foot as Vector3).y - sf._floor(l.foot.x, l.foot.z)))
	check("zampe a terra", gap < 0.05, "%.3f m" % gap)


func _npc() -> void:
	var p := box.player
	box.worm.enabled = false
	p.teleport(box.sector.at(-38, -36, 0.1))
	box.cam.snap(0.0)
	var q := {}
	var seen := {}
	var clip := {}
	for n: String in box.life.people:
		q[n] = box.life.people[n].global_position
		seen[n] = {}
	var inside := []
	for f in 60 * 105:
		await get_tree().physics_frame
		if f % 6:
			continue
		for n: String in box.life.people:
			var e: Person = box.life.people[n]
			seen[n][e.at] = true
			if e.global_position.distance_to(box.cam.global_position) > 160.0:
				continue
			var s := PhysicsShapeQueryParameters3D.new()
			var c := CapsuleShape3D.new()
			c.radius = 0.22
			c.height = 1.3
			s.shape = c
			s.transform.origin = e.global_position + Vector3.UP * 1.05
			s.collision_mask = 1
			if not box.get_world_3d().direct_space_state.intersect_shape(s, 1).is_empty():
				clip[n] = clip.get(n, 0) + 1
				if inside.size() < 5:
					inside.append([n, e.global_position - Life.RIFUGIO])
	for n: String in ["tessa", "mirsa", "dorel"]:
		check("routine di " + n, seen[n].size() >= 3, "tappe %d, compenetrazioni %d" % [seen[n].size(), clip.get(n, 0)])
		check(n + " non attraversa i muri", clip.get(n, 0) == 0, str(inside))
	box.set_light("storm")
	await phys(60 * 14)
	for n: String in ["tessa", "mirsa", "dorel"]:
		var e: Person = box.life.people[n]
		check("tempesta: %s al riparo" % n, e.global_position.distance_to(box.sector.at(e.shelter.x, e.shelter.z)) < 0.6, "%.1f m" % e.global_position.distance_to(e.shelter))
	box.set_light("day")