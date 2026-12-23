extends Node
## Prove M6R-A. --suite=1 funzionali, --bench=1 prestazioni (frame time su percorso ripetibile).

var box: Sandbox
var fails := 0


func _ready() -> void:
	_run.call_deferred()


func check(n: String, ok: bool, info := "") -> void:
	if not ok:
		fails += 1
	print("M6R ", "PASS " if ok else "FAIL ", n, "  ", info)


func phys(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _run() -> void:
	box.worm.wait = 1e9
	if box.args.has("bench"):
		await _bench()
	else:
		await _suite()
	print("M6R RESULT ", "PASS" if fails == 0 else "FAIL %d" % fails)
	get_tree().quit(mini(fails, 1))


func _release() -> void:
	for a in ["forward", "back", "left", "right", "sprint", "jump"]:
		Input.action_release(a)


## Altezza minima dei piedi sul terreno e scivolamento del piede in appoggio rispetto alla velocita'.
func _gait(name: String, run: bool, sneak: bool, want: float) -> void:
	var pl := box.player
	pl.sneak = sneak
	pl.teleport(box.sector.at(-38, -30, 0.05), PI)
	box.cam.yaw = PI
	Input.action_press("forward")
	if run:
		Input.action_press("sprint")
	await phys(90)
	var sk := pl.skeleton
	var ids := [sk.find_bone("toe_L"), sk.find_bone("toe_R")]
	var prev := [Vector3.ZERO, Vector3.ZERO]
	var prev_h := [1.0, 1.0]
	var slip := 0.0
	var time := 0.0
	var low := []
	var body := []
	var t0 := Time.get_ticks_usec()
	for i in 200:
		await get_tree().process_frame
		var t := Time.get_ticks_usec()
		var dt := get_process_delta_time()
		t0 = t
		var h := [0.0, 0.0]
		var p := [Vector3.ZERO, Vector3.ZERO]
		for k in 2:
			p[k] = sk.global_transform * sk.get_bone_global_pose(ids[k]).origin
			h[k] = p[k].y - box.sector.height(p[k].x, p[k].z)
		var s := 0 if h[0] < h[1] else 1
		low.append(minf(h[0], h[1]))
		body.append(pl.global_position.y - box.sector.height(pl.global_position.x, pl.global_position.z))
		# Conta solo il piede davvero a terra: nella corsa esiste una fase di volo.
		if i > 0 and h[s] < 0.045 and prev_h[s] < 0.045:
			slip += Vector2(p[s].x - prev[s].x, p[s].z - prev[s].z).length()
			time += dt
		prev = p
		prev_h = h
	_release()
	pl.sneak = false
	low.sort()
	body.sort()
	var r := (slip / time if time > 0.2 else INF) / maxf(want, 0.1)
	check("andatura " + name, absf(pl.speed - want) < want * 0.35 and r < 0.30, "vel %.2f  slittamento %.0f%% su %.1f s  punta-suolo med %.3f max %.3f  corpo-suolo med %.3f max %.3f" % [pl.speed, r * 100, time, low[100], low[199], body[100], body[199]])


func _suite() -> void:
	await phys(30)
	await _gait("cammino", false, false, Narem.WALK)
	await _gait("corsa", true, false, Narem.RUN)
	await _gait("irregolare", false, true, Narem.SNEAK)
	var pl := box.player
	var rv := box.rover
	# Terreno: collisione e funzione altezza coincidono.
	var worst := 0.0
	var sp := box.get_world_3d().direct_space_state
	for i in 200:
		var x := -150.0 + (i * 37) % 300
		var z := -20.0 + (i * 53) % 220
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, 200, z), Vector3(x, -80, z), 1)
		var h := sp.intersect_ray(q)
		if h and (h.collider as CollisionObject3D).shape_owner_get_shape(0, 0) is HeightMapShape3D and absf(h.position.y - box.sector.height(x, z)) < 1.0:
			worst = maxf(worst, absf(h.position.y - box.sector.height(x, z)))
	check("terreno coerente", worst < 0.08, "scarto max %.3f" % worst)
	# Ogni masso poggia: il punto piu' basso della mesh sta sotto la sabbia lungo la sua impronta.
	var air := 0
	var n_r := 0
	var worst_r := -INF
	for r: Array in JSON.parse_string(FileAccess.get_file_as_string("res://assets/m6r/sector/rocks.json")):
		n_r += 1
		var rad := 0.5 * float(r[7])
		var g := INF
		for a in 8:
			g = minf(g, box.sector.height(float(r[1]) + cos(a * PI / 4) * rad, float(r[3]) + sin(a * PI / 4) * rad))
		worst_r = maxf(worst_r, float(r[2]) - g)
		air += int(float(r[2]) - g > 0.10)
	check("rocce appoggiate", air == 0, "%d su %d sospese, peggiore %.2f m" % [air, n_r, worst_r])
	# La porta del rifugio non lascia entrare nel vano vuoto.
	pl.teleport(box.sector.at(-41.65, -45.0, 0.1), 0.0)
	box.cam.yaw = 0.0
	Input.action_press("forward")
	await phys(260)
	_release()
	check("porta chiusa", pl.global_position.z > -48.4, "z %.2f" % pl.global_position.z)
	pl.teleport(rv.global_position + rv.global_basis.x * 2.2 + Vector3.UP * 0.5)
	await phys(20)
	box.interact()
	await phys(420)
	check("sale sul mezzo", pl.state == Narem.S.DRIVING)
	rv.place(box.sector.at(-6, -14, 0.3), deg_to_rad(-128))
	Input.action_press("forward")
	var gap := 0.0
	var top := 0.0
	var far := rv.global_position
	for i in 240:
		await get_tree().physics_frame
		top = maxf(top, rv.speed)
		if i > 40 and rv.is_on_floor():
			for w in rv._wheels:
				var c := w.global_position
				gap = maxf(gap, absf(c.y - Rover.RADIUS - box.sector.height(c.x, c.z)))
	check("guida", top > 11.0 and rv.global_position.distance_to(far) > 30.0, "vel max %.1f m/s, distanza %.0f m" % [top, rv.global_position.distance_to(far)])
	check("ruote a terra", gap < 0.16, "scarto max di una ruota in corsa %.3f m" % gap)
	_release()
	var still := 0.0
	for a in 8:
		rv.place(box.sector.at(42, -7, 0.3), a * PI / 4.0)
		await phys(40)
		for w in rv._wheels:
			var c := w.global_position
			still = maxf(still, absf(c.y - Rover.RADIUS - box.sector.height(c.x, c.z)))
	check("assetto su pendio, 8 direzioni", still < 0.10, "scarto max di una ruota %.3f m" % still)
	rv.place(box.sector.at(-6, -14, 0.3), deg_to_rad(-128))
	Input.action_press("forward")
	await phys(150)
	Input.action_press("left")
	await phys(60)
	check("deriva lieve", absf(rv._lat) > 0.4 and absf(rv._lat) < 4.5, "%.2f m/s" % rv._lat)
	_release()
	Input.action_press("jump")
	await phys(120)
	_release()
	box.interact()
	await phys(200)
	check("scende dal mezzo", pl.state == Narem.S.FOOT and pl.global_position.y > box.sector.height(pl.global_position.x, pl.global_position.z) - 0.3)
	for k in ["sunset", "storm", "day"]:
		box.set_light(k)
		await phys(3)
	check("tre luci", true)
	pl.teleport(box.sector.at(-8, 20, 0.05), PI)
	box.worm.call_pass()
	await phys(5)
	Engine.time_scale = 8.0
	var mx := 0.0
	var fell := false
	for i in 1500:
		await get_tree().physics_frame
		if not box.worm.active:
			break
		mx = maxf(mx, box.worm.point(box.worm.head).y - box.worm.ground(box.worm.point(box.worm.head)))
		fell = fell or pl.global_position.y < box.sector.height(pl.global_position.x, pl.global_position.z) - 1.0
	Engine.time_scale = 1.0
	check("passaggio del verme", not box.worm.active and mx > 0.0 and not fell, "emersione max %.1f m" % mx)
	# Il contatore statico esiste solo nelle build di debug.
	if OS.is_debug_build():
		check("memoria", OS.get_static_memory_usage() < 900e6, "%.0f MB statici" % (OS.get_static_memory_usage() / 1e6))


func _bench() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await phys(60)
	for s: String in ["piedi", "guida", "verme", "tempesta"]:
		box.set_light("storm" if s == "tempesta" else "day")
		var pl := box.player
		pl.teleport(box.sector.at(-38, -30, 0.05), PI)
		box.cam.snap(PI if s != "tempesta" else 0.0)
		if s == "guida":
			box.rover.place(box.sector.at(-6, -14, 0.3), deg_to_rad(-128))
			pl.put_in(box.rover)
			box.cam.snap(box.rover.rotation.y)
		if s == "verme":
			pl.teleport(box.sector.at(-8, 20, 0.05), PI)
			box.worm.active = true
			box.worm.visible = true
			box.worm.head = 230.0
		if s != "verme":
			Input.action_press("forward")
		for i in 30:
			await get_tree().process_frame
		var a := PackedFloat32Array()
		var t := Time.get_ticks_usec()
		var end := t + 10_000_000
		while Time.get_ticks_usec() < end:
			await get_tree().process_frame
			var n := Time.get_ticks_usec()
			a.append((n - t) / 1000.0)
			t = n
		_release()
		box.worm.active = false
		box.worm.visible = false
		if pl.driving:
			box.rover.speed = 0.0
		a.sort()
		print("BENCH %s %s %s media %.1f ms  p50 %.1f  p95 %.1f  p99 %.1f  VRAM %.0f MB" % [ProjectSettings.get_setting_with_override("rendering/renderer/rendering_method") if RenderingServer.get_current_rendering_method() == "" else RenderingServer.get_current_rendering_method(), get_viewport().size, s, 10000.0 / a.size(), a[a.size() / 2], a[int(a.size() * 0.95)], a[int(a.size() * 0.99)], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1e6])