extends RefCounted
## Screenshot in-engine e benchmark: richiedono una finestra reale.

var q: Node


func _shot(n: String) -> void:
	for i in 4:
		await q.get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image = q.get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://test-results/shots"))
	var e := img.save_png("res://test-results/shots/%s.png" % n)
	q.ok(e == OK and not img.is_empty(), "SHOT " + n)


func _want(n: String) -> bool:
	var o: String = q.args.get("only", "")
	return o == "" or n in o.split(",")


func _place(step: String, p: Vector3, yaw: float, extra := {}) -> World:
	extra["yaw"] = yaw
	if not extra.has("vehicle"):
		extra["vehicle"] = Save.arr(p + Vector3(-9, 0, 7))
	var w: World = await q.world(q.state(step, p, extra))
	w.worm.enabled = false
	w.camera.snap(yaw)
	return w


## Attesa in secondi reali: lascia completare lo streaming.
func _wait(s: float) -> void:
	await q.get_tree().create_timer(s).timeout


func shots(runner: Node) -> void:
	q = runner
	Settings.data["vsync"] = false
	Settings.data["preset"] = q.args.get("preset", "medium")
	Settings.apply()
	var f := TerrainField.new()
	var r := f.place("refuge")
	if _want("menu"):
		q.main.show_menu()
		await _wait(2.5)
		await _shot("menu")
		q.main.menu.show_page("settings")
		await _wait(0.3)
		await _shot("settings")
		q.main.menu.queue_free()
		q.main.menu = null
		q.main._backdrop.queue_free()
		q.main._backdrop = null
	if _want("refuge"):
		await _place("tessa", f.at(r.x - 4, r.z + 2, 0.2), -2.0)
		await _wait(2.0)
		await _shot("refuge")
		var w: World = q.w
		w.camera.snap(0.35)
		await _wait(1.0)
		await _shot("refuge_north")
	if _want("npc"):
		var w := await _place("tessa", f.at(r.x + 6.4, r.z - 3.2, 0.2), -0.75)
		w.camera.pitch = -0.05
		w.dialogue.play("tessa")
		await _wait(1.5)
		await _shot("npc")
		w.player.rotation.y = w.camera.yaw + PI * 0.85
		w.camera.pitch = 0.02
		await _wait(0.6)
		await _shot("narem")
	if _want("drive"):
		var w := await _place("crest2", f.at(-420, 300, 0.3), -1.2)
		w.vehicle.enter(w.player)
		w.vehicle.rotation.y = -1.2
		w.camera.snap(-0.85)
		Input.action_press("forward")
		await _wait(3.2)
		await _shot("drive")
		q.bot.release()
	if _want("crest"):
		await _place("crest1", f.at(-603, 256, 0.3), -0.5)
		await _wait(1.5)
		await _shot("crest")
	if _want("ash"):
		await _place("signaler", f.at(543, 46, 0.3), -1.3)
		await _wait(1.5)
		await _shot("ash")
	if _want("storm"):
		var w := await _place("flee", f.at(500, -60, 0.3), 0.6)
		w.vehicle.enter(w.player)
		w.vehicle.rotation.y = 0.3
		w.camera.snap(0.3)
		Input.action_press("forward")
		await _wait(2.5)
		await _shot("storm")
		q.bot.release()
	if _want("pass"):
		var p := f.place("pass")
		await _place("iram", f.at(p.x - 30, p.z + 1, 0.3), -1.5)
		q.w.atmosphere.set_mood("amber")
		await _wait(1.5)
		await _shot("pass")
	if _want("worm"):
		var w := await _place("free", f.at(20, -590, 0.3), 0.0)
		w.worm._spawn(f.at(-120, -700), f.at(60, -650))
		w.worm.set_state(Worm.State.CHASE)
		w.worm.depth = -5.8
		w.worm.speed = 12.0
		w.player.invulnerable = 99.0
		for i in 200:
			w.camera.yaw = atan2(-(w.worm.pos.x - w.player.global_position.x), -(w.worm.pos.z - w.player.global_position.z))
			w.camera._idle = 0.0
			await q.get_tree().process_frame
			if i == 20:
				await _shot("worm_trail")
		await _wait(1.8)
		w.camera.yaw = atan2(-(w.worm.pos.x - w.player.global_position.x), -(w.worm.pos.z - w.player.global_position.z))
		await _shot("worm")
	if _want("ride"):
		var w := await _place("mount", f.at(100, -640, 0.3), 1.1)
		w.worm._spawn(f.at(110, -640), f.at(-100, -560))
		w.worm.depth = 1.0
		w.worm.begin_ride()
		w.player.set_mode(Player.Mode.RIDING)
		w.mission._goto("ride1")
		w.camera.snap(w.worm.yaw)
		Input.action_press("forward")
		await _wait(5.0)
		await _shot("ride")
		w.camera.yaw = w.worm.yaw + 1.7
		w.camera.pitch = -0.1
		w.camera._idle = 0.0
		await _wait(1.0)
		await _shot("ride_side")
		q.bot.release()
	if _want("ship"):
		var w := await _place("mount", f.at(-300, -400, 0.3), 1.1)
		w.worm._spawn(f.at(-300, -400), f.at(-560, -440))
		w.worm.depth = 1.0
		w.worm.begin_ride()
		w.player.set_mode(Player.Mode.RIDING)
		w.mission.gates = 2
		w.mission._goto("ride1")
		w.mission.ship_t = 16.5
		await _wait(4.0)
		w.camera.yaw = atan2(1900 - 330, 1250 - 410)
		w.camera.pitch = -0.02
		w.camera._idle = 0.0
		await _wait(0.8)
		await _shot("ship")
	if _want("intro"):
		var w: World = await q.world({})
		await _wait(4.0)
		await _shot("intro1")
		await _wait(5.5)
		await _shot("intro2")
		await _wait(4.0)
		await _shot("intro3")
		w.dialogue.stop()
	if _want("epilogue"):
		var p := f.place("threshold")
		var w := await _place("arrive", f.at(p.x + 45, p.z + 20, 0.3), 1.0)
		# "arrive" non e' un passo salvabile: il gioco lo raggiunge solo cavalcando.
		w.mission._goto("epilogue")
		await _wait(3.0)
		await _shot("epilogue1")
		await _wait(10.0)
		await _shot("epilogue2")
		await _wait(6.0)
		await _shot("conclusion")
		w.hud.resume()
	if _want("attack"):
		var w := await _place("free", f.at(20, -590, 0.3), 0.6)
		w.player.invulnerable = 99.0
		w.worm._spawn(f.at(-14, -632), f.at(20, -590))
		w.worm.set_state(Worm.State.CHASE)
		w.worm.depth = 0.4
		w.worm.speed = 7.0
		for i in 900:
			w.camera.yaw = atan2(-(w.worm.pos.x - w.player.global_position.x), -(w.worm.pos.z - w.player.global_position.z))
			w.camera._idle = 0.0
			await q.get_tree().process_frame
			if w.worm._attack > 0.5:
				break
		await _shot("attack")
	if _want("observe"):
		var c := f.place("call")
		var w := await _place("observe_place", f.at(c.x, c.z, 0.3), 0.0)
		await _wait(0.3)
		w.place_signaler()
		await _wait(1.2)
		await _shot("signaler")
		var p := f.place("pass")
		w.player.teleport(f.at(p.x - 60, p.z - 18, 0.3), 1.4)
		w.camera.snap(atan2(-(c.x - p.x + 60), -(c.z - p.z + 18)))
		for i in 60 * 60 * 4:
			await q.get_tree().process_frame
			if w.worm.mountable:
				break
		await _wait(2.0)
		await _shot("observe")
	if _want("map"):
		var w := await _place("crest3", f.at(-100, 180, 0.3), -1.0)
		w.hud.toggle_map()
		await _wait(0.5)
		await _shot("map")
	if _want("threshold"):
		var p := f.place("threshold")
		await _place("free", f.at(p.x + 34, p.z + 16, 0.3), 1.2)
		await _wait(1.5)
		await _shot("threshold")
	if _want("night"):
		var w := await _place("free", f.at(-20, -160, 0.3), 1.0)
		w.atmosphere.set_mood("night")
		await _wait(1.0)
		await _shot("night")


# --- Benchmark ------------------------------------------------------------

func _pct(a: PackedFloat32Array, p: float) -> float:
	return a[mini(a.size() - 1, int(a.size() * p))]


func bench(runner: Node) -> void:
	q = runner
	var quick: bool = q.args.has("quick")
	var dur := 15.0 if quick else 120.0
	var warm := 3.0 if quick else 30.0
	var runs := 1 if quick else 3
	Settings.data["vsync"] = false
	Settings.data["fps_cap"] = 0
	print("BENCH gpu=%s | %s" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version()])
	var only: String = q.args.get("route", "")
	for cfg: Array in [["low", Vector2i(1280, 720)], ["medium", Vector2i(1920, 1080)]]:
		if q.args.has("cfg") and q.args["cfg"] != cfg[0]:
			continue
		Settings.data["preset"] = cfg[0]
		Settings.apply()
		DisplayServer.window_set_size(cfg[1])
		await _wait(0.5)
		for route: String in ["walk", "drive", "ride_storm"]:
			if only != "" and only != route:
				continue
			for run in runs:
				await _bench_one(cfg[0], route, run + 1, dur, warm if run == 0 else minf(warm, 5.0))


func _bench_one(preset: String, route: String, run: int, dur: float, warm: float) -> void:
	var f := TerrainField.new()
	var w: World
	match route:
		"walk":
			w = await _place("free", f.at(-560, 500, 0.3), 0.3)
		"drive":
			w = await _place("free", f.at(-420, 300, 0.3), 0.0)
			w.vehicle.enter(w.player)
		"ride_storm":
			w = await _place("free", f.at(100, -640, 0.3), 1.0)
			w.worm._spawn(f.at(110, -640), f.at(-100, -560))
			w.worm.depth = 1.0
			w.worm.begin_ride()
			w.player.set_mode(Player.Mode.RIDING)
			w.atmosphere.set_mood("storm")
	var vp: Vector2i = DisplayServer.window_get_size()
	var t := 0.0
	var a := PackedFloat32Array()
	var last := Time.get_ticks_usec()
	var dc := 0.0
	var tri := 0.0
	var rss := 0
	var hitch := 0
	while t < warm + dur:
		# Percorsi ripetibili: curve in funzione del tempo di simulazione.
		var phase := sin(t * 0.21)
		if route == "walk":
			w.camera.yaw = 0.3 + t * 0.045
			Input.action_press("forward")
			w.player.water = 100.0
		else:
			Input.action_press("forward")
			for s: Array in [["left", 1.0], ["right", -1.0]]:
				if phase * float(s[1]) > 0.35:
					Input.action_press(s[0], 0.6)
				else:
					Input.action_release(s[0])
			w.worm.stability = 100.0
			w.player.water = 100.0
		await q.get_tree().process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		t += ms / 1000.0
		if t > warm:
			a.append(ms)
			if ms > 250.0:
				hitch += 1
			dc += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			tri += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
			if a.size() % 120 == 0:
				rss = maxi(rss, int(Performance.get_monitor(Performance.MEMORY_STATIC)))
	q.bot.release()
	var n := a.size()
	a.sort()
	var sum := 0.0
	for v in a:
		sum += v
	q.ok(n > 0, "campioni raccolti")
	print("BENCH %s %dx%d %s run%d | fps %.1f | p50 %.1f p95 %.1f p99 %.1f max %.1f ms | >250ms: %d | draw %.0f | tri %.0fk | vram %.0f MB | mem.motore %.0f MB | n=%d" % [
		preset, vp.x, vp.y, route, run, n * 1000.0 / sum, _pct(a, 0.5), _pct(a, 0.95), _pct(a, 0.99), a[-1], hitch, dc / n, tri / n / 1000.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, rss / 1048576.0, n])
