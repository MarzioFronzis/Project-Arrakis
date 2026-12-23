extends "res://tests/m6r_b1.gd"
## Provini B1. --film=b1 --part=ride|fauna|npc|eco|port   Camera di gioco, o --close=1 per i controlli ravvicinati.

var _cc: Camera3D
var _sub: Node3D


func _process(_dt: float) -> void:
	if not box.args.has("close") or not box.ready_done or _sub == null:
		return
	if _cc == null:
		_cc = Camera3D.new()
		_cc.fov = 40.0
		add_child(_cc)
		_cc.make_current()
		_cc.process_priority = 20
	var a := deg_to_rad(float(box.args.get("angle", "40")))
	var t: Vector3 = _sub.global_position + Vector3.UP * float(box.args.get("aim", "0.9"))
	if box.player.state in [Narem.S.RIDING, Narem.S.MOUNTING]:
		a += box.worm.yaw
	var p := t + Vector3(sin(a), 0.28, cos(a)) * float(box.args.get("dist", "4.5"))
	p.y = maxf(p.y, box.sector.height(p.x, p.z) + 0.3)
	_cc.global_position = p
	_cc.look_at(t)


func _run() -> void:
	box._hint.visible = false
	box.god = true
	await phys(5)
	await call("_f_" + String(box.args.get("part", "ride")))
	get_tree().quit()


func _f_ride() -> void:
	var p := box.player
	var w := box.worm
	_sub = p
	w.place(Vector3(20, 0, 160), PI)
	var c := Vector3(40, 0, 80)
	p.teleport(box.sector.at(41, 81, 0.1), PI)
	box.cam.snap(PI + 0.5)
	box.eco.thump = c
	w.pos = Vector3(30, 0, 130)
	w.place(w.pos, PI)
	for f in 60 * 40:
		await get_tree().physics_frame
		if w.slow > 0.0 and w.slow < 14.5:
			var n := w.nearest(p.global_position, 14.0, 44.0)
			if n.y < 8.3:
				release()
				await phys(4)
				if p.try_grab():
					break
			else:
				drive_to(w.point(n.x), false, 1.0)
	await phys(300)
	Input.action_press("forward")
	Input.action_press("right")
	await phys(150)
	Input.action_release("right")
	await phys(180)
	release()
	Input.action_press("back")
	for f in 60 * 8:
		await get_tree().physics_frame
		if w.speed < 6.0 and p.dismount():
			break
	release()
	await phys(200)


func _f_fauna() -> void:
	var sf: Bug = null
	var sc: Bug = null
	for b: Bug in box.life.bugs:
		if b.kind == "sferza" and b.home.x > 100.0:
			sf = b
		if b.kind == "scarab" and b.home.x > 60.0 and sc == null:
			sc = b
	box.worm.enabled = false
	box.player.teleport(box.sector.at(sc.home.x + 9, sc.home.z + 3, 0.1))
	box.cam.snap(atan2(9, 3))
	_sub = sc
	if box.args.has("close"):
		box.args["dist"] = "1.3"
		box.args["aim"] = "0.1"
	await phys(60 * 6)
	box.args["dist"] = "4.2"
	box.args["aim"] = "0.5"
	box.player.teleport(box.sector.at(sf.home.x + 9, sf.home.z + 3, 0.1), atan2(9, 3))
	box.cam.snap(atan2(9, 3))
	_sub = sf
	await phys(60 * 9)


func _f_npc() -> void:
	box.worm.enabled = false
	box.player.teleport(box.sector.at(-44, -39, 0.1), 0.0)
	box.cam.snap(0.1)
	for n: String in ["tessa", "mirsa", "dorel", "iram"]:
		_sub = box.life.people[n]
		if n == "iram":
			box.player.teleport(box.sector.at(66, 38, 0.1))
		await phys(60 * 3)


func _f_port() -> void:
	# Ritratti degli oggetti di missione.
	box.worm.enabled = false
	box.args["close"] = "1"
	var x := -30.0
	for e: Array in [["cistern", "cistern"]] if box.args.has("one") else [["signaler", "base"], ["marker", "pole"], ["wreck", "wreck"], ["cistern", "cistern"]]:
		var n: Node3D = box.life.prop(e[0], e[1], Vector3(x, 0, 20), 0.4)
		for k: String in ["hammer", "flag"]:
			if Bug.parts(e[0])[0].has(k):
				box.life.prop(e[0], k, Vector3(x, 0, 20), 0.4, false)
		_sub = n
		box.args["dist"] = {"signaler": "2.2", "marker": "5.0", "wreck": "6.0", "cistern": "7.0"}[e[0]]
		x += 12.0
		await phys(60 * 2)


func _f_eco() -> void:
	var p := box.player
	box.rover.place(box.sector.at(0, 60, 0.4), PI)
	p.put_in(box.rover)
	box.cam.snap(PI)
	box.worm.place(Vector3(110, 0, 190), PI)
	var i := 1
	for f in 60 * int(box.args.get("secs", "45")):
		await get_tree().physics_frame
		if drive_to(LOOP[i % LOOP.size()], false, 7.0):
			i += 1