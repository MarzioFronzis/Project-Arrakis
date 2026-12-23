extends "res://tests/m6r_b2.gd"
## Provini del capitolo. --film=b2 --part=open|ship|talk|hud|map --chapter=1


func _run() -> void:
	ch = box.chapter
	box.god = true
	box._hint_t = 0.0
	box._hint.modulate.a = 0.0
	await phys(5)
	await call("_g_" + String(box.args.get("part", "open")))
	get_tree().quit()


func _g_open() -> void:
	await ch.begin()
	await phys(120)


func _g_menu() -> void:
	box._start_menu()
	await phys(60)
	box._menu.queue_free()
	box._menu = null
	ch.begin("c1_tessa", true)
	await phys(30)
	box.toggle_pause()
	for i in 45:
		await get_tree().process_frame


func _g_ship() -> void:
	ch.begin("c5_threshold", true)
	box.player.teleport(box.sector.at(163, 110, 0.1), 0.0)
	await wait(func() -> bool: return ch.step.id == "free", 60.0)
	await phys(420)


func _g_talk() -> void:
	ch.begin("", true)
	box.player.teleport(box.sector.at(-40, -38, 0.1), 0.0)
	box.cam.snap(0.0)
	await talk_to("tessa")
	await phys(480)
	ch.begin("c4_iram", true)
	box.player.teleport(box.sector.at(76, 44, 0.1), -0.6)
	box.cam.snap(-0.6)
	await talk_to("iram")
	await phys(420)
	box.player.sneak = true
	ch.hud.toggle_map()
	await phys(90)
	ch.hud.toggle_map()
	await go([ch.FLAG], false, 3.0, 8.0)

func _note(k: String) -> void:
	print("  T %s %.1f" % [k, Engine.get_process_frames() / 30.0])


## Cammina, corre, salta, sale, guida, scende: senza stacchi.
func _g_move() -> void:
	ch.begin("c2_reach", true)
	var p := box.player
	box.rover.place(box.sector.at(-22, 8, 0.3), PI)
	p.teleport(box.sector.at(-28, -24, 0.1), PI)
	box.cam.snap(PI)
	await phys(20)
	_note("cammina")
	await go([Vector3(-28, 0, -18)], false, 1.0, 8.0)
	_note("corre")
	await go([Vector3(-28, 0, -6)], true, 1.0, 8.0, func() -> bool: return p.global_position.z > -9.0)
	Input.action_press("forward")
	Input.action_press("sprint")
	Input.action_press("jump")
	_note("salta")
	await phys(4)
	Input.action_release("jump")
	await go([Vector3(-24.6, 0, 6.6)], true, 1.0, 8.0, func() -> bool: return box.near_rover())
	release()
	await phys(12)
	_note("sale")
	await press_use()
	await wait(func() -> bool: return p.state == Narem.S.DRIVING, 12.0)
	_note("guida")
	await go([Vector3(-26, 0, 40), Vector3(-44, 0, 78), Vector3(-40, 0, 110)], false, 6.0, 14.0)
	Input.action_press("jump")
	await wait(func() -> bool: return absf(box.rover.speed) < 0.3, 5.0)
	release()
	_note("scende")
	await phys(15)
	await press_use()
	await wait(func() -> bool: return p.state == Narem.S.FOOT, 6.0)
	_note("a terra")
	await phys(20)
	await go([p.global_position + Vector3(-7, 0, 5)], false, 1.0, 6.0)
	_note("fine")


## Fuga in tempesta con il verme alle calcagna.
func _g_storm() -> void:
	ch.begin("c3_escape", true)
	box.set_light("storm")
	box.rover.place(box.sector.at(-50, 150, 0.3), deg_to_rad(-140))
	box.player.put_in(box.rover)
	box.cam.snap(box.rover.rotation.y)
	box.worm.stage(box.sector.at(-88, 128), 0.6, -0.6, 11.0)
	_note("tempesta")
	await go([Vector3(20, 0, 85), Vector3(60, 0, 58), Vector3(70, 0, 52)], false, 6.0, 24.0)
	_note("fine")


func _g_call() -> void:
	ch.begin("c4_ride", true)
	var p := box.player
	var w := box.worm
	p.teleport(box.sector.at(44, 74, 0.1), PI)
	box.cam.snap(PI)
	await phys(20)
	_note("pianta")
	ch.plant()
	await phys(260)
	for f in 60 * 80:
		await get_tree().physics_frame
		if w.slow > 0.0 and w.slow < 15.5:
			var n := w.nearest(p.global_position, 14.0, 44.0)
			if n.y < 8.3:
				release()
				await phys(4)
				_note("presa")
				Input.action_press("jump")
				await phys(3)
				release()
				if p.state == Narem.S.MOUNTING:
					break
			else:
				drive_to(w.point(n.x), false, 1.0)
	await wait(func() -> bool: return p.state == Narem.S.RIDING, 8.0)
	for f in 60 * 26:
		await get_tree().physics_frame
		var g: Vector3 = Chapter.GATES[mini(ch._gate, 2)]
		var d := Vector3(g.x - w.pos.x, 0, g.z - w.pos.z)
		var e := wrapf(atan2(d.x, d.z) - w.yaw, -PI, PI)
		_key("left", e > 0.12)
		_key("right", e < -0.12)
		_key("jump", p.stability < 0.45)
	release()
	_note("fine")