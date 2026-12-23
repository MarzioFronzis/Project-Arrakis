extends "res://tests/m6r_b2.gd"
## Audio: --qa=snd. Verifica che ogni suono parta quando deve e taccia quando deve.


func lv(p: Node) -> float:
	return db_to_linear(p.volume_db) if p.playing else 0.0


func _run() -> void:
	ch = box.chapter
	var s: M6RSound = box.sound
	box.god = true
	await phys(5)
	var miss := []
	for l: String in ["it", "en"]:
		for q: String in ch.data.sequences:
			for id: String in ch.data.sequences[q]:
				if not ResourceLoader.exists("res://assets/m6r/voice/%s/%s.ogg" % [l, id]):
					miss.append(l + "/" + id)
	check("una voce per ogni battuta, due lingue", miss.is_empty(), str(miss))
	ch.explore()
	await phys(120)
	check("vento aperto", lv(s._flat.wind_loop) > 0.3, "%.2f" % lv(s._flat.wind_loop))
	# Passi: stessa cadenza del corpo, silenzio da fermi.
	s.counts.clear()
	await phys(180)
	var still := int(s.counts.get("step_sand", 0))
	box.player.teleport(box.sector.at(0, 20, 0.1), 0.0)
	await phys(30)
	s.counts.clear()
	Input.action_press("forward")
	await phys(360)
	var walk := int(s.counts.get("step_sand", 0))
	Input.action_press("sprint")
	await phys(60)
	s.counts.clear()
	await phys(300)
	var run := int(s.counts.get("step_sand", 0))
	release()
	Input.action_release("forward")
	Input.action_release("sprint")
	check("passi legati al contatto", still <= 1 and walk >= 8 and walk <= 16 and run >= 11 and run <= 20, "fermo %d in 3 s, cammino %d in 6 s, corsa %d in 5 s" % [still, walk, run])
	# Motore: sale con la velocita', tace senza guidatore.
	var e := func() -> float:
		var t := 0.0
		for p in s._eng:
			t += lv(p) ** 2
		return sqrt(t)
	var off: float = e.call()
	box.rover.place(box.sector.at(0, 30, 0.3), PI)
	box.player.put_in(box.rover)
	await phys(90)
	var idle: float = e.call()
	var r0 := s.rpm
	Input.action_press("forward")
	var top := 0.0
	var dips := 0
	var last := 0.0
	for i in 420:
		await get_tree().physics_frame
		top = maxf(top, s.rpm)
		if s.rpm < last - 0.004 and box.rover.speed > 2.0:
			dips += 1
		last = s.rpm
	var full: float = e.call()
	Input.action_release("forward")
	check("motore: minimo, salita, cambiate", off < 0.01 and idle > 0.1 and full > idle and top > r0 + 0.35 and dips > 3, "spento %.2f minimo %.2f pieno %.2f giri %.2f-%.2f" % [off, idle, full, r0, top])
	# Verme: il rombo cresce avvicinandosi, il segnalatore batte, la musica cambia.
	box.player.teleport(box.sector.at(40, 80, 0.1), 0.0)
	await phys(200)
	check("motore spento dopo la discesa", e.call() < 0.02, "%.3f" % e.call())
	s.counts.clear()
	box.worm.stage(box.sector.at(40, 170), 0.0, -1.0, 12.0)
	await phys(120)
	check("rombo del verme emerso", lv(s._rumble) > 0.5, "%.2f" % lv(s._rumble))
	box.worm.unstage()
	box.eco.heat = 0.9
	await phys(700)
	check("tensione in musica", s.track == "music_tense" or s.track == "music_calm" and box.eco.heat < 0.62, s.track)
	# Gola e spazio aperto suonano diversi.
	var open := s.canyon
	box.player.teleport(box.sector.at(35, -186, 0.1), 0.0)
	box.cam.snap(0.0)
	await phys(300)
	check("risonanza della gola", s.canyon > open + 0.2, "aperto %.2f gola %.2f" % [open, s.canyon])
	box.set_light("storm")
	await phys(240)
	check("tempesta", lv(s._flat.storm_loop) > 0.5 and lv(s._flat.wind_loop) < 0.1)
	box.set_light("sunset")
	ch.say_line("t_4")
	await phys(30)
	check("la voce abbassa la musica", s._duck > 0.9)
	var busy := 0
	for p in s._pool:
		busy += int(p.playing)
	check("canali entro il limite", busy <= 20, str(busy))
	release()
	Save.wipe()
	print("C1 RESULT snd ", "PASS" if fails == 0 else "FAIL %d" % fails)
	get_tree().quit(mini(fails, 1))